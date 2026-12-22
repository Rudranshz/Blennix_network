/**
 * Phase B sync - local to cloud.
 *
 * Sends orders taken on this server up to the live site.
 *
 * Safety, by design:
 *  - Preview only unless you pass --commit. Without it, nothing is written.
 *  - Each order keeps the SAME id in both places, so sending it twice is
 *    impossible: the second attempt hits the primary key and is skipped.
 *  - The bill number is NOT sent. The cloud assigns its own, so a local and a
 *    cloud order can never claim the same number, and live billing is unchanged.
 *  - Only orders for this server's own branch are considered.
 *
 *   node sync/push-to-cloud.mjs            # preview
 *   node sync/push-to-cloud.mjs --commit   # actually send
 */
import { readFileSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const stack = join(here, "..");
const COMMIT = process.argv.includes("--commit");

const readEnv = (file) => {
  const out = {};
  let raw = "";
  try { raw = readFileSync(join(stack, file), "utf8"); } catch { return out; }
  for (const line of raw.split(/\r?\n/)) {
    const t = line.trim();
    if (!t || t.startsWith("#") || !t.includes("=")) continue;
    const i = t.indexOf("=");
    out[t.slice(0, i).trim()] = t.slice(i + 1).trim().replace(/^"|"$/g, "");
  }
  return out;
};

const sync = readEnv(".env.sync");
const BRANCH = sync.BRANCH_ID || "";
const CLOUD_URL = (sync.CLOUD_SUPABASE_URL || "").replace(/\/$/, "");
const CLOUD_ANON = sync.CLOUD_ANON_KEY || "";
const EMAIL = sync.CLOUD_EMAIL || "";
const PASSWORD = sync.CLOUD_PASSWORD || "";

if (!CLOUD_URL || !CLOUD_ANON || !EMAIL || !PASSWORD || !BRANCH) {
  console.error(`
Missing cloud sign-in or branch details in demo-stack/.env.sync.

Required keys:
  CLOUD_SUPABASE_URL=${CLOUD_URL || "https://<your-project>.supabase.co"}
  CLOUD_ANON_KEY=<the anon key>
  CLOUD_EMAIL=<an owner or manager email you use on the live site>
  CLOUD_PASSWORD=<that account's password>
  BRANCH_ID=<this shop branch UUID>

The file stays on this machine.
`);
  process.exit(1);
}

const psqlJson = (sqlText) => {
  const tmp = join(stack, "_push_tmp.sql");
  writeFileSync(tmp, sqlText, "utf8");
  execFileSync("docker", ["cp", tmp, "blennix-demo-db:/tmp/_push.sql"], { stdio: "pipe" });
  const out = execFileSync(
    "docker",
    ["compose", "exec", "-T", "db", "psql", "-U", "postgres", "-d", "postgres", "-A", "-t", "-f", "/tmp/_push.sql"],
    { cwd: stack, stdio: "pipe" },
  ).toString().trim();
  if (!out || out === "" ) return null;
  try { return JSON.parse(out); } catch { return null; }
};

const psqlRun = (sqlText) => {
  const tmp = join(stack, "_push_tmp.sql");
  writeFileSync(tmp, sqlText, "utf8");
  execFileSync("docker", ["cp", tmp, "blennix-demo-db:/tmp/_push.sql"], { stdio: "pipe" });
  return execFileSync(
    "docker",
    ["compose", "exec", "-T", "db", "psql", "-U", "postgres", "-d", "postgres", "-f", "/tmp/_push.sql"],
    { cwd: stack, stdio: "pipe" },
  ).toString();
};

// ---------------------------------------------------- 0. local bookkeeping
psqlRun(`
CREATE TABLE IF NOT EXISTS public.sync_pushed (
  local_order_id uuid PRIMARY KEY,
  pushed_at timestamptz NOT NULL DEFAULT now(),
  cloud_status text
);`);

// ------------------------------------------------------- 1. what is waiting
const pending = psqlJson(`
SELECT COALESCE(json_agg(row_to_json(o)), '[]'::json) FROM (
  SELECT * FROM public.orders
  WHERE branch_id = '${BRANCH}'
    AND id NOT IN (SELECT local_order_id FROM public.sync_pushed)
  ORDER BY created_at
) o;`) || [];

console.log(`\n${COMMIT ? "SENDING" : "PREVIEW (nothing will be written)"}`);
console.log(`Orders waiting to go up: ${pending.length}`);

if (pending.length === 0) {
  console.log("\nNothing to send.\n");
  process.exit(0);
}

const ids = pending.map((o) => `'${o.id}'`).join(",");
const items = psqlJson(`
SELECT COALESCE(json_agg(row_to_json(i)), '[]'::json) FROM (
  SELECT * FROM public.order_items WHERE order_id IN (${ids})
) i;`) || [];

const itemsFor = new Map();
for (const it of items) {
  if (!itemsFor.has(it.order_id)) itemsFor.set(it.order_id, []);
  itemsFor.get(it.order_id).push(it);
}

for (const o of pending) {
  const lines = itemsFor.get(o.id) || [];
  console.log(
    `  local #${String(o.order_number).padEnd(6)} ${String(o.status).padEnd(10)} ` +
    `${lines.length} item(s)  total ${o.total}  ${new Date(o.created_at).toLocaleString()}`,
  );
}

if (!COMMIT) {
  console.log(`
Nothing was sent. The cloud will give each of these its own bill number;
the local number stays on this server.

To send them:

  node sync/push-to-cloud.mjs --commit
`);
  process.exit(0);
}

// ------------------------------------------------------------- 2. sign in
const signIn = await fetch(`${CLOUD_URL}/auth/v1/token?grant_type=password`, {
  method: "POST",
  headers: { apikey: CLOUD_ANON, "Content-Type": "application/json" },
  body: JSON.stringify({ email: EMAIL, password: PASSWORD }),
});
if (!signIn.ok) {
  console.error("\nSign-in to the cloud failed. Check CLOUD_EMAIL and CLOUD_PASSWORD.\n");
  process.exit(1);
}
const { access_token: token } = await signIn.json();

const headers = {
  apikey: CLOUD_ANON,
  Authorization: `Bearer ${token}`,
  "Content-Type": "application/json",
  Prefer: "return=representation,resolution=ignore-duplicates",
};

// --------------------------------------------------------------- 3. send
let sent = 0, skipped = 0, failed = 0;

for (const o of pending) {
  // The bill number is deliberately left out: the cloud assigns its own.
  // The id is kept, so a repeat attempt simply conflicts and changes nothing.
  const { order_number, ...order } = o;
  const lines = itemsFor.get(o.id) || [];

  try {
    const res = await fetch(`${CLOUD_URL}/rest/v1/orders`, {
      method: "POST",
      headers,
      body: JSON.stringify([order]),
    });

    if (!res.ok) {
      const text = await res.text();
      console.log(`  local #${o.order_number}: FAILED - ${res.status} ${text.slice(0, 160)}`);
      failed++;
      continue;
    }

    const created = await res.json();
    if (!created.length) {
      console.log(`  local #${o.order_number}: already on the cloud, skipped`);
      psqlRun(`INSERT INTO public.sync_pushed (local_order_id, cloud_status) VALUES ('${o.id}','duplicate')
               ON CONFLICT (local_order_id) DO NOTHING;`);
      skipped++;
      continue;
    }

    if (lines.length) {
      const itemRes = await fetch(`${CLOUD_URL}/rest/v1/order_items`, {
        method: "POST",
        headers,
        body: JSON.stringify(lines),
      });
      if (!itemRes.ok) {
        const text = await itemRes.text();
        console.log(`  local #${o.order_number}: order sent, items FAILED - ${itemRes.status} ${text.slice(0, 160)}`);
        failed++;
        continue;
      }
    }

    const cloudNumber = created[0].order_number;
    console.log(`  local #${o.order_number}  ->  cloud #${cloudNumber}  (${lines.length} item(s))`);
    psqlRun(`INSERT INTO public.sync_pushed (local_order_id, cloud_status) VALUES ('${o.id}','sent')
             ON CONFLICT (local_order_id) DO NOTHING;`);
    sent++;
  } catch (e) {
    console.log(`  local #${o.order_number}: FAILED - ${e.message}`);
    failed++;
  }
}

console.log(`
Sent ${sent}, skipped ${skipped}, failed ${failed}.

Failed orders are not marked, so running this again retries only those.
`);

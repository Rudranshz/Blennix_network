/**
 * The sync worker. Keeps this shop's server and the cloud in step, by itself.
 *
 *   node sync/sync-worker.mjs
 *
 * On a loop it:
 *   - sends new and changed orders up to the cloud
 *   - brings menu, prices, staff and tables down
 *   - records its own state so the shop can see whether sync is healthy
 *
 * With no internet it keeps trying and catches up when the connection returns.
 * Nothing is lost: orders live on this server either way.
 *
 * Safety:
 *   - an order keeps the SAME id in both places, so it can never be sent twice
 *   - the bill number is never sent; the cloud assigns its own
 *   - only this shop's branch is ever touched
 *   - rounds never overlap: the next one is scheduled after the last finishes
 */
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { pool, query } from "./db.mjs";

const stack = join(dirname(fileURLToPath(import.meta.url)), "..");

// The status every order is created with in this app. An order is replayed
// into the cloud from here, so the rules there see it change rather than
// simply appear - see the push below.
const OPENING_STATUS = "new";
const PUSH_EVERY_MS = 20_000;
const PULL_EVERY_MS = 5 * 60_000;

const cfg = {};
for (const line of readFileSync(join(stack, ".env.sync"), "utf8").split(/\r?\n/)) {
  const t = line.trim();
  if (!t || t.startsWith("#") || !t.includes("=")) continue;
  const i = t.indexOf("=");
  cfg[t.slice(0, i).trim()] = t.slice(i + 1).trim().replace(/^"|"$/g, "");
}

// Which shop this server belongs to (required in demo-stack/.env.sync).
const BRANCH = cfg.BRANCH_ID || "";

const URL_ = (cfg.CLOUD_SUPABASE_URL || "").replace(/\/$/, "");
const ANON = cfg.CLOUD_ANON_KEY || "";
const EMAIL = cfg.CLOUD_EMAIL || "";
const PASSWORD = cfg.CLOUD_PASSWORD || "";

if (!URL_ || !ANON || !EMAIL || !PASSWORD || !BRANCH) {
  console.error("\nMissing sign-in details or BRANCH_ID in demo-stack/.env.sync\n");
  process.exit(1);
}

const log = (msg) => console.log(`[${new Date().toLocaleTimeString()}] ${msg}`);

// Marks a failure as "could not reach the cloud" rather than "something is
// wrong with the data", so the shop is shown the offline bar in both the
// no-internet case and the Supabase-is-down case.
const offlineError = (msg) => {
  const e = new Error(msg);
  e.offline = true;
  return e;
};

// ------------------------------------------------------------ bookkeeping
await query(`
  CREATE TABLE IF NOT EXISTS public.sync_pushed (
    local_order_id uuid PRIMARY KEY,
    pushed_at timestamptz NOT NULL DEFAULT now(),
    cloud_status text
  )`);
await query(`ALTER TABLE public.sync_pushed ADD COLUMN IF NOT EXISTS synced_updated_at timestamptz`);
await query(`
  CREATE TABLE IF NOT EXISTS public.sync_status (
    id int PRIMARY KEY DEFAULT 1,
    online boolean NOT NULL DEFAULT false,
    pending_orders int NOT NULL DEFAULT 0,
    last_push_at timestamptz,
    last_pull_at timestamptz,
    last_error text,
    updated_at timestamptz NOT NULL DEFAULT now()
  )`);
await query(`INSERT INTO public.sync_status (id) VALUES (1) ON CONFLICT (id) DO NOTHING`);

const setStatus = async ({ online, pending, pushed, pulled, error }) => {
  await query(
    `UPDATE public.sync_status SET
       online = $1,
       pending_orders = COALESCE($2, pending_orders),
       last_push_at = CASE WHEN $3 THEN now() ELSE last_push_at END,
       last_pull_at = CASE WHEN $4 THEN now() ELSE last_pull_at END,
       last_error = $5,
       updated_at = now()
     WHERE id = 1`,
    [!!online, pending ?? null, !!pushed, !!pulled, error ?? null],
  );
};

// ----------------------------------------------------------------- cloud
let token = null;
const signIn = async () => {
  const res = await fetch(`${URL_}/auth/v1/token?grant_type=password`, {
    method: "POST",
    headers: { apikey: ANON, "Content-Type": "application/json" },
    body: JSON.stringify({ email: EMAIL, password: PASSWORD }),
  });
  if (!res.ok) throw new Error(`sign-in failed (${res.status})`);
  token = (await res.json()).access_token;
};

const api = async (path, options = {}, retry = true) => {
  if (!token) await signIn();
  const res = await fetch(`${URL_}${path}`, {
    ...options,
    headers: {
      apikey: ANON,
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      ...(options.headers || {}),
    },
  });
  if (res.status === 401 && retry) {   // the session lasts an hour
    token = null;
    return api(path, options, false);
  }
  return res;
};

// ------------------------------------------------------------------ push
const pushOnce = async () => {
  const pending = await query(
    `SELECT o.* FROM public.orders o
     LEFT JOIN public.sync_pushed s ON s.local_order_id = o.id
     WHERE o.branch_id = $1
       AND (s.local_order_id IS NULL OR o.updated_at > COALESCE(s.synced_updated_at, 'epoch'))
     ORDER BY o.created_at`,
    [BRANCH],
  );

  if (!pending.length) {
    // Nothing to send - but the shop still needs the truth about the
    // connection. Without this probe a quiet round never touches the network
    // at all, so the till would keep saying "in step with the cloud" right
    // through an outage, which is the one moment staff need to be told.
    let res;
    try {
      // the apikey header is required even on the health endpoint, or the
      // gateway answers 401 and the shop would be told it is offline forever
      res = await fetch(`${URL_}/auth/v1/health`, {
        headers: { apikey: ANON },
        signal: AbortSignal.timeout(10_000),
      });
    } catch (e) {
      throw offlineError(`cannot reach the cloud: ${e.message}`);
    }
    if (!res.ok) throw offlineError(`cloud returned ${res.status} on the health check`);
    await setStatus({ online: true, pending: 0 });
    return 0;
  }

  const ids = pending.map((o) => o.id);
  const items = await query(`SELECT * FROM public.order_items WHERE order_id = ANY($1::uuid[])`, [ids]);
  const itemsFor = new Map();
  for (const it of items) {
    if (!itemsFor.has(it.order_id)) itemsFor.set(it.order_id, []);
    itemsFor.get(it.order_id).push(it);
  }

  const sentRows = await query(`SELECT local_order_id FROM public.sync_pushed WHERE local_order_id = ANY($1::uuid[])`, [ids]);
  const already = new Set(sentRows.map((r) => r.local_order_id));

  let done = 0;
  for (const o of pending) {
    const { order_number, ...order } = o;   // the cloud assigns its own number
    const lines = itemsFor.get(o.id) || [];
    const isNew = !already.has(o.id);

    // An order that was taken AND settled while the shop was offline must not
    // be dropped into the cloud already finished. The rule that takes
    // ingredients off stock watches for an order CHANGING to completed, so a
    // row that simply arrives completed never triggers it and the shop sells
    // food the system never counts.
    //
    // So the order is replayed in the cloud in the same sequence it really
    // happened: it opens, its lines are added, then it is settled. Every rule
    // that depends on that sequence then fires there exactly as it did here.
    const settledStatus = order.status && order.status !== OPENING_STATUS ? order.status : null;
    const opening = settledStatus ? { ...order, status: OPENING_STATUS } : order;

    const res = isNew
      ? await api("/rest/v1/orders", {
          method: "POST",
          headers: { Prefer: "return=representation,resolution=ignore-duplicates" },
          body: JSON.stringify([opening]),
        })
      : await api(`/rest/v1/orders?id=eq.${o.id}`, {
          method: "PATCH",
          headers: { Prefer: "return=representation" },
          body: JSON.stringify(order),
        });

    if (!res.ok) {
      throw new Error(`order #${o.order_number}: ${res.status} ${(await res.text()).slice(0, 140)}`);
    }

    if (lines.length) {
      const itemRes = await api("/rest/v1/order_items", {
        method: "POST",
        headers: { Prefer: "resolution=merge-duplicates" },
        body: JSON.stringify(lines),
      });
      if (!itemRes.ok) {
        throw new Error(`items of #${o.order_number}: ${itemRes.status} ${(await itemRes.text()).slice(0, 140)}`);
      }
    }

    // Settle it, now that the lines are there to be counted. Only ever on the
    // first push: on a later round the order already carries its real status,
    // and the cloud rule itself refuses to deduct twice for the same order.
    if (isNew && settledStatus) {
      const settle = await api(`/rest/v1/orders?id=eq.${o.id}`, {
        method: "PATCH",
        headers: { Prefer: "return=minimal" },
        body: JSON.stringify({ status: settledStatus }),
      });
      if (!settle.ok) {
        throw new Error(
          `settling #${o.order_number}: ${settle.status} ${(await settle.text()).slice(0, 140)}`,
        );
      }
      log(`  settled #${o.order_number} in the cloud - stock counted there too`);
    }

    // The timestamp is taken straight from the row rather than passed back from
    // here. Postgres keeps microseconds and JavaScript only milliseconds, so a
    // round trip truncates it, the stored value ends up older than the real
    // one, and every round would think the order had changed again.
    await query(
      `INSERT INTO public.sync_pushed (local_order_id, cloud_status, synced_updated_at)
       SELECT o.id, 'sent', o.updated_at FROM public.orders o WHERE o.id = $1
       ON CONFLICT (local_order_id) DO UPDATE
         SET synced_updated_at = EXCLUDED.synced_updated_at, pushed_at = now()`,
      [o.id],
    );
    done++;
    log(`  sent local #${o.order_number}${isNew ? "" : " (update)"}`);
  }

  await setStatus({ online: true, pending: 0, pushed: true });
  return done;
};

// ------------------------------------------------------------------ pull
const PULL_TABLES = [
  "restaurants", "branches", "profiles", "user_roles",
  "menu_categories", "menu_items", "ingredients", "recipe_ingredients",
  "prep_recipes", "prep_recipe_ingredients", "restaurant_tables",
  "payment_methods", "branch_settings",
];

const pullOnce = async (holdStock = false) => {
  const fetched = [];
  for (const t of PULL_TABLES) {
    // While orders are still waiting to go up, the cloud's stock figures are
    // behind this shop's. Copying them down would wipe out the deductions
    // made here for sales the cloud has not been told about yet.
    if (holdStock && t === "ingredients") continue;
    const res = await api(`/rest/v1/${t}?select=*`);
    if (!res.ok) continue;
    const rows = await res.json();
    if (Array.isArray(rows) && rows.length) fetched.push([t, rows]);
  }
  if (!fetched.length) return 0;

  const client = await pool.connect();
  let written = 0;
  try {
    await client.query("BEGIN");
    // Foreign keys are relaxed inside this transaction so the order of tables
    // cannot break the load; they apply again as soon as it commits.
    await client.query("SET LOCAL session_replication_role = replica");
    for (const [t, rows] of fetched) {
      const cols = Object.keys(rows[0]);
      const key = t === "profiles" ? "user_id" : cols.includes("id") ? "id" : cols[0];
      const sets = cols.filter((c) => c !== key).map((c) => `${c} = EXCLUDED.${c}`);
      const placeholders = cols.map((_, i) => `$${i + 1}`).join(", ");
      const sql =
        `INSERT INTO public.${t} (${cols.join(", ")}) VALUES (${placeholders})` +
        (sets.length ? ` ON CONFLICT (${key}) DO UPDATE SET ${sets.join(", ")}` : " ON CONFLICT DO NOTHING");
      for (const row of rows) {
        await client.query(sql, cols.map((c) => row[c]));
        written++;
      }
    }
    await client.query("COMMIT");
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
  await setStatus({ online: true, pulled: true });
  return written;
};

// ------------------------------------------------------------------ loop
log("Sync worker started.");
log(`  branch     ${BRANCH}`);
log(`  push every ${PUSH_EVERY_MS / 1000}s, pull every ${PULL_EVERY_MS / 60000} min`);
log("  Ctrl+C to stop. Leave this window open.");

let lastPull = 0;
let wasOffline = false;

const tick = async () => {
  try {
    const sent = await pushOnce();
    if (sent) log(`pushed ${sent} order(s)`);

    if (Date.now() - lastPull > PULL_EVERY_MS) {
      const stillWaiting = await query(
        `SELECT count(*)::int AS c FROM public.orders o
         LEFT JOIN public.sync_pushed s ON s.local_order_id = o.id
         WHERE o.branch_id = $1 AND s.local_order_id IS NULL`,
        [BRANCH],
      );
      const rows = await pullOnce((stillWaiting[0]?.c ?? 0) > 0);
      lastPull = Date.now();
      log(`pulled ${rows} rows of menu and staff data`);
    }

    if (wasOffline) {
      log("back online - caught up");
      wasOffline = false;
    }
  } catch (e) {
    const offline = e.offline === true || /fetch failed|ENOTFOUND|ECONNREFUSED|EAI_AGAIN|network|timeout/i.test(e.message);
    let waiting = 0;
    try {
      const r = await query(
        `SELECT count(*)::int AS c FROM public.orders o
         LEFT JOIN public.sync_pushed s ON s.local_order_id = o.id
         WHERE o.branch_id = $1 AND s.local_order_id IS NULL`,
        [BRANCH],
      );
      waiting = r[0]?.c ?? 0;
    } catch { /* the database will be back shortly */ }

    if (offline) {
      if (!wasOffline) log(`no internet - orders are safe here and go up when it returns (${waiting} waiting)`);
      wasOffline = true;
      await setStatus({ online: false, pending: waiting, error: "no internet" });
    } else {
      log(`problem: ${e.message}`);
      await setStatus({ online: true, pending: waiting, error: e.message });
    }
  }
};

// Each round is scheduled only after the previous finishes, so a slow round
// can never overlap the next and tie the database in knots.
const loop = async () => {
  await tick();
  setTimeout(loop, PUSH_EVERY_MS);
};
await loop();

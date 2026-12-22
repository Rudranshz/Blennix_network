/**
 * Checks that one device sees another device's changes, live.
 *
 *   node sync/check-realtime.mjs [http://host:8000]
 *
 * Connects the same way a phone does, subscribes to order changes, makes one
 * change, and waits for it to come back. The test row is always removed.
 *
 * Exit code 0 = live updates work. Anything else = they do not.
 *
 * This exists because live updates failed silently for weeks: every other
 * check passed while devices could not see each other at all. The gateway was
 * calling the live-updates service by a name it did not recognise, so it
 * turned every device away with "Tenant not found".
 */
import { query } from "./db.mjs";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { randomUUID } from "node:crypto";

const stack = join(dirname(fileURLToPath(import.meta.url)), "..");

// Loaded by full path, worked out from where this file sits, so the check runs
// wherever the project is installed - not only on the laptop it was written on.
const { createClient } = await import(
  pathToFileURL(join(stack, "..", "node_modules", "@supabase", "supabase-js", "dist", "index.mjs")).href
);

const readEnvFile = (file) => {
  const out = {};
  try {
    for (const line of readFileSync(join(stack, file), "utf8").split(/\r?\n/)) {
      const t = line.trim(); if (!t || t.startsWith("#") || !t.includes("=")) continue;
      const i = t.indexOf("="); out[t.slice(0, i).trim()] = t.slice(i + 1).trim().replace(/^"|"$/g, "");
    }
  } catch { /* optional file */ }
  return out;
};
const env = readEnvFile(".env");
const syncEnv = readEnvFile(".env.sync");

const URL_ = process.argv[2] || "http://localhost:8000";
const PASSWORD = syncEnv.LOCAL_PASSWORD || "demo1234";
const preferredEmail = syncEnv.CLOUD_EMAIL || "manager@blennix.com";
const userRow = (await query(
  `SELECT u.email FROM auth.users u
   JOIN public.user_roles ur ON ur.user_id = u.id
   WHERE u.email IS NOT NULL AND u.email NOT LIKE '%@local.invalid'
     AND ur.is_active = true
   ORDER BY (lower(u.email) = lower($1)) DESC, (u.email = 'demo@blennix.local') DESC
   LIMIT 1`,
  [preferredEmail],
))[0];
const EMAIL = userRow?.email || preferredEmail;

const fail = (msg) => { console.log(msg); process.exit(1); };

const supabase = createClient(URL_, env.ANON_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const { error: authErr } = await supabase.auth.signInWithPassword({ email: EMAIL, password: PASSWORD });
if (authErr) fail(`could not sign in (${EMAIL}): ${authErr.message}`);

const branch =
  (await query(`SELECT branch_id FROM public.orders WHERE branch_id IS NOT NULL LIMIT 1`))[0]?.branch_id ||
  (await query(`SELECT id AS branch_id FROM public.branches WHERE is_active = true LIMIT 1`))[0]?.branch_id;
if (!branch) fail("no branch on the local server to test with");

let got = false;
const channel = supabase.channel(`healthcheck-${randomUUID().slice(0, 8)}`)
  .on("postgres_changes", { event: "*", schema: "public", table: "orders" }, () => { got = true; });

const status = await new Promise((resolve) => {
  const timer = setTimeout(() => resolve("no answer after 20s"), 20000);
  channel.subscribe((s, err) => {
    if (["SUBSCRIBED", "CHANNEL_ERROR", "TIMED_OUT", "CLOSED"].includes(s)) {
      clearTimeout(timer); resolve(s + (err ? ` (${err.message})` : ""));
    }
  });
});

if (!String(status).startsWith("SUBSCRIBED")) {
  fail(`devices are refused: ${status}`);
}

// The server confirms a moment before the subscription is actually armed.
await new Promise((r) => setTimeout(r, 3000));

const id = randomUUID();
try {
  await query(
    `INSERT INTO public.orders (id, branch_id, status, order_type, subtotal, total)
     VALUES ($1,$2,'new','dine_in',0,0)`, [id, branch]);
  await new Promise((r) => setTimeout(r, 6000));
} finally {
  await query(`DELETE FROM public.orders WHERE id = $1`, [id]);
}

if (!got) fail("subscribed, but the change never arrived");

console.log("devices see each other's changes");
process.exit(0);

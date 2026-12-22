/**
 * Phase A sync - cloud to local.
 *
 * Copies the things a restaurant needs in order to trade (menu, prices, staff,
 * tables, recipes) from the cloud down to this laptop's server.
 *
 * It only READS from the cloud. Nothing is written there, so it cannot affect
 * the live site no matter what goes wrong here.
 *
 *   node sync/pull-from-cloud.mjs
 *
 * Credentials come from demo-stack/.env.sync, which you create. Your password
 * stays on this machine.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { execFileSync, spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const stack = join(here, "..");

// ---------------------------------------------------------------- settings
const readEnv = (file) => {
  const out = {};
  let raw = "";
  try {
    raw = readFileSync(join(stack, file), "utf8");
  } catch {
    return out;
  }
  for (const line of raw.split(/\r?\n/)) {
    const t = line.trim();
    if (!t || t.startsWith("#") || !t.includes("=")) continue;
    const i = t.indexOf("=");
    out[t.slice(0, i).trim()] = t.slice(i + 1).trim().replace(/^"|"$/g, "");
  }
  return out;
};

const local = readEnv(".env");
const sync = readEnv(".env.sync");

const CLOUD_URL = (sync.CLOUD_SUPABASE_URL || "").replace(/\/$/, "");
const CLOUD_ANON = sync.CLOUD_ANON_KEY || "";
const CLOUD_EMAIL = sync.CLOUD_EMAIL || "";
const CLOUD_PASSWORD = sync.CLOUD_PASSWORD || "";
const LOCAL_PASSWORD = sync.LOCAL_PASSWORD || "demo1234";
const LOCAL_API = "http://localhost:8000";
const LOCAL_SERVICE = local.SERVICE_ROLE_KEY || "";

if (!CLOUD_URL || !CLOUD_ANON || !CLOUD_EMAIL || !CLOUD_PASSWORD) {
  console.error("\nMissing settings. Create demo-stack/.env.sync from .env.sync.example first.\n");
  process.exit(1);
}

// Config a restaurant needs to trade. Orders and stock movements are NOT pulled:
// those belong to whichever side created them, and come later with Phase B.
const TABLES = [
  "restaurants",
  "branches",
  "profiles",
  "user_roles",
  "menu_categories",
  "menu_items",
  "ingredients",
  "recipe_ingredients",
  "prep_recipes",
  "prep_recipe_ingredients",
  "restaurant_tables",
  "payment_methods",
  "branch_settings",
];

const TEXT_ARRAY_COLS = new Set(["user_roles.permissions"]);

const sqlLiteral = (v, table = "", col = "") => {
  if (v === null || v === undefined) return "NULL";
  if (typeof v === "number") return Number.isFinite(v) ? String(v) : "NULL";
  if (typeof v === "boolean") return v ? "true" : "false";
  if (Array.isArray(v) && TEXT_ARRAY_COLS.has(`${table}.${col}`)) {
    if (v.length === 0) return "'{}'::text[]";
    return `ARRAY[${v.map((item) => sqlLiteral(item)).join(", ")}]::text[]`;
  }
  if (Array.isArray(v) || typeof v === "object") {
    return `'${JSON.stringify(v).replace(/'/g, "''")}'::jsonb`;
  }
  return `'${String(v).replace(/'/g, "''")}'`;
};

const psql = (sqlText, label) => {
  const file = join(stack, "_sync_tmp.sql");
  writeFileSync(file, sqlText, "utf8");
  execFileSync("docker", ["cp", file, "blennix-demo-db:/tmp/_sync.sql"], { stdio: "pipe" });
  const res = spawnSync(
    "docker",
    ["compose", "exec", "-T", "db", "psql", "-U", "postgres", "-d", "postgres", "-f", "/tmp/_sync.sql"],
    { cwd: stack, encoding: "utf8" },
  );
  const combined = `${res.stdout || ""}\n${res.stderr || ""}`;
  const errors = combined.split(/\r?\n/).filter((l) => l.includes("ERROR:"));
  if (errors.length) {
    console.log(`   ${label}: ${errors.length} statement(s) failed`);
    errors.slice(0, 5).forEach((e) => console.log(`     ${e}`));
  }
  return res.stdout || "";
};

// ------------------------------------------------------------------- 1. sign in
console.log("\n1. Signing in to the cloud as", CLOUD_EMAIL);
const signIn = await fetch(`${CLOUD_URL}/auth/v1/token?grant_type=password`, {
  method: "POST",
  headers: { apikey: CLOUD_ANON, "Content-Type": "application/json" },
  body: JSON.stringify({ email: CLOUD_EMAIL, password: CLOUD_PASSWORD }),
});
if (!signIn.ok) {
  console.error("   Sign-in failed. Check CLOUD_EMAIL and CLOUD_PASSWORD in .env.sync.");
  process.exit(1);
}
const { access_token: token } = await signIn.json();
console.log("   signed in");

// --------------------------------------------------------------- 2. read cloud
console.log("\n2. Reading from the cloud (read-only)");
const pulled = {};
for (const table of TABLES) {
  const res = await fetch(`${CLOUD_URL}/rest/v1/${table}?select=*`, {
    headers: { apikey: CLOUD_ANON, Authorization: `Bearer ${token}` },
  });
  if (!res.ok) {
    console.log(`   ${table.padEnd(24)} skipped (${res.status})`);
    pulled[table] = [];
    continue;
  }
  const rows = await res.json();
  pulled[table] = Array.isArray(rows) ? rows : [];
  console.log(`   ${table.padEnd(24)} ${pulled[table].length} rows`);
}

// ------------------------------------------- 3. make sure the logins exist here
// Every staff member we pulled needs an account on this server too, with the
// SAME id, or their branch and role would not line up.
console.log("\n3. Creating local logins");
const referenced = new Set();
for (const p of pulled.profiles) if (p.user_id) referenced.add(p.user_id);
for (const r of pulled.user_roles) if (r.user_id) referenced.add(r.user_id);
for (const r of pulled.restaurants) if (r.owner_user_id) referenced.add(r.owner_user_id);
for (const b of pulled.branches) if (b.manager_user_id) referenced.add(b.manager_user_id);

const emailFor = new Map();
for (const p of pulled.profiles) {
  if (p.user_id) emailFor.set(p.user_id, p.email || `${p.user_id}@local.invalid`);
}

const userRows = [...referenced].map((id) => {
  const email = emailFor.get(id) || `${id}@local.invalid`;
  return `(
    '${id}'::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    ${sqlLiteral(email)}, crypt(${sqlLiteral(LOCAL_PASSWORD)}, gen_salt('bf')),
    now(), now(), now(), '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb
  )`;
});

const userSql = `
CREATE EXTENSION IF NOT EXISTS pgcrypto;
SET session_replication_role = replica;
${userRows.length ? `
INSERT INTO auth.users (
  id, instance_id, aud, role, email, encrypted_password,
  email_confirmed_at, created_at, updated_at, raw_app_meta_data, raw_user_meta_data
) VALUES
${userRows.join(",\n")}
ON CONFLICT (id) DO UPDATE SET
  email = EXCLUDED.email,
  encrypted_password = EXCLUDED.encrypted_password,
  email_confirmed_at = now(),
  updated_at = now();
` : "-- no users to create"}
-- GoTrue reads token columns as plain text; NULLs cause 500 errors on sign-in.
UPDATE auth.users SET
  confirmation_token = COALESCE(confirmation_token, ''),
  recovery_token = COALESCE(recovery_token, ''),
  email_change = COALESCE(email_change, ''),
  email_change_token_new = COALESCE(email_change_token_new, ''),
  email_change_token_current = COALESCE(email_change_token_current, ''),
  phone_change = COALESCE(phone_change, ''),
  phone_change_token = COALESCE(phone_change_token, ''),
  reauthentication_token = COALESCE(reauthentication_token, '');
SET session_replication_role = origin;
`;
psql(userSql, "logins");
console.log(`   ${referenced.size} login(s) ready, password: ${LOCAL_PASSWORD}`);

// ------------------------------------------------------------- 4. write local
// Foreign key checks are relaxed during the load so the order of tables cannot
// break it; they are enforced again at the end.
console.log("\n4. Writing to the local server");
const parts = ["SET session_replication_role = replica;", ""];
let total = 0;

for (const table of TABLES) {
  const rows = pulled[table];
  if (!rows.length) continue;
  const cols = Object.keys(rows[0]);
  const key = table === "profiles" ? "user_id" : cols.includes("id") ? "id" : cols[0];
  const updates = cols.filter((c) => c !== key).map((c) => `${c} = EXCLUDED.${c}`);
  for (const row of rows) {
    const values = cols.map((c) => sqlLiteral(row[c], table, c)).join(", ");
    parts.push(
      `INSERT INTO public.${table} (${cols.join(", ")}) VALUES (${values})` +
        (updates.length ? ` ON CONFLICT (${key}) DO UPDATE SET ${updates.join(", ")};` : " ON CONFLICT DO NOTHING;"),
    );
    total++;
  }
  parts.push("");
}
parts.push("SET session_replication_role = origin;");
psql(parts.join("\n"), "data");
console.log(`   ${total} rows written`);

// ------------------------------------------------------------------ 5. verify
console.log("\n5. Checking what the local server now holds");
const counts = psql(
  `SELECT 'menu_items' AS t, count(*) FROM public.menu_items
   UNION ALL SELECT 'restaurant_tables', count(*) FROM public.restaurant_tables
   UNION ALL SELECT 'profiles', count(*) FROM public.profiles
   UNION ALL SELECT 'user_roles', count(*) FROM public.user_roles
   UNION ALL SELECT 'auth.users', count(*) FROM auth.users;`,
  "verify",
);
console.log(counts.split("\n").filter((l) => l.trim()).slice(0, 10).join("\n"));

console.log(`
Done. Your real menu and staff are now on the local server.

Sign in on the phone with any of your real email addresses and the password:
   ${LOCAL_PASSWORD}

That password applies to the LOCAL server only. Cloud passwords are never
readable, so a local one is set instead.

Nothing was written to the cloud.
`);

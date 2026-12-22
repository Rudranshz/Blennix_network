/**
 * Loads a browser export of the live site into the local server.
 *
 * The export is produced in Chrome, using the session you are already signed in
 * with, so no password is needed anywhere. This script only writes to the local
 * server - it never touches the cloud.
 *
 *   node sync/load-cloud-export.mjs "C:\\Users\\<you>\\Downloads\\blennix-cloud-export.json"
 */
import { readFileSync, writeFileSync } from "node:fs";
import { execFileSync, spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const stack = join(here, "..");
const LOCAL_PASSWORD = "demo1234";

const file = process.argv[2];
if (!file) {
  console.error("\nGive the path to the export file, for example:");
  console.error('  node sync/load-cloud-export.mjs "C:\\\\Users\\\\me\\\\Downloads\\\\blennix-cloud-export.json"\n');
  process.exit(1);
}

let data;
try {
  data = JSON.parse(readFileSync(file, "utf8"));
} catch (e) {
  console.error("\nCould not read that file:", e.message, "\n");
  process.exit(1);
}

// Order matters only for readability - foreign keys are relaxed during the load.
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

const lit = (v, table = "", col = "") => {
  if (v === null || v === undefined) return "NULL";
  if (typeof v === "number") return Number.isFinite(v) ? String(v) : "NULL";
  if (typeof v === "boolean") return v ? "true" : "false";
  if (Array.isArray(v) && TEXT_ARRAY_COLS.has(`${table}.${col}`)) {
    if (v.length === 0) return "'{}'::text[]";
    return `ARRAY[${v.map((item) => lit(item)).join(", ")}]::text[]`;
  }
  if (Array.isArray(v) || typeof v === "object") return `'${JSON.stringify(v).replace(/'/g, "''")}'::jsonb`;
  return `'${String(v).replace(/'/g, "''")}'`;
};

const psql = (sqlText, label) => {
  const tmp = join(stack, "_sync_tmp.sql");
  writeFileSync(tmp, sqlText, "utf8");
  execFileSync("docker", ["cp", tmp, "blennix-demo-db:/tmp/_sync.sql"], { stdio: "pipe" });
  const res = spawnSync(
    "docker",
    ["compose", "exec", "-T", "db", "psql", "-U", "postgres", "-d", "postgres", "-f", "/tmp/_sync.sql"],
    { cwd: stack, encoding: "utf8" },
  );
  const combined = `${res.stdout || ""}\n${res.stderr || ""}`;
  const errs = combined.split(/\r?\n/).filter((l) => l.includes("ERROR:"));
  if (errs.length) {
    console.log(`   ${label}: ${errs.length} statement(s) failed`);
    errs.slice(0, 5).forEach((e) => console.log("     " + e));
  }
  return res.stdout || "";
};

console.log("\n1. What the export contains");
for (const t of TABLES) {
  const n = Array.isArray(data[t]) ? data[t].length : 0;
  console.log(`   ${t.padEnd(24)} ${n}`);
}

// ---- logins -------------------------------------------------------------
// Every staff member needs an account here with the SAME id as in the cloud, or
// their role and branch would not line up.
console.log("\n2. Creating logins on the local server");
const ids = new Set();
const emailFor = new Map();
for (const p of data.profiles || []) {
  if (!p.user_id) continue;
  ids.add(p.user_id);
  emailFor.set(p.user_id, p.email || `${p.user_id}@local.invalid`);
}
for (const r of data.user_roles || []) if (r.user_id) ids.add(r.user_id);
for (const r of data.restaurants || []) if (r.owner_user_id) ids.add(r.owner_user_id);
for (const b of data.branches || []) if (b.manager_user_id) ids.add(b.manager_user_id);

const rows = [...ids].map(
  (id) => `('${id}'::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   ${lit(emailFor.get(id) || `${id}@local.invalid`)}, crypt(${lit(LOCAL_PASSWORD)}, gen_salt('bf')),
   now(), now(), now(), '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb)`,
);

psql(
  `CREATE EXTENSION IF NOT EXISTS pgcrypto;
SET session_replication_role = replica;
${rows.length ? `INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password,
  email_confirmed_at, created_at, updated_at, raw_app_meta_data, raw_user_meta_data)
VALUES
${rows.join(",\n")}
ON CONFLICT (id) DO UPDATE SET email = EXCLUDED.email,
  encrypted_password = EXCLUDED.encrypted_password, email_confirmed_at = now(), updated_at = now();` : "-- none"}
-- The login service reads these columns as plain text, so leaving them empty
-- (NULL) makes every sign-in fail with a server error. Accounts the service
-- creates itself use blank strings, so match that.
UPDATE auth.users SET
  confirmation_token = COALESCE(confirmation_token, ''),
  recovery_token = COALESCE(recovery_token, ''),
  email_change = COALESCE(email_change, ''),
  email_change_token_new = COALESCE(email_change_token_new, ''),
  email_change_token_current = COALESCE(email_change_token_current, ''),
  phone_change = COALESCE(phone_change, ''),
  phone_change_token = COALESCE(phone_change_token, ''),
  reauthentication_token = COALESCE(reauthentication_token, '');
SET session_replication_role = origin;`,
  "logins",
);
console.log(`   ${ids.size} login(s) ready`);

// ---- the data -----------------------------------------------------------
console.log("\n3. Writing the data");
const parts = ["SET session_replication_role = replica;", ""];
let total = 0;
for (const t of TABLES) {
  const list = data[t];
  if (!Array.isArray(list) || !list.length) continue;
  const cols = Object.keys(list[0]);
  const key = t === "profiles" ? "user_id" : cols.includes("id") ? "id" : cols[0];
  const sets = cols.filter((c) => c !== key).map((c) => `${c} = EXCLUDED.${c}`);
  for (const row of list) {
    parts.push(
      `INSERT INTO public.${t} (${cols.join(", ")}) VALUES (${cols.map((c) => lit(row[c], t, c)).join(", ")})` +
        (sets.length ? ` ON CONFLICT (${key}) DO UPDATE SET ${sets.join(", ")};` : " ON CONFLICT DO NOTHING;"),
    );
    total++;
  }
}
parts.push("SET session_replication_role = origin;");
psql(parts.join("\n"), "data");
console.log(`   ${total} rows written`);

// ---- result -------------------------------------------------------------
console.log("\n4. The local server now holds");
const out = psql(
  `SELECT 'dishes' AS what, count(*) FROM public.menu_items
   UNION ALL SELECT 'tables', count(*) FROM public.restaurant_tables
   UNION ALL SELECT 'staff', count(*) FROM public.profiles
   UNION ALL SELECT 'logins', count(*) FROM auth.users;`,
  "verify",
);
console.log(out.split("\n").filter((l) => l.trim()).slice(0, 8).join("\n"));

console.log(`
Sign in on the phone with any real email from your live site.
Password on the LOCAL server: ${LOCAL_PASSWORD}
Nothing was written to the cloud.
`);

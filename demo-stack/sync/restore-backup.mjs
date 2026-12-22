/**
 * Puts a backup back, without using Docker at all.
 *
 *   node sync/restore-backup.mjs --schema                 (the structure)
 *   node sync/restore-backup.mjs C:\blennix-backups\blennix-....sql   (the data)
 *
 *   --dry-run     do everything, then roll it back. Nothing is changed. This
 *                 is the way to REHEARSE a restore, including against the
 *                 live database, and it is how you check a backup is sound.
 *   --db <name>   work on another database instead of the live one.
 *   --create      create that database first if it does not exist.
 *   --drop        drop it afterwards (only with --db, never the live one).
 *
 * ORDER MATTERS ON A REBUILD
 * The structure refers to auth.users, which the login service creates when it
 * first starts. So a rebuild from nothing is: INSTALL.ps1 (it starts the
 * database and the login service, then loads the structure), and then the
 * newest data file from here. Loading the structure into a truly empty
 * database skips every table that points at a login, and says so.
 *
 * A full restore onto an empty database is the two steps in order: --schema,
 * then the newest data file.
 *
 * It connects straight to the database on port 54322, for the same reason
 * sync/backup.mjs does: "docker exec" and "docker run" have both been measured
 * hanging for ever on this stack. A restore is exactly the moment you cannot
 * afford a tool that hangs.
 */
import pg from "pg";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const stack = join(dirname(fileURLToPath(import.meta.url)), "..");

const env = {};
for (const line of readFileSync(join(stack, ".env"), "utf8").split(/\r?\n/)) {
  const t = line.trim();
  if (!t || t.startsWith("#") || !t.includes("=")) continue;
  const i = t.indexOf("=");
  env[t.slice(0, i).trim()] = t.slice(i + 1).trim();
}

const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const valueOf = (name) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : null;
};

const dryRun = flag("--dry-run");
const liveDb = env.POSTGRES_DB || "postgres";
const target = valueOf("--db") || liveDb;
const file = args.find((a) => !a.startsWith("--") && a !== target);
if (dryRun && !file) {
  console.error("\n--dry-run needs a backup file to rehearse.\n");
  process.exit(1);
}
const wantSchema = flag("--schema");

if (!wantSchema && !file) {
  console.error("\nGive --schema, or the path to a backup file.\n");
  process.exit(1);
}
if ((flag("--drop") || flag("--create")) && target === liveDb) {
  console.error("\nRefusing to create or drop the live database.\n");
  process.exit(1);
}

const connect = (database) =>
  new pg.Pool({
    host: "localhost",
    port: Number(env.POSTGRES_PORT || 54322),
    user: "postgres",
    password: env.POSTGRES_PASSWORD,
    database,
    max: 2,
    connectionTimeoutMillis: 10_000,
    statement_timeout: 10 * 60_000,
  });

const say = (m) => console.log(m);

// ---- optionally make a throwaway database -------------------------------
if (flag("--create")) {
  const admin = connect(liveDb);
  const exists = await admin.query(`SELECT 1 FROM pg_database WHERE datname = $1`, [target]);
  if (exists.rows.length === 0) {
    await admin.query(`CREATE DATABASE "${target}"`);
    say(`created database ${target}`);
  } else {
    say(`database ${target} already exists`);
  }
  await admin.end();
}

const db = connect(target);
say(`working on database: ${target}`);

try {
  // ---- the structure ----------------------------------------------------
  if (wantSchema) {
    const hasAuth = await db.query(
      `SELECT 1 FROM information_schema.tables WHERE table_schema = 'auth' AND table_name = 'users'`
    );
    if (hasAuth.rows.length === 0) {
      say("");
      say("  auth.users does not exist in this database.");
      say("  The structure cannot load without it: most tables point at a login.");
      say("  Start the database and the login service first - that is what");
      say("  INSTALL.ps1 does, in that order - and then load the structure.");
      await db.end();
      process.exit(1);
    }

    const schemaFile = join(stack, "schema.sql");
    const sql = readFileSync(schemaFile, "utf8");
    say(`loading the structure from schema.sql (${Math.round(sql.length / 1024)} KB)...`);

    // The roles the app's grants refer to exist on the live server already,
    // but not necessarily on a throwaway one.
    for (const role of ["anon", "authenticated", "service_role", "authenticator", "supabase_admin", "supabase_auth_admin"]) {
      await db.query(`DO $do$ BEGIN
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '${role}') THEN
          CREATE ROLE "${role}" NOLOGIN;
        END IF;
      END $do$;`);
    }

    // A schema dump is full of statements that fail harmlessly when something
    // already exists, so they are run one at a time: one of those must not be
    // able to abort the rest. Splitting on semicolons is not enough, though -
    // this file has 44 function bodies written as $$ ... $$, and those bodies
    // contain their own semicolons. Cutting there produces half a function and
    // a pile of nonsense errors, so the split understands quoting.
    const statements = splitSql(sql);
    say(`  ${statements.length} statements to apply`);

    let ok = 0;
    const failures = [];
    for (const s of statements) {
      try {
        await db.query(s);
        ok++;
      } catch (e) {
        failures.push(`${e.message} :: ${s.slice(0, 70).replace(/\s+/g, " ")}`);
      }
    }
    const tables = await db.query(
      `SELECT count(*)::int AS c FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'`
    );
    say(`  ${ok} statements applied, ${failures.length} skipped, ${tables.rows[0].c} tables now`);

    // "Already exists" is the normal, harmless kind of failure here. Anything
    // else is worth seeing, and hiding it is how a restore looks successful
    // and is not.
    const real = failures.filter((f) => !/already exists|duplicate/i.test(f));
    if (real.length) {
      say(`  ${real.length} of those were NOT "already exists":`);
      real.slice(0, 8).forEach((f) => say("    " + f));
    }
    if (tables.rows[0].c < 25) {
      say("  too few tables - the structure did not load properly");
      process.exitCode = 1;
    }
  }

  // ---- the data ---------------------------------------------------------
  if (file) {
    const sql = readFileSync(file, "utf8");
    const lines = sql.split(/\r?\n/);
    const inserts = lines.filter((l) => l.startsWith("INSERT INTO") || l.startsWith("SELECT setval"));
    say(`loading ${inserts.length} rows from ${file}...`);

    await db.query("BEGIN");
    await db.query("SET session_replication_role = replica");
    let done = 0;
    const failures = [];
    for (const stmt of inserts) {
      try {
        await db.query(stmt);
        done++;
      } catch (e) {
        failures.push(`${e.message} :: ${stmt.slice(0, 80)}`);
      }
    }
    await db.query("SET session_replication_role = DEFAULT");
    if (failures.length) {
      await db.query("ROLLBACK");
      say(`  ${failures.length} statement(s) failed - nothing was changed. First few:`);
      failures.slice(0, 5).forEach((f) => say("    " + f));
      process.exitCode = 1;
    } else if (dryRun) {
      await db.query("ROLLBACK");
      say(`  ${done} statements all applied cleanly, then rolled back`);
      say("  this backup is sound, and nothing was changed");
    } else {
      await db.query("COMMIT");
      say(`  ${done} statements applied`);
    }
  }

  // ---- what is there now ------------------------------------------------
  const counts = await db.query(`
    SELECT 'menu_items' AS t, count(*)::int AS n FROM public.menu_items
    UNION ALL SELECT 'orders', count(*)::int FROM public.orders
    UNION ALL SELECT 'order_items', count(*)::int FROM public.order_items
    UNION ALL SELECT 'restaurant_tables', count(*)::int FROM public.restaurant_tables
    UNION ALL SELECT 'profiles', count(*)::int FROM public.profiles
    UNION ALL SELECT 'auth.users', count(*)::int FROM auth.users
    ORDER BY 1`).catch((e) => ({ rows: [{ t: "could not count", n: e.message }] }));
  say("");
  for (const r of counts.rows) say(`  ${String(r.t).padEnd(20)} ${r.n}`);

  const seq = await db.query(
    `SELECT last_value FROM pg_sequences WHERE schemaname='public' AND sequencename='orders_order_number_seq'`
  ).catch(() => ({ rows: [] }));
  if (seq.rows.length) say(`  ${"bill number at".padEnd(20)} ${seq.rows[0].last_value}`);

  await db.end();
} catch (e) {
  say(`RESTORE FAILED: ${e.message}`);
  try { await db.end(); } catch { }
  process.exit(1);
}

// ---- optionally throw the rehearsal database away -----------------------
if (flag("--drop")) {
  const admin = connect(liveDb);
  await admin.query(`SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = $1`, [target]);
  await admin.query(`DROP DATABASE IF EXISTS "${target}"`);
  await admin.end();
  say(`\ndropped the rehearsal database ${target}`);
}

// Splits SQL into statements, respecting '...' strings, $tag$ ... $tag$ bodies,
// -- line comments and /* */ block comments. Anything less mangles a schema
// dump that contains functions.
function splitSql(text) {
  const out = [];
  let buf = "";
  let i = 0;
  while (i < text.length) {
    const c = text[i];
    const next2 = text.slice(i, i + 2);

    if (c === "'") {                                  // '...' with '' escapes
      let j = i + 1;
      while (j < text.length) {
        if (text[j] === "'" && text[j + 1] === "'") { j += 2; continue; }
        if (text[j] === "'") { j++; break; }
        j++;
      }
      buf += text.slice(i, j); i = j; continue;
    }
    if (c === '"') {                                  // "identifier"
      let j = text.indexOf('"', i + 1);
      j = j < 0 ? text.length : j + 1;
      buf += text.slice(i, j); i = j; continue;
    }
    if (next2 === "--") {                             // line comment
      let j = text.indexOf("\n", i);
      j = j < 0 ? text.length : j;
      buf += text.slice(i, j); i = j; continue;
    }
    if (next2 === "/*") {                             // block comment
      let j = text.indexOf("*/", i + 2);
      j = j < 0 ? text.length : j + 2;
      buf += text.slice(i, j); i = j; continue;
    }
    if (c === "$") {                                  // $tag$ ... $tag$
      const m = /^\$[A-Za-z_0-9]*\$/.exec(text.slice(i));
      if (m) {
        const tag = m[0];
        const close = text.indexOf(tag, i + tag.length);
        const j = close < 0 ? text.length : close + tag.length;
        buf += text.slice(i, j); i = j; continue;
      }
    }
    if (c === ";") { out.push(buf); buf = ""; i++; continue; }

    buf += c; i++;
  }
  if (buf.trim()) out.push(buf);

  // Each chunk arrives with the comment block pg_dump writes above the
  // statement, so a chunk starts "-- Name: orders; Type: TABLE ...". Dropping
  // anything that starts with "--" would therefore throw away nearly every
  // statement in the file - 26 of the 31 tables, in this schema. Strip the
  // leading comment lines instead, and drop only what is left empty.
  const stripLeadingComments = (x) => {
    const lines = x.split("\n");
    let k = 0;
    while (k < lines.length && (lines[k].trim() === "" || lines[k].trim().startsWith("--"))) k++;
    return lines.slice(k).join("\n").trim();
  };

  return out.map(stripLeadingComments).filter((x) => x.length > 0);
}

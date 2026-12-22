/**
 * Backs up the shop's data, without using Docker at all.
 *
 *   node sync/backup.mjs <folder>
 *
 * WHY IT DOES NOT USE pg_dump
 * pg_dump lives inside the database container, so reaching it means either
 * "docker exec" or "docker run". Both have been measured hanging for ever on
 * this stack, with no error and no timeout, while the five running containers
 * carried on serving the app perfectly: Docker Desktop loses the ability to
 * start new containers, and only a restart of Docker Desktop brings it back.
 * A nightly backup that silently never finishes is worse than no backup,
 * because nobody notices for months.
 *
 * So this talks straight to the running database on port 54322 - the same
 * connection the sync worker has used reliably for weeks - and writes plain
 * SQL that any Postgres can replay.
 *
 * WHAT IS IN THE FILE
 * The data, not the structure. The structure is schema.sql, which ships in
 * the install kit and changes only when the app changes. A full restore is
 * therefore: schema.sql, then the newest file from here. Both steps are in
 * sync/restore-backup.mjs, which also needs no Docker.
 *
 * Every row is written as an INSERT that hands Postgres the row as JSON and
 * lets Postgres convert it. That is deliberate: it removes all hand-written
 * quoting of dates, numbers, arrays, json and enums, which is where a
 * home-made dump usually corrupts itself quietly.
 */
import { query, pool } from "./db.mjs";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";

const dir = process.argv[2];
if (!dir) {
  console.error("\nGive the folder to write into:  node sync/backup.mjs C:\\blennix-backups\n");
  process.exit(1);
}

// Logins live in the auth schema. Only these two are needed to sign in again;
// the rest of that schema is sessions and tokens, which are disposable.
const AUTH_TABLES = ["users", "identities"];
const CHUNK = 2000;

// Local time, not UTC. A 4am backup in India labelled 22:30 of the previous
// day is how someone restores the wrong night.
const pad = (n) => String(n).padStart(2, "0");
const now = new Date();
const stamp = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}_${pad(now.getHours())}${pad(now.getMinutes())}`;

const head = [];   // the comments at the top
const data = [];   // the rows themselves
const summary = [];
let grandTotal = 0;

try {
  const publicTables = (await query(
    `SELECT table_name FROM information_schema.tables
      WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
      ORDER BY table_name`
  )).map((r) => r.table_name);

  if (publicTables.length === 0) throw new Error("no tables found - is this the right database?");

  const targets = [
    ...publicTables.map((t) => ({ schema: "public", table: t })),
    ...AUTH_TABLES.map((t) => ({ schema: "auth", table: t })),
  ];

  head.push("-- Blennix shop server - data backup");
  head.push(`-- taken ${now.toString()}`);
  head.push("--");
  head.push("-- To restore:  node sync/restore-backup.mjs --schema");
  head.push("--              node sync/restore-backup.mjs <this file>");
  head.push("--");
  head.push("-- Triggers and foreign keys are held back during the load, so the order");
  head.push("-- of the tables below does not matter and stock is not recalculated.");

  for (const { schema, table } of targets) {
    const qualified = `${schema}.${table}`;

    let exists = true;
    if (schema === "auth") {
      const r = await query(
        `SELECT 1 FROM information_schema.tables WHERE table_schema = $1 AND table_name = $2`,
        [schema, table]
      );
      exists = r.length > 0;
    }
    if (!exists) continue;

    // Generated columns cannot be written to: auth.users.confirmed_at,
    // auth.identities.email and two on purchase_orders are computed by
    // Postgres from other columns. Handing them back on restore fails with
    // "cannot insert a non-DEFAULT value", so the INSERT names the columns it
    // may write rather than relying on SELECT *. A rehearsal of this very
    // backup is what found it - all 13 logins would have failed to come back.
    const cols = (await query(
      `SELECT column_name FROM information_schema.columns
        WHERE table_schema = $1 AND table_name = $2 AND is_generated <> 'ALWAYS'
        ORDER BY ordinal_position`,
      [schema, table]
    )).map((r) => `"${r.column_name}"`);
    if (cols.length === 0) continue;
    const colList = cols.join(", ");

    const n = Number((await query(`SELECT count(*)::int AS c FROM ${qualified}`))[0].c);
    summary.push(`--   ${qualified.padEnd(34)} ${n}`);
    grandTotal += n;
    if (n === 0) continue;

    data.push(`-- ${qualified}  (${n} rows)`);
    for (let offset = 0; offset < n; offset += CHUNK) {
      // ctid gives a stable order on any table, with or without a primary key.
      const rows = await query(
        `SELECT coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb)::text AS j
           FROM (SELECT * FROM ${qualified} ORDER BY ctid LIMIT ${CHUNK} OFFSET ${offset}) t`
      );
      const batch = JSON.parse(rows[0].j);
      for (const row of batch) {
        const lit = JSON.stringify(row).replace(/'/g, "''");
        data.push(
          `INSERT INTO ${qualified} (${colList}) SELECT ${colList} FROM jsonb_populate_record(NULL::${qualified}, '${lit}'::jsonb) ON CONFLICT DO NOTHING;`
        );
      }
    }
    data.push("");
  }

  // Bill numbers come from a sequence. Restore the data without this and the
  // next order reuses a number that is already on a printed bill.
  const seqs = await query(
    `SELECT schemaname, sequencename, last_value FROM pg_sequences
      WHERE schemaname = 'public' AND last_value IS NOT NULL
      ORDER BY sequencename`
  );
  if (seqs.length) {
    data.push("-- counters (bill numbers and the like)");
    for (const s of seqs) {
      data.push(`SELECT setval('${s.schemaname}.${s.sequencename}', ${s.last_value}, true);`);
      summary.push(`--   ${(s.schemaname + "." + s.sequencename).padEnd(34)} at ${s.last_value}`);
    }
    data.push("");
  }

  // One clean order: the comments, then what is inside, then the rows.
  const body = [
    ...head,
    "--",
    "-- what this file contains:",
    ...summary,
    "--",
    "",
    "BEGIN;",
    "SET session_replication_role = replica;",
    "",
    ...data,
    "SET session_replication_role = DEFAULT;",
    "COMMIT;",
  ].join("\n") + "\n";

  mkdirSync(dir, { recursive: true });
  const file = join(dir, `blennix-${stamp}.sql`);
  writeFileSync(file, body, "utf8");

  const kb = Math.round(Buffer.byteLength(body) / 1024);
  console.log(`${file}|${grandTotal}|${kb}`);
  await pool.end();
  process.exit(0);
} catch (e) {
  console.error(`BACKUP FAILED: ${e.message}`);
  try { await pool.end(); } catch { }
  process.exit(1);
}

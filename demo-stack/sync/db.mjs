/**
 * Talks to the local database directly on port 54322.
 *
 * The earlier scripts ran every query through "docker compose exec", which
 * starts a new process each time. Under a loop those piled up, jammed Docker
 * and froze the sync worker. A direct connection is both faster and stable.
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

export const pool = new pg.Pool({
  host: "localhost",
  port: Number(env.POSTGRES_PORT || 54322),
  user: "postgres",
  password: env.POSTGRES_PASSWORD,
  database: env.POSTGRES_DB || "postgres",
  max: 4,
  idleTimeoutMillis: 30_000,
  connectionTimeoutMillis: 10_000,
  // A query that cannot finish is a bug, not something to wait forever on.
  statement_timeout: 30_000,
});

export const query = async (text, params) => (await pool.query(text, params)).rows;

export const one = async (text, params) => {
  const rows = await query(text, params);
  return rows.length ? rows[0] : null;
};

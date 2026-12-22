# Verification runbook (Netlify)

I could not execute any of this: the sandbox I run in has no npm registry access
and no Docker. Everything below is for you to run; paste results back and I will
fix what they show.

---

## ⚠ Read first: HTTPS → HTTP mixed content

Netlify serves the app over **HTTPS**. The store box, as currently configured,
speaks plain **HTTP** on `http://<lan-ip>:8000`.

Browsers block an HTTPS page from calling an HTTP endpoint (active mixed
content). There is no user override for `fetch`. **A till loading the app from
Netlify cannot talk to the box over HTTP.**

This is a design miss on my side. Three ways out, best first:

| | Approach | Cost |
|---|---|---|
| **1** | Give the box a real TLS cert: a public DNS name per store (`store-01.pos.yourdomain.com`) with an **A record pointing at its private LAN IP**, and a Let's Encrypt cert issued via **DNS-01** challenge — which needs no inbound internet to the box. Caddy automates renewal. | Needs a domain + DNS API token |
| **2** | Serve the app **from the box over HTTP** instead of Netlify. Origin becomes HTTP, so HTTP calls are fine. | Reintroduces "dead box = app will not load", which the runtime-config change existed to solve |
| **3** | Self-signed cert + install the root CA on every device. | Painful on iOS/Android; per-device manual step |

**Do not attempt step 5 below until this is decided.** Steps 1–4 are unaffected.

---

## 1. Build verification — let Netlify do it  (~5 min)

You do not need a local install. Netlify's Deploy Preview *is* the typecheck and
build.

```bash
git checkout -b feat/local-first
git add -A && git commit -m "Local-first foundation: in-store stack + backend resolution"
git push -u origin feat/local-first
```

Open the Deploy Preview build log in Netlify.

- [ ] Build succeeds
- [ ] No errors naming `backend.ts`, `useBackendStatus.tsx`, `BackendIndicator.tsx`, `client.ts`, `AppLayout.tsx`

I added **no new dependencies**, so install behaviour should be identical to your
current builds.

> If the build fails on `npm ci` complaining that `package-lock.json` is out of
> sync — that is pre-existing, not mine. This repo carries `bun.lockb`,
> `bun.lock` *and* a stale `package-lock.json`. Whichever your current builds
> use already works; nothing I changed affects it.

**Do not merge to production until step 2 passes.**

## 2. Confirm nothing changed for existing users  ← the critical one  (~5 min)

Open the **Deploy Preview URL**. This is a normal cloud device — it must behave
exactly as production does today.

- [ ] Log in normally → works against Supabase Cloud
- [ ] You are **not** logged out (cloud keeps supabase-js's default storage key)
- [ ] No connection indicator appears anywhere
- [ ] Billing / Tables / Active Orders / Kitchen Display behave as before

In DevTools console:

```js
localStorage.getItem("blennix.store_config.v1")   // must be null
```

If any of these fail, stop. The local-first path has leaked into the cloud path
and must not ship.

### Netlify environment variables

**Do not add `VITE_LOCAL_SUPABASE_*` in Netlify.** Store config is per-device
runtime state now, not build-time. Setting them site-wide would point every
visitor — including remote owners and super admins — at a LAN IP they cannot
reach.

Note your `.env` is committed and not gitignored, so Netlify builds read it
unless overridden in the UI. That is pre-existing behaviour; I did not change it.

## 3. Apply the migration  (~2 min)

Additive only: one new table, no change to any existing object. With zero rows,
every store keeps its current backend.

Prefer a **staging Supabase project** if you have one. Against production it is
still safe — nothing reads this table unless a device is provisioned.

```bash
supabase db push     # or paste into the SQL editor
```

`supabase/migrations/20260901090000_store_backend_mode.sql`

```sql
select * from public.store_backend_mode;               -- empty
select policyname from pg_policies
  where tablename = 'store_backend_mode';              -- 3 rows
```

## 4. Bring up the in-store stack  (~30 min, needs Docker)

Never executed. Expect to debug.

```bash
cd local-stack
cp .env.example .env
node scripts/gen-keys.mjs               # paste output into .env
# edit .env: API_EXTERNAL_URL / SITE_URL → the box's LAN address
./scripts/build-schema.sh
./scripts/render-kong.sh
docker compose up -d && docker compose ps
```

From another machine on the same WiFi:

```bash
curl -i http://<box-lan-ip>:8000/rest/v1/ -H "apikey: <ANON_KEY>"   # expect 200
```

Likely snags:

- Image tags are pinned but unverified **against each other**
- `REALTIME_ENC_KEY` must be exactly 16 bytes of hex
- Windows Firewall blocks inbound 8000/80 until allowed
- Your 40 migrations replay into an empty Postgres here for the first time.
  Several reference seeded Blennix accounts and `auth.users` rows that will not
  exist yet — expect failures needing either ordering fixes or a seed step.

Send me `docker compose logs` and I will work through them.

## 5. Provision a till — BLOCKED until TLS is decided

See the mixed-content section above.

Once resolved:

```bash
node scripts/gen-provisioning-url.mjs https://<your-site> <branch-uuid>
```

- [ ] `?store=` disappears from the address bar
- [ ] Indicator reads "Store server"
- [ ] Place an order, confirm it lands locally:
      `docker exec blennix-db psql -U postgres -c "select order_number,total from orders order by created_at desc limit 3;"`

## 6. Failover drill  (~5 min, after 5)

```sql
-- in the CLOUD database
insert into public.store_backend_mode (branch_id, mode, reason)
values ('<branch-uuid>', 'cloud', 'failover drill');
```

- [ ] Within ~30s the till offers "switched to a different backend / Reload"
- [ ] After reload the indicator reads "Cloud"
- [ ] Revert to `'local'` → prompt returns → back on the box
- [ ] `docker compose stop` → till shows "Store server not responding" and does
      **not** silently move to cloud. That refusal is the design working.

---

## Not built yet — do not expect these

- Nothing syncs between local and cloud (that is the sync worker, next phase)
- `current_stock` still uses absolute read-modify-writes; it will diverge
- `order_number` / `po_number` will collide across nodes
- No manager-facing failover UI — step 6 is raw SQL for now
- No service worker, so an offline device cannot cold-boot the app

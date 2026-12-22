# Demo B — the app running on a local server, with no internet

Everything here runs on this laptop. Nothing is published or uploaded anywhere.

**Your laptop's address on the WiFi: `192.168.1.6`** (if your WiFi changes, run
`ipconfig` and use the IPv4 address).

Run every command in **PowerShell**, from the project folder:

```powershell
cd D:\Dines\dinesmart-hub-main
```

---

## Step 0 — Docker (wait for this)

Install Docker Desktop, keep **Use WSL 2** ticked, restart if asked. Then check:

```powershell
docker version
```

If that prints version numbers, you are ready. **Leave Docker Desktop running.**

---

## Step 1 — Start the database and login service (3 min)

```powershell
cd demo-stack
docker compose up -d db auth
docker compose ps
```

First run downloads about 1.5 GB. Wait until `db` shows **healthy**.

The login service must start **before** the next step, because it creates the
tables that user accounts live in.

---

## Step 2 — Copy your schema from Supabase (5 min)

You need your Supabase database password: **Dashboard → Project Settings →
Database**. If you do not know it, use **Reset database password** there.

Replace `YOURPASSWORD` below and run it. **Type it in yourself — do not send it
to me.**

```powershell
docker run --rm -v "${PWD}:/out" supabase/postgres:15.8.1.060 `
  pg_dump "postgresql://postgres:YOURPASSWORD@db.zkmtqgbbnilwmurovarc.supabase.co:5432/postgres" `
  --schema=public --schema-only --no-owner --file=/out/schema.sql
```

Check it worked:

```powershell
(Get-Item schema.sql).Length
```

A number in the hundreds of thousands is right. If it failed, the password is
usually the reason.

---

## Step 3 — Copy the menu and tables (5 min)

Same password. This takes only the data the demo needs.

```powershell
docker run --rm -v "${PWD}:/out" supabase/postgres:15.8.1.060 `
  pg_dump "postgresql://postgres:YOURPASSWORD@db.zkmtqgbbnilwmurovarc.supabase.co:5432/postgres" `
  --data-only --no-owner `
  --table=public.restaurants --table=public.branches `
  --table=public.menu_categories --table=public.menu_items `
  --table=public.ingredients --table=public.recipe_ingredients `
  --table=public.restaurant_tables --table=public.payment_methods `
  --file=/out/data.sql
```

---

## Step 4 — Load it into the local database (3 min)

```powershell
docker cp schema.sql blennix-demo-db:/tmp/schema.sql
docker cp data.sql   blennix-demo-db:/tmp/data.sql
docker cp grants.sql blennix-demo-db:/tmp/grants.sql

docker compose exec -T db psql -U postgres -d postgres -f /tmp/schema.sql
docker compose exec -T db psql -U postgres -d postgres -c "SET session_replication_role = replica;" -f /tmp/data.sql
docker compose exec -T db psql -U postgres -d postgres -f /tmp/grants.sql
```

Some red warnings during the schema load are normal (things that already exist).
What matters is the check below.

```powershell
docker compose exec -T db psql -U postgres -d postgres -c "select count(*) as menu_items from public.menu_items; select count(*) as tables from public.restaurant_tables;"
```

Both counts should be greater than zero.

---

## Step 5 — Start the rest of the server (2 min)

```powershell
docker compose up -d
docker compose ps
```

All five containers should be running. Then check the API answers:

```powershell
curl.exe -s -o NUL -w "%{http_code}`n" "http://localhost:8000/rest/v1/menu_items?select=id&limit=1" -H "apikey: ANON_KEY_HERE"
```

`200` means the local server is working. (The key is in `demo-stack\.env` as
`ANON_KEY`.)

---

## Step 6 — Create a login for the demo (3 min)

This creates a user **on the local server only**.

```powershell
$env:SRV = (Get-Content .env | Select-String '^SERVICE_ROLE_KEY=').ToString().Split('=')[1]
$body = '{"email":"demo@blennix.local","password":"demo1234","email_confirm":true}'
$u = Invoke-RestMethod -Method Post -Uri "http://localhost:8000/auth/v1/admin/users" `
  -Headers @{ apikey = $env:SRV; Authorization = "Bearer $env:SRV"; "Content-Type" = "application/json" } -Body $body
"New user id: " + $u.id
```

Now give that user a profile, a manager role and a branch. Replace `USERID` with
the id printed above, and `BRANCHID` with your branch id
(`d65c28f6-fcae-4de8-8834-e1d7dbe88a32`):

```powershell
docker compose exec -T db psql -U postgres -d postgres -c "insert into public.profiles (user_id, full_name, email, pos_pin, is_active) values ('USERID','Demo Manager','demo@blennix.local','1234',true) on conflict (user_id) do nothing; insert into public.user_roles (user_id, role, branch_id, is_active) values ('USERID','branch_manager','BRANCHID',true);"
```

---

## Step 7 — Point the app at the local server (2 min)

Create a file called **`.env.local`** in the project root (not in demo-stack)
with these two lines. Use the `ANON_KEY` value from `demo-stack\.env`:

```
VITE_SUPABASE_URL=http://192.168.1.6:8000
VITE_SUPABASE_PUBLISHABLE_KEY=PASTE_ANON_KEY_HERE
```

This file is read instead of `.env`, and only on this laptop. Your live site is
not affected in any way.

---

## Step 8 — Let your phone reach the laptop (1 min)

In an **Administrator** PowerShell:

```powershell
netsh advfirewall firewall add rule name="Blennix demo 8000" dir=in action=allow protocol=TCP localport=8000
netsh advfirewall firewall add rule name="Blennix demo 8080" dir=in action=allow protocol=TCP localport=8080
```

---

## Step 9 — Run the app (2 min)

```powershell
cd D:\Dines\dinesmart-hub-main
npm run dev
```

On the **laptop**: open `http://192.168.1.6:8080` and log in with
**demo@blennix.local / demo1234**.

On the **phone** (same WiFi): open the same address.

---

## Step 10 — The demo

**Best setup:** turn on your phone's hotspot, connect the laptop to it, then
turn **mobile data off** on the phone. The two devices can still see each other,
but there is no internet — and the room can see that.

1. Show there is no internet (aeroplane symbol / mobile data off).
2. On the **phone**: open Billing, add an item, place an order.
3. On the **laptop**: the order appears in **Active Orders** / **Kitchen**.
4. Say the honest part: *"This is the store server. The next step is syncing it
   with the cloud when the connection returns."*

**Rehearse this twice before the meeting, and record a video.**

---

## If something breaks

| Problem | Fix |
|---|---|
| Phone cannot open the page | Firewall step 8, and check both devices are on the same WiFi |
| Login fails | The app is still pointed at the cloud — check `.env.local`, then restart `npm run dev` |
| No menu items | Step 3/4 did not load; re-run the check at the end of step 4 |
| Realtime not updating | Not fatal: refresh the laptop screen instead |
| Start over | `docker compose down -v` then from step 1 |

---

## What this demo is and is not

- **Is:** the real app, a real database, running on this laptop, used from a
  phone over WiFi with no internet.
- **Is not:** connected to your live cloud data. It holds a copy. Orders placed
  here stay here until the sync engine is built.

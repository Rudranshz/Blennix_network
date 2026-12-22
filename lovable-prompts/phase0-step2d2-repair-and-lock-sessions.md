# Step 2d-2 — Repair the one unlabelled record, and close the seating-record leak

⚠️ **This step changes your database.** It is the first one that does. Lovable
will show you the SQL and ask you to approve it. Undo instructions are at the
bottom, and they are manual — Lovable's version history does **not** undo
database changes.

## What we found

| | |
|---|---|
| Rows with no branch label | **1**, a seating record |
| Can it be repaired safely? | **Yes** — from the table it belongs to |
| Orders missing a branch | 0 |
| Everything else | 0 |
| Restaurants on your system | **6** |

## What this step does

**1. Repairs that one record.** A seating record belongs to a table, and a table
belongs to one restaurant permanently, so its branch is certain. No guessing.

**2. Closes a privacy leak.** Right now the database says *any* logged-in user
may read and change *every* seating record — which table is occupied, and the
guest's name — across all 6 restaurants. After this, each restaurant sees only
its own.

**3. Prevents the problem coming back.** QR customers may still create a seating
record, but only one that carries a branch label.

## Why it matters for the local server

The local server copies records by their branch label, so "every record has a
branch" has to be true of old records too, not just new ones. After this step it
is true for your whole database.

---

## Part 1 — Paste this into Lovable

````text
I need one database migration. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. These functions must already exist: public.can_access_branch(uuid), public.get_user_branch_ids(uuid), public.has_any_role(uuid, app_role[]).
2. Run this and tell me the number before changing anything:
   select count(*) as sessions_missing_branch from public.table_sessions where branch_id is null;
If the functions do not exist, STOP and tell me.

THE MIGRATION (create and run exactly this, nothing else):

-- 1) Repair: every seating record takes the branch of its own table.
UPDATE public.table_sessions ts
SET branch_id = rt.branch_id
FROM public.restaurant_tables rt
WHERE ts.table_id = rt.id
  AND ts.branch_id IS NULL
  AND rt.branch_id IS NOT NULL;

-- 2) Replace the wide-open policies with branch-scoped ones.
DROP POLICY IF EXISTS "Authenticated can view sessions" ON public.table_sessions;
DROP POLICY IF EXISTS "Staff+ manage sessions" ON public.table_sessions;

CREATE POLICY "Authenticated can view own branch sessions"
ON public.table_sessions
FOR SELECT
TO authenticated
USING (public.can_access_branch(branch_id));

CREATE POLICY "Staff can manage own branch sessions"
ON public.table_sessions
FOR ALL
TO authenticated
USING (
  public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role, 'employee'::app_role])
    AND branch_id = ANY(public.get_user_branch_ids(auth.uid()))
  )
)
WITH CHECK (
  public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role, 'employee'::app_role])
    AND branch_id = ANY(public.get_user_branch_ids(auth.uid()))
  )
);

-- 3) QR customers may still start a seating record, but only a labelled one.
DROP POLICY IF EXISTS "Anon can create table sessions" ON public.table_sessions;
CREATE POLICY "Anon can create table sessions with branch"
ON public.table_sessions
FOR INSERT
TO anon
WITH CHECK (branch_id IS NOT NULL);

RULES:
- Do not change any application code. No files in src/ may be modified.
- Do not touch any table other than public.table_sessions (the UPDATE only reads restaurant_tables).
- Do not add, remove or alter any other policy.

AFTER THE MIGRATION, run these and report the results:
   select count(*) as sessions_missing_branch from public.table_sessions where branch_id is null;
   select policyname, cmd, roles from pg_policies where tablename = 'table_sessions' order by policyname;

WHEN DONE, reply with:
1. The count before and after (it should end at 0).
2. The list of policies now on table_sessions (there should be exactly three).
3. Confirmation that no files in src/ were changed.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| Count ended at **0**, three policies listed, no files changed | Go to Part 3 |
| Count is **not** 0 | Send me the number — some record has a table with no branch |
| It changed files in src/ | Send me the list |
| An error about a missing function | Send me the exact message |

---

## Part 3 — Test (about 3 minutes)

Log in as the **owner** on your live site.

1. **Point of Sale → Tables**
   - [ ] The floor plan loads and shows your tables
   - [ ] Click a free table, set it to **Occupied** → it shows as occupied
   - [ ] Set it back to **Available** → it shows as free
2. **Point of Sale → Billing**
   - [ ] Opens normally and shows your menu
3. **Reports → Audit Log**
   - [ ] Opens without an error (it reads seating records)
4. **Dashboard**
   - [ ] Opens and shows the table occupancy figures

If any screen shows an error or an endless spinner, stop and send me a
screenshot — that would mean the new rules are too strict somewhere.

### Optional, if you have a login for a different restaurant

Log in as an owner of **another** restaurant and open **Tables**.
- [ ] You see only that restaurant's tables and seating, never the first one's

---

## How to undo this

Lovable's version history will **not** undo a database change. To reverse it,
paste this into Lovable and ask it to run it as a migration:

```sql
DROP POLICY IF EXISTS "Authenticated can view own branch sessions" ON public.table_sessions;
DROP POLICY IF EXISTS "Staff can manage own branch sessions" ON public.table_sessions;
DROP POLICY IF EXISTS "Anon can create table sessions with branch" ON public.table_sessions;
CREATE POLICY "Authenticated can view sessions" ON public.table_sessions FOR SELECT TO authenticated USING (true);
CREATE POLICY "Staff+ manage sessions" ON public.table_sessions FOR ALL USING (has_any_role(auth.uid(), ARRAY['super_admin','admin','owner','branch_manager','employee']::app_role[]));
CREATE POLICY "Anon can create table sessions" ON public.table_sessions FOR INSERT TO anon WITH CHECK (true);
```

That restores the old behaviour, including the leak, so only use it if something
is broken — and tell me straight away.

The repair itself (filling in that one branch label) is not undone, because the
value is correct and nothing depends on it being empty.

---

## What to send me

1. **Lovable's reply:** the before/after counts and the three policies
2. **Part 3:** a tick or cross for each of the four screens

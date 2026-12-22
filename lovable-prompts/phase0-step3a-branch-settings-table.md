# Step 3a — Add a place to store each branch's settings (database only)

**Nothing in your app changes in this step.** It creates one empty table. No
screen reads it yet, and no existing behaviour is touched.

## Why

Your tax rate, tax label, service charge and section surcharges are stored in
**each browser**, not in the database. So two tills can bill at different rates,
and clearing browser data silently resets them. The local server cannot be the
source of truth for billing while this is the case.

This step only creates the storage. Step 3b makes the app use it.

---

## Part 1 — Paste this into Lovable

````text
I need one database migration that creates a new table. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. The table public.branch_settings must NOT already exist.
2. These functions must exist: public.can_access_branch(uuid), public.get_user_branch_ids(uuid), public.has_any_role(uuid, app_role[]).
If either check fails, STOP and tell me.

THE MIGRATION (create and run exactly this, nothing else):

CREATE TABLE public.branch_settings (
  branch_id uuid PRIMARY KEY REFERENCES public.branches(id) ON DELETE CASCADE,
  value jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL
);

ALTER TABLE public.branch_settings ENABLE ROW LEVEL SECURITY;

-- Everyone working in a branch needs to read its settings, because billing uses them.
CREATE POLICY "Staff can read own branch settings"
ON public.branch_settings
FOR SELECT
TO authenticated
USING (public.can_access_branch(branch_id));

-- Only owners, branch managers and platform admins may change them.
CREATE POLICY "Managers can manage own branch settings"
ON public.branch_settings
FOR ALL
TO authenticated
USING (
  public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role])
    AND branch_id = ANY(public.get_user_branch_ids(auth.uid()))
  )
)
WITH CHECK (
  public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role])
    AND branch_id = ANY(public.get_user_branch_ids(auth.uid()))
  )
);

RULES:
- Do not change any application code. No files in src/ may be modified.
- Do not change any other table or policy.
- Do not insert any rows.

AFTER THE MIGRATION, run and report:
   select count(*) as rows_in_branch_settings from public.branch_settings;
   select policyname, cmd from pg_policies where tablename = 'branch_settings' order by policyname;

WHEN DONE, reply with:
1. The row count (it should be 0).
2. The two policies.
3. Confirmation that no files in src/ were changed.
````

---

## Part 2 — Check

| Lovable says | What you do |
|---|---|
| 0 rows, 2 policies, no files changed | Done. Go to Step 3b |
| The table already exists | Send me its details |
| Any error | Send me the exact message |

**No app testing needed.** Nothing reads this table yet. Your app is untouched.

---

## How to undo

Paste into Lovable and ask it to run as a migration:

```sql
DROP TABLE IF EXISTS public.branch_settings;
```

Safe at this point, because nothing uses it yet.

---

## What to send me

Lovable's reply (row count + the two policies).

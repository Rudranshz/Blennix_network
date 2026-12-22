# Security fix — staff details limited to your own restaurant

⚠️ **This changes your database.** Lovable's version history does not undo
database changes, so the undo SQL is at the bottom.

## The problem

Lovable's scanner flagged this as critical, and it is. Your database currently
says any branch manager or owner may read **every** staff profile on the whole
platform:

```sql
CREATE POLICY "Managers can view all profiles" ON public.profiles
  FOR SELECT USING (has_any_role(auth.uid(), ARRAY['super_admin','admin','owner','branch_manager']));
```

Nothing limits it to their own restaurant. With six restaurants on your system,
a manager at one can read every other restaurant's staff **names, emails, phone
numbers and POS PINs**. A second rule lets them **change** those profiles too.

This matters more than it looks: your POS login is an email plus a 4-digit PIN,
and both are in that table.

## Already tested

This exact change was applied to the local copy of your database first, and
checked with a real sign-in for every role:

| Who | Before | After |
|---|---|---|
| Super admin / Admin | all staff | all staff (unchanged, by design) |
| Owner | all staff on the platform | only their own restaurant's staff |
| Branch manager | all staff on the platform | only their own branch's staff |
| Employee | own profile | own profile (unchanged) |
| **Another restaurant's owner** | **all your staff and PINs** | **only themselves** |

Everyone can still see their own profile, so Settings keeps working.

---

## Part 1 — Paste this into Lovable

````text
I need one database migration. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. These functions must exist: public.has_any_role(uuid, app_role[]), public.get_user_branch_ids(uuid), public.get_descendant_user_ids(uuid).
2. Report how many policies currently exist on public.profiles, and their names:
   select policyname, cmd from pg_policies where tablename = 'profiles' order by policyname;
If the functions do not exist, STOP and tell me.

THE MIGRATION (create and run exactly this, nothing else):

-- Replace the two unrestricted manager rules with branch-scoped ones.
DROP POLICY IF EXISTS "Managers can view all profiles" ON public.profiles;
DROP POLICY IF EXISTS "Managers can update any profile" ON public.profiles;

CREATE POLICY "Managers can view own branch profiles"
ON public.profiles
FOR SELECT
TO authenticated
USING (
  auth.uid() = user_id
  OR public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role])
    AND (
      EXISTS (
        SELECT 1 FROM public.user_roles ur
        WHERE ur.user_id = profiles.user_id
          AND ur.branch_id = ANY(public.get_user_branch_ids(auth.uid()))
      )
      OR profiles.user_id = ANY(public.get_descendant_user_ids(auth.uid()))
    )
  )
);

CREATE POLICY "Managers can update own branch profiles"
ON public.profiles
FOR UPDATE
TO authenticated
USING (
  auth.uid() = user_id
  OR public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role])
    AND (
      EXISTS (
        SELECT 1 FROM public.user_roles ur
        WHERE ur.user_id = profiles.user_id
          AND ur.branch_id = ANY(public.get_user_branch_ids(auth.uid()))
      )
      OR profiles.user_id = ANY(public.get_descendant_user_ids(auth.uid()))
    )
  )
);

RULES:
- Do not change any application code. No files in src/ may be modified.
- Do not touch any table other than public.profiles.
- Do not add, remove or alter any other policy, including the ones for admins and for a user's own profile.

AFTER THE MIGRATION, run and report:
   select policyname, cmd from pg_policies where tablename = 'profiles' order by policyname;

WHEN DONE, reply with:
1. The policy list before and after.
2. Confirmation that no files in src/ were changed.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| The two old names are gone, the two new ones are there, no files changed | Go to Part 3 |
| It changed files in src/ | Send me the list |
| An error about a missing function | Send me the exact message |

The policy list afterwards should include **Managers can view own branch
profiles** and **Managers can update own branch profiles**, and must **not**
include "Managers can view all profiles" or "Managers can update any profile".

---

## Part 3 — Test on your live site (5 min)

Sign in as a **branch manager** (for example `manager@blennix.com`):

- [ ] **Settings** opens and shows your own name and phone
- [ ] **Staff Management** lists your own branch's staff
- [ ] You can edit one of your own staff members
- [ ] Other restaurants' staff are **not** listed

Then sign in as an **owner**:

- [ ] **Staff Management** shows your restaurant's staff
- [ ] **Branches** opens and shows manager names

Then as a **super admin**:

- [ ] **Admin → User Management** still lists everyone

If a screen is empty or errors, stop and tell me — that means the rule is too
tight somewhere and I will loosen it.

---

## How to undo

Paste into Lovable and ask it to run as a migration:

```sql
DROP POLICY IF EXISTS "Managers can view own branch profiles" ON public.profiles;
DROP POLICY IF EXISTS "Managers can update own branch profiles" ON public.profiles;
CREATE POLICY "Managers can view all profiles" ON public.profiles FOR SELECT
  USING (has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role, 'owner'::app_role, 'branch_manager'::app_role]));
CREATE POLICY "Managers can update any profile" ON public.profiles FOR UPDATE
  USING (has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role, 'owner'::app_role, 'branch_manager'::app_role]));
```

That restores the old behaviour, including the leak, so use it only if something
is broken — and tell me straight away.

---

## What to send me

1. **Lovable's reply:** the policy list before and after
2. **Part 3:** a tick or cross for each check

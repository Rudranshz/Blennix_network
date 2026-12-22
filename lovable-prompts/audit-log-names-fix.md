# Follow-up — put staff names back in the Audit Log

This is the companion to [security-fix-profiles.md](security-fix-profiles.md),
which you have already applied. That fix was correct and should stay. It has one
side effect on two screens, and this closes it.

## What happened

The security fix stopped managers reading other restaurants' staff profiles.
Correct. But two screens built their "who did this" name list by reading the
whole `profiles` table in the browser:

- `AuditLogPage` — `supabase.from("profiles").select("user_id, full_name, email")`
- `VoidNCLogPage` — the same, filtered to the staff who voided items

A branch manager can now only read their own profile and their direct reports'.
So when the **owner** settles an order, the manager's Audit Log falls back to:

```ts
staff_name: staff?.name || staff?.email || "System"
```

and the entry reads **"System"**. The Void/NC Log reads **"Unknown"**. An audit
log that mis-names who took the money is worse than one that says nothing, which
is why this is worth a second migration.

Measured on your live site: **all 3 orders** currently show "System" to a branch
manager. In normal trading most orders are created by employees, which resolve
fine — it is the owner's and other managers' actions that are mis-labelled.

## Why not just widen the profiles rule again

Because `profiles` also holds **`pos_pin`**. Your POS sign-in is an email plus a
4-digit PIN, so letting a manager read the owner's profile row would let them
sign in as the owner. The fix instead adds a **names-only** lookup: name and
email, never PIN or phone.

## Already tested

Applied to the local copy of your database and checked with a real sign-in for
every role:

| Signed in as | Names they can see | Full profiles (incl. PIN) |
|---|---|---|
| Super admin | everyone (13) | 13 |
| Owner | own restaurant (4) | 4 |
| Branch manager | own restaurant (4), incl. the owner above them | 2 |
| Employee | none — cannot open these screens | 1 (own) |
| Another restaurant's owner | own people only (2) | 2 |

And the Audit Log itself, as a branch manager:

```
before:  Order #2  Staff: System            Order #3  Staff: System
after:   Order #2  Staff: Restaurant Owner  Order #3  Staff: Demo Manager
```

The internal software team (super_admin / admin) is hidden from every
restaurant, matching the rule Staff Management already follows.

---

## Part 1 — Paste this into Lovable

````text
I need ONE database migration and TWO one-line code edits. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. These functions must exist: public.has_any_role(uuid, app_role[]), public.get_user_branch_ids(uuid), public.get_descendant_user_ids(uuid).
2. public.staff_names must NOT already exist:
   select proname from pg_proc where proname = 'staff_names';
3. The table public.user_roles must have a parent_user_id column.
4. Each FIND text below must appear EXACTLY ONCE in its file.
If ANY check fails, STOP. Change nothing. Tell me which check failed.

THE MIGRATION (create and run exactly this, nothing else):

-- A names-only lookup for the Audit Log and Void/NC Log screens.
--
-- The profiles table also holds POS PINs and phone numbers, so it stays locked
-- down. This returns ONLY name and email, only to the roles that can open those
-- screens, and only for people in the caller's own restaurant - so a log can
-- say who did what without exposing anybody's PIN.
CREATE OR REPLACE FUNCTION public.staff_names()
RETURNS TABLE (user_id uuid, full_name text, email text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH RECURSIVE me AS (
    SELECT auth.uid() AS uid
  ),
  -- the person you report to, the person they report to, and so on, so an
  -- order settled by your own owner still shows their name
  ancestors AS (
    SELECT ur.parent_user_id AS uid
      FROM public.user_roles ur JOIN me ON ur.user_id = me.uid
     WHERE ur.parent_user_id IS NOT NULL
    UNION
    SELECT ur.parent_user_id
      FROM public.user_roles ur JOIN ancestors a ON ur.user_id = a.uid
     WHERE ur.parent_user_id IS NOT NULL
  ),
  caller AS (
    SELECT me.uid,
           public.has_any_role(me.uid, ARRAY['super_admin'::app_role, 'admin'::app_role]) AS is_admin,
           public.has_any_role(me.uid, ARRAY['owner'::app_role, 'branch_manager'::app_role]) AS is_manager
      FROM me
  )
  SELECT p.user_id, p.full_name, p.email
    FROM public.profiles p, caller c
   WHERE c.uid IS NOT NULL
     -- the log screens are branch manager and above; nobody else gets anything
     AND (c.is_admin OR c.is_manager)
     AND (
       c.is_admin
       OR p.user_id = c.uid
       OR (
         -- never expose the internal software team to a restaurant
         NOT public.has_any_role(p.user_id, ARRAY['super_admin'::app_role, 'admin'::app_role])
         AND (
           p.user_id = ANY(public.get_descendant_user_ids(c.uid))
           OR p.user_id IN (SELECT uid FROM ancestors)
           OR EXISTS (
                SELECT 1 FROM public.user_roles ur
                 WHERE ur.user_id = p.user_id
                   AND ur.branch_id = ANY(public.get_user_branch_ids(c.uid))
              )
         )
       )
     );
$$;

REVOKE ALL ON FUNCTION public.staff_names() FROM public;
GRANT EXECUTE ON FUNCTION public.staff_names() TO authenticated;

EDIT 1 of 2 (in src/pages/AuditLogPage.tsx)
FIND this exact line:
```tsx
      supabase.from("profiles").select("user_id, full_name, email"),
```
REPLACE it with:
```tsx
      supabase.rpc("staff_names" as any),
```

EDIT 2 of 2 (in src/pages/VoidNCLogPage.tsx)
FIND this exact line:
```tsx
          ? supabase.from("profiles").select("user_id, full_name").in("user_id", staffIds)
```
REPLACE it with:
```tsx
          ? supabase.rpc("staff_names" as any)
```

RULES:
- Do NOT change any policy on public.profiles. The previous security fix stays exactly as it is.
- Do NOT add, remove or alter any other table, policy or function.
- Change only those two files. Regenerating src/integrations/supabase/types.ts is fine and expected.
- Do not change any screen layout, price, tax or permission rule.
- Keep all comments in the SQL.

AFTER THE MIGRATION, run and report:
   select proname, prosecdef from pg_proc where proname = 'staff_names';
   select policyname, cmd from pg_policies where tablename = 'profiles' order by policyname;

WHEN DONE, reply with:
1. The output of both queries above.
2. The list of files you changed.
3. Whether the project builds with no TypeScript errors.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| Function created, both files edited, builds clean | Go to Part 3 |
| It **stopped** at a safety check | Send me its reply |
| It changed a profiles policy | Send me the policy list — that must not happen |
| Build errors | Send me the exact error text |

The profiles policy list must still show **Managers can view own branch
profiles** and **Managers can update own branch profiles** — unchanged from the
last fix. `prosecdef` should be `t` (the function runs with the privileges it
needs to look names up).

---

## Part 3 — Test on your live site (5 min)

Sign in as a **branch manager** (`manager@blennix.com`):

- [ ] **Audit Log** → entries show real staff names, **no "System"** where a person acted
- [ ] **Void & NC Log** → no **"Unknown"** where a person voided something
- [ ] **Settings** still shows your own name and phone
- [ ] **Staff Management** still lists your branch's staff

Then as an **owner**:

- [ ] **Audit Log** shows names
- [ ] **Staff Management** unchanged

Then as a **super admin**:

- [ ] **Admin → User Management** still lists everyone

"System" is still correct for anything the software itself did, with no person
attached — that is why the word exists.

---

## How to undo

Paste into Lovable and ask it to run as a migration:

```sql
DROP FUNCTION IF EXISTS public.staff_names();
```

Then ask it to put the two lines back as they were. The screens return to
showing "System" / "Unknown" for owner actions, but nothing else breaks — and
the security fix is untouched either way.

---

## What to send me

1. **Lovable's reply:** the two query outputs and the file list
2. **Part 3:** a tick or cross for each check

# Step 3c — Take away anonymous access to the settings table (one line)

Lovable spotted that logged-out visitors were granted access to the new
`branch_settings` table. Your policies already block them, so nothing is exposed
today. But the grant should not be there: if anyone ever adds a rule for
logged-out visitors, or turns the rules off for a moment, the table would be
wide open.

Nothing in your app uses this table as a logged-out visitor, so removing it is
safe.

---

## Paste this into Lovable

````text
I need one very small database migration.

SAFETY CHECK FIRST:
Run this and tell me the result before changing anything:
   select grantee, privilege_type from information_schema.role_table_grants where table_name = 'branch_settings' and grantee in ('anon','authenticated','service_role') order by grantee, privilege_type;

THE MIGRATION (exactly this, nothing else):

REVOKE ALL ON public.branch_settings FROM anon;

RULES:
- Do not change any application code. No files in src/ may be modified.
- Do not touch any other table.
- Do not change grants for authenticated or service_role - the app needs those.
- Do not add, remove or change any policy.

AFTER THE MIGRATION, run the same query again and report the result.

WHEN DONE, reply with:
1. The grantee list before and after.
2. Confirmation that authenticated and service_role still have their access.
````

---

## Then check (1 minute)

Log in as the owner:

- [ ] **Settings → Restaurant** still loads your saved values
- [ ] **Billing** still shows the correct tax line

If either breaks, undo with this (paste into Lovable as a migration):

```sql
GRANT ALL ON public.branch_settings TO anon;
```

---

## What to send me

The before and after grantee lists, and the two ticks above.

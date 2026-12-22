# Phase 0 — Make the app safe before sync exists

Three fixes. **Each one is a separate deploy.** Do them in order, confirm each is
green before starting the next. If something breaks you will know exactly which
change did it.

| Step | Fixes | Touches | Risk |
|---|---|---|---|
| **0A** | `owner-reset-data` wipes every tenant | Supabase edge function only | Low |
| **0B** | Multi-branch owners write `branch_id = NULL` | 3 pages | Medium |
| **0C** | Tax rate lives in each browser | Billing math everywhere | High |

---

# STEP 0A — Stop the global data wipe

## What was wrong

`supabase/functions/owner-reset-data/index.ts` deleted rows like this:

```ts
await admin.from("orders").delete().not("id", "is", null);
```

`.not("id","is",null)` means *every row where id is not null* — i.e. **every row
in the table**. It ran with the service-role key, which bypasses all RLS. So one
owner pressing "Reset Data" on their dashboard deleted the orders, stock,
purchase orders and wastage logs of **every restaurant on your platform**.

## What it does now

- Works out which branches the caller may actually touch (assigned + owned +
  managed), then deletes **only those branches' rows**
- `order_items` / `purchase_order_items` have no `branch_id`, so they are deleted
  through their parent orders and POs
- Platform admins must now name `branch_ids` explicitly. Previously "admin with
  no arguments" meant "delete everything"; now it refuses
- New `dry_run: true` option reports what *would* be deleted, deleting nothing

## What could break

Very little. The function is called from exactly one place — the "Reset Data"
button on the Owner Dashboard — and that call (`{ confirm: "RESET" }`) still
works unchanged. **No frontend change, so no Netlify deploy is needed for 0A.**

The only behaviour change: a super_admin pressing Reset now gets an error asking
for explicit branches, instead of destroying the platform. That is the fix.

## Before you deploy — take a backup

Supabase Dashboard → **Database** → **Backups** → confirm a recent daily backup
exists. On paid plans you can trigger one manually. Do not skip this.

## Deploy it

You are deploying a **Supabase edge function**, not the website. Netlify is not
involved.

### Option 1 — Supabase CLI (recommended)

```bash
# once, if you have never used it
npm install -g supabase
supabase login                       # opens a browser
cd d:/Dines/dinesmart-hub-main
supabase link --project-ref zkmtqgbbnilwmurovarc

# the actual deploy
supabase functions deploy owner-reset-data
```

Expect `Deployed Function owner-reset-data`.

### Option 2 — Dashboard (no install)

Supabase Dashboard → **Edge Functions** → `owner-reset-data` → paste the full
contents of `supabase/functions/owner-reset-data/index.ts` → **Deploy**.

## Test it — WITHOUT deleting anything

`dry_run` reports counts and deletes nothing. This is how you prove the scoping
works before trusting it.

1. Open your live app and **log in as an owner**
2. Press **F12** → **Console** tab
3. Paste this and press Enter:

```js
const key = Object.keys(localStorage).find(k => k.startsWith("sb-") && k.endsWith("-auth-token"));
const token = JSON.parse(localStorage.getItem(key)).access_token;
const res = await fetch("https://zkmtqgbbnilwmurovarc.supabase.co/functions/v1/owner-reset-data", {
  method: "POST",
  headers: { "Content-Type": "application/json", Authorization: "Bearer " + token },
  body: JSON.stringify({ confirm: "RESET", dry_run: true }),
});
console.log(await res.json());
```

### What you should see

```json
{
  "ok": true,
  "dry_run": true,
  "branches": ["<your branch uuid>"],
  "counts": { "orders": 42, "purchase_orders": 3, ... }
}
```

Check these three things:

- [ ] `branches` lists **only** branches this owner actually owns
- [ ] The counts look like *this* restaurant's data, not the whole platform
- [ ] Nothing was deleted — refresh the app, your orders are still there

### Then test that an admin is blocked

Log in as `superadmin@blennix.com`, run the same snippet. Expect:

```json
{ "ok": false, "error": "Platform admins must pass branch_ids explicitly. Refusing to reset every branch." }
```

That refusal **is** the fix working.

## Success criteria for 0A

- [ ] Dry run returns only the owner's own branches
- [ ] Super admin is refused without explicit branches
- [ ] The app works normally otherwise (nothing else changed)
- [ ] Owner Dashboard still loads and the Reset button still appears

You do **not** need to run a real reset. The dry run proves the scoping.

## If it goes wrong — rollback

The previous version is in git. Restore and redeploy:

```bash
git checkout HEAD~1 -- supabase/functions/owner-reset-data/index.ts
supabase functions deploy owner-reset-data
```

Or paste the old code back via the Dashboard. Nothing else depends on it.

---

# STEP 0B — Fix `branch_id = NULL` (not built yet)

Pages take the branch from `roles.find(r => r.branch_id)`, which is `null` for an
owner. New ingredients, purchase orders and prep recipes are then created with
`branch_id = NULL`, and RLS makes them **invisible to everyone afterwards**.

Will touch `IngredientsPage`, `PurchaseOrdersPage`, `PrepRecipesPage` plus a
shared `useActiveBranch()` hook, and needs a Netlify deploy.

**Starts once 0A is confirmed green.**

---

# STEP 0C — Move settings into the database (not built yet)

Tax rate, GST label, service charge and section surcharges live in
`localStorage["blennix_settings"]`, i.e. per browser. Four tills can bill at four
different tax rates today, and clearing browser data silently resets them.

Highest-risk change in Phase 0 because it touches billing maths. Will be its own
deploy with its own test pass, including a careful check that existing settings
migrate rather than reset.

**Starts once 0B is confirmed green.**

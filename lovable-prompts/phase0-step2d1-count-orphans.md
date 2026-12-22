# Step 2d-1 — Count records that have no branch (read-only)

Nothing changes in this step. It only counts.

## Where we are

```
Phase 0  Fix bugs that would break syncing    <-- HERE (finishing Step 2)
Phase 1  Make stock and order numbers safe to sync
Phase 2  App opens without internet
Phase 3  Local server on your laptop
Phase 4  Sync between local server and Supabase
Phase 5  Mini-PC in a real restaurant
```

Prompts A, B and C stopped your app from **creating** records without a branch
label. Two things are still outstanding:

1. **Older records** saved before those fixes may still have no branch. The local
   server would not know which restaurant they belong to.
2. **Table seating records never had a branch at all**, and right now the
   database lets any logged-in user from any restaurant read them, including
   guest names.

Before repairing anything, we need to know how many records are affected, and
whether they can be repaired safely. That is all this step does.

---

## Part A — Quick check that Prompt C worked (30 seconds)

Instead of creating test orders, we can look at the real orders taken since the
22nd.

1. Open your live site and log in as the **owner**.
2. Press **Ctrl + Shift + J**, type `allow pasting` if Chrome asks.
3. Paste this and press Enter:

```js
(async () => {
  const key = Object.keys(localStorage).find(k => k.startsWith("sb-") && k.endsWith("-auth-token"));
  const token = JSON.parse(localStorage.getItem(key)).access_token;
  const res = await fetch("https://zkmtqgbbnilwmurovarc.supabase.co/rest/v1/orders?select=order_number,order_type,order_source,branch_id,created_at&order=created_at.desc&limit=10", {
    headers: { apikey: "<YOUR_SUPABASE_ANON_KEY>", Authorization: "Bearer " + token }
  });
  const rows = await res.json();
  console.table(rows);
  console.log(rows.length ? "Orders shown: " + rows.length : "No orders found for this owner yet.");
})();
```

- [ ] Every row shows an ID in **branch_id** (not `null`) -> Prompt C is working
- [ ] Any row shows `null` -> send me a screenshot before we go further
- [ ] "No orders found" -> no orders yet; place one takeaway order and re-run

**Note:** this only shows orders whose branch you can see. Orders with **no**
branch are hidden from you by the database, which is exactly the problem Part B
measures.

---

## Part B — Paste this into Lovable (read-only)

Lovable can query the database directly. This asks only for counts.

````text
Please run some READ-ONLY database queries and report the results. Do not change any data. Do not create or run any migration. Do not modify any file. Only run SELECT statements.

QUERY 1 - how many rows have no branch label:

select 'orders' as table_name, count(*) as total_rows, count(*) filter (where branch_id is null) as missing_branch from public.orders
union all select 'table_sessions', count(*), count(*) filter (where branch_id is null) from public.table_sessions
union all select 'menu_categories', count(*), count(*) filter (where branch_id is null) from public.menu_categories
union all select 'menu_items', count(*), count(*) filter (where branch_id is null) from public.menu_items
union all select 'ingredients', count(*), count(*) filter (where branch_id is null) from public.ingredients
union all select 'restaurant_tables', count(*), count(*) filter (where branch_id is null) from public.restaurant_tables
union all select 'payment_methods', count(*), count(*) filter (where branch_id is null) from public.payment_methods
union all select 'purchase_orders', count(*), count(*) filter (where branch_id is null) from public.purchase_orders
union all select 'stock_transactions', count(*), count(*) filter (where branch_id is null) from public.stock_transactions
union all select 'wastage_logs', count(*), count(*) filter (where branch_id is null) from public.wastage_logs
union all select 'stock_alerts', count(*), count(*) filter (where branch_id is null) from public.stock_alerts
union all select 'prep_recipes', count(*), count(*) filter (where branch_id is null) from public.prep_recipes
union all select 'prep_batches', count(*), count(*) filter (where branch_id is null) from public.prep_batches
union all select 'daily_summaries', count(*), count(*) filter (where branch_id is null) from public.daily_summaries
order by missing_branch desc;

QUERY 2 - of the seating records with no branch, how many can be repaired from the table they belong to:

select count(*) as sessions_missing_branch,
       count(*) filter (where exists (select 1 from public.restaurant_tables rt where rt.id = ts.table_id and rt.branch_id is not null)) as repairable_from_table
from public.table_sessions ts
where ts.branch_id is null;

QUERY 3 - of the orders with no branch, how many can be repaired from their table:

select count(*) as orders_missing_branch,
       count(*) filter (where exists (select 1 from public.restaurant_tables rt where rt.id = o.table_id and rt.branch_id is not null)) as repairable_from_table,
       count(*) filter (where o.table_id is null) as no_table_at_all
from public.orders o
where o.branch_id is null;

QUERY 4 - how many restaurants and branches exist:

select count(*) as restaurant_count from public.restaurants;
select id, name, restaurant_id, is_active from public.branches order by created_at;

Reply with the results of all four queries as plain tables. Change nothing.
````

---

## What to send me

1. **Part A:** did every order show a branch_id?
2. **Part B:** Lovable's results for all four queries

With those numbers I will write the repair step, which will:

- give every seating record the branch of its own table
- give orders with no branch the branch of their table where possible
- then lock the seating records down so each restaurant only sees its own

I will only repair records where the correct branch can be worked out with
certainty. Anything ambiguous I will report to you rather than guess, because a
wrong guess would move one restaurant's records into another restaurant.

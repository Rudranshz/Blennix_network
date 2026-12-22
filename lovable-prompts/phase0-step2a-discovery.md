# Phase 0 · Step 2a — Read-only check (Lovable changes nothing)

This prompt only asks Lovable questions. It does not change your app, your
database, or your live website. It is safe to run at any time.

Copy everything inside the box and paste it into Lovable as one message.

````text
Please DO NOT change any code. This is a read-only question. Do not modify, create or delete any file, and do not create any database migration.

PART 1
Search the whole src folder for every place that inserts rows into any of these tables:
orders, table_sessions, menu_categories, menu_items, restaurant_tables, payment_methods, ingredients, stock_transactions, prep_recipes, prep_batches, purchase_orders, wastage_logs

For each place, give me exactly one line in this format:
file path | table name | does the insert set branch_id? (yes / no) | if yes, the exact line of code that defines the value used

At the end of Part 1, tell me the total number of places.

PART 2
1. Does the file src/hooks/usePosSession.tsx exist? If yes, paste the lines that define the PosSession interface, and tell me whether it exports a hook called usePosSession.
2. Is there any file named useActiveBranch, or any other hook that returns the currently selected branch? If yes, give its path and paste its code.
3. Paste the exact line in src/pages/IngredientsPage.tsx that defines branchId.

Reply with the lists only.
````

## What to send me

Copy Lovable's full reply and paste it here (or take screenshots if it is
long). Nothing in your app changes.

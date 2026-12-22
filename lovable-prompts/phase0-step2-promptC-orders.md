# Prompt C — Orders save to the correct branch (last part of Step 2)

## Where we are

```
Phase 0  Fix bugs that would break syncing    ◄── HERE: Step 2, Prompt C of 3 (last one)
Phase 1  Make stock and order numbers safe to sync
Phase 2  App opens without internet
Phase 3  Local server on your laptop
Phase 4  Sync between local server and Supabase
Phase 5  Mini-PC in a real restaurant
```

**Orders are the most important records in the whole system** — they're what the
local server must copy up to the cloud after an internet outage. Today an order
placed by an owner with several branches is saved with **no branch label**, so
the server could never tell which restaurant it belonged to. This prompt fixes
Billing and Aggregator Orders.

Two screens are deliberately **left out**: the customer QR page and the Kiosk
page. Those are used by customers who aren't logged in, and they need a database
permission change as well. They get their own step later.

## What changes for your staff

| Who | What they notice |
|---|---|
| Employees and managers (one branch) | **Nothing** |
| Owners with several branches | The order is saved to the branch chosen at the start of the shift |

**Files changed:** 2 — Billing, Aggregator Orders. **Database:** no change.

---

## Part 1 — Paste this into Lovable

Copy **everything inside the box** and paste it into Lovable as **one message**.

````text
I need 7 small edits across TWO files. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. The file src/hooks/useActiveBranch.ts must exist and contain: export const useActiveBranch
2. Every FIND text below must appear exactly once in the file it belongs to. Some FIND texts look similar across files, so always apply each edit to the file named in its heading.
3. src/pages/BillingPage.tsx must contain: const navigate = useNavigate();
4. src/pages/AggregatorOrdersPage.tsx must NOT contain: const navigate
5. Neither file may already contain the text useActiveBranch.
If ANY check fails, STOP. Do not change anything in either file. Tell me which check failed and paste the relevant part of that file.

THE EDITS (make exactly these, nothing else):

=== FILE: src/pages/BillingPage.tsx ===

EDIT 1 of 7 (in src/pages/BillingPage.tsx)
FIND this exact text:
```tsx
import { useToast } from "@/hooks/use-toast";
```
REPLACE it with:
```tsx
import { useToast } from "@/hooks/use-toast";
import { useActiveBranch } from "@/hooks/useActiveBranch";
```

EDIT 2 of 7 (in src/pages/BillingPage.tsx)
FIND this exact text:
```tsx
  const { toast } = useToast();
  const { user, profile } = useAuth();
  const settings = useSettings();
```
REPLACE it with:
```tsx
  const { toast } = useToast();
  const { user, profile } = useAuth();
  const settings = useSettings();

  // The branch this till is working in, chosen at the start of the shift.
  // Orders used to be saved with no branch, which left them invisible to
  // every screen and impossible to send to the right restaurant.
  const { branchId, loading: branchLoading, needsChoice } = useActiveBranch();
  // Every save on this screen needs a branch. Without one, the database would
  // hide the new record from everyone as soon as it was created.
  const ensureBranch = (): boolean => {
    if (branchId) return true;
    if (needsChoice) {
      toast({
        title: "Choose a branch first",
        description: "You have more than one branch. Pick the branch you are working in, then try again.",
        variant: "destructive",
      });
      navigate(`/pos/start?next=${encodeURIComponent("/billing")}`);
      return false;
    }
    toast({
      title: branchLoading ? "Still loading your branch" : "No branch available",
      description: branchLoading
        ? "Please try again in a moment."
        : "Your account has no active branch. Ask your admin to assign one.",
      variant: "destructive",
    });
    return false;
  };
```

EDIT 3 of 7 (in src/pages/BillingPage.tsx)
FIND this exact text:
```tsx
    setPlacingOrder(true);

    const { data: order, error } = await supabase.from("orders").insert({
      order_source: "pos" as const,
```
REPLACE it with:
```tsx
    if (!ensureBranch()) return;

    setPlacingOrder(true);

    const { data: order, error } = await supabase.from("orders").insert({
      branch_id: branchId,
      order_source: "pos" as const,
```

EDIT 4 of 7 (in src/pages/BillingPage.tsx)
FIND this exact text:
```tsx
      await supabase.from("table_sessions").insert({
        table_id: selectedTableId,
        guest_name: "POS Customer",
        order_id: order.id,
      });
```
REPLACE it with:
```tsx
      await supabase.from("table_sessions").insert({
        table_id: selectedTableId,
        guest_name: "POS Customer",
        order_id: order.id,
        branch_id: branchId,
      });
```

=== FILE: src/pages/AggregatorOrdersPage.tsx ===

EDIT 5 of 7 (in src/pages/AggregatorOrdersPage.tsx)
FIND this exact text:
```tsx
import { useToast } from "@/hooks/use-toast";
```
REPLACE it with:
```tsx
import { useToast } from "@/hooks/use-toast";
import { useActiveBranch } from "@/hooks/useActiveBranch";
import { useNavigate } from "react-router-dom";
```

EDIT 6 of 7 (in src/pages/AggregatorOrdersPage.tsx)
FIND this exact text:
```tsx
  const intervalRef = useRef<NodeJS.Timeout | null>(null);
  const { toast } = useToast();
```
REPLACE it with:
```tsx
  const intervalRef = useRef<NodeJS.Timeout | null>(null);
  const { toast } = useToast();
  const navigate = useNavigate();

  // The branch this till is working in. Aggregator orders used to be saved
  // with no branch, which left them invisible to every screen.
  const { branchId, loading: branchLoading, needsChoice } = useActiveBranch();
  // Every save on this screen needs a branch. Without one, the database would
  // hide the new record from everyone as soon as it was created.
  const ensureBranch = (): boolean => {
    if (branchId) return true;
    if (needsChoice) {
      toast({
        title: "Choose a branch first",
        description: "You have more than one branch. Pick the branch you are working in, then try again.",
        variant: "destructive",
      });
      navigate(`/pos/start?next=${encodeURIComponent("/aggregator-orders")}`);
      return false;
    }
    toast({
      title: branchLoading ? "Still loading your branch" : "No branch available",
      description: branchLoading
        ? "Please try again in a moment."
        : "Your account has no active branch. Ask your admin to assign one.",
      variant: "destructive",
    });
    return false;
  };
```

EDIT 7 of 7 (in src/pages/AggregatorOrdersPage.tsx)
FIND this exact text:
```tsx
    // Save to DB
    const subtotal = order.total;
    const tax = Math.round(subtotal * 0.05 * 100) / 100;
    const { data: dbOrder } = await supabase.from("orders").insert({
      order_type: "online" as const,
```
REPLACE it with:
```tsx
    if (!ensureBranch()) return;

    // Save to DB
    const subtotal = order.total;
    const tax = Math.round(subtotal * 0.05 * 100) / 100;
    const { data: dbOrder } = await supabase.from("orders").insert({
      branch_id: branchId,
      order_type: "online" as const,
```

RULES:
- Change only these two files: src/pages/BillingPage.tsx and src/pages/AggregatorOrdersPage.tsx. Do not modify, create or delete any other file.
- Make only the replacements above. Keep everything else in each file exactly as it is.
- Do not refactor, reformat or "improve" anything, and keep all comments.
- Do not change how prices, tax, totals or the cart are calculated.
- Do not create any database migration.

AFTER THE EDITS, CHECK:
- The project builds with no TypeScript errors.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly two).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| Changed exactly 2 files, builds with no errors | Go to Part 3 |
| It **stopped** at a safety check | Nothing is broken. Send me its full reply |
| It changed other files or made extra changes | Use **Emergency undo** below, send me a screenshot |
| Build or TypeScript errors | Send me the exact error text |

---

## Part 3 — Confirm it reached your live site

1. Wait **1 minute**.
2. **app.netlify.com** → your site → **Deploys** (press **F5**).
   - [ ] New row from today, marked **Published** → continue
   - [ ] **Skipped** or **Failed**, or no new row after 3 minutes → stop, send me a screenshot
3. Press **Ctrl + F5** on your app so the browser loads the new version.

---

## Part 4 — Test it

Logged in as the **owner**, on your **live website**.

### Test 1 — Place a takeaway order

Takeaway avoids tying up a real table.

1. Open **Point of Sale → Billing**.
2. Set the order type to **Takeaway**.
3. Add **one cheap item** to the cart.
4. In the customer name, type `TEST - cancel me`.
5. Place the order.
   - [ ] You see **"Order placed & KOT sent!"**
   - [ ] A small print window opens — just **close it** (no need to print)

### Test 2 — Check the order carries a branch label

This is the real proof. On the same page, press **Ctrl + Shift + J**, type
`allow pasting` if asked, then paste:

```js
(async () => {
  const key = Object.keys(localStorage).find(k => k.startsWith("sb-") && k.endsWith("-auth-token"));
  const token = JSON.parse(localStorage.getItem(key)).access_token;
  const res = await fetch("https://zkmtqgbbnilwmurovarc.supabase.co/rest/v1/orders?select=order_number,order_type,customer_name,branch_id,created_at&order=created_at.desc&limit=3", {
    headers: { apikey: "<YOUR_SUPABASE_ANON_KEY>", Authorization: "Bearer " + token }
  });
  console.table(await res.json());
})();
```

A small table appears showing your 3 newest orders.

- [ ] Your `TEST - cancel me` order is at the top
- [ ] Its **branch_id** column shows an ID — **not** `null`

If `branch_id` is `null`, stop and tell me.

### Test 3 — Cancel the test order

1. Open **Point of Sale → Active Orders**.
2. Open your `TEST - cancel me` order and **cancel** it (reason: `test`).
   - [ ] It disappears from Active Orders

Cancelling does **not** change stock, so nothing else is affected.

### Test 4 — Aggregator Orders

1. Open **Point of Sale → Aggregator Orders**.
2. Add a **manual order**: platform Swiggy, customer `TEST - cancel me`, one item.
3. **Accept** it.
   - [ ] It moves to accepted without an error
4. Re-run the snippet from **Test 2**.
   - [ ] The new online order is listed, and its **branch_id** is **not** `null`
5. Cancel it from **Active Orders**, as in Test 3.

⚠️ Leave the **auto-sync** switch **off**. It invents fake practice orders.

### Test 5 — Dine-in still works (optional but recommended)

1. In **Billing**, switch to **Dine-in**, pick any free table, add one item, place the order.
2. Open **Tables** — that table shows as occupied.
3. Cancel the order in **Active Orders**, then set the table back to **Available**.

---

## Emergency undo

1. **app.netlify.com** → your site → **Deploys**
2. Click the row **below** the newest one (the Prompt B deploy)
3. Click **Publish deploy** and confirm

Your live site returns to the previous version in seconds. Tell me immediately if
you use this — Billing is involved, so I want to fix it quickly.

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Part 3:** did Netlify show a new **Published** row?
3. **Test 2:** what the `branch_id` column showed (a screenshot of the table is ideal)
4. Ticks or crosses for Tests 1, 3, 4 (and 5 if you ran it)


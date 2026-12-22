# Phase 0 · Last item, part 2 — Make the manager PIN real

Run **part 1 first**, and only continue once its console test showed a wrong PIN
rejected and a real PIN accepted.

## What this fixes

The **Cancel Item** dialog asks for a Manager PIN, then accepts **any four
characters**. After this change it is checked on the server against the real
managers and owners of that branch.

## What does NOT change

- No new PIN prompts are added anywhere
- Cancel order, refund, reopen and discount are untouched
- Who can see which buttons is untouched
- No screen, layout or calculation changes

**File changed:** 1 — `src/components/checkout/CheckoutModal.tsx` (3 edits).
**Database:** no change.

---

## Part 1 — Paste this into Lovable

````text
I need 3 small edits in ONE file: src/components/checkout/CheckoutModal.tsx
Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. src/lib/verifyManagerPin.ts must exist and contain: export const verifyManagerPin
2. src/hooks/useActiveBranch.ts must exist and contain: export const useActiveBranch
3. src/components/checkout/CheckoutModal.tsx must NOT already contain: verifyManagerPin
4. Each FIND text below must appear exactly once in that file.
If ANY check fails, STOP. Change nothing. Tell me which check failed.

THE EDITS (make exactly these, nothing else):

EDIT 1 of 3 (in src/components/checkout/CheckoutModal.tsx)
FIND this exact text:
```tsx
import { useSettings } from "@/hooks/useSettings";
```
REPLACE it with:
```tsx
import { useSettings } from "@/hooks/useSettings";
import { useActiveBranch } from "@/hooks/useActiveBranch";
import { verifyManagerPin } from "@/lib/verifyManagerPin";
```

EDIT 2 of 3 (in src/components/checkout/CheckoutModal.tsx)
FIND this exact text:
```tsx
  const { user, profile, isAtLeast } = useAuth();
```
REPLACE it with:
```tsx
  const { user, profile, isAtLeast } = useAuth();
  const { branchId } = useActiveBranch();
```

EDIT 3 of 3 (in src/components/checkout/CheckoutModal.tsx)
FIND this exact text:
```tsx
    if (!voidingItem || !order) return;
    if (_pin.length < 4) {
      toast({ title: "Invalid PIN", description: "Manager PIN must be at least 4 digits", variant: "destructive" });
      return;
    }
```
REPLACE it with:
```tsx
    if (!voidingItem || !order) return;
    // The PIN is checked on the server against the real managers of this
    // branch. Until now any four characters were accepted, so the prompt
    // looked like a control but stopped nobody.
    const pinCheck = await verifyManagerPin(_pin, branchId);
    if (!pinCheck.ok) {
      toast({ title: "PIN not accepted", description: pinCheck.error, variant: "destructive" });
      return;
    }
```

RULES:
- Change only src/components/checkout/CheckoutModal.tsx. Do not modify, create or delete any other file.
- Do not add a PIN prompt to any other action. Cancel order, refund, reopen and discount must stay exactly as they are.
- Do not change which buttons each role can see.
- Do not change how prices, tax, discounts or totals are calculated.
- Do not create any database migration.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly one).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| Exactly 1 file, builds clean | Go to Part 3 |
| It **stopped** at a safety check | Send me its reply |
| It changed other files, or added PIN prompts elsewhere | Use **Emergency undo**, send me a screenshot |
| Build errors | Send me the exact error text |

---

## Part 3 — Confirm it is live

1. Wait 1 minute. **app.netlify.com** -> your site -> **Deploys** (press **F5**).
   - [ ] New row from today, marked **Published**
2. Press **Ctrl + F5** on your app.

---

## Part 4 — Test (about 5 minutes)

Log in as the **owner** or a **branch manager**, and start a shift (open Billing).

### Test 1 — A wrong PIN is now refused

1. **Billing** -> place a takeaway order with one item, customer `TEST - cancel me`.
2. **Active Orders** -> open that order.
3. On an item, click the **cancel item** (X) button.
4. Choose a reason, type PIN `0000`, confirm.
   - [ ] You see **"PIN not accepted"**
   - [ ] The item is **still there**, not cancelled

### Test 2 — A real PIN works

1. Same dialog, same item. Enter a **real manager or owner PIN**.
   - [ ] The item is cancelled, as before

### Test 3 — Nothing else changed

- [ ] Settling a bill still works (pay the test order, or cancel the whole order)
- [ ] **Cancel order**, **refund** and **reopen** still behave exactly as before

Then tidy up: cancel the test order if it is still open.

---

## Emergency undo

1. **app.netlify.com** -> your site -> **Deploys**
2. Click the row **below** the newest one
3. **Publish deploy** -> confirm

Your site returns to the previous version in seconds. Tell me straight away -
this one touches checkout.

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Part 3:** was there a new **Published** row?
3. Ticks or crosses for Tests 1 to 3

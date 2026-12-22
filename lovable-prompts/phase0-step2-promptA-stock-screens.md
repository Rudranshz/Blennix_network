# Prompt A — Stock screens save to the correct branch

## How this moves us toward the local server

Each restaurant's local server will copy **only that restaurant's records**. It
decides "is this mine?" by reading **the branch label on each record**. Today the
three stock screens can save records with **no branch label**, and those records
could never be synced to the right restaurant. This prompt fixes that on all
three stock screens.

```
Phase 0  Fix bugs that would break syncing    ◄── HERE: Step 2, Prompt A of 3
Phase 1  Make stock and order numbers safe to sync
Phase 2  App opens without internet
Phase 3  Local server on your laptop
Phase 4  Sync between local server and Supabase
Phase 5  Mini-PC in a real restaurant
```

## What changes for your staff

| Who | What they notice |
|---|---|
| Owners and managers with **one** branch (most users) | **Nothing.** Everything works exactly as before |
| Owners with **several** branches | New items are saved to the branch chosen at the start of the shift. If no branch was chosen in that browser tab, they're asked to choose one first |

**Files changed:** 3 — Ingredients, Purchase Orders, Prep Recipes.
**Database:** no change.

---

## Part 1 — Paste this into Lovable

Copy **everything inside the box** (from `I need` down to the last line) and
paste it into Lovable as **one message**. You don't need to click anything else
— your live site updates by itself about 30 seconds after Lovable finishes.

If Lovable says the message is too long, stop and tell me.

````text
I need 12 small edits across THREE files. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. The file src/hooks/useActiveBranch.ts must exist and contain: export const useActiveBranch
2. Every FIND text below must appear exactly once in the file it belongs to.
3. src/pages/IngredientsPage.tsx must contain: const navigate = useNavigate();
4. src/pages/PurchaseOrdersPage.tsx and src/pages/PrepRecipesPage.tsx must NOT contain: const navigate
5. In each of the three files, the text useAuth() (with the brackets) must appear exactly once.
If ANY check fails, STOP. Do not change anything in any file. Tell me which check failed and paste the relevant part of that file.

THE EDITS (make exactly these, nothing else):

=== FILE: src/pages/IngredientsPage.tsx ===

EDIT 1 of 12 (in src/pages/IngredientsPage.tsx)
FIND this exact text:
```tsx
import { useAuth } from "@/hooks/useAuth";
```
REPLACE it with:
```tsx
import { useActiveBranch } from "@/hooks/useActiveBranch";
```

EDIT 2 of 12 (in src/pages/IngredientsPage.tsx)
FIND this exact text:
```tsx
  const { roles } = useAuth();
  const branchId = roles.find((r) => r.branch_id)?.branch_id ?? null;
```
REPLACE it with:
```tsx
  // The branch chosen for this shift. The old rule ("first branch in the
  // user's roles") was empty for owners, so new ingredients were saved with
  // no branch and then disappeared from every screen.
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
      navigate(`/pos/start?next=${encodeURIComponent("/ingredients")}`);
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

EDIT 3 of 12 (in src/pages/IngredientsPage.tsx)
FIND this exact text:
```tsx
    } else {
      const insertPayload = {
```
REPLACE it with:
```tsx
    } else {
      if (!ensureBranch()) {
        setSubmitting(false);
        return;
      }
      const insertPayload = {
```

=== FILE: src/pages/PurchaseOrdersPage.tsx ===

EDIT 4 of 12 (in src/pages/PurchaseOrdersPage.tsx)
FIND this exact text:
```tsx
import { useAuth } from "@/hooks/useAuth";
```
REPLACE it with:
```tsx
import { useAuth } from "@/hooks/useAuth";
import { useActiveBranch } from "@/hooks/useActiveBranch";
import { useNavigate } from "react-router-dom";
```

EDIT 5 of 12 (in src/pages/PurchaseOrdersPage.tsx)
FIND this exact text:
```tsx
  const { user, roles } = useAuth();

  const branchId = useMemo(() => roles.find((role) => role.branch_id)?.branch_id ?? null, [roles]);
```
REPLACE it with:
```tsx
  const { user } = useAuth();
  const navigate = useNavigate();

  // The branch chosen for this shift. The old rule ("first branch in the
  // user's roles") was empty for owners, so purchase orders and stock
  // movements were saved with no branch and then disappeared from every screen.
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
      navigate(`/pos/start?next=${encodeURIComponent("/purchase-orders")}`);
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

EDIT 6 of 12 (in src/pages/PurchaseOrdersPage.tsx)
FIND this exact text:
```tsx
    setSubmitting(true);

    const totalAmount = preparedLines.reduce((sum, line) => sum + line.quantity * line.unitCost, 0);
```
REPLACE it with:
```tsx
    if (!ensureBranch()) return;

    setSubmitting(true);

    const totalAmount = preparedLines.reduce((sum, line) => sum + line.quantity * line.unitCost, 0);
```

EDIT 7 of 12 (in src/pages/PurchaseOrdersPage.tsx)
FIND this exact text:
```tsx
  const handleDeletePurchaseOrder = async (order: PurchaseOrderRow) => {
    setDeletingId(order.id);
```
REPLACE it with:
```tsx
  const handleDeletePurchaseOrder = async (order: PurchaseOrderRow) => {
    if (!ensureBranch()) return;
    setDeletingId(order.id);
```

EDIT 8 of 12 (in src/pages/PurchaseOrdersPage.tsx)
FIND this exact text:
```tsx
    if (order.status === "received") return;
    setReceivingId(order.id);
```
REPLACE it with:
```tsx
    if (order.status === "received") return;
    if (!ensureBranch()) return;
    setReceivingId(order.id);
```

=== FILE: src/pages/PrepRecipesPage.tsx ===

EDIT 9 of 12 (in src/pages/PrepRecipesPage.tsx)
FIND this exact text:
```tsx
import { useAuth } from "@/hooks/useAuth";
```
REPLACE it with:
```tsx
import { useAuth } from "@/hooks/useAuth";
import { useActiveBranch } from "@/hooks/useActiveBranch";
import { useNavigate } from "react-router-dom";
```

EDIT 10 of 12 (in src/pages/PrepRecipesPage.tsx)
FIND this exact text:
```tsx
  const { user, roles } = useAuth();
  const branchId = useMemo(() => roles.find((r) => r.branch_id)?.branch_id ?? null, [roles]);
```
REPLACE it with:
```tsx
  const { user } = useAuth();
  const navigate = useNavigate();
  // The branch chosen for this shift. The old rule ("first branch in the
  // user's roles") was empty for owners, so prep recipes, batches and stock
  // movements were saved with no branch and then disappeared from every screen.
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
      navigate(`/pos/start?next=${encodeURIComponent("/prep-recipes")}`);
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

EDIT 11 of 12 (in src/pages/PrepRecipesPage.tsx)
FIND this exact text:
```tsx
    setSavingRecipe(true);
    const prepIngId = await ensurePrepIngredient();
```
REPLACE it with:
```tsx
    if (!ensureBranch()) return;
    setSavingRecipe(true);
    const prepIngId = await ensurePrepIngredient();
```

EDIT 12 of 12 (in src/pages/PrepRecipesPage.tsx)
FIND this exact text:
```tsx
    setProducing(true);
    const recipeLines = lines[batchRecipe.id] || [];
```
REPLACE it with:
```tsx
    if (!ensureBranch()) return;
    setProducing(true);
    const recipeLines = lines[batchRecipe.id] || [];
```

RULES:
- Change only these three files: src/pages/IngredientsPage.tsx, src/pages/PurchaseOrdersPage.tsx, src/pages/PrepRecipesPage.tsx. Do not modify, create or delete any other file.
- Make only the replacements above. Keep everything else in each file exactly as it is.
- Do not refactor, reformat or "improve" anything, and keep all comments.
- Do not create any database migration.

AFTER THE EDITS, CHECK:
- In all three files, the word roles no longer appears anywhere except inside // comments.
- The project builds with no TypeScript errors.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly three).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What it means | What you do |
|---|---|---|
| Changed exactly 3 files, builds with no errors | ✅ Good | Go to Part 3 |
| It **stopped** at a safety check | Your code differs from my copy | Nothing is broken. Send me Lovable's full reply |
| It changed other files, or made extra changes | ❌ Went off track | Use **Emergency undo** below and send me a screenshot |
| It reports build or TypeScript errors | Something doesn't fit | Send me the exact error text. Your live site keeps the old version while the build is broken |

---

## Part 3 — Check the update reached your live site (1 minute)

1. Wait **1 minute** after Lovable finishes.
2. Open **app.netlify.com** → your site → **Deploys**.
3. The **top entry** should show today's date, Lovable's change title, and
   **Published**.
   - [ ] Yes → go to Part 4
   - [ ] It says **Skipped** or **Failed**, or there's no new entry → **stop** and
     send me a screenshot. (Skipped usually means your Netlify credits ran out.)

---

## Part 4 — Test it

These tests create small test items and then delete them. Use your **live
website**, logged in as the **owner** you used in Step 1.

### Test 1 — Ingredients

1. Open **Ingredients** → **Add**.
2. Name it `TEST - delete me` and save.
   - [ ] You see **"Ingredient added"** and it appears in the list
3. Click its **pencil** icon, set the minimum threshold to `5`, save.
   - [ ] You see **"Ingredient updated"**
4. Click its **bin** icon and confirm.
   - [ ] It disappears from the list

### Test 2 — Purchase Orders (draft only — does not change stock)

1. Open **Purchase Orders** and start a **new purchase order**.
2. Vendor name: `TEST - delete me`. Add **one** line: any ingredient, quantity `1`,
   unit cost `0`.
3. Click **Save as draft**.
   **Do not** use the other save button — that one adds stock.
   - [ ] You see **"Draft saved"** and it appears in the list as a draft
4. **Delete** that test draft.
   - [ ] It disappears from the list

### Test 3 — Prep Recipes (no stock change)

1. Open **Prep Recipes**.
   - [ ] The page opens normally
2. **Only if you already have at least one prep recipe:** click **Edit** on it,
   change nothing, click **Save recipe**.
   - [ ] You see **"Prep recipe saved"**
3. **Don't** produce a batch — that changes stock.

### Test 4 — A new browser tab

1. Copy your website's address. Open a **new tab** (Ctrl + T), paste it, and add
   `/ingredients` to the end. Press Enter.
2. Add `TEST 2 - delete me`.
   - [ ] **"Ingredient added"** and it appears in the list
3. Delete it.

### Test 5 — Only if you have an owner with more than one branch

1. Log in as that owner. Open a **new tab** and go to `/ingredients`.
2. Try to add `TEST 3 - delete me`.
   - [ ] You're told **"Choose a branch first"** and taken to the branch picker
3. Pick a branch. You're brought back. Add it again.
   - [ ] It's saved and appears in the list. Then delete it.

---

## Emergency undo

Use this if your live site breaks after this change.

**Fastest — Netlify (about 10 seconds):**
1. **app.netlify.com** → your site → **Deploys**.
2. Click the entry **just below** the newest one (titled *"Created useActiveBranch hook"*).
3. Click **Publish deploy** and confirm.
4. Your live site is back to the previous version. **Tell me straight away** —
   Lovable still has the new code, and I need to fix it before your next change.
   If Netlify says automatic publishing is now locked or stopped, include that
   in your message and I'll tell you how to switch it back on.

**Alternative — Lovable:** restore the previous version in Lovable's version
history.

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Part 3:** did the top Netlify entry say Published?
3. **Tests 1–4:** a tick or cross for each checkbox (Test 5 too, if you ran it)


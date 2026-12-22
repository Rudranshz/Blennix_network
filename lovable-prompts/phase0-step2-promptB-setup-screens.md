# Prompt B — Setup screens save to the correct branch

## Where we are

```
Phase 0  Fix bugs that would break syncing    ◄── HERE: Step 2, Prompt B of 3
Phase 1  Make stock and order numbers safe to sync
Phase 2  App opens without internet
Phase 3  Local server on your laptop
Phase 4  Sync between local server and Supabase
Phase 5  Mini-PC in a real restaurant
```

Prompt A fixed the stock screens. This one fixes the **setup screens**, so menu
categories, menu items, payment methods, new tables and table seating records
all carry the branch label the local server will need.

## What changes for your staff

| Who | What they notice |
|---|---|
| Owners and managers with **one** branch (most users) | **Nothing** |
| Owners with **several** branches | New menu items, payment methods and tables go to the branch chosen at the start of the shift. If none was chosen in that tab, they're asked to pick one first |

**Files changed:** 3 — Menu Management, Payment Methods, Tables.
**Database:** no change.

---

## Part 1 — Paste this into Lovable

Copy **everything inside the box** and paste it into Lovable as **one message**.
Click nothing else afterwards: your live site updates by itself in about
30 seconds.

````text
I need 12 small edits across THREE files. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. The file src/hooks/useActiveBranch.ts must exist and contain: export const useActiveBranch
2. Every FIND text below must appear exactly once in the file it belongs to. Note that some FIND texts look similar across files, so always apply each edit to the file named in its heading.
3. src/pages/MenuManagementPage.tsx must contain: const navigate = useNavigate();
4. src/pages/PaymentMethodsPage.tsx and src/pages/TablesPage.tsx must NOT contain: const navigate
5. None of these three files may already contain the text useActiveBranch.
If ANY check fails, STOP. Do not change anything in any file. Tell me which check failed and paste the relevant part of that file.

THE EDITS (make exactly these, nothing else):

=== FILE: src/pages/MenuManagementPage.tsx ===

EDIT 1 of 12 (in src/pages/MenuManagementPage.tsx)
FIND this exact text:
```tsx
import { useToast } from "@/hooks/use-toast";
```
REPLACE it with:
```tsx
import { useToast } from "@/hooks/use-toast";
import { useActiveBranch } from "@/hooks/useActiveBranch";
```

EDIT 2 of 12 (in src/pages/MenuManagementPage.tsx)
FIND this exact text:
```tsx
  const { toast } = useToast();
  const navigate = useNavigate();
```
REPLACE it with:
```tsx
  const { toast } = useToast();
  const navigate = useNavigate();

  // The branch this menu belongs to. Without it, new categories and items
  // were saved with no branch and then disappeared from every screen.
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
      navigate(`/pos/start?next=${encodeURIComponent("/menu-management")}`);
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

EDIT 3 of 12 (in src/pages/MenuManagementPage.tsx)
FIND this exact text:
```tsx
    } else {
      await supabase.from("menu_categories").insert({ name: catName.trim(), sort_order: categories.length });
    }
```
REPLACE it with:
```tsx
    } else {
      if (!ensureBranch()) return;
      await supabase.from("menu_categories").insert({ name: catName.trim(), sort_order: categories.length, branch_id: branchId });
    }
```

EDIT 4 of 12 (in src/pages/MenuManagementPage.tsx)
FIND this exact text:
```tsx
    } else {
      await supabase.from("menu_items").insert(payload);
    }
```
REPLACE it with:
```tsx
    } else {
      if (!ensureBranch()) return;
      await supabase.from("menu_items").insert({ ...payload, branch_id: branchId });
    }
```

=== FILE: src/pages/PaymentMethodsPage.tsx ===

EDIT 5 of 12 (in src/pages/PaymentMethodsPage.tsx)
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

EDIT 6 of 12 (in src/pages/PaymentMethodsPage.tsx)
FIND this exact text:
```tsx
  const { user, isAtLeast } = useAuth();
  const { toast } = useToast();
```
REPLACE it with:
```tsx
  const { user, isAtLeast } = useAuth();
  const { toast } = useToast();
  const navigate = useNavigate();

  // The branch this payment method belongs to. Without it, the method was
  // saved with no branch and then disappeared from every screen.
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
      navigate(`/pos/start?next=${encodeURIComponent("/payment-methods")}`);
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

EDIT 7 of 12 (in src/pages/PaymentMethodsPage.tsx)
FIND this exact text:
```tsx
    if (!name.trim()) return;
    setSaving(true);
    const code = slugify(name);
```
REPLACE it with:
```tsx
    if (!name.trim()) return;
    if (!ensureBranch()) return;
    setSaving(true);
    const code = slugify(name);
```

EDIT 8 of 12 (in src/pages/PaymentMethodsPage.tsx)
FIND this exact text:
```tsx
      icon,
      created_by: user?.id,
    });
```
REPLACE it with:
```tsx
      icon,
      created_by: user?.id,
      branch_id: branchId,
    });
```

=== FILE: src/pages/TablesPage.tsx ===

EDIT 9 of 12 (in src/pages/TablesPage.tsx)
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

EDIT 10 of 12 (in src/pages/TablesPage.tsx)
FIND this exact text:
```tsx
  const { toast } = useToast();
  const { isAtLeast } = useAuth();
```
REPLACE it with:
```tsx
  const { toast } = useToast();
  const { isAtLeast } = useAuth();
  const navigate = useNavigate();

  // The branch new tables belong to. Without it, a new table was saved with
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
      navigate(`/pos/start?next=${encodeURIComponent("/tables")}`);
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

EDIT 11 of 12 (in src/pages/TablesPage.tsx)
FIND this exact text:
```tsx
    if (newStatus === "occupied") {
      await supabase.from("table_sessions").insert({ table_id: tableId, seated_at: new Date().toISOString() });
    }
```
REPLACE it with:
```tsx
    if (newStatus === "occupied") {
      // Label the seating record with the table's own branch, so it belongs to
      // the same restaurant as the table itself.
      const seatedBranchId = tables.find((t) => t.id === tableId)?.branch_id ?? branchId;
      await supabase.from("table_sessions").insert({ table_id: tableId, seated_at: new Date().toISOString(), branch_id: seatedBranchId });
    }
```

EDIT 12 of 12 (in src/pages/TablesPage.tsx)
FIND this exact text:
```tsx
              const { error } = await supabase.from("restaurant_tables").insert({
                table_number: num,
                seats: Number(newSeats) || 4,
                section: newSection.trim() || "Main",
              });
```
REPLACE it with:
```tsx
              if (!ensureBranch()) return;
              const { error } = await supabase.from("restaurant_tables").insert({
                table_number: num,
                seats: Number(newSeats) || 4,
                section: newSection.trim() || "Main",
                branch_id: branchId,
              });
```

RULES:
- Change only these three files: src/pages/MenuManagementPage.tsx, src/pages/PaymentMethodsPage.tsx, src/pages/TablesPage.tsx. Do not modify, create or delete any other file.
- Make only the replacements above. Keep everything else in each file exactly as it is.
- Do not refactor, reformat or "improve" anything, and keep all comments.
- Do not create any database migration.

AFTER THE EDITS, CHECK:
- The project builds with no TypeScript errors.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly three).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| Changed exactly 3 files, builds with no errors | Go to Part 3 |
| It **stopped** at a safety check | Nothing is broken. Send me its full reply |
| It changed other files or made extra changes | Use **Emergency undo** below, send me a screenshot |
| Build or TypeScript errors | Send me the exact error text |

---

## Part 3 — Confirm it reached your live site

1. Wait **1 minute** after Lovable finishes.
2. Open **app.netlify.com** → your site → **Deploys** (press **F5** to refresh).
3. Look at the **top row**.
   - [ ] A **new row from today**, marked **Published** → go to Part 4
   - [ ] It says **Skipped** or **Failed** → stop, send me a screenshot. Skipped
     usually means your Netlify credits ran out, so your live site still has the
     old version
   - [ ] **No new row** after 3 minutes → stop and tell me

Then **hard-refresh your app** (**Ctrl + F5**) so your browser loads the new
version before testing.

---

## Part 4 — Test it

On your **live website**, logged in as the **owner**. Each test creates
something and then deletes it.

### Test 1 — Menu (sidebar: **Menu & Recipes → Menu Management**)

1. Add a category named `TEST CAT - delete me`
   - [ ] "Category added", and it appears
2. Add an item inside it: name `TEST ITEM - delete me`, price `1`
   - [ ] "Item added", and it appears
3. **Delete the item**, then **delete the category**
   - [ ] Both disappear

⚠️ Delete the item promptly — while it exists, it can be sold on the Billing screen.

### Test 2 — Payment Methods (sidebar: **Settings → Payment Methods**)

1. Add a method named `TEST PAY - delete me`, any type
   - [ ] "Payment method added", and it appears
2. Delete it
   - [ ] It disappears

### Test 3 — Tables (sidebar: **Point of Sale → Tables**)

Use a table number you don't really use, such as `99`.

1. Add a table: number `99`, seats `4`, section `Main`
   - [ ] "Table 99 added", and it appears
2. Click table 99 and set it to **Occupied**
   - [ ] It shows as occupied
3. Set it back to **Available** (or use **Clear table**)
   - [ ] It shows as available
4. **Delete table 99**
   - [ ] It disappears (its seating records are removed automatically)

### Test 4 — Nothing else broke

- [ ] **Billing** opens and shows your menu items as usual

---

## Emergency undo

If your live site breaks:

1. **app.netlify.com** → your site → **Deploys**
2. Click the row **below** the newest one (the Prompt A deploy, *"Made 12 edits across 3 files"*)
3. Click **Publish deploy** and confirm

Your site returns to the previous version in seconds. Tell me straight away if
you use this.

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Part 3:** did it say "Prompt B IS live"?
3. **Tests 1–4:** a tick or cross for each checkbox


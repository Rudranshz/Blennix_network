# Phase 0 · Step 2b — Add a helper that knows the current branch

**Nothing in your app changes in this step.** It adds one new file that nothing
uses yet. The next steps switch screens over to it, one group at a time.

## Why a helper

Three screens (Ingredients, Purchase Orders, Prep Recipes) decide the branch
like this: *"take the first branch listed in the user's roles."* For an owner,
that list has no branch, so new items get saved with **no branch** and then
disappear from every screen.

The helper decides the branch properly:

1. **The branch chosen at the start of the shift.** This is the right answer for
   owners with several branches.
2. **If no shift was started in this browser tab**, and the user has exactly one
   branch, it uses that branch.
3. **Otherwise it refuses to guess.** Screens will then ask the user to choose a
   branch, instead of silently saving to nowhere.

## What changes

| | |
|---|---|
| Files created | **One:** `src/hooks/useActiveBranch.ts` |
| Files changed | None |
| Screens | None |
| Database | None |

---

## Part 1 — Send this prompt to Lovable

Copy **everything inside the box** and paste it into Lovable as one message.

````text
I need you to add ONE new file. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. The file src/hooks/useActiveBranch.ts must NOT already exist.
2. The file src/hooks/usePosSession.tsx must contain all three of these texts:
   export const usePosSession
   ready: boolean
   branch_id: string
3. The file src/hooks/useAuth.tsx must contain: export const useAuth
4. The file src/integrations/supabase/client.ts must contain: export const supabase
If ANY check fails, STOP. Do not create or change anything. Tell me which check failed and paste the relevant part of that file.

THE CHANGE:
Create the new file src/hooks/useActiveBranch.ts with the code below, exactly as written, character for character.

RULES:
- Do not import or use this hook anywhere yet. It will be used in later steps.
- Do not modify, rename or delete any other file.
- Do not refactor, shorten or "improve" the code, and keep all of its comments.
- Do not create any database migration.

WHEN DONE, reply with:
1. The list of files you created or changed (it should be exactly one new file).
2. Whether the project builds with no TypeScript errors.

Here is the complete new file:

```ts
import { useEffect, useState } from "react";
import { supabase } from "@/integrations/supabase/client";
import { useAuth } from "@/hooks/useAuth";
import { usePosSession } from "@/hooks/usePosSession";

export interface ActiveBranch {
  /** Branch that new records must be saved to, or null when it cannot be decided. */
  branchId: string | null;
  branchName: string | null;
  /** Still being worked out. Callers should not save yet. */
  loading: boolean;
  /**
   * The user can reach more than one branch but has not chosen one in this
   * tab. Saving now would create a record with no branch, which then
   * disappears from every screen, so callers must stop and send the user to
   * /pos/start to pick one.
   */
  needsChoice: boolean;
}

type Fallback = { userId: string; id: string | null; name: string | null; count: number };

/**
 * The branch that new records belong to.
 *
 * 1. The branch chosen at the start of the shift (/pos/start). This is the
 *    only reliable answer for an owner with several branches.
 * 2. Otherwise, the user's only branch, if they can reach exactly one. This
 *    keeps single-branch users working in a tab where no shift was started.
 * 3. Otherwise null. It never guesses between several branches.
 *
 * Replaces `roles.find((r) => r.branch_id)?.branch_id`, which is null for
 * owners (their role row has no branch) and arbitrary for anyone with more
 * than one role row.
 */
export const useActiveBranch = (): ActiveBranch => {
  const { user } = useAuth();
  const { session, ready } = usePosSession();
  const [fallback, setFallback] = useState<Fallback | null>(null);

  const sessionBranchId = session?.branch_id ?? null;
  const userId = user?.id ?? null;

  useEffect(() => {
    if (!ready || sessionBranchId || !userId) return;
    let cancelled = false;
    (async () => {
      // RLS already limits this to branches the user may access, so two rows
      // are enough to tell "exactly one" apart from "several".
      const { data } = await supabase
        .from("branches")
        .select("id, name")
        .eq("is_active", true)
        .limit(2);
      if (cancelled) return;
      const rows = data ?? [];
      setFallback({
        userId,
        id: rows.length === 1 ? rows[0].id : null,
        name: rows.length === 1 ? rows[0].name : null,
        count: rows.length,
      });
    })();
    return () => {
      cancelled = true;
    };
  }, [ready, sessionBranchId, userId]);

  if (sessionBranchId) {
    return {
      branchId: sessionBranchId,
      branchName: session?.branch_name ?? null,
      loading: false,
      needsChoice: false,
    };
  }
  if (!userId) {
    return { branchId: null, branchName: null, loading: !ready, needsChoice: false };
  }
  // A result worked out for a previous user is ignored until it is refreshed.
  const current = fallback && fallback.userId === userId ? fallback : null;
  if (!ready || !current) {
    return { branchId: null, branchName: null, loading: true, needsChoice: false };
  }
  if (current.id) {
    return { branchId: current.id, branchName: current.name, loading: false, needsChoice: false };
  }
  return { branchId: null, branchName: null, loading: false, needsChoice: current.count > 1 };
};
```
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What it means | What you do |
|---|---|---|
| Created exactly one new file, builds with no errors | ✅ Good | Go to Part 3 |
| It **stopped** at a safety check | The code differs from what I expected | Nothing is broken. Send me Lovable's full reply |
| It changed other files, or started using the hook somewhere | ❌ Went off track | Go back (see below) and send me a screenshot |
| It reports build or TypeScript errors | Something doesn't fit | Send me the exact error text |

---

## Part 3 — Test

Nothing should look different. Open these in your live app and click around:

- [ ] Owner Dashboard
- [ ] Billing
- [ ] Ingredients
- [ ] Purchase Orders

All four should work exactly as before.

Reminder: **Lovable's preview uses your real database.** Don't place test orders
there.

---

## If something goes wrong

There's no database change, so going back is simple. Either restore the previous
version in Lovable's version history, or send Lovable:

*"Delete the file src/hooks/useActiveBranch.ts and change nothing else."*

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Whether the four screens work normally**


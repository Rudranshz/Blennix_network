# Phase 0 · Step 1 — Stop "Reset data" from wiping every restaurant

## What this fixes

On the Owner Dashboard there is a **Reset data** button. Behind it is a small
server program called `owner-reset-data`.

Today that program deletes orders, stock, purchase orders and wastage logs from
**every restaurant on your platform**, not just the owner who pressed the
button. One owner pressing it would destroy every other restaurant's data.

After this step it deletes **only the branches that owner owns or manages**.

## What changes, and what does not

| | |
|---|---|
| Files changed | **One:** `supabase/functions/owner-reset-data/index.ts` |
| Screens changed | None |
| Database structure changed | None |
| Staff, billing, orders | Not affected |
| The Reset button | Still works, but only clears that owner's own branches (all of them, if they own several) |
| Super admins | Refused unless they name exact branches. Previously they could wipe everything |

## Before you start

1. **Backup.** If you can open your Supabase dashboard: **Database → Backups**,
   and confirm a recent backup exists. If your database is managed inside
   Lovable and you cannot see this, skip it and tell me.
2. **Do not press the "Reset data" button in the app at any point during this
   step.** Every test below is done a safer way.

---

## Part 1 — Send this prompt to Lovable

Copy **everything inside the box below** and paste it into the Lovable chat as
one message.

If Lovable says the message is too long, stop and tell me — I will split it.

````text
I need a security fix to ONE file only. Please follow these instructions exactly.

SAFETY CHECK FIRST (do not skip this):
Open the file supabase/functions/owner-reset-data/index.ts
It should currently delete rows using this exact text: .not("id", "is", null)
- If the file does NOT contain that text, STOP. Do not change anything at all. Reply with the full current contents of that file.
- If it does contain that text, continue.

THE CHANGE:
Replace the ENTIRE contents of supabase/functions/owner-reset-data/index.ts with the code below, exactly as written, character for character.

RULES:
- Do not modify, rename, create or delete any other file.
- Do not refactor, reformat, shorten or "improve" this code, and keep all of its comments. The branch filtering, the admin refusal and the dry_run handling are intentional security behaviour.
- Do not change the Owner Dashboard, the Reset data button, or any other screen.
- Do not create any database migration.
- After replacing the file, deploy the owner-reset-data edge function.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly one).
2. Whether the owner-reset-data edge function was deployed.

Here is the complete new file:

```ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const respond = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

/** Supabase URL length limits bite on large .in() lists, so page them. */
const CHUNK = 200;
const chunked = <T>(xs: T[]): T[][] => {
  const out: T[][] = [];
  for (let i = 0; i < xs.length; i += CHUNK) out.push(xs.slice(i, i + CHUNK));
  return out;
};

/**
 * Branches the caller may reset. Mirrors public.get_user_branch_ids():
 * directly assigned + owned via restaurant + managed.
 *
 * Platform admins deliberately get an EMPTY list here. They can reach every
 * branch, so defaulting them to "everything" is precisely the bug this
 * function used to have. They must name the branches explicitly.
 */
const accessibleBranchIds = async (admin: any, userId: string): Promise<string[]> => {
  const ids = new Set<string>();

  const { data: roleRows } = await admin
    .from("user_roles")
    .select("branch_id, is_active")
    .eq("user_id", userId);
  for (const r of roleRows ?? []) {
    if (r.branch_id && r.is_active !== false) ids.add(r.branch_id);
  }

  const { data: owned } = await admin
    .from("restaurants")
    .select("id")
    .eq("owner_user_id", userId)
    .eq("is_active", true);
  const restaurantIds = (owned ?? []).map((r: any) => r.id);
  if (restaurantIds.length) {
    const { data: ownedBranches } = await admin
      .from("branches")
      .select("id")
      .in("restaurant_id", restaurantIds)
      .eq("is_active", true);
    for (const b of ownedBranches ?? []) ids.add(b.id);
  }

  const { data: managed } = await admin
    .from("branches")
    .select("id")
    .eq("manager_user_id", userId)
    .eq("is_active", true);
  for (const b of managed ?? []) ids.add(b.id);

  return Array.from(ids);
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: corsHeaders });

  try {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    const auth = req.headers.get("Authorization");
    if (!auth) return respond({ ok: false, error: "Missing Authorization" });
    const { data: { user } } = await admin.auth.getUser(auth.replace("Bearer ", ""));
    if (!user) return respond({ ok: false, error: "Unauthorized" });

    const { data: callerRoles } = await admin
      .from("user_roles")
      .select("role")
      .eq("user_id", user.id);
    const roles = (callerRoles || []).map((r) => r.role);
    if (!roles.some((r) => ["super_admin", "admin", "owner"].includes(r))) {
      return respond({ ok: false, error: "Only owners and admins can reset data." });
    }
    const isPlatformAdmin = roles.some((r) => r === "super_admin" || r === "admin");

    const body = await req.json().catch(() => ({}));
    const { confirm, branch_ids, dry_run } = body || {};
    const isDryRun = dry_run === true;
    // A dry run deletes nothing, so it deliberately does NOT need the RESET
    // token. That matters for safety: the previous deployment of this function
    // ignored dry_run entirely, so a preview carrying the token would have been
    // executed as a real, platform-wide reset. Without the token, an older
    // deployment rejects the preview instead.
    if (!isDryRun && confirm !== "RESET") {
      return respond({ ok: false, error: "Confirmation token mismatch." });
    }

    // ---- Work out exactly which branches get wiped -------------------------
    const allowed = await accessibleBranchIds(admin, user.id);
    let targets: string[];

    if (Array.isArray(branch_ids) && branch_ids.length > 0) {
      const requested = branch_ids.filter((b: unknown): b is string => typeof b === "string");
      if (isPlatformAdmin) {
        // Admins may name any branch, but it has to actually exist.
        const { data: found } = await admin.from("branches").select("id").in("id", requested);
        targets = (found ?? []).map((b: any) => b.id);
        const missing = requested.filter((id) => !targets.includes(id));
        if (missing.length) {
          return respond({ ok: false, error: `Unknown branch id(s): ${missing.join(", ")}` });
        }
      } else {
        const denied = requested.filter((id) => !allowed.includes(id));
        if (denied.length) {
          return respond({ ok: false, error: "You can only reset branches you own or manage." });
        }
        targets = requested;
      }
    } else if (isPlatformAdmin) {
      // The old behaviour here was "delete every row in the database".
      // Refuse rather than guess.
      return respond({
        ok: false,
        error: "Platform admins must pass branch_ids explicitly. Refusing to reset every branch.",
      });
    } else {
      targets = allowed;
    }

    if (targets.length === 0) {
      return respond({ ok: false, error: "No branches available to reset." });
    }

    // ---- Child rows are reached through their parents ----------------------
    const orderIds: string[] = [];
    for (const group of chunked(targets)) {
      const { data } = await admin.from("orders").select("id").in("branch_id", group);
      for (const o of data ?? []) orderIds.push(o.id);
    }
    const poIds: string[] = [];
    for (const group of chunked(targets)) {
      const { data } = await admin.from("purchase_orders").select("id").in("branch_id", group);
      for (const p of data ?? []) poIds.push(p.id);
    }

    if (isDryRun) {
      const counts: Record<string, number> = {};
      const countable = [
        "orders",
        "purchase_orders",
        "wastage_logs",
        "stock_transactions",
        "stock_alerts",
        "prep_batches",
        "table_sessions",
        "daily_summaries",
      ];
      for (const t of countable) {
        let total = 0;
        for (const group of chunked(targets)) {
          const { count } = await admin
            .from(t)
            .select("id", { count: "exact", head: true })
            .in("branch_id", group);
          total += count ?? 0;
        }
        counts[t] = total;
      }
      counts["order_items_via_orders"] = orderIds.length;
      counts["po_items_via_purchase_orders"] = poIds.length;
      return respond({ ok: true, dry_run: true, branches: targets, counts });
    }

    // Collected rather than just logged: the old version answered "ok" even
    // when a delete failed, so an owner could believe a reset completed when
    // half their data was still there.
    const failures: string[] = [];
    const note = (label: string, error: { message: string } | null) => {
      if (!error) return;
      console.error(`reset ${label}`, error.message);
      failures.push(`${label}: ${error.message}`);
    };

    // ---- Delete, children first --------------------------------------------
    for (const group of chunked(orderIds)) {
      const { error } = await admin.from("order_items").delete().in("order_id", group);
      note("order_items", error);
    }
    for (const group of chunked(poIds)) {
      const { error } = await admin.from("purchase_order_items").delete().in("purchase_order_id", group);
      note("purchase_order_items", error);
    }

    const branchScoped = [
      "stock_alerts",
      "stock_transactions",
      "wastage_logs",
      "purchase_orders",
      "table_sessions",
      "orders",
      "daily_summaries",
      "prep_batches",
    ];
    for (const t of branchScoped) {
      for (const group of chunked(targets)) {
        const { error } = await admin.from(t).delete().in("branch_id", group);
        note(t, error);
      }
    }

    // Zero the stock and free the tables for these branches only.
    for (const group of chunked(targets)) {
      const { error: ingErr } = await admin
        .from("ingredients")
        .update({ current_stock: 0, expiry_date: null, last_restocked: null, status: "out" })
        .in("branch_id", group);
      note("ingredients", ingErr);
      const { error: tableErr } = await admin
        .from("restaurant_tables")
        .update({ status: "available" })
        .in("branch_id", group);
      note("restaurant_tables", tableErr);
    }

    await admin.from("user_audit_log").insert({
      actor_id: user.id,
      actor_email: user.email ?? null,
      action: "owner_reset_data",
      details: {
        branch_ids: targets,
        orders_deleted: orderIds.length,
        purchase_orders_deleted: poIds.length,
        tables_cleared: [...branchScoped, "order_items", "purchase_order_items"],
        failures,
      },
    });

    if (failures.length) {
      return respond({
        ok: false,
        error: `Reset only partly completed. Failed: ${failures.join("; ")}`,
        branches: targets,
      });
    }

    return respond({ ok: true, branches: targets, orders_deleted: orderIds.length });
  } catch (e) {
    return respond({ ok: false, error: (e as Error).message });
  }
});
```
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What it means | What you do |
|---|---|---|
| Changed exactly one file and deployed the function | ✅ Good | Go to Part 3 |
| It **stopped** because the safety check failed | The file changed since my copy | Nothing is broken. Send me Lovable's full reply |
| It changed **other files too**, or says it "improved" or "refactored" the code | ❌ Went off track | Go back (see "If something goes wrong") and send me a screenshot |
| It asks you to approve a deploy | Normal | Approve it |

---

## Part 3 — Test it (safe: deletes nothing)

### Why these tests are safe

The tests ask for a **preview only**. They never send the word `RESET`.

That is on purpose. If Lovable had not finished deploying, the **old** program
would answer instead. The old program ignores "preview", but it refuses any
request without the word `RESET`. So even in the worst case, the test just gets
refused. **Never add `confirm: "RESET"` to these tests.**

### Test A — Owner preview

1. Open your live app in **Chrome** and log in **as an owner**.
2. Press **Ctrl + Shift + J**. This opens the **Console** directly.
   (On Lenovo laptops, F12 opens a Lenovo shortcut instead. If Ctrl + Shift + J
   does nothing, right-click anywhere on the page → **Inspect** → **Console** tab.)
3. If Chrome shows a warning about pasting, type `allow pasting` and press
   **Enter**.
4. Paste this and press **Enter**:

```js
(async () => {
  const key = Object.keys(localStorage).find(k => k.startsWith("sb-") && k.endsWith("-auth-token"));
  if (!key) return console.log("Not logged in on this tab. Log in first, then run this again.");
  const token = JSON.parse(localStorage.getItem(key)).access_token;
  const res = await fetch("https://zkmtqgbbnilwmurovarc.supabase.co/functions/v1/owner-reset-data", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Authorization": "Bearer " + token,
      "apikey": "<YOUR_SUPABASE_ANON_KEY>"
    },
    // Preview only. NEVER add confirm: "RESET" here.
    body: JSON.stringify({ dry_run: true })
  });
  console.log("Status:", res.status);
  console.log(JSON.stringify(await res.json(), null, 2));
})();
```

**Reading the result:**

| You see | Meaning | What you do |
|---|---|---|
| `"ok": true` and `"dry_run": true`, with `branches` and `counts` | ✅ New version is live | Check the three points below |
| `"Confirmation token mismatch."` | Old version still live. **Nothing was deleted.** | Wait 2 minutes and run it again. Still the same? Tell me |
| `"Unauthorized"` or status `401` | Login expired | Log out, log in, run again. Still failing? Send me a screenshot |
| `"No branches available to reset."` | This owner has no active branch | Try a different owner account, or tell me |

**If you got `"ok": true`, check:**

- [ ] `branches` lists **only** this owner's branches — not other restaurants'
- [ ] The `counts` look like **this restaurant's** amount of data
- [ ] Refresh the app — your orders and stock are **still there**

### Test B — Super admin is refused

1. Log out. Log in as a **super admin**.
2. Press **Ctrl + Shift + J** to open the Console, and paste the **same snippet** as Test A.

**Expected:**

```
"ok": false,
"error": "Platform admins must pass branch_ids explicitly. Refusing to reset every branch."
```

That refusal is the fix working.

### Test C — Nothing else changed

Log back in as the owner and open each of these. Each should look and work
exactly as before:

- [ ] Owner Dashboard (the **Reset data** button is still there — **do not press it**)
- [ ] Billing
- [ ] Active Orders

---

## If something goes wrong

This step changes **no database structure**, so going back is simple.

1. In Lovable, open the **version history** and restore the version from just
   before this change.
2. Make sure the `owner-reset-data` function is deployed again (ask Lovable:
   *"Deploy the owner-reset-data edge function."*).
3. **Tell me immediately.** Going back restores the old, dangerous version, so we
   need to fix it again quickly.

---

## What to send me

1. **Lovable's reply** after Part 1 (copy the text or take a screenshot)
2. **Test A output** (the text printed in the Console)
3. **Test B output**
4. A screenshot of anything that looked wrong

The outputs only contain branch IDs and record counts. Nothing else is needed.

After this step is confirmed, send me a **fresh download of your code** and we
move to **Step 2** (saving items to the correct branch).


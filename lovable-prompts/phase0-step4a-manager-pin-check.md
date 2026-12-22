# Phase 0 · Last item, part 1 — Add the manager PIN check (no behaviour change)

## The problem

Nine dialogs ask for a manager PIN before cancelling an order, voiding an item,
refunding, reopening a bill, giving a discount and so on. **None of them checks
it.** The only check anywhere in the app is "is it at least 4 characters", so
**any employee can type 1111 and cancel orders or issue refunds.**

## What this part does

It adds the machinery and **nothing else**:

- a small server function that checks a PIN against the real managers of a branch
- a helper for the app to call it

**No dialog uses it yet, so nothing in your app behaves differently.** Part 2
wires it in, once you have confirmed this part works.

## Why the check must be on the server

To check a PIN in the browser, the app would have to download every manager's
PIN to every till. The server only ever answers yes or no.

It also blocks guessing: a 4-digit PIN has 10,000 combinations, so after 5 wrong
attempts in 5 minutes it stops answering. Every attempt is recorded in your
audit log.

**Files added:** 2 new files. Nothing existing is changed.

---

## Part 1 — Paste this into Lovable

````text
I need you to create TWO new files and deploy one edge function. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. supabase/functions/verify-manager-pin/index.ts must NOT already exist.
2. src/lib/verifyManagerPin.ts must NOT already exist.
3. The database function public.get_user_branch_ids(uuid) must exist.
4. The table public.profiles must have a column named pos_pin.
If ANY check fails, STOP. Create nothing. Tell me which check failed.

NEW FILE 1 - create supabase/functions/verify-manager-pin/index.ts with exactly this content:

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

// Roles allowed to approve a cancellation, refund, void or discount.
const APPROVER_ROLES = ["super_admin", "admin", "owner", "branch_manager"];
// A 4-digit PIN has only 10,000 combinations, so repeated guessing is blocked.
const MAX_FAILURES = 5;
const WINDOW_MINUTES = 5;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: corsHeaders });

  try {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    const auth = req.headers.get("Authorization");
    if (!auth) return respond({ ok: false, error: "Missing Authorization" });
    const { data: { user: caller } } = await admin.auth.getUser(auth.replace("Bearer ", ""));
    if (!caller) return respond({ ok: false, error: "Please sign in again" });

    const body = await req.json().catch(() => ({}));
    const pin = typeof body.pin === "string" ? body.pin.trim() : "";
    const branchId = typeof body.branch_id === "string" ? body.branch_id : "";

    // Deliberately vague: never reveal whether a PIN exists.
    const DENIED = { ok: false, error: "That PIN is not valid for this branch" };

    if (!/^[0-9]{4}$/.test(pin) || !branchId) return respond(DENIED);

    // The till must be working in the branch it is asking about, so staff in one
    // restaurant cannot guess at another restaurant's PINs.
    const { data: callerBranches } = await admin.rpc("get_user_branch_ids", { _user_id: caller.id });
    const { data: callerRoles } = await admin
      .from("user_roles")
      .select("role, is_active")
      .eq("user_id", caller.id);
    const activeRoles = (callerRoles ?? [])
      .filter((r: any) => r.is_active !== false)
      .map((r: any) => r.role);
    const callerIsPlatformAdmin = activeRoles.some((r: string) => r === "super_admin" || r === "admin");
    if (!callerIsPlatformAdmin && !(((callerBranches as string[]) ?? []).includes(branchId))) {
      return respond(DENIED);
    }

    // Too many recent failures from this user: stop, so the PIN cannot be guessed.
    const since = new Date(Date.now() - WINDOW_MINUTES * 60 * 1000).toISOString();
    const { count: recentFailures } = await admin
      .from("user_audit_log")
      .select("id", { count: "exact", head: true })
      .eq("actor_id", caller.id)
      .eq("action", "manager_pin_failed")
      .gte("created_at", since);
    if ((recentFailures ?? 0) >= MAX_FAILURES) {
      return respond({ ok: false, error: "Too many incorrect PINs. Wait a few minutes and try again." });
    }

    const recordFailure = async () => {
      await admin.from("user_audit_log").insert({
        actor_id: caller.id,
        actor_email: caller.email ?? null,
        action: "manager_pin_failed",
        details: { branch_id: branchId },
      });
    };

    // Who holds this PIN? Service role only, so PINs never reach the browser.
    const { data: matches } = await admin
      .from("profiles")
      .select("user_id, full_name, is_active")
      .eq("pos_pin", pin);

    const candidates = (matches ?? []).filter((p: any) => p.is_active !== false);
    if (candidates.length === 0) {
      await recordFailure();
      return respond(DENIED);
    }

    for (const candidate of candidates) {
      const { data: roles } = await admin
        .from("user_roles")
        .select("role, is_active")
        .eq("user_id", candidate.user_id);
      const approverRoles = (roles ?? [])
        .filter((r: any) => r.is_active !== false)
        .map((r: any) => r.role)
        .filter((r: string) => APPROVER_ROLES.includes(r));
      if (approverRoles.length === 0) continue;

      const isPlatformAdmin = approverRoles.some((r: string) => r === "super_admin" || r === "admin");
      if (!isPlatformAdmin) {
        const { data: branches } = await admin.rpc("get_user_branch_ids", { _user_id: candidate.user_id });
        if (!(((branches as string[]) ?? []).includes(branchId))) continue;
      }

      await admin.from("user_audit_log").insert({
        actor_id: caller.id,
        actor_email: caller.email ?? null,
        action: "manager_pin_verified",
        target_user_id: candidate.user_id,
        details: { branch_id: branchId, approver_role: approverRoles[0] },
      });

      return respond({ ok: true, manager_name: candidate.full_name ?? null });
    }

    await recordFailure();
    return respond(DENIED);
  } catch (e) {
    return respond({ ok: false, error: (e as Error).message }, 500);
  }
});
```

NEW FILE 2 - create src/lib/verifyManagerPin.ts with exactly this content:

```ts
import { supabase } from "@/integrations/supabase/client";

export interface PinCheckResult {
  ok: boolean;
  /** Message to show the user when the PIN was not accepted. */
  error?: string;
  /** Who approved it, for the confirmation message. */
  managerName?: string | null;
}

/**
 * Check a manager PIN before a cancellation, refund, void or discount.
 *
 * The check happens on the server on purpose. Managers' PINs must never be sent
 * to a till, so the browser only ever learns yes or no. Repeated wrong guesses
 * are blocked server-side, because a 4-digit PIN has only 10,000 combinations.
 */
export const verifyManagerPin = async (
  pin: string,
  branchId: string | null,
): Promise<PinCheckResult> => {
  if (!/^[0-9]{4}$/.test(pin)) {
    return { ok: false, error: "Enter the 4-digit manager PIN" };
  }
  if (!branchId) {
    return { ok: false, error: "No branch selected. Start a shift first." };
  }

  const { data, error } = await supabase.functions.invoke("verify-manager-pin", {
    body: { pin, branch_id: branchId },
  });

  if (error) {
    return { ok: false, error: "Could not check the PIN. Please try again." };
  }
  if (!data?.ok) {
    return { ok: false, error: data?.error || "That PIN is not valid for this branch" };
  }
  return { ok: true, managerName: data.manager_name ?? null };
};
```

RULES:
- Create only these two files. Do not modify, rename or delete any other file.
- Do not import or call verifyManagerPin anywhere yet. It is wired into the dialogs in a later step.
- Do not change any dialog, page or component.
- Do not create any database migration.
- Deploy the verify-manager-pin edge function.

WHEN DONE, reply with:
1. The list of files you created or changed (it should be exactly two new files).
2. Whether the project builds with no TypeScript errors.
3. Whether the verify-manager-pin function was deployed.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| Two new files, builds clean, function deployed | Go to Part 3 |
| It **stopped** at a safety check | Send me its reply |
| It changed other files, or wired the helper in | Send me the list - it should not be used yet |
| Build errors | Send me the exact error text |

---

## Part 3 — Test the check works (about 3 minutes)

Your app is unchanged, so we test the server function directly.

**You need:** the branch ID, and a real manager or owner PIN. If you do not know
a PIN, open **Settings → Staff Management**, where PINs are listed, or set one
for yourself.

1. Log in to your live site as **any staff member** (an employee is the best test).
2. Press **Ctrl + Shift + J**, type `allow pasting` if asked.
3. Paste this, replacing `PUT-A-PIN-HERE` with a real manager or owner PIN:

```js
(async () => {
  const PIN = "PUT-A-PIN-HERE";
  const key = Object.keys(localStorage).find(k => k.startsWith("sb-") && k.endsWith("-auth-token"));
  const token = JSON.parse(localStorage.getItem(key)).access_token;
  const branchId = JSON.parse(sessionStorage.getItem("blennix.pos_session.v1") || "null")?.branch_id;
  console.log("Branch:", branchId || "NONE - start a shift first");
  const call = async (pin) => {
    const res = await fetch("https://zkmtqgbbnilwmurovarc.supabase.co/functions/v1/verify-manager-pin", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Bearer " + token, apikey: "<YOUR_SUPABASE_ANON_KEY>" },
      body: JSON.stringify({ pin, branch_id: branchId })
    });
    return res.json();
  };
  console.log("Wrong PIN 0000 ->", await call("0000"));
  console.log("Real PIN      ->", await call(PIN));
})();
```

Expected:

- [ ] **Wrong PIN 0000** shows `ok: false` with "That PIN is not valid for this branch"
- [ ] **Real PIN** shows `ok: true` and the manager's name
- [ ] If "Branch: NONE" appears, open **Billing** first to start a shift, then retry

If a **wrong** PIN ever returns `ok: true`, stop and tell me immediately.

**Note:** running the wrong-PIN test several times will trigger the guessing
block ("Too many incorrect PINs"). That is correct behaviour. Wait 5 minutes if
you want to test again.

---

## How to undo

Ask Lovable: *"Delete the files supabase/functions/verify-manager-pin/index.ts
and src/lib/verifyManagerPin.ts, and change nothing else."* Nothing uses them,
so removing them is safe.

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Part 3:** what the two console lines printed

# Step 3b — Settings are shared by every till in a branch

Run **Step 3a first**. This step makes the app use the table it created.

## What changes, and what does not

| | |
|---|---|
| Screens, buttons, layout | **No change** |
| How prices, tax or totals are calculated | **No change** |
| Before an owner presses Save | **No change at all** — every device keeps using its own values, exactly as today |
| After an owner presses Save once | Every till in that branch uses those values |

**Files changed:** 2 — `src/hooks/useSettings.ts` (replaced) and
`src/pages/SettingsPage.tsx` (4 small edits). Billing and Checkout are
**not** touched; they pick up the shared values on their own.

## Why it matters for the local server

The local server must be the single source of truth for a restaurant. While the
tax rate lives in each browser, two tills can bill differently and the server
has no way to correct them.

---

## Part 1 — Paste this into Lovable

Copy **everything inside the box** and paste it as **one message**.

````text
I need you to replace ONE file and make 4 small edits in ANOTHER. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. The table public.branch_settings must already exist (it was created in the previous step).
2. The file src/hooks/useActiveBranch.ts must exist and contain: export const useActiveBranch
3. src/pages/SettingsPage.tsx must NOT already contain the text useActiveBranch.
4. Each FIND text below must appear exactly once in src/pages/SettingsPage.tsx.
If ANY check fails, STOP. Do not change anything. Tell me which check failed.

CHANGE 1 - replace the whole contents of src/hooks/useSettings.ts with this, exactly as written:

```ts
import { useEffect, useMemo, useState } from "react";
import { supabase } from "@/integrations/supabase/client";
import { useActiveBranch } from "@/hooks/useActiveBranch";

export interface SurchargeConfig {
  pct: number;
  enabled: boolean;
}

export const TAKEAWAY_SURCHARGE_KEY = "__takeaway__";

export interface BlennixSettings {
  restaurantName: string;
  taxRate: number;
  taxLabel: string;
  serviceChargePct: number;
  currency: string;
  /** Keyed by section name. Special key TAKEAWAY_SURCHARGE_KEY holds the takeaway markup. */
  sectionSurcharges: Record<string, SurchargeConfig>;
}

const STORAGE_KEY = "blennix_settings";

export const normalizeSurcharges = (raw: unknown): Record<string, SurchargeConfig> => {
  if (!raw || typeof raw !== "object") return {};
  const out: Record<string, SurchargeConfig> = {};
  for (const [k, v] of Object.entries(raw as Record<string, unknown>)) {
    if (typeof v === "number") {
      out[k] = { pct: v, enabled: true };
    } else if (v && typeof v === "object") {
      const pct = Number((v as { pct?: unknown }).pct);
      const enabled = (v as { enabled?: unknown }).enabled !== false;
      if (!isNaN(pct)) out[k] = { pct, enabled };
    }
  }
  return out;
};

export const getSettings = (): BlennixSettings => {
  const saved = typeof window !== "undefined" ? localStorage.getItem(STORAGE_KEY) : null;
  const s = saved ? JSON.parse(saved) : {};
  return {
    restaurantName: s.restaurantName || "Blennix Restaurant",
    taxRate: parseFloat(s.taxRate || "5"),
    taxLabel: s.taxLabel || "GST",
    serviceChargePct: parseFloat(s.serviceChargePct || "5"),
    currency: s.currency || "\u20b9",
    sectionSurcharges: normalizeSurcharges(s.sectionSurcharges),
  };
};

/** Store values on this device and tell every open screen to re-read them. */
export const cacheSettings = (raw: Record<string, unknown>) => {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(raw));
    window.dispatchEvent(new Event("blennix_settings_changed"));
  } catch {
    /* storage unavailable - the screen keeps the values it already has */
  }
};

/**
 * Save settings for a whole branch, so every till bills the same way, and
 * update this device immediately. Before this existed, tax and charges lived
 * only in each browser, so two tills could bill at different rates.
 */
export const saveBranchSettings = async (
  branchId: string,
  raw: Record<string, unknown>,
  userId?: string | null,
) => {
  const { error } = await supabase
    .from("branch_settings" as any)
    .upsert(
      {
        branch_id: branchId,
        value: raw,
        updated_at: new Date().toISOString(),
        updated_by: userId ?? null,
      },
      { onConflict: "branch_id" },
    );
  if (!error) cacheSettings(raw);
  return { error };
};

export const useSettings = (): BlennixSettings => {
  const { branchId } = useActiveBranch();

  // Re-read on storage changes so updates from the Settings page reflect immediately.
  const [tick, setTick] = useState(0);
  useEffect(() => {
    const onStorage = (e: StorageEvent) => { if (e.key === STORAGE_KEY) setTick(t => t + 1); };
    const onCustom = () => setTick(t => t + 1);
    window.addEventListener("storage", onStorage);
    window.addEventListener("blennix_settings_changed", onCustom);
    return () => {
      window.removeEventListener("storage", onStorage);
      window.removeEventListener("blennix_settings_changed", onCustom);
    };
  }, []);

  // Pull the branch's shared settings once the branch is known. Until they
  // arrive - and for as long as nobody has saved any - the device keeps using
  // its own values, so billing behaves exactly as it did before.
  useEffect(() => {
    if (!branchId) return;
    let cancelled = false;
    (async () => {
      const { data } = await supabase
        .from("branch_settings" as any)
        .select("value")
        .eq("branch_id", branchId)
        .maybeSingle();
      const value = (data as any)?.value;
      if (cancelled || !value || typeof value !== "object") return;
      if (localStorage.getItem(STORAGE_KEY) !== JSON.stringify(value)) {
        cacheSettings(value as Record<string, unknown>);
      }
    })();
    return () => { cancelled = true; };
  }, [branchId]);

  return useMemo(() => getSettings(), [tick]);
};
```

CHANGE 2 - make these edits in src/pages/SettingsPage.tsx:

EDIT 1 of 4 (in src/pages/SettingsPage.tsx)
FIND this exact text:
```tsx
import { TAKEAWAY_SURCHARGE_KEY, type SurchargeConfig } from "@/hooks/useSettings";
```
REPLACE it with:
```tsx
import { TAKEAWAY_SURCHARGE_KEY, normalizeSurcharges, saveBranchSettings, type SurchargeConfig } from "@/hooks/useSettings";
import { useActiveBranch } from "@/hooks/useActiveBranch";
```

EDIT 2 of 4 (in src/pages/SettingsPage.tsx)
FIND this exact text:
```tsx
  const { profile, user, isAtLeast, hasRole } = useAuth();
```
REPLACE it with:
```tsx
  const { profile, user, isAtLeast, hasRole } = useAuth();
  const { branchId } = useActiveBranch();
```

EDIT 3 of 4 (in src/pages/SettingsPage.tsx)
FIND this exact text:
```tsx
  const saveRestaurant = async () => {
    setSaving(true);
    // Save to localStorage for now (could be a settings table)
    localStorage.setItem("blennix_settings", JSON.stringify({
      restaurantName, restaurantPhone, restaurantAddress, currency, taxRate, taxLabel, timeZone, sectionSurcharges,
    }));
    window.dispatchEvent(new Event("blennix_settings_changed"));
    setSaving(false);
    toast.success("Restaurant settings saved!");
  };
```
REPLACE it with:
```tsx
  const saveRestaurant = async () => {
    setSaving(true);
    const value = {
      restaurantName, restaurantPhone, restaurantAddress, currency, taxRate, taxLabel, timeZone, sectionSurcharges,
    };
    // Saved for the whole branch, so every till bills the same way. If no
    // branch is known we fall back to this device only, as it worked before.
    if (branchId) {
      const { error } = await saveBranchSettings(branchId, value, user?.id);
      setSaving(false);
      if (error) {
        toast.error("Could not save settings for this branch");
        return;
      }
      toast.success("Saved for every device in this branch");
      return;
    }
    localStorage.setItem("blennix_settings", JSON.stringify(value));
    window.dispatchEvent(new Event("blennix_settings_changed"));
    setSaving(false);
    toast.success("Restaurant settings saved on this device");
  };
```

EDIT 4 of 4 (in src/pages/SettingsPage.tsx)
FIND this exact text:
```tsx
      setLowStockAlert(n.lowStockAlert ?? true);
      setNewOrderSound(n.newOrderSound ?? true);
      setDailySummaryEmail(n.dailySummaryEmail ?? false);
    }
  }, []);
```
REPLACE it with:
```tsx
      setLowStockAlert(n.lowStockAlert ?? true);
      setNewOrderSound(n.newOrderSound ?? true);
      setDailySummaryEmail(n.dailySummaryEmail ?? false);
    }
  }, []);

  // Settings saved for this branch win over whatever this device had cached,
  // so a till opened for the first time shows the real values, not the defaults.
  useEffect(() => {
    if (!branchId) return;
    let cancelled = false;
    (async () => {
      const { data } = await supabase
        .from("branch_settings" as any)
        .select("value")
        .eq("branch_id", branchId)
        .maybeSingle();
      const s = (data as any)?.value;
      if (cancelled || !s || typeof s !== "object") return;
      setRestaurantName(s.restaurantName || "Blennix Restaurant");
      setRestaurantPhone(s.restaurantPhone || "");
      setRestaurantAddress(s.restaurantAddress || "");
      setCurrency(s.currency || "\u20b9");
      setTaxRate(String(s.taxRate ?? "5"));
      setTaxLabel(s.taxLabel || "GST");
      setTimeZone(s.timeZone || "Asia/Kolkata");
      setSectionSurcharges(normalizeSurcharges(s.sectionSurcharges));
    })();
    return () => { cancelled = true; };
  }, [branchId]);
```

RULES:
- Change only these two files: src/hooks/useSettings.ts and src/pages/SettingsPage.tsx.
- Do not modify src/pages/BillingPage.tsx, src/components/checkout/CheckoutModal.tsx, or any other file.
- Do not change how prices, tax, service charge or totals are calculated anywhere.
- Do not refactor or "improve" anything, and keep all comments.
- Do not create any database migration.

AFTER THE EDITS, CHECK:
- The project builds with no TypeScript errors.
- These exports still exist in src/hooks/useSettings.ts: useSettings, getSettings, TAKEAWAY_SURCHARGE_KEY, SurchargeConfig, BlennixSettings.

ALSO run this read-only query and report the result (it checks who may touch the new table):
   select grantee, privilege_type from information_schema.role_table_grants where table_name = 'branch_settings' order by grantee, privilege_type;

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly two, plus src/integrations/supabase/types.ts if it is regenerated automatically).
2. Whether the project builds with no TypeScript errors.
3. The grantee list from the query above.
````

---

## Part 2 — Check Lovable's reply

| Lovable says | What you do |
|---|---|
| Exactly 2 files changed, builds clean | Go to Part 3 |
| It **stopped** at a safety check | Nothing is broken. Send me its reply |
| It changed Billing, Checkout or other files | Use **Emergency undo** below, send me a screenshot |
| Build or TypeScript errors | Send me the exact error text |

---

## Part 3 — Confirm it is live

1. Wait 1 minute. **app.netlify.com** → your site → **Deploys** (press **F5**).
   - [ ] New row from today, marked **Published**
2. Press **Ctrl + F5** on your app.

---

## Part 4 — Test (about 4 minutes)

Logged in as the **owner**.

### Test 1 — Billing is unchanged

- [ ] Open **Point of Sale → Billing**. Add an item. The tax line shows the same
      label and amount as before this change.

### Test 2 — Save the settings once

1. Open **Settings → Restaurant**.
2. Check the values shown are the ones you expect (they are this device's
   current values).
3. Press **Save**.
   - [ ] You see **"Saved for every device in this branch"**

### Test 3 — Another device gets the same values

1. Open a **private / incognito window** and log in as the owner.
2. Open **Settings → Restaurant**.
   - [ ] It shows the values you just saved, not the defaults
3. Open **Billing**, add an item.
   - [ ] The tax line matches Test 1

That is the whole point of this step: a second device now bills the same way.

### Test 4 — Checkout still totals correctly

1. In **Billing**, place one takeaway order (customer `TEST - cancel me`).
2. Open **Active Orders**, open that order, and check the totals look right
   (subtotal, tax, service charge if you use it).
   - [ ] Totals are as expected
3. **Cancel** the order.

---

## Emergency undo

1. **app.netlify.com** → your site → **Deploys**
2. Click the row **below** the newest one
3. **Publish deploy** → confirm

Your site returns to the previous version in seconds. The database table can
stay; nothing will read it once the old code is back.

---

## What to send me

1. **Lovable's reply** after Part 1
2. **Part 3:** was there a new **Published** row?
3. Ticks or crosses for Tests 1 to 4

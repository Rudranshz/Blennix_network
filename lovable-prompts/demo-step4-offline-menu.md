# Demo fix 3 — the menu is visible offline

## What you saw

Offline, Billing opened but said **"No menu items to sell yet"**, because the
menu comes from the cloud.

## The fix

The till keeps the last menu and table list on the device, the same way it now
remembers your role and branch. With no connection it shows what it is selling
instead of an empty screen.

Online nothing changes - the live menu always wins, and the device copy is
refreshed each time it loads.

**File changed:** 1 - `src/pages/BillingPage.tsx` (2 edits). No database change.

## What offline will do afterwards

- The **menu appears**, grouped by category, with prices
- You can **search, filter and build an order in the cart**
- Pressing **Place order** says *"No connection - this order cannot be sent"*

That last point is deliberate and honest. Taking orders offline needs the store
server, which is the next milestone. A clear message is far better on stage than
a raw network error.

---

## Part 1 - Paste this into Lovable

````text
I need 2 small edits in ONE file: src/pages/BillingPage.tsx
Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. src/pages/BillingPage.tsx must NOT already contain the text blennix.billing_cache
2. Each FIND text below must appear exactly once in that file.
If either check fails, STOP. Change nothing. Tell me which check failed.

THE EDITS (make exactly these, nothing else):

EDIT 1 of 2 (in src/pages/BillingPage.tsx)
FIND this exact text:
```tsx
      const catMap: Record<string, string> = {};
      cats?.forEach(c => catMap[c.id] = c.name);
      setMenuItems((items || []).map(i => ({ ...i, category: catMap[i.category_id || ""] || "Uncategorized" })));
      setTables(tablesData || []);

```
REPLACE it with:
```tsx
      const catMap: Record<string, string> = {};
      cats?.forEach(c => catMap[c.id] = c.name);
      const mapped = (items || []).map(i => ({ ...i, category: catMap[i.category_id || ""] || "Uncategorized" }));

      // Keep the last menu and table list on the device. With no connection the
      // till still shows what it is selling, instead of an empty screen.
      const MENU_CACHE_KEY = "blennix.billing_cache.v1";
      if (mapped.length > 0) {
        setMenuItems(mapped);
        setTables(tablesData || []);
        try {
          window.localStorage.setItem(
            MENU_CACHE_KEY,
            JSON.stringify({ menuItems: mapped, tables: tablesData || [] }),
          );
        } catch { /* storage unavailable - offline menu simply will not show */ }
      } else {
        let restored = false;
        try {
          const raw = window.localStorage.getItem(MENU_CACHE_KEY);
          const cached = raw ? JSON.parse(raw) : null;
          if (cached?.menuItems?.length) {
            setMenuItems(cached.menuItems);
            setTables(cached.tables || []);
            restored = true;
          }
        } catch { /* no usable cache */ }
        if (!restored) {
          setMenuItems(mapped);
          setTables(tablesData || []);
        }
      }

```

EDIT 2 of 2 (in src/pages/BillingPage.tsx)
FIND this exact text:
```tsx
    if (error || !order) {
      toast({ title: "Error", description: error?.message || "Failed to create order", variant: "destructive" });
      setPlacingOrder(false);
      return;
    }
```
REPLACE it with:
```tsx
    if (error || !order) {
      // Offline, the order cannot reach the cloud. Say so plainly rather than
      // showing a network error the staff cannot act on.
      const offline = typeof navigator !== "undefined" && navigator.onLine === false;
      toast({
        title: offline ? "No connection" : "Error",
        description: offline
          ? "This order cannot be sent while the connection is down. It has not been saved."
          : error?.message || "Failed to create order",
        variant: "destructive",
      });
      setPlacingOrder(false);
      return;
    }
```

RULES:
- Change only src/pages/BillingPage.tsx. Do not modify, create or delete any other file.
- Do not change how prices, tax, discounts or totals are calculated.
- Do not change the cart, the keyboard shortcuts or the printing.
- Do not create any database migration.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly one).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 - Test (this is the final demo)

1. **app.netlify.com** -> Deploys -> new row marked **Published**.
2. Phone **with internet on**: open the site, open **Billing**, let the menu load.
3. Close the tab, turn **aeroplane mode on**, reopen the site.
   - [ ] Billing shows the **full menu with prices**
   - [ ] You can tap items and they go into the cart
   - [ ] **Place order** says "No connection", clearly
4. Aeroplane mode off, reload.
   - [ ] Everything behaves normally again

**Record the video now.**

---

## Your demo line

> "The app is installed on the device, remembers the shift, and still shows the
> menu with no connection at all. The one thing it cannot do yet is send the
> order - and that is exactly what the store server does. That is the next
> milestone."

# Sync status on screen

## What this adds

A small line at the top of every screen showing whether this till's orders are
reaching the cloud:

| Situation | What staff see |
|---|---|
| Everything in step | a quiet grey line: *In step with the cloud - last sent 19:42* |
| Orders still going up | *Sending 2 orders to the cloud...* |
| No internet | an amber bar: *Working offline - 3 orders saved here, they will be sent when the connection returns* |

Right now the store server knows all this, but nobody can see it. During an
outage staff need to know their orders are safe, not wonder.

## What does NOT change

**On your live site this shows nothing at all.** It reads a record that only the
store server keeps, so the cloud app is visually identical to today. No screen,
price or permission changes anywhere.

**Files:** 1 new (`src/components/SyncStatus.tsx`), 2 one-line additions to
`src/components/layout/AppLayout.tsx`. No database change.

---

## Part 1 - Paste this into Lovable

````text
I need ONE new file and TWO one-line additions. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. src/components/SyncStatus.tsx must NOT already exist.
2. src/components/layout/AppLayout.tsx must contain the text SystemBanners.
3. Each FIND text below must appear exactly once in src/components/layout/AppLayout.tsx.
If ANY check fails, STOP. Change nothing. Tell me which check failed and paste the current contents of AppLayout.tsx.

NEW FILE - create src/components/SyncStatus.tsx with exactly this content:

```tsx
import { useEffect, useState } from "react";
import { supabase } from "@/integrations/supabase/client";
import { CloudOff, Check, UploadCloud } from "lucide-react";

interface SyncState {
  online: boolean;
  pending_orders: number;
  last_push_at: string | null;
  last_error: string | null;
}

/**
 * Shows whether this till's orders are reaching the cloud.
 *
 * It reads a record the store server keeps about itself. On the normal cloud
 * app that record does not exist, so this shows nothing at all and the screen
 * is unchanged.
 */
const SyncStatus = () => {
  const [state, setState] = useState<SyncState | null>(null);

  useEffect(() => {
    let active = true;

    const read = async () => {
      try {
        const { data, error } = await supabase
          .from("sync_status" as any)
          .select("online, pending_orders, last_push_at, last_error")
          .eq("id", 1)
          .maybeSingle();
        if (!active) return;
        setState(error || !data ? null : (data as unknown as SyncState));
      } catch {
        if (active) setState(null);
      }
    };

    read();
    const timer = window.setInterval(read, 15000);
    return () => {
      active = false;
      window.clearInterval(timer);
    };
  }, []);

  if (!state) return null;

  const waiting = Number(state.pending_orders ?? 0);

  if (!state.online) {
    return (
      <div className="flex items-center gap-2 rounded-lg border border-amber-500/30 bg-amber-500/10 px-3 py-2 mb-3 text-amber-700 dark:text-amber-300">
        <CloudOff className="h-4 w-4 shrink-0" />
        <p className="text-sm font-medium">
          Working offline
          {waiting > 0
            ? ` - ${waiting} order${waiting === 1 ? "" : "s"} saved here, they will be sent when the connection returns`
            : " - orders are saved here and sent when the connection returns"}
        </p>
      </div>
    );
  }

  if (waiting > 0) {
    return (
      <div className="flex items-center gap-2 text-[11px] text-muted-foreground mb-2">
        <UploadCloud className="h-3 w-3" />
        <span>Sending {waiting} order{waiting === 1 ? "" : "s"} to the cloud...</span>
      </div>
    );
  }

  const at = state.last_push_at
    ? new Date(state.last_push_at).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })
    : null;

  return (
    <div className="flex items-center gap-1.5 text-[11px] text-muted-foreground mb-2">
      <Check className="h-3 w-3 text-emerald-500" />
      <span>In step with the cloud{at ? ` - last sent ${at}` : ""}</span>
    </div>
  );
};

export default SyncStatus;
```

EDIT 1 of 2 (in src/components/layout/AppLayout.tsx)
FIND this exact text:
```tsx
import SystemBanners from "@/components/SystemBanners";
```
REPLACE it with:
```tsx
import SystemBanners from "@/components/SystemBanners";
import SyncStatus from "@/components/SyncStatus";
```

EDIT 2 of 2 (in src/components/layout/AppLayout.tsx)
FIND this exact text:
```tsx
          <SystemBanners />
          <Outlet />
```
REPLACE it with:
```tsx
          <SyncStatus />
          <SystemBanners />
          <Outlet />
```

RULES:
- Change only those two files. Do not modify, create or delete any other file.
- Do not create any database migration. The table this reads is created by the store server, not by the app.
- Do not change any screen, price, tax or permission rule.
- Keep all comments.

WHEN DONE, reply with:
1. The list of files you created or changed (one new, one edited).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 - Check Lovable's reply

| Lovable says | What you do |
|---|---|
| One new file, one edited, builds clean | Go to Part 3 |
| It **stopped** at a safety check | Send me its reply |
| It created a migration or changed other files | Send me the list |
| Build errors | Send me the exact error text |

---

## Part 3 - Confirm your live site is unchanged

1. **app.netlify.com** -> Deploys -> a new row marked **Published**
2. Open your live site and press **Ctrl + F5**
   - [ ] Everything looks exactly as before
   - [ ] **No** sync line appears anywhere

That is correct: the cloud has no store server to report on.

---

## Part 4 - See it on the store server

The local app needs the new code too:

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\start-local.ps1
```

Wait - that runs YOUR copy of the code, which does not have this change yet.
Tell me once Lovable is done and I will bring the local copy up to date, then
you will see:

- [ ] A grey line: *In step with the cloud*
- [ ] With the internet off: an amber *Working offline* bar
- [ ] Orders placed offline counted in that bar, clearing once it reconnects

---

## What to send me

1. **Lovable's reply**
2. Whether your live site still looks unchanged

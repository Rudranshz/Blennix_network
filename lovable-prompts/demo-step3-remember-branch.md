# Demo fix 2 — the till remembers which branch it is working in

## What you saw

Offline, the app asked you to **pick a branch**, then failed because that list
comes from the server.

## Why

The chosen branch is stored **per browser tab**, so closing the app loses it.
Reopening asks again - and offline it cannot ask.

## The fix

The branch is also remembered on the device, so a till that is closed and
reopened goes straight back to work. Signing out still clears it.

That is better behaviour for a real till regardless of this demo: staff should
not have to pick a branch every time the app reopens.

**Files changed:** 2 - `src/hooks/usePosSession.tsx` and `src/hooks/useAuth.tsx`
(4 edits). No database change, no screen change.

---

## Part 1 - Paste this into Lovable

````text
I need 4 small edits across TWO files. Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. src/hooks/usePosSession.tsx must NOT already contain the text writeStored
2. src/hooks/useAuth.tsx must already contain the text blennix.auth_cache
3. Each FIND text below must appear exactly once in the file named in its heading.
If ANY check fails, STOP. Change nothing. Tell me which check failed.

THE EDITS (make exactly these, nothing else):

=== FILE: src/hooks/usePosSession.tsx ===

EDIT 1 of 4 (in src/hooks/usePosSession.tsx)
FIND this exact text:
```tsx
const readStored = (): PosSession | null => {
  if (typeof window === "undefined") return null;
  try {
    const raw = window.sessionStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    return JSON.parse(raw) as PosSession;
  } catch {
    return null;
  }
};
```
REPLACE it with:
```tsx
// The chosen branch is kept in two places on purpose. sessionStorage keeps a
// second tab independent during a shift, while localStorage means a till that
// is closed and reopened - or opened with no internet - still knows where it is
// working, instead of asking for a branch it cannot fetch.
const readStored = (): PosSession | null => {
  if (typeof window === "undefined") return null;
  try {
    const raw =
      window.sessionStorage.getItem(STORAGE_KEY) ?? window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    return JSON.parse(raw) as PosSession;
  } catch {
    return null;
  }
};

const writeStored = (session: PosSession) => {
  const raw = JSON.stringify(session);
  try {
    window.sessionStorage.setItem(STORAGE_KEY, raw);
    window.localStorage.setItem(STORAGE_KEY, raw);
  } catch {
    /* storage unavailable - the shift simply will not be remembered */
  }
};

const clearStored = () => {
  try {
    window.sessionStorage.removeItem(STORAGE_KEY);
    window.localStorage.removeItem(STORAGE_KEY);
  } catch {
    /* nothing to clear */
  }
};
```

EDIT 2 of 4 (in src/hooks/usePosSession.tsx)
FIND this exact text:
```tsx
      window.sessionStorage.setItem(STORAGE_KEY, JSON.stringify(next));
      setSession(next);
```
REPLACE it with:
```tsx
      writeStored(next);
      setSession(next);
```

EDIT 3 of 4 (in src/hooks/usePosSession.tsx)
FIND this exact text:
```tsx
  const endSession = useCallback(() => {
    window.sessionStorage.removeItem(STORAGE_KEY);
    setSession(null);
  }, []);
```
REPLACE it with:
```tsx
  const endSession = useCallback(() => {
    clearStored();
    setSession(null);
  }, []);
```

=== FILE: src/hooks/useAuth.tsx ===

EDIT 4 of 4 (in src/hooks/useAuth.tsx)
FIND this exact text:
```tsx
      window.sessionStorage.removeItem("blennix.pos_session.v1");
      window.sessionStorage.removeItem("blennix.pos_session.v1.pending");
```
REPLACE it with:
```tsx
      window.sessionStorage.removeItem("blennix.pos_session.v1");
      window.sessionStorage.removeItem("blennix.pos_session.v1.pending");
      window.localStorage.removeItem("blennix.pos_session.v1");
      window.localStorage.removeItem("blennix.auth_cache.v1");
```

RULES:
- Change only these two files. Do not modify, create or delete any other file.
- Do not change any screen, component or permission rule.
- Do not create any database migration.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly two).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 - Test (this is the demo)

1. **app.netlify.com** -> Deploys -> new row marked **Published**.
2. On the phone **with internet on**:
   - Open the site, log in
   - Pick your branch when asked
   - Open **Billing**, then **Tables**, then **Active Orders**
3. **Close the browser tab completely**, then turn **aeroplane mode on**.
4. Open the site again.
   - [ ] You go straight in - no branch question, no red error
   - [ ] The sidebar shows your name, role and branch
   - [ ] **Billing** opens (the menu will be empty - the data lives in the cloud)

**Record the video at this point.**

---

## What to say in the demo

> "The app runs on the device and remembers the shift, so staff are not locked
> out when the connection drops. What is missing is the data - and that is what
> the store server provides. That is the next step."

That is accurate, and it sets up Demo B rather than overclaiming.

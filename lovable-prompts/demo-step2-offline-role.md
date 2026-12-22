# Demo fix — the app knows who you are when offline

## What you saw

With aeroplane mode on, **the app loaded** - that part works. But it showed
**"Access Pending"**, because offline it cannot look up your role, so it assumes
you have none.

## The fix

The app remembers your role and name on this device after a successful login,
and falls back to that only when the network cannot be reached. Online,
everything works exactly as now - the live answer always wins.

**File changed:** 1 - `src/hooks/useAuth.tsx`. No database change, no screen
change.

## What offline will look like afterwards

You reach your normal screens instead of "Access Pending". Lists will be empty,
because the data itself still lives in the cloud - that is what Demo B solves.

---

## Part 1 - Paste this into Lovable

````text
I need ONE edit in ONE file: src/hooks/useAuth.tsx
Please follow these instructions exactly.

SAFETY CHECKS FIRST (do not skip):
1. src/hooks/useAuth.tsx must NOT already contain the text blennix.auth_cache
2. The FIND text below must appear exactly once in that file.
If either check fails, STOP. Change nothing. Tell me which check failed.

FIND this exact text:
```tsx
  const fetchUserData = useCallback(async (userId: string) => {
    const [rolesRes, profileRes] = await Promise.all([
      supabase
        .from("user_roles")
        .select("role, branch_id, custom_role_name, permissions, parent_user_id, is_active")
        .eq("user_id", userId),
      supabase.from("profiles").select("full_name, email, avatar_url").eq("user_id", userId).single(),
    ]);

    if (rolesRes.data) {
      setRoles(
        rolesRes.data.map((r: any) => ({
          role: r.role as AppRole,
          branch_id: r.branch_id,
          custom_role_name: r.custom_role_name ?? null,
          permissions: r.permissions ?? [],
          parent_user_id: r.parent_user_id ?? null,
          is_active: r.is_active ?? true,
        }))
      );
    }
    if (profileRes.data) {
      setProfile(profileRes.data);
    }
  }, []);
```

REPLACE it with:
```tsx
  const fetchUserData = useCallback(async (userId: string) => {
    // Remember who this user is, so the app still knows their role when the
    // network is unavailable. Without this, an offline device loads the app but
    // reports "Access Pending", because it cannot look the role up.
    const CACHE_KEY = "blennix.auth_cache.v1";

    const readCache = () => {
      try {
        const raw = localStorage.getItem(CACHE_KEY);
        const parsed = raw ? JSON.parse(raw) : null;
        return parsed && parsed.userId === userId ? parsed : null;
      } catch {
        return null;
      }
    };

    try {
      const [rolesRes, profileRes] = await Promise.all([
        supabase
          .from("user_roles")
          .select("role, branch_id, custom_role_name, permissions, parent_user_id, is_active")
          .eq("user_id", userId),
        supabase.from("profiles").select("full_name, email, avatar_url").eq("user_id", userId).single(),
      ]);

      const mappedRoles = Array.isArray(rolesRes.data)
        ? rolesRes.data.map((r: any) => ({
            role: r.role as AppRole,
            branch_id: r.branch_id,
            custom_role_name: r.custom_role_name ?? null,
            permissions: r.permissions ?? [],
            parent_user_id: r.parent_user_id ?? null,
            is_active: r.is_active ?? true,
          }))
        : null;

      if (mappedRoles) setRoles(mappedRoles);
      if (profileRes.data) setProfile(profileRes.data);

      if (mappedRoles || profileRes.data) {
        try {
          localStorage.setItem(
            CACHE_KEY,
            JSON.stringify({ userId, roles: mappedRoles, profile: profileRes.data ?? null }),
          );
        } catch {
          /* storage unavailable - the app simply will not work offline */
        }
        return;
      }
    } catch {
      /* no network: fall through to what we knew last time */
    }

    const cached = readCache();
    if (cached) {
      if (Array.isArray(cached.roles)) setRoles(cached.roles);
      if (cached.profile) setProfile(cached.profile);
    }
  }, []);
```

RULES:
- Change only src/hooks/useAuth.tsx. Do not modify, create or delete any other file.
- Do not change any screen, component or permission rule.
- Do not create any database migration.

WHEN DONE, reply with:
1. The list of files you changed (it should be exactly one).
2. Whether the project builds with no TypeScript errors.
````

---

## Part 2 - Test

1. **app.netlify.com** -> your site -> **Deploys** -> new row marked **Published**.
2. On the phone, **with internet on**: open the site, log in, and open **Billing**
   and **Tables** so they are stored.
3. Aeroplane mode **on** -> open the site again.
   - [ ] You reach the app, **not** "Access Pending"
   - [ ] The sidebar shows your name and role
   - [ ] Screens open, with empty lists

**Then record the video.**

---

## One thing worth knowing

Because the device remembers the last known role, a member of staff whose access
is removed could still open the app offline until they reconnect. For a till in
a shop that is a reasonable trade, and it is how offline systems normally work -
but it is a deliberate choice, not an accident.

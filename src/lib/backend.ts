/**
 * Backend resolution — decides whether this device talks to the in-store box
 * or to Supabase Cloud.
 *
 * Policy (deliberately NOT "probe and fall back automatically"):
 *
 *   1. A device with no store config is a cloud device. Nothing changes.
 *      Remote owners, super admins and the hosted deploy all land here.
 *   2. A provisioned device talks to its box — always, even if the box is
 *      unreachable. It shows an error rather than silently re-routing.
 *   3. The ONLY thing that moves a store to cloud is an explicit, store-wide
 *      failover flag, read from the cloud.
 *
 * Rule 2 looks unhelpful but it is the whole point. If devices fell back
 * individually, a 30-second wobble would leave some terminals writing to the
 * box and others to the cloud: duplicate order numbers, a table that is free on
 * one screen and occupied on another, and KDS never seeing half the orders.
 * Partial failover is worse than no failover, so the switch is all-or-nothing.
 *
 * The flag lives in the cloud on purpose. The failure it exists for is "the box
 * died but the internet is fine" — in that situation the cloud is exactly what
 * is still reachable.
 *
 * WHY RUNTIME CONFIG AND NOT BUILD-TIME ENV
 * -----------------------------------------
 * The store's address is held per DEVICE in localStorage, not baked into the
 * bundle. That matters for the failure this whole feature exists to survive: if
 * the box is down and the bundle were served from the box, the app could not
 * load at all — and the failover switch would be unreachable precisely when it
 * is needed. One build is therefore served from the cloud (and cached by the
 * service worker for offline boot), and each till is told which box to use.
 *
 * Provisioning a till, once:
 *     https://<app>/?store=<base64url of {"url","anonKey","branchId"}>
 * which is easily handed round as a QR code. VITE_LOCAL_* env vars still work
 * as a default for images built specifically for one store.
 */

export type BackendMode = "local" | "cloud";

export interface BackendTarget {
  mode: BackendMode;
  url: string;
  anonKey: string;
}

const ENV_LOCAL_URL = import.meta.env.VITE_LOCAL_SUPABASE_URL as string | undefined;
const ENV_LOCAL_ANON_KEY = import.meta.env.VITE_LOCAL_SUPABASE_ANON_KEY as string | undefined;
const CLOUD_URL = import.meta.env.VITE_SUPABASE_URL as string;
const CLOUD_ANON_KEY = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string;

/** Per-device store provisioning. Survives reloads and works offline. */
const STORE_CONFIG_KEY = "blennix.store_config.v1";
/** Cached copy of the cloud failover flag, so boot stays synchronous. */
const FAILOVER_CACHE_KEY = "blennix.store_failover.v1";
/** Break-glass: forces this one device back to local even if the flag is set. */
const LOCAL_OVERRIDE_KEY = "blennix.force_local.v1";

export interface StoreConfig {
  /** Base URL of the in-store gateway, e.g. http://192.168.1.50:8000 */
  url: string;
  /** The box's anon key — different from the cloud's, different JWT secret. */
  anonKey: string;
  /** Branch this till belongs to. Used to read the right failover flag. */
  branchId: string | null;
}

const readFlag = (key: string): boolean => {
  try {
    return window.localStorage.getItem(key) === "1";
  } catch {
    return false; // private mode / storage disabled — treat as unset
  }
};

const writeFlag = (key: string, value: boolean) => {
  try {
    if (value) window.localStorage.setItem(key, "1");
    else window.localStorage.removeItem(key);
  } catch {
    /* storage unavailable — flag simply will not persist */
  }
};

const readStoredConfig = (): StoreConfig | null => {
  try {
    const raw = window.localStorage.getItem(STORE_CONFIG_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as StoreConfig;
    if (!parsed?.url || !parsed?.anonKey) return null;
    return parsed;
  } catch {
    return null;
  }
};

export const getStoreConfig = (): StoreConfig | null => {
  const stored = readStoredConfig();
  if (stored) return stored;
  // Fall back to build-time env, for images built for one specific store.
  if (ENV_LOCAL_URL && ENV_LOCAL_ANON_KEY) {
    return { url: ENV_LOCAL_URL, anonKey: ENV_LOCAL_ANON_KEY, branchId: null };
  }
  return null;
};

export const saveStoreConfig = (config: StoreConfig) => {
  window.localStorage.setItem(STORE_CONFIG_KEY, JSON.stringify(config));
};

export const clearStoreConfig = () => {
  try {
    window.localStorage.removeItem(STORE_CONFIG_KEY);
  } catch {
    /* nothing to do */
  }
};

/**
 * Consumes ?store=<base64url json> if present, persists it, and strips it from
 * the address bar so the token is not left in history or shoulder-surfable.
 * Call once, before the supabase client is imported.
 */
export const consumeProvisioningParam = (): boolean => {
  try {
    const params = new URLSearchParams(window.location.search);
    const token = params.get("store");
    if (!token) return false;
    const json = atob(token.replace(/-/g, "+").replace(/_/g, "/"));
    const parsed = JSON.parse(json) as StoreConfig;
    if (!parsed?.url || !parsed?.anonKey) return false;
    saveStoreConfig(parsed);
    params.delete("store");
    const clean = `${window.location.pathname}${params.toString() ? `?${params}` : ""}`;
    window.history.replaceState({}, "", clean);
    return true;
  } catch {
    return false;
  }
};

/** True when this DEVICE has been provisioned for a store. */
export const isLocalConfigured = (): boolean => getStoreConfig() !== null;

/**
 * Resolves the target for THIS page load. Synchronous by necessity — the
 * supabase client is a module singleton created at import time. A mode change
 * therefore takes effect on reload, never mid-session.
 */
export const resolveBackend = (): BackendTarget => {
  const cloud: BackendTarget = { mode: "cloud", url: CLOUD_URL, anonKey: CLOUD_ANON_KEY };

  const store = getStoreConfig();
  if (!store) return cloud;
  if (readFlag(FAILOVER_CACHE_KEY) && !readFlag(LOCAL_OVERRIDE_KEY)) return cloud;

  return { mode: "local", url: store.url, anonKey: store.anonKey };
};

// Provisioning must be absorbed BEFORE the target is resolved, because the
// supabase client is built from `activeBackend` at import time. backend.ts is
// imported by client.ts, so this module body runs first — which is exactly why
// this lives here rather than in main.tsx, where import hoisting would run it
// too late.
consumeProvisioningParam();

/** The target in use for this page load. Frozen for the lifetime of the tab. */
export const activeBackend: BackendTarget = resolveBackend();

/**
 * Is the in-store box actually answering? Used only to drive the connection
 * indicator — it must never trigger a switch, per the policy above.
 */
export const probeLocal = async (timeoutMs = 4000): Promise<boolean> => {
  const store = getStoreConfig();
  if (!store) return false;
  const abort = new AbortController();
  const timer = setTimeout(() => abort.abort(), timeoutMs);
  try {
    // PostgREST's root responds to an authenticated HEAD without touching data.
    const res = await fetch(`${store.url}/rest/v1/`, {
      method: "HEAD",
      headers: { apikey: store.anonKey },
      signal: abort.signal,
      cache: "no-store",
    });
    return res.ok;
  } catch {
    return false;
  } finally {
    clearTimeout(timer);
  }
};

/**
 * Reads the store-wide failover flag straight from the cloud, bypassing the
 * app's supabase client (which may be pointed at a box that is down).
 *
 * Returns null when the cloud itself is unreachable — meaning "no new
 * information", which must be treated differently from "flag is off".
 */
export const fetchFailoverFlag = async (branchId: string | null): Promise<boolean | null> => {
  if (
    !branchId ||
    !CLOUD_URL ||
    !CLOUD_ANON_KEY ||
    CLOUD_URL.includes("your-project-id") ||
    CLOUD_ANON_KEY.startsWith("<")
  ) {
    return null;
  }
  try {
    const res = await fetch(
      `${CLOUD_URL}/rest/v1/store_backend_mode?branch_id=eq.${branchId}&select=mode`,
      {
        // Read with the anon key on purpose: a till whose box has died holds
        // no valid cloud session, since local and cloud sign tokens with
        // different secrets. store_backend_mode has an anon SELECT policy for
        // exactly this case (migration 20260901090000).
        headers: { apikey: CLOUD_ANON_KEY, Authorization: `Bearer ${CLOUD_ANON_KEY}` },
        cache: "no-store",
      },
    );
    if (!res.ok) return null;
    const rows = (await res.json()) as Array<{ mode?: string }>;
    // Absent row means nobody has ever failed this store over — normal state.
    if (!rows.length) return false;
    return rows[0]?.mode === "cloud";
  } catch {
    return null;
  }
};

/**
 * Applies a freshly-read flag. Returns true when the caller should reload,
 * because the singleton client is now pointed at the wrong backend.
 */
export const applyFailoverFlag = (failedOver: boolean): boolean => {
  const previous = readFlag(FAILOVER_CACHE_KEY);
  if (previous === failedOver) return false;
  writeFlag(FAILOVER_CACHE_KEY, failedOver);
  if (readFlag(LOCAL_OVERRIDE_KEY)) return false; // this device opted out
  return true;
};

/** Break-glass toggle, for recovering a single device from the shop floor. */
export const setForceLocal = (force: boolean) => writeFlag(LOCAL_OVERRIDE_KEY, force);
export const isForceLocal = (): boolean => readFlag(LOCAL_OVERRIDE_KEY);

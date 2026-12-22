import { useCallback, useEffect, useRef, useState } from "react";
import {
  activeBackend,
  applyFailoverFlag,
  fetchFailoverFlag,
  getStoreConfig,
  isForceLocal,
  isLocalConfigured,
  probeLocal,
  type BackendMode,
} from "@/lib/backend";
import { usePosSession } from "@/hooks/usePosSession";

const HEALTH_INTERVAL_MS = 15_000;
const FAILOVER_POLL_MS = 30_000;

export interface BackendStatus {
  /** Backend this page load is bound to. Cannot change without a reload. */
  mode: BackendMode;
  /** Whether this build has an in-store backend configured at all. */
  localConfigured: boolean;
  /** Is the box answering? null until the first probe returns. */
  localReachable: boolean | null;
  /** A store-wide failover was flipped; the app must reload to pick it up. */
  reloadRequired: boolean;
  /** This device has opted out of a store-wide failover (break-glass). */
  forcedLocal: boolean;
  refresh: () => void;
}

/**
 * Watches the in-store backend and the store-wide failover flag.
 *
 * Two jobs, deliberately kept apart:
 *
 *   - Health probing drives the indicator ONLY. It never re-routes anything.
 *     Auto-routing per device is what produces split-brain, so the probe is
 *     purely cosmetic.
 *   - Failover polling reads the flag from the cloud. When it flips, the whole
 *     store moves together, and this hook asks for a reload rather than
 *     hot-swapping the client mid-session.
 */
export const useBackendStatus = (): BackendStatus => {
  const { session } = usePosSession();
  // Prefer the branch this till was provisioned for: a device sitting on the
  // login screen has no POS session yet, but still needs to learn about a
  // failover — that is the state it will be in after the box goes down.
  const branchId = getStoreConfig()?.branchId ?? session?.branch_id ?? null;

  const [localReachable, setLocalReachable] = useState<boolean | null>(null);
  const [reloadRequired, setReloadRequired] = useState(false);
  const [forcedLocal, setForcedLocal] = useState(() => isForceLocal());
  const mounted = useRef(true);

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  const runHealthProbe = useCallback(async () => {
    if (!isLocalConfigured()) return;
    const ok = await probeLocal();
    if (mounted.current) setLocalReachable(ok);
  }, []);

  const runFailoverPoll = useCallback(async () => {
    if (!isLocalConfigured() || !branchId) return;
    const flag = await fetchFailoverFlag(branchId);
    // null means the cloud was unreachable — no information, so leave the
    // cached value alone rather than assuming the store is healthy.
    if (flag === null) return;
    if (applyFailoverFlag(flag) && mounted.current) setReloadRequired(true);
  }, [branchId]);

  useEffect(() => {
    if (!isLocalConfigured()) return;
    runHealthProbe();
    const id = window.setInterval(runHealthProbe, HEALTH_INTERVAL_MS);
    return () => window.clearInterval(id);
  }, [runHealthProbe]);

  useEffect(() => {
    if (!isLocalConfigured() || !branchId) return;
    runFailoverPoll();
    const id = window.setInterval(runFailoverPoll, FAILOVER_POLL_MS);
    return () => window.clearInterval(id);
  }, [runFailoverPoll, branchId]);

  // A device that wakes from sleep may have been offline for hours; re-check
  // immediately rather than waiting out the interval.
  useEffect(() => {
    const onVisible = () => {
      if (document.visibilityState !== "visible") return;
      runHealthProbe();
      runFailoverPoll();
    };
    document.addEventListener("visibilitychange", onVisible);
    window.addEventListener("online", onVisible);
    return () => {
      document.removeEventListener("visibilitychange", onVisible);
      window.removeEventListener("online", onVisible);
    };
  }, [runHealthProbe, runFailoverPoll]);

  const refresh = useCallback(() => {
    setForcedLocal(isForceLocal());
    runHealthProbe();
    runFailoverPoll();
  }, [runHealthProbe, runFailoverPoll]);

  return {
    mode: activeBackend.mode,
    localConfigured: isLocalConfigured(),
    localReachable,
    reloadRequired,
    forcedLocal,
    refresh,
  };
};

import { HardDrive, Cloud, AlertTriangle, RefreshCw } from "lucide-react";
import { useBackendStatus } from "@/hooks/useBackendStatus";

/**
 * Shows which backend this device is bound to, and surfaces the two states
 * staff need to act on: the in-store box has stopped answering, or the store
 * has been failed over and this device is still on the old backend.
 *
 * Renders nothing on cloud-only builds (the hosted app, remote owners, admins)
 * so nothing changes for them.
 */
const BackendIndicator = () => {
  const { mode, localConfigured, localReachable, reloadRequired } = useBackendStatus();

  if (!localConfigured) return null;

  if (reloadRequired) {
    return (
      <div className="flex items-start gap-3 rounded-lg border border-amber-500/30 bg-amber-500/10 px-4 py-3 mb-4 text-amber-700 dark:text-amber-300">
        <AlertTriangle className="h-5 w-5 mt-0.5 shrink-0" />
        <div className="flex-1 min-w-0">
          <p className="text-sm font-medium">This store was switched to a different backend</p>
          <p className="text-xs opacity-80">
            Reload to continue. Any unsaved cart on this device will be kept.
          </p>
        </div>
        <button
          onClick={() => window.location.reload()}
          className="inline-flex items-center gap-1.5 rounded-md bg-amber-600 px-3 py-1.5 text-xs font-medium text-white hover:bg-amber-700 transition-colors shrink-0"
        >
          <RefreshCw className="h-3 w-3" />
          Reload
        </button>
      </div>
    );
  }

  // Bound to the box, but the box is not answering. Deliberately NOT
  // auto-switching — a manager fails the whole store over together.
  if (mode === "local" && localReachable === false) {
    return (
      <div className="flex items-start gap-3 rounded-lg border border-destructive/30 bg-destructive/10 px-4 py-3 mb-4 text-destructive">
        <AlertTriangle className="h-5 w-5 mt-0.5 shrink-0" />
        <div className="flex-1 min-w-0">
          <p className="text-sm font-medium">Store server not responding</p>
          <p className="text-xs opacity-80">
            Billing is paused on every till until it is back. If it cannot be
            recovered, a manager can switch the store to cloud mode.
          </p>
        </div>
      </div>
    );
  }

  const onLocal = mode === "local";
  const Icon = onLocal ? HardDrive : Cloud;

  return (
    <div className="flex items-center gap-1.5 text-[11px] text-muted-foreground mb-2">
      <Icon className="h-3 w-3" />
      <span>{onLocal ? "Store server" : "Cloud"}</span>
      {onLocal && localReachable === null && <span className="opacity-60">· checking…</span>}
    </div>
  );
};

export default BackendIndicator;

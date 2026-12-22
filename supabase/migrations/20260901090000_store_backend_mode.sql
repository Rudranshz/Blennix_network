-- Store-wide backend failover switch.
--
-- Purely additive: one new table + policies. Nothing existing changes, and with
-- no rows present every store behaves exactly as it does today.
--
-- Why a table and not app_settings: the flag must be readable by a till whose
-- local box has died and which therefore holds no valid CLOUD session (local
-- and cloud sign JWTs with different secrets by design). That needs a narrow
-- anon SELECT, which app_settings — readable wholesale by `authenticated` —
-- cannot express without leaking every other setting to anon.

CREATE TABLE IF NOT EXISTS public.store_backend_mode (
  branch_id  uuid PRIMARY KEY REFERENCES public.branches(id) ON DELETE CASCADE,
  mode       text NOT NULL DEFAULT 'local' CHECK (mode IN ('local', 'cloud')),
  reason     text,
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL
);

ALTER TABLE public.store_backend_mode ENABLE ROW LEVEL SECURITY;

DROP TRIGGER IF EXISTS update_store_backend_mode_updated_at ON public.store_backend_mode;
CREATE TRIGGER update_store_backend_mode_updated_at
BEFORE UPDATE ON public.store_backend_mode
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- Tills must read this without a cloud session — that is the entire point of
-- the flag. The row exposes only a branch id and 'local'/'cloud'; branch ids
-- are already anon-visible through the QR ordering flow.
DROP POLICY IF EXISTS "Anon can read store backend mode" ON public.store_backend_mode;
CREATE POLICY "Anon can read store backend mode"
ON public.store_backend_mode
FOR SELECT
TO anon
USING (true);

DROP POLICY IF EXISTS "Authenticated can read store backend mode" ON public.store_backend_mode;
CREATE POLICY "Authenticated can read store backend mode"
ON public.store_backend_mode
FOR SELECT
TO authenticated
USING (true);

-- Failover is a manager-or-above action, scoped to branches they can reach.
-- Employees must not be able to move a store between backends.
DROP POLICY IF EXISTS "Managers can set store backend mode" ON public.store_backend_mode;
CREATE POLICY "Managers can set store backend mode"
ON public.store_backend_mode
FOR ALL
TO authenticated
USING (
  public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role])
    AND branch_id = ANY(public.get_user_branch_ids(auth.uid()))
  )
)
WITH CHECK (
  public.has_any_role(auth.uid(), ARRAY['super_admin'::app_role, 'admin'::app_role])
  OR (
    public.has_any_role(auth.uid(), ARRAY['owner'::app_role, 'branch_manager'::app_role])
    AND branch_id = ANY(public.get_user_branch_ids(auth.uid()))
  )
);

COMMENT ON TABLE public.store_backend_mode IS
  'Which backend a store''s tills should use. Absent row = local (normal). Set to cloud to fail a whole store over when its in-store box is down. Store-wide and deliberate — per-device fallback causes split-brain.';

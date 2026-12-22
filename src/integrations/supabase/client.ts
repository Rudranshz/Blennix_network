import { createClient } from '@supabase/supabase-js';
import type { Database } from './types';
import { activeBackend } from '@/lib/backend';
import { brokeredPreviewStorage } from './previewAuthStorage';

// --- BLENNIX LOCAL-FIRST (1/2) ----------------------------------------------
// Target resolves to the in-store box when THIS DEVICE has been provisioned
// for a store, and to Supabase Cloud otherwise. On an unprovisioned device this
// is byte-for-byte the previous behaviour.
const SUPABASE_URL = activeBackend.url;
const SUPABASE_PUBLISHABLE_KEY = activeBackend.anonKey;

// Local and cloud sign tokens with different secrets, so a session from one is
// garbage to the other. Give the local session its own storage key so the two
// park side by side instead of presenting a token that gets rejected on every
// request. Cloud keeps supabase-js's default key and preview storage broker.
const authOptions =
  activeBackend.mode === "local"
    ? { storage: localStorage, storageKey: "blennix.auth.local" }
    : { storage: brokeredPreviewStorage() };
// --- END BLENNIX LOCAL-FIRST (1/2) ------------------------------------------

// Import the supabase client like this:
// import { supabase } from "@/integrations/supabase/client";

export const supabase = createClient<Database>(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    // --- BLENNIX LOCAL-FIRST (2/2) ------------------------------------------
    ...authOptions,
    // --- END BLENNIX LOCAL-FIRST (2/2) --------------------------------------
  }
});

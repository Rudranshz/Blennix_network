# Blennix POS (`Blennix_network`)

Cloud + Offline Shop-Server Restaurant POS & Inventory Management System (React + Vite + Supabase + Docker).

---

## Architecture Overview

- **Frontend (`src/`):** React 18, TypeScript, Vite, Tailwind CSS, shadcn/ui, TanStack React Query, React Router.
- **Database & Edge Functions (`supabase/`, `drizzle/`):** PostgreSQL schema, branch-scoped RLS policies, `staff_names()`, `branch_settings`, `store_backend_mode`, and Deno Edge Functions.
- **Local Shop Server (`demo-stack/`):** 5-container local Supabase stack (`db`, `auth`, `rest`, `realtime`, `kong` on port `8000`) + Node sync worker (`sync/sync-worker.mjs`) + Windows ops/installer scripts (`SETUP.bat`, `INSTALL.ps1`, `start-local.ps1`, `test-local.ps1`, `backup.ps1`).
- **Failover & Routing (`src/lib/backend.ts`):**
  - Unprovisioned clients connect directly to Supabase Cloud (`VITE_SUPABASE_URL`).
  - Shop tills use `VITE_LOCAL_SUPABASE_URL` (auto-written to `.env.local` by `demo-stack/start-local.ps1`) or `?store=<base64url>` provisioning, keeping local auth sessions isolated (`blennix.auth.local`) and polling Cloud `store_backend_mode` for store-wide failover.

---

## Running the Full Local Pipeline (Windows + Docker Desktop)

### Prerequisites
- **Windows 10/11** with **WSL 2 & Hardware Virtualization** enabled
- **Docker Desktop** running (`Engine running`)
- **Node.js 20+**

### Option 1: Automated One-Click Setup (Recommended)
1. Clone this repo outside syncing folders (`Desktop`/`Documents`/`OneDrive`)—e.g. `C:\blennix\Blennix_network`:
   ```powershell
   git clone https://github.com/Rudranshz/Blennix_network.git C:\blennix\Blennix_network
   cd C:\blennix\Blennix_network
   ```
2. Double-click `SETUP.bat` (or run in **PowerShell as Administrator**):
   ```powershell
   # On a personal/demo laptop (leaves Windows auto-login & static IP untouched):
   powershell -ExecutionPolicy Bypass -File .\SETUP.ps1 -SkipMachineSettings -NoReboot

   # Or for offline demo data without cloud credentials:
   powershell -ExecutionPolicy Bypass -File .\SETUP.ps1 -SkipMachineSettings -NoReboot -DemoData
   ```
3. `INSTALL.ps1` / `SETUP.ps1` automatically runs `demo-stack/scripts/bootstrap.mjs` to generate fresh local secrets (`demo-stack/.env`, `init/99-roles.sql`, `kong/kong.yml`) and builds `demo-stack/schema.sql` from `supabase/migrations/` + `drizzle/migrations/`.

### Option 2: Manual Local Pipeline Commands
```powershell
# 1. Install frontend & sync-worker dependencies
npm ci
npm --prefix demo-stack ci

# 2. Generate local secrets, Kong config, DB init SQL, and schema.sql
powershell -ExecutionPolicy Bypass -File .\demo-stack\bootstrap.ps1

# 3. Configure .env (Cloud Supabase) and demo-stack\.env.sync (Cloud login + BRANCH_ID)
#    (Or run INSTALL.ps1 -NoAutoStart -DemoData for built-in sample data)

# 4. Start Docker stack + sync worker + Vite dev server (:8080)
cd demo-stack
powershell -ExecutionPolicy Bypass -File .\start-local.ps1

# 5. Run the 22 health checks (in a second PowerShell window)
powershell -ExecutionPolicy Bypass -File .\test-local.ps1
```

Open **`http://localhost:8080`** for POS, or **`http://localhost:8080/connect`** to scan the QR code onto phones/tablets on the same Wi-Fi.

> **Firewall note:** If `test-local.ps1` warns `PHONE WILL BE BLOCKED`, mark your Wi-Fi profile as `Private` in Admin PowerShell:
> ```powershell
> Set-NetConnectionProfile -InterfaceAlias 'Wi-Fi' -NetworkCategory Private
> ```

---

## Running Frontend Only (Cloud Mode, No Docker)
```powershell
copy .env.example .env
# Edit .env with your VITE_SUPABASE_PROJECT_ID, VITE_SUPABASE_URL, and VITE_SUPABASE_PUBLISHABLE_KEY
npm ci
npm run dev
```

---

## Secret & Git Hygiene
The following files are generated locally and **never committed** (enforced by `.gitignore` and `demo-stack/.gitignore`):
- `.env`, `.env.local`, `.setup-state`
- `demo-stack/.env`, `demo-stack/.env.sync`, `demo-stack/init/99-roles.sql`, `demo-stack/kong/kong.yml`, `demo-stack/schema.sql`, `demo-stack/_*_tmp.sql`

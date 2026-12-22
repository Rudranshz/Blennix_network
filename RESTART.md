# Restarting after a reboot

## One command

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\start-local.ps1
```

It starts Docker Desktop, brings the five services back, works out the laptop's
current WiFi address, updates the app's config if the address changed, checks
the firewall, prints the phone URL and starts the app.

**Leave that window open.** Closing it stops the app.

## To check everything

In a second PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File D:\Dines\dinesmart-hub-main\demo-stack\test-local.ps1
```

21 checks. Last run before the reboot: **21 passed, 0 failed**.

## Details

| | |
|---|---|
| Phone URL | printed by the script (was `http://192.168.0.120:8080`) |
| Login | `demo@blennix.local` / `demo1234` |
| Manager PIN | `1234` |
| Seeded | 12 dishes, 6 categories, 6 tables |

Your data survives reboots — it lives in a Docker volume, not in memory.

## What is still untested

1. **Phone test.** Open the phone URL on the same WiFi, log in, open Billing,
   place an order, then check **Active Orders** on the laptop at
   `http://localhost:8080`. The order should be there.
2. **Offline test.** Unplug the router's internet cable, leaving WiFi on, and
   repeat. It should behave identically.

   **Do not use aeroplane mode** — that turns off WiFi too, so the phone cannot
   reach the laptop. WiFi is what the store server runs on.

## If something misbehaves

| Symptom | Fix |
|---|---|
| Phone cannot open the page | Re-run `start-local.ps1` — your WiFi address probably changed |
| "Docker is not responding" | Open Docker Desktop, wait for it to start, run the script again |
| App loads but has no menu | Run `test-local.ps1` and send me the failing lines |
| Everything looks broken | `docker compose down` then `start-local.ps1` |

## Where we are overall

**Done:** every record tagged to its restaurant, shared settings, manager PIN
enforced, app installs on a phone and works offline, and a local server running
your real database structure.

**Next:** the sync engine, so orders placed on the local server reach the cloud
when the connection returns. Orders currently stay on the laptop.

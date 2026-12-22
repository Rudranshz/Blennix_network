# Starts the sync worker - the part that carries orders up to the cloud and
# brings menu changes down.
#
#   powershell -ExecutionPolicy Bypass -File .\start-worker.ps1
#
# It closes any worker already running first, so you can run this as often as
# you like and never end up with two of them fighting over the same orders.
# Leave the window open: closing it stops syncing (orders are still safe on
# this server, they just wait).

$ErrorActionPreference = "Continue"
$stack = $PSScriptRoot

# Name the window, so it is obvious which of the two open windows this is.
try { $Host.UI.RawUI.WindowTitle = "BLENNIX - SYNC WORKER (orders to cloud)" } catch { }

Write-Host ""
Write-Host "BLENNIX SYNC WORKER" -ForegroundColor Cyan
Write-Host ""

# ---- close any copy already running ---------------------------------------
# Node does not reload code, so an old process keeps running the old logic
# however many times the file is edited. This is the step that is easy to
# forget, which is why it happens automatically here.
$old = Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -like "*sync-worker*" }

if ($old) {
  foreach ($p in $old) {
    $age = [int]((Get-Date) - $p.CreationDate).TotalMinutes
    Write-Host ("  closing old worker  pid " + $p.ProcessId + "  (running " + $age + " min)") -ForegroundColor Yellow
    Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
  }
  Start-Sleep -Seconds 1
} else {
  Write-Host "  no worker was running" -ForegroundColor DarkGray
}

# ---- sanity checks before starting ----------------------------------------
if (-not (Test-Path (Join-Path $stack ".env.sync"))) {
  Write-Host ""
  Write-Host "  Cannot start: demo-stack\.env.sync is missing." -ForegroundColor Red
  Write-Host "  It holds the cloud address and sign-in used to send orders up." -ForegroundColor Red
  Write-Host ""
  exit 1
}

$db = docker ps --filter "name=blennix-demo-db" --format "{{.Names}}" 2>$null
if (-not $db) {
  Write-Host ""
  Write-Host "  Cannot start: the local database is not running." -ForegroundColor Red
  Write-Host "  Run start-local.ps1 first." -ForegroundColor Red
  Write-Host ""
  exit 1
}

Write-Host ""
Write-Host "  Starting. What you should see:" -ForegroundColor Green
Write-Host "    - a line every 20 seconds"
Write-Host "    - 'no internet - orders are safe here' when the connection drops"
Write-Host "    - 'back online - caught up' when it returns"
Write-Host ""
Write-Host "  Leave this window open. Ctrl+C stops syncing." -ForegroundColor DarkGray
Write-Host ""

Set-Location $stack
node sync/sync-worker.mjs

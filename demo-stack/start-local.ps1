# Starts the whole local setup and adapts to whatever network you are on.
#
#   powershell -ExecutionPolicy Bypass -File .\start-local.ps1
#
# Run this again any time you change WiFi, restart the laptop, or the phone
# stops connecting. It re-detects the address every time, so nothing is ever
# hard-coded to one network.

$ErrorActionPreference = "Continue"
try { $Host.UI.RawUI.WindowTitle = "BLENNIX - APP SERVER (the website)" } catch { }
$root  = Split-Path -Parent $PSScriptRoot
$stack = $PSScriptRoot

function Step($n) { Write-Host "`n== $n" -ForegroundColor Cyan }

# ------------------------------------------------------- 0. Bootstrap untracked files
if ((-not (Test-Path "$stack\.env")) -or (-not (Test-Path "$stack\init\99-roles.sql")) -or (-not (Test-Path "$stack\kong\kong.yml")) -or (-not (Test-Path "$stack\schema.sql"))) {
  Step "Bootstrap"
  Write-Host "   generating untracked local config and schema..." -ForegroundColor Yellow
  & node (Join-Path $stack "scripts\bootstrap.mjs")
  if ($LASTEXITCODE -ne 0) {
    Write-Host "   Bootstrap failed. Run demo-stack\bootstrap.ps1 to inspect." -ForegroundColor Red
    exit 1
  }
}

# ---------------------------------------------------------------- 1. Docker
Step "Docker"
$engine = docker info --format "{{.ServerVersion}}" 2>$null
if (-not $engine) {
  Write-Host "   starting Docker Desktop..."
  $exe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
  if (Test-Path $exe) { Start-Process $exe }
  foreach ($i in 1..25) {
    Start-Sleep -Seconds 6
    $engine = docker info --format "{{.ServerVersion}}" 2>$null
    if ($engine) { break }
  }
}
if (-not $engine) { Write-Host "   Docker is not responding. Open Docker Desktop and run this again." -ForegroundColor Red; exit 1 }
Write-Host "   engine $engine" -ForegroundColor Green

# ------------------------------------------------------------- 2. Containers
# Docker Desktop can lose the ability to START containers while the ones
# already running carry on serving perfectly. When that happens, "docker
# compose up -d" hangs for ever, with no error - and this is the script the
# shop double-clicks, so a silent hang here looks like a dead till. It is
# given a time limit, and if it runs out, Docker Desktop is restarted and it
# is tried once more. That turns the one failure that needs a human into a
# two-minute recovery that happens by itself.
function ComposeUp($timeoutSec) {
  $job = Start-Job -ScriptBlock {
    param($s)
    Set-Location $s
    docker compose up -d 2>&1
  } -ArgumentList $stack
  if (Wait-Job $job -Timeout $timeoutSec) {
    Receive-Job $job | Out-Null
    Remove-Job $job -Force -ErrorAction SilentlyContinue
    return $true
  }
  Stop-Job $job -ErrorAction SilentlyContinue
  Remove-Job $job -Force -ErrorAction SilentlyContinue
  return $false
}

Step "Local server"
Set-Location $stack

if (-not (ComposeUp 150)) {
  Write-Host "   Docker is not starting containers - restarting Docker Desktop..." -ForegroundColor Yellow
  Get-CimInstance Win32_Process -Filter "Name='docker.exe'" -ErrorAction SilentlyContinue |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Get-Process "Docker Desktop", "com.docker.backend", "com.docker.build" -ErrorAction SilentlyContinue |
    Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 10
  $exe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
  if (Test-Path $exe) { Start-Process $exe }
  $back = $null
  foreach ($i in 1..40) {
    Start-Sleep -Seconds 6
    $back = docker info --format "{{.ServerVersion}}" 2>$null
    if ($back) { break }
  }
  if (-not $back) {
    Write-Host "   Docker did not come back. Open Docker Desktop, wait for" -ForegroundColor Red
    Write-Host "   'Engine running', then run this again." -ForegroundColor Red
    exit 1
  }
  Write-Host "   Docker restarted - trying again..." -ForegroundColor Yellow
  if (-not (ComposeUp 150)) {
    Write-Host "   Still not starting. Restart this computer and run this again." -ForegroundColor Red
    exit 1
  }
  Write-Host "   recovered" -ForegroundColor Green
}

foreach ($i in 1..20) {
  Start-Sleep -Seconds 3
  $health = docker compose ps db --format "{{.Status}}" 2>$null
  if ($health -match "healthy") { break }
}
$running = (docker compose ps --format "{{.Service}}" 2>$null | Measure-Object -Line).Lines
Write-Host "   $running services running" -ForegroundColor Green

# ------------------------------------------------------- 3. Network address
Step "Network"
$candidates = Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object {
    $_.IPAddress -notlike "127.*" -and
    $_.IPAddress -notlike "169.254.*" -and
    $_.InterfaceAlias -notlike "*Loopback*" -and
    $_.InterfaceAlias -notlike "*vEthernet*" -and
    $_.InterfaceAlias -notlike "*Docker*" -and
    $_.InterfaceAlias -notlike "*PANGP*"
  }
$wifi = $candidates | Where-Object { $_.InterfaceAlias -like "*Wi-Fi*" } | Select-Object -First 1
$ip = if ($wifi) { $wifi.IPAddress } else { ($candidates | Select-Object -First 1).IPAddress }
if (-not $ip) { Write-Host "   No network address found. Connect to WiFi and run this again." -ForegroundColor Red; exit 1 }
Write-Host "   this laptop is $ip" -ForegroundColor Green

# ------------------------------------------------------------ 4. App config
Step "App configuration"
$anon = ((Get-Content "$stack\.env" | Select-String '^ANON_KEY=').ToString() -split '=',2)[1].Trim()
$envPath = "$root\.env.local"
$desired = "VITE_LOCAL_SUPABASE_URL=http://${ip}:8000`nVITE_LOCAL_SUPABASE_ANON_KEY=$anon`n"
$current = if (Test-Path $envPath) { Get-Content $envPath -Raw } else { "" }
if ($current -ne $desired) {
  Set-Content -Path $envPath -Value $desired -Encoding ascii -NoNewline
  Write-Host "   updated for this network" -ForegroundColor Yellow
} else {
  Write-Host "   already correct" -ForegroundColor Green
}

# ------------------------------------------------------------- 5. Firewall
Step "Firewall"
$missing = @()
foreach ($p in 8000, 8080) {
  if (-not (Get-NetFirewallRule -DisplayName "Blennix local $p" -ErrorAction SilentlyContinue)) { $missing += $p }
}
if ($missing.Count -gt 0) {
  Write-Host "   Ports $($missing -join ', ') are not open yet - your phone will not connect." -ForegroundColor Yellow
  Write-Host "   Run ONCE in an Administrator PowerShell:" -ForegroundColor Yellow
  foreach ($p in $missing) {
    Write-Host "     New-NetFirewallRule -DisplayName `"Blennix local $p`" -Direction Inbound -Action Allow -Protocol TCP -LocalPort $p -Profile Private"
  }
} else {
  Write-Host "   ports 8000 and 8080 are open" -ForegroundColor Green
}

# --------------------------------------------------- 5b. no leftover copies
# An app server left running from an earlier session keeps port 8080, so a new
# one quietly moves to 8081 - and the phone is then told the wrong address and
# talks to the old copy, which still points at the previous network.
Step "Previous sessions"
$stale = Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -like "*vite*" }
if ($stale) {
  $stale | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Start-Sleep -Seconds 2
  Write-Host "   closed $($stale.Count) old app server(s)" -ForegroundColor Yellow
} else {
  Write-Host "   none running" -ForegroundColor Green
}

# --------------------------------------------------- 5c. the sync worker
# Orders only reach the cloud while this is running, and forgetting to restart
# it after a code change means the old logic keeps running - so it is started
# here, in its own clearly named window, rather than left to be remembered.
Step "Sync worker"
# Quoted: Start-Process passes these items to the command line untouched, so an
# unquoted path containing a space would leave the shop with no sync worker and
# no obvious reason why orders never reach the cloud.
Start-Process -FilePath "powershell" -ArgumentList @(
  "-NoExit", "-NoProfile", "-ExecutionPolicy", "Bypass",
  "-File", ('"' + (Join-Path $stack "start-worker.ps1") + '"')
) | Out-Null
Write-Host "   started in its own window: 'BLENNIX - SYNC WORKER'" -ForegroundColor Green

# ------------------------------------------------------------------ 6. Ready
Step "Ready"
Write-Host ""
Write-Host "   On this laptop :  http://localhost:8080"
Write-Host "   On your phone  :  http://${ip}:8080" -ForegroundColor Green
Write-Host ""
Write-Host "   Login          :  demo@blennix.local  /  demo1234"
Write-Host "   Manager PIN    :  1234"
Write-Host ""
Write-Host "   The phone must be on the SAME WiFi as this laptop."
Write-Host ""
Write-Host "   Two windows are now open:"
Write-Host "     THIS one                  - the app (the website itself)"
Write-Host "     BLENNIX - SYNC WORKER     - carries orders up to the cloud"
Write-Host ""
Write-Host "   Starting the app - leave this window open. Ctrl+C stops it."
Write-Host ""

Set-Location $root
npm run dev

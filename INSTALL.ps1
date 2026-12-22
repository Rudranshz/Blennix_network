# ============================================================================
#  BLENNIX SHOP SERVER - ONE-COMMAND INSTALLER
# ============================================================================
#
#  Right-click this file and choose "Run with PowerShell".
#  Or, in any PowerShell window:
#
#      powershell -ExecutionPolicy Bypass -File .\INSTALL.ps1
#
#  It installs Node.js and Docker if they are missing, builds the local
#  server, loads the restaurant's data, opens the firewall, sets the machine
#  to start everything by itself after a power cut, sets up nightly backups,
#  and finishes by running the 22 health checks.
#
#  SAFE TO RUN AGAIN. Every step checks whether it is already done and skips
#  it. If a reboot is needed part-way through, reboot and run this again - it
#  carries on from where it stopped.
#
#  It never writes to the cloud. The only thing it reads from the cloud is the
#  menu and staff list, and only if you give it a login.
#
#  Switches:
#     -DemoData     use the built-in demo menu instead of the real restaurant's
#     -NoAutoStart  skip the start-on-boot and backup tasks (for a test machine)
#     -Force        redo the package install even if it looks done
# ============================================================================

param(
  [switch]$DemoData,
  [switch]$NoAutoStart,
  [switch]$Force,
  # Set by SETUP.ps1, which drives this file. It means "never wait for a
  # keypress, and report why you stopped as an exit code so SETUP can act".
  [switch]$Unattended,
  # Answers step 12 up front, so a restart part-way through costs no answers.
  [string]$BranchName,
  # Where the nightly backups are kept, and for how long. SETUP.ps1 asks for
  # these; on their own they keep the values a shop box has always used.
  [string]$BackupDir = "C:\blennix-backups",
  [int]$KeepDays = 30
)

$ErrorActionPreference = "Continue"
try { $Host.UI.RawUI.WindowTitle = "BLENNIX - INSTALLER" } catch { }

$root  = $PSScriptRoot
$stack = Join-Path $root "demo-stack"

# ====================================================================== THE LOG
# This file keeps its OWN log, separate from SETUP's.
#
# SETUP runs this installer as a separate program, and a transcript only ever
# records the output of the window it was started in - a parent process cannot
# capture what a child prints. So without this, the log SETUP writes would hold
# its own handful of messages and miss all fourteen steps below: the Docker
# errors, the npm errors, the database errors and the health checks. In other
# words, it would miss everything worth reading.
#
# A separate file also sidesteps the obvious alternative's problem: two
# programs cannot append to one transcript, because the first holds it open.
$script:logging = $false
try {
  $logDir = Join-Path $env:ProgramData "Blennix"
  if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
  try {
    Start-Transcript -Path (Join-Path $logDir "install-log.txt") -Append -ErrorAction Stop | Out-Null
    $script:logging = $true
  } catch {
    # Another copy still holds the file - during the moment this script hands
    # over to an elevated version of itself, for instance. Its own numbered
    # file is better than no log at all, and COLLECT-LOGS gathers them all.
    Start-Transcript -Path (Join-Path $logDir ("install-log-" + $PID + ".txt")) -Append -ErrorAction Stop | Out-Null
    $script:logging = $true
  }
} catch { }

# ---------------------------------------------------------------- appearance
$script:stepNo = 0
function Step($title) {
  $script:stepNo++
  Write-Host ""
  Write-Host ("  [" + $script:stepNo + "/14]  " + $title) -ForegroundColor Cyan
  Write-Host ("  " + ("-" * 70)) -ForegroundColor DarkGray
}
function Ok($msg)    { Write-Host "         $msg" -ForegroundColor Green }
function Info($msg)  { Write-Host "         $msg" -ForegroundColor Gray }
function Warn($msg)  { Write-Host "         $msg" -ForegroundColor Yellow }
function Problem($msg) { Write-Host "         $msg" -ForegroundColor Red }

# $code lets SETUP.ps1 tell the difference between "restart Windows and carry
# on" and "something is actually wrong":
#    10 = Docker Desktop installed, Windows needs a restart
#    11 = Node.js installed, this window cannot see it yet
#    12 = the folder is inside OneDrive/Documents/Desktop
#    13 = the cloud login is not filled in
#    14 = nobody answered which shop this is
#     1 = anything else
function Die($msg, $whatNow, $code = 1) {
  Write-Host ""
  Write-Host "  ============================================================" -ForegroundColor Red
  Write-Host "   STOPPED: $msg" -ForegroundColor Red
  Write-Host "  ============================================================" -ForegroundColor Red
  if ($whatNow) {
    Write-Host ""
    Write-Host "   What to do:" -ForegroundColor Yellow
    foreach ($l in $whatNow) { Write-Host "     $l" -ForegroundColor Yellow }
  }
  Write-Host ""
  Write-Host "   Nothing is broken. Fix the above and run INSTALL.ps1 again -" -ForegroundColor Gray
  Write-Host "   it carries on from here." -ForegroundColor Gray
  Write-Host ""
  Write-Host ""
  Write-Host "   TO GET HELP WITH THIS:" -ForegroundColor Cyan
  Write-Host "     Double-click  COLLECT-LOGS.bat  in the project folder." -ForegroundColor Cyan
  Write-Host "     It puts one file on the desktop. Send that file." -ForegroundColor Cyan
  Write-Host ""
  try { Stop-Transcript | Out-Null } catch { }
  if (-not $Unattended) { Read-Host "   Press Enter to close" }
  exit $code
}

function RefreshPath {
  $m = [System.Environment]::GetEnvironmentVariable("Path", "Machine")
  $u = [System.Environment]::GetEnvironmentVariable("Path", "User")
  $env:Path = "$m;$u"
}

# Writes a file with no byte-order mark. A BOM on the first line of a settings
# file makes the first setting unreadable, which is a very confusing failure.
function WriteTextNoBom($path, $text) {
  $enc = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($path, $text, $enc)
}

function ReadSettings($path) {
  $out = @{}
  if (-not (Test-Path $path)) { return $out }
  foreach ($line in (Get-Content $path)) {
    $t = $line.Trim()
    if ((-not $t) -or $t.StartsWith("#") -or (-not $t.Contains("="))) { continue }
    $i = $t.IndexOf("=")
    $out[$t.Substring(0, $i).Trim()] = $t.Substring($i + 1).Trim()
  }
  return $out
}

# Replaces one setting in place, keeping every comment and blank line as it is.
function SetSetting($path, $key, $value) {
  $lines = @(Get-Content $path)
  $done  = $false
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match "^\s*$([regex]::Escape($key))\s*=") {
      $lines[$i] = "$key=$value"
      $done = $true
    }
  }
  if (-not $done) { $lines += "$key=$value" }
  WriteTextNoBom $path (($lines -join "`r`n") + "`r`n")
}

# Asks the database one question, giving up after 40 seconds.
#
# Docker's command channel can jam: "docker exec" then hangs for ever with no
# error, while the containers already running serve the shop perfectly. An
# installer that hangs looks broken, so this says what happened instead.
function Psql($sql) {
  $job = Start-Job -ScriptBlock {
    param($s, $q)
    Set-Location $s
    docker compose exec -T db psql -U postgres -d postgres -t -A -c $q 2>$null
  } -ArgumentList $stack, $sql

  $done = Wait-Job $job -Timeout 40
  if (-not $done) {
    Stop-Job $job -ErrorAction SilentlyContinue
    Remove-Job $job -Force -ErrorAction SilentlyContinue
    Die "The database is not answering commands." @(
      "Docker's command channel has jammed. The shop server itself may be",
      "running fine - this is Docker, not the database. To clear it:",
      "  1. Quit Docker Desktop from the tray icon",
      "  2. Open it again and wait for 'Engine running'",
      "  3. Run INSTALL.ps1 again",
      "No data is lost by doing this."
    )
  }
  $out = (Receive-Job $job | Out-String).Trim()
  Remove-Job $job -Force -ErrorAction SilentlyContinue
  return $out
}

Write-Host ""
Write-Host "  ============================================================" -ForegroundColor Cyan
Write-Host "   BLENNIX SHOP SERVER - INSTALLER" -ForegroundColor Cyan
Write-Host "  ============================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "   Installing into: $root" -ForegroundColor Gray
Write-Host "   This takes 20-40 minutes, mostly waiting on downloads." -ForegroundColor Gray
Write-Host "   You can run it again at any time." -ForegroundColor Gray

# ============================================================ 1. ADMIN RIGHTS
Step "Checking permissions"

$me = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Warn "Administrator rights are needed (firewall, start-on-boot)."
  Info "Asking Windows for permission - approve the prompt..."
  $argList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"")
  if ($DemoData)    { $argList += "-DemoData" }
  if ($NoAutoStart) { $argList += "-NoAutoStart" }
  if ($Force)       { $argList += "-Force" }
  if ($Unattended)  { $argList += "-Unattended" }
  if ($BranchName)  { $argList += @("-BranchName", "`"$BranchName`"") }
  if ($BackupDir)   { $argList += @("-BackupDir", "`"$BackupDir`"") }
  if ($KeepDays)    { $argList += @("-KeepDays", "$KeepDays") }
  try {
    Start-Process -FilePath "powershell" -Verb RunAs -ArgumentList $argList
    exit 0
  } catch {
    Die "Could not get Administrator rights." @(
      "Close this window.",
      "Right-click PowerShell and choose 'Run as administrator'.",
      "Then run:  powershell -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    )
  }
}
Ok "running as Administrator"

# =========================================================== 2. THE FILES ARE
Step "Checking the files arrived"

$needed = @(
  (Join-Path $root  "package.json"),
  (Join-Path $stack "docker-compose.yml"),
  (Join-Path $stack "grants.sql"),
  (Join-Path $stack "init\99-roles.sql.tmpl"),
  (Join-Path $stack "kong\kong.yml.tmpl"),
  (Join-Path $stack "scripts\bootstrap.mjs"),
  (Join-Path $root  "supabase\migrations")
)
$missing = @()
foreach ($f in $needed) { if (-not (Test-Path $f)) { $missing += $f } }

if ($missing.Count -gt 0) {
  foreach ($f in $missing) { Problem "missing: $f" }
  Die "Some required repository files are missing." @(
    "Make sure the whole repository was cloned or copied cleanly."
  )
}
Ok "all required source files present"

if ($root -like "*OneDrive*" -or $root -like "*\Documents\*" -or $root -like "*\Desktop\*") {
  Warn "This folder may be inside a syncing folder (OneDrive/Documents/Desktop)."
  Warn "Containers and file-syncing corrupt each other. C:\blennix\ is safer."
  if ($Unattended) {
    Die "This folder is inside a folder Windows keeps syncing." @(
      "Move the project to C:\blennix\ and run SETUP again."
    ) 12
  }
  $ans = Read-Host "         Continue anyway? (y/N)"
  if ($ans -ne "y") { Die "Move the folder to C:\blennix\ and run this again." @() }
}

# ================================================================= 3. NODE.JS
Step "Node.js"

RefreshPath
$nodeVer = $null
try { $nodeVer = (& node -v) 2>$null } catch { }

if (-not $nodeVer) {
  Info "not installed - installing it now (about 5 minutes)..."
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Die "Node.js is missing and winget is not available to install it." @(
      "Install Node.js LTS by hand from https://nodejs.org",
      "Take every default, then run INSTALL.ps1 again."
    )
  }
  winget install --id OpenJS.NodeJS.LTS --accept-source-agreements --accept-package-agreements --silent
  RefreshPath
  try { $nodeVer = (& node -v) 2>$null } catch { }
  if (-not $nodeVer) {
    Die "Node.js was installed but this window cannot see it yet." @(
      "Close this window and run INSTALL.ps1 again.",
      "(A new window picks up the new installation.)"
    ) 11
  }
}
Ok "Node.js $nodeVer"

# Generate local secrets/configs/schema if cloned fresh from git
if ((-not (Test-Path (Join-Path $stack ".env"))) -or (-not (Test-Path (Join-Path $stack "schema.sql"))) -or (-not (Test-Path (Join-Path $stack "init\99-roles.sql"))) -or (-not (Test-Path (Join-Path $stack "kong\kong.yml")))) {
  Info "bootstrapping untracked local server config and schema.sql..."
  & node (Join-Path $stack "scripts\bootstrap.mjs")
  if ($LASTEXITCODE -ne 0) {
    Die "Local bootstrap failed." @(
      "Run manually to see the error:  node `"$stack\scripts\bootstrap.mjs`""
    )
  }
  Ok "local config and schema generated"
}

# ========================================================== 4. DOCKER DESKTOP
Step "Docker Desktop"

RefreshPath
$hasDocker = [bool](Get-Command docker -ErrorAction SilentlyContinue)

if (-not $hasDocker) {
  Info "not installed - installing it now (about 15 minutes)..."
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Die "Docker Desktop is missing and winget is not available." @(
      "Install it by hand from https://www.docker.com/products/docker-desktop/",
      "Keep 'Use WSL 2' ticked. Restart when asked.",
      "Then run INSTALL.ps1 again."
    )
  }

  # Docker Desktop runs on WSL 2, and on a machine that has never used it the
  # two Windows features it needs are off. Turning them on BEFORE Docker goes
  # in means the one restart below covers both; left until afterwards, Docker
  # starts, fails with "WSL 2 installation is incomplete", and needs a second
  # restart that nobody is expecting. Both commands are safe to run when the
  # features are already on, and both are allowed to fail quietly: on an older
  # build they are simply not available, and Docker's own installer will then
  # say so far more clearly than this script could.
  Info "turning on the Windows features Docker needs (WSL 2)..."
  try {
    & wsl --install --no-distribution 2>&1 | Out-Null
  } catch { }
  foreach ($feature in @("Microsoft-Windows-Subsystem-Linux", "VirtualMachinePlatform")) {
    try {
      & dism.exe /online /enable-feature /featurename:$feature /all /norestart 2>&1 | Out-Null
    } catch { }
  }
  Ok "WSL 2 features requested"

  winget install --id Docker.DockerDesktop --accept-source-agreements --accept-package-agreements --silent
  Die "Docker Desktop is installed. Windows needs a restart now." @(
    "1. Restart this computer.",
    "2. Open Docker Desktop once, accept the terms, and wait for it to start.",
    "3. In Docker Desktop: Settings - General - tick",
    "   'Start Docker Desktop when you sign in'.",
    "4. Run INSTALL.ps1 again. It will carry on from here."
  ) 10
}

$engine = docker info --format "{{.ServerVersion}}" 2>$null
if (-not $engine) {
  Info "Docker is installed but not running - starting it..."
  $exe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
  if (Test-Path $exe) { Start-Process $exe }
  foreach ($i in 1..30) {
    Start-Sleep -Seconds 6
    $engine = docker info --format "{{.ServerVersion}}" 2>$null
    if ($engine) { break }
    if ($i % 5 -eq 0) { Info "still waiting for Docker ($($i * 6)s)..." }
  }
}
if (-not $engine) {
  Die "Docker is not responding." @(
    "Open Docker Desktop and wait until it says 'Engine running'.",
    "If it asks you to accept terms or update WSL, do that first.",
    "Then run INSTALL.ps1 again."
  )
}
Ok "Docker engine $engine"

# ====================================================== 5. THE SERVER IMAGES
Step "The server's building blocks"

$bundle = Join-Path $root "docker-images\blennix-images.tar"
$havePostgres = docker images --format "{{.Repository}}:{{.Tag}}" 2>$null | Select-String -SimpleMatch "supabase/postgres:15.8.1.060"

if (-not $havePostgres) {
  if (Test-Path $bundle) {
    $sizeGb = [math]::Round((Get-Item $bundle).Length / 1GB, 1)
    Info "loading them from the USB kit ($sizeGb GB) - no internet needed..."
    docker load -i $bundle
    Ok "loaded from the kit"
  } else {
    Info "downloading them (about 1.5 GB, 10-20 minutes)..."
    Info "this needs internet, and happens only once on this machine"
    Set-Location $stack
    docker compose pull
    Ok "downloaded"
  }
} else {
  Ok "already present"
}

# ============================================================ 6. THE PACKAGES
Step "The app's packages"

$needRoot  = $Force -or (-not (Test-Path (Join-Path $root  "node_modules\vite")))
$needStack = $Force -or (-not (Test-Path (Join-Path $stack "node_modules\pg")))

if ($needRoot) {
  Info "installing the app's packages (3-5 minutes)..."
  Set-Location $root
  npm install --no-audit --no-fund
  if (-not (Test-Path (Join-Path $root "node_modules\vite"))) {
    Die "The app's packages did not install." @(
      "Check the internet connection, then run INSTALL.ps1 again.",
      "If it keeps failing, run 'npm install' in $root by hand and read the error."
    )
  }
  Ok "app packages installed"
} else {
  Ok "app packages already installed"
}

if ($needStack) {
  Info "installing the sync worker's packages..."
  Set-Location $stack
  npm install --no-audit --no-fund
  if (-not (Test-Path (Join-Path $stack "node_modules\pg"))) {
    Die "The sync worker's packages did not install." @(
      "Run 'npm install' in $stack by hand and read the error.",
      "Without this, orders never reach the cloud."
    )
  }
  Ok "sync worker packages installed"
} else {
  Ok "sync worker packages already installed"
}

# ========================================================= 7. WINDOWS SETTINGS
Step "Stopping Windows from going to sleep"

powercfg /change standby-timeout-ac 0   | Out-Null
powercfg /change monitor-timeout-ac 0   | Out-Null
powercfg /change hibernate-timeout-ac 0 | Out-Null
Ok "never sleeps on mains power"

$battery = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
if ($battery) {
  powercfg /setacvalueindex SCHEME_CURRENT 4f971e89-eebd-4455-a8de-9e59040e7347 5ca83367-6e45-459f-a27b-476b1d01c936 0 | Out-Null
  powercfg /setactive SCHEME_CURRENT | Out-Null
  Ok "closing the lid no longer stops it (this is a laptop)"
  Info "a laptop battery is a free power-cut backup - leave it plugged in"
}

# =============================================================== 8. FIREWALL
Step "Letting the shop's phones and tills through"

foreach ($p in 8000, 8080) {
  $rule = Get-NetFirewallRule -DisplayName "Blennix local $p" -ErrorAction SilentlyContinue
  if (-not $rule) {
    New-NetFirewallRule -DisplayName "Blennix local $p" -Direction Inbound -Action Allow `
      -Protocol TCP -LocalPort $p -Profile Private | Out-Null
    Ok "opened port $p"
  } else {
    if ($rule.Enabled -ne "True") { Enable-NetFirewallRule -DisplayName "Blennix local $p" }
    Ok "port $p already open"
  }
}

# A rule only applies to networks in its own profile, so a shop network that
# Windows has filed as Public leaves every phone blocked while this machine
# itself looks perfectly fine.
$profiles = Get-NetConnectionProfile | Where-Object { $_.IPv4Connectivity -ne "Disconnected" }
foreach ($prof in $profiles) {
  if ($prof.NetworkCategory -eq "Public") {
    Info "network '$($prof.Name)' is marked Public - phones would be blocked"
    try {
      Set-NetConnectionProfile -InterfaceAlias $prof.InterfaceAlias -NetworkCategory Private -ErrorAction Stop
      Ok "marked '$($prof.Name)' as a trusted (Private) network"
    } catch {
      Warn "could not change '$($prof.Name)' to Private - do it by hand:"
      Warn "  Set-NetConnectionProfile -InterfaceAlias '$($prof.InterfaceAlias)' -NetworkCategory Private"
    }
  } else {
    Ok "network '$($prof.Name)' is $($prof.NetworkCategory)"
  }
}

# ====================================================== 9. THE CLOUD SETTINGS
Step "The cloud login this shop server uses"

$syncPath    = Join-Path $stack ".env.sync"
$examplePath = Join-Path $stack ".env.sync.example"

if (-not (Test-Path $syncPath)) {
  if (Test-Path $examplePath) {
    Copy-Item $examplePath $syncPath
    Info "created .env.sync from the example"
  } else {
    Die "demo-stack\.env.sync is missing and there is no example to copy." @(
      "Copy it from the USB kit by hand."
    )
  }
}

$sync = ReadSettings $syncPath

if ($DemoData) {
  Info "-DemoData given: the built-in demo menu will be used"
  Info "orders will NOT be sent to the cloud on this machine"
} else {
  if ($Unattended -and (-not $sync["CLOUD_EMAIL"] -or -not $sync["CLOUD_PASSWORD"])) {
    Die "The cloud login is not filled in." @(
      "SETUP asks for this at the start, so reaching here means it was",
      "cleared afterwards. Fill in CLOUD_EMAIL and CLOUD_PASSWORD in",
      "demo-stack\.env.sync, then run SETUP again."
    ) 13
  }
  if (-not $sync["CLOUD_SUPABASE_URL"] -or $sync["CLOUD_SUPABASE_URL"] -like "*your-project-id*") {
    $u = Read-Host "         Cloud address (https://xxxx.supabase.co)"
    SetSetting $syncPath "CLOUD_SUPABASE_URL" $u.Trim()
  }
  if (-not $sync["CLOUD_ANON_KEY"] -or $sync["CLOUD_ANON_KEY"] -like "<*>") {
    $k = Read-Host "         Cloud anon/publishable key"
    SetSetting $syncPath "CLOUD_ANON_KEY" $k.Trim()
  }
  if (-not $sync["CLOUD_EMAIL"]) {
    Write-Host ""
    Info "This shop server needs its OWN cloud login - not the owner's"
    Info "personal account. If the owner later changes their password,"
    Info "a shared login would stop every shop syncing at once."
    Write-Host ""
    $e = Read-Host "         Cloud email for this shop server"
    SetSetting $syncPath "CLOUD_EMAIL" $e.Trim()
  }
  if (-not $sync["CLOUD_PASSWORD"]) {
    $sec = Read-Host "         Its password" -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    SetSetting $syncPath "CLOUD_PASSWORD" $plain
    Info "stored in demo-stack\.env.sync - this file never leaves this machine"
  }
  if (-not $sync["LOCAL_PASSWORD"]) { SetSetting $syncPath "LOCAL_PASSWORD" "demo1234" }
  $sync = ReadSettings $syncPath
  Ok "cloud login set: $($sync['CLOUD_EMAIL'])"
}

# ================================================= 10. START THE LOCAL SERVER
Step "Starting the local server"

Set-Location $stack

# The login service has to come up before the structure is loaded, because it
# creates the tables that staff accounts live in.
Info "starting the database and login service..."
docker compose up -d db auth 2>&1 | Out-Null

$healthy = $false
foreach ($i in 1..40) {
  Start-Sleep -Seconds 3
  $h = docker compose ps db --format "{{.Status}}" 2>$null
  if ("$h" -match "healthy") { $healthy = $true; break }
  if ($i % 10 -eq 0) { Info "still starting the database ($($i * 3)s)..." }
}
if (-not $healthy) {
  Die "The database did not come up." @(
    "Run:  docker compose -f `"$stack\docker-compose.yml`" logs db",
    "and read the last few lines.",
    "If the password in .env was changed, the database volume must be",
    "wiped to accept it - ask before doing that, it deletes the data."
  )
}
Ok "database running"

$tables = [int]((Psql "select count(*) from information_schema.tables where table_schema='public';") -replace '\D','')
if ($tables -lt 25) {
  Info "loading the database structure ($tables tables now)..."
  docker cp (Join-Path $stack "schema.sql") blennix-demo-db:/tmp/schema.sql | Out-Null
  docker cp (Join-Path $stack "grants.sql") blennix-demo-db:/tmp/grants.sql | Out-Null
  docker compose exec -T db psql -U postgres -d postgres -f /tmp/schema.sql 2>&1 | Out-Null
  docker compose exec -T db psql -U postgres -d postgres -f /tmp/grants.sql 2>&1 | Out-Null
  $tables = [int]((Psql "select count(*) from information_schema.tables where table_schema='public';") -replace '\D','')
  if ($tables -lt 25) {
    Die "The database structure did not load ($tables tables)." @(
      "Check that demo-stack\schema.sql is a few hundred KB, not empty.",
      "Then run INSTALL.ps1 again."
    )
  }
  Ok "structure loaded - $tables tables"
} else {
  Ok "structure already loaded - $tables tables"
}

Info "starting the remaining services..."
docker compose up -d 2>&1 | Out-Null
$running = (docker compose ps --format "{{.Service}}" 2>$null | Measure-Object -Line).Lines
Ok "$running services running"

# ============================================================ 11. THE DATA
Step "The restaurant's menu, staff and tables"

$dishes = [int]((Psql "select count(*) from public.menu_items;") -replace '\D','')

if ($dishes -gt 0) {
  Ok "already loaded - $dishes dishes"
} elseif ($DemoData) {
  Info "loading the built-in demo menu..."
  docker cp (Join-Path $stack "seed.sql") blennix-demo-db:/tmp/seed.sql | Out-Null
  docker compose exec -T db psql -U postgres -d postgres -f /tmp/seed.sql 2>&1 | Out-Null
  $dishes = [int]((Psql "select count(*) from public.menu_items;") -replace '\D','')
  Ok "demo menu loaded - $dishes dishes"
  Warn "this is DEMO data, not the restaurant's real menu"
} else {
  Info "copying the real menu, prices, staff, tables and recipes down"
  Info "from the cloud. This only READS from the cloud - it cannot"
  Info "change anything on the live site."
  Write-Host ""
  Set-Location $stack
  node sync\pull-from-cloud.mjs
  Write-Host ""
  $dishes = [int]((Psql "select count(*) from public.menu_items;") -replace '\D','')
  if ($dishes -lt 1) {
    Die "No menu came down from the cloud." @(
      "Usually the cloud email or password in demo-stack\.env.sync is wrong,",
      "or this machine has no internet right now.",
      "Fix it and run INSTALL.ps1 again.",
      "",
      "To install with no internet, use:  .\INSTALL.ps1 -DemoData",
      "and load the real data later."
    )
  }
  Ok "loaded - $dishes dishes"
}

# ========================================================= 12. WHICH SHOP
Step "Telling this server which shop it belongs to"

$sync = ReadSettings $syncPath
$branchId = $sync["BRANCH_ID"]

if ($branchId) {
  $name = Psql "select name from public.branches where id = '$branchId';"
  if ($name) {
    Ok "already set: $name"
  } else {
    Warn "BRANCH_ID is set to an id this server does not have - asking again"
    $branchId = $null
  }
}

if (-not $branchId) {
  $raw = Psql "select id || '|' || name from public.branches where is_active order by name;"
  $rows = @($raw -split "`n" | Where-Object { $_.Trim() })

  # A name given up front saves the only question that would otherwise have
  # to be answered after the restart. It must match exactly one shop; if it
  # matches none or several, the numbered list below is used instead, because
  # guessing which shop this is would put orders in the wrong restaurant.
  if ($BranchName -and $rows.Count -gt 0) {
    $hit = @($rows | Where-Object {
      $parts = $_ -split '\|', 2
      $parts.Count -eq 2 -and $parts[1].Trim() -eq $BranchName.Trim()
    })
    if ($hit.Count -eq 1) {
      $parts = $hit[0] -split '\|', 2
      $branchId = $parts[0].Trim()
      SetSetting $syncPath "BRANCH_ID" $branchId
      Ok "set from the name you gave at the start: $($parts[1].Trim())"
      $rows = @()
    } elseif ($hit.Count -gt 1) {
      Warn "more than one shop is called '$BranchName' - asking instead"
    } else {
      Warn "no shop here is called '$BranchName' - asking instead"
    }
  }

  if ($branchId) {
    # already settled by the name above
  } elseif ($rows.Count -eq 0) {
    Die "There are no branches in this database." @("The data load did not work. Run INSTALL.ps1 again.")
  } elseif ($rows.Count -eq 1) {
    $parts = $rows[0] -split '\|', 2
    $branchId = $parts[0].Trim()
    SetSetting $syncPath "BRANCH_ID" $branchId
    Ok "only one shop here, so it is set automatically: $($parts[1].Trim())"
  } else {
    Write-Host ""
    Info "This server must be locked to ONE shop. That is what stops it"
    Info "writing over another shop's orders. Pick this shop:"
    Write-Host ""
    for ($i = 0; $i -lt $rows.Count; $i++) {
      $parts = $rows[$i] -split '\|', 2
      Write-Host ("           " + ($i + 1) + ")  " + $parts[1].Trim()) -ForegroundColor White
    }
    Write-Host ""
    # If this runs with nobody at the keyboard - the resume after a restart,
    # say - Read-Host returns nothing every time and this would spin for ever.
    # Giving up is the right answer: picking a shop by guesswork would send
    # one restaurant's orders into another restaurant's books.
    $pick = 0
    $asked = 0
    while ($pick -lt 1 -or $pick -gt $rows.Count) {
      $asked++
      if ($asked -gt 10) {
        Die "Nobody answered which shop this is." @(
          "This one needs a person at the keyboard. Run SETUP again and",
          "answer it, or name the shop up front:",
          "  SETUP.ps1 -BranchName `"Andheri`""
        ) 14
      }
      $ans = Read-Host "         Which shop is this? (1-$($rows.Count))"
      [int]::TryParse($ans, [ref]$pick) | Out-Null
    }
    $parts = $rows[$pick - 1] -split '\|', 2
    $branchId = $parts[0].Trim()
    SetSetting $syncPath "BRANCH_ID" $branchId
    Ok "set to: $($parts[1].Trim())"
  }
}

# ====================================================== 13. START BY ITSELF
Step "Starting by itself after a power cut"

if ($NoAutoStart) {
  Warn "-NoAutoStart given: skipped. This machine will NOT restart on its own."
} else {
  # a) the stack, at sign-in
  $startScript = Join-Path $stack "start-local.ps1"
  $taskArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File `"$startScript`""
  $action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $taskArgs
  $trigger = New-ScheduledTaskTrigger -AtLogOn -RandomDelay (New-TimeSpan -Seconds 45)
  $set     = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) `
               -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 2) -AllowStartIfOnBatteries
  Unregister-ScheduledTask -TaskName "Blennix shop server" -Confirm:$false -ErrorAction SilentlyContinue
  Register-ScheduledTask -TaskName "Blennix shop server" -Action $action -Trigger $trigger `
    -Settings $set -RunLevel Highest `
    -Description "Starts the Blennix in-store server and sync worker" | Out-Null
  Ok "will start itself when this computer signs in"

  # b) nightly backup
  $backupScript = Join-Path $stack "backup.ps1"
  if (Test-Path $backupScript) {
    $bArgs    = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$backupScript`"" +
                " -Dir `"$BackupDir`" -KeepDays $KeepDays"
    $bAction  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $bArgs
    $bTrigger = New-ScheduledTaskTrigger -Daily -At 4am
    Unregister-ScheduledTask -TaskName "Blennix backup" -Confirm:$false -ErrorAction SilentlyContinue
    Register-ScheduledTask -TaskName "Blennix backup" -Action $bAction -Trigger $bTrigger `
      -RunLevel Highest -Description "Nightly Blennix database backup, keeps $KeepDays days" | Out-Null
    Ok "nightly backup at 4am, kept for $KeepDays days"
    Info "backups go to: $BackupDir"

    Info "taking one backup now, to prove it works..."
    & powershell -NoProfile -ExecutionPolicy Bypass -File $backupScript -Dir $BackupDir -KeepDays $KeepDays
    $newest = Get-ChildItem (Join-Path $BackupDir "blennix-*.sql") -ErrorAction SilentlyContinue |
              Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($newest) {
      $kb = [math]::Round($newest.Length / 1KB)
      Ok "backup written: $($newest.Name) ($kb KB)"
    } else {
      Warn "the backup did not produce a file - check it by hand later"
    }
  } else {
    Warn "demo-stack\backup.ps1 is missing - no backups were set up"
  }

  # c) the one thing that cannot be automated
  $auto = $null
  try {
    $auto = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" -ErrorAction Stop).AutoAdminLogon
  } catch { }
  if ("$auto" -ne "1") {
    Write-Host ""
    Warn "ONE MANUAL STEP IS LEFT, and it matters:"
    Warn "Windows must sign in by itself, or nothing starts after a power cut."
    Warn ""
    Warn "  Press Win+R, type:  netplwiz"
    Warn "  Untick 'Users must enter a user name and password'"
    Warn "  Enter this computer's password twice."
    Warn ""
    Warn "Then test it for real: hold the power button, boot, touch nothing,"
    Warn "and check the app from a phone three minutes later."
  }
}

# ============================================================ 14. SHORTCUTS
Step "Shortcuts, and the final check"

$shell = New-Object -ComObject WScript.Shell
$desktop = [Environment]::GetFolderPath("Desktop")

$bat = Join-Path $root "START-BLENNIX.bat"
if (Test-Path $bat) {
  $lnk = $shell.CreateShortcut((Join-Path $desktop "Start Blennix.lnk"))
  $lnk.TargetPath = $bat
  $lnk.WorkingDirectory = $root
  $lnk.Description = "Starts the Blennix shop server"
  $lnk.Save()
  Ok "desktop shortcut: Start Blennix"
}

$chk = Join-Path $root "CHECK-BLENNIX.bat"
if (Test-Path $chk) {
  $lnk2 = $shell.CreateShortcut((Join-Path $desktop "Check Blennix.lnk"))
  $lnk2.TargetPath = $chk
  $lnk2.WorkingDirectory = $root
  $lnk2.Description = "Checks that everything is working"
  $lnk2.Save()
  Ok "desktop shortcut: Check Blennix"
}

Info "starting everything now..."
# The path is quoted because Start-Process passes these items through to the
# command line as they are - an unquoted path with a space in it would stop
# the shop server from ever starting.
Start-Process -FilePath "powershell" -ArgumentList @(
  "-NoExit", "-NoProfile", "-ExecutionPolicy", "Bypass",
  "-File", ('"' + (Join-Path $stack "start-local.ps1") + '"')
) | Out-Null

Info "waiting for the app to come up..."
Start-Sleep -Seconds 35

Write-Host ""
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $stack "test-local.ps1")

# ================================================================== FINISHED
$ipObj = Get-NetIPAddress -AddressFamily IPv4 | Where-Object {
  $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" -and
  $_.InterfaceAlias -notlike "*vEthernet*" -and $_.InterfaceAlias -notlike "*Docker*" -and
  $_.InterfaceAlias -notlike "*PANGP*"
} | Select-Object -First 1
$ip = $ipObj.IPAddress
# Printing "http://:8080" reads as a fault in the app rather than a network
# cable that is not plugged in.
if (-not $ip) { $ip = "this-computer" }

Write-Host ""
Write-Host "  ============================================================" -ForegroundColor Green
Write-Host "   INSTALLED" -ForegroundColor Green
Write-Host "  ============================================================" -ForegroundColor Green
Write-Host ""
Write-Host "   The address for every phone, tablet and till in the shop:" -ForegroundColor White
Write-Host ""
Write-Host "        http://${ip}:8080" -ForegroundColor Cyan
Write-Host ""
Write-Host "   Still to do by hand - see HANDOVER-AND-INSTALL.md:" -ForegroundColor Yellow
Write-Host "     1. Reserve this address in the router, so it never changes" -ForegroundColor Yellow
Write-Host "        (Part 3, Step 11 - you need the router's admin login)" -ForegroundColor Yellow
Write-Host "     2. Turn on automatic Windows sign-in (netplwiz)" -ForegroundColor Yellow
Write-Host "     3. Add the app to the home screen of every device" -ForegroundColor Yellow
Write-Host "        (Part 3, Step 13)" -ForegroundColor Yellow
Write-Host "     4. Test a real power cut before you leave" -ForegroundColor Yellow
Write-Host ""
Write-Host "   If anything above says FAIL, fix that first." -ForegroundColor Gray
Write-Host "   You can run INSTALL.ps1 again safely at any time." -ForegroundColor Gray
Write-Host ""
if (-not $Unattended) { Read-Host "   Press Enter to close" }

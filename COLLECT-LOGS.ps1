# ============================================================================
#  BLENNIX - COLLECT LOGS
# ============================================================================
#
#  Double-click COLLECT-LOGS.bat instead of running this directly.
#
#  It gathers everything needed to work out why an install or a shop server
#  is misbehaving, puts it in ONE file on the desktop, and tells you the name.
#  Send that one file.
#
#  IT DOES NOT COLLECT PASSWORDS OR KEYS. The settings files that hold them
#  are either left out altogether or have their values stripped out first -
#  see the Redact list below. What it gathers is written to the screen as it
#  goes, so nothing leaves the machine without being named.
# ============================================================================

param(
  [string]$ProjectRoot = $PSScriptRoot
)

$ErrorActionPreference = "Continue"
try { $Host.UI.RawUI.WindowTitle = "BLENNIX - COLLECT LOGS" } catch { }

function Say($m)  { Write-Host "   $m" -ForegroundColor Gray }
function Ok($m)   { Write-Host "   $m" -ForegroundColor Green }
function Warn($m) { Write-Host "   $m" -ForegroundColor Yellow }

Write-Host ""
Write-Host "  ============================================================" -ForegroundColor Cyan
Write-Host "   BLENNIX - COLLECTING INFORMATION FOR SUPPORT" -ForegroundColor Cyan
Write-Host "  ============================================================" -ForegroundColor Cyan
Write-Host ""
Say "This reads information only. It changes nothing."
Say "No passwords or keys are collected."
Write-Host ""

$stamp = Get-Date -Format "yyyy-MM-dd_HHmm"
$work  = Join-Path $env:TEMP ("blennix-logs-" + $stamp)
New-Item -ItemType Directory -Path $work -Force | Out-Null

$stack = Join-Path $ProjectRoot "demo-stack"

# Writes one text file into the bundle and says so on screen.
function Put($name, $text) {
  $p = Join-Path $work $name
  $enc = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($p, ($text | Out-String), $enc)
  Say ("collected: " + $name)
}

# Runs a command and captures whatever it says, including its errors, without
# letting a missing program stop the collection.
function Grab($name, $block) {
  $out = ""
  # Some of these blocks change folder to run docker compose. Push/Pop keeps
  # that from leaking into everything that comes after.
  Push-Location
  try { $out = (& $block 2>&1 | Out-String) } catch { $out = "FAILED: " + $_.Exception.Message }
  finally { Pop-Location }
  if (-not $out) { $out = "(no output)" }
  Put $name $out
}

# --------------------------------------------------------------- the basics
Put "00-summary.txt" @"
Blennix diagnostics
Collected      : $(Get-Date -Format "dd MMM yyyy HH:mm:ss")
Computer       : $env:COMPUTERNAME
Signed in as   : $env:USERNAME
Windows        : $((Get-CimInstance Win32_OperatingSystem).Caption)
Build          : $([System.Environment]::OSVersion.Version.Build)
PowerShell     : $($PSVersionTable.PSVersion)
64-bit Windows : $([Environment]::Is64BitOperatingSystem)
Project folder : $ProjectRoot
Memory (GB)    : $([math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1))
Free on C: (GB): $([math]::Round((Get-PSDrive C).Free / 1GB, 1))
"@

# ------------------------------------------------------------- the setup log
# SETUP and INSTALL each keep their own log, because a transcript can only
# record the window it was started in. Both matter, and the installer's is
# usually the one with the answer in it, so every log in the folder is taken.
$logDir = Join-Path $env:ProgramData "Blennix"
$found = @()
if (Test-Path $logDir) {
  $found = @(Get-ChildItem $logDir -Filter "*.txt" -File -ErrorAction SilentlyContinue)
}
if ($found.Count -gt 0) {
  foreach ($lg in $found) {
    Copy-Item $lg.FullName (Join-Path $work ("01-" + $lg.Name)) -Force
    $kb = [math]::Round($lg.Length / 1KB)
    Ok ("collected: 01-" + $lg.Name + " (" + $kb + " KB)")
  }
  Say "those are the logs from SETUP and from the installer - the important ones"
} else {
  Put "01-no-logs-found.txt" "No logs found in $logDir - SETUP may not have run yet, or could not write there."
  Warn "no logs found at all - that itself is worth knowing"
}

# ------------------------------------------------------------ what installed
Grab "02-node.txt"            { node -v; npm -v }
Grab "03-docker-version.txt"  { docker version }
Grab "04-docker-info.txt"     { docker info }
Grab "05-containers.txt"      { docker ps -a }
Grab "06-images.txt"          { docker images }

if (Test-Path (Join-Path $stack "docker-compose.yml")) {
  Grab "07-compose-ps.txt" {
    Set-Location $stack
    docker compose ps -a
  }
  # The container logs are usually where the real answer is.
  foreach ($svc in @("db", "auth", "rest", "realtime", "kong")) {
    Grab ("08-logs-" + $svc + ".txt") {
      Set-Location $stack
      docker compose logs --tail 200 $svc
    }
  }
}

# ------------------------------------------------------------- this machine
Grab "10-network.txt"     { ipconfig /all }
Grab "11-listening.txt"   { netstat -ano | Select-String ":8080|:8000|:15432|:54322" }
Grab "12-firewall.txt"    { Get-NetFirewallRule -DisplayName "Blennix*" | Select-Object DisplayName, Enabled, Direction, Action, Profile | Format-List }
Grab "13-tasks.txt"       { Get-ScheduledTask | Where-Object { $_.TaskName -like "*Blennix*" } | Select-Object TaskName, State | Format-List }
Grab "14-netprofile.txt"  { Get-NetConnectionProfile | Select-Object Name, InterfaceAlias, NetworkCategory, IPv4Connectivity | Format-List }
Grab "15-wsl.txt"         { wsl --status; wsl -l -v }

# ------------------------------------------------------- the project itself
$fileReport = @()
foreach ($f in @("package.json", "INSTALL.ps1", "SETUP.ps1", "SETUP.bat",
                 "demo-stack\docker-compose.yml", "demo-stack\schema.sql",
                 "demo-stack\grants.sql", "demo-stack\.env",
                 "demo-stack\.env.sync", "demo-stack\init\99-roles.sql",
                 "demo-stack\kong\kong.yml")) {
  $p = Join-Path $ProjectRoot $f
  if (Test-Path $p) {
    $fileReport += ("PRESENT  " + $f.PadRight(34) + [math]::Round((Get-Item $p).Length / 1KB, 1).ToString() + " KB")
  } else {
    $fileReport += ("MISSING  " + $f)
  }
}
$fileReport += ""
$fileReport += ("node_modules installed (app)    : " + (Test-Path (Join-Path $ProjectRoot "node_modules\vite")))
$fileReport += ("node_modules installed (worker) : " + (Test-Path (Join-Path $stack "node_modules\pg")))
Put "20-files.txt" $fileReport

# The cloud settings are useful to see - but never their secrets. Anything
# whose name suggests a password or a key has its value stripped here, and
# demo-stack\.env and init\99-roles.sql are not collected at all, because
# every value in them is a secret.
$syncPath = Join-Path $stack ".env.sync"
if (Test-Path $syncPath) {
  $redactKeys = @("CLOUD_PASSWORD", "LOCAL_PASSWORD", "CLOUD_ANON_KEY",
                  "CLOUD_SERVICE_ROLE_KEY", "SERVICE_ROLE_KEY", "ANON_KEY",
                  "JWT_SECRET", "POSTGRES_PASSWORD")
  $safe = foreach ($line in (Get-Content $syncPath)) {
    $t = $line.Trim()
    if ((-not $t) -or $t.StartsWith("#") -or (-not $t.Contains("="))) { $line; continue }
    $k = $t.Substring(0, $t.IndexOf("=")).Trim()
    $v = $t.Substring($t.IndexOf("=") + 1).Trim()
    $isSecret = $false
    foreach ($rk in $redactKeys) { if ($k -eq $rk) { $isSecret = $true } }
    if ($k -match "PASSWORD|SECRET|_KEY$|TOKEN") { $isSecret = $true }
    if ($isSecret) {
      if ($v) { ($k + "=(removed - was " + $v.Length + " characters)") } else { ($k + "=(EMPTY - this may be the problem)") }
    } else {
      $line
    }
  }
  Put "21-env-sync-redacted.txt" $safe
}

# ------------------------------------------------------------ health checks
$test = Join-Path $stack "test-local.ps1"
if (Test-Path $test) {
  Say "running the health checks (this takes a minute)..."
  Grab "30-health-check.txt" {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $test
  }
}

# ------------------------------------------------------- recent crash events
Grab "40-app-errors.txt" {
  Get-WinEvent -FilterHashtable @{ LogName = "Application"; Level = 1, 2; StartTime = (Get-Date).AddDays(-3) } -MaxEvents 40 |
    Select-Object TimeCreated, ProviderName, Id, Message | Format-List
}

# ===================================================================== ZIP IT
$desktop = [Environment]::GetFolderPath("Desktop")
$zip = Join-Path $desktop ("BLENNIX-DIAGNOSTICS-" + $stamp + ".zip")
if (Test-Path $zip) { Remove-Item $zip -Force -ErrorAction SilentlyContinue }

$made = $false
try {
  Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
  [System.IO.Compression.ZipFile]::CreateFromDirectory($work, $zip)
  $made = Test-Path $zip
} catch {
  try {
    Compress-Archive -Path (Join-Path $work "*") -DestinationPath $zip -ErrorAction Stop
    $made = Test-Path $zip
  } catch {
    Warn ("could not make the zip: " + $_.Exception.Message)
  }
}

Write-Host ""
if ($made) {
  $kb = [math]::Round((Get-Item $zip).Length / 1KB)
  Write-Host "  ============================================================" -ForegroundColor Green
  Write-Host "   READY - SEND THIS ONE FILE" -ForegroundColor Green
  Write-Host "  ============================================================" -ForegroundColor Green
  Write-Host ""
  Write-Host ("        " + (Split-Path $zip -Leaf)) -ForegroundColor Cyan
  Write-Host ""
  Say ("It is on the desktop, and it is " + $kb + " KB.")
  Say "It holds no passwords and no keys."
  Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
} else {
  Warn "The zip could not be created. Send this folder instead:"
  Write-Host ("        " + $work) -ForegroundColor Cyan
}
Write-Host ""
Read-Host "   Press Enter to close" | Out-Null

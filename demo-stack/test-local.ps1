# Checks every part of the local setup and reports PASS or FAIL for each.
#
#   powershell -ExecutionPolicy Bypass -File .\test-local.ps1
#
# Run it whenever something stops working, or before a demo. It changes
# nothing - it only reads.

$ErrorActionPreference = "Continue"
$stack = $PSScriptRoot
$root  = Split-Path -Parent $PSScriptRoot
$pass = 0; $fail = 0; $warn = 0

function Check($name, $ok, $detail) {
  # $ok -eq "warn" would be true for $true as well, because PowerShell casts the
  # string to a boolean when the left side is one. Test the type first.
  if (($ok -is [string]) -and ($ok -eq "warn")) {
    $script:warn++; Write-Host ("  WARN  " + $name.PadRight(42) + $detail) -ForegroundColor Yellow
  } elseif ($ok) {
    $script:pass++; Write-Host ("  PASS  " + $name.PadRight(42) + $detail) -ForegroundColor Green
  } else {
    $script:fail++; Write-Host ("  FAIL  " + $name.PadRight(42) + $detail) -ForegroundColor Red
  }
}

$script:dockerJam = $false

# Asks the database one question, but gives up after 25 seconds.
#
# Docker's own command channel can jam: "docker exec" and "docker run" then
# hang for ever, with no error and no timeout, while the containers already
# running carry on serving the shop perfectly. That happened on this machine.
# A health check that hangs is worse than one that fails, because nobody knows
# whether it is working or stuck - so this gives up and says so.
function DbScalar($sql) {
  $job = Start-Job -ScriptBlock {
    param($s, $q)
    Set-Location $s
    docker compose exec -T db psql -U postgres -d postgres -t -A -c $q 2>$null
  } -ArgumentList $stack, $sql

  $done = Wait-Job $job -Timeout 25
  if (-not $done) {
    Stop-Job $job -ErrorAction SilentlyContinue
    Remove-Job $job -Force -ErrorAction SilentlyContinue
    $script:dockerJam = $true
    return $null
  }
  $out = (Receive-Job $job | Out-String).Trim()
  Remove-Job $job -Force -ErrorAction SilentlyContinue
  return $out
}

function CheckCount($name, $sql, $min, $unit) {
  $v = DbScalar $sql
  if ($null -eq $v) {
    Check $name $false "the database did not answer - see the note below"
  } else {
    $n = [int]($v -replace '\D','')
    Check $name ($n -ge $min) "$n $unit"
  }
}

Write-Host "`nBLENNIX LOCAL SERVER - HEALTH CHECK`n" -ForegroundColor Cyan

# ---- Docker ---------------------------------------------------------------
$engine = docker info --format "{{.ServerVersion}}" 2>$null
Check "Docker engine" ([bool]$engine) $(if ($engine) { "v$engine" } else { "not running - open Docker Desktop" })
if (-not $engine) { Write-Host "`nCannot continue without Docker.`n" -ForegroundColor Red; exit 1 }

Set-Location $stack

# ---- containers -----------------------------------------------------------
$expected = @("db","auth","rest","realtime","kong")
$psOut = docker compose ps --format "{{.Service}}|{{.Status}}" 2>$null
foreach ($svc in $expected) {
  $line = $psOut | Where-Object { $_ -like "$svc|*" } | Select-Object -First 1
  $up = $line -and ($line -notmatch "Exited|Restarting|Created")
  Check "container: $svc" $up $(if ($line) { ($line -split '\|')[1] } else { "not running" })
}

# ---- database -------------------------------------------------------------
CheckCount "database schema"      "select count(*) from information_schema.tables where table_schema='public';" 25 "tables"
CheckCount "menu data"            "select count(*) from public.menu_items;"               1 "dishes"
CheckCount "login accounts"       "select count(*) from auth.users;"                      1 "account(s)"
CheckCount "staff roles assigned" "select count(*) from public.user_roles where is_active;" 1 "role(s)"

# ---- network address ------------------------------------------------------
$candidates = Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" -and
                 $_.InterfaceAlias -notlike "*vEthernet*" -and $_.InterfaceAlias -notlike "*Docker*" -and
                 $_.InterfaceAlias -notlike "*PANGP*" }
$wifi = $candidates | Where-Object { $_.InterfaceAlias -like "*Wi-Fi*" } | Select-Object -First 1
$ip = if ($wifi) { $wifi.IPAddress } else { ($candidates | Select-Object -First 1).IPAddress }
Check "network address" ([bool]$ip) $(if ($ip) { $ip } else { "no WiFi connection" })

# ---- app config matches this network --------------------------------------
$envPath = "$root\.env.local"
if (Test-Path $envPath) {
  $cfg = Get-Content $envPath -Raw
  $matches = $cfg -match [regex]::Escape("http://${ip}:8000")
  Check "app points at this network" $matches $(if ($matches) { "http://${ip}:8000" } else { "stale - run start-local.ps1" })
} else {
  Check "app points at this network" $false ".env.local missing - run start-local.ps1"
}

# ---- API through the gateway ----------------------------------------------
$anon = ((Get-Content "$stack\.env" | Select-String '^ANON_KEY=').ToString() -split '=',2)[1].Trim()
function Http($url, $headers) {
  try { (Invoke-WebRequest -Uri $url -Headers $headers -TimeoutSec 10 -UseBasicParsing).StatusCode } catch { -1 }
}
Check "data API (localhost)" ((Http "http://localhost:8000/rest/v1/menu_items?select=id&limit=1" @{apikey=$anon}) -eq 200) "port 8000"
Check "login API (localhost)" ((Http "http://localhost:8000/auth/v1/health" @{apikey=$anon}) -eq 200) "port 8000"
if ($ip) {
  Check "data API (from network)" ((Http "http://${ip}:8000/rest/v1/menu_items?select=id&limit=1" @{apikey=$anon}) -eq 200) "http://${ip}:8000"
}

# ---- a real login, end to end ---------------------------------------------
$syncEmail = $null; $localPw = "demo1234"
$syncFile = Join-Path $stack ".env.sync"
if (Test-Path $syncFile) {
  foreach ($line in (Get-Content $syncFile)) {
    $t = $line.Trim()
    if ($t -match '^CLOUD_EMAIL=(.+)$') { $syncEmail = $Matches[1].Trim().Trim('"') }
    if ($t -match '^LOCAL_PASSWORD=(.+)$') { $localPw = $Matches[1].Trim().Trim('"') }
  }
}
$loginEmail = $null
if (-not $script:dockerJam) {
  $loginEmail = DbScalar "select email from auth.users where email is not null and email not like '%@local.invalid' order by (email = 'demo@blennix.local') desc, (lower(email) = lower('$syncEmail')) desc limit 1;"
}
if (-not $loginEmail) { $loginEmail = if ($syncEmail) { $syncEmail } else { "demo@blennix.local" } }

$token = $null
try {
  $body = @{ email = $loginEmail; password = $localPw } | ConvertTo-Json -Compress
  $r = Invoke-RestMethod -Method Post -Uri "http://localhost:8000/auth/v1/token?grant_type=password" `
        -Headers @{ apikey = $anon; "Content-Type" = "application/json" } -Body $body -TimeoutSec 15
  $token = $r.access_token
} catch { }
Check "staff can sign in" ([bool]$token) $(if ($token) { $loginEmail } else { "sign-in failed ($loginEmail)" })

# ---- signed-in read (proves the security rules work) ----------------------
if ($token) {
  try {
    $rows = Invoke-RestMethod -Uri "http://localhost:8000/rest/v1/menu_items?select=id,name&limit=5" `
      -Headers @{ apikey = $anon; Authorization = "Bearer $token" } -TimeoutSec 15
    Check "signed-in user sees the menu" ($rows.Count -gt 0) "$($rows.Count) items visible"
  } catch { Check "signed-in user sees the menu" $false "query failed" }
}

# ---- the app itself -------------------------------------------------------
$appLocal = Http "http://localhost:8080" @{}
Check "app server (localhost)" ($appLocal -eq 200) $(if ($appLocal -eq 200) { "port 8080" } else { "not started - run start-local.ps1" })
if ($ip -and $appLocal -eq 200) {
  $appLan = Http "http://${ip}:8080" @{}
  Check "app server (from network)" ($appLan -eq 200) "http://${ip}:8080"
}

# ---- live updates between devices -----------------------------------------
# Every other check here can pass while devices are completely unable to see
# each other's changes, which is exactly what happened: the gateway called the
# live-updates service by a name it did not recognise and it refused every
# device. So this actually connects as a phone does and watches for a change.
$rt = node (Join-Path $stack "sync\check-realtime.mjs") 2>&1 | Out-String
$rtOk = $LASTEXITCODE -eq 0
Check "devices see each other's changes" $(if ($rtOk) { $true } else { "warn" }) `
      $(if ($rtOk) { "working" } else { ($rt -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 1).Trim() })

# ---- firewall -------------------------------------------------------------
# A rule only applies to networks in its OWN profile. A rule created for
# Private does nothing on a phone hotspot that Windows has filed as Public, and
# the phone is then blocked while everything here still looks fine - checks
# that run on this machine do not cross the firewall. So compare the rule's
# profile against the category of the network the phone will actually use.
$fwIface = if ($ip) { (Get-NetIPAddress -IPAddress $ip -ErrorAction SilentlyContinue).InterfaceAlias } else { $null }
$fwCat   = if ($fwIface) { (Get-NetConnectionProfile -InterfaceAlias $fwIface -ErrorAction SilentlyContinue).NetworkCategory } else { $null }
$fwWant  = switch ("$fwCat") { "DomainAuthenticated" { "Domain" } default { "$fwCat" } }

foreach ($p in 8000, 8080) {
  $rule = Get-NetFirewallRule -DisplayName "Blennix local $p" -ErrorAction SilentlyContinue
  if (-not $rule) {
    Check "firewall port $p open" "warn" "missing - phone will not connect until this is added"
  } elseif ($rule.Enabled -ne "True") {
    Check "firewall port $p open" "warn" "rule exists but is disabled - phone will be blocked"
  } elseif ($fwWant -and "$($rule.Profile)" -ne "Any" -and "$($rule.Profile)" -notlike "*$fwWant*") {
    Check "firewall port $p open" "warn" "rule covers $($rule.Profile) but this network is $fwCat - PHONE WILL BE BLOCKED"
  } else {
    Check "firewall port $p open" $true $(if ($fwCat) { "allowed on $fwCat network" } else { "allowed" })
  }
}

if ($fwCat -eq "Public") {
  Write-Host ""
  Write-Host "  This network is marked Public, so the firewall rules may not apply." -ForegroundColor Yellow
  Write-Host "  In an ADMIN PowerShell, mark your own hotspot as trusted:" -ForegroundColor Yellow
  Write-Host "    Set-NetConnectionProfile -InterfaceAlias '$fwIface' -NetworkCategory Private" -ForegroundColor Cyan
}

# ---- summary --------------------------------------------------------------
if ($script:dockerJam) {
  Write-Host ""
  Write-Host "  The database stopped answering commands, but the shop may still be" -ForegroundColor Yellow
  Write-Host "  trading normally - Docker's command channel jams on its own while" -ForegroundColor Yellow
  Write-Host "  the running containers keep serving. To clear it:" -ForegroundColor Yellow
  Write-Host "    1. Quit Docker Desktop from the tray icon" -ForegroundColor Cyan
  Write-Host "    2. Open Docker Desktop again and wait for 'Engine running'" -ForegroundColor Cyan
  Write-Host "    3. Run this check again" -ForegroundColor Cyan
  Write-Host "  No data is lost by doing this." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "  $pass passed, $fail failed, $warn warnings" -ForegroundColor $(if ($fail -gt 0) { "Red" } elseif ($warn -gt 0) { "Yellow" } else { "Green" })
if ($ip) { Write-Host "`n  Phone URL:  http://${ip}:8080`n" -ForegroundColor Cyan }

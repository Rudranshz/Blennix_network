# ============================================================================
#  BLENNIX SHOP SERVER - SETUP
# ============================================================================
#
#  This is the only file anyone needs to run. Double-click SETUP.bat, or:
#
#      powershell -ExecutionPolicy Bypass -File .\SETUP.ps1
#
#  It asks everything it needs at the start, then does the whole job without
#  being watched:
#
#     1. asks its questions, shows you the answers, waits for a yes
#     2. copies the project to C:\blennix for you
#     3. installs Node.js and Docker Desktop
#     4. restarts Windows if Docker needs it, and CARRIES ON BY ITSELF
#        afterwards - nobody has to run anything a second time
#     5. builds the local server and loads the restaurant's real menu
#     6. sets the staff password, the backup folder and how long backups keep
#     7. makes Docker start when this computer signs in
#     8. turns on automatic Windows sign-in, so a power cut cannot leave the
#        shop looking at a login screen with no till
#     9. optionally fixes this computer's address on the shop network
#    10. writes a wall card for the shop, and runs the health checks
#
#  SAFE TO RUN AGAIN at any time. Nothing is ever done twice.
#
#  Every answer can also be given on the command line, which skips that
#  question. Run with -Quiet to accept every default and ask nothing.
# ============================================================================

param(
  [string]$Dest,
  [string]$CloudUrl,
  [string]$CloudEmail,
  [string]$CloudPassword,
  [string]$StaffPassword,
  [string]$BranchName,
  [string]$BackupDir,
  [int]$KeepDays = 0,
  [string]$ShopLabel,
  [switch]$DemoData,
  [switch]$NoReboot,
  [switch]$Quiet,
  # Leaves this computer's own Windows settings alone: automatic sign-in,
  # Docker's start-with-Windows tick, and the network address. Use it where
  # someone else's IT department owns those, or on a machine you are only
  # borrowing. Everything to do with the shop server itself still happens.
  [switch]$SkipMachineSettings,
  [switch]$Resumed
)

$ErrorActionPreference = "Continue"
try { $Host.UI.RawUI.WindowTitle = "BLENNIX - SETUP" } catch { }

$TASK = "Blennix setup resume"

# ---------------------------------------------------------------- appearance
function Head($t) {
  Write-Host ""
  Write-Host "  ============================================================" -ForegroundColor Cyan
  Write-Host "   $t" -ForegroundColor Cyan
  Write-Host "  ============================================================" -ForegroundColor Cyan
}
function Say($m)  { Write-Host "   $m" -ForegroundColor Gray }
function Ok($m)   { Write-Host "   $m" -ForegroundColor Green }
function Warn($m) { Write-Host "   $m" -ForegroundColor Yellow }
function Bad($m)  { Write-Host "   $m" -ForegroundColor Red }

# Setup leaves a scheduled task behind on purpose, so the restart Docker needs
# costs nobody a phone call. It must be taken away again the moment setup is
# finished OR has given up: a task that quietly re-runs an installer at every
# single sign-in is not something to leave on a restaurant's till.
function DisarmResume {
  Unregister-ScheduledTask -TaskName $TASK -Confirm:$false -ErrorAction SilentlyContinue
}

function Stop-Setup($msg, $lines) {
  DisarmResume
  Write-Host ""
  Write-Host "  ============================================================" -ForegroundColor Red
  Write-Host "   STOPPED: $msg" -ForegroundColor Red
  Write-Host "  ============================================================" -ForegroundColor Red
  if ($lines) {
    Write-Host ""
    Warn "What to do:"
    foreach ($l in $lines) { Warn "  $l" }
  }
  Write-Host ""
  Say "Nothing is broken, and nothing is half-done in a way that matters."
  Say "Fix the above and run SETUP again - it carries on from here."
  Write-Host ""
  Write-Host "   TO GET HELP WITH THIS:" -ForegroundColor Cyan
  Write-Host "     Double-click  COLLECT-LOGS.bat  in this same folder." -ForegroundColor Cyan
  Write-Host "     It puts one file on the desktop. Send that file." -ForegroundColor Cyan
  Write-Host ""
  try { Stop-Transcript | Out-Null } catch { }
  if (-not $Quiet) { Read-Host "   Press Enter to close" | Out-Null }
  exit 1
}

# -------------------------------------------------------------------- asking
# Every one of these returns the default when the answer is empty, so holding
# down Enter is always a valid way through - and so an unattended run never
# sits waiting for a keyboard that is not there.
function Ask($prompt, $default) {
  if ($Quiet) { return $default }
  if ($default) { $a = Read-Host "   $prompt [$default]" }
  else          { $a = Read-Host "   $prompt" }
  if (-not $a) { return $default }
  $a = $a.Trim()
  if (-not $a) { return $default }
  return $a
}

function AskSecret($prompt) {
  if ($Quiet) { return "" }
  # Read-Host -AsSecureString reads the console directly rather than standard
  # input, so it waits for ever when the answers are piped in or come from a
  # file - which is exactly how you would install six shops in a row. When
  # input is redirected there is no console to hide the typing from anyway,
  # so fall back to an ordinary read instead of hanging.
  if ([Console]::IsInputRedirected) {
    $a = Read-Host "   $prompt"
    if (-not $a) { return "" }
    return $a.Trim()
  }
  $sec = Read-Host "   $prompt" -AsSecureString
  if (-not $sec -or $sec.Length -eq 0) { return "" }
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  $p = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b)
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b)
  return $p
}

function AskYesNo($prompt, $defaultYes) {
  if ($Quiet) { return [bool]$defaultYes }
  $hint = "y/N"
  if ($defaultYes) { $hint = "Y/n" }
  $tries = 0
  while ($true) {
    $tries++
    if ($tries -gt 5) { return [bool]$defaultYes }
    $a = Read-Host "   $prompt ($hint)"
    if (-not $a) { return [bool]$defaultYes }
    $a = $a.Trim().ToLower()
    if (-not $a) { return [bool]$defaultYes }
    if ($a -eq "y" -or $a -eq "yes") { return $true }
    if ($a -eq "n" -or $a -eq "no")  { return $false }
    Warn "Please type y or n."
  }
}

# Wraps a value in double quotes for Start-Process -ArgumentList, which passes
# the items through to the command line untouched. Without this, any path or
# name containing a space is split into two arguments.
function Q($s) { return ('"' + $s + '"') }

# The wall card is HTML, and a staff password is free text. A password holding
# & or < would otherwise come out wrong on the printed card - or swallow the
# rest of the page - and the shop would be reading the wrong password off the
# wall with no way to tell.
function HtmlSafe($s) {
  if ($null -eq $s) { return "" }
  $t = [string]$s
  $t = $t.Replace("&", "&amp;")
  $t = $t.Replace("<", "&lt;")
  $t = $t.Replace(">", "&gt;")
  $t = $t.Replace('"', "&quot;")
  return $t
}

function IsIPv4($s) {
  if (-not $s) { return $false }
  if ("$s".Split(".").Count -ne 4) { return $false }
  $o = $null
  return [System.Net.IPAddress]::TryParse($s, [ref]$o)
}

# ------------------------------------------------------------------ settings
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

# A byte-order mark on the first line of a settings file makes the first
# setting unreadable, which is a very confusing failure to chase.
function WriteTextNoBom($path, $text) {
  $enc = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($path, $text, $enc)
}

# Keeps every comment and blank line where it was - a settings file someone has
# to read in a year is worth more than one that is merely correct.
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

# ============================================================== ADMIN RIGHTS
$me = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Say "Administrator rights are needed. Approve the Windows prompt..."
  $a = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"")
  if ($Dest)           { $a += @("-Dest", "`"$Dest`"") }
  if ($CloudUrl)       { $a += @("-CloudUrl", "`"$CloudUrl`"") }
  if ($CloudEmail)     { $a += @("-CloudEmail", "`"$CloudEmail`"") }
  if ($CloudPassword)  { $a += @("-CloudPassword", "`"$CloudPassword`"") }
  if ($StaffPassword)  { $a += @("-StaffPassword", "`"$StaffPassword`"") }
  if ($BranchName)     { $a += @("-BranchName", "`"$BranchName`"") }
  if ($BackupDir)      { $a += @("-BackupDir", "`"$BackupDir`"") }
  if ($KeepDays -gt 0) { $a += @("-KeepDays", "$KeepDays") }
  if ($ShopLabel)      { $a += @("-ShopLabel", "`"$ShopLabel`"") }
  if ($DemoData)       { $a += "-DemoData" }
  if ($NoReboot)       { $a += "-NoReboot" }
  if ($Quiet)          { $a += "-Quiet" }
  if ($SkipMachineSettings) { $a += "-SkipMachineSettings" }
  if ($Resumed)        { $a += "-Resumed" }
  try { Start-Process -FilePath "powershell" -Verb RunAs -ArgumentList $a; exit 0 }
  catch {
    Stop-Setup "Could not get Administrator rights." @(
      "Right-click SETUP.bat and choose 'Run as administrator'."
    )
  }
}

# ================================================================ THE LOG
# Everything printed from here on is also written to a file, so that when
# something does go wrong there is one thing to send back rather than a
# description of what somebody thought they saw. It lives outside the project
# folder on purpose: it has to survive the restart, and it has to still be
# readable if the install folder itself turned out to be the problem.
$LOGDIR = Join-Path $env:ProgramData "Blennix"
$LOGFILE = Join-Path $LOGDIR "setup-log.txt"
try {
  if (-not (Test-Path $LOGDIR)) { New-Item -ItemType Directory -Path $LOGDIR -Force | Out-Null }
  Start-Transcript -Path $LOGFILE -Append -ErrorAction Stop | Out-Null
  $script:logging = $true
} catch {
  $script:logging = $false
}

Head "BLENNIX SHOP SERVER - SETUP"
Write-Host ""
Say ("Run started " + (Get-Date -Format "dd MMM yyyy HH:mm:ss") +
     "  on " + $env:COMPUTERNAME + "  as " + $env:USERNAME)
Say ("Windows " + (Get-CimInstance Win32_OperatingSystem).Caption +
     "  build " + [System.Environment]::OSVersion.Version.Build +
     "  PowerShell " + $PSVersionTable.PSVersion)
if ($script:logging) {
  Say ("Saved as it goes to: " + $LOGDIR)
  Say "  setup-log.txt    - this part"
  Say "  install-log.txt  - the fourteen install steps, written by the installer"
} else {
  Warn "Could not open a log file - keep this window open if anything fails"
}

$src = $PSScriptRoot
if (-not (Test-Path (Join-Path $src "INSTALL.ps1"))) {
  Stop-Setup "SETUP.ps1 is not sitting with the rest of the project." @(
    "SETUP.bat, SETUP.ps1, INSTALL.ps1 and the demo-stack folder must all be",
    "in the SAME folder. Extract the whole zip and run SETUP.bat from inside",
    "the extracted folder - not from inside the zip itself."
  )
}

# The kit's own folder must be the thing that gets copied. If someone extracts
# the zip's CONTENTS straight into Downloads instead of extracting the folder,
# this script would sit in Downloads - and copying "the folder this script is
# in" would then drag everything else in Downloads along with it. Refusing is
# the only safe answer, because there is no way to tell which neighbouring
# files were meant to come.
$srcLeaf = Split-Path $src -Leaf
$looksWrong = @("Downloads", "Desktop", "Documents", "OneDrive", "Users", "Temp", "Windows", "Program Files")
# An empty leaf means a drive root such as E:\ - which is what you get when a
# kit is unzipped straight onto a USB stick. Split-Path -Qualifier is not used
# to detect that, because it throws on a network path like \\server\share.
if (($looksWrong -contains $srcLeaf) -or (-not $srcLeaf) -or ($srcLeaf -match "^[A-Za-z]:\\?$")) {
  Stop-Setup "These files are loose in '$srcLeaf' instead of in their own folder." @(
    "It looks like the zip's contents were extracted straight into this",
    "folder. Setup needs the project to be in a folder of its own.",
    "",
    "Make a new folder, put every one of these files inside it, and run",
    "SETUP.bat from in there. Or extract the zip again and choose",
    "'Extract All' rather than dragging the files out of it."
  )
}

$winAuto  = $null
$wantAuto = $false
$winPwEnc = ""
$lockIp   = ""

# ================================================================ THE INTERVIEW
# Everything is asked here, once, before the long quiet part begins. Being
# asked a question 25 minutes in - when whoever started it has wandered off -
# is how an install ends up abandoned half-done.

if (-not $Resumed) {

  if (-not $Dest) { $Dest = "C:\blennix" }

  # Defaults come from whatever the kit already carries.
  $srcSync = ReadSettings (Join-Path $src "demo-stack\.env.sync")
  if (-not $srcSync.Count) { $srcSync = ReadSettings (Join-Path $src "demo-stack\.env.sync.example") }

  Write-Host ""
  Say "A few questions first, then this runs on its own for 20-40 minutes."
  Say "Press Enter to accept anything shown in [brackets]."
  if ($Quiet) { Warn "-Quiet given: every default is accepted and nothing is asked." }

  # ----------------------------------------------------------------- 1. where
  Head "1. Where to install"
  Write-Host ""
  Say "Windows file-syncing - OneDrive, Documents, Desktop - and a database in"
  Say "containers corrupt each other. It is the commonest way one of these"
  Say "installs quietly goes wrong weeks later, so the files go somewhere safe."
  Write-Host ""
  $Dest = Ask "Install folder" $Dest
  if ($Dest -match '^(y|yes|n|no)$' -or (-not [System.IO.Path]::IsPathRooted($Dest))) {
    Warn "'$Dest' is not a full folder path (like C:\blennix). Using C:\blennix instead."
    $Dest = "C:\blennix"
  }
  if ($Dest -like "*OneDrive*" -or $Dest -like "*\Documents*" -or $Dest -like "*\Desktop*") {
    Warn "That is a folder Windows syncs. Using C:\blennix instead."
    $Dest = "C:\blennix"
  }
  # Always the same folder name, whatever the kit folder happens to be called
  # once it has been extracted, renamed or copied. Every document, shortcut and
  # support note says C:\blennix\dinesmart-hub-main, and a box whose real path
  # does not match what the paperwork says costs an hour on the phone later.
  $proj = Join-Path $Dest "dinesmart-hub-main"
  Ok "will install to: $proj"

  # ------------------------------------------------------------- 2. the cloud
  if ($DemoData) {
    Head "2. The cloud login"
    Write-Host ""
    Warn "-DemoData given: the built-in demo menu is used, no cloud login is"
    Warn "needed, and orders will NOT be sent to the cloud on this machine."
  } else {
    Head "2. The cloud login for this shop server"
    Write-Host ""
    Say "This shop server signs in to the cloud with its OWN account, not a"
    Say "person's. If it shared the owner's login, the day the owner changed"
    Say "their password every shop would stop syncing at once."
    Write-Host ""

    if (-not $CloudUrl) { $CloudUrl = $srcSync["CLOUD_SUPABASE_URL"] }
    if ($CloudUrl -like "*your-project-id*") { $CloudUrl = "" }
    $CloudUrl = Ask "Cloud address" $CloudUrl
    if (-not $CloudUrl) {
      Stop-Setup "A cloud address is needed." @(
        "It is on your handover sheet and looks like https://xxxx.supabase.co",
        "Or install with the demo menu instead:  SETUP.ps1 -DemoData"
      )
    }

    if (-not $CloudEmail) { $CloudEmail = $srcSync["CLOUD_EMAIL"] }
    $CloudEmail = Ask "Cloud email for this shop server" $CloudEmail
    if (-not $CloudEmail) {
      Stop-Setup "A cloud email is needed." @(
        "Run SETUP again with the shop server's email to hand.",
        "Or install with the demo menu instead:  SETUP.ps1 -DemoData"
      )
    }

    if (-not $CloudPassword) { $CloudPassword = $srcSync["CLOUD_PASSWORD"] }
    if ($CloudPassword) {
      Ok "its password is already in the kit"
    } else {
      Write-Host ""
      Say "Nothing appears on screen as you type. That is deliberate."
      $CloudPassword = AskSecret "Its password"
      if (-not $CloudPassword) {
        Stop-Setup "A cloud password is needed." @(
          "Run SETUP again with the password to hand.",
          "Or install with the demo menu instead:  SETUP.ps1 -DemoData"
        )
      }
    }
  }

  # -------------------------------------------------------- 3. staff password
  Head "3. The password the shop's staff will use"
  Write-Host ""
  Say "This is what staff type on the tills and phones. It is not a cloud"
  Say "password, and every device in the shop shares it."
  Write-Host ""
  if (-not $StaffPassword) {
    $cur = $srcSync["LOCAL_PASSWORD"]
    if (-not $cur) { $cur = "demo1234" }
    Warn "The kit ships with '$cur'. Change it before the shop opens."
    $StaffPassword = Ask "Staff password" $cur
  }
  if ($StaffPassword.Length -lt 6) {
    Warn "That is under 6 characters. It will work, but it is weak."
  }
  Ok "staff password set"

  # --------------------------------------------------------------- 4. the shop
  if (-not $DemoData) {
    Head "4. Which restaurant is this computer for"
    Write-Host ""
    Say "This is the one setting that stops this box writing into another"
    Say "restaurant's orders. Type the name as it appears in the app."
    Say "Leave it blank to be shown a numbered list once the menu is loaded."
    Write-Host ""
    $BranchName = Ask "Which shop is this" $BranchName
    if ($BranchName) { Ok "shop: $BranchName" } else { Say "you will be asked later, from a list" }
  }

  # ----------------------------------------------------------- 5. the backups
  Head "5. The nightly backup"
  Write-Host ""
  Say "A backup is taken every night at 4am, and one right now to prove it"
  Say "works. Old ones are deleted automatically."
  Write-Host ""
  if (-not $BackupDir) { $BackupDir = "C:\blennix-backups" }
  $BackupDir = Ask "Keep backups in" $BackupDir
  if ($KeepDays -le 0) {
    $d = Ask "Keep them for how many days" "30"
    $n = 0
    if ([int]::TryParse($d, [ref]$n) -and $n -ge 1) { $KeepDays = $n }
    else {
      Warn "'$d' is not a number of days - using 30."
      $KeepDays = 30
    }
  }
  Ok "backups: $BackupDir, kept $KeepDays days"

  # ----------------------------------------------------- 6. automatic sign-in
  Head "6. Starting up again after a power cut"
  Write-Host ""
  Say "When the power comes back, this computer reaches the Windows sign-in"
  Say "screen and stops there. The shop server never starts, and nobody in"
  Say "the kitchen can do anything about it."
  Write-Host ""
  Warn "The trade-off: this computer's Windows password is stored on the"
  Warn "computer, and anyone who sits at it is signed in already. For a till"
  Warn "in a back office that is the right call. Do not do this on a laptop"
  Warn "that leaves the shop."
  Write-Host ""

  try { $winAuto = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" -ErrorAction Stop).AutoAdminLogon } catch { }

  if ($SkipMachineSettings) {
    Warn "-SkipMachineSettings given: this is left for whoever owns the machine."
  } elseif ("$winAuto" -eq "1") {
    Ok "already on - nothing to do"
  } else {
    $wantAuto = AskYesNo "Turn on automatic Windows sign-in?" $true
    if ($wantAuto) {
      Say "Signing in as: $env:USERNAME"
      $pw = AskSecret "This computer's Windows password for $env:USERNAME"
      if ($pw) {
        # Held encrypted, because setup has to survive a restart and a plain
        # password sitting in a file on a shop counter is not acceptable.
        # DPAPI ties this to this user on this machine, and the file is
        # deleted the moment it has been used.
        $sec = ConvertTo-SecureString $pw -AsPlainText -Force
        $winPwEnc = ConvertFrom-SecureString $sec
        $pw = $null
        Ok "will be turned on at the end"
      } else {
        Warn "No password given - skipping automatic sign-in."
        $wantAuto = $false
      }
    } else {
      Warn "Skipped. The shop will NOT come back on its own after a power cut."
    }
  }

  # -------------------------------------------------------- 7. the IP address
  Head "7. This computer's address on the shop network"
  Write-Host ""
  $netCfg = Get-NetIPConfiguration | Where-Object {
    $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq "Up"
  } | Select-Object -First 1

  if ($SkipMachineSettings) {
    Warn "-SkipMachineSettings given: the address is left exactly as it is."
  } elseif (-not $netCfg) {
    Warn "No live network connection found, so this cannot be set up now."
    Say  "Plug in the network cable or join the WiFi and run SETUP again."
  } else {
    $curIp  = ($netCfg.IPv4Address | Select-Object -First 1).IPAddress
    $isDhcp = (Get-NetIPInterface -InterfaceAlias $netCfg.InterfaceAlias -AddressFamily IPv4).Dhcp
    Say "Adapter : $($netCfg.InterfaceAlias)"
    Say "Address : $curIp"
    Say "Assigned: $isDhcp"
    Write-Host ""
    if ("$isDhcp" -eq "Disabled") {
      Ok "this address is already fixed - nothing to do"
    } else {
      Say "Every phone and till is told this exact address. If the router"
      Say "hands out a different one next month, every device stops working."
      Write-Host ""
      Warn "The better fix is a reservation in the ROUTER, which needs the"
      Warn "router's admin password. Fixing it here instead works, but if the"
      Warn "router later gives this same address to a phone, both break. Only"
      Warn "do this if you cannot get into the router."
      Write-Host ""
      if (AskYesNo "Fix this computer's address at $curIp ?" $false) {
        $lockIp = Ask "Address to fix it at" $curIp
        if (-not (IsIPv4 $lockIp)) {
          Warn "'$lockIp' is not an address like 192.168.1.50 - skipping."
          $lockIp = ""
        }
      }
    }
  }

  # ------------------------------------------------------------- 8. the card
  Head "8. The card for the shop wall"
  Write-Host ""
  Say "Setup writes a page you can print and tape up next to the box, with"
  Say "the address staff need and what to do if something looks wrong."
  Write-Host ""
  if (-not $ShopLabel) {
    $d = $BranchName
    if (-not $d) { $d = "The restaurant" }
    $ShopLabel = Ask "Restaurant name, as it should appear on the card" $d
  }
  Ok "card will be made for: $ShopLabel"

  # ---------------------------------------------------------------- CONFIRM
  Head "Before it starts - is this right?"
  Write-Host ""
  Write-Host "     Install to        : $proj" -ForegroundColor White
  if ($DemoData) {
    Write-Host "     Menu              : the built-in demo menu" -ForegroundColor White
  } else {
    Write-Host "     Cloud address     : $CloudUrl" -ForegroundColor White
    Write-Host "     Cloud email       : $CloudEmail" -ForegroundColor White
    Write-Host "     Cloud password    : (given)" -ForegroundColor White
    if ($BranchName) {
      Write-Host "     Restaurant        : $BranchName" -ForegroundColor White
    } else {
      Write-Host "     Restaurant        : you will pick from a list later" -ForegroundColor Yellow
    }
  }
  Write-Host "     Staff password    : $StaffPassword" -ForegroundColor White
  Write-Host "     Backups           : $BackupDir, kept $KeepDays days" -ForegroundColor White
  if ($wantAuto) {
    Write-Host "     Auto sign-in      : yes" -ForegroundColor White
  } elseif ("$winAuto" -eq "1") {
    Write-Host "     Auto sign-in      : already on" -ForegroundColor White
  } else {
    Write-Host "     Auto sign-in      : NO - will not restart on its own" -ForegroundColor Yellow
  }
  if ($lockIp) {
    Write-Host "     Fix address at    : $lockIp" -ForegroundColor White
  } else {
    Write-Host "     Fix address       : no" -ForegroundColor White
  }
  Write-Host "     Wall card for     : $ShopLabel" -ForegroundColor White
  Write-Host ""

  if (-not (AskYesNo "Start the install?" $true)) {
    Write-Host ""
    Say "Nothing has been changed. Run SETUP again when you are ready."
    Write-Host ""
    if (-not $Quiet) { Read-Host "   Press Enter to close" | Out-Null }
    exit 0
  }

  # =================================================== COPY THE FILES ACROSS
  Head "STAGE 1 of 4   Putting the files in the right place"
  Write-Host ""

  $srcFull  = [System.IO.Path]::GetFullPath($src)
  $projFull = [System.IO.Path]::GetFullPath($proj)

  if ($srcFull -eq $projFull) {
    Ok "already in the right place: $proj"
  } else {
    Say "from: $srcFull"
    Say "to:   $projFull"
    if (-not (Test-Path $Dest)) { New-Item -ItemType Directory -Path $Dest -Force | Out-Null }
    robocopy $srcFull $projFull /E /NFL /NDL /NJH /NP /R:1 /W:1 `
      /XD "node_modules" "dist" ".git" ".lovable" "test-results" "playwright-report" `
      /XF "*.log" | Out-Null
    if ($LASTEXITCODE -ge 8) {
      Stop-Setup "The files could not be copied to $projFull" @(
        "Check there is at least 5 GB free on the C: drive.",
        "If this ran from a USB stick, leave the stick plugged in."
      )
    }
    if (-not (Test-Path (Join-Path $proj "INSTALL.ps1"))) {
      Stop-Setup "The copy finished but the files are not there." @(
        "Copy the folder to $Dest by hand, then run SETUP.bat from inside it."
      )
    }
    Ok "copied"
  }

  $stack    = Join-Path $proj "demo-stack"
  $syncPath = Join-Path $stack ".env.sync"

  if (-not (Test-Path $syncPath)) {
    $ex = Join-Path $stack ".env.sync.example"
    if (Test-Path $ex) { Copy-Item $ex $syncPath }
    else { Stop-Setup "demo-stack\.env.sync is missing." @("Copy it across from the kit by hand.") }
  }

  if (-not $DemoData) {
    SetSetting $syncPath "CLOUD_SUPABASE_URL" $CloudUrl
    SetSetting $syncPath "CLOUD_EMAIL"        $CloudEmail
    SetSetting $syncPath "CLOUD_PASSWORD"     $CloudPassword
  }
  SetSetting $syncPath "LOCAL_PASSWORD" $StaffPassword
  Ok "settings written to demo-stack\.env.sync"
  Say "that file holds this shop's passwords and never leaves this machine"

  # Remember the answers across the restart.
  $stateLines = @(
    "DEST=$Dest",
    "BRANCH_NAME=$BranchName",
    "BACKUP_DIR=$BackupDir",
    "KEEP_DAYS=$KeepDays",
    "SHOP_LABEL=$ShopLabel",
    "STAFF_PASSWORD=$StaffPassword",
    "LOCK_IP=$lockIp",
    "WANT_AUTO=$wantAuto",
    "WIN_PW_ENC=$winPwEnc"
  )
  WriteTextNoBom (Join-Path $proj ".setup-state") (($stateLines -join "`r`n") + "`r`n")

} else {
  # ----------------------------------------------- picking up after a restart
  $proj  = $src
  $stack = Join-Path $proj "demo-stack"
  $st    = ReadSettings (Join-Path $proj ".setup-state")
  $Dest          = $st["DEST"]
  $BranchName    = $st["BRANCH_NAME"]
  $BackupDir     = $st["BACKUP_DIR"]
  $ShopLabel     = $st["SHOP_LABEL"]
  $StaffPassword = $st["STAFF_PASSWORD"]
  $lockIp        = $st["LOCK_IP"]
  $wantAuto      = ($st["WANT_AUTO"] -eq "True")
  $winPwEnc      = $st["WIN_PW_ENC"]
  $KeepDays = 30
  $n = 0
  if ([int]::TryParse($st["KEEP_DAYS"], [ref]$n) -and $n -ge 1) { $KeepDays = $n }
  if (-not $BackupDir) { $BackupDir = "C:\blennix-backups" }
  if (-not $Dest)      { $Dest = "C:\blennix" }
  if (-not $ShopLabel) { $ShopLabel = "The restaurant" }

  Write-Host ""
  Ok "Carrying on after the restart. Nobody needs to type anything."
  Say "Every answer you gave earlier was remembered."
}

$state = Join-Path $proj ".setup-state"

# ========================================================= ARM THE AUTO-RESUME
function ArmResume {
  $taskArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $proj 'SETUP.ps1')`" -Resumed"
  if ($DemoData) { $taskArgs += " -DemoData" }
  if ($NoReboot) { $taskArgs += " -NoReboot" }
  $action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $taskArgs
  $trigger = New-ScheduledTaskTrigger -AtLogOn -RandomDelay (New-TimeSpan -Seconds 30)
  $set     = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries
  Unregister-ScheduledTask -TaskName $TASK -Confirm:$false -ErrorAction SilentlyContinue
  Register-ScheduledTask -TaskName $TASK -Action $action -Trigger $trigger -Settings $set `
    -RunLevel Highest -Description "Finishes the Blennix setup after a restart" | Out-Null
}
ArmResume

# After its very first start Docker Desktop shows an "Accept" dialog, and the
# engine stays down until a human clicks it. Waiting here, with the reason on
# screen, is kinder than the installer reporting a dead engine.
function WaitForDocker($minutes) {
  if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { return $false }
  if (docker info --format "{{.ServerVersion}}" 2>$null) { return $true }
  $exe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
  if (Test-Path $exe) { Start-Process $exe }
  Write-Host ""
  Say "Waiting for Docker Desktop to start."
  Warn "If a Docker window asks you to ACCEPT its terms, or offers to sign in,"
  Warn "click Accept (and 'Continue without signing in'). Then leave it alone -"
  Warn "this carries on by itself."
  Write-Host ""
  $tries = [int](($minutes * 60) / 6)
  foreach ($i in 1..$tries) {
    Start-Sleep -Seconds 6
    if (docker info --format "{{.ServerVersion}}" 2>$null) { Ok "Docker is running"; return $true }
    if ($i % 10 -eq 0) { Say "still waiting ($([int]($i * 6 / 60)) min)..." }
  }
  return $false
}

# ================================================================ THE INSTALL
Head "STAGE 2 of 4   Installing everything"
Write-Host ""
Say "From here on it needs no help. Downloads are large and quiet -"
Say "long gaps with nothing on screen are normal."

if ($Resumed) { WaitForDocker 10 | Out-Null }

$installer = Join-Path $proj "INSTALL.ps1"
$attempt   = 0

while ($true) {
  $attempt++
  if ($attempt -gt 4) {
    Stop-Setup "The installer has been round four times without finishing." @(
      "Run it on its own so you can read everything it says:",
      "  powershell -ExecutionPolicy Bypass -File `"$installer`""
    )
  }

  # Start-Process does NOT quote the items of -ArgumentList for you. Anything
  # holding a space arrives as two arguments, so a shop called "Andheri West",
  # or a folder like "C:\blennix kit", would silently break the install - the
  # shop name would arrive as "Andheri" and the branch would never match.
  # Everything that could contain a space is quoted here by hand.
  $iArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass",
             "-File", (Q $installer), "-Unattended",
             "-BackupDir", (Q $BackupDir), "-KeepDays", "$KeepDays")
  if ($DemoData)   { $iArgs += "-DemoData" }
  if ($BranchName) { $iArgs += @("-BranchName", (Q $BranchName)) }

  $p = Start-Process -FilePath "powershell" -ArgumentList $iArgs -Wait -PassThru -NoNewWindow
  $code = $p.ExitCode

  # A process that could not be started, or whose code could not be read, must
  # not be mistaken for a clean finish.
  if ($null -eq $code) {
    Stop-Setup "The installer could not be started." @(
      "Run it on its own so you can read what it says:",
      "  powershell -ExecutionPolicy Bypass -File `"$installer`""
    )
  }

  if ($code -eq 0) { break }

  if ($code -eq 11) {
    Write-Host ""
    Ok "Node.js installed. Continuing in a moment..."
    Start-Sleep -Seconds 3
    continue
  }

  if ($code -eq 10) {
    Head "A RESTART IS NEEDED"
    Write-Host ""
    Say "Docker Desktop is installed. Windows has to restart before it works."
    Ok  "Setup will continue BY ITSELF after the restart."
    Ok  "Nobody has to run anything again, and nothing will be asked again."
    Write-Host ""
    if ($NoReboot) {
      Warn "-NoReboot given, so nothing was restarted."
      Say  "Restart this computer when convenient; setup resumes at sign-in."
      exit 0
    }
    if (-not (AskYesNo "Restart now?" $true)) {
      Write-Host ""
      Say "Nothing restarted. Restart when you are ready - setup picks up"
      Say "again on its own when this computer signs back in."
      Write-Host ""
      if (-not $Quiet) { Read-Host "   Press Enter to close" | Out-Null }
      exit 0
    }
    Say "Restarting in 10 seconds..."
    Start-Sleep -Seconds 10
    Restart-Computer -Force
    exit 0
  }

  if ($code -eq 14) {
    Stop-Setup "Setup needs you to say which shop this computer is for." @(
      "Run SETUP.bat again and answer that question, or say it up front:",
      "  SETUP.ps1 -BranchName `"Andheri`"",
      "Everything else is already done, so this will be quick."
    )
  }

  if ($code -eq 13) {
    Stop-Setup "The cloud login is not filled in." @(
      "Open $(Join-Path $stack '.env.sync') and fill in CLOUD_EMAIL and",
      "CLOUD_PASSWORD, then run SETUP again.",
      "Or install with the demo menu instead:  SETUP.ps1 -DemoData"
    )
  }

  if ($code -eq 12) {
    Stop-Setup "The project is in a folder that Windows keeps syncing." @(
      "Move it to $Dest and run SETUP.bat from there."
    )
  }

  Stop-Setup "The installer stopped (code $code)." @(
    "Scroll up - it printed the reason and what to do about it.",
    "When it is fixed, run SETUP again. Nothing is done twice."
  )
}

# ======================================================= THE FINISHING TOUCHES
Head "STAGE 3 of 4   The last few settings"

# ------------------------------------------------ Docker starts with Windows
# Without this the containers never come back after a power cut, and the
# start-on-boot task has nothing to talk to.
#
# This deliberately does NOT edit Docker's own settings file. Reading that
# JSON and writing it back risks changing settings nobody asked about, and
# Windows PowerShell writes a byte-order mark that can leave Docker unable to
# read its own configuration. A shortcut in the all-users Startup folder
# starts Docker Desktop at sign-in just as well, works whatever that file
# happens to be called in this version of Docker, and cannot corrupt anything.
$dockerAuto = $false
$dockerExe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
if ((Test-Path $dockerExe) -and (-not $SkipMachineSettings)) {
  try {
    $lnkPath = Join-Path ([Environment]::GetFolderPath("CommonStartup")) "Docker Desktop.lnk"
    if (-not (Test-Path $lnkPath)) {
      $sh = New-Object -ComObject WScript.Shell
      $lnk = $sh.CreateShortcut($lnkPath)
      $lnk.TargetPath  = $dockerExe
      $lnk.Description = "Starts Docker Desktop, which the shop server runs inside"
      $lnk.Save()
    }
    $dockerAuto = $true
  } catch { }
}
if ($SkipMachineSettings) { Warn "Docker's start-with-Windows tick was left alone (-SkipMachineSettings)" }
elseif ($dockerAuto) { Ok "Docker starts when this computer signs in" }
else { Warn "could not set Docker to start on its own - tick it in Docker Desktop, Settings, General" }

# ---------------------------------------------------------- automatic sign-in
$winAutoNow = $null
try { $winAutoNow = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" -ErrorAction Stop).AutoAdminLogon } catch { }

if ($SkipMachineSettings) {
  Warn "automatic sign-in was left alone (-SkipMachineSettings)"
} elseif ("$winAutoNow" -eq "1") {
  Ok "Windows already signs in by itself"
} elseif ($wantAuto -and $winPwEnc) {
  try {
    $sec = ConvertTo-SecureString $winPwEnc -ErrorAction Stop
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    $pw = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b)
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b)
    $k = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
    Set-ItemProperty $k "AutoAdminLogon"  "1"
    Set-ItemProperty $k "DefaultUserName" $env:USERNAME
    Set-ItemProperty $k "DefaultPassword" $pw
    if ($env:USERDOMAIN) { Set-ItemProperty $k "DefaultDomainName" $env:USERDOMAIN }
    Remove-ItemProperty $k "AutoLogonCount" -ErrorAction SilentlyContinue
    $pw = $null
    Ok "automatic Windows sign-in is on"
  } catch {
    Warn "could not turn on automatic sign-in: $($_.Exception.Message)"
    Warn "do it by hand: Win+R, netplwiz, untick the password box"
  }
} else {
  Warn "automatic sign-in is off - this shop will NOT come back on its own"
  Say  "after a power cut. To fix: Win+R, netplwiz, untick the password box."
}

# ---------------------------------------------------------------- the address
if ($SkipMachineSettings) {
  Say "this computer's address was left alone (-SkipMachineSettings)"
} elseif ($lockIp) {
  $cfg = Get-NetIPConfiguration | Where-Object {
    $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq "Up"
  } | Select-Object -First 1

  if (-not $cfg) {
    Warn "no live network connection - the address was left as it is"
  } else {
    $alias  = $cfg.InterfaceAlias
    $prefix = ($cfg.IPv4Address | Select-Object -First 1).PrefixLength
    $gw     = $cfg.IPv4DefaultGateway.NextHop
    $dns    = @(($cfg.DNSServer | Where-Object { $_.AddressFamily -eq 2 }).ServerAddresses)

    Say "fixing $alias at $lockIp ..."
    $worked = $false
    try {
      Remove-NetIPAddress -InterfaceAlias $alias -AddressFamily IPv4 -Confirm:$false -ErrorAction SilentlyContinue
      Remove-NetRoute -InterfaceAlias $alias -DestinationPrefix "0.0.0.0/0" -Confirm:$false -ErrorAction SilentlyContinue
      New-NetIPAddress -InterfaceAlias $alias -IPAddress $lockIp -PrefixLength $prefix `
        -DefaultGateway $gw -ErrorAction Stop | Out-Null
      if ($dns.Count -gt 0) {
        Set-DnsClientServerAddress -InterfaceAlias $alias -ServerAddresses $dns -ErrorAction SilentlyContinue
      }
      Start-Sleep -Seconds 4
      # Proving it still works matters more than setting it. A box that cannot
      # reach its own router is worse than one whose address might change.
      $worked = Test-Connection -ComputerName $gw -Count 2 -Quiet -ErrorAction SilentlyContinue
    } catch {
      Warn "could not fix the address: $($_.Exception.Message)"
    }

    if ($worked) {
      Ok "address fixed at $lockIp - it will not change"
      Say "if the router ever hands this address to something else, both will"
      Say "break: a reservation in the router is still the better fix"
    } else {
      Warn "the network stopped working, so it is being put back as it was"
      try {
        Set-NetIPInterface -InterfaceAlias $alias -Dhcp Enabled -ErrorAction SilentlyContinue
        Set-DnsClientServerAddress -InterfaceAlias $alias -ResetServerAddresses -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 6
        Ok "back on an automatic address"
      } catch {
        Bad "could not put the network back. Fix it by hand:"
        Bad "  Settings, Network, $alias, IP assignment, Automatic (DHCP)"
      }
    }
  }
} else {
  Say "this computer's address was left as it is"
}

# -------------------------------------------------------------- the wall card
$ipObj = Get-NetIPAddress -AddressFamily IPv4 | Where-Object {
  $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" -and
  $_.InterfaceAlias -notlike "*vEthernet*" -and $_.InterfaceAlias -notlike "*Docker*" -and
  $_.InterfaceAlias -notlike "*PANGP*"
} | Select-Object -First 1
$ip = $ipObj.IPAddress
# With no network at all this would print "http://:8080" on the wall card and
# on the final screen, which looks like a bug in the app rather than a cable
# out of its socket.
if (-not $ip) {
  $ip = "this-computer"
  Warn "no network address could be read - the address below is a placeholder"
  Warn "plug the network cable in, then run CHECK-BLENNIX to see the real one"
}
$appUrl = "http://${ip}:8080"

$cardShop  = HtmlSafe $ShopLabel
$cardPw    = HtmlSafe $StaffPassword
$cardDir   = HtmlSafe $BackupDir
$cardProj  = HtmlSafe $proj

$card = @"
<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>$cardShop - till system</title>
<style>
  body { font-family: Segoe UI, Arial, sans-serif; margin: 0; padding: 40px; color: #111; }
  h1 { font-size: 30px; margin: 0 0 4px 0; }
  .sub { color: #555; font-size: 15px; margin-bottom: 26px; }
  .url { font-size: 44px; font-weight: 700; letter-spacing: 1px; background: #f2f6ff;
         border: 3px solid #2f5fd0; border-radius: 10px; padding: 20px; text-align: center;
         margin-bottom: 10px; }
  .pw { font-size: 20px; text-align: center; color: #333; margin-bottom: 28px; }
  h2 { font-size: 18px; margin: 24px 0 8px 0; border-bottom: 2px solid #ddd; padding-bottom: 4px; }
  li { font-size: 15px; line-height: 1.7; }
  .warn { background: #fff6e5; border-left: 6px solid #e0a300; padding: 12px 16px; font-size: 15px; }
  .foot { margin-top: 32px; color: #777; font-size: 12px; }
  @media print { body { padding: 12px; } }
</style></head><body>
<h1>$cardShop &mdash; till system</h1>
<div class="sub">Tape this next to the shop computer. Printed $(Get-Date -Format "dd MMM yyyy").</div>

<div class="url">$appUrl</div>
<div class="pw">Staff password: <strong>$cardPw</strong></div>

<h2>Every phone, tablet and till uses that address</h2>
<ul>
  <li>Connect the device to the shop's own WiFi &mdash; not mobile data</li>
  <li>Open the browser and type the address above</li>
  <li>Use the browser menu and choose <strong>Add to Home screen</strong>, so it opens like an app</li>
</ul>

<h2>If the internet goes down</h2>
<div class="warn">
  <strong>Keep taking orders. Nothing changes.</strong> This system runs on the
  computer in this building, not on the internet. Orders are saved here and sent
  to head office automatically when the internet comes back.
</div>

<h2>If a device cannot open the address</h2>
<ul>
  <li>Check that device is on the shop WiFi</li>
  <li>Check the shop computer is switched on</li>
  <li>On the shop computer, double-click <strong>Check Blennix</strong> on the desktop</li>
  <li>If that shows problems, double-click <strong>Start Blennix</strong>, wait a minute, try again</li>
</ul>

<h2>Never do these</h2>
<ul>
  <li>Do not close the black windows on the shop computer &mdash; that stops the tills</li>
  <li>Do not unplug the shop computer to charge something</li>
  <li>Do not uninstall Docker</li>
</ul>

<div class="foot">
  Backups run every night at 4am to $cardDir and are kept for $KeepDays days.
  Blennix shop server, installed at $cardProj
</div>
</body></html>
"@

$cardPath = Join-Path ([Environment]::GetFolderPath("Desktop")) "BLENNIX-WALL-CARD.html"
try {
  WriteTextNoBom $cardPath $card
  Ok "wall card written to the desktop: BLENNIX-WALL-CARD.html"
  Say "open it and press Ctrl+P to print, then tape it next to the computer"
} catch {
  Warn "could not write the wall card: $($_.Exception.Message)"
}

# ==================================================================== FINISHED
DisarmResume
Remove-Item $state -Force -ErrorAction SilentlyContinue

Head "STAGE 4 of 4   Done"
Write-Host ""
Write-Host "   The address for every phone, tablet and till in the shop:" -ForegroundColor White
Write-Host ""
Write-Host "        $appUrl" -ForegroundColor Cyan
Write-Host ""
Write-Host "   Staff password:  $StaffPassword" -ForegroundColor White
Write-Host ""
Write-Host "   On the desktop:" -ForegroundColor White
Say "     Start Blennix             - starts the shop server"
Say "     Check Blennix             - checks that everything is working"
Say "     BLENNIX-WALL-CARD.html    - print this and tape it to the wall"
Write-Host ""

if (-not $lockIp) {
  Write-Host "   Worth doing when you can get into the router:" -ForegroundColor Yellow
  Warn "     Reserve $ip for this computer, so the address never changes."
  Warn "     See HANDOVER-AND-INSTALL.md, Part 4.1."
  Write-Host ""
}
Write-Host "   Still only you can do these:" -ForegroundColor Yellow
Warn "     Add the address to the home screen of each phone and till."
Warn "     Test a real power cut before you leave - hold the power button,"
Warn "     turn it back on, touch nothing, then open the app from a phone."
Write-Host ""
Say "Read the health checks above. If any line says FAIL, fix that first."
Say "You can run SETUP again at any time - nothing is done twice."
Write-Host ""
if (-not $Quiet) { Read-Host "   Press Enter to close" | Out-Null }

# ============================================================================
#  BUILDS THE USB KIT - the thing you carry to the shop
# ============================================================================
#
#   powershell -ExecutionPolicy Bypass -File .\MAKE-KIT.ps1 -To E:\BLENNIX-KIT
#
#   -WithImages   also saves the five server images into the kit (about 0.8 GB,
#                 under a minute). Add this and the shop machine needs
#                 NO internet at all to install - which is the whole point,
#                 given what this product is for.
#
# Run this on the machine that already works. It copies everything the
# installer needs, including the three settings files that are deliberately
# kept out of version control and would be missing from any download.
#
# What you end up with:
#
#   E:\BLENNIX-KIT\
#     READ-ME-FIRST.txt          <- four lines, for whoever is installing
#     dinesmart-hub-main\        <- the project, minus the rebuildable parts
#       docker-images\           <- only with -WithImages; inside the project
#                                     folder on purpose, see below
#
# Nothing is uploaded anywhere. This is a folder copy.
# ============================================================================

param(
  [Parameter(Mandatory = $true)][string]$To,
  [switch]$WithImages,
  [switch]$Zip
)

$ErrorActionPreference = "Continue"
$root = $PSScriptRoot

function Say($msg)  { Write-Host "  $msg" -ForegroundColor Gray }
function Ok($msg)   { Write-Host "  $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "  $msg" -ForegroundColor Yellow }

Write-Host ""
Write-Host "  BUILDING THE BLENNIX USB KIT" -ForegroundColor Cyan
Write-Host "  ----------------------------" -ForegroundColor DarkGray
Write-Host ""

# Ensure generated local files exist (if building a kit from a fresh git clone)
$bootstrap = Join-Path $root "demo-stack\scripts\bootstrap.mjs"
if (Test-Path $bootstrap) {
  & node $bootstrap | Out-Null
}

# ---- the files that must not be missing -----------------------------------
# These are in .gitignore on purpose. If you hand over a GitHub download
# instead of this kit, bootstrap generates fresh ones; here we ensure they exist.
$mustHave = @(
  "demo-stack\.env",
  "demo-stack\schema.sql",
  "demo-stack\init\99-roles.sql",
  "demo-stack\kong\kong.yml",
  "demo-stack\docker-compose.yml",
  "demo-stack\grants.sql",
  "demo-stack\seed.sql",
  "demo-stack\backup.ps1",
  "demo-stack\sync\backup.mjs",
  "demo-stack\sync\restore-backup.mjs",
  "demo-stack\sync\sync-worker.mjs",
  "demo-stack\sync\db.mjs",
  "SETUP-ON-A-NEW-COMPUTER.md",
  "HANDOVER-AND-INSTALL.md",
  "INSTALL.ps1",
  "SETUP.bat",
  "SETUP.ps1",
  "COLLECT-LOGS.bat",
  "COLLECT-LOGS.ps1",
  "START-BLENNIX.bat",
  "CHECK-BLENNIX.bat"
)
$missing = @()
foreach ($f in $mustHave) { if (-not (Test-Path (Join-Path $root $f))) { $missing += $f } }
if ($missing.Count -gt 0) {
  Write-Host ""
  foreach ($f in $missing) { Write-Host "  MISSING: $f" -ForegroundColor Red }
  Write-Host ""
  Write-Host "  Cannot build a kit without these. Stopping." -ForegroundColor Red
  Write-Host ""
  exit 1
}
Ok "all required files present"

# .env.sync holds the cloud login. It is copied so the kit is complete, but
# the installer asks for a fresh login per shop anyway, so the right move is
# to blank the password here and type it in at the shop.
$syncSrc = Join-Path $root "demo-stack\.env.sync"
$hasSync = Test-Path $syncSrc

# ---- destination ----------------------------------------------------------
$dest = $To.TrimEnd('\')
if (-not [System.IO.Path]::IsPathRooted($dest)) {
  $dest = Join-Path (Get-Location).Path $dest
}
$dest = [System.IO.Path]::GetFullPath($dest)
$rootFull = [System.IO.Path]::GetFullPath($root)

# Building the kit INSIDE the project folder is a reasonable thing to want -
# it keeps everything in one place - but a plain copy would then copy the kit
# into the kit, for ever. So when the destination is inside the project, it is
# excluded from the copy by name.
$selfExclude = @()
if ($dest -eq $rootFull) {
  Write-Host ""
  Write-Host "  The kit cannot be built on top of the project itself." -ForegroundColor Red
  Write-Host "  Pick a sub-folder, for example:  -To .\BLENNIX-KIT" -ForegroundColor Yellow
  Write-Host ""
  exit 1
}
if ($dest.StartsWith($rootFull + [System.IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
  $selfExclude = @($dest)
  Say "building inside the project folder - the kit folder is excluded from itself"
}

$project = Join-Path $dest "dinesmart-hub-main"
New-Item -ItemType Directory -Force $dest | Out-Null

Say "copying the project to $project ..."
Say "(node_modules, dist and .git are left out - they get rebuilt)"
Write-Host ""

$excludeDirs = @("node_modules", "dist", ".git", ".lovable", "test-results", "playwright-report") + $selfExclude
$rc = robocopy $root $project /E /NFL /NDL /NJH /NP `
        /XD $excludeDirs `
        /XF "*.log" "*.zip"
if ($LASTEXITCODE -ge 8) {
  Warn "robocopy reported errors (code $LASTEXITCODE). Check the copy by hand."
} else {
  Ok "project copied"
}

# robocopy skips nothing we need, but these are the ones worth proving:
foreach ($f in @("demo-stack\.env", "demo-stack\schema.sql", "demo-stack\init\99-roles.sql")) {
  if (Test-Path (Join-Path $project $f)) {
    Ok "carried across: $f"
  } else {
    Warn "DID NOT COPY: $f  - copy it by hand"
  }
}

if ($hasSync) {
  if (Test-Path (Join-Path $project "demo-stack\.env.sync")) {
    # Blank the password: the kit travels, the password should not.
    $lines = @(Get-Content (Join-Path $project "demo-stack\.env.sync"))
    for ($i = 0; $i -lt $lines.Count; $i++) {
      if ($lines[$i] -match "^\s*CLOUD_PASSWORD\s*=") { $lines[$i] = "CLOUD_PASSWORD=" }
      if ($lines[$i] -match "^\s*CLOUD_EMAIL\s*=")    { $lines[$i] = "CLOUD_EMAIL=" }
      if ($lines[$i] -match "^\s*BRANCH_ID\s*=")      { $lines[$i] = "BRANCH_ID=" }
    }
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path $project "demo-stack\.env.sync"), (($lines -join "`r`n") + "`r`n"), $enc)
    Ok "carried across: demo-stack\.env.sync (login and branch blanked)"
    Say "    the installer asks for them at the shop - as it should, since"
    Say "    each shop server needs its own cloud account and its own branch"
  }
}

# ---- the server images, for an install with no internet --------------------
if ($WithImages) {
  Write-Host ""
  Say "saving the five server images (about 0.8 GB, under a minute)..."
  # Inside the project folder, not beside it: INSTALL.ps1 looks for it at
  # <project>\docker-images\blennix-images.tar, so copying the one folder onto
  # the new machine is the whole job. Beside it, someone forgets the 0.8 GB
  # file and then wonders why the shop is downloading 1.5 GB.
  $imgDir = Join-Path $project "docker-images"
  New-Item -ItemType Directory -Force $imgDir | Out-Null
  $tar = Join-Path $imgDir "blennix-images.tar"

  $images = @(
    "supabase/postgres:15.8.1.060",
    "supabase/gotrue:v2.177.0",
    "postgrest/postgrest:v13.0.4",
    "supabase/realtime:v2.34.47",
    "kong:2.8.1"
  )

  # Tell "Docker is not running" apart from "that image is missing". Both
  # produce an empty list, and reporting the wrong one sends you off running
  # "docker compose pull" when all you had to do was open Docker Desktop.
  $engine = docker info --format "{{.ServerVersion}}" 2>$null
  if (-not $engine) {
    Warn "Docker is not running, so the images cannot be packed."
    Warn "Open Docker Desktop, wait until it says 'Engine running', then build"
    Warn "the kit again. The rest of the kit above is complete and usable - it"
    Warn "just means the shop will need internet for a 1.5 GB download."
    $haveAll = $false
  } else {
    $haveAll = $true
    $present = @(docker images --format "{{.Repository}}:{{.Tag}}")
    foreach ($i in $images) {
      if ($present -notcontains $i) {
        Warn "not on this machine: $i"
        $haveAll = $false
      }
    }
    if (-not $haveAll) {
      Warn "run 'docker compose pull' in demo-stack first, then build the kit again"
    }
  }

  if ($haveAll) {
    docker save -o $tar $images
    if (Test-Path $tar) {
      $gb = [math]::Round((Get-Item $tar).Length / 1GB, 2)
      Ok "saved: dinesmart-hub-main\docker-images\blennix-images.tar ($gb GB)"
      Say "    the installer finds this by itself - no internet needed at the shop"
    } else {
      Warn "the image file was not written"
    }
  }
}

# ---- the note on top of the kit -------------------------------------------
$note = @"
BLENNIX SHOP SERVER - INSTALL KIT
=================================

Built on: $(Get-Date -Format "dd MMM yyyy, HH:mm")

TO INSTALL ON A NEW MACHINE - THREE STEPS:

  0. IF THIS CAME AS A ZIP FILE, unblock it before extracting:

       Right-click the .zip  ->  Properties
       At the bottom, tick  "Unblock"  ->  Apply  ->  OK
       THEN extract it.

     Windows marks the contents of a downloaded zip as "from another
     computer". The install works either way, but unblocking first
     saves you a "Security Warning" box every time you open one of
     these files, and it clears the whole kit in one go. Five seconds.

  1. Extract the zip anywhere you like - Downloads is fine.

  2. Open the  dinesmart-hub-main  folder and DOUBLE-CLICK

         SETUP.bat

     Click YES when Windows asks for permission.

  3. Answer its three questions in the first minute:
       - the cloud email for this shop server
       - its password  (nothing shows on screen as you type)
       - which shop this computer is for
     Then leave it alone.

IF ANYTHING GOES WRONG, AT ANY POINT:

  Double-click  COLLECT-LOGS.bat  in the same folder.

  It puts ONE file on the desktop, named
  BLENNIX-DIAGNOSTICS-<date>.zip  - send that file back.
  It contains no passwords and no keys.

  Do not retype what the screen said, and do not take a photo of
  it. Everything SETUP prints is already saved in that file, and
  so are the container logs, which is usually where the real
  answer is.

That is all. SETUP does the rest by itself:

  - copies the project to C:\blennix for you (Desktop, Documents and
    OneDrive all sync, and syncing corrupts the database - so it
    moves the files somewhere safe instead of trusting you to)
  - installs Node.js and Docker Desktop
  - RESTARTS WINDOWS if Docker needs it, and CARRIES ON BY ITSELF
    afterwards - nobody has to run anything a second time
  - builds the local server and loads the restaurant's real menu
  - turns on automatic Windows sign-in, so a power cut cannot leave
    the shop staring at a login screen with no till
  - runs the health checks and prints the shop's address

It is always safe to run SETUP.bat again. Nothing is ever done twice.

IF YOU WOULD RATHER DRIVE IT YOURSELF, the old way still works:
copy the folder to C:\blennix by hand, open an Administrator
PowerShell, and run

    powershell -ExecutionPolicy Bypass -File C:\blennix\dinesmart-hub-main\INSTALL.ps1

answering the restart prompt and re-running it yourself.

FULL INSTRUCTIONS:  dinesmart-hub-main\SETUP-ON-A-NEW-COMPUTER.md
THE REFERENCE:      dinesmart-hub-main\HANDOVER-AND-INSTALL.md
FOR THE CLIENT:     dinesmart-hub-main\FOR-THE-RESTAURANT.md
"@
$enc = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $dest "READ-ME-FIRST.txt"), $note, $enc)
Ok "wrote READ-ME-FIRST.txt"

# ---- optionally wrap it all in one .zip ----------------------------------
if ($Zip) {
  Write-Host ""
  $zipPath = Join-Path $dest "BLENNIX-KIT.zip"
  if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
  Say "compressing into one file..."
  try {
    Compress-Archive -Path $project, (Join-Path $dest "READ-ME-FIRST.txt") `
      -DestinationPath $zipPath -CompressionLevel Optimal -ErrorAction Stop
  } catch {
    Warn "could not compress: $($_.Exception.Message)"
    Warn "share the folder instead, or copy it to a USB stick"
  }
  if (Test-Path $zipPath) {
    $zmb = [math]::Round((Get-Item $zipPath).Length / 1MB)
    Ok "BLENNIX-KIT.zip  ($zmb MB)"

    # Compress-Archive leaves out files Windows marks Hidden, and .env is the
    # one file in here whose absence breaks everything quietly, so it is
    # checked rather than assumed.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    # Windows PowerShell writes zip entry names with backslashes, not the
    # forward slashes the zip format nominally uses, so both are normalised
    # before comparing - otherwise this check "fails" on a perfect zip.
    $names = $archive.Entries | ForEach-Object { $_.FullName.Replace("\", "/") }
    $archive.Dispose()
    $mustBeInside = @(
      "dinesmart-hub-main/demo-stack/.env",
      "dinesmart-hub-main/demo-stack/schema.sql",
      "dinesmart-hub-main/demo-stack/init/99-roles.sql",
      "dinesmart-hub-main/INSTALL.ps1",
      "dinesmart-hub-main/SETUP.bat",
      "dinesmart-hub-main/SETUP.ps1",
      "dinesmart-hub-main/COLLECT-LOGS.bat",
      "dinesmart-hub-main/COLLECT-LOGS.ps1"
    )
    $absent = @()
    foreach ($m in $mustBeInside) { if ($names -notcontains $m) { $absent += $m } }
    if ($absent.Count -eq 0) {
      Ok "checked inside the zip: the settings files really are in there"
    } else {
      foreach ($a in $absent) { Warn "NOT IN THE ZIP: $a" }
      Warn "do not send this zip - share the folder or a USB stick instead"
    }
  }
}

# ---- how big is it --------------------------------------------------------
$size = (Get-ChildItem $dest -Recurse -File -ErrorAction SilentlyContinue |
         Measure-Object -Property Length -Sum).Sum
if ($size -ge 1GB) {
  $sizeText = "" + [math]::Round($size / 1GB, 2) + " GB"
} else {
  $sizeText = "" + [math]::Round($size / 1MB) + " MB"
}

Write-Host ""
Write-Host "  ------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "   KIT READY:  $dest" -ForegroundColor Green
Write-Host "   Size:       $sizeText" -ForegroundColor Green
Write-Host ""
Write-Host "   WHAT IS INSIDE, BEFORE YOU SEND IT ANYWHERE:" -ForegroundColor Yellow
Write-Host "     demo-stack\.env and init\99-roles.sql hold this server's" -ForegroundColor Yellow
Write-Host "     database password and signing keys. The cloud login and the" -ForegroundColor Yellow
Write-Host "     branch have been blanked, but those keys have not - they are" -ForegroundColor Yellow
Write-Host "     what the shop server is built from." -ForegroundColor Yellow
Write-Host "     A USB stick handed over in person keeps them under your control." -ForegroundColor Yellow
Write-Host "     Email, WhatsApp and shared drives do not." -ForegroundColor Yellow

if (-not $WithImages) {
  Write-Host ""
  Write-Host "   This kit needs internet at the shop to download the server" -ForegroundColor Yellow
  Write-Host "   images (1.5 GB). To make it work with no internet at all:" -ForegroundColor Yellow
  Write-Host "     .\MAKE-KIT.ps1 -To $dest -WithImages" -ForegroundColor Cyan
}
Write-Host ""

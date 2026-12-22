# Takes one backup of the shop's data.
#
#   powershell -ExecutionPolicy Bypass -File .\backup.ps1
#
# INSTALL.ps1 registers this to run every night at 4am and keeps 30 days.
# It can also be run by hand at any time - it does not interrupt the shop.
#
# Where the backups go:  C:\blennix-backups\   (override with -Dir)
#
# IT DELIBERATELY DOES NOT USE DOCKER
# The obvious way to back up a database in a container is "docker exec
# pg_dump", or to start a throwaway container with "docker run". Both were
# measured on this machine hanging for ever - no error, no timeout, a container
# stuck in "Created" - while the five running containers served the app
# perfectly. Docker Desktop loses the ability to START containers, and only
# restarting Docker Desktop brings it back. A nightly backup that silently
# never finishes is worse than no backup, because nobody notices for months.
#
# So the work is done by sync\backup.mjs, which talks straight to the running
# database on port 54322 - the connection the sync worker has used reliably for
# weeks. Nothing here can hang on Docker, because nothing here touches Docker.
#
# To put a backup back, or just to rehearse it, use sync\restore-backup.mjs:
#
#   node sync\restore-backup.mjs <file> --dry-run    rehearse, changes nothing
#   node sync\restore-backup.mjs <file>              put it back for real
#
# It is Docker-free for the same reason.

param(
  # Where backups go. Changed only for testing - leave the default on a shop box.
  [string]$Dir = "C:\blennix-backups",
  [int]$KeepDays = 30
)

$ErrorActionPreference = "Continue"
$stack = $PSScriptRoot

# A scheduled task starts in C:\Windows\System32, so every path must be absolute
# and node must be found by full path rather than hoped for on PATH.
$node = (Get-Command node -ErrorAction SilentlyContinue).Source
if (-not $node) {
  foreach ($p in @("$env:ProgramFiles\nodejs\node.exe", "${env:ProgramFiles(x86)}\nodejs\node.exe", "$env:LOCALAPPDATA\Programs\nodejs\node.exe")) {
    if (Test-Path $p) { $node = $p; break }
  }
}
if (-not $node) {
  Write-Host "BACKUP FAILED: node.exe not found." -ForegroundColor Red
  exit 1
}

New-Item -ItemType Directory -Force $Dir | Out-Null

# backup.mjs prints one line:  <file>|<rows>|<KB>
$result = & $node (Join-Path $stack "sync\backup.mjs") $Dir 2>&1 | Out-String
$code = $LASTEXITCODE
$result = $result.Trim()

if ($code -ne 0) {
  Write-Host "BACKUP FAILED:" -ForegroundColor Red
  Write-Host $result -ForegroundColor Red
  exit 1
}

$parts = ($result -split "`n" | Where-Object { $_ -match "\|" } | Select-Object -Last 1) -split '\|'
if ($parts.Count -lt 3) {
  Write-Host "BACKUP FAILED: unexpected answer:" -ForegroundColor Red
  Write-Host $result -ForegroundColor Red
  exit 1
}

$file = $parts[0].Trim(); $rows = $parts[1].Trim(); $kb = $parts[2].Trim()

if (-not (Test-Path $file)) {
  Write-Host "BACKUP FAILED: $file was not written" -ForegroundColor Red
  exit 1
}

Write-Host "Backup written: $file" -ForegroundColor Green
Write-Host "  $rows rows, $kb KB" -ForegroundColor Green

# A backup with almost nothing in it means something went wrong quietly.
if ([int]$rows -lt 10) {
  Write-Host "WARNING: only $rows rows. Open the file and look." -ForegroundColor Yellow
}

# ---- tidy up old ones -----------------------------------------------------
$old = Get-ChildItem (Join-Path $Dir "blennix-*.sql") -ErrorAction SilentlyContinue |
       Sort-Object LastWriteTime -Descending | Select-Object -Skip $KeepDays
if ($old) {
  $old | Remove-Item -Force
  Write-Host "Removed $($old.Count) backup(s) older than the last $KeepDays." -ForegroundColor Gray
}

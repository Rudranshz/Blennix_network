# Generates untracked local keys, Kong config, DB init SQL, and schema.sql
# after cloning the repository.
#
#   powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1
#   powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1 -SchemaOnly
#   powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1 -Force

param(
  [switch]$Force,
  [switch]$SchemaOnly
)

$ErrorActionPreference = "Stop"
$argsList = @((Join-Path $PSScriptRoot "scripts\bootstrap.mjs"))
if ($Force) { $argsList += "--force" }
if ($SchemaOnly) { $argsList += "--schema-only" }

& node @argsList
exit $LASTEXITCODE

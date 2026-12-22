@echo off
REM =========================================================================
REM  BLENNIX SHOP SERVER - DOUBLE-CLICK THIS FILE.
REM
REM  It installs everything: copies the project to C:\blennix, installs
REM  Node.js and Docker, builds the local server, loads the restaurant's
REM  menu, restarts Windows if it has to and carries on by itself, then
REM  runs the health checks.
REM
REM  Safe to run again at any time.
REM =========================================================================
setlocal
title BLENNIX - SETUP

REM The marker below is added when this file re-launches itself as
REM Administrator. Without it, a machine where the "Server" service is turned
REM off fails the check below even for an administrator, asks for permission
REM again, fails again, and asks for ever. SETUP.ps1 checks for Administrator
REM properly on its own and stops with a clear message if it really is not,
REM so skipping the check here is safe.
if "%~1"=="--elevated" goto run

REM Administrator rights are needed for the firewall and start-on-boot.
net session >nul 2>&1
if %errorlevel% equ 0 goto run

echo.
echo   Asking Windows for permission - please click Yes.
echo.
set "BLENNIX_SELF=%~f0"
set "BLENNIX_ARGS=%*"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$a = @('--elevated'); if ($env:BLENNIX_ARGS) { $a += $env:BLENNIX_ARGS }; Start-Process -FilePath $env:BLENNIX_SELF -ArgumentList $a -Verb RunAs"
if errorlevel 1 (
  echo.
  echo   Windows would not grant permission.
  echo   Right-click SETUP.bat and choose "Run as administrator".
  echo.
  pause
)
exit /b

:run
REM Drop the marker before handing the rest of the arguments to PowerShell.
set "PASSON=%*"
if "%~1"=="--elevated" call set "PASSON=%%PASSON:--elevated=%%"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0SETUP.ps1" %PASSON%

if errorlevel 1 (
  echo.
  echo   Setup did not finish. Read the message above.
  echo.
  pause
)
endlocal

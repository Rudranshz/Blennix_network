@echo off
REM =========================================================================
REM  SOMETHING WENT WRONG? DOUBLE-CLICK THIS FILE.
REM
REM  It gathers the setup log, what installed, what is running and the
REM  health checks into ONE file on the desktop, and tells you its name.
REM  Send that one file to whoever is helping you.
REM
REM  It reads information only - it changes nothing, and it collects no
REM  passwords and no keys.
REM =========================================================================
setlocal
title BLENNIX - COLLECT LOGS

if "%~1"=="--elevated" goto run

REM Some of what it reads needs Administrator, so ask once.
net session >nul 2>&1
if %errorlevel% equ 0 goto run

echo.
echo   Asking Windows for permission - please click Yes.
echo.
set "BLENNIX_SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath $env:BLENNIX_SELF -ArgumentList '--elevated' -Verb RunAs"
exit /b

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0COLLECT-LOGS.ps1"
endlocal

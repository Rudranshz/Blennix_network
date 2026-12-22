@echo off
REM ===========================================================================
REM  Double-click this to check that everything is working.
REM  It changes nothing - it only looks.
REM ===========================================================================
title BLENNIX - health check
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0demo-stack\test-local.ps1"
echo.
pause

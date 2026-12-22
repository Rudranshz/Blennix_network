@echo off
REM ===========================================================================
REM  Double-click this to start the Blennix shop server.
REM  Leave the windows it opens OPEN - closing them stops the shop server.
REM ===========================================================================
title BLENNIX - starting
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0demo-stack\start-local.ps1"
echo.
echo The shop server has stopped. Close this window, or double-click
echo START-BLENNIX again to start it.
echo.
pause

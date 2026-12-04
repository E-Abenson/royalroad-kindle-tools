@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Dropbox-PC-Authorize.ps1"
if errorlevel 1 (
  echo.
  echo Dropbox PC setup stopped with an error. Read the message above.
  pause
)

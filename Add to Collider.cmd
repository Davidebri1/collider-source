@echo off
rem Add to Collider: drop files or folders on this icon (or run it and drop onto the window).
start "" powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0app\add-to-collider.ps1" %*

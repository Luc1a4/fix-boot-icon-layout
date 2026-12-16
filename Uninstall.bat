@echo off
rem Stop the resident watcher and remove the logon task. Files in this folder are left as they are.
cd /d "%~dp0"
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0DisplayGuard.ps1" -Stop
schtasks /delete /tn DisplayGuard-LogonFix /f

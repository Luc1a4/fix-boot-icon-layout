@echo off
rem Immediately check and fix the desktop icon layout / low resolution once, now.
cd /d "%~dp0"
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0DisplayGuard.ps1" -Once

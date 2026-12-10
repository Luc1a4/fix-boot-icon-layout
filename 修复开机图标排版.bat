@echo off
rem Run the desktop-icon / resolution fix once, now (same as the logon task).
cd /d "%~dp0"
wscript.exe //B //NoLogo "%~dp0DisplayGuard.vbs"

@echo off
rem Remove the logon task. Files in this folder are left as they are.
schtasks /delete /tn DisplayGuard-LogonFix /f

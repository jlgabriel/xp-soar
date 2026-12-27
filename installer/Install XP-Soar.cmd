@echo off
rem Opens XP-Soar's installer. It is the text file files\install.ps1, run by the PowerShell that every Windows has.
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0files\install.ps1"

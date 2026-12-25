@echo off
setlocal DisableDelayedExpansion
title RAMCleaner - Masaustu Kisayolu
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0ClearMemory.ps1" -SetupLauncher
set "RESULT=%errorlevel%"
echo.
echo   Bu pencere 3 saniye sonra kapanacak.
ping -n 4 127.0.0.1 >nul
exit /b %RESULT%

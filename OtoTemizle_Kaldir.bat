@echo off
setlocal DisableDelayedExpansion
title RAMCleaner - Zamanlayici Kaldirma
set "RAMCLEANER_LAUNCHER=%~f0"
set "RAMCLEANER_ELEVATED=%~1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent()); if(-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){ if($env:RAMCLEANER_ELEVATED -eq '--elevated'){throw 'Administrator required'}; $child=Start-Process -FilePath $env:RAMCLEANER_LAUNCHER -ArgumentList '--elevated' -Verb RunAs -Wait -PassThru; exit $child.ExitCode }; Unregister-ScheduledTask -TaskPath '\' -TaskName 'RAMCleaner_AutoClean' -Confirm:$false -ErrorAction Stop; Write-Host '[OK] Gorev kaldirildi.'; exit 0 } catch { Write-Error $_; exit 1 }"
set "RESULT=%errorlevel%"
timeout /t 3 /nobreak >nul
exit /b %RESULT%

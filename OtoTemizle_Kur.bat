@echo off
setlocal DisableDelayedExpansion
title RAMCleaner - Otomatik Temizleme
set "RAMCLEANER_LAUNCHER=%~f0"
set "RAMCLEANER_SCRIPT=%~dp0ClearMemory.ps1"
set "RAMCLEANER_DRY=0"
if /i "%~1"=="--dry-run" set "RAMCLEANER_DRY=1"
if "%RAMCLEANER_DRY%"=="1" goto :register
echo.
echo   RAMCleaner v1.7.1 - Otomatik zamanlayici
echo   Yalnizca sizin oturumunuzda Standby bellek bakimi yapilir.
echo   DNS, pano ve gecici dosyalar degistirilmez.
echo   Sonuc: Gorev Zamanlayici - Son Calistirma Sonucu.
echo.
if /i "%~1"=="--elevated" goto :register
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent()); if(-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){ $child=Start-Process -FilePath $env:RAMCLEANER_LAUNCHER -ArgumentList '--elevated' -Verb RunAs -Wait -PassThru; exit $child.ExitCode }; exit 0 } catch { Write-Error $_; exit 1 }"
if errorlevel 1 exit /b 1
rem Already elevated or the child completed. If not elevated, do not register again.
powershell.exe -NoProfile -Command "$p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent()); if(-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){exit 1}"
if errorlevel 1 exit /b 0

:register
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $identity=[Security.Principal.WindowsIdentity]::GetCurrent(); $principal=New-Object Security.Principal.WindowsPrincipal($identity); if($env:RAMCLEANER_DRY -ne '1' -and -not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Administrator required'}; $user=$identity.Name; $path=(Get-Item -LiteralPath $env:RAMCLEANER_SCRIPT -ErrorAction Stop).FullName; $q=[char]34; $action=New-ScheduledTaskAction -Execute (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File '+$q+$path+$q+' -Silent -SkipUpdate') -WorkingDirectory (Split-Path -Parent $path); if($env:RAMCLEANER_DRY -eq '1'){Write-Output $action.Arguments; exit 0}; $trigger=New-ScheduledTaskTrigger -AtLogOn -User $user; $taskPrincipal=New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest; $settings=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew; Register-ScheduledTask -TaskPath '\' -TaskName 'RAMCleaner_AutoClean' -Action $action -Trigger $trigger -Principal $taskPrincipal -Settings $settings -Force | Out-Null; Write-Host '[OK] Gorev olusturuldu.'; exit 0 } catch { Write-Error $_; exit 1 }"
set "RESULT=%errorlevel%"
if not "%RAMCLEANER_DRY%"=="1" timeout /t 4 /nobreak >nul
exit /b %RESULT%

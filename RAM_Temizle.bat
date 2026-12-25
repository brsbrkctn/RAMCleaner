@echo off
setlocal DisableDelayedExpansion
color 0F
set "RAMCLEANER_SCRIPT=%~dp0ClearMemory.ps1"
set "RAMCLEANER_MODE="
set "RAMCLEANER_ELEVATED=0"
if /i "%~1"=="--elevated" set "RAMCLEANER_ELEVATED=1"
if /i "%~2"=="--elevated" set "RAMCLEANER_ELEVATED=1"
if /i "%~1"=="--silent" set "RAMCLEANER_MODE=-Silent"
if /i "%~1"=="--dry-run" goto :dry
if /i "%~2"=="--dry-run" goto :dry
if /i "%~2"=="--silent" set "RAMCLEANER_MODE=-Silent"

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent()); $q=[char]34; $argsLine='-NoProfile -ExecutionPolicy Bypass -File '+$q+$env:RAMCLEANER_SCRIPT+$q+' '+$env:RAMCLEANER_MODE; $style='Normal'; if($env:RAMCLEANER_MODE){$style='Hidden';$argsLine='-WindowStyle Hidden '+$argsLine}; if($p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { $child=Start-Process powershell.exe -ArgumentList $argsLine -WindowStyle $style -Wait -PassThru } else { if($env:RAMCLEANER_ELEVATED -eq '1'){throw 'Administrator required'}; $child=Start-Process powershell.exe -ArgumentList $argsLine -WindowStyle $style -Verb RunAs -Wait -PassThru }; exit $child.ExitCode } catch { Write-Error $_; exit 1 }"
exit /b %errorlevel%

:dry
if /i "%~2"=="--silent" set "RAMCLEANER_MODE=-Silent"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -DryRun %RAMCLEANER_MODE%
exit /b %errorlevel%

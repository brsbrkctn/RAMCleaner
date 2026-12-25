@echo off
setlocal DisableDelayedExpansion
color 0F
set "RAMCLEANER_SCRIPT=%~dp0ClearMemory.ps1"
set "RAMCLEANER_MODE="
set "RAMCLEANER_ELEVATED=0"
set "RAMCLEANER_DRY=0"
set "RAMCLEANER_PAUSE=0"
if "%~1"=="" set "RAMCLEANER_PAUSE=1"

:parse
if "%~1"=="" goto :parsed
if /i "%~1"=="--elevated" (
    set "RAMCLEANER_ELEVATED=1"
    goto :next
)
if /i "%~1"=="--dry-run" (
    set "RAMCLEANER_DRY=1"
    goto :next
)
if defined RAMCLEANER_MODE goto :invalid
if /i "%~1"=="--analyze" (
    set "RAMCLEANER_MODE=Analyze"
    goto :next
)
if /i "%~1"=="--check-update" (
    set "RAMCLEANER_MODE=CheckUpdate"
    goto :next
)
if /i "%~1"=="--install-update" (
    set "RAMCLEANER_MODE=InstallUpdate"
    goto :next
)
if /i "%~1"=="--clean" (
    set "RAMCLEANER_MODE=Clean"
    goto :next
)
if /i "%~1"=="--silent" (
    set "RAMCLEANER_MODE=Silent"
    goto :next
)
goto :invalid

:next
shift
goto :parse

:parsed
if not defined RAMCLEANER_MODE set "RAMCLEANER_MODE=Analyze"
if /i "%RAMCLEANER_MODE%"=="Analyze" goto :analysis
if /i "%RAMCLEANER_MODE%"=="CheckUpdate" goto :update
if /i "%RAMCLEANER_MODE%"=="InstallUpdate" goto :update
if /i "%RAMCLEANER_MODE%"=="Silent" (set "RAMCLEANER_MODE=-Silent") else (set "RAMCLEANER_MODE=")
if "%RAMCLEANER_DRY%"=="1" goto :dry

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent()); $q=[char]34; $argsLine='-NoProfile -ExecutionPolicy Bypass -File '+$q+$env:RAMCLEANER_SCRIPT+$q+' '+$env:RAMCLEANER_MODE; $style='Normal'; if($env:RAMCLEANER_MODE){$style='Hidden';$argsLine='-WindowStyle Hidden '+$argsLine}; if($p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { $child=Start-Process powershell.exe -ArgumentList $argsLine -WindowStyle $style -Wait -PassThru } else { if($env:RAMCLEANER_ELEVATED -eq '1'){throw 'Administrator required'}; $child=Start-Process powershell.exe -ArgumentList $argsLine -WindowStyle $style -Verb RunAs -Wait -PassThru }; exit $child.ExitCode } catch { Write-Error $_; exit 1 }"
exit /b %errorlevel%

:analysis
if "%RAMCLEANER_DRY%"=="1" goto :analysisdry
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -Analyze
set "RAMCLEANER_RESULT=%errorlevel%"
if not "%RAMCLEANER_PAUSE%"=="1" exit /b %RAMCLEANER_RESULT%
choice /C 123 /N /M "1 - Cikis   2 - Standby temizligi   3 - Guvenli guncelleme: "
if "%errorlevel%"=="3" (
    set "RAMCLEANER_MODE=CheckUpdate"
    goto :update_menu
)
if "%errorlevel%"=="2" (
    set "RAMCLEANER_MODE=Clean"
    set "RAMCLEANER_PAUSE=0"
    goto :parsed
)
exit /b %RAMCLEANER_RESULT%

:analysisdry
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -Analyze -DryRun
exit /b %errorlevel%

:dry
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -DryRun %RAMCLEANER_MODE%
exit /b %errorlevel%

:update_menu
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -CheckUpdate
set "RAMCLEANER_RESULT=%errorlevel%"
if not "%RAMCLEANER_RESULT%"=="0" goto :update_done
choice /C 12 /N /M "1 - Cikis   2 - Yeni surumu ayri klasore indir (varsa): "
if not "%errorlevel%"=="2" goto :update_done
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -InstallUpdate
set "RAMCLEANER_RESULT=%errorlevel%"
:update_done
pause
exit /b %RAMCLEANER_RESULT%

:update
if "%RAMCLEANER_DRY%"=="1" goto :updatedry
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -%RAMCLEANER_MODE%
exit /b %errorlevel%
:updatedry
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%RAMCLEANER_SCRIPT%" -%RAMCLEANER_MODE% -DryRun
exit /b %errorlevel%

:invalid
echo Invalid options. Use --analyze, --clean, --silent, --check-update or --install-update; optionally --dry-run.
exit /b 2

@echo off
setlocal
color 0F

set "SILENT="
set "DEEP="
set "ELEVATED="
:parse_args
if "%~1"=="" goto :args_done
if /i "%~1"=="--silent" set "SILENT=-Silent"
if /i "%~1"=="--deep" set "DEEP=-DeepClean"
if /i "%~1"=="--elevated" set "ELEVATED=1"
shift
goto :parse_args
:args_done

:: Check if already elevated
if defined ELEVATED goto :run_direct

:: Check for Administrator privileges
net session >nul 2>&1
if %errorlevel% equ 0 goto :run_direct

:: Request elevation directly
set "PS_SCRIPT=%~dp0ClearMemory.ps1"
if defined SILENT (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ' + [char]34 + $env:PS_SCRIPT + [char]34 + ' -Silent %DEEP%') -Verb RunAs -WindowStyle Hidden"
    exit /b
)

title RAMCleaner - Yonetici Yetkisi Bekleniyor...
echo.
echo   [i] Yonetici izni (UAC) talep ediliyor, lutfen bekleyin...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File ' + [char]34 + $env:PS_SCRIPT + [char]34 + ' %DEEP%') -Verb RunAs"
exit /b

:run_direct
cd /d "%~dp0"
if defined SILENT (
    powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0ClearMemory.ps1" -Silent %DEEP%
    exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ClearMemory.ps1" %DEEP%
exit /b

@echo off
setlocal DisableDelayedExpansion
set "RAMCLEANER_DIR=%~dp0"
title Create Desktop Shortcut - RAMCleaner
echo.
echo   RAMCleaner Masaustu Kisayol Olusturucu
echo   ----------------------------------------
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $ws = New-Object -ComObject WScript.Shell; $desktop = [Environment]::GetFolderPath('Desktop'); $lnkPath = Join-Path $desktop 'RAM Temizle.lnk'; $sc = $ws.CreateShortcut($lnkPath); $sc.TargetPath = (Join-Path $env:RAMCLEANER_DIR 'RAM_Temizle.bat'); $sc.WorkingDirectory = $env:RAMCLEANER_DIR; $sc.Description = 'RAM ve Sistem Performans Optimizasyonu v1.6.0'; $sc.IconLocation = 'imageres.dll,109'; $sc.Save(); $bytes = [System.IO.File]::ReadAllBytes($lnkPath); $bytes[0x15] = $bytes[0x15] -bor 0x20; [System.IO.File]::WriteAllBytes($lnkPath, $bytes); Write-Host '[OK] Masaustu kisayolu basariyla olusturuldu (Yonetici yetkili)!' -ForegroundColor Green; Write-Host '     Konum: ' -NoNewline -ForegroundColor Gray; Write-Host $lnkPath -ForegroundColor White;"

set "RESULT=%errorlevel%"
echo.
echo   Bu pencere 3 saniye sonra kapanacak.
ping -n 4 127.0.0.1 >nul

exit /b %RESULT%

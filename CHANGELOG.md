# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.7.3] - 2026-12-25

- Restored pre-dot classic startup, processing list, RAM before/after, actual consented user-cache cleaning, DNS and clipboard, and three-second close.
- Restored explicitly accepted classic memory commands (working sets, modified list, standby) in the retained trusted bootstrap with Windows permission; checked actual status and measured before/after.
- Preserved safe verified update flow. Older analysis-only installations require an initial classic-maintenance consent. A one-time verified launcher refresh preserves the desktop shortcut and backs up the previous bootstrap.
- Added exclusive-handle file deletion safeguards for age, sharing, paths, links and attributes. Administrator-consented, canonical Windows Temp cleanup uses the same age and handle safeguards; Windows Update staging and shared diagnostic archives are preserved; recycle bin is separate explicit Shell-confirmed deep mode.

## [1.7.2] - 2026-12-25

- Restored useful classic startup diagnostics: RAM hardware, grouped private memory, usage bar, commit pressure, bounded user temp/cache footprint, Windows Update download cache and recycle bin count/size.
- Read-only footprint scan shows unknown or partial measurements accurately. No cache, log, recycle bin, clipboard, DNS or system files are removed automatically.
- Added a safe read-only legacy updater handoff for bare SkipUpdate, with no maintenance, delegation or elevation.
- Added aligned classic rows, explicit status and closing countdown for the new launcher while preserving the v1.7.1 retained launcher protocol and secure update flow.

## [1.7.1] - 2026-12-25

- Restored the classic RAM CLEANER banner, developer credit, GitHub link, console font and QuickEdit protection.
- Replaced the technical startup menu with automatic stable-release checking, concise memory status and an optional, explicit standby-only maintenance prompt when genuinely indicated. Normal, incomplete or commit-only pressure skips maintenance; elevated maintenance rechecks telemetry after UAC.
- Added atomic activation of verified side-by-side packages for the next normal launch, per-file digest validation, previous verified activation fallback and an optional one-time stable desktop launcher migration. Old version directories and prior shortcuts are preserved; downloaded code never runs on the same launch or with automatic elevation.
- Kept detailed diagnostics and explicit advanced maintenance available; added isolated regression tests.

## [1.7.0] - 2026-12-25

- Added an explicit non-elevated managed update flow with official stable release metadata, SHA-256 and manifest/version checks, bounded network requests/retries, independent failure reporting and side-by-side staged install. Existing installations and shortcuts remain unchanged; downloaded code is never automatically executed.
- Added read-only RAM module capacity/type/configured speed and top private-memory process groups, with missing-data fallback. No deep-clean or OS tuning changes.
- Added mocked update metadata, network, checksum, malicious archive, staging failure and no-overwrite tests.

- Added a read-only memory analysis screen with available physical RAM, commit usage/limit, conservative snapshot pressure indicators and explicit advice. Missing telemetry is reported without claiming a healthy state.
- Double-click defaults to analysis without elevation; exit is the first option and standby maintenance is opt-in. Silent scheduling remains unchanged. Desktop shortcut no longer forces elevation.
- Added boundary, missing-data, invalid-mode and read-only launcher regression tests.

## [1.6.0] - 2026-12-25

- Default and scheduled maintenance now attempt only standby-list cleaning. Working-set trimming, modified-list flushing, DNS and clipboard require explicit opt-in; silent mode does not permit those options.
- Native token privilege and NTSTATUS failures are reported accurately; privileges restored and token handle closed.
- Temp preview and age-filtered deletion are limited to direct user-temp files; deletion runs without elevation, skips reparse points and counts only successful removals.
- Automatic update downloads and execution were removed. Interactive update checking is notification-only, TLS 1.2, with an offline fallback.
- Launcher exit codes and scheduled task path quoting fixed; task scoped to the creating user.
- Added dependency-free Windows PowerShell 5.1 PR tests, including dry-run BAT entry points and isolated fixtures. The release ZIP is built separately from the exact tested source.

## [1.5.1] - 2026-10-23

### Added
- **Visual Status Feedback for Startup Update Check**: Real-time console status feedback on startup (`[*] Sürüm Denetimi : Kontrol ediliyor...`), confirming latest version (`[OK] Sürüm Denetimi : v1.5.1 (En güncel sürüm)`), new version detection (`[*] Sürüm Denetimi : Yeni sürüm bulundu!`), or offline mode indicator (`[i] Sürüm Denetimi : Çevrimdışı mod`).

### Fixed
- Fixed silent auto-updater pass-through when current version matches remote, providing clear on-screen confirmation of update checks.

## [1.5.0] - 2026-10-23

### Added
- **In-Place Auto-Update Engine**: Native self-updating capability checking GitHub Releases API on startup (~0.3s check with strict 2-second timeout and silent offline fallback).
- Automatically unpacks and overwrites updated release assets in-place and hot-reloads the updated script.
- Added `-SkipUpdate` switch parameter to prevent recursive update loops upon hot-reload.

## [1.4.0] - 2026-10-23

### Added
- **Anti-Freeze Protection (QuickEdit Block)**: Disables Windows Console `ENABLE_QUICK_EDIT_MODE` programmatically via native Win32 `SetConsoleMode` API (`kernel32.dll`), preventing unintentional mouse clicks from halting application execution.
- **Native Elevated Desktop Shortcut**: Configures shortcut binary flag `0x20` at offset `0x15` in `CreateDesktopShortcut.bat` for direct UAC elevation, eliminating initial blank CMD window flicker.
- **Streamlined UAC Launcher**: Improved `RAM_Temizle.bat` elevation handoff displaying clear status notice instead of a blank console screen.

### Fixed
- Fixed console thread suspension bug caused by clicking or selecting inside the PowerShell console window.
- Eliminated redundant intermediate console window transitions during Administrator elevation.

## [1.3.0] - 2026-08-18

### Added
- **Visual ASCII RAM Usage Bar**: Interactive before/after graphical memory capacity bars (`[######--------------] %30`).
- **Windows Desktop Toast Notification**: Native zero-dependency balloon/toast notification displaying freed RAM metrics upon completion.
- **Silent Mode (`--silent`)**: Headless execution mode for background optimizations.
- **Auto-Cleaner Scheduler Scripts**: `OtoTemizle_Kur.bat` and `OtoTemizle_Kaldir.bat` for one-click Windows Task Scheduler integration.
- **Thumbnail Cache Cleanup**: Purges Windows Explorer thumbnail database (`thumbcache_*.db`) without affecting user files.

### Fixed
- Restored pure Windows NT kernel Standby and Modified Page purge sequence, completely eliminating mouse stuttering and disk thrashing.
- Fixed ASCII art spelling to `RAM CLEANER`.
- Replaced unrendered Unicode emojis with 100% compatible console indicators (`[OK]`, `[*]`, `[+]`, `[i]`) eliminating question mark boxes (`[?]`).
- Initialized black console theme (`color 0F`) preventing initial blue screen flash during elevation.
- Single-step direct elevation in `RAM_Temizle.bat` eliminating duplicate CMD windows.

## [1.1.0] - 2026-08-18

### Added
- RAM usage statistics display before and after cleaning (Total, Used, Free MB, and freed RAM amount).
- Temporary files count and size calculation report.
- Anti-infinite-loop UAC elevation check in `RAM_Temizle.bat` using `--elevated` argument verification.
- Improved PowerShell progress bar execution speed and error handling.

### Fixed
- Fixed PowerShell syntax and UTF-8 encoding corruption in `ClearMemory.ps1`.
- Fixed endless window opening loop in `RAM_Temizle.bat` when Administrator rights request fails or is cancelled.
- Fixed clipboard clearing logic.

## [1.0.0] - 2026-08-04

### Added
- Native Windows Standby Memory and Modified Page List purging via `ntdll.dll` API `NtSetSystemInformation`.
- Automatic Windows UAC elevation handling in `RAM_Temizle.bat`.
- Interactive PowerShell console UI featuring step-by-step execution and real-time progress bars (`ClearMemory.ps1`).
- Automatic font height override to 16pt Bold Consolas via Win32 API (`SetCurrentConsoleFontEx`).
- DNS Cache flushing (`ipconfig /flushdns`), temporary files cleanup (`%TEMP%`, `C:\Windows\Temp`), and clipboard clearing.
- Desktop shortcut creation helper script (`CreateDesktopShortcut.bat`).

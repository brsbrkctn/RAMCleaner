param(
    [switch]$Silent,
    [switch]$SkipUpdate,
    [switch]$DeepClean
)

$ConfirmPreference = 'None'
$ErrorActionPreference = 'SilentlyContinue'

# RAM and System Optimizer v1.6.0
# Developed by Barış Berke Çetin

# ============================================================
# BÖLÜM 1: Console Background, Font, QuickEdit & Window Manager
# ============================================================
$sourceFont = @"
using System;
using System.Runtime.InteropServices;

public class ConsoleFontManager {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct CONSOLE_FONT_INFOEX {
        public uint cbSize;
        public uint nFont;
        public short dwFontSizeX;
        public short dwFontSizeY;
        public int FontFamily;
        public int FontWeight;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string FaceName;
    }

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool SetCurrentConsoleFontEx(IntPtr hConsoleOutput, bool bMaximumWindow, ref CONSOLE_FONT_INFOEX lpConsoleCurrentFontEx);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr GetStdHandle(int nStdHandle);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);

    public static void DisableQuickEdit() {
        try {
            IntPtr hStdin = GetStdHandle(-10); // STD_INPUT_HANDLE = -10
            uint mode;
            if (GetConsoleMode(hStdin, out mode)) {
                mode &= ~0x0040u; // Clear ENABLE_QUICK_EDIT_MODE (0x0040)
                mode |= 0x0080u;  // Set ENABLE_EXTENDED_FLAGS (0x0080)
                SetConsoleMode(hStdin, mode);
            }
        } catch {}
    }

    public static void SetBalancedFont() {
        try {
            IntPtr hOut = GetStdHandle(-11); // STD_OUTPUT_HANDLE = -11
            CONSOLE_FONT_INFOEX info = new CONSOLE_FONT_INFOEX();
            info.cbSize = (uint)Marshal.SizeOf(info);
            info.dwFontSizeX = 0;
            info.dwFontSizeY = 16;
            info.FontFamily = 54;
            info.FontWeight = 700;
            info.FaceName = "Consolas";
            SetCurrentConsoleFontEx(hOut, false, ref info);
        } catch {}
    }
}
"@

if (-not $Silent) {
    try {
        $Host.UI.RawUI.BackgroundColor = "Black"
        $Host.UI.RawUI.ForegroundColor = "White"
        Add-Type -TypeDefinition $sourceFont -ErrorAction Stop
        [ConsoleFontManager]::SetBalancedFont()
        [ConsoleFontManager]::DisableQuickEdit()
    } catch {}

    $Host.UI.RawUI.WindowTitle = "RAM ve Sistem Performans Optimizasyonu v1.6.0"
}

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

if (-not $Silent) {
    Clear-Host
}

# ============================================================
# BÖLÜM 2: ASCII Art Banner & Başlık (RAM CLEANER)
# ============================================================
if (-not $Silent) {
    Write-Host ""
    Write-Host "  ██████╗   █████╗  ███╗   ███╗     ██████╗ ██╗     ███████╗  █████╗  ███╗   ██╗ ███████╗ ██████╗ " -ForegroundColor Cyan
    Write-Host "  ██╔══██╗ ██╔══██╗ ████╗ ████║    ██╔════╝ ██║     ██╔════╝ ██╔══██╗ ████╗  ██║ ██╔════╝ ██╔══██╗" -ForegroundColor Cyan
    Write-Host "  ██████╔╝ ███████║ ██╔████╔██║    ██║      ██║     █████╗   ███████║ ██╔██╗ ██║ █████╗   ██████╔╝" -ForegroundColor Cyan
    Write-Host "  ██╔══██╗ ██╔══██╗ ██║╚██╔╝██║    ██║      ██║     ██╔══╝   ██╔══██╗ ██║╚██╗██║ ██╔══╝   ██╔══██╗" -ForegroundColor Cyan
    Write-Host "  ██║  ██║ ██║  ██║ ██║ ╚═╝ ██║    ╚██████╗ ███████╗███████╗ ██║  ██║ ██║ ╚████║ ███████╗ ██║  ██║" -ForegroundColor Cyan
    Write-Host "  ╚═╝  ╚═╝ ╚═╝  ╚═╝ ╚═╝     ╚═╝     ╚═════╝ ╚══════╝╚══════╝ ╚═╝  ╚═╝ ╚═╝  ╚═══╝ ╚══════╝ ╚═╝  ╚═╝" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "         S İ S T E M   P E R F O R M A N S   O P T İ M İ Z A S Y O N U" -ForegroundColor Yellow
    Write-Host "                                   v1.6.0" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  [i] Barış Berke Çetin 2026  |  github.com/brsbrkctn" -ForegroundColor DarkGray
    Write-Host "  ─────────────────────────────────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
    Write-Host ""
}

# ============================================================
# BÖLÜM 3: Otomatik Güncelleme Kontrolü (In-Place Auto-Update)
# ============================================================
function Invoke-RAMCleanerAutoUpdate {
    param(
        [string]$CurrentVersion = "1.6.0",
        [string]$ScriptDir = $PSScriptRoot
    )

    try {
        if (-not $Silent) {
            Write-Host "  [*] Sürüm Denetimi  : " -NoNewline -ForegroundColor White
            Write-Host "Kontrol ediliyor..." -NoNewline -ForegroundColor DarkGray
        }

        if (-not $ScriptDir) {
            $ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
        }
        if (-not $ScriptDir) {
            $ScriptDir = (Get-Location).Path
        }

        # TLS 1.2 protokolü zorunlu (GitHub API için)
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor [System.Net.SecurityProtocolType]::Tls11 -bor [System.Net.SecurityProtocolType]::Tls

        $apiUrl = "https://api.github.com/repos/brsbrkctn/RAMCleaner/releases/latest"
        $req = [System.Net.HttpWebRequest]::Create($apiUrl)
        $req.UserAgent = "RAMCleaner-AutoUpdate"
        $req.Timeout = 2000
        $req.ReadWriteTimeout = 2000

        $resp = $req.GetResponse()
        $stream = $resp.GetResponseStream()
        $reader = New-Object System.IO.StreamReader($stream)
        $json = $reader.ReadToEnd()
        $reader.Close()
        $resp.Close()

        $release = $json | ConvertFrom-Json
        $remoteTag = $release.tag_name
        $remoteVerStr = $remoteTag -replace '^[vV]', ''
        $localVerStr = $CurrentVersion -replace '^[vV]', ''

        $remoteVer = [System.Version]$remoteVerStr
        $localVer = [System.Version]$localVerStr

        if ($remoteVer -gt $localVer) {
            Write-Host "`r  [*] Sürüm Denetimi  : " -NoNewline -ForegroundColor Cyan
            Write-Host "Yeni sürüm bulundu ($remoteTag)!          " -ForegroundColor Yellow
            Write-Host "  [i] Güncelleme indiriliyor, lütfen bekleyin..." -ForegroundColor Gray

            $zipAsset = $release.assets | Where-Object { $_.name -like "*.zip" } | Select-Object -First 1
            $tempZip = Join-Path $env:TEMP "RAMCleaner_Update_$remoteTag.zip"

            $wc = New-Object System.Net.WebClient
            $wc.Headers.Add("User-Agent", "RAMCleaner-AutoUpdate")

            $updatedSuccessfully = $false
            if ($zipAsset) {
                $wc.DownloadFile($zipAsset.browser_download_url, $tempZip)
                if (Test-Path $tempZip) {
                    Expand-Archive -Path $tempZip -DestinationPath $ScriptDir -Force
                    Remove-Item $tempZip -Force -ErrorAction SilentlyContinue
                    $updatedSuccessfully = $true
                }
            }

            if (-not $updatedSuccessfully) {
                # Fallback: Doğrudan güncel ClearMemory.ps1 dosyasını çek
                $rawUrl = "https://raw.githubusercontent.com/brsbrkctn/RAMCleaner/main/ClearMemory.ps1"
                $targetFile = Join-Path $ScriptDir "ClearMemory.ps1"
                $wc.DownloadFile($rawUrl, $targetFile)
                $updatedSuccessfully = $true
            }

            Write-Host "  [OK] RAMCleaner başarıyla $remoteTag sürümüne güncellendi!" -ForegroundColor Green
            Write-Host ""
            Start-Sleep -Milliseconds 800

            # Güncel sürümle yeniden başlat ve sonsuz döngüyü önle
            $newPs1 = Join-Path $ScriptDir "ClearMemory.ps1"
            if (Test-Path $newPs1) {
                & $newPs1 -SkipUpdate -DeepClean:$DeepClean
                exit
            }
        } else {
            if (-not $Silent) {
                Write-Host "`r  [OK] Sürüm Denetimi : " -NoNewline -ForegroundColor Green
                Write-Host "v$CurrentVersion (En güncel sürüm)       " -ForegroundColor DarkGray
                Write-Host ""
            }
        }
    } catch {
        if (-not $Silent) {
            Write-Host "`r  [i] Sürüm Denetimi  : " -NoNewline -ForegroundColor DarkGray
            Write-Host "Çevrimdışı mod (v$CurrentVersion)        " -ForegroundColor DarkGray
            Write-Host ""
        }
    }
}

if (-not $Silent -and -not $SkipUpdate) {
    Invoke-RAMCleanerAutoUpdate -CurrentVersion "1.6.0" -ScriptDir $PSScriptRoot
}

# ============================================================
# BÖLÜM 4: Win32 Memory & Storage API (NT Çekirdek + Hızlı Disk Motoru)
# ============================================================
$sourceMemoryCleaner = @"
using System;
using System.Runtime.InteropServices;

public class MemoryCleaner {
    [DllImport("ntdll.dll")]
    public static extern uint NtSetSystemInformation(int SystemInformationClass, ref int SystemInformation, int SystemInformationLength);

    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern bool OpenProcessToken(IntPtr ProcessHandle, uint DesiredAccess, out IntPtr TokenHandle);

    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    public static extern bool LookupPrivilegeValue(string lpSystemName, string lpName, out long lpLuid);

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    public struct TOKEN_PRIVILEGES {
        public int PrivilegeCount;
        public long Luid;
        public int Attributes;
    }

    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern bool AdjustTokenPrivileges(IntPtr TokenHandle, bool DisableAllPrivileges, ref TOKEN_PRIVILEGES NewState, int BufferLength, IntPtr PreviousState, IntPtr ReturnLength);

    public static bool EnablePrivilege(string privilege) {
        IntPtr token;
        if (OpenProcessToken(System.Diagnostics.Process.GetCurrentProcess().Handle, 0x0020, out token)) {
            TOKEN_PRIVILEGES tp = new TOKEN_PRIVILEGES();
            tp.PrivilegeCount = 1;
            tp.Attributes = 2;
            LookupPrivilegeValue(null, privilege, out tp.Luid);
            AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
            return true;
        }
        return false;
    }

    public static uint ClearAll() {
        EnablePrivilege("SeProfileSingleProcessPrivilege");
        EnablePrivilege("SeIncreaseQuotaPrivilege");

        uint result = 0;
        int command = 2;
        result |= NtSetSystemInformation(80, ref command, 4);

        command = 3;
        result |= NtSetSystemInformation(80, ref command, 4);

        command = 4;
        result |= NtSetSystemInformation(80, ref command, 4);

        return result;
    }
}

"@

if (-not ('MemoryCleaner' -as [type])) {
    try { Add-Type -TypeDefinition $sourceMemoryCleaner -ErrorAction Stop } catch {}
}

$sourceStorageHelper = @"
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;

public static class StorageHelper {
    [StructLayout(LayoutKind.Sequential)]
    public struct SHQUERYRBINFO {
        public int cbSize;
        public long i64Size;
        public long i64NumItems;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern int SHQueryRecycleBin(string pszRootPath, ref SHQUERYRBINFO pSHQueryRBInfo);

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern int SHEmptyRecycleBin(IntPtr hwnd, string pszRootPath, uint dwFlags);

    public const uint SHERB_NOCONFIRMATION = 0x00000001;
    public const uint SHERB_NOPROGRESSUI   = 0x00000002;
    public const uint SHERB_NOSOUND        = 0x00000004;

    public static SHQUERYRBINFO QueryRecycleBin() {
        var info = new SHQUERYRBINFO();
        info.cbSize = Marshal.SizeOf(typeof(SHQUERYRBINFO));
        int hr = SHQueryRecycleBin(null, ref info);
        if (hr != 0) {
            info.i64Size = 0;
            info.i64NumItems = 0;
        }
        return info;
    }

    public static long EmptyRecycleBinSilent() {
        var before = QueryRecycleBin();
        if (before.i64NumItems <= 0 && before.i64Size <= 0) return 0;
        int hr = SHEmptyRecycleBin(IntPtr.Zero, null, SHERB_NOCONFIRMATION | SHERB_NOPROGRESSUI | SHERB_NOSOUND);
        if (hr == 0) return before.i64Size;
        var after = QueryRecycleBin();
        long freed = before.i64Size - after.i64Size;
        return freed > 0 ? freed : 0;
    }

    // Reparse-point-safe, locked-file-tolerant recursive directory cleaner.
    // Returns exact bytes freed from successfully deleted files.
    public static long CleanDirectory(string rootPath, double minAgeHours, bool removeEmptySubdirs) {
        long freed = 0;
        if (string.IsNullOrEmpty(rootPath) || !Directory.Exists(rootPath)) return 0;

        var root = new DirectoryInfo(rootPath);
        if ((root.Attributes & FileAttributes.ReparsePoint) != 0) return 0;

        DateTime cutoffUtc = minAgeHours > 0 ? DateTime.UtcNow.AddHours(-minAgeHours) : DateTime.MaxValue;
        var stack = new Stack<DirectoryInfo>();
        var dirsToPrune = removeEmptySubdirs ? new Stack<DirectoryInfo>() : null;
        stack.Push(root);

        while (stack.Count > 0) {
            var cur = stack.Pop();
            try {
                if ((cur.Attributes & FileAttributes.ReparsePoint) != 0) continue;

                foreach (var sub in cur.EnumerateDirectories()) {
                    if ((sub.Attributes & FileAttributes.ReparsePoint) == 0) {
                        stack.Push(sub);
                        if (dirsToPrune != null) dirsToPrune.Push(sub);
                    }
                }

                foreach (var f in cur.EnumerateFiles()) {
                    try {
                        if ((f.Attributes & FileAttributes.ReparsePoint) != 0) continue;
                        if (minAgeHours > 0 && f.LastWriteTimeUtc > cutoffUtc) continue;
                        long len = f.Length;
                        if ((f.Attributes & FileAttributes.ReadOnly) != 0) {
                            f.Attributes &= ~FileAttributes.ReadOnly;
                        }
                        f.Delete();
                        freed += len;
                    } catch {}
                }
            } catch {}
        }

        if (dirsToPrune != null) {
            while (dirsToPrune.Count > 0) {
                var d = dirsToPrune.Pop();
                try {
                    if (minAgeHours > 0 && d.LastWriteTimeUtc > cutoffUtc) continue;
                    d.Delete(false);
                } catch {}
            }
        }
        return freed;
    }
}
"@

if (-not ('StorageHelper' -as [type])) {
    try { Add-Type -TypeDefinition $sourceStorageHelper -ErrorAction Stop } catch {}
}

# ============================================================
# BÖLÜM 5: Donanım Künyesi, Süreç Telemetrisi & RAM Bilgisi
# ============================================================
function Format-ByteSize {
    param([double]$Bytes)
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    if ($Bytes -ge 1GB) {
        return ([Math]::Round($Bytes / 1GB, 2)).ToString('0.00', $inv) + ' GB'
    } elseif ($Bytes -ge 1MB) {
        return ([Math]::Round($Bytes / 1MB, 1)).ToString('0.0', $inv) + ' MB'
    } elseif ($Bytes -ge 1KB) {
        return ([Math]::Round($Bytes / 1KB, 0)).ToString('0', $inv) + ' KB'
    } else {
        return ([Math]::Round($Bytes, 0)).ToString('0', $inv) + ' B'
    }
}

function Get-RAMInfo {
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $totalMB = [Math]::Round($os.TotalVisibleMemorySize / 1024)
        $freeMB = [Math]::Round($os.FreePhysicalMemory / 1024)
        $usedMB = $totalMB - $freeMB
        $percent = [Math]::Round(($usedMB / $totalMB) * 100)
        $totalGB = [Math]::Round($totalMB / 1024, 1)
        $usedGB = [Math]::Round($usedMB / 1024, 1)
        $freeGB = [Math]::Round($freeMB / 1024, 1)
        return @{
            TotalMB = $totalMB; UsedMB = $usedMB; FreeMB = $freeMB; Percent = $percent
            TotalGB = $totalGB; UsedGB = $usedGB; FreeGB = $freeGB
        }
    } catch {
        return $null
    }
}

function Get-RAMHardwareInfo {
    try {
        $rawSticks = if (Get-Module CimCmdlets) {
            Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction Stop
        } else {
            $s = [wmisearcher]'SELECT * FROM Win32_PhysicalMemory'
            $c = $s.Get()
            $tmp = foreach ($o in $c) { $o }
            $c.Dispose()
            $tmp
        }

        $sticks = @()
        foreach ($item in $rawSticks) {
            if ($item -and [double]$item.Capacity -gt 0) { $sticks += $item }
        }
        if ($sticks.Count -eq 0) { return $null }

        $typeMap = @{
            20 = 'DDR'; 21 = 'DDR2'; 22 = 'DDR2 FB-DIMM'; 24 = 'DDR3'
            26 = 'DDR4'; 27 = 'LPDDR'; 28 = 'LPDDR2'; 29 = 'LPDDR3'
            30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5'
        }
        $mfgMap = @{
            '0198' = 'Kingston'; '029E' = 'Corsair'; '04CB' = 'ADATA'
            '04CD' = 'G.Skill';  '04EF' = 'TeamGroup'; '059B' = 'Crucial'
            '859B' = 'Crucial';  '802C' = 'Micron';  '012C' = 'Micron'
            '80AD' = 'SK Hynix'; '01AD' = 'SK Hynix'
            '80CE' = 'Samsung';  '01CE' = 'Samsung'
        }
        $ignoreMfg = @(
            'Unknown', 'To Be Filled By O.E.M.', 'Not Specified',
            'None', 'Default string', 'Undefined', 'NO DIMM', 'Empty', '0000', 'FFFF'
        )

        [double]$totalBytes = 0
        $stickLabels = @()
        $allSameLabel = $true
        $ddrType = $null
        $speedMHz = 0
        $mfgs = @()

        foreach ($s in $sticks) {
            $cap = [double]$s.Capacity
            $totalBytes += $cap
            $lbl = if ($cap -ge 1GB) { "$([Math]::Round($cap / 1GB, 0))" } else { "$([Math]::Round($cap / 1MB, 0))MB" }
            if ($stickLabels.Count -gt 0 -and $lbl -ne $stickLabels[0]) { $allSameLabel = $false }
            $stickLabels += $lbl

            if (-not $ddrType) {
                $smType = if ($null -ne $s.SMBIOSMemoryType) { [int]$s.SMBIOSMemoryType } else { 0 }
                $legType = if ($null -ne $s.MemoryType) { [int]$s.MemoryType } else { 0 }
                if ($typeMap.ContainsKey($smType)) { $ddrType = $typeMap[$smType] }
                elseif ($typeMap.ContainsKey($legType)) { $ddrType = $typeMap[$legType] }
            }

            $clk = if ($null -ne $s.ConfiguredClockSpeed) { [int]$s.ConfiguredClockSpeed } else { 0 }
            if ($clk -le 0 -and $null -ne $s.Speed) { $clk = [int]$s.Speed }
            if ($clk -gt $speedMHz) { $speedMHz = $clk }

            if ($s.Manufacturer) {
                $m = ([string]$s.Manufacturer).Trim()
                if ($m -and ($ignoreMfg -notcontains $m)) {
                    $upper = $m.ToUpperInvariant()
                    if ($mfgMap.ContainsKey($upper)) { $m = $mfgMap[$upper] }
                    elseif ($m -match '^[0-9A-Fa-f]{4}$') { $m = $null }
                    if ($m -and ($mfgs -notcontains $m)) { $mfgs += $m }
                }
            }
        }

        $totalStr = if ($totalBytes -ge 1GB) { "$([Math]::Round($totalBytes / 1GB, 0)) GB" } else { "$([Math]::Round($totalBytes / 1MB, 0)) MB" }
        $layoutStr = if ($sticks.Count -gt 1) {
            if ($allSameLabel -and $stickLabels[0] -notmatch 'MB$') { "($($sticks.Count)x$($stickLabels[0]) GB)" }
            elseif ($stickLabels[0] -notmatch 'MB$') { "(" + ($stickLabels -join '+') + " GB)" }
            else { "($($sticks.Count) modül)" }
        } else { $null }

        $parts = @($totalStr)
        if ($layoutStr) { $parts += $layoutStr }
        if ($ddrType) { $parts += $ddrType }
        if ($speedMHz -gt 0) { $parts += "@ $speedMHz MHz" }

        $line = $parts -join ' '
        if ($mfgs.Count -gt 0) { $line += " - " + ($mfgs -join '/') }
        return $line
    } catch {
        return $null
    }
}

function Get-TopMemoryProcesses {
    param([int]$MaxLineWidth = 83)
    try {
        $exclude = @('Idle', 'System', 'Memory Compression', 'Registry', 'Secure System')
        $map = @{}
        $procs = [System.Diagnostics.Process]::GetProcesses()
        foreach ($p in $procs) {
            try {
                $name = $p.ProcessName
                if ($name -and ($exclude -notcontains $name)) {
                    $ws = $p.WorkingSet64
                    if ($ws -gt 0) {
                        $map[$name] = [double]$map[$name] + $ws
                    }
                }
            } catch {} finally {
                $p.Dispose()
            }
        }
        if ($map.Count -eq 0) { return $null }

        $top = @(
            @{ Name = $null; Bytes = [double]0 },
            @{ Name = $null; Bytes = [double]0 },
            @{ Name = $null; Bytes = [double]0 }
        )
        foreach ($k in $map.Keys) {
            $v = $map[$k]
            if ($v -gt $top[0].Bytes) {
                $top[2] = $top[1]; $top[1] = $top[0]; $top[0] = @{ Name = $k; Bytes = $v }
            } elseif ($v -gt $top[1].Bytes) {
                $top[2] = $top[1]; $top[1] = @{ Name = $k; Bytes = $v }
            } elseif ($v -gt $top[2].Bytes) {
                $top[2] = @{ Name = $k; Bytes = $v }
            }
        }

        $inv = [System.Globalization.CultureInfo]::InvariantCulture
        $items = @()
        foreach ($entry in $top) {
            if (-not $entry.Name) { continue }
            $bytes = $entry.Bytes
            $sizeStr = if ($bytes -ge 1GB) {
                ([Math]::Round($bytes / 1GB, 1)).ToString('0.0', $inv) + ' GB'
            } else {
                ([Math]::Round($bytes / 1MB, 0)).ToString('0', $inv) + ' MB'
            }
            $pname = $entry.Name
            if ($pname.Length -gt 18) { $pname = $pname.Substring(0, 15) + '...' }
            $items += "$pname ($sizeStr)"
        }
        if ($items.Count -eq 0) { return $null }

        $line = $items -join ' | '
        while ($line.Length -gt $MaxLineWidth -and $items.Count -gt 1) {
            $items = $items[0..($items.Count - 2)]
            $line = $items -join ' | '
        }
        return $line
    } catch {
        return $null
    }
}

function Format-RAMBar {
    param([int]$Percent, [int]$Length = 20)
    $filledCount = [Math]::Round(($Percent / 100) * $Length)
    if ($filledCount -gt $Length) { $filledCount = $Length }
    if ($filledCount -lt 0) { $filledCount = 0 }
    $emptyCount = $Length - $filledCount
    $bar = ("#" * $filledCount) + ("-" * $emptyCount)
    $pctStr = "$Percent%".PadLeft(4)
    return "[$bar] $pctStr"
}

$ramBefore = Get-RAMInfo

if (-not $Silent) {
    $hwInfo = Get-RAMHardwareInfo
    $topProcs = Get-TopMemoryProcesses

    Write-Host "  [*] Sistem & RAM Durumu:" -ForegroundColor White
    if ($hwInfo) {
        Write-Host "  Donanım : " -NoNewline -ForegroundColor Gray
        Write-Host $hwInfo -ForegroundColor Cyan
    }
    if ($topProcs) {
        Write-Host "  En Çok  : " -NoNewline -ForegroundColor Gray
        Write-Host $topProcs -ForegroundColor DarkGray
    }
    if ($ramBefore) {
        $barBefore = Format-RAMBar -Percent $ramBefore.Percent
        Write-Host "  Önce    : " -NoNewline -ForegroundColor Gray
        Write-Host $barBefore -NoNewline -ForegroundColor Yellow
        Write-Host "  ($($ramBefore.UsedGB) GB / $($ramBefore.TotalGB) GB)" -ForegroundColor Gray
    }
    Write-Host ""
    Write-Host "  [*] Optimizasyon İşlemleri:" -ForegroundColor White
}

# ============================================================
# BÖLÜM 6: Güvenli Temizlik & Optimizasyon Adımları
# ============================================================
function Execute-Step {
    param(
        [string]$Title,
        [scriptblock]$Action
    )

    $paddedTitle = $Title.PadRight(36)

    if ($Silent) {
        try { $null = & $Action } catch {}
        return
    }

    $spinner = @('-', '\', '|', '/')
    for ($i = 0; $i -lt 6; $i++) {
        $char = $spinner[$i % $spinner.Length]
        Write-Host -NoNewline "`r  [$char] $paddedTitle..." -ForegroundColor Cyan
        Start-Sleep -Milliseconds 25
    }

    $extraInfo = ""
    try {
        $res = & $Action
        if ($res -and $res.Detail) {
            $extraInfo = "  " + $res.Detail
        }
    } catch {
        $extraInfo = " (Hata)"
    }

    Write-Host "`r  [OK] " -NoNewline -ForegroundColor Green
    Write-Host "$paddedTitle" -NoNewline -ForegroundColor White
    if ($extraInfo) {
        Write-Host $extraInfo -ForegroundColor DarkGray
    } else {
        Write-Host ""
    }
    Start-Sleep -Milliseconds 30
}

[int64]$totalDiskFreedBytes = 0

# 1. DNS Flush
Execute-Step -Title "DNS Ağ Önbelleği Temizliği" -Action {
    ipconfig /flushdns *>$null
    return @{ Detail = "(Sıfırlandı)" }
}

# 2. Temp Dosyaları Temizliği (Hızlı & Reparse-Safe C# Motoru)
Execute-Step -Title "Geçici Dosyalar Temizliği" -Action {
    [int64]$freed = 0
    $tempPaths = @(
        [System.IO.Path]::GetTempPath(),
        (Join-Path $env:SystemRoot 'Temp')
    )
    foreach ($p in $tempPaths) {
        $freed += [StorageHelper]::CleanDirectory($p, 0, $true)
    }
    $script:totalDiskFreedBytes += $freed

    if ($freed -gt 0) {
        return @{ Detail = "(+$(Format-ByteSize $freed) Disk Alanı)" }
    } else {
        return @{ Detail = "(Temiz)" }
    }
}

# 3. DirectX & GPU Shader Önbelleği Temizliği
Execute-Step -Title "GPU & DirectX Shader Önbelleği" -Action {
    [int64]$freed = 0
    $shaderPaths = @(
        (Join-Path $env:LOCALAPPDATA 'D3DSCache'),
        (Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache'),
        (Join-Path $env:LOCALAPPDATA 'NVIDIA\GLCache'),
        (Join-Path $env:USERPROFILE 'AppData\LocalLow\NVIDIA\PerDriverVersion\DXCache'),
        (Join-Path $env:LOCALAPPDATA 'AMD\DxCache'),
        (Join-Path $env:LOCALAPPDATA 'AMD\GLCache'),
        (Join-Path $env:LOCALAPPDATA 'AMD\DxcCache'),
        (Join-Path $env:USERPROFILE 'AppData\LocalLow\Intel\ShaderCache')
    )
    foreach ($p in $shaderPaths) {
        $freed += [StorageHelper]::CleanDirectory($p, 0, $true)
    }
    $script:totalDiskFreedBytes += $freed

    if ($freed -gt 0) {
        return @{ Detail = "(+$(Format-ByteSize $freed) Disk Alanı)" }
    } else {
        return @{ Detail = "(Temiz)" }
    }
}

# 4. Windows Update İndirme Kalıntıları (Yeniden başlatma / aktif BITS korumalı)
Execute-Step -Title "Windows Update Kalıntı Temizliği" -Action {
    $wuPendingReboot = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
                       (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
    if ($wuPendingReboot) {
        return @{ Detail = "(Atlandı - Yeniden başlatma bekliyor)" }
    }

    $wuActiveBits = $false
    try {
        Add-Type -AssemblyName System.ServiceProcess -ErrorAction Stop
        $bitsSvc = [System.ServiceProcess.ServiceController]::new('BITS')
        if ($bitsSvc.Status -eq [System.ServiceProcess.ServiceControllerStatus]::Running) {
            $jobs = Get-BitsTransfer -AllUsers -ErrorAction Stop
            foreach ($j in $jobs) {
                if ($j.JobState -eq 'Transferring' -or $j.JobState -eq 'Connecting') {
                    $wuActiveBits = $true
                    break
                }
            }
        }
        $bitsSvc.Dispose()
    } catch {}

    if ($wuActiveBits) {
        return @{ Detail = "(Atlandı - İndirme aktif)" }
    }

    $wuDownload = Join-Path $env:SystemRoot 'SoftwareDistribution\Download'
    [int64]$freed = [StorageHelper]::CleanDirectory($wuDownload, 24, $true)
    $script:totalDiskFreedBytes += $freed

    if ($freed -gt 0) {
        return @{ Detail = "(+$(Format-ByteSize $freed) Disk Alanı)" }
    } else {
        return @{ Detail = "(Temiz)" }
    }
}

# 5. Çökme Dökümleri & Windows Hata Raporları (WER)
Execute-Step -Title "Çökme Dökümleri & WER Raporları" -Action {
    [int64]$freed = 0
    $werPaths = @(
        (Join-Path $env:LOCALAPPDATA 'CrashDumps'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\WER\ReportArchive'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\WER\ReportQueue'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportArchive'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportQueue')
    )
    foreach ($p in $werPaths) {
        $freed += [StorageHelper]::CleanDirectory($p, 0, $true)
    }
    $script:totalDiskFreedBytes += $freed

    if ($freed -gt 0) {
        return @{ Detail = "(+$(Format-ByteSize $freed) Disk Alanı)" }
    } else {
        return @{ Detail = "(Temiz)" }
    }
}

# 6. Geri Dönüşüm Kutusu (Varsayılan çalıştırmada veri kaybını önlemek için korumalıdır; --deep ile boşaltılır)
if ($DeepClean) {
    Execute-Step -Title "Geri Dönüşüm Kutusu Temizliği" -Action {
        [int64]$freed = [StorageHelper]::EmptyRecycleBinSilent()
        $script:totalDiskFreedBytes += $freed

        if ($freed -gt 0) {
            return @{ Detail = "(+$(Format-ByteSize $freed) Disk Alanı)" }
        } else {
            return @{ Detail = "(Boş)" }
        }
    }
}

# 7. Pano (Clipboard) Hafızası
Execute-Step -Title "Pano (Clipboard) Hafızası" -Action {
    try {
        cmd /c "echo off | clip" *>$null
    } catch {}
    return @{ Detail = "(Boşaltıldı)" }
}

# 8. RAM Standby List & Önbellek Purge (Orijinal v1.1.0 NT Çekirdek Motoru)
Execute-Step -Title "RAM Standby List & Önbellek Purge" -Action {
    [MemoryCleaner]::ClearAll() | Out-Null
    return @{ Detail = "(Tamamlandı)" }
}

# Geri Dönüşüm Kutusu Bilgilendirmesi (Yalnızca -DeepClean kapalıysa ve içinde dosya varsa)
if (-not $Silent -and -not $DeepClean) {
    try {
        $rbInfo = [StorageHelper]::QueryRecycleBin()
        if ($rbInfo.i64NumItems -gt 0 -and $rbInfo.i64Size -gt 0) {
            $rbTitle = "Geri Dönüşüm Kutusu".PadRight(37)
            $rbSizeStr = Format-ByteSize ([double]$rbInfo.i64Size)
            Write-Host "  [i] " -NoNewline -ForegroundColor Cyan
            Write-Host "$rbTitle" -NoNewline -ForegroundColor Gray
            Write-Host "  ($rbSizeStr bekliyor - boşaltmak için: --deep)" -ForegroundColor DarkGray
        }
    } catch {}
}

# ============================================================
# BÖLÜM 7: Sonuç Raporu & Kapanış
# ============================================================
$ramAfter = Get-RAMInfo
$freedMB = 0
$freedGB = 0
if ($ramBefore -and $ramAfter) {
    $freedMB = $ramAfter.FreeMB - $ramBefore.FreeMB
    $freedGB = [Math]::Round($freedMB / 1024, 1)
}

$diskFreedStr = if ($totalDiskFreedBytes -gt 0) { Format-ByteSize ([double]$totalDiskFreedBytes) } else { $null }

if (-not $Silent) {
    Write-Host ""
    Write-Host "  [*] Sonuç:" -ForegroundColor White
    if ($ramAfter) {
        $barAfter = Format-RAMBar -Percent $ramAfter.Percent
        Write-Host "  Sonra   : " -NoNewline -ForegroundColor Gray
        Write-Host $barAfter -NoNewline -ForegroundColor Green
        Write-Host "  ($($ramAfter.UsedGB) GB / $($ramAfter.TotalGB) GB)" -ForegroundColor Gray
    }
    Write-Host ""
    Write-Host "  ═════════════════════════════════════════════════════════════════════════════════════════════" -ForegroundColor DarkGray

    $ramSummary = if ($freedGB -gt 0) {
        "+$freedGB GB RAM Serbest Bırakıldı"
    } elseif ($freedMB -gt 0) {
        "+$freedMB MB RAM Serbest Bırakıldı"
    } else {
        "Tüm RAM Önbelleği Boşaltıldı"
    }

    if ($diskFreedStr) {
        Write-Host "  [+] $ramSummary  |  +$diskFreedStr Disk Alanı Açıldı" -ForegroundColor Green
    } else {
        Write-Host "  [+] $ramSummary  |  Sistem Yüksek Performansa Hazır" -ForegroundColor Green
    }

    Write-Host "  ═════════════════════════════════════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
    Write-Host ""
}

# Windows Masaüstü Bildirimi (Toast/Balloon)
try {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    $notify = New-Object System.Windows.Forms.NotifyIcon
    $notify.Icon = [System.Drawing.SystemIcons]::Information
    $notify.BalloonTipTitle = "RAMCleaner"
    $ramToast = if ($freedGB -gt 0) {
        "+$freedGB GB RAM serbest bırakıldı"
    } elseif ($freedMB -gt 0) {
        "+$freedMB MB RAM serbest bırakıldı"
    } else {
        "RAM önbelleği temizlendi"
    }
    if ($diskFreedStr) {
        $notify.BalloonTipText = "Sistem optimize edildi! $ramToast, +$diskFreedStr disk alanı açıldı."
    } else {
        $notify.BalloonTipText = "Sistem optimize edildi! $ramToast."
    }
    $notify.Visible = $true
    $notify.ShowBalloonTip(3000)
    Start-Sleep -Milliseconds 400
    $notify.Dispose()
} catch {}

if (-not $Silent) {
    Write-Host "  Pencere 3 saniye sonra otomatik kapanacak..." -ForegroundColor DarkGray
    Start-Sleep -Seconds 3
}

param(
    [switch]$Silent, [switch]$SkipUpdate, [switch]$DryRun, [switch]$Analyze,
    [switch]$NoMemory, [switch]$EmptyWorkingSets, [switch]$FlushModified,
    [switch]$PreviewTemp, [switch]$CleanTemp,
    [ValidateRange(7,3650)][int]$TempAgeDays = 7,
    [switch]$FlushDns, [switch]$ClearClipboard, [switch]$FunctionsOnly
)
$Version = '1.7.0'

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


$sourceCleaner = @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public class MemoryCleaner {
    [DllImport("ntdll.dll")]
    private static extern uint NtSetSystemInformation(int infoClass, ref int command, int length);
    [DllImport("kernel32.dll")]
    private static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr handle);
    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool LookupPrivilegeValue(string system, string name, out long luid);
    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    private struct TOKEN_PRIVILEGES {
        public int PrivilegeCount;
        public long Luid;
        public int Attributes;
    }
    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool AdjustTokenPrivileges(IntPtr token, bool disable, ref TOKEN_PRIVILEGES state,
        int bufferLength, out TOKEN_PRIVILEGES previous, out int returnLength);
    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool AdjustTokenPrivileges(IntPtr token, bool disable, ref TOKEN_PRIVILEGES state,
        int bufferLength, IntPtr previous, IntPtr returnLength);

    public static uint Execute(int command) {
        if (command < 2 || command > 4) throw new ArgumentOutOfRangeException("command");
        IntPtr token;
        if (!OpenProcessToken(GetCurrentProcess(), 0x0028, out token))
            throw new Win32Exception(Marshal.GetLastWin32Error());
        try {
            TOKEN_PRIVILEGES state = new TOKEN_PRIVILEGES();
            state.PrivilegeCount = 1;
            state.Attributes = 2;
            if (!LookupPrivilegeValue(null, "SeProfileSingleProcessPrivilege", out state.Luid))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            TOKEN_PRIVILEGES previous;
            int returned;
            bool ok = AdjustTokenPrivileges(token, false, ref state, Marshal.SizeOf(state), out previous, out returned);
            int error = Marshal.GetLastWin32Error();
            if (!ok || error != 0) throw new Win32Exception(error);
            try {
                return NtSetSystemInformation(80, ref command, 4);
            } finally {
                if (previous.PrivilegeCount != 0) {
                    bool restored = AdjustTokenPrivileges(token, false, ref previous, 0, IntPtr.Zero, IntPtr.Zero);
                    int restoreError = Marshal.GetLastWin32Error();
                    if (!restored || restoreError != 0) throw new Win32Exception(restoreError);
                }
            }
        } finally { CloseHandle(token); }
    }
}
"@

function Get-CleaningPlan {
    param([switch]$NoMemory, [switch]$EmptyWorkingSets, [switch]$FlushModified,
          [switch]$PreviewTemp, [switch]$CleanTemp, [switch]$FlushDns,
          [switch]$ClearClipboard, [switch]$Silent)
    if ($PreviewTemp -and $CleanTemp) { throw 'Choose only one of PreviewTemp and CleanTemp.' }
    if ($Silent -and ($NoMemory -or $ClearClipboard -or $PreviewTemp -or $CleanTemp -or $FlushDns -or $EmptyWorkingSets -or $FlushModified)) {
        throw 'Silent mode permits standby-only maintenance.'
    }
    if ($NoMemory -and ($EmptyWorkingSets -or $FlushModified)) { throw 'NoMemory conflicts with memory options.' }
    if ($CleanTemp -and (-not $NoMemory -or $FlushDns -or $ClearClipboard)) { throw 'CleanTemp requires NoMemory and no other maintenance.' }
    if (-not $NoMemory) {
        if ($EmptyWorkingSets) { 'WorkingSets' }
        if ($FlushModified) { 'Modified' }
        'Standby'
    }
    if ($PreviewTemp) { 'TempPreview' }
    if ($CleanTemp) { 'TempClean' }
    if ($FlushDns) { 'DNS' }
    if ($ClearClipboard) { 'Clipboard' }
}


function Get-MemoryAssessment {
    param([double]$TotalBytes, [double]$AvailableBytes, [double]$CommittedBytes = -1, [double]$CommitLimit = -1)
    if ($TotalBytes -le 0 -or $AvailableBytes -lt 0 -or $AvailableBytes -gt $TotalBytes) { return $null }
    $commitKnown = $CommittedBytes -ge 0 -and $CommitLimit -gt 0
    $availableRatio = $AvailableBytes / $TotalBytes
    $commitRatio = if ($commitKnown) { $CommittedBytes / $CommitLimit } else { $null }
    $physicalHigh = $AvailableBytes -lt [Math]::Max(512MB, $TotalBytes * 0.05)
    $physicalWatch = $AvailableBytes -lt [Math]::Max(1GB, $TotalBytes * 0.10)
    $state = 'Normal'
    if ($physicalHigh -or ($commitKnown -and $commitRatio -ge 0.90)) { $state = 'High' }
    elseif ($physicalWatch -or ($commitKnown -and $commitRatio -ge 0.80)) { $state = 'Watch' }
    elseif (-not $commitKnown) { $state = 'Unknown' }
    return @{
        TotalMB = [Math]::Round($TotalBytes / 1MB)
        FreeMB = [Math]::Round($AvailableBytes / 1MB)
        Percent = [Math]::Round((1 - $availableRatio) * 100)
        CommitMB = if ($commitKnown) { [Math]::Round($CommittedBytes / 1MB) } else { $null }
        CommitLimitMB = if ($commitKnown) { [Math]::Round($CommitLimit / 1MB) } else { $null }
        CommitPercent = if ($commitKnown) { [Math]::Round($commitRatio * 100) } else { $null }
        State = $state
        PhysicalHigh = $physicalHigh
        CommitKnown = $commitKnown
    }
}

function Get-RAMInfo {
    try {
        $os = Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 5 -ErrorAction Stop
        $memory = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -OperationTimeoutSec 5 -ErrorAction Stop
        if ($null -eq $os.TotalVisibleMemorySize -or $null -eq $memory.AvailableBytes) { return $null }
        $committed = if ($null -ne $memory.CommittedBytes) { [double]$memory.CommittedBytes } else { -1 }
        $limit = if ($null -ne $memory.CommitLimit) { [double]$memory.CommitLimit } else { -1 }
        return Get-MemoryAssessment -TotalBytes ([double]$os.TotalVisibleMemorySize * 1024) -AvailableBytes ([double]$memory.AvailableBytes) -CommittedBytes $committed -CommitLimit $limit
    } catch { return $null }
}

function Write-MemoryAnalysis {
    param($Info)
    Write-Host ''
    Write-Host "  RAMCleaner v$Version | BELLEK ANALİZİ" -ForegroundColor Cyan
    Write-Host '  Salt okunur ölçüm - hiçbir temizleme yapılmadı.' -ForegroundColor DarkGray
    Write-Host '  --------------------------------------------------' -ForegroundColor DarkGray
    if ($null -eq $Info) {
        Write-Host '  [!] Bellek ölçümü alınamadı. Temizlik önerilmiyor.' -ForegroundColor Yellow
        return
    }
    Write-RAMInfo 'Fiziksel RAM' $Info
    if ($Info.CommitKnown) {
        Write-Host "  Ayrılan bellek (commit): $($Info.CommitMB) / $($Info.CommitLimitMB) MB (%$($Info.CommitPercent))" -ForegroundColor Cyan
    } else { Write-Host '  Ayrılan bellek (commit): ölçüm alınamadı.' -ForegroundColor Yellow }
    Write-Host '  Kullanılabilir RAM, geri kazanılabilir önbelleği de içerir.'
    Write-Host '  Commit, RAM + disk destekli bellek taahhüdüdür; RAM kullanımı değildir.'
    switch ($Info.State) {
        'Normal' {
            Write-Host '  [OK] Anlık baskı belirtisi düşük. Temizlik gerekli görünmüyor.' -ForegroundColor Green
        }
        'Watch' {
            Write-Host '  [!] Bellek baskısı ihtimali artıyor. Kullanımı takip edin.' -ForegroundColor Yellow
        }
        'High' {
            Write-Host '  [!] Kullanılabilir RAM az veya commit sınırına yaklaşıldı.' -ForegroundColor Yellow
            Write-Host '      Kullanmadığınız uygulamaları kapatın; gerekirse yeniden ölçün.'
        }
        default {
            Write-Host '  [!] Ölçüm eksik. Baskı hakkında güvenilir karar verilemiyor.' -ForegroundColor Yellow
        }
    }
    Write-Host '  Tek örnek kesin tanı değildir; takılma ve sürekli baskı ayrıca incelenmelidir.' -ForegroundColor DarkGray
    Write-Host '  Önbelleği boşaltmak performansı düşürebilir; commit sorununu çözmez.' -ForegroundColor DarkGray
    Write-Host '  İsteğe bağlı bakım: RAM_Temizle.bat --clean'
    Write-Host ''
}

function Write-RAMInfo {
    param([string]$Label, $Info)
    if ($null -eq $Info) { Write-Host "  $Label : Ölçüm alınamadı." -ForegroundColor Yellow; return }
    $filled = [int][Math]::Round([Math]::Min(100,[Math]::Max(0,$Info.Percent)) / 100 * 20)
    Write-Host "  $Label : [$('#' * $filled)$('-' * (20 - $filled))] $($Info.Percent)% ($($Info.FreeMB) MB kullanılabilir / $($Info.TotalMB) MB)" -ForegroundColor Cyan
}

function Invoke-UpdateNotice {
    try {
        $oldProtocol = [Net.ServicePointManager]::SecurityProtocol
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $request = [Net.HttpWebRequest]::Create('https://api.github.com/repos/brsbrkctn/RAMCleaner/releases/latest')
            $request.UserAgent = 'RAMCleaner-UpdateNotice'
            $request.AllowAutoRedirect = $false
            $request.Timeout = 2000
            $request.ReadWriteTimeout = 2000
            $response = $request.GetResponse()
            try {
                $reader = New-Object IO.StreamReader($response.GetResponseStream())
                try { $release = $reader.ReadToEnd() | ConvertFrom-Json -ErrorAction Stop }
                finally { $reader.Dispose() }
            } finally { $response.Dispose() }
        } finally { [Net.ServicePointManager]::SecurityProtocol = $oldProtocol }
        if ([version]($release.tag_name -replace '^[vV]','') -gt [version]$Version) {
            Write-Host "  [i] Yeni sürüm var: $($release.tag_name). Elle indirin:" -ForegroundColor Yellow
            Write-Host '      https://github.com/brsbrkctn/RAMCleaner/releases'
        } else { Write-Host '  [i] Daha yeni bir sürüm bulunamadı.' -ForegroundColor DarkGray }
    } catch { Write-Host '  [i] Sürüm denetimi yapılamadı; dosyalar değiştirilmedi.' -ForegroundColor DarkGray }
}

function Assert-NoReparsePath {
    param([string]$Path)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (-not $item.PSIsContainer -or $item.PSProvider.Name -ne 'FileSystem') { throw 'Not a filesystem directory.' }
    while ($null -ne $item) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse directory skipped.' }
        $item = $item.Parent
    }
}

function Get-UserTempRoot {
    $actual = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    $expected = [IO.Path]::GetFullPath((Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp')).TrimEnd('\')
    if ($actual -ne $expected) { throw 'Non-standard TEMP path skipped; only LocalAppData\Temp is supported.' }
    return $actual
}

function Invoke-TempMaintenance {
    param([Parameter(Mandatory=$true)][string]$Root,
          [Parameter(Mandatory=$true)][datetime]$Cutoff, [switch]$Delete)
    # Non-recursive: no directories, junction traversal or system temp.
    Assert-NoReparsePath -Path $Root
    $result = @{ Candidates = 0; CandidateBytes = [long]0; Deleted = 0; DeletedBytes = [long]0; Failed = 0 }
    foreach ($file in @(Get-ChildItem -LiteralPath $Root -File -Force -ErrorAction Stop)) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        if ($file.LastWriteTimeUtc -gt $Cutoff) { continue }
        $result.Candidates++
        $result.CandidateBytes += $file.Length
        if ($Delete) {
            try {
                Assert-NoReparsePath -Path $Root
                $current = Get-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
                if ($current.PSIsContainer -or ($current.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                    $current.LastWriteTimeUtc -gt $Cutoff) { throw 'File changed since scan.' }
                $length = $current.Length
                Remove-Item -LiteralPath $current.FullName -ErrorAction Stop
                $result.Deleted++
                $result.DeletedBytes += $length
            } catch { $result.Failed++ }
        }
    }
    return $result
}

function Invoke-Step {
    param([string]$Title,[scriptblock]$Action)
    $ErrorActionPreference = 'Stop'
    try {
        $detail = & $Action
        if (-not $Silent) { Write-Host "  [OK] $Title : $detail" -ForegroundColor Green }
        return $true
    } catch {
        if (-not $Silent) { Write-Host "  [!] $Title : $($_.Exception.Message)" -ForegroundColor Yellow }
        else { [Console]::Error.WriteLine("$Title : $($_.Exception.Message)") }
        return $false
    }
}

function Invoke-NativeMemory {
    param([int]$Command)
    if (-not ('MemoryCleaner' -as [type])) { Add-Type -TypeDefinition $sourceCleaner -ErrorAction Stop }
    $status = [MemoryCleaner]::Execute($Command)
    Confirm-NativeStatus $status
}

function Confirm-NativeStatus {
    param([uint32]$Status)
    if ($Status -ne 0) { throw ('Windows NTSTATUS 0x{0:X8}' -f $Status) }
    return 'Windows işlemi kabul etti.'
}

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        return (New-Object Security.Principal.WindowsPrincipal($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } finally { $identity.Dispose() }
}

if ($FunctionsOnly) { return }
if ($Analyze) {
    if ($Silent -or $NoMemory -or $EmptyWorkingSets -or $FlushModified -or $PreviewTemp -or $CleanTemp -or $FlushDns -or $ClearClipboard) {
        Write-Error 'Analyze cannot be combined with maintenance options.'
        exit 2
    }
    if ($DryRun) { Write-Output 'DRY RUN: Analysis (read-only)'; exit 0 }
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    Write-MemoryAnalysis (Get-RAMInfo)
    exit 0
}
try {
    $plan = @(Get-CleaningPlan -NoMemory:$NoMemory -EmptyWorkingSets:$EmptyWorkingSets -FlushModified:$FlushModified -PreviewTemp:$PreviewTemp -CleanTemp:$CleanTemp -FlushDns:$FlushDns -ClearClipboard:$ClearClipboard -Silent:$Silent)
} catch { Write-Error $_; exit 2 }

if ($DryRun) {
    Write-Output "DRY RUN: $($plan -join ', ')"
    exit 0
}
# Never delete from a user-writable directory with elevated permissions.
if ($CleanTemp -and (Test-Admin)) {
    Write-Error 'Use CleanTemp with NoMemory in a normal, non-administrator PowerShell window.'
    exit 2
}

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
if (-not $Silent) {
    try {
        $Host.UI.RawUI.BackgroundColor = 'Black'
        $Host.UI.RawUI.ForegroundColor = 'White'
        $Host.UI.RawUI.WindowTitle = "RAMCleaner v$Version"
        Add-Type -TypeDefinition $sourceFont -ErrorAction Stop
        [ConsoleFontManager]::SetBalancedFont()
        [ConsoleFontManager]::DisableQuickEdit()
        Clear-Host
    } catch {}
    Write-Host ""
    Write-Host "  ██████╗   █████╗  ███╗   ███╗     ██████╗ ██╗     ███████╗  █████╗  ███╗   ██╗ ███████╗ ██████╗ " -ForegroundColor Cyan
    Write-Host "  ██╔══██╗ ██╔══██╗ ████╗ ████║    ██╔════╝ ██║     ██╔════╝ ██╔══██╗ ████╗  ██║ ██╔════╝ ██╔══██╗" -ForegroundColor Cyan
    Write-Host "  ██████╔╝ ███████║ ██╔████╔██║    ██║      ██║     █████╗   ███████║ ██╔██╗ ██║ █████╗   ██████╔╝" -ForegroundColor Cyan
    Write-Host "  ██╔══██╗ ██╔══██╗ ██║╚██╔╝██║    ██║      ██║     ██╔══╝   ██╔══██╗ ██║╚██╗██║ ██╔══╝   ██╔══██╗" -ForegroundColor Cyan
    Write-Host "  ██║  ██║ ██║  ██║ ██║ ╚═╝ ██║    ╚██████╗ ███████╗███████╗ ██║  ██║ ██║ ╚████║ ███████╗ ██║  ██║" -ForegroundColor Cyan
    Write-Host "  ╚═╝  ╚═╝ ╚═╝  ╚═╝ ╚═╝     ╚═╝     ╚═════╝ ╚══════╝╚══════╝ ╚═╝  ╚═╝ ╚═╝  ╚═══╝ ╚══════╝ ╚═╝  ╚═╝" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "         B E L L E K   B A K I M I" -ForegroundColor Yellow
    Write-Host "                                   v$Version" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  [i] Barış Berke Çetin 2026  |  github.com/brsbrkctn" -ForegroundColor DarkGray
    Write-Host "  ─────────────────────────────────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
    Write-Host ""
}

if (-not $Silent -and -not $SkipUpdate) { Invoke-UpdateNotice }
$ramBefore = Get-RAMInfo
if (-not $Silent) { Write-RAMInfo 'Önce' $ramBefore }
$success = $true
foreach ($operation in $plan) {
    $step = switch ($operation) {
        'WorkingSets' { Invoke-Step 'Çalışma kümeleri' { Invoke-NativeMemory 2 } }
        'Modified'    { Invoke-Step 'Modified list' { Invoke-NativeMemory 3 } }
        'Standby'     { Invoke-Step 'Standby list' { Invoke-NativeMemory 4 } }
        'TempPreview' { Invoke-Step 'Geçici dosya önizleme' {
            $r = Invoke-TempMaintenance -Root (Get-UserTempRoot) -Cutoff ([datetime]::UtcNow.AddDays(-$TempAgeDays))
            "$($r.Candidates) dosya, $($r.CandidateBytes) bayt; silinmedi."
        } }
        'TempClean' { Invoke-Step 'Geçici dosyalar' {
            $r = Invoke-TempMaintenance -Root (Get-UserTempRoot) -Cutoff ([datetime]::UtcNow.AddDays(-$TempAgeDays)) -Delete
            $detail = "$($r.Deleted) dosya silindi ($($r.DeletedBytes) mantıksal bayt); $($r.Failed) başarısız."
            if ($r.Failed -gt 0) { throw $detail }
            $detail
        } }
        'DNS' { Invoke-Step 'DNS' {
            & "$env:SystemRoot\System32\ipconfig.exe" /flushdns | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "ipconfig exit code $LASTEXITCODE" }
            'DNS çözümleyici önbelleği sıfırlandı.'
        } }
        'Clipboard' { Invoke-Step 'Pano' {
            Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
            [System.Windows.Forms.Clipboard]::Clear()
            'Pano boşaltıldı.'
        } }
    }
    if (-not $step) { $success = $false }
}
$ramAfter = Get-RAMInfo
if (-not $Silent) {
    Write-RAMInfo 'Sonra' $ramAfter
    if ($ramBefore -and $ramAfter) {
        Write-Host "  [i] Kullanılabilir bellek farkı: $($ramAfter.FreeMB - $ramBefore.FreeMB) MB."
        Write-Host '      Anlık sistem ölçümüdür; hız veya FPS kazancını göstermez.' -ForegroundColor DarkGray
    }
    if ($success) { Write-Host '  [OK] Seçilen işlemler tamamlandı.' -ForegroundColor Green }
    else { Write-Host '  [!] Bir veya daha fazla işlem başarısız.' -ForegroundColor Yellow }
}
# Preserve a brief result window for double-click users; never claim a speed gain.
if (-not $Silent) {
    Start-Sleep -Seconds 3
} else {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $notify = New-Object System.Windows.Forms.NotifyIcon
        try {
            $notify.Icon = [System.Drawing.SystemIcons]::Information
            $notify.BalloonTipTitle = 'RAMCleaner'
            if ($success) { $notify.BalloonTipText = 'Standby işlemi tamamlandı.' }
            else { $notify.BalloonTipText = 'Standby işlemi başarısız. Görev sonucunu kontrol edin.' }
            $notify.Visible = $true
            $notify.ShowBalloonTip(3000)
            Start-Sleep -Milliseconds 400
        } finally { $notify.Dispose() }
    } catch {}
}
if ($success) { exit 0 } else { exit 1 }

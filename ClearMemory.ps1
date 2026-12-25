param(
    [switch]$Silent, [switch]$SkipUpdate, [switch]$DryRun, [switch]$Analyze, [switch]$Auto, [switch]$AutoElevated, [switch]$ActivePayload, [switch]$ParentOwnsCountdown, [switch]$SetupLauncher, [switch]$CheckUpdate, [switch]$InstallUpdate,
    [switch]$NoMemory, [switch]$EmptyWorkingSets, [switch]$FlushModified,
    [switch]$PreviewTemp, [switch]$CleanTemp,
    [ValidateRange(7,3650)][int]$TempAgeDays = 7,
    [switch]$FlushDns, [switch]$ClearClipboard, [switch]$FunctionsOnly
)
$Version = '1.7.2'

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
        $info = Get-MemoryAssessment -TotalBytes ([double]$os.TotalVisibleMemorySize * 1024) -AvailableBytes ([double]$memory.AvailableBytes) -CommittedBytes $committed -CommitLimit $limit
        if ($null -ne $info) {
            $parts = @($memory.StandbyCacheCoreBytes, $memory.StandbyCacheNormalPriorityBytes, $memory.StandbyCacheReserveBytes)
            $info.StandbyBytes = $null
            if (@($parts | Where-Object { $null -ne $_ -and $_ -ge 0 }).Count -eq 3) {
                $info.StandbyBytes = [double]$parts[0]+[double]$parts[1]+[double]$parts[2]
            }
        }
        return $info
    } catch { return $null }
}


function Get-ReadOnlyHardware {
    try {
        $modules = @(Get-CimInstance Win32_PhysicalMemory -Property Capacity,SMBIOSMemoryType,ConfiguredClockSpeed -OperationTimeoutSec 5 -ErrorAction Stop)
        if ($modules.Count -eq 0) { return $null }
        $types = @{ 20='DDR';21='DDR2';24='DDR3';26='DDR4';27='LPDDR';28='LPDDR2';29='LPDDR3';30='LPDDR4';34='DDR5';35='LPDDR5' }
        $rows = foreach ($m in $modules) {
            if ($m.Capacity -gt 0) {
                $kind = if ($types.ContainsKey([int]$m.SMBIOSMemoryType)) { $types[[int]$m.SMBIOSMemoryType] } else { 'Tür bilinmiyor' }
                $speed = if ($m.ConfiguredClockSpeed -gt 0) { "$($m.ConfiguredClockSpeed) MT/s" } else { 'Hız bilinmiyor' }
                "$([Math]::Round($m.Capacity / 1GB,1)) GB $kind ($speed)"
            }
        }
        return @($rows)
    } catch { return $null }
}

function Get-TopPrivateBytes {
    $totals = @{}
    try {
        foreach ($process in [Diagnostics.Process]::GetProcesses()) {
            try {
                $name = $process.ProcessName
                $bytes = $process.PrivateMemorySize64
                if ($name -and $bytes -gt 0 -and $name -notin @('Idle','System','Memory Compression','Registry','Secure System')) {
                    $totals[$name] = [double]$totals[$name] + $bytes
                }
            } catch {} finally { $process.Dispose() }
        }
        return @($totals.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 3)
    } catch { return @() }
}


# Read-only Shell API: no empty-recycle-bin entry point is imported.
$sourceRecycleQuery = @"
using System;
using System.Runtime.InteropServices;
public static class RecycleBinQuery {
    [StructLayout(LayoutKind.Sequential)]
    public struct Info { public int Size; public long Bytes; public long Items; }
    [DllImport("shell32.dll", CharSet=CharSet.Unicode)]
    private static extern int SHQueryRecycleBin(string root, ref Info info);
    public static Info Read() {
        Info data=new Info();
        data.Size=Marshal.SizeOf(typeof(Info));
        int hr=SHQueryRecycleBin(null,ref data);
        if(hr!=0) throw new COMException("Recycle bin query failed",hr);
        if(data.Bytes<0 || data.Items<0) throw new InvalidOperationException();
        return data;
    }
}
"@
function Get-RecycleSummary {
    try {
        if (-not ('RecycleBinQuery' -as [type])) { Add-Type -TypeDefinition $sourceRecycleQuery -ErrorAction Stop }
        $r=[RecycleBinQuery]::Read()
        return @{Files=[long]$r.Items;Bytes=[long]$r.Bytes}
    } catch { return $null }
}

function Format-ByteSize {
    param([double]$Bytes)
    $inv=[Globalization.CultureInfo]::InvariantCulture
    if ($Bytes -lt 0) { return 'Ölçülemedi' }
    if ($Bytes -ge 1GB) { return (($Bytes/1GB).ToString('0.00',$inv)+' GB') }
    if ($Bytes -ge 1MB) { return (($Bytes/1MB).ToString('0.0',$inv)+' MB') }
    if ($Bytes -ge 1KB) { return (($Bytes/1KB).ToString('0',$inv)+' KB') }
    return ($Bytes.ToString('0',$inv)+' B')
}

# Lazy, bounded enumeration of metadata only; never read file contents.
function Get-CacheFootprint {
    param([string[]]$Roots,[ValidateRange(1,10000)][int]$MaxEntries=1200,
        [ValidateRange(1,5000)][int]$MaxMilliseconds=300,
        [switch]$DirectOnly,[datetime]$OlderThan=[datetime]::MaxValue)
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $result=@{Bytes=[long]0;Files=[long]0;Entries=0;Partial=$false;Found=$false}
    $stack=New-Object 'System.Collections.Generic.Stack[string]'
    foreach($root in $Roots) {
        try {
            if ([string]::IsNullOrWhiteSpace($root)) { $result.Partial=$true;continue }
            $item=Get-Item -LiteralPath $root -Force -ErrorAction Stop
            if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $result.Partial=$true;continue }
            Assert-NoReparsePath $item.FullName
            $stack.Push($item.FullName)
            $result.Found=$true
        } catch [System.Management.Automation.ItemNotFoundException] {} catch { $result.Partial=$true }
    }
    while($stack.Count -gt 0) {
        if($clock.ElapsedMilliseconds -ge $MaxMilliseconds -or $result.Entries -ge $MaxEntries) { $result.Partial=$true;break }
        $dir=$stack.Pop()
        $iterator=$null
        try {
            Assert-NoReparsePath $dir
            $iterator=[IO.Directory]::EnumerateFileSystemEntries($dir).GetEnumerator()
            while($iterator.MoveNext()) {
                if($clock.ElapsedMilliseconds -ge $MaxMilliseconds -or $result.Entries -ge $MaxEntries) { $result.Partial=$true;break }
                $result.Entries++
                try {
                    $info=Get-Item -LiteralPath $iterator.Current -Force -ErrorAction Stop
                    if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { $result.Partial=$true;continue }
                    if ($info.PSIsContainer) { if(-not $DirectOnly) { $stack.Push($info.FullName) } }
                    elseif ($info.LastWriteTimeUtc -lt $OlderThan) { $result.Files++;$result.Bytes+=[long]$info.Length }
                } catch { $result.Partial=$true }
            }
        } catch { $result.Partial=$true }
        finally { if($iterator -is [IDisposable]) { $iterator.Dispose() } }
        if($result.Entries -ge $MaxEntries -or $clock.ElapsedMilliseconds -ge $MaxMilliseconds) { $result.Partial=$true;break }
    }
    return $result
}

function Format-CacheFootprint {
    param($Result)
    if($null -eq $Result) { return 'Ölçülemedi' }
    if(-not $Result.Found) { if($Result.Partial) { return 'Ölçülemedi' }; return 'Bulunamadı' }
    $value=Format-ByteSize $Result.Bytes
    if($Result.Partial) { return "En az $value (kısmi tarama)" }
    return "$value / $($Result.Files) dosya"
}

function Format-TopProcesses {
    param($Items,[int]$MaxWidth=47)
    $parts=@()
    foreach($row in @($Items)) {
        if($null -eq $row -or -not $row.Key -or $row.Value -le 0) { continue }
        $name=[string]$row.Key -replace '[\x00-\x1F\x7F]','?'
        if($name.Length -gt 16) { $name=$name.Substring(0,13)+'...' }
        $parts+=("$name ("+(Format-ByteSize $row.Value)+")")
    }
    if($parts.Count -eq 0) { return 'Ölçülemedi' }
    $lines=@();$line=''
    foreach($part in $parts) {
        $next=if($line){"$line | $part"}else{$part}
        if($line -and $next.Length -gt $MaxWidth) { $lines+=$line;$line=$part } else { $line=$next }
    }
    if($line) { $lines+=$line }
    return $lines
}

function Get-ClassicDiagnostics {
    $local=[Environment]::GetFolderPath('LocalApplicationData')
    $userTemp=$null
    try { $userTemp=Get-UserTempRoot } catch {}
    $temp=if($userTemp) { Get-CacheFootprint @($userTemp) -DirectOnly -OlderThan ([datetime]::UtcNow.AddDays(-7)) } else {$null}
    $update=Get-CacheFootprint @((Join-Path $env:SystemRoot 'SoftwareDistribution\Download'))
    $gpu=Get-CacheFootprint @((Join-Path $local 'D3DSCache'),(Join-Path $local 'NVIDIA\DXCache'),(Join-Path $local 'NVIDIA\GLCache'),(Join-Path $local 'AMD\DxCache'),(Join-Path $local 'AMD\GLCache'),(Join-Path $local 'AMD\DxcCache'))
    $wer=Get-CacheFootprint @((Join-Path $local 'CrashDumps'),(Join-Path $local 'Microsoft\Windows\WER\ReportArchive'),(Join-Path $local 'Microsoft\Windows\WER\ReportQueue'))
    $pending=$false
    try { $pending=(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') } catch {}
    return @{Hardware=@(Get-ReadOnlyHardware);Top=@(Get-TopPrivateBytes);Temp=$temp;Update=$update;GPU=$gpu;WER=$wer;Recycle=(Get-RecycleSummary);PendingReboot=$pending}
}


function Get-ConsoleWidth {
    if ([Console]::IsOutputRedirected) { return 100 }
    try { return [Math]::Max(40,$Host.UI.RawUI.WindowSize.Width) } catch { return 100 }
}
function Write-ClassicRow {
    param([string]$Label,[string]$Text,[ConsoleColor]$Color='Gray',[int]$Width=(Get-ConsoleWidth))
    $prefix='  '+$Label.PadRight(26)+' : '
    $available=[Math]::Max(9,$Width-$prefix.Length-1)
    $rest=$Text
    do {
        $len=[Math]::Min($available,$rest.Length)
        if ($rest.Length -gt $len) {
            $split=$rest.LastIndexOf(' ',$len-1)
            if ($split -gt 0) { $len=$split }
        }
        Write-Host $prefix -NoNewline -ForegroundColor Gray
        Write-Host $rest.Substring(0,$len) -ForegroundColor $Color
        $rest=$rest.Substring($len).TrimStart()
        $prefix=' '*$prefix.Length
    } while($rest.Length -gt 0)
}
function Write-ClosingCountdown {
    param([ValidateRange(1,10)][int]$Seconds=8,[scriptblock]$Delay={param($n) Start-Sleep -Seconds $n},[switch]$Force)
    if(-not $Force -and ([Console]::IsOutputRedirected -or [Console]::IsInputRedirected)) { return }
    Write-Host ''
    for($n=$Seconds;$n -gt 0;$n--) {
        Write-Host ([string][char]13+"  Pencere $n saniye sonra otomatik kapanacak... ") -NoNewline -ForegroundColor DarkGray
        & $Delay 1
    }
    Write-Host ''
}

function Write-ClassicHeader {
    try {
        $Host.UI.RawUI.BackgroundColor = 'Black'
        $Host.UI.RawUI.ForegroundColor = 'White'
        $Host.UI.RawUI.WindowTitle = "RAMCleaner v$Version"
        if (-not ("ConsoleFontManager" -as [type])) { Add-Type -TypeDefinition $sourceFont -ErrorAction Stop }
        [ConsoleFontManager]::SetBalancedFont()
        [ConsoleFontManager]::DisableQuickEdit()
        Clear-Host
    } catch {}
    Write-Host ""
    if ((Get-ConsoleWidth) -ge 100) {
        Write-Host "  ██████╗   █████╗  ███╗   ███╗     ██████╗ ██╗     ███████╗  █████╗  ███╗   ██╗ ███████╗ ██████╗ " -ForegroundColor Cyan
        Write-Host "  ██╔══██╗ ██╔══██╗ ████╗ ████║    ██╔════╝ ██║     ██╔════╝ ██╔══██╗ ████╗  ██║ ██╔════╝ ██╔══██╗" -ForegroundColor Cyan
        Write-Host "  ██████╔╝ ███████║ ██╔████╔██║    ██║      ██║     █████╗   ███████║ ██╔██╗ ██║ █████╗   ██████╔╝" -ForegroundColor Cyan
        Write-Host "  ██╔══██╗ ██╔══██╗ ██║╚██╔╝██║    ██║      ██║     ██╔══╝   ██╔══██╗ ██║╚██╗██║ ██╔══╝   ██╔══██╗" -ForegroundColor Cyan
        Write-Host "  ██║  ██║ ██║  ██║ ██║ ╚═╝ ██║    ╚██████╗ ███████╗███████╗ ██║  ██║ ██║ ╚████║ ███████╗ ██║  ██║" -ForegroundColor Cyan
        Write-Host "  ╚═╝  ╚═╝ ╚═╝  ╚═╝ ╚═╝     ╚═╝     ╚═════╝ ╚══════╝╚══════╝ ╚═╝  ╚═╝ ╚═╝  ╚═══╝ ╚══════╝ ╚═╝  ╚═╝" -ForegroundColor Cyan
    } else {
        Write-Host "  ####   ###  #   #      #### #     #####  ###  #   # ##### #### " -ForegroundColor Cyan
        Write-Host "  #   # #   # ## ##      #    #     #     #   # ##  # #     #   #" -ForegroundColor Cyan
        Write-Host "  ####  ##### # # #      #    #     ####  ##### # # # ####  #### " -ForegroundColor Cyan
        Write-Host "  #  #  #   # #   #      #    #     #     #   # #  ## #     #  # " -ForegroundColor Cyan
        Write-Host "  #   # #   # #   #      #### ##### ##### #   # #   # ##### #   #" -ForegroundColor Cyan
    }
    Write-Host ""
    Write-Host "         B E L L E K   B A K I M I" -ForegroundColor Yellow
    Write-Host "                                   v$Version" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  [i] Barış Berke Çetin 2026  |  github.com/brsbrkctn" -ForegroundColor DarkGray
    Write-Host ("  "+("─" * [Math]::Min(93,((Get-ConsoleWidth)-3)))) -ForegroundColor DarkGray
    Write-Host ""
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
    $hardware = @(Get-ReadOnlyHardware)
    if ($hardware -and $hardware.Count -gt 0) { Write-Host "  RAM modülleri: $($hardware -join ' + ')" }
    else { Write-Host '  RAM modülü bilgisi alınamadı.' -ForegroundColor DarkGray }
    $top = @(Get-TopPrivateBytes)
    if ($top.Count -gt 0) {
        Write-Host '  En yüksek özel bellekli işlemler (commit; fiziksel RAM değildir):' -ForegroundColor Cyan
        foreach ($row in $top) { Write-Host ("    {0}: {1} MB" -f $row.Key,[Math]::Round($row.Value / 1MB)) }
    }
    Write-Host '  İsteğe bağlı bakım: RAM_Temizle.bat --clean'
    Write-Host '  Sürüm kontrolü: RAM_Temizle.bat --check-update'
    Write-Host ''
}

function Write-RAMInfo {
    param([string]$Label, $Info)
    if ($null -eq $Info) { Write-Host "  $Label : Ölçüm alınamadı." -ForegroundColor Yellow; return }
    $filled = [int][Math]::Round([Math]::Min(100,[Math]::Max(0,$Info.Percent)) / 100 * 20)
    Write-Host "  $Label : [$('#' * $filled)$('-' * (20 - $filled))] $($Info.Percent)% ($($Info.FreeMB) MB kullanılabilir / $($Info.TotalMB) MB)" -ForegroundColor Cyan
}


function Test-ReleaseUri {
    param([uri]$Uri, [switch]$Asset)
    if (-not $Uri.IsAbsoluteUri -or $Uri.Scheme -cne 'https' -or $Uri.Port -ne 443 -or $Uri.UserInfo) { return $false }
    if ($Asset) { return $Uri.Host -in @('github.com','release-assets.githubusercontent.com','objects.githubusercontent.com') }
    return $Uri.Host -eq 'api.github.com'
}

function Read-LimitedStream {
    param([IO.Stream]$Stream, [int]$Limit)
    $memory = New-Object IO.MemoryStream
    try {
        $buffer = New-Object byte[] 8192
        while (($count = $Stream.Read($buffer,0,$buffer.Length)) -gt 0) {
            if ($memory.Length + $count -gt $Limit) { throw 'Response exceeds size limit.' }
            $memory.Write($buffer,0,$count)
        }
        return ,$memory.ToArray()
    } finally { $memory.Dispose() }
}

function Get-TrustedResponse {
    param([uri]$Uri,[int]$Limit,[switch]$Asset)
    $original = [Net.ServicePointManager]::SecurityProtocol
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        for ($redirect = 0; $redirect -le 4; $redirect++) {
            if (-not (Test-ReleaseUri $Uri -Asset:$Asset)) { throw 'Untrusted update URL.' }
            $request = [Net.HttpWebRequest]::Create($Uri)
            $request.UserAgent = 'RAMCleaner-VerifiedUpdater'
            $request.AllowAutoRedirect = $false
            $request.Timeout = 7000
            $request.ReadWriteTimeout = 7000
            $response = $request.GetResponse()
            try {
                if ([int]$response.StatusCode -in @(301,302,303,307,308)) {
                    if (-not $Asset -or -not $response.Headers['Location']) { throw 'Unexpected update redirect.' }
                    $Uri = [uri]::new($Uri,$response.Headers['Location'])
                    continue
                }
                if ([int]$response.StatusCode -ne 200 -or $response.ContentLength -gt $Limit) { throw 'Invalid update response.' }
                $stream = $response.GetResponseStream()
                try { return ,(Read-LimitedStream $stream $Limit) }
                finally { $stream.Dispose() }
            } finally { $response.Dispose() }
        }
        throw 'Too many update redirects.'
    } finally { [Net.ServicePointManager]::SecurityProtocol = $original }
}

function Get-UpdateError {
    param($ErrorRecord)
    $exception = $ErrorRecord.Exception
    while ($exception.InnerException -and $exception -isnot [Net.WebException]) { $exception = $exception.InnerException }
    $status = if ($exception -is [Net.WebException] -and $exception.Response) { [int]$exception.Response.StatusCode } else { 0 }
    if ($status -eq 403 -or $status -eq 429) { return @{ Text = "GitHub erişim/hız sınırı (HTTP $status); sonra yeniden deneyin."; Retry = $false } }
    if ($status -ge 500) { return @{ Text = "GitHub sunucu hatası (HTTP $status)."; Retry = $true } }
    if ($status -gt 0) { return @{ Text = "GitHub yanıtı HTTP $status."; Retry = $false } }
    if ($exception -is [Net.WebException]) {
        $retry = $exception.Status -in @([Net.WebExceptionStatus]::Timeout,[Net.WebExceptionStatus]::ConnectFailure,[Net.WebExceptionStatus]::NameResolutionFailure,[Net.WebExceptionStatus]::ReceiveFailure)
        return @{ Text = "Bağlantı hatası: $($exception.Status)."; Retry = $retry }
    }
    return @{ Text = $exception.Message; Retry = $false }
}

function Invoke-UpdateFetch {
    param([uri]$Uri,[int]$Limit,[switch]$Asset,[scriptblock]$Fetch = { param($u,$l,$a) Get-TrustedResponse $u $l -Asset:$a })
    for ($attempt = 0; $attempt -lt 2; $attempt++) {
        try { return ,(& $Fetch $Uri $Limit ([bool]$Asset)) }
        catch {
            $failure = Get-UpdateError $_
            if (-not $failure.Retry -or $attempt -eq 1) { throw $failure.Text }
            Start-Sleep -Milliseconds 600
        }
    }
}

function Get-ReleasePackage {
    param($Release,[version]$CurrentVersion)
    if ($null -eq $Release -or $Release.draft -ne $false -or $Release.prerelease -ne $false -or
        [string]$Release.tag_name -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Kararlı sürüm metadata doğrulanamadı.' }
    $tag = [string]$Release.tag_name
    $remote = [version]$tag.Substring(1)
    if ($remote -le $CurrentVersion) { return $null }
    $name = "RAMCleaner-$tag.zip"
    $assets = @($Release.assets | Where-Object { $_.name -ceq $name })
    if ($assets.Count -ne 1) { throw 'Beklenen sürüm ZIP dosyası bulunamadı.' }
    $asset = $assets[0]
    $expected = "https://github.com/brsbrkctn/RAMCleaner/releases/download/$tag/$name"
    if ([string]$asset.browser_download_url -cne $expected -or [string]$asset.digest -cnotmatch '^sha256:[0-9a-fA-F]{64}$' -or
        [long]$asset.size -le 0 -or [long]$asset.size -gt 5MB -or $asset.state -ne 'uploaded') { throw 'ZIP adresi, boyutu veya SHA-256 doğrulanamadı.' }
    return @{ Tag = $tag; Version = $remote; Url = $expected; Size = [int]$asset.size; Hash = $asset.digest.Substring(7).ToUpperInvariant() }
}

function Get-LatestRelease {
    param([version]$Current = [version]$Version)
    $raw = Invoke-UpdateFetch 'https://api.github.com/repos/brsbrkctn/RAMCleaner/releases/latest' 512KB
    $release = [Text.Encoding]::UTF8.GetString($raw) | ConvertFrom-Json -ErrorAction Stop
    return Get-ReleasePackage $release $Current
}

function Get-ByteHash {
    param([byte[]]$Bytes)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-','') }
    finally { $sha.Dispose() }
}

function Read-VerifiedPackage {
    param([byte[]]$Bytes,$Package)
    if ($Bytes.Length -ne $Package.Size -or (Get-ByteHash $Bytes) -cne $Package.Hash) { throw 'ZIP boyutu/SHA-256 eşleşmiyor.' }
    Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
    $names = @('ClearMemory.ps1','RAM_Temizle.bat','CreateDesktopShortcut.bat','OtoTemizle_Kur.bat','OtoTemizle_Kaldir.bat','README.md','CHANGELOG.md','LICENSE')
    $files = @{}
    $memory = New-Object IO.MemoryStream(,$Bytes)
    try {
        $zip = New-Object IO.Compression.ZipArchive($memory,[IO.Compression.ZipArchiveMode]::Read,$true)
        try {
            if ($zip.Entries.Count -ne $names.Count) { throw 'Beklenmeyen ZIP dosya sayısı.' }
            $total = 0L
            foreach ($entry in $zip.Entries) {
                if ($entry.FullName -cnotin $names -or $files.ContainsKey($entry.FullName) -or $entry.Length -lt 0 -or $entry.Length -gt 1MB) {
                    throw 'ZIP içeriği güvenli dosya listesine uymuyor.'
                }
                $total += $entry.Length
                if ($total -gt 5MB) { throw 'ZIP açılmış boyutu sınırı aşıyor.' }
                $stream = $entry.Open()
                try { $file = Read-LimitedStream $stream 1MB }
                finally { $stream.Dispose() }
                if ($file.Length -ne $entry.Length) { throw 'ZIP dosya uzunluğu eşleşmiyor.' }
                $files[$entry.FullName] = $file
            }
        } finally { $zip.Dispose() }
    } finally { $memory.Dispose() }
    $script = [byte[]]$files['ClearMemory.ps1']
    if ($script.Length -lt 4 -or $script[0] -ne 239 -or $script[1] -ne 187 -or $script[2] -ne 191) { throw 'PowerShell UTF-8 BOM eksik.' }
    $expected = '(?m)^\$Version\s*=\s*''' + [regex]::Escape($Package.Version.ToString()) + '''\s*$'
    if ([Text.Encoding]::UTF8.GetString($script) -notmatch $expected) { throw 'ZIP içindeki sürüm metadata ile eşleşmiyor.' }
    return $files
}

function Install-VerifiedPackage {
    param([byte[]]$Bytes,$Package,[string]$Root,[scriptblock]$WriteFile = { param($p,$b) [IO.File]::WriteAllBytes($p,$b) })
    $files = Read-VerifiedPackage $Bytes $Package
    if ($Package.Tag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Geçersiz sürüm klasörü.' }
    $rootFull = [IO.Path]::GetFullPath($Root)
    $parent = [IO.Directory]::GetParent($rootFull).FullName
    Assert-NoReparsePath $parent
    [IO.Directory]::CreateDirectory($rootFull) | Out-Null
    Assert-NoReparsePath $rootFull
    $target = Join-Path $rootFull $Package.Tag
    if (Test-Path -LiteralPath $target) { throw 'Sürüm klasörü zaten var; mevcut dosyalar korunuyor.' }
    $stage = Join-Path $rootFull ('.staging-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    try {
        Assert-NoReparsePath $stage
        foreach ($name in $files.Keys) {
            $path = Join-Path $stage $name
            if (Test-Path -LiteralPath $path) { throw 'Geçici dosya zaten var.' }
            Assert-NoReparsePath $stage
            & $WriteFile $path $files[$name]
            if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -cne (Get-ByteHash $files[$name])) { throw 'Hazırlanan dosya doğrulaması başarısız.' }
        }
        Assert-NoReparsePath $stage
        Assert-NoReparsePath $rootFull
        [IO.Directory]::Move($stage,$target)
        return $target
    } catch {
        # An incomplete staging directory is never activated; do not delete unexpected files.
        throw ('Kurulum tamamlanmadı; eski sürüm korunuyor. ' + $_.Exception.Message)
    }
}


function Assert-NoReparseFile {
    param([string]$Path)
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item.PSIsContainer -or $item.PSProvider.Name -ne 'FileSystem' -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Not a regular filesystem file.' }
    Assert-NoReparsePath $item.Directory.FullName
}

function Get-ManagedRoot {
    $base = [Environment]::GetFolderPath('LocalApplicationData')
    Assert-NoReparsePath $base
    return Join-Path $base 'RAMCleaner'
}

function Get-PackageNames {
    return @('ClearMemory.ps1','RAM_Temizle.bat','CreateDesktopShortcut.bat','OtoTemizle_Kur.bat','OtoTemizle_Kaldir.bat','README.md','CHANGELOG.md','LICENSE')
}

function Test-Activation {
    param($Activation,[string]$Root)
    try {
        if ($null -eq $Activation -or [string]$Activation.Tag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$' -or [string]$Activation.PackageHash -cnotmatch '^[0-9A-F]{64}$') { return $null }
        $dir=Join-Path (Join-Path $Root 'versions') $Activation.Tag
        Assert-NoReparsePath $dir
        $names=@(Get-PackageNames)
        if (@($Activation.Files.PSObject.Properties).Count -ne $names.Count) { return $null }
        foreach($name in $names) {
            $hash=[string]$Activation.Files.$name
            $path=Join-Path $dir $name
            if ($hash -cnotmatch '^[0-9A-F]{64}$' -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
            Assert-NoReparseFile $path
            if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -cne $hash) { return $null }
        }
        return @{Tag=[string]$Activation.Tag; Script=(Join-Path $dir 'ClearMemory.ps1')}
    } catch { return $null }
}

function Get-ActivePackage {
    param([string]$Root)
    foreach($name in @('active.json','active.previous.json')) {
        $path=Join-Path $Root $name
        try {
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
            Assert-NoReparseFile $path
            if ((Get-Item -LiteralPath $path).Length -gt 16KB) { continue }
            $record=[IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop
            $valid=Test-Activation $record $Root
            if ($valid) { return $valid }
        } catch {}
    }
    return $null
}

function Set-VerifiedActivation {
    param([byte[]]$Bytes,$Package,[string]$Root)
    $files=Read-VerifiedPackage $Bytes $Package
    [IO.Directory]::CreateDirectory($Root)|Out-Null
    Assert-NoReparsePath $Root
    $lockPath=Join-Path $Root '.activation.lock'
    if (Test-Path -LiteralPath $lockPath) { Assert-NoReparseFile $lockPath }
    $lock=[IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $versions=Join-Path $Root 'versions'
        $target=Join-Path $versions $Package.Tag
        if (-not (Test-Path -LiteralPath $target)) {
            $target=Install-VerifiedPackage $Bytes $Package $versions
        }
        $hashes=[ordered]@{}
        foreach($name in Get-PackageNames) { $hashes[$name]=Get-ByteHash $files[$name] }
        $json=([ordered]@{Tag=$Package.Tag;PackageHash=$Package.Hash;Files=$hashes}|ConvertTo-Json -Depth 4 -Compress)
        $record=$json|ConvertFrom-Json
        $valid=Test-Activation $record $Root
        if (-not $valid) { throw 'Mevcut sürüm klasörü doğrulama ile eşleşmiyor; değiştirilmedi.' }
        $current=Get-ActivePackage $Root
        if ($current -and ([version]$current.Tag.Substring(1)) -gt $Package.Version) { throw 'Daha eski sürüme otomatik geçiş engellendi.' }
        $active=Join-Path $Root 'active.json'
        $previous=Join-Path $Root 'active.previous.json'
        if (Test-Path -LiteralPath $active -PathType Leaf) {
            Assert-NoReparseFile $active
            $existing=$null;$existingValid=$null
            try {
                $existing=[IO.File]::ReadAllText($active)|ConvertFrom-Json -ErrorAction Stop
                $existingValid=Test-Activation $existing $Root
            } catch {}
            if ($existingValid -and $existingValid.Tag -eq $Package.Tag) {
                if ($existing.PackageHash -cne $Package.Hash) { throw 'Aynı sürümün paket kimliği değişmiş; etkin kayıt korunuyor.' }
                return $valid
            }
        }
        $temp=Join-Path $Root ('.activation-'+[guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($temp,$json,[Text.UTF8Encoding]::new($false))
        Assert-NoReparseFile $temp
        if (Test-Path -LiteralPath $active) {
            Assert-NoReparseFile $active
            if (Test-Path -LiteralPath $previous) { Assert-NoReparseFile $previous }
            # Do not replace the last valid fallback with a corrupt current pointer.
            $old=$null
            try { $old=Test-Activation ([IO.File]::ReadAllText($active)|ConvertFrom-Json -ErrorAction Stop) $Root } catch {}
            $backup=if($old){$previous}else{Join-Path $Root ('.corrupt-activation-'+[guid]::NewGuid().ToString('N'))}
            [IO.File]::Replace($temp,$active,$backup)
        } else { [IO.File]::Move($temp,$active) }
        return $valid
    } finally { $lock.Dispose() }
}

function Invoke-AutomaticUpdate {
    param([string]$Root,[scriptblock]$Latest={Get-LatestRelease},[scriptblock]$Download={param($Package) Invoke-UpdateFetch $Package.Url $Package.Size -Asset},[scriptblock]$AdminCheck={Test-Admin})
    if (& $AdminCheck) { Write-Host '  [i] Güncelleme normal yetkili açılışta yapılır.' -ForegroundColor DarkGray; return }
    try {
        $package=& $Latest
        if (-not $package) { Write-Host "  [OK] Sürüm Denetimi : v$Version (En güncel kararlı sürüm)" -ForegroundColor Green; return }
        $raw=& $Download $package
        $valid=Set-VerifiedActivation $raw $package $Root
        Write-Host "  [OK] $($valid.Tag) doğrulandı; sonraki açılışta kullanılacak." -ForegroundColor Green
    } catch {
        $detail=$_.Exception.Message
        if($detail -match '^Bağlantı hatası:') { Write-Host "  [i] Sürüm Denetimi : v$Version (Çevrimdışı / bağlantı yok)" -ForegroundColor Yellow }
        else { Write-Host "  [!] Sürüm Denetimi : mevcut v$Version korunuyor." -ForegroundColor Yellow }
        Write-Host "      $detail" -ForegroundColor DarkGray
    }
}

function Install-StableLauncher {
    param([string]$Root,[byte[]]$Bytes,$Package)
    $valid=Set-VerifiedActivation $Bytes $Package $Root
    $files=Read-VerifiedPackage $Bytes $Package
    $dir=Join-Path $Root 'launcher'
    if (-not (Test-Path -LiteralPath $dir)) {
        $stage=Join-Path $Root ('.launcher-'+[guid]::NewGuid().ToString('N'))
        [IO.Directory]::CreateDirectory($stage)|Out-Null
        Assert-NoReparsePath $stage
        foreach($name in @('ClearMemory.ps1','RAM_Temizle.bat')) {
            $path=Join-Path $stage $name
            [IO.File]::WriteAllBytes($path,$files[$name])
            if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -cne (Get-ByteHash $files[$name])) { throw 'Başlatıcı doğrulanamadı.' }
        }
        $bootstrap=[ordered]@{Tag=$Package.Tag;ScriptHash=(Get-ByteHash $files['ClearMemory.ps1']);LauncherHash=(Get-ByteHash $files['RAM_Temizle.bat'])}
        [IO.File]::WriteAllText((Join-Path $stage 'bootstrap.json'),($bootstrap|ConvertTo-Json -Compress),[Text.UTF8Encoding]::new($false))
        [IO.Directory]::Move($stage,$dir)
    }
    Assert-NoReparsePath $dir
    # Existing bootstrap is retained; never overwrite user local launcher or shortcut.
    foreach($name in @('ClearMemory.ps1','RAM_Temizle.bat')) {
        $path=Join-Path $dir $name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Başlatıcı eksik; dosyalar korunuyor.' }
        Assert-NoReparseFile $path
    }
    $meta=Join-Path $dir 'bootstrap.json'
    Assert-NoReparseFile $meta
    $bootstrap=[IO.File]::ReadAllText($meta)|ConvertFrom-Json -ErrorAction Stop
    if ($bootstrap.Tag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+$' -or
        (Get-FileHash -LiteralPath (Join-Path $dir 'ClearMemory.ps1') -Algorithm SHA256).Hash -cne $bootstrap.ScriptHash -or
        (Get-FileHash -LiteralPath (Join-Path $dir 'RAM_Temizle.bat') -Algorithm SHA256).Hash -cne $bootstrap.LauncherHash) { throw 'Mevcut başlatıcı doğrulanamadı; üzerine yazılmadı.' }
    return (Join-Path $dir 'RAM_Temizle.bat')
}

function Invoke-UpdateNotice {
    try {
        $package = Get-LatestRelease
        if ($package) {
            Write-Host "  [i] Yeni sürüm: $($package.Tag). Yeni sürümü doğrulayarak indirmek için --install-update kullanın." -ForegroundColor Yellow
        } else { Write-Host '  [OK] Daha yeni kararlı sürüm yok.' -ForegroundColor Green }
        return $true
    } catch {
        Write-Host "  [!] Sürüm denetimi: $($_.Exception.Message)" -ForegroundColor Yellow
        return $false
    }
}

function Invoke-ManagedUpdate {
    if (Test-Admin) { throw 'Güncelleme için normal (yönetici olmayan) pencere kullanın.' }
    $package = Get-LatestRelease
    if ($null -eq $package) { Write-Host '  [OK] Daha yeni kararlı sürüm yok.' -ForegroundColor Green; return }
    Write-Host "  $($package.Tag) doğrulanıyor. Var olan dosyalarınız değiştirilmeyecek."
    $raw = Invoke-UpdateFetch $package.Url $package.Size -Asset
    $base = [Environment]::GetFolderPath('LocalApplicationData')
    Assert-NoReparsePath $base
    $managed = Join-Path $base 'RAMCleaner'
    [IO.Directory]::CreateDirectory($managed) | Out-Null
    Assert-NoReparsePath $managed
    $valid = Set-VerifiedActivation $raw $package $managed
    $target = Split-Path -Parent $valid.Script
    Write-Host "  [OK] Yeni sürüm hazır: $target" -ForegroundColor Green
    Write-Host '  Yeni başlatıcı sonraki normal açılışta doğrulanmış sürümü kullanır.'
    Write-Host '  Eski sürüm korunmuştur; indirilen kod otomatik olarak başlatılmadı.'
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

function Test-AutoStandby {
    param($Info)
    return ($null -ne $Info -and $Info.PhysicalHigh -eq $true -and
            $Info.CommitKnown -eq $true -and $Info.CommitPercent -lt 90 -and
            $null -ne $Info.StandbyBytes -and $Info.StandbyBytes -ge 128MB -and
            $Info.StandbyBytes -le ($Info.FreeMB + 1) * 1MB)
}


function Write-AutoSummary {
    param($Info,$Diagnostics=(Get-ClassicDiagnostics))
    Write-Host ''
    Write-Host '  [*] Sistem & RAM Durumu' -ForegroundColor White
    $hw=@($Diagnostics.Hardware)
    $hardware=if($hw.Count -gt 0 -and $hw[0]){$hw -join ' + '}else{'Ölçülemedi'}
    Write-ClassicRow 'Donanım' $hardware Cyan
    $top=@(Format-TopProcesses $Diagnostics.Top)
    Write-ClassicRow 'En çok özel bellek' $top[0] Cyan
    for($i=1;$i -lt $top.Count;$i++){Write-ClassicRow '' $top[$i] Cyan}
    Write-Host '  Özel bellek, fiziksel RAM kullanımı değildir.' -ForegroundColor DarkGray
    if($Info) {
        $filled=[int][Math]::Round([Math]::Min(100,[Math]::Max(0,$Info.Percent))/100*20)
        $bar="[$('#' * $filled)$('-' * (20-$filled))] $($Info.Percent)%"
        $used=Format-ByteSize (($Info.TotalMB-$Info.FreeMB)*1MB)
        $total=Format-ByteSize ($Info.TotalMB*1MB)
        Write-ClassicRow 'RAM kullanımı' "$bar ($used / $total)" Yellow
        Write-ClassicRow 'Kullanılabilir RAM' (Format-ByteSize ($Info.FreeMB*1MB)) Cyan
        if($Info.CommitKnown) { Write-ClassicRow 'Ayrılan bellek (commit)' "$($Info.CommitPercent)% (RAM + disk)" Gray }
        else { Write-ClassicRow 'Ayrılan bellek (commit)' 'Ölçülemedi' Yellow }
        $state=switch($Info.State){'Normal'{'Normal'}'Watch'{'Takip edilmeli'}'High'{'Yüksek baskı'}default{'Ölçüm eksik'}}
        $color=if($Info.State -eq 'Normal'){'Green'}else{'Yellow'}
        Write-ClassicRow 'Bellek durumu' $state $color
    } else { Write-ClassicRow 'RAM kullanımı' 'Ölçülemedi' Yellow }

    Write-Host ''
    Write-Host '  [*] Depolama Durumu (silinmedi)' -ForegroundColor White
    Write-ClassicRow 'Geçici dosyalar (7+ gün)' (Format-CacheFootprint $Diagnostics.Temp)
    $update=Format-CacheFootprint $Diagnostics.Update
    if($Diagnostics.PendingReboot) { $update+=' - yeniden başlatma bekliyor' }
    Write-ClassicRow 'Windows Update önbelleği' $update
    Write-ClassicRow 'GPU & DirectX önbelleği' (Format-CacheFootprint $Diagnostics.GPU)
    Write-ClassicRow 'Çökme ve hata raporları' (Format-CacheFootprint $Diagnostics.WER)
    $bin=$Diagnostics.Recycle
    $binText=if($null -eq $bin){'Ölçülemedi'}else{"$(Format-ByteSize $bin.Bytes) / $($bin.Files) öğe"}
    Write-ClassicRow 'Geri Dönüşüm Kutusu' "$binText (korundu)"
    Write-Host '  Ölçülen dosyaların tamamı silinebilir değildir.' -ForegroundColor DarkGray
    Write-Host ''
    Write-Host ('  '+('─' * [Math]::Min(93,((Get-ConsoleWidth)-3)))) -ForegroundColor DarkGray
    Write-Host '  [*] Sonuç' -ForegroundColor White
}

function Invoke-AutoStandby {
    param([scriptblock]$Measure = { Get-RAMInfo }, [scriptblock]$Maintain = { Invoke-NativeMemory 4 })
    $before = & $Measure
    if (-not (Test-AutoStandby $before)) {
        Write-Host '  [i] Bakım gerekmiyor; değişiklik yapılmadı.' -ForegroundColor DarkGray
        return $true
    }
    $ok = Invoke-Step 'Bekleme belleği bakımı' { & $Maintain }
    Write-RAMInfo 'Sonra' (& $Measure)
    Write-Host '  Anlık ölçüm; hız veya FPS garantisi değildir.' -ForegroundColor DarkGray
    return $ok
}

if ($FunctionsOnly) { return }
if ($SetupLauncher) {
    if ($Auto -or $AutoElevated -or $ActivePayload -or $ParentOwnsCountdown -or $Analyze -or $CheckUpdate -or $InstallUpdate -or $Silent -or $NoMemory -or $EmptyWorkingSets -or $FlushModified -or $PreviewTemp -or $CleanTemp -or $FlushDns -or $ClearClipboard) { exit 2 }
    if ($DryRun) { Write-Output 'DRY RUN: Verify stable launcher (no changes)'; exit 0 }
    try {
        if (Test-Admin) { throw 'Başlatıcıyı normal yetkiyle kurun.' }
        $managedRoot=Get-ManagedRoot
        $desktop=[Environment]::GetFolderPath('Desktop')
        Assert-NoReparsePath $desktop
        $link=Join-Path $desktop 'RAM Temizle.lnk'
        $temp=Join-Path $desktop ('RAMCleaner-'+[guid]::NewGuid().ToString('N')+'.lnk')
        $shell=New-Object -ComObject WScript.Shell
        if (Test-Path -LiteralPath $link) {
            Assert-NoReparseFile $link
            $oldLink=$shell.CreateShortcut($link)
            $oldTarget=[IO.Path]::GetFullPath($oldLink.TargetPath)
            $oldWork=[IO.Path]::GetFullPath($oldLink.WorkingDirectory)
            $oldDir=Split-Path -Parent $oldTarget
            $stable=[IO.Path]::GetFullPath((Join-Path $managedRoot 'launcher/RAM_Temizle.bat'))
            $versions=Join-Path $managedRoot 'versions'
            $allowed=($oldTarget -eq $stable -or (
                (Split-Path -Leaf $oldTarget) -ieq 'RAM_Temizle.bat' -and
                ((Split-Path -Parent $oldDir) -eq $versions -and (Split-Path -Leaf $oldDir) -match '^v[0-9]+\.[0-9]+\.[0-9]+$' -or
                 $oldDir -eq $PSScriptRoot)))
            if (-not $allowed -or $oldWork -ne $oldDir -or -not [string]::IsNullOrWhiteSpace($oldLink.Arguments)) {
                throw 'Mevcut kısayol tanınmadı; değiştirilmedi.'
            }
        }
        $package=Get-LatestRelease ([version]'0.0.0')
        if (-not $package -or $package.Version -lt [version]'1.7.1') { throw 'Uyumlu kararlı başlatıcı bulunamadı.' }
        $raw=Invoke-UpdateFetch $package.Url $package.Size -Asset
        $path=Install-StableLauncher $managedRoot $raw $package
        $shortcut=$shell.CreateShortcut($temp)
        $shortcut.TargetPath=$path
        $shortcut.WorkingDirectory=Split-Path -Parent $path
        $shortcut.Description='RAMCleaner Bellek Bakimi'
        $shortcut.IconLocation='imageres.dll,109'
        $shortcut.Save()
        $bytes=[IO.File]::ReadAllBytes($temp)
        $bytes[0x15]=$bytes[0x15] -band 0xDF
        [IO.File]::WriteAllBytes($temp,$bytes)
        if (Test-Path -LiteralPath $link) {
            Assert-NoReparseFile $link
            $backup=Join-Path $desktop ('RAM Temizle.onceki-'+[guid]::NewGuid().ToString('N')+'.lnk')
            [IO.File]::Replace($temp,$link,$backup)
        } else { [IO.File]::Move($temp,$link) }
        Write-Host '  [OK] Kalıcı masaüstü kısayolu hazır.' -ForegroundColor Green
        exit 0
    } catch { Write-Error $_; exit 1 }
}
if (($ActivePayload -and (-not $Auto -or $AutoElevated)) -or ($ParentOwnsCountdown -and -not ($ActivePayload -and $Auto))) { exit 2 }
if ($SkipUpdate -and -not ($Auto -or $AutoElevated -or $ActivePayload -or $SetupLauncher -or $Analyze -or $CheckUpdate -or $InstallUpdate -or $Silent -or $NoMemory -or $EmptyWorkingSets -or $FlushModified -or $PreviewTemp -or $CleanTemp -or $FlushDns -or $ClearClipboard)) {
    if($DryRun) { Write-Output 'DRY RUN: Legacy update handoff (read-only; no update or maintenance)'; exit 0 }
    [Console]::OutputEncoding=[Text.Encoding]::UTF8
    Write-ClassicHeader
    Write-Host "  [i] Sürüm Denetimi : v$Version (Eski başlatıcıdan geçiş)" -ForegroundColor Cyan
    Write-AutoSummary (Get-RAMInfo)
    Write-Host '  [OK] Rapor hazır; hiçbir temizlik yapılmadı.' -ForegroundColor Green
    Write-Host '  Sonraki kullanımda RAM_Temizle.bat dosyasını normal yetkiyle açın.' -ForegroundColor Gray
    Write-ClosingCountdown
    exit 0
}

function Request-StandbyMaintenance {
    param([string]$TrustedScript)
    # Only the retained, user-launched entry point can offer this explicit action.
    # The downloaded active payload cannot call the elevated path.
    try {
        if (Test-Admin) { Write-Host '  [i] Bakım için --clean seçeneğini açıkça başlatın.' -ForegroundColor Gray; return 0 }
        if (-not (Test-AutoStandby (Get-RAMInfo))) { return 0 }
        if ([Console]::IsInputRedirected) { return 0 }
        Write-Host '  [i] Bekleme belleği bakımı denenebilir; Windows izni gerekir.' -ForegroundColor Cyan
        $answer=Read-Host '  Bakım yapılsın mı? [E/H]'
        if ($answer -notmatch '^(e|evet)$') { return 0 }
        Assert-NoReparseFile $TrustedScript
        $argsLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $TrustedScript + '" -AutoElevated'
        $child = Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $argsLine -Verb RunAs -WindowStyle Normal -Wait -PassThru -ErrorAction Stop
        return $child.ExitCode
    } catch {
        Write-Host '  [!] Windows izni verilmedi veya bakım başlatılamadı.' -ForegroundColor Yellow
        return 1
    }
}

if ($Auto -or $AutoElevated) {
    if (($Auto -and $AutoElevated) -or $CheckUpdate -or $InstallUpdate -or $Analyze -or $Silent -or $NoMemory -or $EmptyWorkingSets -or $FlushModified -or $PreviewTemp -or $CleanTemp -or $FlushDns -or $ClearClipboard) {
        Write-Error 'Automatic mode cannot be combined with other modes.'
        exit 2
    }
    if ($DryRun) { Write-Output 'DRY RUN: Classic automatic analysis; conditional standby only (no UAC, network or changes)'; exit 0 }
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    if ($AutoElevated) {
        if (-not (Test-Admin) -or $ActivePayload) { Write-Error 'Administrator required.'; exit 1 }
        Write-ClassicHeader
        $ok = Invoke-AutoStandby
        if ($ok) { exit 0 } else { exit 1 }
    }
    if (-not (Test-Admin) -and -not $ActivePayload) {
        try {
            $active=Get-ActivePackage (Get-ManagedRoot)
            if ($active -and ([version]$active.Tag.Substring(1)) -gt [version]$Version) {
                $childArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$active.Script,'-Auto','-ActivePayload','-ParentOwnsCountdown')
                if ($SkipUpdate) { $childArgs+='-SkipUpdate' }
                & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" @childArgs
                $code=$LASTEXITCODE
                if ($code -eq 0) { $code=Request-StandbyMaintenance $PSCommandPath }
                Write-ClosingCountdown
                exit $code
            }
        } catch { Write-Host '  [!] Önceki başlatıcı kullanılacak; sürüm doğrulanamadı.' -ForegroundColor Yellow }
    }
    Write-ClassicHeader
    if (-not $SkipUpdate) {
        Write-Host '  [*] Sürüm Denetimi : Kontrol ediliyor...' -ForegroundColor Cyan
        try { Invoke-AutomaticUpdate (Get-ManagedRoot) } catch { Write-Host '  [i] Güncelleme dizini doğrulanamadı.' -ForegroundColor Yellow }
    }
    $info = Get-RAMInfo
    Write-AutoSummary $info
    if (-not (Test-AutoStandby $info)) {
        Write-Host '  [OK] Analiz tamamlandı; hiçbir dosya veya bellek silinmedi.' -ForegroundColor Green
        if($Info -and $Info.State -eq 'Normal') { Write-Host '  [i] Ek bellek bakımı gerekli görünmüyor.' -ForegroundColor Gray }
        if ($null -ne $info -and $info.State -eq 'High') { Write-Host '  Kullanmadığınız programları kapatıp tekrar ölçün.' -ForegroundColor Gray }
        if ($ActivePayload) {
            if (-not $ParentOwnsCountdown -and -not [Console]::IsOutputRedirected -and -not [Console]::IsInputRedirected) {
                for($n=5;$n -gt 0;$n--) {
                    Write-Host ([string][char]13+"  Raporu okumak için $n saniye... ") -NoNewline -ForegroundColor DarkGray
                    Start-Sleep -Seconds 1
                }
                Write-Host ''
            }
        } else { Write-ClosingCountdown }
        exit 0
    }
    if ($ActivePayload) {
        Write-Host '  [i] Uygun bakım seçeneği varsa ana başlatıcı soracaktır.' -ForegroundColor Cyan
        exit 0
    }
    $code=Request-StandbyMaintenance $PSCommandPath
    Write-ClosingCountdown
    exit $code
}
if ($CheckUpdate -or $InstallUpdate) {
    if (($CheckUpdate -and $InstallUpdate) -or $Analyze -or $Silent -or $SkipUpdate -or $NoMemory -or $EmptyWorkingSets -or $FlushModified -or $PreviewTemp -or $CleanTemp -or $FlushDns -or $ClearClipboard) {
        Write-Error 'Update cannot be combined with analysis or maintenance options.'
        exit 2
    }
    if ($DryRun) { Write-Output 'DRY RUN: Verified update (no changes)'; exit 0 }
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    Write-ClassicHeader
    if ($CheckUpdate) { if (Invoke-UpdateNotice) { exit 0 } else { exit 1 } }
    try { Invoke-ManagedUpdate; exit 0 } catch { Write-Host "  [!] $($_.Exception.Message)" -ForegroundColor Yellow; exit 1 }
}
if ($Analyze) {
    if ($Silent -or $NoMemory -or $EmptyWorkingSets -or $FlushModified -or $PreviewTemp -or $CleanTemp -or $FlushDns -or $ClearClipboard) {
        Write-Error 'Analyze cannot be combined with maintenance options.'
        exit 2
    }
    if ($DryRun) { Write-Output 'DRY RUN: Analysis (read-only)'; exit 0 }
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    Write-ClassicHeader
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
if (-not $Silent) { Write-ClassicHeader }

if (-not $Silent -and -not $SkipUpdate) { [void](Invoke-UpdateNotice) }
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
    Write-ClosingCountdown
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

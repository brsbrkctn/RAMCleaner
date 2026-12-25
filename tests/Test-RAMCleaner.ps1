$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$script=Join-Path $repo 'ClearMemory.ps1'
function Assert($Condition, [string]$Message) {
    if (-not $Condition) { throw "FAIL: $Message" }
}
function Assert-Throws([scriptblock]$Action,[string]$Message) {
    $threw=$false
    try { & $Action | Out-Null } catch { $threw=$true }
    Assert $threw $Message
}
$tokens=$null
$parseErrors=$null
[Management.Automation.Language.Parser]::ParseFile($script,[ref]$tokens,[ref]$parseErrors) | Out-Null
Assert ($parseErrors.Count -eq 0) "PowerShell parser: $parseErrors"
. $script -FunctionsOnly

# Physical available includes reclaimable cache; use commit separately.
Assert ((Get-MemoryAssessment 16GB 8GB 10GB 32GB).State -eq 'Normal') 'healthy snapshot'
Assert ((Get-MemoryAssessment 16GB 2GB 27GB 32GB).State -eq 'Watch') 'commit warning'
Assert ((Get-MemoryAssessment 16GB 8GB 30GB 32GB).State -eq 'High') 'high commit independent of RAM'
Assert ((Get-MemoryAssessment 16GB 400MB 1GB 32GB).State -eq 'High') 'very low physical available'
Assert ((Get-MemoryAssessment 16GB 1200MB 1GB 32GB).State -eq 'Watch') 'low physical available'
Assert ((Get-MemoryAssessment 16GB 8GB).State -eq 'Unknown') 'missing commit is not healthy'
Assert ((Get-MemoryAssessment 16GB 800MB).State -eq 'High') 'low available with missing commit'
Assert ($null -eq (Get-MemoryAssessment 0 0)) 'invalid total rejected'
Assert ($null -eq (Get-MemoryAssessment 16GB 17GB)) 'invalid available rejected'
Assert ((Get-MemoryAssessment 16GB 8GB 80 100).State -eq 'Watch') '80 percent commit boundary'
Assert ((Get-MemoryAssessment 16GB 8GB 90 100).State -eq 'High') '90 percent commit boundary'
Assert ((Get-MemoryAssessment 16GB 8GB 110 100).CommitPercent -eq 110) 'commit beyond limit not clamped'
Assert ((Get-MemoryAssessment 16GB 8GB 0 100).CommitKnown) 'zero commit is valid'
Assert (-not (Get-MemoryAssessment 16GB 8GB 10 0).CommitKnown) 'invalid commit limit'

$normal=Get-MemoryAssessment 16GB 8GB 10GB 32GB
$normal.StandbyBytes=1GB
$high=Get-MemoryAssessment 16GB 400MB 10GB 32GB
$high.StandbyBytes=200MB
$commitOnly=Get-MemoryAssessment 16GB 8GB 31GB 32GB
$commitOnly.StandbyBytes=1GB
$missing=Get-MemoryAssessment 16GB 400MB
$missing.StandbyBytes=200MB
Assert (-not (Test-AutoStandby $normal)) 'normal: no automatic standby'
Assert (-not (Test-AutoStandby $commitOnly)) 'commit-only: no automatic standby'
Assert (-not (Test-AutoStandby $missing)) 'missing telemetry: no automatic standby'
Assert (-not (Test-AutoStandby $null)) 'missing snapshot: no automatic standby'
Assert (Test-AutoStandby $high) 'physical pressure and meaningful standby: eligible'
$script:autoCalls=0
Assert (Invoke-AutoStandby -Measure { $normal } -Maintain { $script:autoCalls++; 'mock' }) 'normal recheck skips'
Assert ($script:autoCalls -eq 0) 'normal never calls maintenance'
Assert (Invoke-AutoStandby -Measure { $high } -Maintain { $script:autoCalls++; 'mock' }) 'high pressure mock maintenance'
Assert ($script:autoCalls -eq 1) 'exactly one mocked maintenance'
$high.StandbyBytes=64MB
Assert (-not (Test-AutoStandby $high)) 'tiny standby skipped'
$high.StandbyBytes=1GB
Assert (-not (Test-AutoStandby $high)) 'inconsistent standby skipped'
$high.StandbyBytes=200MB
Assert (-not (Invoke-AutoStandby -Measure { $high } -Maintain { throw 'simulated denial' })) 'automatic failure visible'


Assert ((Format-ByteSize 1GB) -eq '1.00 GB') 'GB formatting'
Assert ((Format-CacheFootprint $null) -eq 'Ölçülemedi') 'unknown cache not zero'
Assert ((Format-CacheFootprint @{Found=$false;Partial=$false}) -eq 'Bulunamadı') 'missing cache not claim deletion'
Assert ((Format-CacheFootprint @{Found=$true;Partial=$true;Bytes=512MB}) -match 'kısmi tarama') 'partial footprint labeled'
$top=@(@{Key='Browser';Value=1GB},@{Key='VeryLongProcessNameExample';Value=512MB},@{Key='App';Value=100MB})
$lines=@(Format-TopProcesses $top -MaxWidth 47)
Assert (($lines -join ' ') -match 'Browser' -and ($lines -join ' ') -match 'App' -and @($lines|Where-Object {$_.Length -gt 47}).Count -eq 0) 'top groups retained and wrap'
$script:countdownTicks=0
Write-ClosingCountdown -Seconds 3 -Force -Delay {param($n) $script:countdownTicks+=$n}
Assert ($script:countdownTicks -eq 3) 'countdown real durations via mock'

$script:ramCommands=@()
$ok=Invoke-ClassicRam -Native {param($n) $script:ramCommands+=@($n); 'mock accepted'} -Measure {Get-MemoryAssessment 16GB 8GB 10GB 32GB}
Assert ($ok -and ($script:ramCommands -join ',') -eq '2,3,4') 'classic RAM exact legacy sequence mock'
$script:ramCommands=@()
$ok=Invoke-ClassicRam -Native {param($n) $script:ramCommands+=@($n); if($n -eq 3){throw 'mock denied'}; 'mock accepted'} -Measure {Get-MemoryAssessment 16GB 8GB 10GB 32GB}
Assert (-not $ok -and ($script:ramCommands -join ',') -eq '2,3,4') 'classic partial failure still honestly reported'
$classicRows=& {
    function Test-Admin {return $false}
    function Get-RecycleSummary {return @{Bytes=128;Files=1}}
    Invoke-ClassicUserMaintenance -LocalRoot 'C:\FixtureUser' -TempRoot 'C:\FixtureUser\Temp' -Dns {} -Clipboard {} -Cleaner {param($roots,$age,$ext) @{Deleted=2;DeletedBytes=100;Failed=0;Partial=$false;Found=$true}}
} 6>&1
$classicDisk=@($classicRows|Where-Object {$_ -is [hashtable]})[0]
$classicText=(@($classicRows|Where-Object {$_ -is [Management.Automation.InformationRecord]}|ForEach-Object {$_.MessageData.Message}) -join ' ')
Assert ($classicDisk.Count -eq 6 -and $classicDisk.Bytes -eq 300) 'mock classic user cleanup returns exact summed successful bytes'
Assert ($classicText -match 'DNS.*Geçici Dosyalar.*GPU & DirectX.*Windows Update.*WER Raporları.*Geri Dönüşüm Kutusu.*Pano') 'classic original action order'

Assert ((@(Get-CleaningPlan) -join ',') -eq 'Standby') 'default standby only'
Assert ((@(Get-CleaningPlan -Silent) -join ',') -eq 'Standby') 'silent standby only'
Assert ((@(Get-CleaningPlan -EmptyWorkingSets -FlushModified) -join ',') -eq 'WorkingSets,Modified,Standby') 'advanced memory opt-in'
Assert ((@(Get-CleaningPlan -NoMemory -PreviewTemp) -join ',') -eq 'TempPreview') 'preview only'
Assert ((@(Get-CleaningPlan -NoMemory -CleanTemp) -join ',') -eq 'TempClean') 'temp-only'
Assert ((@(Get-CleaningPlan -NoMemory -FlushDns -ClearClipboard) -join ',') -eq 'DNS,Clipboard') 'explicit auxiliary actions'
Assert-Throws { Get-CleaningPlan -Silent -ClearClipboard } 'silent clipboard blocked'
Assert-Throws { Get-CleaningPlan -Silent -CleanTemp } 'silent deletion blocked'
Assert-Throws { Get-CleaningPlan -NoMemory -EmptyWorkingSets } 'conflicting memory selection'
Assert-Throws { Get-CleaningPlan -CleanTemp } 'temp + memory blocked'
Assert-Throws { Get-CleaningPlan -NoMemory -PreviewTemp -CleanTemp } 'conflicting temp selection'
Assert (Invoke-Step 'mock success' { 'success' }) 'success returned'
Assert (-not (Invoke-Step 'mock failure' { throw 'denied' })) 'failure returned'
Assert (-not (Invoke-Step 'nonterminating error' { Write-Error 'denied' })) 'nonterminating failure returned'
Assert-Throws { Confirm-NativeStatus ([uint32]3221225506) } 'nonzero NTSTATUS fails'
Assert ((Confirm-NativeStatus 0) -ne $null) 'zero NTSTATUS succeeds'
Add-Type -TypeDefinition $sourceCleaner -ErrorAction Stop
Add-Type -TypeDefinition $sourceFont -ErrorAction Stop
# Do not invoke native memory functions, DNS, clipboard or register a task.


Add-Type -AssemblyName System.IO.Compression
function New-TestPackageBytes {
    param([switch]$Traversal,[string]$ScriptVersion='9.9.0')
    $names=@('ClearMemory.ps1','RAM_Temizle.bat','CreateDesktopShortcut.bat','OtoTemizle_Kur.bat','OtoTemizle_Kaldir.bat','README.md','CHANGELOG.md','LICENSE')
    if($Traversal){$names[7]='../LICENSE'}
    $memory=New-Object IO.MemoryStream
    try {
        $archive=New-Object IO.Compression.ZipArchive($memory,[IO.Compression.ZipArchiveMode]::Create,$true)
        try {
            foreach($name in $names) {
                $entry=$archive.CreateEntry($name)
                $stream=$entry.Open()
                try {
                    $bytes=if($name -eq 'ClearMemory.ps1'){[byte[]](@(239,187,191)+[Text.Encoding]::UTF8.GetBytes(('param()'+[char]10+'$Version = '+[char]39+$ScriptVersion+[char]39+[char]10)))}else{[Text.Encoding]::UTF8.GetBytes('test fixture')}
                    $stream.Write($bytes,0,$bytes.Length)
                }finally{$stream.Dispose()}
            }
        }finally{$archive.Dispose()}
        return ,$memory.ToArray()
    }finally{$memory.Dispose()}
}
$packageBytes=New-TestPackageBytes
$releaseMock=@{draft=$false;prerelease=$false;tag_name='v9.9.0';assets=@(@{name='RAMCleaner-v9.9.0.zip';browser_download_url='https://github.com/brsbrkctn/RAMCleaner/releases/download/v9.9.0/RAMCleaner-v9.9.0.zip';digest=('sha256:'+(Get-ByteHash $packageBytes));size=$packageBytes.Length;state='uploaded'})}
$package=Get-ReleasePackage $releaseMock ([version]'1.7.0')
Assert ($package.Tag -eq 'v9.9.0') 'new stable release selected'
Assert ($null -eq (Get-ReleasePackage $releaseMock ([version]'9.9.0'))) 'same release no-op'
Assert ($null -eq (Get-ReleasePackage $releaseMock ([version]'10.0.0'))) 'older release no-op'
$releaseMock.prerelease=$true
Assert-Throws { Get-ReleasePackage $releaseMock ([version]'1.7.0') } 'prerelease rejected'
$releaseMock.prerelease=$false
$digest=$releaseMock.assets[0].digest
$releaseMock.assets[0].digest=''
Assert-Throws { Get-ReleasePackage $releaseMock ([version]'1.7.0') } 'missing digest rejected'
$releaseMock.assets[0].digest=$digest
Assert (Test-ReleaseUri 'https://api.github.com/repos/brsbrkctn/RAMCleaner/releases/latest') 'official metadata URL'
Assert (-not (Test-ReleaseUri 'https://evil.example/file.zip' -Asset)) 'untrusted asset host'
Assert (-not (Test-ReleaseUri 'http://github.com/file.zip' -Asset)) 'non-TLS rejected'
Assert (-not (Test-ReleaseUri 'https://github.com@evil.example/file.zip' -Asset)) 'userinfo rejected'
Assert ((Read-VerifiedPackage $packageBytes $package).Count -eq 8) 'verified ZIP accepted'
$bad=$package.Clone();$bad.Hash='0'*64
Assert-Throws { Read-VerifiedPackage $packageBytes $bad } 'checksum mismatch rejected'
$badBytes=New-TestPackageBytes -Traversal
$bad=$package.Clone();$bad.Size=$badBytes.Length;$bad.Hash=Get-ByteHash $badBytes
Assert-Throws { Read-VerifiedPackage $badBytes $bad } 'ZIP traversal rejected'
$badBytes=New-TestPackageBytes -ScriptVersion '9.8.0'
$bad=$package.Clone();$bad.Size=$badBytes.Length;$bad.Hash=Get-ByteHash $badBytes
Assert-Throws { Read-VerifiedPackage $badBytes $bad } 'script version mismatch rejected'
$script:attempt=0
$fetched=Invoke-UpdateFetch 'https://api.github.com/test' 100 -Fetch {param($u,$l,$a) $script:attempt++; if($script:attempt -eq 1){throw [Net.WebException]::new('timeout',[Net.WebExceptionStatus]::Timeout)}; return ,([byte[]](1,2,3))}
Assert ($script:attempt -eq 2 -and $fetched.Length -eq 3) 'timeout retried once then success'
$script:attempt=0
Assert-Throws { Invoke-UpdateFetch 'https://api.github.com/test' 100 -Fetch {param($u,$l,$a) $script:attempt++; throw [Net.WebException]::new('timeout',[Net.WebExceptionStatus]::Timeout)} } 'persistent timeout reported'
Assert ($script:attempt -eq 2) 'retry bounded'

Add-Type -TypeDefinition @'
using System.Net;
public sealed class UpdateTestResponse : WebResponse {
    public int StatusCode { get; set; }
}
'@
$script:attempt=0
$forbidden=New-Object UpdateTestResponse
$forbidden.StatusCode=403
$failure=New-Object Net.WebException('rate-limited',$null,[Net.WebExceptionStatus]::ProtocolError,$forbidden)
try {
    $null=Invoke-UpdateFetch 'https://api.github.com/test' 100 -Fetch {param($u,$l,$a) $script:attempt++; throw $failure}
    throw 'Expected rejection'
} catch {
    Assert ($_.Exception.Message -match '403') 'HTTP 403 explained'
}
Assert ($script:attempt -eq 1) 'rate limit does not retry aggressively'


$fixture=Join-Path ([IO.Path]::GetTempPath()) ('RAMCleaner test '+[guid]::NewGuid())
New-Item -ItemType Directory -Path $fixture | Out-Null
$lock=$null
$junction=Join-Path $fixture 'junction'
try {
    $managed=Join-Path $fixture 'managed'
    [IO.Directory]::CreateDirectory($managed)|Out-Null
    $prior=Join-Path $managed 'v1.7.0'
    [IO.Directory]::CreateDirectory($prior)|Out-Null
    $marker=Join-Path $prior 'preserve.txt'
    [IO.File]::WriteAllText($marker,'preserve')
    Assert-Throws { Install-VerifiedPackage $packageBytes $package $managed -WriteFile {param($p,$b) throw 'simulated disk error'} } 'failed staging leaves old version intact'
    Assert (([IO.File]::ReadAllText($marker) -eq 'preserve') -and -not(Test-Path -LiteralPath (Join-Path $managed 'v9.9.0'))) 'failed upgrade never activated'
    $target=Install-VerifiedPackage $packageBytes $package $managed
    Assert ((Get-ChildItem -LiteralPath $target -File).Count -eq 8) 'atomic install complete'
    Assert ([IO.File]::ReadAllText($marker) -eq 'preserve') 'old installation preserved'
    Assert-Throws { Install-VerifiedPackage $packageBytes $package $managed } 'existing version never overwritten'

    $consentRoot=Join-Path $fixture 'consent'
    Assert ((Get-ClassicConsent $consentRoot) -eq 'Unknown') 'new install no implied consent'
    Assert (-not (Request-ClassicConsent $consentRoot -ReadAnswer {throw 'noninteractive must not prompt'})) 'noninteractive classic never consents'
    Assert (Request-ClassicConsent $consentRoot -Interactive -ReadAnswer {'E'}) 'explicit user opt-in'
    Assert ((Get-ClassicConsent $consentRoot) -eq 'Enabled') 'enabled preference persisted'
    Assert (Request-ClassicConsent $consentRoot -Interactive -ReadAnswer {throw 'must not prompt again'}) 'no repeated preference prompt'
    Assert (-not (Request-ClassicConsent $consentRoot -Interactive -Reset -ReadAnswer {'H'})) 'explicit disable'
    Assert ((Get-ClassicConsent $consentRoot) -eq 'Disabled') 'disabled preference persisted'
    Assert (-not (Request-ClassicConsent $consentRoot -Interactive -ReadAnswer {throw 'must not prompt again'})) 'decline respected'

    $cacheRoot=Join-Path $fixture 'classic cache'
    [IO.Directory]::CreateDirectory($cacheRoot)|Out-Null
    $cacheOld=Join-Path $cacheRoot 'old.tmp';$cacheOld2=Join-Path $cacheRoot 'another.tmp';$cacheFresh=Join-Path $cacheRoot 'fresh.tmp';$cacheLocked=Join-Path $cacheRoot 'locked.tmp';$cacheReadOnly=Join-Path $cacheRoot 'readonly.tmp';$cacheLink=Join-Path $cacheRoot 'hardlink.tmp';$cacheOther=Join-Path $cacheRoot 'valuable.txt';$cacheExternalDir=Join-Path $fixture 'keep-outside';[IO.Directory]::CreateDirectory($cacheExternalDir)|Out-Null;$cacheExternal=Join-Path $cacheExternalDir 'keep-outside.tmp'
    foreach($f in @($cacheOld,$cacheOld2,$cacheFresh,$cacheLocked,$cacheReadOnly,$cacheOther,$cacheExternal)){[IO.File]::WriteAllBytes($f,[byte[]](1,2,3,4))}
    $cacheCutoff=[datetime]::UtcNow.AddDays(-14)
    foreach($f in @($cacheOld,$cacheOld2,$cacheLocked,$cacheReadOnly,$cacheOther,$cacheExternal)){[IO.File]::SetLastWriteTimeUtc($f,$cacheCutoff.AddDays(-1))}
    [IO.File]::SetAttributes($cacheReadOnly,[IO.FileAttributes]::ReadOnly)
    New-Item -ItemType HardLink -Path $cacheLink -Target $cacheExternal|Out-Null
    $cacheJunction=Join-Path $cacheRoot 'junction';$cacheNested=Join-Path $fixture 'cache-external';[IO.Directory]::CreateDirectory($cacheNested)|Out-Null
    $outside=Join-Path $cacheNested 'outside.tmp';[IO.File]::WriteAllBytes($outside,[byte[]](1,2));[IO.File]::SetLastWriteTimeUtc($outside,$cacheCutoff.AddDays(-1))
    New-Item -ItemType Junction -Path $cacheJunction -Target $cacheNested|Out-Null
    $systemFixture=Join-Path $fixture 'system-temp-fixture'
    [IO.Directory]::CreateDirectory($systemFixture)|Out-Null
    $sysOld=Join-Path $systemFixture 'old.tmp';$sysOther=Join-Path $systemFixture 'not-temp.txt'
    [IO.File]::WriteAllBytes($sysOld,[byte[]](1,2,3));[IO.File]::WriteAllBytes($sysOther,[byte[]](1,2));[IO.File]::SetLastWriteTimeUtc($sysOld,$cacheCutoff.AddDays(-1));[IO.File]::SetLastWriteTimeUtc($sysOther,$cacheCutoff.AddDays(-1))
    Assert-Throws {Invoke-ClassicSystemMaintenance -Root {$systemFixture} -AdminCheck {$false}} 'system cleanup refuses nonadmin'
    $sys=Invoke-ClassicSystemMaintenance -Root {$systemFixture} -AdminCheck {$true}
    Assert ($sys.Deleted -eq 1 -and $sys.DeletedBytes -eq 3 -and -not(Test-Path -LiteralPath $sysOld) -and (Test-Path -LiteralPath $sysOther)) 'system temp actual isolated fixture cleanup'
    $cacheLock=[IO.File]::Open($cacheLocked,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::None)
    try{
        $r=Invoke-ClassicCacheMaintenance @($cacheRoot) $cacheCutoff -Delete -Extensions @('.tmp') -Recursive -MaxMilliseconds 5000
        Assert ($r.Deleted -eq 2 -and $r.DeletedBytes -eq 8) 'actual classic cache deletion only eligible isolated file'
        Assert (-not(Test-Path -LiteralPath $cacheOld) -and -not(Test-Path -LiteralPath $cacheOld2)) 'eligible old temporary file actually removed'
        foreach($f in @($cacheFresh,$cacheLocked,$cacheReadOnly,$cacheLink,$cacheOther,$cacheExternal,$outside)){Assert (Test-Path -LiteralPath $f) "classic safety preserved fixture $f"}
    }finally{
        $cacheLock.Dispose()
        [IO.File]::SetAttributes($cacheReadOnly,[IO.FileAttributes]::Normal)
        [IO.Directory]::Delete($cacheJunction,$false)
    }

    $activationRoot=Join-Path $fixture 'activation'
    $null=Set-VerifiedActivation $packageBytes $package $activationRoot
    Assert ((Get-ActivePackage $activationRoot).Tag -eq 'v9.9.0') 'verified activation selected'
    $launcher=Install-StableLauncher $activationRoot $packageBytes $package
    Assert (Test-Path -LiteralPath $launcher -PathType Leaf) 'stable launcher fixture created'
    $oldBootstrapHash=(Get-FileHash -LiteralPath (Join-Path (Split-Path -Parent $launcher) 'ClearMemory.ps1') -Algorithm SHA256).Hash

    $newBytes=New-TestPackageBytes -ScriptVersion '9.9.1'
    $newPackage=$package.Clone();$newPackage.Tag='v9.9.1';$newPackage.Version=[version]'9.9.1';$newPackage.Size=$newBytes.Length;$newPackage.Hash=Get-ByteHash $newBytes
    $null=Set-VerifiedActivation $newBytes $newPackage $activationRoot
    $script:replaceAttempts=0
    Assert-Throws {Install-StableLauncher $activationRoot $newBytes $newPackage -Refresh -ReplaceFile {param($src,$dst,$backup) $script:replaceAttempts++;if($script:replaceAttempts -eq 2){throw 'mock refresh failure'};[IO.File]::Replace($src,$dst,$backup)}} 'failed stable refresh rolls back'
    Assert ((Get-FileHash -LiteralPath (Join-Path (Split-Path -Parent $launcher) 'ClearMemory.ps1') -Algorithm SHA256).Hash -eq $oldBootstrapHash) 'previous bootstrap restored after failure'
    $updatedLauncher=Install-StableLauncher $activationRoot $newBytes $newPackage -Refresh
    Assert ($updatedLauncher -eq $launcher) 'stable refresh does not change shortcut target path'
    Assert ((Get-FileHash -LiteralPath (Join-Path (Split-Path -Parent $launcher) 'ClearMemory.ps1') -Algorithm SHA256).Hash -ne $oldBootstrapHash) 'stable bootstrap refreshed with verified source'
    Assert (Test-TrustedClassicBootstrap (Join-Path (Split-Path -Parent $launcher) 'ClearMemory.ps1') $activationRoot) 'verified classic bootstrap trusted'
    Assert (-not(Test-TrustedClassicBootstrap (Join-Path $activationRoot 'versions/v9.9.1/ClearMemory.ps1') $activationRoot)) 'downloaded active payload cannot elevate as bootstrap'
    $bootstrapDir=Split-Path -Parent $launcher
    $journalBackup=Join-Path $activationRoot ('.launcher-backup-'+[guid]::NewGuid().ToString('N'))
    $journalStage=Join-Path $activationRoot ('.launcher-stage-'+[guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($journalBackup)|Out-Null
    [IO.Directory]::CreateDirectory($journalStage)|Out-Null
    foreach($name in @('ClearMemory.ps1','RAM_Temizle.bat','bootstrap.json')){
        [IO.File]::Copy((Join-Path $bootstrapDir $name),(Join-Path $journalBackup $name))
        [IO.File]::Copy((Join-Path $bootstrapDir $name),(Join-Path $journalStage $name))
    }
    [IO.File]::AppendAllText((Join-Path $journalStage 'ClearMemory.ps1'),'test mixed version')
    [IO.File]::AppendAllText((Join-Path $journalStage 'RAM_Temizle.bat'),'test mixed launcher')
    Write-BootstrapJournal $activationRoot $journalBackup $journalStage
    [IO.File]::Replace((Join-Path $journalStage 'ClearMemory.ps1'),(Join-Path $bootstrapDir 'ClearMemory.ps1'),(Join-Path $journalStage 'old-script'))
    Assert (-not(Test-TrustedClassicBootstrap (Join-Path $bootstrapDir 'ClearMemory.ps1') $activationRoot)) 'mixed bootstrap cannot be trusted'
    Assert ((Repair-InterruptedBootstrap $activationRoot) -eq 'Recovered') 'interrupted mixed bootstrap recovered'
    Assert (Test-TrustedClassicBootstrap (Join-Path $bootstrapDir 'ClearMemory.ps1') $activationRoot) 'verified old bootstrap restored'
    Assert (-not(Test-Path -LiteralPath (Join-Path $activationRoot 'refresh.pending.json'))) 'recovery journal cleared only after old verified'



    Assert ((Get-ActivePackage $activationRoot).Tag -eq 'v9.9.1') 'next activation selected'
    Assert (Test-Path -LiteralPath (Join-Path $activationRoot 'active.previous.json')) 'previous activation preserved'
    $null=Set-VerifiedActivation $newBytes $newPackage $activationRoot
    $repeatFallback=[IO.File]::ReadAllText((Join-Path $activationRoot 'active.previous.json'))|ConvertFrom-Json
    Assert ($repeatFallback.Tag -eq 'v9.9.0') 'same verified activation does not consume rollback'

    Assert-Throws { Set-VerifiedActivation $packageBytes $package $activationRoot } 'activation downgrade rejected'
    $tampered=Join-Path (Join-Path $activationRoot 'versions/v9.9.1') 'ClearMemory.ps1'
    [IO.File]::AppendAllText($tampered,'tamper')
    Assert ((Get-ActivePackage $activationRoot).Tag -eq 'v9.9.0') 'tampered payload falls back safely'
    Assert-Throws { Set-VerifiedActivation $newBytes $newPackage $activationRoot } 'tampered existing payload never overwritten'
    Assert ((Get-ActivePackage $activationRoot).Tag -eq 'v9.9.0') 'failed install keeps verified fallback'
    $thirdBytes=New-TestPackageBytes -ScriptVersion '9.9.2'
    $third=$newPackage.Clone();$third.Tag='v9.9.2';$third.Version=[version]'9.9.2';$third.Size=$thirdBytes.Length;$third.Hash=Get-ByteHash $thirdBytes
    $null=Set-VerifiedActivation $thirdBytes $third $activationRoot
    Assert ((Get-ActivePackage $activationRoot).Tag -eq 'v9.9.2') 'third version recovers corrupt current pointer'
    $fallback=[IO.File]::ReadAllText((Join-Path $activationRoot 'active.previous.json'))|ConvertFrom-Json
    Assert ($fallback.Tag -eq 'v9.9.0') 'corrupt current did not overwrite good fallback'
    $lockPath=Join-Path $activationRoot '.activation.lock'
    $held=[IO.File]::Open($lockPath,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try { Assert-Throws { Set-VerifiedActivation $thirdBytes $third $activationRoot } 'concurrent activation refused' } finally { $held.Dispose() }
    Assert ((Get-ActivePackage $activationRoot).Tag -eq 'v9.9.2') 'concurrent failure retained active'
    $autoRoot=Join-Path $fixture 'automatic'
    $script:networkCalls=0
    Invoke-AutomaticUpdate $autoRoot -Latest {$script:networkCalls++;$package} -Download {param($p) $script:networkCalls++;return ,$packageBytes} -AdminCheck {$false}
    Assert ((Get-ActivePackage $autoRoot).Tag -eq 'v9.9.0' -and $script:networkCalls -eq 2) 'normal standalone update stages verified activation'
    Invoke-AutomaticUpdate $autoRoot -Latest {$null} -Download {throw 'download must not run'} -AdminCheck {$false}
    Assert ((Get-ActivePackage $autoRoot).Tag -eq 'v9.9.0') 'current release stays in place'
    Invoke-AutomaticUpdate $autoRoot -Latest {throw 'Bağlantı hatası: NameResolutionFailure.'} -Download {throw 'download must not run'} -AdminCheck {$false}
    Assert ((Get-ActivePackage $autoRoot).Tag -eq 'v9.9.0') 'offline keeps current verified activation'
    Invoke-AutomaticUpdate $autoRoot -Latest {$newPackage} -Download {param($p) return ,([byte[]](1,2,3))} -AdminCheck {$false}
    Assert ((Get-ActivePackage $autoRoot).Tag -eq 'v9.9.0') 'hash failure keeps current verified activation'
    Invoke-AutomaticUpdate $autoRoot -Latest {$newPackage} -Download {param($p) return ,$newBytes} -AdminCheck {$false}
    Assert ((Get-ActivePackage $autoRoot).Tag -eq 'v9.9.1') 'next normal launch can select newer verified activation'
    Invoke-AutomaticUpdate $autoRoot -Latest {throw 'admin must not fetch'} -Download {throw 'admin must not download'} -AdminCheck {$true}
    Assert ((Get-ActivePackage $autoRoot).Tag -eq 'v9.9.1') 'elevated automatic update skipped'




    $old=Join-Path $fixture 'old [literal].tmp'
    $fresh=Join-Path $fixture 'fresh.tmp'
    $locked=Join-Path $fixture 'locked.tmp'
    $nested=Join-Path $fixture 'nested'
    New-Item -ItemType Directory -Path $nested | Out-Null
    $nestedFile=Join-Path $nested 'old.tmp'
    [IO.File]::WriteAllBytes($old,[byte[]](1,2,3))
    [IO.File]::WriteAllBytes($fresh,[byte[]](4))
    [IO.File]::WriteAllBytes($locked,[byte[]](5,6))
    [IO.File]::WriteAllBytes($nestedFile,[byte[]](7))
    New-Item -ItemType Junction -Path $junction -Target $nested | Out-Null
    Assert-Throws { Invoke-TempMaintenance -Root $junction -Cutoff ([datetime]::UtcNow) } 'junction root rejected'
    $cutoff=[datetime]::UtcNow.AddDays(-7)
    foreach($path in @($old,$locked,$nestedFile)) { [IO.File]::SetLastWriteTimeUtc($path,$cutoff.AddDays(-1)) }
    $preview=Invoke-TempMaintenance -Root $fixture -Cutoff $cutoff
    Assert ($preview.Candidates -eq 2 -and $preview.CandidateBytes -eq 5 -and $preview.Deleted -eq 0) 'preview counts eligible files only'
    Assert (Test-Path -LiteralPath $old) 'preview did not delete'
    $scan=Get-CacheFootprint @($fixture) -DirectOnly -OlderThan $cutoff -MaxMilliseconds 5000
    Assert ($scan.Found -and $scan.Files -eq 2 -and $scan.Bytes -eq 5) 'read-only aged direct files counted'
    $bounded=Get-CacheFootprint @($fixture) -MaxEntries 1 -MaxMilliseconds 5000
    Assert ($bounded.Partial -and $bounded.Entries -le 1) 'bounded metadata scan'
    $missing=Get-CacheFootprint @((Join-Path $fixture 'nonexistent')) -MaxMilliseconds 5000
    Assert (-not $missing.Found) 'missing metadata root'
    $junctionResult=Get-CacheFootprint @($junction) -MaxMilliseconds 5000
    Assert (-not $junctionResult.Found -and $junctionResult.Partial) 'no reparse traversal'
    Assert (Test-Path -LiteralPath $old) 'metadata scan never deleted'

    $lock=[IO.File]::Open($locked,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::None)
    $result=Invoke-TempMaintenance -Root $fixture -Cutoff $cutoff -Delete
    Assert ($result.Deleted -eq 1 -and $result.DeletedBytes -eq 3 -and $result.Failed -eq 1) 'accurate successful deletion counts'
    Assert (-not (Test-Path -LiteralPath $old)) 'eligible file deleted'
    Assert ((Test-Path -LiteralPath $fresh) -and (Test-Path -LiteralPath $locked) -and (Test-Path -LiteralPath $nestedFile)) 'fresh, locked and nested files preserved'
    $copy=Join-Path $fixture 'entry points'
    New-Item -ItemType Directory -Path $copy | Out-Null
    foreach ($name in @('ClearMemory.ps1','RAM_Temizle.bat','OtoTemizle_Kur.bat')) { Copy-Item -LiteralPath (Join-Path $repo $name) -Destination $copy }
    $launcher=Join-Path $copy 'RAM_Temizle.bat'
    $output=& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Join-Path $copy 'ClearMemory.ps1') -SkipUpdate -DryRun
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Legacy update handoff') 'bare legacy SkipUpdate cannot clean'
    $output=& $launcher --dry-run
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Classic automatic analysis') 'default BAT dry-run entry point'
    $output=& $launcher --clean --dry-run
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Standby') 'explicit clean BAT dry-run'
    $output=& $launcher --analyze --dry-run
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Analysis') 'explicit analysis BAT dry-run'
    $output=& $launcher --analyze --clean --dry-run
    Assert ($LASTEXITCODE -eq 2) 'conflicting BAT modes rejected'
    $output=& $launcher --unknown --dry-run
    Assert ($LASTEXITCODE -eq 2) 'unknown BAT mode rejected'
    $output=& $launcher --analyze
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'v1\.7\.3' -and ($output -join ' ').Contains('github.com/brsbrkctn')) 'real read-only analysis BAT entry point'
    $output=& $launcher --check-update --dry-run
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Verified update') 'update check dry-run'
    $output=& $launcher --install-update --dry-run
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Verified update') 'update install dry-run'
    $output=& $launcher --install-update --clean --dry-run
    Assert ($LASTEXITCODE -eq 2) 'update and clean modes conflict'

    $output=& $launcher --silent --dry-run
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Standby') 'silent BAT dry-run'
    $q=[char]34
    $invalid=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File '+$q+(Join-Path $copy 'ClearMemory.ps1')+$q+' -DryRun -Silent -ClearClipboard') -Wait -PassThru -NoNewWindow
    Assert ($invalid.ExitCode -eq 2) 'invalid mode exits without clearing clipboard'
    $installer=Join-Path $copy 'OtoTemizle_Kur.bat'
    $output=& $installer --dry-run
    $expected='-File "'+(Join-Path $copy 'ClearMemory.ps1')+'" -Silent -SkipUpdate'
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ').Contains($expected)) 'scheduled task action quotes spaces'
} finally {
    if ($null -ne $lock) { $lock.Dispose() }
    if (Test-Path -LiteralPath $junction) { [IO.Directory]::Delete($junction,$false) }
    if ($cacheJunction -and (Test-Path -LiteralPath $cacheJunction)) { [IO.Directory]::Delete($cacheJunction,$false) }
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
Write-Host 'PASS: all safe regression checks.'

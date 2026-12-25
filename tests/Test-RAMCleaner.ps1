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

$fixture=Join-Path ([IO.Path]::GetTempPath()) ('RAMCleaner test '+[guid]::NewGuid())
New-Item -ItemType Directory -Path $fixture | Out-Null
$lock=$null
$junction=Join-Path $fixture 'junction'
try {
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
    $lock=[IO.File]::Open($locked,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::None)
    $result=Invoke-TempMaintenance -Root $fixture -Cutoff $cutoff -Delete
    Assert ($result.Deleted -eq 1 -and $result.DeletedBytes -eq 3 -and $result.Failed -eq 1) 'accurate successful deletion counts'
    Assert (-not (Test-Path -LiteralPath $old)) 'eligible file deleted'
    Assert ((Test-Path -LiteralPath $fresh) -and (Test-Path -LiteralPath $locked) -and (Test-Path -LiteralPath $nestedFile)) 'fresh, locked and nested files preserved'
    $copy=Join-Path $fixture 'entry points'
    New-Item -ItemType Directory -Path $copy | Out-Null
    foreach ($name in @('ClearMemory.ps1','RAM_Temizle.bat','OtoTemizle_Kur.bat')) { Copy-Item -LiteralPath (Join-Path $repo $name) -Destination $copy }
    $launcher=Join-Path $copy 'RAM_Temizle.bat'
    $output=& $launcher --dry-run
    Assert ($LASTEXITCODE -eq 0 -and ($output -join ' ') -match 'DRY RUN: Standby') 'BAT dry-run entry point'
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
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
Write-Host 'PASS: all safe regression checks.'

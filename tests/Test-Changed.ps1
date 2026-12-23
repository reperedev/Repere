<#
.SYNOPSIS
    Runs the tests of what changed: the unit tests, and with -UI the sessions of Test-RepereUI.ps1, that exercise the
    files changed (tests\TestMap.psd1).
.DESCRIPTION
    The files changed are those given with -Path, or by default what git says changed since -Base (the commits of the
    branch), in the index and in the working tree, new files included. Each file's tests come from TestMap.psd1; a
    file of tests\Unit is its own test; a file of src that the map doesn't have runs every unit test and every UI
    session, and says so.
    Test-RepereUI.ps1 itself is compared with its version in -Base: only the sessions that go through the functions
    changed (UISelection.ps1), or every one when that can't tell, or with -Path.
    TestMap.psd1's Always tests run as soon as one of Repère's files or tests changed. Without -UI, the UI sessions
    are only named, with the command that runs them: they open Repère's window, which takes the desktop meanwhile.
.PARAMETER Path
    The files changed, relative to the repository or full paths. By default, from git.
.PARAMETER Base
    What the branch is compared with, without -Path: origin/master by default.
.PARAMETER UI
    Also runs the UI sessions, after the unit tests.
.PARAMETER Quick
    Only TestMap.psd1's Always tests, which check the whole repository in seconds: what .githooks\pre-push runs.
.PARAMETER List
    Runs nothing: returns what would run (Unit, UI, UIWhy, Files and Unmapped).
.EXAMPLE
    pwsh -File .\tests\Test-Changed.ps1
.EXAMPLE
    pwsh -File .\tests\Test-Changed.ps1 -Path src\RestartDialog.ps1 -UI
#>
param(
    [string[]]$Path,
    [string]$Base = 'origin/master',
    [switch]$UI,
    [switch]$Quick,
    [switch]$List
)

$ErrorActionPreference = 'Stop'
if ($Quick -and $UI) { throw '-Quick runs no UI session: give -Quick or -UI.' }
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$map = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'TestMap.psd1')
# The UI sessions, in the order a run goes through them, and how long each takes.
$sessionTable = @((Import-PowerShellDataFile (Join-Path $PSScriptRoot 'UISessions.psd1')).Sessions)
$unitFolder = Join-Path $PSScriptRoot 'Unit'
. (Join-Path $PSScriptRoot 'UISelection.ps1')

function ConvertTo-RepoPath([string]$File) {
    # A path as the map has it: relative to the repository, with forward slashes.
    $full = if ([System.IO.Path]::IsPathRooted($File)) { $File } else { Join-Path $repo $File }
    [System.IO.Path]::GetRelativePath($repo, [System.IO.Path]::GetFullPath($full)) -replace '\\', '/'
}

function Get-GitName([string[]]$Arguments) {
    # What a git command gives, line by line: file names, mostly. Each call is checked on its own: a -Base git doesn't
    # know fails only the first one, and the others' success would read as « nothing changed ». Names as they are
    # (Repère.cmd, not "Rep\303\250re.cmd"), read as UTF-8 whatever the console's code page.
    $consoleEncoding = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
        $output = @(& git -C $repo -c core.quotepath=off @Arguments 2>&1)
    }
    finally { [Console]::OutputEncoding = $consoleEncoding }
    if ($LASTEXITCODE) {
        $said = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }) -join ' '
        throw "git $($Arguments -join ' ') failed (exit code $LASTEXITCODE): git couldn't say what changed since $Base. $said"
    }
    # Its warnings (line endings) aren't names.
    $output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" }
}

function Select-ChangedUISession {
    # The sessions the changes to Test-RepereUI.ps1 since -Base go through (Select-UISession).
    $everyOne = { param($why) @{ Sessions = @('*'); Why = @("every session: $why") } }
    $file = 'tests/Test-RepereUI.ps1'
    if ($Path) { return & $everyOne 'with -Path, nothing says what changed in Test-RepereUI.ps1' }
    if (-not (Test-Path -LiteralPath (Join-Path $repo $file))) { return & $everyOne 'Test-RepereUI.ps1 is gone' }
    $start = Get-GitName 'merge-base', $Base, 'HEAD' | Select-Object -First 1
    if (-not (Get-GitName 'ls-tree', '--name-only', $start, '--', $file)) { return & $everyOne "Test-RepereUI.ps1 isn't in $Base" }
    Select-UISession -Before ((Get-GitName 'show', "${start}:$file") -join "`n") -After ([System.IO.File]::ReadAllText((Join-Path $repo $file)))
}

$files = if ($Path) { @($Path | ForEach-Object { ConvertTo-RepoPath $_ }) }
else {
    $changed = @(
        Get-GitName 'diff', '--name-only', "$Base...HEAD"
        Get-GitName 'diff', '--name-only', '--cached'
        Get-GitName 'diff', '--name-only'
        Get-GitName 'ls-files', '--others', '--exclude-standard'
    )
    @($changed | Where-Object { $_ })
}
$files = @($files | Sort-Object -Unique)

$unit = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$sessions = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$allUnit = $allUI = $false
$unmapped = [System.Collections.Generic.List[string]]::new()
$tested = $false
$uiWhy = @()
foreach ($file in $files) {
    $entry = $map.Files[$file]
    if ($file -match '^tests/Unit/(?<name>[^/]+)\.Tests\.ps1$') {
        $null = $unit.Add($Matches.name)
        $tested = $true
    }
    elseif ($entry) {
        if ($entry.Unit -contains '*') { $allUnit = $true } else { foreach ($name in @($entry.Unit)) { $null = $unit.Add($name) } }
        $entryUI = @($entry.UI)
        if ($file -eq 'tests/Test-RepereUI.ps1' -and -not $Quick) {
            $selected = Select-ChangedUISession
            $entryUI = $selected.Sessions
            $uiWhy = $selected.Why
        }
        if ($entryUI -contains '*') { $allUI = $true } else { foreach ($name in $entryUI) { $null = $sessions.Add($name) } }
        $tested = $true
    }
    elseif ($file -match '^src/') {
        # A file the map doesn't have (new, or an image or a font): every test rather than none.
        $unmapped.Add($file)
        $allUnit = $allUI = $tested = $true
    }
}
if ($tested) { foreach ($name in $map.Always) { $null = $unit.Add($name) } }
if ($allUnit) {
    $unit.Clear()
    foreach ($test in Get-ChildItem $unitFolder -Filter *.Tests.ps1) { $null = $unit.Add($test.Name -replace '\.Tests\.ps1$') }
}
if ($Quick) {
    $unit.Clear()
    if ($tested) { foreach ($name in $map.Always) { $null = $unit.Add($name) } }
    $allUI = $false
    $sessions.Clear()
}
# A test file that was deleted has nothing to run.
$unitNames = @($unit | Where-Object { Test-Path (Join-Path $unitFolder "$_.Tests.ps1") })
$uiNames = if ($allUI) { @('*') } else { @($sessionTable | ForEach-Object { $_.Name } | Where-Object { $sessions.Contains($_) }) }

if ($List) {
    return [pscustomobject]@{ Files = $files; Unit = $unitNames; UI = $uiNames; UIWhy = $uiWhy; Unmapped = @($unmapped) }
}

foreach ($file in $unmapped) { Write-Warning "$file isn't in tests\TestMap.psd1: every test runs. A script needs its entry there." }
if (-not $files.Count) { Write-Host 'Nothing changed.'; exit 0 }
Write-Host "Changed: $($files -join ', ')"
foreach ($line in $uiWhy) { Write-Host "Test-RepereUI.ps1: $line" }

$failed = 0
if ($unitNames.Count) {
    Write-Host "Unit tests: $($unitNames -join ', ')"
    Import-Module Pester -RequiredVersion 5.7.1 -ErrorAction Stop
    $configuration = New-PesterConfiguration
    $configuration.Run.Path = @($unitNames | ForEach-Object { Join-Path $unitFolder "$_.Tests.ps1" })
    $configuration.Run.PassThru = $true
    $configuration.Output.Verbosity = 'Normal'
    $result = Invoke-Pester -Configuration $configuration
    $failed += $result.FailedCount + $result.FailedContainersCount
}
else { Write-Host 'Unit tests: none for these files.' }

# In a PowerShell of its own, as it exits with its result. Through -Command: -File can't give -Only a list.
$uiCommand = "& '.\tests\Test-RepereUI.ps1'" + $(if (-not $allUI) { ' -Only ' + (@($uiNames | ForEach-Object { "'$_'" }) -join ', ') })
# How long they take, about (UISessions.psd1; a session that runs within another one doesn't count).
$runs = { param($name) $allUI -or $uiNames -contains $name }
$uiSeconds = ($sessionTable | Where-Object { (& $runs $_.Name) -and -not ($_.Within -and (& $runs $_.Within)) } | ForEach-Object { [double]$_.Seconds } | Measure-Object -Sum).Sum
$uiSaid = "$(if ($allUI) { 'all' } else { $uiNames -join ', ' }) (about $([Math]::Max(1, [Math]::Round($uiSeconds / 60))) min)"
if ($Quick) { Write-Host 'Quick checks only: without -Quick, the tests of the files changed too.' }
elseif (-not $uiNames.Count) { Write-Host 'UI sessions: none for these files.' }
elseif ($UI) {
    Write-Host "UI sessions: $uiSaid"
    Push-Location $repo
    try { & (Get-Process -Id $PID).Path -NoProfile -Command $uiCommand }
    finally { Pop-Location }
    if ($LASTEXITCODE) { $failed++ }
}
else {
    Write-Host "UI sessions: $uiSaid. To run them (Repère's window takes the desktop meanwhile):"
    Write-Host "  pwsh -NoProfile -Command `"$uiCommand`""
}
exit [int]($failed -gt 0)

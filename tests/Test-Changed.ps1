<#
.SYNOPSIS
    Runs the tests of what changed: the unit tests, and with -UI the sessions of Test-RepereUI.ps1, that exercise the
    files changed (tests\TestMap.psd1).
.DESCRIPTION
    The files changed are those given with -Path, or by default what git says changed since -Base (the commits of the
    branch), in the index and in the working tree, new files included. Each file's tests come from TestMap.psd1; a
    file of tests\Unit is its own test; a file of src that the map doesn't have runs every unit test, and says so.
    TestMap.psd1's Always tests run as soon as one of Repère's files or tests changed. Without -UI, the UI sessions
    are only named, with the command that runs them: they open Repère's window, which takes the desktop meanwhile.
.PARAMETER Path
    The files changed, relative to the repository or full paths. By default, from git.
.PARAMETER Base
    What the branch is compared with, without -Path: origin/master by default.
.PARAMETER UI
    Also runs the UI sessions, after the unit tests.
.PARAMETER List
    Runs nothing: returns what would run (Unit, UI, Files and Unmapped).
.EXAMPLE
    pwsh -File .\tests\Test-Changed.ps1
.EXAMPLE
    pwsh -File .\tests\Test-Changed.ps1 -Path src\RestartDialog.ps1 -UI
#>
param(
    [string[]]$Path,
    [string]$Base = 'origin/master',
    [switch]$UI,
    [switch]$List
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$map = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'TestMap.psd1')
$unitFolder = Join-Path $PSScriptRoot 'Unit'

function ConvertTo-RepoPath([string]$File) {
    # A path as the map has it: relative to the repository, with forward slashes.
    $full = if ([System.IO.Path]::IsPathRooted($File)) { $File } else { Join-Path $repo $File }
    [System.IO.Path]::GetRelativePath($repo, [System.IO.Path]::GetFullPath($full)) -replace '\\', '/'
}

$files = if ($Path) { @($Path | ForEach-Object { ConvertTo-RepoPath $_ }) }
else {
    $changed = @(
        & git -C $repo diff --name-only "$Base...HEAD"
        & git -C $repo diff --name-only --cached
        & git -C $repo diff --name-only
        & git -C $repo ls-files --others --exclude-standard
    )
    if ($LASTEXITCODE) { throw "git couldn't say what changed since $Base." }
    @($changed | Where-Object { $_ })
}
$files = @($files | Sort-Object -Unique)

$unit = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$sessions = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$allUnit = $allUI = $false
$unmapped = [System.Collections.Generic.List[string]]::new()
$tested = $false
foreach ($file in $files) {
    $entry = $map.Files[$file]
    if ($file -match '^tests/Unit/(?<name>[^/]+)\.Tests\.ps1$') {
        $null = $unit.Add($Matches.name)
        $tested = $true
    }
    elseif ($entry) {
        if ($entry.Unit -contains '*') { $allUnit = $true } else { foreach ($name in @($entry.Unit)) { $null = $unit.Add($name) } }
        if ($entry.UI -contains '*') { $allUI = $true } else { foreach ($name in @($entry.UI)) { $null = $sessions.Add($name) } }
        $tested = $true
    }
    elseif ($file -match '^src/.+\.(ps1|psm1|psd1)$') {
        # A file the map doesn't have yet: every unit test rather than none.
        $unmapped.Add($file)
        $allUnit = $tested = $true
    }
}
if ($tested) { foreach ($name in $map.Always) { $null = $unit.Add($name) } }
if ($allUnit) {
    $unit.Clear()
    foreach ($test in Get-ChildItem $unitFolder -Filter *.Tests.ps1) { $null = $unit.Add($test.Name -replace '\.Tests\.ps1$') }
}
# A test file that was deleted has nothing to run.
$unitNames = @($unit | Where-Object { Test-Path (Join-Path $unitFolder "$_.Tests.ps1") })
$uiNames = if ($allUI) { @('*') } else { @($sessions) }

if ($List) {
    return [pscustomobject]@{ Files = $files; Unit = $unitNames; UI = $uiNames; Unmapped = @($unmapped) }
}

foreach ($file in $unmapped) { Write-Warning "$file isn't in tests\TestMap.psd1: every unit test runs. Add its entry." }
if (-not $files.Count) { Write-Host 'Nothing changed.'; exit 0 }
Write-Host "Changed: $($files -join ', ')"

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
if (-not $uiNames.Count) { Write-Host 'UI sessions: none for these files.' }
elseif ($UI) {
    Write-Host "UI sessions: $(if ($allUI) { 'all' } else { $uiNames -join ', ' })"
    Push-Location $repo
    try { & (Get-Process -Id $PID).Path -NoProfile -Command $uiCommand }
    finally { Pop-Location }
    if ($LASTEXITCODE) { $failed++ }
}
else {
    Write-Host "UI sessions: $(if ($allUI) { 'all' } else { $uiNames -join ', ' }). To run them (Repère's window takes the desktop meanwhile):"
    Write-Host "  pwsh -NoProfile -Command `"$uiCommand`""
}
exit [int]($failed -gt 0)

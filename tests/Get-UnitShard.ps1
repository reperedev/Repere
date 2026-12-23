<#
.SYNOPSIS
    The unit test files of one of CI's jobs, which run them side by side.
.DESCRIPTION
    Shares the files of tests\Unit among the jobs, the longest first, each to the job with the least so far. Each job works
    it out on its own, the same way. Every file has a job: one without a duration below counts as a short one.
    tests\Unit\TestMap.Tests.ps1 checks it.
.PARAMETER Shard
    « number/count »: 2/3 is the second of three.
.EXAMPLE
    pwsh -File .\tests\Get-UnitShard.ps1 -Shard 2/3
#>
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[1-9]\d*/[1-9]\d*$')]
    [string]$Shard
)

$ErrorActionPreference = 'Stop'

# About how long each of the slow files takes on CI, in seconds (its log says it for each). The others: 2.
$seconds = @{
    DhcpPage = 150; SccmProbe = 47; Sccm = 43; DhcpProbe = 38; StaticChecks = 25; Timeouts = 22; RemoteAccess = 18; ADFidelity = 16
    Dhcp = 15; Groups = 10; ComputerDhcp = 9; Startup = 8; NextName = 7; ComputerGuard = 6; DhcpReadOnly = 6; Language = 6
    TestMap = 25; Launcher = 5; SecurityLauncher = 5; OuTree = 4; PCSpecs = 3; UserDetails = 3
}

$number, $count = [int[]]($Shard -split '/')
if ($number -gt $count) { throw "-Shard $Shard`: there's no shard $number of $count." }
$files = @(Get-ChildItem (Join-Path $PSScriptRoot 'Unit') -Filter *.Tests.ps1 | ForEach-Object {
        $name = $_.Name -replace '\.Tests\.ps1$'
        [pscustomobject]@{ Name = $name; Path = $_.FullName; Seconds = $(if ($seconds.ContainsKey($name)) { $seconds[$name] } else { 2 }) }
    })
$load = [int[]]::new($count)
$mine = foreach ($file in $files | Sort-Object { - $_.Seconds }, Name) {
    $least = 0
    for ($i = 1; $i -lt $count; $i++) { if ($load[$i] -lt $load[$least]) { $least = $i } }
    $load[$least] += $file.Seconds
    if ($least + 1 -eq $number) { $file.Path }
}
@($mine | Sort-Object)

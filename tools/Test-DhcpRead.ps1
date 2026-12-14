# Asks the DHCP servers what Repère's DHCP tab and its Network (DHCP) card would read from them, before trusting either:
# whether the DhcpServer module loads here and how, which servers AD authorizes, what each answers to the account that runs
# this, how long a call takes, and what an error, a refused account or an address with no lease looks like. Read-only: it
# only calls the module's Get- cmdlets. Not part of Repère: one file, to copy to the PC a technician will use Repère on, and
# to run as that technician (it needs the RSAT DHCP Server tools, which Repère needs too).
#
#   pwsh -NoProfile -ExecutionPolicy Bypass -File Test-DhcpRead.ps1
#
# Without parameters it reads every server AD authorizes, and the leases of one scope: the largest active one. -Server reads
# one server only (its name, its first label or its address); -ScopeId says which scope's leases to read instead (its
# ScopeId, on the first server that has it).
#
# What it prints is meant to be pasted elsewhere: counts, durations, property names, types and error codes. No value: no
# server, scope, address, MAC address, host name or user. The servers are numbered (Server 1, 2...) in the order AD lists them,
# and the scopes in the order each server gives them. An error is its types and codes, never its message. Read the output
# once before you paste it. It's also in %TEMP%\DhcpProbe.txt, line by line, should the window close. -Detail adds the
# errors' own messages on screen, which name servers: for you, not to paste.
#
# It ends with a time limit for each of Dhcp.ps1's four reads (the list of servers, a server, a scope, an address): three times
# what it measured, up to a multiple of 10 seconds, and never under the limit Dhcp.ps1 has today.
#Requires -Version 7.2
[CmdletBinding()]
param(
    # Checked below, with a message that doesn't repeat what was typed, as a parameter's own check does.
    [string]$Server,
    [string]$ScopeId,
    # How long one call may take, in seconds. Loading the module has twice that.
    [int]$Limit = 120,
    # How long one past it may take to stop, in seconds.
    [int]$StopLimit = 10,
    [switch]$Detail
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# --- What is printed -------------------------------------------------------------------------------------------------

$script:OutFile = Join-Path ([System.IO.Path]::GetTempPath()) 'DhcpProbe.txt'
try { [System.IO.File]::WriteAllText($script:OutFile, '') } catch { $script:OutFile = $null }

function Write-Line([string]$Text = '') {
    # One line of the output, as pipeline output so it can be redirected, and in the file.
    Write-Output $Text
    if ($script:OutFile) { try { [System.IO.File]::AppendAllText($script:OutFile, "$Text`r`n") } catch { $script:OutFile = $null } }
}

$script:Hidden = [ordered]@{}
function Add-Hidden([string]$Text, [string]$Label) {
    # A name never to print. Under 3 characters, it would replace parts of ordinary words.
    if ($Text.Trim().Length -ge 3 -and -not $script:Hidden.Contains($Text)) { $script:Hidden[$Text] = "<$Label>" }
}

function Hide-Name([string]$Text) {
    # For what comes from a server or from an error; the probe's own words are left alone. The longest names first: a
    # server's full name before its short one. Then, whatever the names known, any address and any MAC address.
    foreach ($name in @($script:Hidden.Keys | Sort-Object Length -Descending)) {
        $Text = [regex]::Replace($Text, "(?<!\w)$([regex]::Escape($name))(?!\w)", $script:Hidden[$name], 'IgnoreCase, CultureInvariant')
    }
    $Text = [regex]::Replace($Text, '(?<![\w-])[0-9a-fA-F]{2}(?:[-:][0-9a-fA-F]{2}){5}(?![\w-])', '<mac>')
    [regex]::Replace($Text, '(?<![\d.])\d{1,3}(?:\.\d{1,3}){3}(?![\d.])', '<address>')
}

function Get-FailureException($Failure) {
    if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure.Exception } else { $Failure }
}

function Get-InnerFailure($Failure) {
    # What's inside an exception: an error that stopped a command is in the exception that stopped it.
    if ($Failure.InnerException) { $Failure.InnerException }
    elseif ($Failure -is [System.Management.Automation.ActionPreferenceStopException] -and $Failure.ErrorRecord) { $Failure.ErrorRecord.Exception }
}

function Get-FailureId($Failure) {
    # An error's id, when it's an identifier and a command's name: the id of an error thrown as a text is that text.
    $record = if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure }
              elseif ($Failure -is [System.Management.Automation.IContainsErrorRecord]) { $Failure.ErrorRecord }
    if ($record -and $record.FullyQualifiedErrorId -match '^\w+,[\w.]+$') { $record.FullyQualifiedErrorId }
}

function Format-Failure($Failure) {
    # An error as its types and codes, from the outside in, then its ids. A CIM error (what the module's cmdlets give over
    # WinRM) has its own code, in its error data (error_Code), which is the one that says what happened; an error that came
    # through the Windows PowerShell compatibility session says the type it was over there.
    $parts = [System.Collections.Generic.List[string]]::new()
    $ids = [System.Collections.Generic.List[string]]::new()
    $id = Get-FailureId $Failure
    if ($id) { $ids.Add($id) }
    $item = Get-FailureException $Failure
    for ($depth = 0; $item -and $depth -lt 6; $depth++) {
        $text = '{0} 0x{1:X8}' -f $item.GetType().Name, $item.HResult
        foreach ($name in 'ErrorCode', 'NativeErrorCode', 'ExtendStatusErrorCode', 'StatusCode') {
            $property = $item.PSObject.Properties[$name]
            # A number, or an enum's name.
            if ($property -and $property.Value -is [ValueType]) { $text += " $name=$($property.Value)" }
        }
        $data = $item.PSObject.Properties['ErrorData']
        if ($data -and $data.Value -and $data.Value.PSObject.Properties['CimInstanceProperties']) {
            $code = $data.Value.CimInstanceProperties['error_Code']
            if ($code -and $null -ne $code.Value) { $text += ' error_Code=0x{0:X8}' -f ([int64]$code.Value -band 0xFFFFFFFFL) }
        }
        $remote = $item.PSObject.Properties['SerializedRemoteException']
        if ($remote -and $remote.Value) { $text += " remote=$((@($remote.Value.PSObject.TypeNames)[0]) -replace '^Deserialized\.')" }
        $parts.Add($text)
        $id = Get-FailureId $item
        if ($id -and -not $ids.Contains($id)) { $ids.Add($id) }
        $item = Get-InnerFailure $item
    }
    "$($parts -join ' > ')$(if ($ids.Count) { " [$($ids -join '; ')]" })"
}

function Get-FailureMessage($Failure) {
    $item = Get-FailureException $Failure
    while ($inner = Get-InnerFailure $item) { $item = $inner }
    $item.Message
}

function Get-FailureKind($Failure) {
    # What Dhcp.ps1 makes of an error (Errors.ps1's Get-ErrorKind, and Get-DhcpFailureReason's order): 'module' (a command
    # that isn't there), 'stale DNS', 'access denied', 'WinRM', 'RPC', 'namespace' (a code it knows, that has no words of its
    # own), 'not found' (none of those, and the DHCP server's own answer that there's nothing: ERROR_NOT_FOUND, 1168 or
    # 0x80070490, or one of its codes from 20000 to 20999, as Test-DhcpNotFound), or '' for an error with no code it knows.
    # By the codes and types in it, never by its message, which is in Windows' language: a code is a number in an exception
    # or a CIM error, or in an id (0x80070490, 'DHCP 20013,Get-DhcpServerv4Lease', 'WIN32 1168,...'). Dhcp.ps1 takes 'not found', on a
    # call that may find nothing (a server without failover, an address without a lease), for nothing found, and any
    # other for a failure.
    $codes = @{ 5L = 'access denied'; 1722L = 'RPC'; 0x80041003L = 'access denied'; 0x80338012L = 'WinRM'; 0x8004100EL = 'namespace'; 0x80090322L = 'stale DNS' }
    $kinds = [System.Collections.Generic.List[string]]::new()
    $found = [System.Collections.Generic.List[int64]]::new()
    $pending = [System.Collections.Generic.Queue[object]]::new()
    $seen = [System.Collections.Generic.HashSet[object]]::new()
    $pending.Enqueue($Failure)
    $addHex = {
        param($text)
        if ("$text" -match '^(?:HRESULT )?0x([0-9a-f]{8})\b') { $found.Add([Convert]::ToInt64($Matches[1], 16)) }
        # The ids of an error the DHCP cmdlets give: 'DHCP 20013,Get-DhcpServerv4Lease', 'WIN32 1168,...' and 'Windows System Error 1168,...'.
        elseif ("$text" -match '^(?:DHCP|WIN32|Windows System Error)\s+(\d{1,10})\b') { $found.Add([int64]$Matches[1]) }
    }
    while ($pending.Count -and $seen.Count -lt 50) {
        $item = $pending.Dequeue()
        if ($null -eq $item -or $item -is [string] -or -not $seen.Add($item)) { continue }
        if ($item -is [System.Management.Automation.ErrorRecord]) {
            & $addHex $item.FullyQualifiedErrorId
            $pending.Enqueue($item.Exception)
            continue
        }
        if ($item -isnot [System.Exception]) {
            if ($item -is [System.Collections.IEnumerable]) { foreach ($each in $item) { $pending.Enqueue($each) } }
            continue
        }
        if ($item -is [System.Management.Automation.CommandNotFoundException] -or $item -is [System.IO.FileNotFoundException]) { $kinds.Add('module') }
        if ($item -is [System.UnauthorizedAccessException]) { $kinds.Add('access denied') }
        $found.Add($item.HResult)
        if ("$($item.Message)" -match '\b0x80090322\b') { $kinds.Add('stale DNS') }
        foreach ($name in 'ErrorCode', 'NativeErrorCode') {
            $property = $item.PSObject.Properties[$name]
            if (-not $property -or $null -eq $property.Value) { continue }
            if ($property.Value -is [enum]) { if ("$($property.Value)" -in 'AccessDenied', 'InvalidNamespace') { $kinds.Add($(if ("$($property.Value)" -eq 'AccessDenied') { 'access denied' } else { 'namespace' })) } }
            elseif ($property.Value -is [int] -or $property.Value -is [uint32] -or $property.Value -is [int64]) { $found.Add([int64]$property.Value) }
        }
        $status = $item.PSObject.Properties['StatusCode']
        if ($item.GetType().FullName -eq 'Microsoft.Management.Infrastructure.CimException' -and $status -and $status.Value -eq 2) { $kinds.Add('access denied') }
        $data = $item.PSObject.Properties['ErrorData']
        if ($data -and $data.Value -and $data.Value.PSObject.Properties['CimInstanceProperties']) {
            $code = $data.Value.CimInstanceProperties['error_Code']
            if ($code -and $null -ne $code.Value) { $found.Add([int64]$code.Value) }
        }
        $messageId = $item.PSObject.Properties['MessageId']
        if ($messageId) { & $addHex $messageId.Value }
        $pending.Enqueue($item.InnerException)
        foreach ($name in 'InnerExceptions', 'ErrorRecord', 'SerializedRemoteException') {
            $property = $item.PSObject.Properties[$name]
            if ($property) { $pending.Enqueue($property.Value) }
        }
    }
    foreach ($code in $found) {
        $value = $code -band 0xFFFFFFFFL
        # An HRESULT of FACILITY_WIN32 holds a Win32 code: 0x800706BA is 1722.
        if (($value -band 0xFFFF0000L) -eq 0x80070000L) { $value = $value -band 0xFFFF }
        if ($codes.ContainsKey($value)) { $kinds.Add($codes[$value]) }
        if ($value -eq 1168 -or ($value -ge 20000 -and $value -le 20999)) { $kinds.Add('not found') }
    }
    foreach ($kind in 'module', 'stale DNS', 'access denied', 'WinRM', 'RPC', 'namespace', 'not found') { if ($kind -in $kinds) { return $kind } }
    ''
}

function Get-SuggestedLimit([double]$Milliseconds, [int]$Current) {
    # A time limit, in seconds, for a read that took $Milliseconds: three times that, up to a multiple of 10, and never under
    # $Current, the limit Dhcp.ps1 has.
    [int][Math]::Max($Current, [Math]::Ceiling($Milliseconds / 1000 * 3 / 10) * 10)
}

# --- What the probe is asked for -------------------------------------------------------------------------------------

if ($Limit -lt 1 -or $Limit -gt 600 -or $StopLimit -lt 1 -or $StopLimit -gt 600) { Write-Output 'Give -Limit and -StopLimit from 1 to 600 seconds.'; exit 1 }
$Server = $Server.Trim()
if ($Server -and $Server -notmatch '^[A-Za-z0-9_.-]{1,255}$') { Write-Output 'Give -Server as a server''s name (or its first label, or its address).'; exit 1 }
$ScopeId = $ScopeId.Trim()
$wanted = $null
if ($ScopeId -and (-not [System.Net.IPAddress]::TryParse($ScopeId, [ref]$wanted) -or $wanted.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork)) {
    Write-Output 'Give -ScopeId as an IPv4 address (the scope''s ScopeId).'
    exit 1
}
if ($wanted) { $ScopeId = $wanted.ToString() }

Add-Hidden $Server 'server'
Add-Hidden ($Server -split '\.')[0] 'server'
Add-Hidden $ScopeId 'scope'
Add-Hidden "$env:USERNAME" 'user'
Add-Hidden "$env:USERDOMAIN" 'domain'
Add-Hidden "$env:USERDNSDOMAIN" 'domain'
Add-Hidden "$env:COMPUTERNAME" 'this computer'

# What Dhcp.ps1 allows each of its reads today, in seconds (DhcpListSeconds, DhcpServerSeconds, DhcpScopeSeconds,
# DhcpFindSeconds): tests\Unit\DhcpProbe.Tests.ps1 checks that they're still the same.
$script:Current = [ordered]@{ list = 30; server = 60; scope = 120; find = 30 }

# --- One runspace, kept open: every step runs in it, as Repère's DHCP reads would ------------------------------------

function New-ProbeRunspace {
    $runspace = [runspacefactory]::CreateRunspace()
    $runspace.Open()
    $runspace
}

$script:Runspace = New-ProbeRunspace
# A call that doesn't stop holds its runspace (Stuck): it's left there (Abandoned), and another takes over
# (Restore-Probe).
$script:Stuck = $false
$script:Abandoned = 0

# What the steps share. Everything read is read there, so that only names, types and counts come out. The addresses of
# the scope read (one with a lease, one without) stay in the runspace, for the steps that look an address up.
$script:Helpers = {
    $ErrorActionPreference = 'Stop'

    function Get-TypeText($Value) {
        # A value's type, as its type name says it: a copy of it when it came through the compatibility session.
        if ($null -eq $Value) { return 'null' }
        $name = [string]@($Value.PSObject.TypeNames)[0]
        $short = @(($name -replace '^Deserialized\.') -split '\.')[-1]
        if ($name.StartsWith('Deserialized.')) { "copy of $short" } else { $short }
    }

    function Get-PropertyName($Row) {
        @($Row.PSObject.Properties | ForEach-Object Name | Where-Object { $_ -notmatch '^(PS|Cim)' -and $_ -ne 'RunspaceId' } | Sort-Object -Unique)
    }

    function Get-Shape($Rows, [string[]]$Wanted) {
        # The properties Dhcp.ps1 reads, each with its type (from the first row with a value for it), and those a row doesn't have.
        $present = [System.Collections.Generic.List[string]]::new()
        $missing = [System.Collections.Generic.List[string]]::new()
        $sample = @($Rows | Select-Object -First 200)
        foreach ($name in $Wanted) {
            $has = $false
            $type = ''
            foreach ($each in $sample) {
                $property = $each.PSObject.Properties[$name]
                if (-not $property) { continue }
                $has = $true
                if ($null -ne $property.Value) { $type = Get-TypeText $property.Value; break }
            }
            if (-not $has) { $missing.Add($name) } else { $present.Add("$name $(if ($type) { $type } else { 'empty' })") }
        }
        [pscustomobject]@{ Present = $present.ToArray(); Missing = $missing.ToArray() }
    }

    function ConvertTo-AddressNumber([string]$Text) {
        $ip = $null
        if (-not [System.Net.IPAddress]::TryParse($Text, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return }
        $bytes = $ip.GetAddressBytes()
        [array]::Reverse($bytes)
        [BitConverter]::ToUInt32($bytes, 0)
    }

    function ConvertFrom-AddressNumber([uint32]$Number) {
        $bytes = [BitConverter]::GetBytes($Number)
        [array]::Reverse($bytes)
        [System.Net.IPAddress]::new($bytes).ToString()
    }
}

function Invoke-Step([scriptblock]$Script, [hashtable]$With = @{}, [int]$Seconds = $Limit) {
    # Runs $Script in the runspace: its output (Value, the last one), or why not (Text, Failure), and how long it took.
    # Past the limit it's asked to stop (TimedOut); one that doesn't keeps the runspace (Stuck).
    $result = [pscustomobject]@{ Ok = $false; Ms = 0; Value = $null; Failure = $null; Text = ''; Warnings = 0; TimedOut = $false }
    if ($script:Stuck) { $result.Text = 'NOT RUN: an earlier step holds the runspace'; return $result }
    $shell = [powershell]::Create()
    $shell.Runspace = $script:Runspace
    $null = $shell.AddScript([string]$script:Helpers, $false).AddStatement().AddScript([string]$Script).AddParameters($With)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    # What the module's own code writes to the console would go past everything above.
    $consoleOut, $consoleError = [Console]::Out, [Console]::Error
    [Console]::SetOut([System.IO.TextWriter]::Null)
    [Console]::SetError([System.IO.TextWriter]::Null)
    try {
        $handle = $shell.BeginInvoke()
        if ($handle.AsyncWaitHandle.WaitOne($Seconds * 1000)) {
            try {
                $output = @($shell.EndInvoke($handle))
                $result.Ok = $true
                if ($output.Count) { $result.Value = $output[-1] }
            }
            catch {
                # EndInvoke's own exception holds the script's.
                $result.Failure = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_ }
                $result.Text = "ERROR $(Hide-Name (Format-Failure $result.Failure))"
            }
            $result.Ms = $watch.ElapsedMilliseconds
            $result.Warnings = $shell.Streams.Warning.Count
            $shell.Dispose()
        }
        else {
            $result.Ms = $watch.ElapsedMilliseconds
            $result.TimedOut = $true
            $stop = $shell.BeginStop($null, $null)
            $script:Stuck = -not $stop.AsyncWaitHandle.WaitOne($StopLimit * 1000)
            $result.Text = "NO ANSWER in $Seconds s; $(if ($script:Stuck) { "did not stop in $StopLimit s" } else { "stopped in $($watch.ElapsedMilliseconds - $result.Ms) ms" })"
            if (-not $script:Stuck) { $shell.Dispose() }
        }
    }
    finally {
        [Console]::SetOut($consoleOut)
        [Console]::SetError($consoleError)
    }
    $result
}

function Get-Why($Step) {
    # Why a step failed, in the kinds Dhcp.ps1 words its failures by: access denied, WinRM, RPC, a stale DNS record, the
    # module; any other is « other » with the error's type.
    if ($Step.TimedOut) { return 'no answer in time' }
    # A step marked « NOT RUN », after the runspace was abandoned, has no error.
    if (-not $Step.Failure) { return 'not run' }
    $kind = Get-FailureKind $Step.Failure
    if ($kind) { return $kind }
    "other ($((Get-FailureException $Step.Failure).GetType().Name))"
}

function Write-Step([string]$Label, $Step, [string]$Found, [switch]$MayFindNothing) {
    # A step's line: how long it took, then what it found, or why not and what Dhcp.ps1 makes of it. A call that may find
    # nothing (-MayFindNothing) and throws says whether Dhcp.ps1 reads its error as nothing or as a failure. After one that
    # kept the runspace, a new one.
    $text = if ($Step.Ok) { $Found } else { $Step.Text }
    if (-not $Step.Ok -and $Step.Failure) {
        $kind = Get-FailureKind $Step.Failure
        $text += if ($MayFindNothing -and $kind -eq 'not found') { '  -> Dhcp.ps1 reads it as: nothing found' }
                 elseif ($MayFindNothing) { "  -> Dhcp.ps1 reads it as a FAILURE: $(Get-Why $Step)" }
                 else { "  -> $(Get-Why $Step)" }
    }
    if ($Step.Warnings) { $text += " ($($Step.Warnings) warning(s))" }
    Write-Line ('  {0,-44} {1,7} ms  {2}' -f $Label, $Step.Ms, $text)
    # To the screen only, never in the pipeline: the message names servers, and `| clip` or `> file` would keep it.
    if ($Detail -and $Step.Failure) { Write-Host "      (don't paste) $(Get-FailureMessage $Step.Failure)" }
    if ($script:Stuck) { Restore-Probe }
}

function Write-Shape($Shape, [string]$Name = 'Dhcp.ps1 reads') {
    # The properties of a kind of object Dhcp.ps1 reads, with their types, and those that aren't there.
    if ($Shape.Present.Count) { Write-Line "      $($Name): $(Hide-Name ($Shape.Present -join ', '))" }
    if ($Shape.Missing.Count) { Write-Line "      NOT THERE: $(Hide-Name ($Shape.Missing -join ', '))" }
}

# --- The module, the servers, a server, a scope ----------------------------------------------------------------------

# What each section keeps for the next: whether the module is loaded (Ready), the servers (each its number, name, and what was
# read), and the scope whose leases were read.
$script:State = @{ Ready = $false; ImportMs = 0; ImportProxy = $false; Servers = [System.Collections.Generic.List[object]]::new(); Largest = $null; Reads = [ordered]@{ list = @(); server = @(); scope = @(); find = @() } }

$script:ImportScript = { Import-Module -Name DhcpServer -Global -ErrorAction Stop }

function Restore-Probe {
    # A new runspace, with the module loaded, after a call that kept the one before. Three at most.
    $script:Abandoned++
    if ($script:Abandoned -gt 3 -or -not $script:State.Ready) { return }
    $script:Runspace = New-ProbeRunspace
    $script:Stuck = $false
    $step = Invoke-Step -Seconds ($Limit * 2) -Script $script:ImportScript
    Write-Line ('  {0,-44} {1,7} ms  {2}' -f '(a new runspace, to go on)', $step.Ms, $(if ($step.Ok) { 'yes' } else { $step.Text }))
    if (-not $step.Ok) { $script:Stuck = $true }
}

function Add-Measure([string]$Kind, [double]$Milliseconds, [bool]$AtLeast) {
    # A read Dhcp.ps1 would make (list, server, scope, find) and how long it took, for the time limits below. The module's
    # import is in it: a read that starts on a runspace that hasn't loaded the module pays it, and its limit counts from the
    # start.
    $script:State.Reads[$Kind] += [pscustomobject]@{ Ms = $script:State.ImportMs + $Milliseconds; AtLeast = $AtLeast }
}

function Add-Read([string]$Kind, [object[]]$Step, [object[]]$Tolerated = @()) {
    # A read as the steps it takes, counted when none of them failed: one that ran out of time counts, for the limit it ran
    # out at, and so does one of $Tolerated, a call that threw and that Dhcp.ps1 reads as nothing found.
    $failed = @($Step | Where-Object { -not $_.Ok -and -not $_.TimedOut -and $_ -notin $Tolerated })
    if ($failed.Count -or -not $Step.Count) { return }
    Add-Measure $Kind ([double]($Step | Measure-Object Ms -Sum).Sum) ([bool]@($Step | Where-Object TimedOut).Count)
}

function Show-Module {
    Write-Line "  PowerShell $($PSVersionTable.PSVersion), $(if ([Environment]::Is64BitProcess) { '64' } else { '32' })-bit, culture $([cultureinfo]::CurrentCulture.Name)"
    $step = Invoke-Step -Script {
        # Looked for, not loaded: Get-Module -ListAvailable never loads a module.
        $found = @(Get-Module -ListAvailable -Name DhcpServer -ErrorAction SilentlyContinue)
        $only = $false
        if (-not $found.Count) {
            $found = @(Get-Module -ListAvailable -Name DhcpServer -SkipEditionCheck -ErrorAction SilentlyContinue)
            $only = [bool]$found.Count
        }
        $newest = $found | Sort-Object Version -Descending | Select-Object -First 1
        [pscustomobject]@{
            Count = $found.Count; SkipOnly = $only; Version = "$(if ($newest) { $newest.Version })"
            Editions = $(if ($newest -and $newest.CompatiblePSEditions) { @($newest.CompatiblePSEditions) -join ', ' } else { 'not said' })
            InWindowsPowerShell = [bool]($newest -and "$($newest.Path)" -match '\\WindowsPowerShell\\')
        }
    }
    $module = $step.Value
    Write-Step 'DhcpServer module available' $step $(if ($module) {
            if ($module.Count) { "$($module.Count) found, version $($module.Version), CompatiblePSEditions: $($module.Editions), in Windows PowerShell's folder: $($module.InWindowsPowerShell)$(if ($module.SkipOnly) { '; listed only with -SkipEditionCheck' })" }
            else { 'none found' }
        })
    if (-not $step.Ok -or -not $module.Count) { Write-Line '  Stopped: no DhcpServer module to read with (RSAT: DHCP Server Tools).'; return }

    # As Dhcp.ps1 loads it, in each of its runspaces: by name, global.
    $step = Invoke-Step -Seconds ($Limit * 2) -Script {
        Import-Module -Name DhcpServer -Global -ErrorAction Stop
        $loaded = Get-Module -Name DhcpServer
        [pscustomobject]@{
            Type = "$($loaded.ModuleType)"; Version = "$($loaded.Version)"
            # Through Windows PowerShell, the module's objects would only be copies of its own.
            Proxy = [bool](Get-PSSession -Name WinPSCompatSession -ErrorAction SilentlyContinue)
            Cmdlet = [bool](Get-Command Get-DhcpServerInDC -ErrorAction SilentlyContinue)
        }
    }
    $loaded = $step.Value
    Write-Step 'DhcpServer module loaded' $step $(if ($loaded) {
            "loads $(if ($loaded.Proxy) { 'through the Windows PowerShell compatibility session' } else { 'natively' }); ModuleType $(Hide-Name $loaded.Type), version $($loaded.Version), Get-DhcpServerInDC: $($loaded.Cmdlet)"
        })
    if (-not $step.Ok) { Write-Line '  Stopped: the module is there but does not load.'; return }
    if (-not $loaded.Cmdlet) { Write-Line '  Stopped: the module loaded without Get-DhcpServerInDC.'; return }
    $script:State.ImportMs = $step.Ms
    $script:State.ImportProxy = $loaded.Proxy
    $script:State.Ready = $true
}

function Show-List {
    $step = Invoke-Step -Script {
        $found = @(Get-DhcpServerInDC -ErrorAction Stop)
        $servers = foreach ($each in $found) {
            $name = "$($each.DnsName)".Trim().TrimEnd('.').ToLowerInvariant()
            if ($name) { [pscustomobject]@{ Name = $name; Address = "$($each.IPAddress)" } }
        }
        [pscustomobject]@{ Entries = $found.Count; Servers = @($servers | Sort-Object Name -Unique); Shape = $(if ($found.Count) { Get-Shape $found 'DnsName', 'IPAddress' } else { [pscustomobject]@{ Present = @(); Missing = @() } }) }
    }
    $list = $step.Value
    Write-Step 'Get-DhcpServerInDC' $step $(if ($list) { "$(@($list.Servers).Count) server(s), $($list.Entries) entry(ies)" })
    if ($list) { Write-Shape $list.Shape }
    Add-Read 'list' @($step)
    $known = @(if ($list) { $list.Servers })
    # Every name and address the servers have, never to be printed.
    foreach ($each in $known) { Add-Hidden $each.Name 'server'; Add-Hidden ($each.Name -split '\.')[0] 'server'; Add-Hidden $each.Address 'address' }
    if (-not $step.Ok -and -not $Server) { Write-Line '  Stopped: without the list of servers there is nothing to read; -Server names one to read without it.'; return }
    if ($Server) {
        # One server, as asked: the list's, whichever way it's named, else the name as given.
        $given = $Server.Trim().TrimEnd('.').ToLowerInvariant()
        $match = @($known | Where-Object { $_.Name -eq $given -or ($_.Name -split '\.')[0] -eq $given -or $_.Address -eq $given })
        $known = if ($match.Count) { @($match[0]) } else { @([pscustomobject]@{ Name = $given; Address = '' }) }
        Write-Line "      only the server asked for with -Server$(if (-not $match.Count) { ' (AD does not list it)' })"
    }
    $number = 0
    foreach ($each in $known) {
        $number++
        $script:State.Servers.Add([pscustomobject]@{
                N = $number; Name = $each.Name; Scopes = @(); ScopeRead = $false; Readable = $false; Why = ''; Failover = ''
            })
    }
}

function Show-Server($Entry) {
    $with = @{ Name = $Entry.Name }
    $steps = [System.Collections.Generic.List[object]]::new()

    $step = Invoke-Step -With $with -Script {
        param([string]$Name)
        $rows = @(Get-DhcpServerv4Scope -ComputerName $Name -ErrorAction Stop)
        $scopes = foreach ($row in $rows) {
            $start = ConvertTo-AddressNumber "$($row.StartRange)"
            $end = ConvertTo-AddressNumber "$($row.EndRange)"
            [pscustomobject]@{ Id = "$($row.ScopeId)"; Active = ("$($row.State)" -eq 'Active'); Start = $start; End = $end; Size = $(if ($null -ne $start -and $null -ne $end) { [int64]$end - [int64]$start + 1 } else { 0 }) }
        }
        # What Dhcp.ps1 does with them: the addresses read as text, the lease duration as a time span.
        $converts = $true
        foreach ($row in @($rows | Select-Object -First 50)) {
            foreach ($property in 'ScopeId', 'SubnetMask', 'StartRange', 'EndRange') { if ($null -eq (ConvertTo-AddressNumber "$($row.$property)")) { $converts = $false } }
            try { $null = [timespan]$row.LeaseDuration } catch { $converts = $false }
        }
        [pscustomobject]@{
            Count = $rows.Count; Active = @($scopes | Where-Object Active).Count; Scopes = @($scopes); Converts = $converts
            Shape = $(if ($rows.Count) { Get-Shape $rows 'ScopeId', 'SubnetMask', 'Name', 'State', 'StartRange', 'EndRange', 'LeaseDuration', 'Description' })
        }
    }
    $steps.Add($step)
    $scopes = $step.Value
    Write-Step 'Get-DhcpServerv4Scope' $step $(if ($scopes) { "$($scopes.Count) scope(s), $($scopes.Active) active, $($scopes.Count - $scopes.Active) inactive" })
    if ($scopes) {
        if ($scopes.Shape) { Write-Shape $scopes.Shape }
        if ($scopes.Count) { Write-Line "      as Dhcp.ps1 converts them (addresses as text, [timespan] for the duration): $(if ($scopes.Converts) { 'works' } else { 'FAILS' })" }
        $Entry.Scopes = @($scopes.Scopes)
        $Entry.ScopeRead = $true
    }
    if (-not $step.Ok) {
        $Entry.Why = Get-Why $step
        Write-Line '      (the rest of the server not tried: Dhcp.ps1''s read stops at the first call that fails)'
        return
    }

    $step = Invoke-Step -With $with -Script {
        param([string]$Name)
        $rows = @(Get-DhcpServerv4ScopeStatistics -ComputerName $Name -ErrorAction Stop)
        $first = if ($rows.Count) { $rows[0] }
        # The figures Dhcp.ps1 reads, by the name each has: the module's (InUse) or the CIM object's (AddressesInUse).
        $figures = foreach ($pair in @('InUse', 'AddressesInUse'), @('Free', 'AddressesFree'), @('Reserved', 'ReservedAddress'), @('PercentageInUse', 'PercentageInUse')) {
            $via = ''
            foreach ($each in $pair) { if (-not $via -and $first -and $first.PSObject.Properties[$each] -and $null -ne $first.$each) { $via = $each } }
            "$($pair[0]) via $(if ($via) { $via } else { 'NOTHING' })"
        }
        [pscustomobject]@{ Count = $rows.Count; Names = $(if ($first) { Get-PropertyName $first } else { @() }); Figures = @($figures) }
    }
    $steps.Add($step)
    $stats = $step.Value
    Write-Step 'Get-DhcpServerv4ScopeStatistics' $step $(if ($stats) { "$($stats.Count) entry(ies), for $($scopes.Count) scope(s)" })
    if ($stats -and $stats.Count) {
        Write-Line "      property names: $(Hide-Name ($stats.Names -join ', '))"
        Write-Line "      figures Dhcp.ps1 reads: $(Hide-Name ($stats.Figures -join '; '))"
    }
    if (-not $step.Ok) {
        $Entry.Why = Get-Why $step
        Write-Line '      (the failover not tried: Dhcp.ps1''s read stops at the first call that fails)'
        return
    }

    $step = Invoke-Step -With $with -Script {
        param([string]$Name)
        $rows = @(Get-DhcpServerv4Failover -ComputerName $Name -ErrorAction Stop)
        $partner = foreach ($row in $rows) {
            $text = "$($row.PartnerServer)".Trim()
            if ($text -match '^\d{1,3}(\.\d{1,3}){3}$') { 'an address' } elseif ($text.Contains('.')) { 'a DNS name' } elseif ($text) { 'a short name' } else { 'empty' }
        }
        [pscustomobject]@{
            Count = $rows.Count; Modes = @($rows | ForEach-Object { "$($_.Mode)" } | Sort-Object -Unique); States = @($rows | ForEach-Object { "$($_.State)" } | Sort-Object -Unique)
            ScopeCounts = @($rows | ForEach-Object { @($_.ScopeId).Count }); Partner = @($partner | Sort-Object -Unique)
            Shape = $(if ($rows.Count) { Get-Shape $rows 'Name', 'PartnerServer', 'ScopeId', 'Mode', 'State' })
        }
    }
    $steps.Add($step)
    $failover = $step.Value
    Write-Step 'Get-DhcpServerv4Failover' $step $(if ($failover) {
            if ($failover.Count) { "$($failover.Count) relationship(s), mode $(Hide-Name ($failover.Modes -join '/')), state $(Hide-Name ($failover.States -join '/')), $($failover.ScopeCounts -join '+') scope(s)" }
            else { 'nothing returned: no failover' }
        }) -MayFindNothing
    if ($failover -and $failover.Count) {
        Write-Shape $failover.Shape
        Write-Line "      the partner is written as: $($failover.Partner -join ', ')"
    }
    if ($step.Ok) { $Entry.Failover = if ($failover.Count) { "$($failover.Count) relationship(s)" } else { 'no failover (the call returns nothing)' } }
    elseif ((Get-FailureKind $step.Failure) -ne 'not found') { $Entry.Failover = "the failover read FAILS ($(Get-Why $step))"; $Entry.Why = Get-Why $step; return }
    else { $Entry.Failover = 'no failover (the call throws, read as none)' }
    $Entry.Readable = $true
    Add-Read 'server' @($steps) @($step)
}

function Get-TargetScope {
    # The scope whose leases are read: -ScopeId's, on the first server that has it, else the largest active one, by its
    # addresses (any scope when none is active); in the first server that has it.
    $candidates = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in $script:State.Servers) {
        $number = 0
        foreach ($scope in $entry.Scopes) {
            $number++
            $candidates.Add([pscustomobject]@{ Server = $entry; N = $number; Scope = $scope })
        }
    }
    if ($ScopeId) {
        $given = @($candidates | Where-Object { $_.Scope.Id -eq $ScopeId })
        if ($given.Count) { return $given[0] }
        return $null
    }
    $pool = @($candidates | Where-Object { $_.Scope.Active })
    if (-not $pool.Count) { $pool = @($candidates) }
    $best = $null
    foreach ($each in $pool) { if (-not $best -or $each.Scope.Size -gt $best.Scope.Size) { $best = $each } }
    $best
}

function Show-Scope {
    $target = Get-TargetScope
    if (-not $target) {
        Write-Line $(if ($ScopeId) { '  The scope asked for with -ScopeId is on none of the servers read.' } else { '  No server gave a scope to read.' })
        return
    }
    $entry = $target.Server
    Write-Line "  Server $($entry.N), scope $($target.N): $($target.Scope.Size) addresses$(if ($ScopeId) { ' (asked for with -ScopeId)' } else { ', the largest active scope' })"
    $script:State.Largest = $target
    $steps = [System.Collections.Generic.List[object]]::new()

    $step = Invoke-Step -With @{ Name = $entry.Name; Id = $target.Scope.Id; Start = [uint32]$target.Scope.Start; End = [uint32]$target.Scope.End } -Script {
        param([string]$Name, [string]$Id, [uint32]$Start, [uint32]$End)
        $rows = @(Get-DhcpServerv4Lease -ComputerName $Name -ScopeId $Id -AllLeases -ErrorAction Stop)
        $states = foreach ($group in @($rows | Group-Object { "$($_.AddressState)" } | Sort-Object Count -Descending)) { "$($group.Name) $($group.Count)" }
        $taken = [System.Collections.Generic.HashSet[uint32]]::new()
        $active = [System.Collections.Generic.HashSet[string]]::new()
        $withDomain = 0; $withoutDomain = 0; $noName = 0; $dashed = 0; $noExpiry = 0
        $converts = $true
        foreach ($row in $rows) {
            $number = ConvertTo-AddressNumber "$($row.IPAddress)"
            if ($null -ne $number) { $null = $taken.Add([uint32]$number) } else { $converts = $false }
            if ("$($row.AddressState)" -eq 'ActiveReservation') { $null = $active.Add("$($row.IPAddress)") }
            $hostName = "$($row.HostName)".Trim()
            if (-not $hostName) { $noName++ } elseif ($hostName.Contains('.')) { $withDomain++ } else { $withoutDomain++ }
            if ("$($row.ClientId)" -match '^[0-9a-fA-F]{2}(-[0-9a-fA-F]{2})+$') { $dashed++ }
            if ($null -eq $row.LeaseExpiryTime) { $noExpiry++ } else { try { $null = [datetime]$row.LeaseExpiryTime } catch { $converts = $false } }
        }
        # An address with a lease, and one in the range with none, for the lookups below: they stay here.
        $leased = @($rows | Where-Object { "$($_.AddressState)" -eq 'Active' } | Select-Object -First 1)
        if (-not $leased.Count) { $leased = @($rows | Where-Object { "$($_.AddressState)" -eq 'ActiveReservation' } | Select-Object -First 1) }
        $global:ProbeLeased = if ($leased.Count) { "$($leased[0].IPAddress)" } else { $null }
        $free = $null
        for ($number = [int64]$Start; $End -gt 0 -and $number -le [int64]$End -and $null -eq $free; $number++) {
            if (-not $taken.Contains([uint32]$number)) { $free = ConvertFrom-AddressNumber ([uint32]$number) }
        }
        $global:ProbeFree = $free
        $global:ProbeActive = $active
        # A reservation with no lease (InactiveReservation), which the lookup of an address by Propriétés' card drops.
        $idle = @($rows | Where-Object { "$($_.AddressState)" -eq 'InactiveReservation' } | Select-Object -First 1)
        $global:ProbeIdle = if ($idle.Count) { "$($idle[0].IPAddress)" } else { $null }
        [pscustomobject]@{
            Count = $rows.Count; States = @($states); WithDomain = $withDomain; WithoutDomain = $withoutDomain; NoName = $noName; Dashed = $dashed; NoExpiry = $noExpiry
            Converts = $converts
            Shape = $(if ($rows.Count) { Get-Shape $rows 'IPAddress', 'ScopeId', 'ClientId', 'HostName', 'AddressState', 'LeaseExpiryTime', 'Description' })
        }
    }
    $steps.Add($step)
    $leases = $step.Value
    Write-Step 'Get-DhcpServerv4Lease -AllLeases' $step $(if ($leases) { "$($leases.Count) lease(s)" })
    if ($leases -and $leases.Count) {
        Write-Line "      by AddressState: $(Hide-Name ($leases.States -join ', '))"
        Write-Shape $leases.Shape
        Write-Line "      host names: $($leases.WithDomain) with a domain, $($leases.WithoutDomain) without, $($leases.NoName) with none; ClientId as dashed pairs: $($leases.Dashed)/$($leases.Count); no expiry: $($leases.NoExpiry)"
        Write-Line "      as Dhcp.ps1 converts them (the address as text, the expiry as [datetime]): $(if ($leases.Converts) { 'works' } else { 'FAILS' })"
    }

    $step = Invoke-Step -With @{ Name = $entry.Name; Id = $target.Scope.Id } -Script {
        param([string]$Name, [string]$Id)
        $rows = @(Get-DhcpServerv4Reservation -ComputerName $Name -ScopeId $Id -ErrorAction Stop)
        $active = Get-Variable -Name ProbeActive -Scope Global -ValueOnly -ErrorAction SilentlyContinue
        [pscustomobject]@{
            Count = $rows.Count
            Types = @($rows | Group-Object { "$($_.Type)" } | Sort-Object Count -Descending | ForEach-Object { "$($_.Name) $($_.Count)" })
            InUse = $(if ($null -ne $active) { @($rows | Where-Object { $active.Contains("$($_.IPAddress)") }).Count } else { -1 })
            Shape = $(if ($rows.Count) { Get-Shape $rows 'IPAddress', 'ScopeId', 'ClientId', 'Name', 'Description', 'Type' })
        }
    }
    $steps.Add($step)
    $reservations = $step.Value
    Write-Step 'Get-DhcpServerv4Reservation' $step $(if ($reservations) {
            "$($reservations.Count) reservation(s)$(if ($reservations.Count) { "; Type: $(Hide-Name ($reservations.Types -join ', ')); $(if ($reservations.InUse -ge 0) { "$($reservations.InUse) with an ActiveReservation lease" } else { 'whether used unknown' })" })"
        })
    if ($reservations -and $reservations.Count) { Write-Shape $reservations.Shape }
    if ($steps | Where-Object { $_.Ok }) { }
    Add-Read 'scope' @($steps)

    # An address in none of this server's scopes, which is what Propriétés' card asks a server that the DHCP tab hasn't read:
    # the first address of a scope of another server that none of this one's scopes holds, else 192.0.2.1 (TEST-NET-1), the
    # same way. None when each is in one of this server's scopes.
    $own = @($entry.Scopes | Where-Object { $null -ne $_.Start -and $null -ne $_.End })
    $outside = $null
    $candidates = @(foreach ($other in $script:State.Servers) { if ($other.N -ne $entry.N) { foreach ($scope in $other.Scopes) { if ($null -ne $scope.Start) { [int64]$scope.Start } } } }) + 3221225985L
    foreach ($number in $candidates) {
        if (-not @($own | Where-Object { $number -ge $_.Start -and $number -le $_.End }).Count) {
            $bytes = [BitConverter]::GetBytes([uint32]$number)
            [array]::Reverse($bytes)
            $outside = [System.Net.IPAddress]::new($bytes).ToString()
            break
        }
    }

    # One address, as Propriétés' card asks it: one with a lease, one without (which says whether the call throws), one in
    # none of the scopes, and one of a reservation with no lease, which Dhcp.ps1 drops from the rows it reads.
    $cases = @(
        @{ Label = 'Get-DhcpServerv4Lease -IPAddress, leased'; Variable = 'ProbeLeased'; Nothing = $false; Skip = 'no such address to look up' }
        @{ Label = 'Get-DhcpServerv4Lease -IPAddress, no lease'; Variable = 'ProbeFree'; Nothing = $true; Skip = 'no such address to look up' }
        @{ Label = 'Get-DhcpServerv4Lease -IPAddress, outside its scopes'; Fixed = $outside; Nothing = $true; Skip = 'no such address to look up' }
        @{ Label = 'Get-DhcpServerv4Lease -IPAddress, unused reservation'; Variable = 'ProbeIdle'; Nothing = $true; Idle = $true; Skip = 'no reservation without a lease to look up' }
    )
    foreach ($case in $cases) {
        $step = Invoke-Step -With @{ Name = $entry.Name; Variable = "$($case['Variable'])"; Fixed = "$($case['Fixed'])" } -Script {
            param([string]$Name, [string]$Variable, [string]$Fixed)
            $address = if ($Fixed) { $Fixed } elseif ($Variable) { Get-Variable -Name $Variable -Scope Global -ValueOnly -ErrorAction SilentlyContinue }
            if (-not $address) { return [pscustomobject]@{ Skipped = $true; Count = 0; States = @() } }
            $rows = @(Get-DhcpServerv4Lease -ComputerName $Name -IPAddress $address -ErrorAction Stop)
            [pscustomobject]@{ Skipped = $false; Count = $rows.Count; States = @($rows | ForEach-Object { "$($_.AddressState)" } | Sort-Object -Unique) }
        }
        $result = $step.Value
        if ($step.Ok -and $result.Skipped) {
            Write-Line ('  {0,-44} {1,7}     {2}' -f $case.Label, '', $case.Skip)
            continue
        }
        $idleNote = if ($case.ContainsKey('Idle') -and $result -and $result.Count) { '; Dhcp.ps1 drops the InactiveReservation rows' }
        Write-Step $case.Label $step $(if ($result) { "$($result.Count) lease(s)$(if ($result.Count) { ", state $(Hide-Name ($result.States -join '/'))$idleNote" } else { ': returns nothing' })" }) -MayFindNothing:$case.Nothing
        # Counted when it answered, or when Dhcp.ps1 would read its error as nothing found.
        if ($step.Ok -or $step.TimedOut -or ($case.Nothing -and (Get-FailureKind $step.Failure) -eq 'not found')) { Add-Measure 'find' $step.Ms $step.TimedOut }
    }
}

function Show-Summary {
    foreach ($entry in $script:State.Servers) {
        $line = if ($entry.Readable) { "readable; $($entry.Failover)" }
                elseif ($entry.Why) { "NOT readable: $($entry.Why)$(if ($entry.Failover) { "; $($entry.Failover)" })" }
                else { 'not read' }
        Write-Line "  Server $($entry.N)   $line"
    }
    $target = $script:State.Largest
    if ($target) { Write-Line "  Leases read from: Server $($target.Server.N), scope $($target.N)" }
    Write-Line
    Write-Line '  Time limits for Dhcp.ps1''s reads, in seconds: what was measured (with the module''s import, which a read'
    Write-Line '  that starts on a runspace without it pays), times 3, up to a multiple of 10, never under the limit it has today.'
    foreach ($kind in $script:Current.Keys) {
        $reads = @($script:State.Reads[$kind])
        $label = switch ($kind) { 'list' { 'list of servers' } 'server' { 'a server' } 'scope' { 'a scope' } 'find' { 'an address' } }
        if (-not $reads.Count) { Write-Line ('      {0,-16} {1,4} (today {2}): nothing measured' -f $label, $script:Current[$kind], $script:Current[$kind]); continue }
        $slowest = $reads | Sort-Object Ms -Descending | Select-Object -First 1
        $suggested = Get-SuggestedLimit $slowest.Ms $script:Current[$kind]
        $seconds = ($slowest.Ms / 1000).ToString('0.0', [cultureinfo]::InvariantCulture)
        Write-Line ('      {0,-16} {1,4} (today {2}): slowest {3}{4} s{5}' -f $label, $suggested, $script:Current[$kind], $(if ($slowest.AtLeast) { 'at least ' } else { '' }), $seconds,
            $(if ($suggested -gt $script:Current[$kind]) { '; raise it' } else { '' }))
    }
    Write-Line '  (servers that failed, and a call that threw, are not counted)'
}

function Invoke-Probe {
    Write-Line 'DHCP probe 1. Read it once before you paste it: no server, address, MAC address or name should be in it.'
    Write-Line
    Write-Line '== PowerShell and the DhcpServer module'
    try { Show-Module } catch { Write-Line "  PROBE ERROR, line $($_.InvocationInfo.ScriptLineNumber): $(Hide-Name (Format-Failure $_))" }
    if ($script:State.Ready) {
        Write-Line
        Write-Line '== The DHCP servers AD authorizes'
        try { Show-List } catch { Write-Line "  PROBE ERROR, line $($_.InvocationInfo.ScriptLineNumber): $(Hide-Name (Format-Failure $_))" }
        foreach ($entry in @($script:State.Servers)) {
            Write-Line
            Write-Line "== Server $($entry.N)"
            try { Show-Server $entry } catch { Write-Line "  PROBE ERROR, line $($_.InvocationInfo.ScriptLineNumber): $(Hide-Name (Format-Failure $_))" }
        }
        if (@($script:State.Servers | Where-Object ScopeRead).Count) {
            Write-Line
            Write-Line '== One scope, and one address'
            try { Show-Scope } catch { Write-Line "  PROBE ERROR, line $($_.InvocationInfo.ScriptLineNumber): $(Hide-Name (Format-Failure $_))" }
        }
        Write-Line
        Write-Line '== Summary'
        try { Show-Summary } catch { Write-Line "  PROBE ERROR, line $($_.InvocationInfo.ScriptLineNumber): $(Hide-Name (Format-Failure $_))" }
    }
}

Invoke-Probe
if ($script:OutFile) { Write-Output ''; Write-Output 'Also in %TEMP%\DhcpProbe.txt' }
if (-not $script:Abandoned) { $script:Runspace.Dispose(); exit 0 }
# A call that never stopped would hold the process's end. Only a process pwsh -File started is the probe's own to end.
if (@([Environment]::GetCommandLineArgs() | Where-Object { $_ -in '-File', '-f' }).Count) { [Console]::Out.Flush(); [Environment]::Exit(2) }
Write-Output 'A call is still running: close this window once you have the output.'

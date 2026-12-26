# DHCP, only ever read: the one file that calls the DHCP servers, for the DHCP tab (DhcpPage.ps1) and the Réseau (DHCP)
# card of a computer's Propriétés. No window here. The servers are read through the DhcpServer module (RSAT's DHCP
# Server tools), which asks them over RPC, not WinRM. What asks a server runs on runspaces of its own
# (Get-DhcpReadPool): one that doesn't answer holds its runspace until Windows gives up on it. A read never throws for a
# server's failure: it says why (Problem, in French, or ''). What was read stays in memory ($script:DhcpCache) until
# Tout actualiser.

# How long a read may wait for its server, in seconds, counted from when it starts on a runspace. Not measured on a real
# server yet: tools\Test-DhcpRead.ps1 does. The list of servers is read from AD: the AD reads' own 30 seconds.
$script:DhcpListSeconds = 30
# Three calls. A server that's down makes Windows give up on the connection after about 21 seconds (TCP's retries), at
# the first; 60 leave room for a server with hundreds of scopes.
$script:DhcpServerSeconds = 60
# What it takes grows with the scope, which can hold tens of thousands of addresses. One that takes longer is said as
# such, never shown cut.
$script:DhcpScopeSeconds = 120
$script:DhcpFindSeconds = 30
# The servers read side by side. A server that's down holds its runspace for about 21 seconds: with four, four that are
# down held up all the others. More load no server: each has one read at a time.
$script:DhcpReadRunspaces = 8

# By server (its name, lower case): Server is the server read, Scopes the scope reads and Exclusions the exclusion
# reads, by ScopeId. Failed reads are kept too, so a scope that can't be read isn't asked for again and again.
$script:DhcpCache = @{}
# The servers authorized in AD (Get-DhcpServerList's result, Problem included), read by whichever of the DHCP tab and
# the Réseau card asks first.
$script:DhcpServerList = $null
# The servers that failed to give the Réseau card a lease, by name (lower case): Problem and At, when. Not asked again
# before DhcpRetrySeconds: one that doesn't answer makes each card wait about 21 seconds.
$script:DhcpFindFailure = @{}
# How many times every cache was cleared: a card read that started before a clear doesn't write what it learned back
# into the new caches (Get-ComputerDhcpCacheMark).
$script:DhcpCacheGeneration = 0
# In seconds, how long a failure is taken as the answer, for the card and for the list of servers.
$script:DhcpRetrySeconds = 300
# Whether the DhcpServer module was found. A negative answer is looked for again, as RSAT may be installed while Repère
# is open, but at most once a minute: every Propriétés of a computer asks, on the window's thread, and each look scans
# every module folder.
$script:DhcpModuleFound = $false
$script:DhcpModuleCheckedAt = [datetime]::MinValue
$script:DhcpModuleRecheckSeconds = 60
$script:DhcpReadPool = $null
# The first labels of each list of servers and the name that has each (Get-DhcpDistinctName), made once for a list: by the
# list itself, held weakly, so that they are never another list's and go when it does.
$script:DhcpLabels = [System.Runtime.CompilerServices.ConditionalWeakTable[object[], hashtable]]::new()
# The subnets and masks of each list of scopes as numbers (Get-DhcpHoldingScope), made once for a list and held as the labels are.
$script:DhcpSubnets = [System.Runtime.CompilerServices.ConditionalWeakTable[object[], hashtable]]::new()

# A lease as the grid lists it (ConvertTo-DhcpLeaseRowList says what each property is). A class, not a [pscustomobject]: those
# all have the same hash code, and a grid keeps the rows selected by theirs, so Ctrl+A held the window 1.7 s on 10,000
# leases and over a minute on 65,000; these take a fraction of one. It only holds values, so any runspace may use it. PSObject.Copy() doesn't copy one: it gives the
# same row again.
[NoRunspaceAffinity()] class DhcpLeaseRow {
    [string]$Server
    [string]$ScopeId
    [string]$ScopeName
    [string]$IPAddress
    [string]$AddressKey
    [string]$MAC
    [string]$MacKey
    [string]$HostName
    [string]$Name
    [string]$State
    [string]$StateText
    [object]$Expires
    [string]$ExpiresText
    [string]$Description
    [string]$SearchText
    [bool]$Late
    [bool]$Never
    [string]$LookupName
    [string]$Text
    # Its address as a number, for the map (Get-DhcpAddressMap); 0 when it isn't an IPv4 one.
    [long]$Number
}
# The class itself, for the reads' runspaces (Get-DhcpReadVariable), which don't know it by its name.
$script:DhcpLeaseRowType = [DhcpLeaseRow]

function Get-DhcpTimeout {
    # In seconds.
    param([Parameter(Mandatory)] [ValidateSet('List', 'Server', 'Scope', 'Find')] [string]$Kind)
    switch ($Kind) {
        'List' { $script:DhcpListSeconds }
        'Server' { $script:DhcpServerSeconds }
        'Scope' { $script:DhcpScopeSeconds }
        'Find' { $script:DhcpFindSeconds }
    }
}

function Get-DhcpTimeoutReason([int]$Seconds) {
    # A read that ran out of time, as a Problem says it.
    (Tr 'pas de réponse en {0} secondes') -f $Seconds
}

function Get-DhcpFakeModule {
    # Its path when the fake AD is in use, '' on a domain.
    $module = Get-Variable -Name fakeADModule -Scope Script -ValueOnly -ErrorAction Ignore
    if ($module) { Join-Path (Split-Path $module) 'FakeDhcp.psm1' } else { '' }
}

function Test-DhcpModuleFile([string]$ModulePath = $env:PSModulePath) {
    # Whether one of the module folders ($ModulePath: PSModulePath's) holds the DhcpServer module, in a folder of its name or
    # in one of its versions there: a few files looked for, where Get-Module -ListAvailable goes through every module, 0.4 s
    # of the window's thread. A folder that's gone or can't be read just doesn't hold it.
    foreach ($folder in $ModulePath -split [System.IO.Path]::PathSeparator) {
        if (-not [System.IO.Path]::IsPathFullyQualified($folder)) { continue }
        $module = [System.IO.Path]::Combine($folder, 'DhcpServer')
        if ([System.IO.File]::Exists([System.IO.Path]::Combine($module, 'DhcpServer.psd1'))) { return $true }
        if (-not [System.IO.Directory]::Exists($module)) { continue }
        $versions = try { [System.IO.Directory]::GetDirectories($module) } catch { Write-Verbose "Module folder unreadable: $_" }
        foreach ($version in $versions) {
            if (([System.IO.Path]::GetFileName($version) -as [version]) -and [System.IO.File]::Exists([System.IO.Path]::Combine($version, 'DhcpServer.psd1'))) { return $true }
        }
    }
    $false
}

function Get-DhcpModuleProblem {
    param([datetime]$Now = [datetime]::Now)
    # In words, or '' when DHCP can be read. On the window's thread, so the tab says it without waiting for a runspace
    # to fail.
    $text = Tr 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
    $fake = Get-DhcpFakeModule
    if ($fake) {
        if ((Get-TestHook FAKEAD_DHCP_NOMODULE) -or -not (Test-Path -LiteralPath $fake)) { return $text }
        return ''
    }
    if (-not $script:DhcpModuleFound -and ($Now - $script:DhcpModuleCheckedAt).TotalSeconds -ge $script:DhcpModuleRecheckSeconds) {
        # Its file first, the quick way. -SkipEditionCheck: PowerShell 7 hides a module under System32\WindowsPowerShell
        # whose manifest doesn't list Core, as DhcpServer is.
        $script:DhcpModuleFound = (Test-DhcpModuleFile) -or [bool](Get-Module -ListAvailable -SkipEditionCheck -Name DhcpServer -ErrorAction Ignore)
        $script:DhcpModuleCheckedAt = $Now
    }
    if ($script:DhcpModuleFound) { '' } else { $text }
}

function Reset-DhcpModuleCheck {
    # Tout actualiser on the DHCP tab, for whoever just installed the DHCP tools.
    $script:DhcpModuleCheckedAt = [datetime]::MinValue
}

function Get-DhcpReadPool {
    # Opened at the first read. Without the DhcpServer module, which each read loads (Import-DhcpModule): one that's
    # installed but won't load is then a read's problem, said in words, not a pool that never opens. A pool that broke
    # is disposed of for a new one.
    $pool = $script:DhcpReadPool
    if ($pool -and "$($pool.RunspacePoolStateInfo.State)" -notin 'Closing', 'Closed', 'Broken') { return $pool }
    if ($pool) { try { $pool.Dispose() } catch { Write-Verbose "DHCP runspaces: $_" } }
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $script:DhcpReadPool = [runspacefactory]::CreateRunspacePool(1, $script:DhcpReadRunspaces, $state, $Host)
    $null = $script:DhcpReadPool.BeginOpen($null, $null)
    $script:DhcpReadPool
}

function Stop-DhcpBackgroundRead([switch]$Tab) {
    # When Repère closes: the DHCP reads still under way, stopped without waiting. A call to a server that hangs would
    # otherwise keep a hidden pwsh alive until it returns (45 s with a DHCP service held on a domain controller). Only
    # these: another background job may be a change in AD, which ends as it began. One still waiting for its runspaces
    # is marked, and never starts. -Tab: the tab's alone, for Tout actualiser, which drops their answers.
    $pools = @(foreach ($name in @('DhcpReadPool') + @(if (-not $Tab) { 'ComputerDhcpReadPool' })) { Get-Variable -Name $name -Scope Script -ValueOnly -ErrorAction Ignore })
    foreach ($read in @($script:BackgroundReadList)) {
        if (-not @($pools | Where-Object { $_ -and [object]::ReferenceEquals($_, $read.Pool) }).Count) { continue }
        if (-not $read.Handle) { $read.Stopped = $true; continue }
        if ($read.Handle.IsCompleted) { continue }
        try { Stop-Shell $read.Shell } catch { Write-Verbose "DHCP read not stopped: $_" }
    }
}

function Import-DhcpModule {
    # On this runspace, once ($script:DhcpModule: the fake module's path, or « DhcpServer »). Not by looking for its
    # cmdlets with Get-Command, which loads any module that has them: with the fake AD, on a machine that has RSAT's
    # DHCP tools, the reads would go to real servers. -Global: a module imported from a function is gone when the
    # function returns. -SkipEditionCheck first: the module's manifest declares no edition, so PowerShell 7 would load
    # it through the Windows PowerShell compatibility session: a powershell.exe for each runspace (about 160 MB), errors
    # Get-ErrorKind can't read, and big answers 15 times slower. That session is tried when the native import fails for
    # any other reason than the module not being there. A module that's installed but won't load is given a mark (Data)
    # for Get-DhcpFailureReason.
    $module = Get-Variable -Name DhcpModule -Scope Script -ValueOnly -ErrorAction Ignore
    if (-not $module) { $module = 'DhcpServer' }
    if (Get-Module -Name ([System.IO.Path]::GetFileNameWithoutExtension($module))) { return }
    try {
        if ($module -eq 'DhcpServer') {
            try { Import-Module -Name $module -Global -SkipEditionCheck -ErrorAction Stop; return }
            catch {
                if ($_.Exception -is [System.IO.FileNotFoundException] -or "$($_.FullyQualifiedErrorId)" -like 'Modules_ModuleNotFound*') { throw }
                Write-Verbose "DhcpServer: native import failed, trying the compatibility session: $_"
            }
        }
        Import-Module -Name $module -Global -ErrorAction Stop
    }
    catch {
        $record = $_
        if ($record.Exception -is [System.IO.FileNotFoundException] -or "$($record.FullyQualifiedErrorId)" -like 'Modules_ModuleNotFound*') { throw }
        $failure = [System.InvalidOperationException]::new("$($record.Exception.Message)", $record.Exception)
        $failure.Data['DhcpModuleLoad'] = $true
        throw $failure
    }
}

function Get-DhcpReadFunction {
    # With what they call, for Start-BackgroundRead's -Functions.
    'Get-DhcpServerList', 'Import-DhcpModule', 'ConvertTo-DhcpServer', 'Test-DhcpDnsName', 'ConvertTo-DhcpNoFqdnEntry', 'Read-DhcpServer', 'Read-DhcpScope', 'Find-DhcpLease', 'New-DhcpServerRead', 'New-DhcpScopeRead',
    'Read-DhcpExclusion', 'Read-DhcpOption', 'ConvertTo-DhcpAddressNumber',
    'ConvertTo-DhcpScopeRow', 'ConvertTo-DhcpScopeFigure', 'Get-DhcpStatisticValue', 'ConvertTo-DhcpLeaseRow', 'ConvertTo-DhcpReservationRow', 'Format-DhcpDuration', 'Format-DhcpExpiry', 'Format-DhcpMac',
    'ConvertTo-DhcpMacKey', 'ConvertTo-DhcpAddressKey', 'Get-DhcpStateText', 'Get-DhcpShortName', 'Get-DhcpLookupName', 'ConvertTo-DhcpShownName', 'Get-DhcpFailureReason',
    'Get-DhcpFirstSentence', 'Get-DhcpModuleFailure', 'Test-DhcpNotFound', 'Get-DhcpErrorCode', 'Get-ErrorKind', 'Get-DhcpRowText', 'Join-DhcpRowText', 'Limit-DhcpText',
    'ConvertTo-DhcpLeaseRowList', 'ConvertTo-DhcpReservationRowList', 'ConvertTo-DhcpTextCase', 'Get-DhcpHostDomain'
}

function Get-DhcpReadVariable {
    # For Start-BackgroundRead's -Variables. The forest's domains: for Get-DhcpHostDomain.
    $fake = Get-DhcpFakeModule
    # Get-Variable writes the list as one object: taken first, then each name.
    $forest = Get-Variable -Name domainList -Scope Script -ValueOnly -ErrorAction Ignore
    $domains = @($forest | Where-Object { $_ } | ForEach-Object { "$_" })
    @{ DhcpModule = $(if ($fake) { $fake } else { 'DhcpServer' }); DhcpForestDomains = [string[]]$domains; DhcpLeaseRowType = $script:DhcpLeaseRowType }
}

function Get-DhcpFailureReason {
    # In words, without a period: the line that shows it adds its own. By the error's codes and type, whatever Windows'
    # language; its text only for an error Repère doesn't know. Access denied is the DHCP server's: the account isn't in
    # Utilisateurs DHCP. 1722 is the server not answering at all, 1753 its DHCP Server service stopped. Get-ErrorKind
    # finds no kind in an error that came through Windows PowerShell's compatibility session: the codes
    # Get-DhcpErrorCode finds say it then.
    param($Failure)
    $exception = if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure.Exception } else { $Failure }
    $module = Get-DhcpModuleFailure $Failure
    if ($module -eq 'Missing') { return (Tr 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.').TrimEnd('.') }
    if ($module -eq 'Load') { return (Tr 'le module DhcpServer ne se charge pas : {0}') -f (Get-DhcpFirstSentence $exception.Message) }
    $kinds = @(Get-ErrorKind $Failure)
    if ($kinds -contains 'WrongPrincipal') { return Tr 'un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée' }
    if ($kinds -contains 'AccessDenied') { return Tr 'accès refusé (Utilisateurs DHCP)' }
    if ($kinds -contains 'RpcUnavailable') { return Tr 'le serveur ne répond pas' }
    $codes = @(Get-DhcpErrorCode $Failure)
    if ($codes -contains 5) { return Tr 'accès refusé (Utilisateurs DHCP)' }
    if ($codes -contains 1722) { return Tr 'le serveur ne répond pas' }
    if ($codes -contains 1753) { return Tr 'le service Serveur DHCP n''est pas démarré' }
    # An error written by the cmdlet stops the script (ErrorActionPreference), and comes wrapped in PowerShell's « La
    # commande en cours d'exécution s'est arrêtée, car… : ».
    $inner = if ($exception.InnerException) { $exception.InnerException } else { $exception }
    $message = if ($inner -is [System.Management.Automation.ActionPreferenceStopException] -and $inner.ErrorRecord) { $inner.ErrorRecord.Exception.Message } else { $inner.Message }
    $message = "$message".Trim() -replace '^(?:The running command stopped because|La commande en cours d.ex.cution s.est arr.t.e)[^:]*:\s*'
    $text = Get-DhcpFirstSentence (ConvertTo-FrenchError $message)
    $code = $codes | Where-Object { $_ -gt 0 -and $_ -lt 65536 } | Select-Object -First 1
    if ($null -eq $code) { return $text }
    if (-not $text) { return "$code" }
    (Tr 'erreur {0} : {1}') -f $code, $text
}

function Get-DhcpFirstSentence([string]$Text) {
    # Without its period. It's what a server or a module wrote: neutralized and cut at 150 characters, so that a hostile
    # or broken server can't show a link, a text read backwards or a page as if Repère said it.
    $first = @("$Text" -split '\r?\n')[0].Trim()
    if ($first -match '^(.+?)[.!?](?:\s|$)') { $first = $Matches[1] }
    ConvertTo-DhcpShownName $first.TrimEnd('.') 150
}

function Get-DhcpModuleFailure($Failure) {
    # 'Missing' when it isn't there, 'Load' when it is and won't load (Import-DhcpModule's mark), '' for any other
    # failure. Told by the error's id: its text is in Windows' language. An error raised under -ErrorAction Stop may
    # come wrapped, with its record inside.
    $exception = if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure.Exception } else { $Failure }
    if ($exception -is [System.Management.Automation.ActionPreferenceStopException] -and $exception.ErrorRecord) { $Failure = $exception.ErrorRecord; $exception = $Failure.Exception }
    $record = if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure } elseif ($exception -is [System.Management.Automation.IContainsErrorRecord]) { $exception.ErrorRecord }
    if ($exception -is [System.Management.Automation.CommandNotFoundException] -or $exception -is [System.IO.FileNotFoundException] -or ($record -and "$($record.FullyQualifiedErrorId)" -like 'Modules_ModuleNotFound*')) { return 'Missing' }
    if ($exception.Data.Contains('DhcpModuleLoad')) { return 'Load' }
    ''
}

function Get-DhcpErrorCode($Failure) {
    # Each once, a Win32 code where it is one (an HRESULT of FACILITY_WIN32: 0x80070490 is 1168). Looked for where
    # Get-ErrorKind looks: the ErrorRecord's id (« DHCP 20013,… », « WIN32 1168,… », « Windows System Error 1168,… » or
    # a hex code), the exceptions inside it, their HResult, ErrorCode and NativeErrorCode, a CIM error's error_Code and
    # MessageId.
    $found = [System.Collections.Generic.List[int64]]::new()
    $pending = [System.Collections.Generic.Queue[object]]::new()
    $seen = [System.Collections.Generic.HashSet[object]]::new()
    $pending.Enqueue($Failure)
    $addHex = { param($text) if ("$text" -match '^(?:HRESULT )?0x([0-9a-f]{8})\b') { $found.Add([Convert]::ToInt64($Matches[1], 16)) } }
    while ($pending.Count -and $seen.Count -lt 50) {
        $item = $pending.Dequeue()
        if ($null -eq $item -or $item -is [string] -or -not $seen.Add($item)) { continue }
        if ($item -is [System.Management.Automation.ErrorRecord]) {
            & $addHex $item.FullyQualifiedErrorId
            if ("$($item.FullyQualifiedErrorId)" -match '^(?:DHCP|WIN32|Windows System Error)\s+(\d+)\b') { $found.Add([int64]$Matches[1]) }
            $pending.Enqueue($item.Exception)
            continue
        }
        if ($item -isnot [System.Exception]) { continue }
        $found.Add($item.HResult)
        foreach ($name in 'ErrorCode', 'NativeErrorCode') {
            $property = $item.PSObject.Properties[$name]
            if ($property -and ($property.Value -is [int] -or $property.Value -is [uint32] -or $property.Value -is [int64])) { $found.Add([int64]$property.Value) }
        }
        $data = $item.PSObject.Properties['ErrorData']
        if ($data -and $data.Value -and $data.Value.PSObject.Properties['CimInstanceProperties']) {
            $code = $data.Value.CimInstanceProperties['error_Code']
            if ($code -and $null -ne $code.Value) { $found.Add([int64]$code.Value) }
        }
        $id = $item.PSObject.Properties['MessageId']
        if ($id) { & $addHex $id.Value }
        $pending.Enqueue($item.InnerException)
        if ($item -is [System.AggregateException]) { foreach ($inner in $item.InnerExceptions) { $pending.Enqueue($inner) } }
        $record = $item.PSObject.Properties['ErrorRecord']
        if ($record) { $pending.Enqueue($record.Value) }
        $remote = $item.PSObject.Properties['SerializedRemoteException']
        if ($remote) { $pending.Enqueue($remote.Value) }
    }
    $codes = foreach ($code in $found) {
        $value = $code -band 0xFFFFFFFFL
        if (($value -band 0xFFFF0000L) -eq 0x80070000L) { $value -band 0xFFFF } else { $value }
    }
    @($codes | Select-Object -Unique)
}

function Test-DhcpNotFound {
    # Whether a failed call only says there's nothing to find. Told by the DHCP server's codes, its words being in
    # Windows' language.
    # - Lease: 20016 (ERROR_DHCP_INVALID_DHCP_CLIENT, what a Windows Server 2022 gives for an address without a lease),
    #   1168 (ERROR_NOT_FOUND) and 20013 (ERROR_DHCP_JET_ERROR, which an older server may give; the cost: a database
    #   that fails on that one lookup reads as no lease there).
    # - Failover: a Windows Server 2022 without any gives nothing, not an error; an older one may say 20115 or 20114 (no
    #   such relationship), 259 (no more items), or not know the call (1717, 1745). Those are from Microsoft's
    #   documentation, not seen on a server yet.
    # - Exclusion: a Windows Server 2022 gives nothing for none; an older one may say 1168 or 259, not seen yet. Not
    #   20005 (no such scope) nor 20013: a database that fails, read as « excludes nothing », would have excluded
    #   addresses pass for free ones.
    # - Option: a Windows Server 2022 gives nothing for none, and 20010 (ERROR_DHCP_OPTION_NOT_PRESENT) for one asked by
    #   its number that isn't set; an older one may say 1168 or 259, not seen yet.
    # Anything else is a failure, said as one: the card would otherwise say « no lease » for a server that failed.
    param($Failure, [ValidateSet('Lease', 'Failover', 'Exclusion', 'Option')] [string]$For = 'Lease')
    $exception = if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure.Exception } else { $Failure }
    if ($exception -is [System.Management.Automation.PipelineStoppedException] -or (Get-DhcpModuleFailure $Failure)) { return $false }
    if (@(Get-ErrorKind $Failure).Count) { return $false }
    $nothing = switch ($For) {
        'Failover' { 1168, 259, 20114, 20115, 1717, 1745 }
        'Exclusion' { 1168, 259 }
        'Option' { 1168, 259, 20010 }
        default { 1168, 20013, 20016 }
    }
    foreach ($code in @(Get-DhcpErrorCode $Failure)) { if ($code -in $nothing) { return $true } }
    $false
}

function ConvertTo-DhcpMacKey([string]$Text) {
    # As it's compared: « 00-15-5D-0A » and « 0015.5d0a » are both « 00155d0a ».
    ("$Text" -replace '[\s:.\-]', '').ToLowerInvariant()
}

function Format-DhcpMac([string]$ClientId) {
    # « 00-15-5D-0A-12-01 », whatever the separators it came with. An ID that isn't hex digits in pairs is what a client
    # sent: shown as a name is.
    $key = ConvertTo-DhcpMacKey $ClientId
    if ($key.Length -ge 2 -and $key -match '^(?:[0-9a-f]{2})+$') { return ([regex]::Matches($key.ToUpperInvariant(), '..').Value) -join '-' }
    ConvertTo-DhcpShownName "$ClientId".Trim().ToUpperInvariant()
}

function ConvertTo-DhcpAddressKey([string]$Address) {
    # A text that sorts in address order (010.000.001.000); anything else as it is.
    try { ([System.Net.IPAddress]::Parse($Address).GetAddressBytes() | ForEach-Object { '{0:D3}' -f $_ }) -join '.' }
    catch { $Address }
}

function ConvertTo-DhcpAddressNumber([string]$Address) {
    # An IPv4 address as a number, so that ranges of addresses can be put in order and counted; $null for anything else.
    $ip = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $null }
    $b = $ip.GetAddressBytes()
    ([long]$b[0] -shl 24) -bor ([long]$b[1] -shl 16) -bor ([long]$b[2] -shl 8) -bor [long]$b[3]
}

function ConvertFrom-DhcpAddressNumber([long]$Number) {
    # The IPv4 address a number stands for (ConvertTo-DhcpAddressNumber's), as text.
    '{0}.{1}.{2}.{3}' -f (($Number -shr 24) -band 255), (($Number -shr 16) -band 255), (($Number -shr 8) -band 255), ($Number -band 255)
}

function Get-DhcpShortName([string]$Name) {
    # Its first label, upper case (« DHCP-01 »); an address as it is.
    if ($Name -match '^\d{1,3}(?:\.\d{1,3}){3}$') { return $Name }
    ("$Name" -split '\.')[0].ToUpperInvariant()
}

function Get-DhcpDistinctName {
    # Its first label (« DHCP-01 »), or its whole name when another server of $Servers has the same first label in
    # another domain. $Servers: AD's whole list, so that adding a server doesn't change what another is called. The list
    # is gone over once, not for each server named: 300 among 300 held the window 0.7 s.
    param([string]$Name, [object[]]$Servers = @())
    $short = Get-DhcpShortName $Name
    if ($short -eq $Name -or -not $Servers) { return $short }
    $labels = $null
    if (-not $script:DhcpLabels.TryGetValue($Servers, [ref]$labels)) {
        # Each label's one name, or '' when servers of several names have it. Compared as -eq compares.
        $labels = [hashtable]::new([System.StringComparer]::InvariantCultureIgnoreCase)
        foreach ($server in $Servers) {
            if (-not $server -or -not $server.Name) { continue }
            $label = Get-DhcpShortName "$($server.Name)"
            $labels[$label] = if (-not $labels.ContainsKey($label) -or $labels[$label] -eq "$($server.Name)") { "$($server.Name)" } else { '' }
        }
        $script:DhcpLabels.Add($Servers, $labels)
    }
    if ($labels.ContainsKey($short) -and $labels[$short] -ne $Name) { return $Name }
    $short
}
function Get-DhcpLookupName([string]$Name) {
    # '' when there's none to ask AD for: only a computer name (letters, digits, - and _), with or without its domain,
    # which also keeps the query's text safe from what DHCP clients send. \z, not $, which also matches before a final
    # line break.
    $text = "$Name".Trim().TrimEnd('.')
    if ($text -match '^[\p{L}\p{N}_-]{1,63}(?:\.[\p{L}\p{N}_.-]+)?\z') { $text } else { '' }
}

function Limit-DhcpText([string]$Text, [int]$Max = 255) {
    # With « … » as its last character when it was longer, never in the middle of a surrogate pair. What a server sent
    # has no size of its own.
    if ($Text.Length -le $Max) { return $Text }
    $cut = [Math]::Max(0, $Max - 1)
    if ($cut -gt 0 -and [char]::IsHighSurrogate($Text[$cut - 1])) { $cut-- }
    $Text.Substring(0, $cut) + [string][char]0x2026
}

function ConvertTo-DhcpShownName([string]$Text, [int]$Max = 255) {
    # A lease's host name is the one the device gave itself, any device on the network; the other texts are set by
    # whoever runs the server. Control and format characters (a zero-width space, a right-to-left mark that shows the
    # rest backwards…) are each shown as �, so that a name can't pass for another one. 255: the longest a DHCP client's
    # name can be.
    $shown = "$Text" -replace '[\p{Cc}\p{Cf}]', [string][char]0xFFFD
    if ($shown.Length -gt $Max) { Limit-DhcpText $shown $Max } else { $shown }
}

function Get-DhcpStateText([string]$State) {
    # InactiveReservation is not a lease: it shows only under Réservations, as « Libre ».
    switch ($State) {
        'Active' { Tr 'Actif' }
        'ActiveReservation' { Tr 'Réservé' }
        'Expired' { Tr 'Expiré' }
        'Declined' { Tr 'Refusé' }
        'Offered' { Tr 'Offert' }
        'InactiveReservation' { Tr 'Libre' }
        default { ConvertTo-DhcpShownName $State 64 }
    }
}

function Get-DhcpFailoverText([string]$State) {
    # From the server asked's own point of view. Nothing when it's Normal, or not said; words for the states that call
    # for someone to look; any other passes by itself.
    switch ($State) {
        '' { '' }
        'Normal' { '' }
        'CommunicationInterrupted' { Tr 'communication interrompue' }
        'PartnerDown' { Tr 'partenaire arrêté' }
        'PotentialConflict' { Tr 'conflit possible' }
        default { ConvertTo-DhcpShownName $State 64 }
    }
}

function Format-DhcpExpiry($Date, [datetime]$Now = [datetime]::Now) {
    # « dans 14 h », « il y a 3 mois », « jamais ». A day or more apart is counted in calendar days, as Format-Age does
    # (ComputerPage.ps1). « mois » is the same for one or more in French, not in English, so one has its own text.
    if ($null -eq $Date) { return Tr 'jamais' }
    $when = [datetime]$Date
    $later = $when -ge $Now
    $apart = if ($later) { $when - $Now } else { $Now - $when }
    if ($apart.TotalHours -lt 1) {
        $minutes = [Math]::Max(1, [int][Math]::Floor($apart.TotalMinutes))
        return $(if ($later) { (Tr 'dans {0} min') -f $minutes } else { (Tr 'il y a {0} min') -f $minutes })
    }
    if ($apart.TotalHours -lt 24) {
        $hours = [int][Math]::Floor($apart.TotalHours)
        return $(if ($later) { (Tr 'dans {0} h') -f $hours } else { (Tr 'il y a {0} h') -f $hours })
    }
    $days = [Math]::Max(1, [Math]::Abs([int]($when.Date - $Now.Date).TotalDays))
    if ($later) {
        if ($days -eq 1) { return Tr 'demain' }
        if ($days -lt 30) { return (Tr 'dans {0} jours') -f $days }
        if ($days -lt 60) { return Tr 'dans 1 mois' }
        if ($days -lt 365) { return (Tr 'dans {0} mois') -f [int][Math]::Floor($days / 30) }
        if ($days -lt 730) { return Tr 'dans 1 an' }
        return (Tr 'dans {0} ans') -f [int][Math]::Floor($days / 365)
    }
    if ($days -eq 1) { return Tr 'hier' }
    if ($days -lt 30) { return (Tr 'il y a {0} jours') -f $days }
    if ($days -lt 60) { return Tr 'il y a 1 mois' }
    if ($days -lt 365) { return (Tr 'il y a {0} mois') -f [int][Math]::Floor($days / 30) }
    if ($days -lt 730) { return Tr 'il y a 1 an' }
    (Tr 'il y a {0} ans') -f [int][Math]::Floor($days / 365)
}

function Format-DhcpAge([datetime]$At, [datetime]$Now = [datetime]::Now) {
    # As the page says it after « lu ». A time to come (a clock set back since) is « à l'instant ».
    if (($Now - $At).TotalSeconds -lt 60) { return Tr 'à l''instant' }
    Format-DhcpExpiry $At $Now
}

function Update-DhcpExpiry([object[]]$Rows, [datetime]$Now = [datetime]::Now) {
    # As of $Now; gives back the rows that changed. A lease's State stays as it was read. Format-DhcpExpiry is called
    # once per minute apart (under an hour), per hour (under a day) or per calendar day (over), which is all its text
    # depends on: 65,000 rows in 0.1 s, not 0.9.
    $texts = @{}
    # In ticks: numbers, as a text made for each row would take as long as the rest.
    $minute = 600000000
    $hour = 36000000000
    $day = 864000000000
    $from = $Now.Ticks
    foreach ($row in $Rows) {
        $when = $row.Expires
        if ($null -eq $when) { continue }
        $at = $when.Ticks
        $apart = $at - $from
        $late = $apart -lt 0
        # The whole minutes or hours apart, less 1 when past, as « il y a 1 min » isn't « dans 1 min »; from a day on, the
        # midnight that ends its day, a bigger number than any of those.
        if ($apart -ge $day -or $apart -le -$day) { $key = $at - $at % $day + $day }
        else {
            $step = if ($apart -ge $hour -or $apart -le -$hour) { $hour } else { $minute }
            $key = $apart - $apart % $step - [int]$late
        }
        $text = $texts[$key]
        if ($null -eq $text) { $text = $texts[$key] = Format-DhcpExpiry $when $Now }
        if ($row.ExpiresText -cne $text -or $row.Late -ne $late) { $row.ExpiresText = $text; $row.Late = $late; $row }
    }
}

function Format-DhcpDuration([timespan]$Duration) {
    # In the largest unit that holds it whole. A scope whose leases never end has the largest duration the server holds
    # (0xFFFFFFFF seconds, about 136 years): ten years or more is « illimitée ».
    if ($Duration -ge [timespan]::FromDays(3650)) { return Tr 'illimitée' }
    if ($Duration.Ticks % [timespan]::TicksPerDay -eq 0 -and $Duration.Ticks -gt 0) {
        $days = [int]$Duration.TotalDays
        return $(if ($days -eq 1) { Tr '1 jour' } else { (Tr '{0} jours') -f $days })
    }
    if ($Duration.Ticks % [timespan]::TicksPerHour -eq 0 -and $Duration.Ticks -gt 0) {
        $hours = [int]$Duration.TotalHours
        return $(if ($hours -eq 1) { Tr '1 heure' } else { (Tr '{0} heures') -f $hours })
    }
    $minutes = [Math]::Max(1, [int][Math]::Round($Duration.TotalMinutes))
    if ($minutes -eq 1) { Tr '1 minute' } else { (Tr '{0} minutes') -f $minutes }
}

function ConvertTo-DhcpServer {
    # Each server once, with all its addresses: AD registers one that has several once for each. Only an entry named by
    # a DNS name is a server: whoever can write AD's list (netsh dhcp add server takes any text) could otherwise have an
    # address or a single label read with the technician's credentials (NTLM to whoever holds the address; a single
    # label goes through LLMNR and NetBIOS name resolution).
    param([object[]]$Found)
    $byName = @{}
    $servers = foreach ($each in $Found) {
        $name = "$($each.DnsName)".Trim().TrimEnd('.').ToLowerInvariant()
        if (-not (Test-DhcpDnsName $name)) { continue }
        $address = ConvertTo-DhcpShownName "$($each.IPAddress)" 45
        if ($byName.ContainsKey($name)) {
            if ($address -and $byName[$name].Addresses -notcontains $address) { $byName[$name].Addresses += $address }
            continue
        }
        $server = [pscustomobject]@{ Name = $name; Short = Get-DhcpShortName $name; Address = $address; Addresses = @(if ($address) { $address }) }
        $byName[$name] = $server
        $server
    }
    @($servers | Sort-Object Name)
}

function Test-DhcpDnsName([string]$Name) {
    # Dotted labels of letters, digits, - and _, that aren't an IP address.
    $ip = $null
    $Name.Length -le 255 -and $Name -match '^[\p{L}\p{N}_-]{1,63}(?:\.[\p{L}\p{N}_-]{1,63})+\z' -and -not [System.Net.IPAddress]::TryParse($Name, [ref]$ip)
}

function ConvertTo-DhcpNoFqdnEntry {
    # The entries ConvertTo-DhcpServer leaves out. Never asked: the rail only says they're there, so that a server
    # missing from the page has its reason.
    param([object[]]$Found)
    $byName = [ordered]@{}
    foreach ($each in $Found) {
        $raw = "$($each.DnsName)".Trim().TrimEnd('.')
        if (Test-DhcpDnsName $raw.ToLowerInvariant()) { continue }
        $address = ConvertTo-DhcpShownName "$($each.IPAddress)" 45
        $name = ConvertTo-DhcpShownName $raw 63
        if (-not $name) { $name = $address }
        if (-not $name) { continue }
        $key = $name.ToLowerInvariant()
        if (-not $byName.Contains($key)) { $byName[$key] = [pscustomobject]@{ Name = $name; Addresses = @() } }
        if ($address -and $byName[$key].Addresses -notcontains $address) { $byName[$key].Addresses += $address }
    }
    @($byName.Values | Sort-Object Name)
}

function Get-DhcpServerList {
    # On a DHCP runspace. NoFqdn: the entries that aren't named by a DNS name.
    $result = [pscustomobject]@{ Servers = @(); NoFqdn = @(); Problem = ''; ReadAt = [datetime]::Now }
    try {
        Import-DhcpModule
        $found = @(Get-DhcpServerInDC -ErrorAction Stop)
        $result.Servers = @(ConvertTo-DhcpServer $found)
        $result.NoFqdn = @(ConvertTo-DhcpNoFqdnEntry $found)
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        $result.Problem = Get-DhcpFailureReason $_
    }
    $result
}

function New-DhcpServerRead([string]$Server, [string]$Problem = '') {
    # Also for a read that ran out of time (Get-DhcpTimeoutReason).
    [pscustomobject]@{ Server = $Server; Scopes = @(); Failover = @(); Problem = $Problem; ReadAt = [datetime]::Now }
}

function New-DhcpScopeRead([string]$Server, [string]$ScopeId, [string]$Problem = '') {
    # Figures stays $null unless the read was asked for them.
    [pscustomobject]@{ Server = $Server; ScopeId = $ScopeId; Leases = @(); Reservations = @(); Figures = $null; Problem = $Problem; ReadAt = [datetime]::Now }
}

function Get-DhcpStatisticValue($Statistics, [string]$Name, [string]$BaseName) {
    # $null when it has none. Free, InUse, Reserved and Pending are the names the module's types file adds, which may
    # not be loaded: the CIM object's own ($BaseName) then.
    foreach ($each in $Name, $BaseName) {
        $property = $Statistics.PSObject.Properties[$each]
        if ($property -and $null -ne $property.Value) { return $property.Value }
    }
}

function ConvertTo-DhcpScopeFigure($Statistics) {
    # $Statistics is $null for a scope the server gave none. InUse is the server's AddressesInUse, which already counts
    # every reservation, in use or not, with the Active, Declined and Expired leases. Percent is the server's own
    # figure, worked out the same way when it gave none.
    $inUse = if ($Statistics) { [int](Get-DhcpStatisticValue $Statistics 'InUse' 'AddressesInUse') } else { 0 }
    $free = if ($Statistics) { [int](Get-DhcpStatisticValue $Statistics 'Free' 'AddressesFree') } else { 0 }
    $reserved = if ($Statistics) { [int](Get-DhcpStatisticValue $Statistics 'Reserved' 'ReservedAddress') } else { 0 }
    $given = if ($Statistics) { Get-DhcpStatisticValue $Statistics 'PercentageInUse' 'PercentageInUse' }
    $percent = if ($null -ne $given) { [double]$given }
               elseif ($inUse + $free -gt 0) { 100.0 * $inUse / ($inUse + $free) }
               else { 0 }
    [pscustomobject]@{ InUse = $inUse; Free = $free; Reserved = $reserved; Percent = [int][Math]::Min(100, [Math]::Max(0, [Math]::Round($percent))) }
}

function ConvertTo-DhcpScopeRow {
    # $Partner: the server it's in failover with, '' when it isn't. A scope without a name is called by its ScopeId.
    param($Scope, $Statistics, [string]$Server, [string]$Partner = '')
    $scopeId = ConvertTo-DhcpShownName "$($Scope.ScopeId)" 45
    $scopeName = ConvertTo-DhcpShownName "$($Scope.Name)".Trim()
    $bits = 0
    foreach ($byte in [System.Net.IPAddress]::Parse("$($Scope.SubnetMask)").GetAddressBytes()) { $bits += [Convert]::ToString($byte, 2).Replace('0', '').Length }
    $figures = ConvertTo-DhcpScopeFigure $Statistics
    $duration = [timespan]$Scope.LeaseDuration
    [pscustomobject]@{
        Server        = $Server
        Partner       = $Partner
        ScopeId       = $scopeId
        Name          = $(if ($scopeName) { $scopeName } else { $scopeId })
        Mask          = "$($Scope.SubnetMask)"
        Prefix        = "$scopeId/$bits"
        StartRange    = "$($Scope.StartRange)"
        EndRange      = "$($Scope.EndRange)"
        Range         = "$($Scope.StartRange) – $($Scope.EndRange)"
        LeaseDuration = $duration
        DurationText  = Format-DhcpDuration $duration
        Active        = "$($Scope.State)" -eq 'Active'
        InUse         = $figures.InUse
        Free          = $figures.Free
        Reserved      = $figures.Reserved
        Percent       = $figures.Percent
        Description   = ConvertTo-DhcpShownName "$($Scope.Description)"
    }
}

function Get-DhcpHostDomain([string]$Server) {
    # '' for a name that has none or is an address. The domain a lease's bare name is looked up in first: the device
    # registers there, not necessarily in this PC's domain. Only when it's a domain of the forest: a server whose DNS
    # name is outside AD's domains says nothing of where its clients' accounts are.
    $name = "$Server".Trim().TrimEnd('.').ToLowerInvariant()
    $dot = $name.IndexOf('.')
    if ($dot -lt 1 -or $dot -ge $name.Length - 1 -or $name -match '^\d{1,3}(?:\.\d{1,3}){3}$') { return '' }
    $domain = $name.Substring($dot + 1)
    $forest = Get-Variable -Name DhcpForestDomains -Scope Script -ValueOnly -ErrorAction Ignore
    if ($null -eq $forest) { $forest = Get-Variable -Name domainList -Scope Script -ValueOnly -ErrorAction Ignore }
    if (@($forest | Where-Object { $_ }).Count -and @($forest) -notcontains $domain) { return '' }
    $domain
}

function ConvertTo-DhcpLeaseRow {
    param($Lease, [string]$Server, [string]$ScopeName = '', [datetime]$Now = [datetime]::Now)
    @(ConvertTo-DhcpLeaseRowList @($Lease) $Server $ScopeName $Now)[0]
}

function ConvertTo-DhcpTextCase([string[]]$Text, [switch]$Upper) {
    # Texts in lower case, or in upper case with -Upper, in the order given: one call for all of them, joined by line breaks,
    # where a call for each costs more than its work (ConvertTo-DhcpLeaseRowList). A text that has a line break of its own
    # would shift those after it: they're then done one by one.
    $joined = $Text -join "`n"
    $given = @($(if ($Upper) { $joined.ToUpperInvariant() } else { $joined.ToLowerInvariant() }) -split "`n")
    if ($given.Count -ne $Text.Count) { $given = foreach ($each in $Text) { if ($Upper) { $each.ToUpperInvariant() } else { $each.ToLowerInvariant() } } }
    $given
}

function ConvertTo-DhcpLeaseRowList {
    # Leases as the grid lists them, on the read's runspace, so that the window's thread doesn't do it for each row of a
    # big scope. AddressKey: what the Adresse IP column sorts by. An expiry before 1980 or after the year 9000 is what a
    # server may give for none. Late and Never are what the Expire column's colors read (a date can't be compared in
    # XAML). LookupName: the name Ouvrir l'ordinateur asks AD for, in the domain of the server that gave the lease when
    # it has none; '' for BAD_ADDRESS, which the server shows as a declined address's host name. Text: what the filters
    # look in.
    # What the helpers do is written in it (Format-DhcpMac, ConvertTo-DhcpMacKey, ConvertTo-DhcpAddressKey,
    # Get-DhcpLookupName, Get-DhcpRowText; tests pin each to its function), a column at a time, with operators:
    # PowerShell 7.3 and later make each .NET method called cost 1 to 4 µs or more. 65,000 leases take 2.7 s, not 8.6:
    # call none in the loops over all the leases, but for the rare one that isn't as expected. Never by reading a row's
    # PSObject.Properties, which gives each row a member table of its own (3.7 KB).
    param([object[]]$Lease = @(), [string]$Server = '', [string]$ScopeName = '', [datetime]$Now = [datetime]::Now)
    if (-not $Lease.Count) { return }
    $domain = Get-DhcpHostDomain $Server
    $replacement = [string][char]0xFFFD
    $hostNames = [string[]]@(foreach ($each in $Lease) { "$($each.HostName)" }) -creplace '^\s+|\s+\z', '' -creplace '[\p{Cc}\p{Cf}]', $replacement
    $descriptions = [string[]]@(foreach ($each in $Lease) { "$($each.Description)" }) -creplace '[\p{Cc}\p{Cf}]', $replacement
    for ($i = 0; $i -lt $Lease.Count; $i++) {
        if ($hostNames[$i].Length -gt 255) { $hostNames[$i] = Limit-DhcpText $hostNames[$i] 255 }
        if ($descriptions[$i].Length -gt 255) { $descriptions[$i] = Limit-DhcpText $descriptions[$i] 255 }
    }
    $names = @(ConvertTo-DhcpTextCase ($hostNames -creplace '(?s)\..*\z', '') -Upper)
    $lookups = $hostNames -creplace '\.+\z', ''
    # Each number of an address on three digits.
    $addresses = [string[]]@(foreach ($each in $Lease) { "$($each.IPAddress)" })
    $addressKeys = $addresses -creplace '(?<!\d)(\d)(?!\d)', '00$1' -creplace '(?<!\d)(\d\d)(?!\d)', '0$1'
    $clientIds = [string[]]@(foreach ($each in $Lease) { "$($each.ClientId)" })
    $macKeys = @(ConvertTo-DhcpTextCase ($clientIds -creplace '[\s:.\-]', ''))
    $macs = @(ConvertTo-DhcpTextCase $macKeys -Upper) -creplace '(..)(?!\z)', '$1-'
    $states = [string[]]@(foreach ($each in $Lease) { "$($each.AddressState)" })
    $stateTexts = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($state in [System.Collections.Generic.HashSet[string]]::new($states)) { $stateTexts[$state] = Get-DhcpStateText $state }
    # An ID that isn't hex digits in pairs, and an address that isn't IPv4, as their own functions say them.
    $ipv4 = [System.Net.Sockets.AddressFamily]::InterNetwork
    for ($i = 0; $i -lt $Lease.Count; $i++) {
        if ($macKeys[$i] -cnotmatch '^(?:[0-9a-f]{2})+$') { $macs[$i] = Format-DhcpMac $clientIds[$i]; $macKeys[$i] = ConvertTo-DhcpMacKey $macs[$i] }
        $ip = $Lease[$i].IPAddress
        if ($ip -isnot [System.Net.IPAddress] -or $ip.AddressFamily -ne $ipv4) { $addressKeys[$i] = ConvertTo-DhcpAddressKey $addresses[$i] }
    }
    $searches = @(ConvertTo-DhcpTextCase @(for ($i = 0; $i -lt $Lease.Count; $i++) { "$($names[$i]) $($hostNames[$i]) $($addresses[$i])" }))
    $texts = @(ConvertTo-DhcpTextCase @(for ($i = 0; $i -lt $Lease.Count; $i++) {
                $text = $searches[$i]
                foreach ($part in $macs[$i], $macKeys[$i], $stateTexts[$states[$i]], $descriptions[$i]) { if ($part) { $text += " $part" } }
                $text
            }))
    # An expiry's text is worked out once per minute apart (under a day) or per calendar day, as Update-DhcpExpiry does.
    $expiryTexts = @{}
    $never = Format-DhcpExpiry $null $Now
    $type = $script:DhcpLeaseRowType
    $i = -1
    foreach ($each in $Lease) {
        $i++
        $expires = $null
        $late = $false
        $expiresText = $never
        if ($null -ne $each.LeaseExpiryTime) {
            $date = [datetime]$each.LeaseExpiryTime
            if ($date.Year -ge 1980 -and $date.Year -le 9000) {
                $expires = $date
                $late = $date -lt $Now
                $apart = $date - $Now
                $key = if ($apart.Days -eq 0) { "$late $($apart.Hours):$($apart.Minutes)" } else { "$($date.Year)-$($date.DayOfYear)" }
                $expiresText = $expiryTexts[$key]
                if ($null -eq $expiresText) { $expiresText = $expiryTexts[$key] = Format-DhcpExpiry $date $Now }
            }
        }
        $state = $states[$i]
        $lookup = ''
        if ($state -ne 'Declined' -and $hostNames[$i] -ne 'BAD_ADDRESS' -and $lookups[$i] -cmatch '^[\p{L}\p{N}_-]{1,63}(?:\.[\p{L}\p{N}_.-]+)?\z') {
            $lookup = if ($domain -and $lookups[$i] -cnotmatch '\.') { "$($lookups[$i]).$domain" } else { $lookups[$i] }
        }
        $row = $type::new()
        $row.Server = $Server
        $row.ScopeId = "$($each.ScopeId)"
        $row.ScopeName = $ScopeName
        $row.IPAddress = $addresses[$i]
        $row.AddressKey = $addressKeys[$i]
        $row.MAC = $macs[$i]
        $row.MacKey = $macKeys[$i]
        $row.HostName = $hostNames[$i]
        $row.Name = $names[$i]
        $row.State = $state
        $row.StateText = $stateTexts[$state]
        $row.Expires = $expires
        $row.ExpiresText = $expiresText
        $row.Description = $descriptions[$i]
        $row.SearchText = $searches[$i]
        $row.Late = $late
        $row.Never = $null -eq $expires
        $row.LookupName = $lookup
        $row.Text = $texts[$i]
        if ($each.IPAddress -is [System.Net.IPAddress] -and $each.IPAddress.AddressFamily -eq $ipv4) {
            # Its four bytes the other way round, the first being the lowest of Address: a property, where a method called
            # for each of 65,000 leases takes longer.
            $bytes = $each.IPAddress.Address
            $row.Number = (($bytes -band 0xFF) -shl 24) -bor (($bytes -band 0xFF00) -shl 8) -bor (($bytes -shr 8) -band 0xFF00) -bor ($bytes -shr 24)
        }
        $row
    }
}

function ConvertTo-DhcpReservationRow {
    # One reservation as the grid lists it: ConvertTo-DhcpReservationRowList' row, for one reservation (the card's). $InUse:
    # whether its address has an active lease.
    param($Reservation, [string]$Server, [string]$ScopeName = '', [bool]$InUse = $false)
    $used = [System.Collections.Generic.HashSet[string]]::new()
    if ($InUse) { $null = $used.Add("$($Reservation.IPAddress)") }
    @(ConvertTo-DhcpReservationRowList @($Reservation) $Server $ScopeName $used)[0]
}

function ConvertTo-DhcpReservationRowList {
    # Reservations as the grid lists them, from what Get-DhcpServerv4Reservation gives, on $Server, in the scope called
    # $ScopeName: a row each, in the order given. $Used: the addresses that have an active lease (the reservation's own,
    # ActiveReservation), whose reservations are said « Utilisée », and the others « Libre ». Name is the reservation's name as
    # DHCP has it, which its computer is looked up by when it's a computer's name, in the server's domain when it has none (as
    # ConvertTo-DhcpLeaseRowList' rows, which tell of Late, Never, LookupName and Text, made here too: a reservation has no
    # expiry, so it is never late, and never ends). Name and Description are neutralized and cut as a host name is.
    # A column at a time, for the reasons said there: 1,000 reservations take 0.1 s, not 0.4 with a call to each helper for
    # each of them.
    param([object[]]$Reservation = @(), [string]$Server = '', [string]$ScopeName = '', [System.Collections.Generic.HashSet[string]]$Used)
    if (-not $Reservation.Count) { return }
    $domain = Get-DhcpHostDomain $Server
    $usedText = Tr 'Utilisée'
    $freeText = Tr 'Libre'
    $replacement = [string][char]0xFFFD
    $names = [string[]]@(foreach ($each in $Reservation) { "$($each.Name)" }) -creplace '^\s+|\s+\z', '' -creplace '[\p{Cc}\p{Cf}]', $replacement
    $descriptions = [string[]]@(foreach ($each in $Reservation) { "$($each.Description)" }) -creplace '[\p{Cc}\p{Cf}]', $replacement
    # Each number of an address on three digits.
    $addresses = [string[]]@(foreach ($each in $Reservation) { "$($each.IPAddress)" })
    $addressKeys = $addresses -creplace '(?<!\d)(\d)(?!\d)', '00$1' -creplace '(?<!\d)(\d\d)(?!\d)', '0$1'
    $clientIds = [string[]]@(foreach ($each in $Reservation) { "$($each.ClientId)" })
    $macKeys = @(ConvertTo-DhcpTextCase ($clientIds -creplace '[\s:.\-]', ''))
    $macs = @(ConvertTo-DhcpTextCase $macKeys -Upper) -creplace '(..)(?!\z)', '$1-'
    # What isn't as expected, as its own function says it.
    $ipv4 = [System.Net.Sockets.AddressFamily]::InterNetwork
    for ($i = 0; $i -lt $Reservation.Count; $i++) {
        if ($names[$i].Length -gt 255) { $names[$i] = Limit-DhcpText $names[$i] 255 }
        if ($descriptions[$i].Length -gt 255) { $descriptions[$i] = Limit-DhcpText $descriptions[$i] 255 }
        if ($macKeys[$i] -cnotmatch '^(?:[0-9a-f]{2})+$') { $macs[$i] = Format-DhcpMac $clientIds[$i]; $macKeys[$i] = ConvertTo-DhcpMacKey $macs[$i] }
        $ip = $Reservation[$i].IPAddress
        if ($ip -isnot [System.Net.IPAddress] -or $ip.AddressFamily -ne $ipv4) { $addressKeys[$i] = ConvertTo-DhcpAddressKey $addresses[$i] }
    }
    $searches = @(ConvertTo-DhcpTextCase @(for ($i = 0; $i -lt $Reservation.Count; $i++) { "$($names[$i]) $($addresses[$i])" }))
    for ($i = 0; $i -lt $Reservation.Count; $i++) {
        $inUse = [bool]($Used -and $Used.Contains($addresses[$i]))
        $stateText = if ($inUse) { $usedText } else { $freeText }
        $lookup = $names[$i] -creplace '\.+\z', ''
        if ($lookup -cnotmatch '^[\p{L}\p{N}_-]{1,63}(?:\.[\p{L}\p{N}_.-]+)?\z') { $lookup = '' }
        elseif ($domain -and $lookup -cnotmatch '\.') { $lookup = "$lookup.$domain" }
        [pscustomobject]@{
            Server      = $Server
            ScopeId     = "$($Reservation[$i].ScopeId)"
            ScopeName   = $ScopeName
            IPAddress   = $addresses[$i]
            AddressKey  = $addressKeys[$i]
            MAC         = $macs[$i]
            MacKey      = $macKeys[$i]
            Name        = $names[$i]
            Description = $descriptions[$i]
            InUse       = $inUse
            StateText   = $stateText
            SearchText  = $searches[$i]
            Late        = $false
            Never       = $true
            LookupName  = $lookup
            Text        = Join-DhcpRowText $searches[$i] $macs[$i] $macKeys[$i] $stateText $descriptions[$i]
        }
    }
}

function Join-DhcpRowText([string]$SearchText, [string]$MAC, [string]$MacKey, [string]$StateText, [string]$Description) {
    # What the filters look in, MAC as shown and without separators.
    $parts = foreach ($part in $SearchText, $MAC, $MacKey, $StateText, $Description) { if ($part) { $part } }
    ($parts -join ' ').ToLowerInvariant()
}

function Get-DhcpRowText([object]$Row) {
    # Read from its properties as they are, which never builds the row a member table (what reading
    # $Row.PSObject.Properties does, 3.7 KB a row: 400 MB on a big site). A hand-made row that lacks one of them is read
    # through PSObject.Properties.
    try { return Join-DhcpRowText "$($Row.SearchText)" "$($Row.MAC)" "$($Row.MacKey)" "$($Row.StateText)" "$($Row.Description)" }
    catch { Write-Verbose "Row without its text properties: $_" }
    $values = foreach ($name in 'SearchText', 'MAC', 'MacKey', 'StateText', 'Description') {
        $property = $Row.PSObject.Properties[$name]
        if ($property -and $property.Value) { "$($property.Value)" } else { '' }
    }
    Join-DhcpRowText @values
}

function Get-DhcpRowName($Row) {
    # The name Ouvrir l'ordinateur asks AD for, '' when there's none. A hand-made row without LookupName: worked out.
    try { $known = $Row.LookupName; if ($null -ne $known) { return "$known" } }
    catch { Write-Verbose "Row without a LookupName: $_" }
    Get-DhcpLookupName $(if ($Row.PSObject.Properties['HostName']) { $Row.HostName } else { $Row.Name })
}

function Test-DhcpInScope($Scope, [string]$Address) {
    # By its ScopeId and Mask: which servers can have a lease for it.
    $ip = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    # A scope whose id or mask isn't an address (what a broken or hostile server could give) holds none: no error.
    $netIp, $maskIp = $null, $null
    if (-not [System.Net.IPAddress]::TryParse("$($Scope.ScopeId)", [ref]$netIp) -or -not [System.Net.IPAddress]::TryParse("$($Scope.Mask)", [ref]$maskIp)) { return $false }
    if ($netIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or $maskIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    $net = $netIp.GetAddressBytes()
    $mask = $maskIp.GetAddressBytes()
    $bytes = $ip.GetAddressBytes()
    for ($i = 0; $i -lt 4; $i++) { if (($bytes[$i] -band $mask[$i]) -ne ($net[$i] -band $mask[$i])) { return $false } }
    $true
}

function Get-DhcpHoldingScope([object[]]$Scopes, [string]$Address) {
    # The scopes whose subnet holds an IPv4 address, in the order given: those Test-DhcpInScope says yes to. For a site's
    # whole list, which can be a thousand: the address is made a number once, and the subnets once for a list
    # (Get-DhcpSubnet), as each text searched goes over the same one.
    $ip = $null
    if (-not $Scopes -or -not [System.Net.IPAddress]::TryParse($Address, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return }
    $number = [long][System.BitConverter]::ToUInt32($ip.GetAddressBytes(), 0)
    $subnet = $null
    if (-not $script:DhcpSubnets.TryGetValue($Scopes, [ref]$subnet)) {
        $subnet = Get-DhcpSubnet $Scopes
        $script:DhcpSubnets.Add($Scopes, $subnet)
    }
    $nets = $subnet.Net
    $masks = $subnet.Mask
    for ($i = 0; $i -lt $nets.Length; $i++) {
        if ($masks[$i] -ge 0 -and ($number -band $masks[$i]) -eq $nets[$i]) { $Scopes[$i] }
    }
}

function Get-DhcpSubnet([object[]]$Scopes) {
    # The subnets of a list of scopes as numbers, in its order: Net and Mask, whose -1 is a scope that holds nothing (its id or
    # its mask isn't an address). Each mask is read once however many scopes have it.
    $four = [System.Net.Sockets.AddressFamily]::InterNetwork
    $nets = [long[]]::new($Scopes.Count)
    $all = [long[]]::new($Scopes.Count)
    $masks = @{}
    $net, $given = $null, $null
    $at = -1
    foreach ($scope in $Scopes) {
        $at++
        $all[$at] = -1
        $text = "$($scope.Mask)"
        $mask = $masks[$text]
        if ($null -eq $mask) {
            # -1: not a mask, and the scopes that have it hold nothing.
            $mask = if ([System.Net.IPAddress]::TryParse($text, [ref]$given) -and $given.AddressFamily -eq $four) { [long][System.BitConverter]::ToUInt32($given.GetAddressBytes(), 0) } else { [long]-1 }
            $masks[$text] = $mask
        }
        if ($mask -lt 0 -or -not [System.Net.IPAddress]::TryParse("$($scope.ScopeId)", [ref]$net) -or $net.AddressFamily -ne $four) { continue }
        $all[$at] = $mask
        $nets[$at] = [long][System.BitConverter]::ToUInt32($net.GetAddressBytes(), 0) -band $mask
    }
    @{ Net = $nets; Mask = $all }
}

function Get-DhcpSortedScope([object[]]$Scopes) {
    # Scopes in address order, those of one address in the order given. By a number, not by a text made for each: each server's
    # read brings hundreds. With an id that isn't an IPv4 address among them, by the texts (ConvertTo-DhcpAddressKey).
    $order = [long[]]::new($Scopes.Count)
    $ip = $null
    for ($i = 0; $i -lt $order.Length; $i++) {
        if (-not [System.Net.IPAddress]::TryParse("$($Scopes[$i].ScopeId)", [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            return $Scopes | Sort-Object { ConvertTo-DhcpAddressKey $_.ScopeId }
        }
        $b = $ip.GetAddressBytes()
        $number = ([long]$b[0] -shl 24) -bor ([long]$b[1] -shl 16) -bor ([long]$b[2] -shl 8) -bor [long]$b[3]
        # Its place in the list last: it breaks the ties, and says which scope the number is.
        $order[$i] = ($number -shl 24) -bor [long]$i
    }
    [Array]::Sort($order)
    foreach ($each in $order) { $Scopes[$each -band 0xFFFFFF] }
}

function Test-DhcpSameSource([object[]]$Now, [object[]]$Before) {
    # Whether two lists are of the very same objects, in the same order (Merge-DhcpServerScope's: what a group was made from).
    if ($Now.Count -ne $Before.Count) { return $false }
    for ($i = 0; $i -lt $Now.Count; $i++) { if (-not [object]::ReferenceEquals($Now[$i], $Before[$i])) { return $false } }
    $true
}

function Merge-DhcpServerScope {
    # One group for a server, or for the servers in failover with each other ($Server: AD's list, to know a partner
    # given by its address or its short name). A failover pair has the same scopes on both: each is taken from the first
    # by name that answered (Scope.Server), its Partner to be asked only if that one fails. A partner that wasn't read
    # is still in the group's Servers. Problem: when it's alone or all its partners failed; Failed: when another one
    # answered. $Kept: the groups of the last call, by Id. One whose servers' reads are the very ones it was made from
    # is given again, the same object, so that what was worked out from it still holds.
    param([object[]]$Read = @(), [object[]]$Server = @(), [hashtable]$Kept)
    $names = [System.Collections.Generic.List[string]]::new()
    $reads = @{}
    foreach ($each in $Read) { $key = "$($each.Server)".ToLowerInvariant(); if ($key -and -not $reads.ContainsKey($key)) { $reads[$key] = $each; $names.Add($key) } }
    foreach ($each in $Server) { $key = "$($each.Name)".ToLowerInvariant(); if ($key -and -not $names.Contains($key)) { $names.Add($key) } }
    $resolve = {
        param([string]$Partner)
        $given = $Partner.Trim().TrimEnd('.').ToLowerInvariant()
        foreach ($known in $names) { if ($known -eq $given) { return $known } }
        foreach ($each in $Server) {
            $addresses = if ($each.PSObject.Properties['Addresses']) { @($each.Addresses) } else { @($each.Address) }
            foreach ($address in $addresses) { if ("$address" -and "$address" -eq $given) { return "$($each.Name)".ToLowerInvariant() } }
        }
        # By its first label, unless it's an address (« 10.6.6.6 » is not the server called 10.something).
        $address = $null
        if (-not [System.Net.IPAddress]::TryParse($given, [ref]$address)) {
            $short = ($given -split '\.')[0]
            $matching = @($names | Where-Object { ($_ -split '\.')[0] -eq $short })
            if ($matching.Count -eq 1) { return $matching[0] }
        }
        $given
    }
    # The servers joined by a failover relationship are one group: each points at its group's first name.
    $parent = @{}
    $root = {
        param([string]$Name)
        while ($parent[$Name] -ne $Name) { $Name = $parent[$Name] }
        $Name
    }
    foreach ($key in $reads.Keys) { $parent[$key] = $key }
    foreach ($key in @($reads.Keys)) {
        foreach ($relation in @($reads[$key].Failover)) {
            $partner = & $resolve "$($relation.Partner)"
            if (-not $partner) { continue }
            if (-not $parent.ContainsKey($partner)) { $parent[$partner] = $partner }
            $one, $other = (& $root $key), (& $root $partner)
            if ($one -ne $other) { $parent[$other] = $one }
        }
    }
    $members = @{}
    foreach ($key in $parent.Keys) { $top = & $root $key; if (-not $members.ContainsKey($top)) { $members[$top] = [System.Collections.Generic.List[string]]::new() }; $members[$top].Add($key) }
    $groups = foreach ($top in $members.Keys) {
        $servers = @($members[$top] | Sort-Object)
        if ($Kept) {
            # Its scopes too: F5 gives a read others (Set-DhcpScopeFigure).
            $from = [System.Collections.Generic.List[object]]::new()
            $from.Add($Server)
            foreach ($key in $servers) {
                $each = $reads[$key]
                $from.Add($each)
                if ($each) { $from.Add($each.Scopes) }
            }
            $last = $Kept[$servers -join '+']
            if ($last -and (Test-DhcpSameSource $from.ToArray() $last.From)) { $last.Group; continue }
        }
        $answered = @($servers | Where-Object { $reads.ContainsKey($_) -and -not $reads[$_].Problem })
        $failed = @($servers | Where-Object { $reads.ContainsKey($_) -and $reads[$_].Problem })
        # The scopes a server says it shares, as its partner has them: a partner read before the failover was set up has the
        # same scope without knowing it. A partner's name is looked for once ($partners): every scope of a pair gives it again.
        $partners = @{}
        $shared = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($key in $answered) {
            foreach ($scope in @($reads[$key].Scopes)) {
                $given = "$($scope.Partner)"
                if (-not $given) { continue }
                if (-not $partners.ContainsKey($given)) { $partners[$given] = & $resolve $given }
                $null = $shared.Add("$($partners[$given])|$($scope.ScopeId)")
            }
        }
        $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $scopes = foreach ($key in $answered) {
            foreach ($scope in @($reads[$key].Scopes)) {
                if (-not $scope.Partner) {
                    # Listed from the partner that knows of the failover: its row says which two servers have the scope.
                    $own = "$key|$($scope.ScopeId)"
                    if (-not $shared.Contains($own) -and $seen.Add($own)) { $scope }
                    continue
                }
                # The first partner's is kept. Told apart by the pair's first server, not by its address alone: in a
                # chain of failovers (A-B, B-C, C-D), A-B and C-D may each have a scope of the same address.
                $partner = $partners["$($scope.Partner)"]
                $first = if ([string]::Compare($partner, $key, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $partner } else { $key }
                if (-not $seen.Add("$first|$($scope.ScopeId)")) { continue }
                # A copy, with its partner's name as the reads take it: the failover gave it as it is on the server (an
                # address, a short name).
                $copy = $scope.PSObject.Copy()
                $copy.Partner = $partner
                $copy
            }
        }
        $problem = ''
        if (-not $answered.Count -and $failed.Count) {
            $reasons = @($failed | ForEach-Object { $reads[$_].Problem } | Select-Object -Unique)
            $problem = if ($reasons.Count -eq 1) { $reasons[0] } else { (@($failed | ForEach-Object { (Tr '{0} : {1}') -f (Get-DhcpDistinctName $_ $Server), $reads[$_].Problem }) -join (Tr ' ; ')) }
        }
        $sub = if ($problem) { $problem } elseif ($servers.Count -gt 1) { Tr 'basculement' } elseif ($servers[0].Contains('.')) { ($servers[0] -split '\.', 2)[1] } else { '' }
        $group = [pscustomobject]@{
            Id      = $servers -join '+'
            Servers = $servers
            Label   = @($servers | ForEach-Object { Get-DhcpDistinctName $_ $Server }) -join ' ⇄ '
            Sub     = $sub
            Problem = $problem
            Failed  = @(if ($answered.Count) { $failed | ForEach-Object { (Tr '{0} : {1}') -f (Get-DhcpDistinctName $_ $Server), $reads[$_].Problem } })
            Scopes  = @(Get-DhcpSortedScope @($scopes))
        }
        if ($Kept) { $Kept[$group.Id] = @{ From = $from.ToArray(); Group = $group } }
        $group
    }
    if ($Kept) {
        $ids = @($groups | ForEach-Object { $_.Id })
        foreach ($id in @($Kept.Keys)) { if ($id -notin $ids) { $Kept.Remove($id) } }
    }
    @($groups | Sort-Object { $_.Servers[0] })
}

function Read-DhcpServer {
    # On a DHCP runspace, three calls: a part that fails fails the whole, as a scope without its statistics would look
    # empty. The rows are made inside the try too: a value that can't be read (a mask that isn't an address) is said as
    # « réponse illisible », not with the error's text, which would hold it.
    param([Parameter(Mandatory)] [string]$Server)
    $read = New-DhcpServerRead $Server
    $stage = ''
    try {
        Import-DhcpModule
        $scopes = @(Get-DhcpServerv4Scope -ComputerName $Server -ErrorAction Stop)
        $statistics = @(Get-DhcpServerv4ScopeStatistics -ComputerName $Server -ErrorAction Stop)
        $relations = try { @(Get-DhcpServerv4Failover -ComputerName $Server -ErrorAction Stop) }
        catch { if (Test-DhcpNotFound $_ 'Failover') { @() } else { throw } }
        $stage = 'rows'
        $byScope = @{}
        foreach ($each in $statistics) { $byScope[(ConvertTo-DhcpShownName "$($each.ScopeId)" 45)] = $each }
        $partnerOf = @{}
        $failover = foreach ($relation in $relations) {
            # A name the server gives, which the page shows.
            $partner = ConvertTo-DhcpShownName "$($relation.PartnerServer)".Trim().TrimEnd('.').ToLowerInvariant() 255
            $ids = @($relation.ScopeId | Where-Object { $null -ne $_ } | ForEach-Object { ConvertTo-DhcpShownName "$_" 45 })
            foreach ($id in $ids) { $partnerOf[$id] = $partner }
            [pscustomobject]@{ Name = ConvertTo-DhcpShownName "$($relation.Name)"; Partner = $partner; ScopeIds = $ids; Mode = ConvertTo-DhcpShownName "$($relation.Mode)" 64; State = ConvertTo-DhcpShownName "$($relation.State)" 64 }
        }
        $rows = @($scopes | ForEach-Object {
                $id = ConvertTo-DhcpShownName "$($_.ScopeId)" 45
                ConvertTo-DhcpScopeRow $_ $byScope[$id] $Server $(if ($partnerOf.ContainsKey($id)) { $partnerOf[$id] } else { '' })
            } | Sort-Object { ConvertTo-DhcpAddressKey $_.ScopeId })
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        $read.Problem = if ($stage -eq 'rows') { Tr 'réponse illisible du serveur' } else { Get-DhcpFailureReason $_ }
        return $read
    }
    $read.Scopes = $rows
    $read.Failover = @($failover)
    $read.ReadAt = [datetime]::Now
    $read
}

function Read-DhcpScope {
    # On a DHCP runspace. An InactiveReservation entry isn't a lease: it only shows under its reservation, as « Libre ».
    # $Figures: the scope's statistics too, so a scope read again on its own (F5) brings them up to date; a [bool], not
    # a switch, as Start-BackgroundRead gives arguments by position. The rows are made inside the try, as
    # Read-DhcpServer's are.
    param([Parameter(Mandatory)] [string]$Server, [Parameter(Mandatory)] [string]$ScopeId, [string]$ScopeName = '', [bool]$Figures = $false)
    $read = New-DhcpScopeRead $Server $ScopeId
    $stage = ''
    try {
        Import-DhcpModule
        $statistics = @(if ($Figures) { Get-DhcpServerv4ScopeStatistics -ComputerName $Server -ScopeId $ScopeId -ErrorAction Stop })
        $leases = @(Get-DhcpServerv4Lease -ComputerName $Server -ScopeId $ScopeId -AllLeases -ErrorAction Stop)
        $reservations = @(Get-DhcpServerv4Reservation -ComputerName $Server -ScopeId $ScopeId -ErrorAction Stop)
        $stage = 'rows'
        $now = [datetime]::Now
        $used = [System.Collections.Generic.HashSet[string]]::new()
        $given = [System.Collections.Generic.List[object]]::new($leases.Count)
        foreach ($lease in $leases) {
            $state = "$($lease.AddressState)"
            if ($state -eq 'ActiveReservation') { $null = $used.Add("$($lease.IPAddress)") }
            if ($state -ne 'InactiveReservation') { $given.Add($lease) }
        }
        $leaseRows = @(ConvertTo-DhcpLeaseRowList $given.ToArray() $Server $ScopeName $now)
        $reservationRows = @(ConvertTo-DhcpReservationRowList $reservations $Server $ScopeName $used)
        $figure = if ($Figures) { ConvertTo-DhcpScopeFigure $(if ($statistics.Count) { $statistics[0] }) }
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        $read.Problem = if ($stage -eq 'rows') { Tr 'réponse illisible du serveur' } else { Get-DhcpFailureReason $_ }
        return $read
    }
    $read.Leases = $leaseRows
    $read.Reservations = $reservationRows
    $read.Figures = $figure
    $read.ReadAt = $now
    $read
}

function Read-DhcpExclusion {
    # The ranges a scope excludes from what its server hands out: Exclusions, each as Start and End, both numbers
    # (ConvertTo-DhcpAddressNumber), in address order, none for a scope that has none, and Problem ('' or why). Read apart
    # from the scope's leases (Read-DhcpScope), so that a server that fails here costs only this. For a scope with no
    # exclusion the real cmdlet gives nothing (Windows Server 2022); an error that only says nothing was found
    # (Test-DhcpNotFound -For Exclusion) counts as none too. A range that can't be read fails the whole read (« réponse illisible du serveur »):
    # left out, its addresses would pass for free ones. On a DHCP runspace, with $Server its DNS name.
    param([Parameter(Mandatory)] [string]$Server, [Parameter(Mandatory)] [string]$ScopeId)
    $read = [pscustomobject]@{ Server = $Server; ScopeId = $ScopeId; Exclusions = @(); Problem = ''; ReadAt = [datetime]::Now }
    $stage = ''
    try {
        Import-DhcpModule
        $ranges = try { @(Get-DhcpServerv4ExclusionRange -ComputerName $Server -ScopeId $ScopeId -ErrorAction Stop) }
        catch { if (Test-DhcpNotFound $_ -For Exclusion) { @() } else { throw } }
        $stage = 'rows'
        $exclusions = @(foreach ($range in $ranges) {
                $start = ConvertTo-DhcpAddressNumber "$($range.StartRange)"
                $end = ConvertTo-DhcpAddressNumber "$($range.EndRange)"
                if ($null -eq $start -or $null -eq $end -or $end -lt $start) { throw 'Unreadable exclusion range' }
                [pscustomobject]@{ Start = $start; End = $end }
            })
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        $read.Problem = if ($stage -eq 'rows') { Tr 'réponse illisible du serveur' } else { Get-DhcpFailureReason $_ }
        $read.ReadAt = [datetime]::Now
        return $read
    }
    $read.Exclusions = @($exclusions | Sort-Object Start, End)
    $read.ReadAt = [datetime]::Now
    $read
}

function Read-DhcpOption {
    # What a scope gives its devices as gateway (option 3) and DNS servers (option 6): Gateway and Dns, addresses as texts in
    # the server's order, none for one that isn't set, and Problem ('' or why). The scope's own options first; the server's are
    # asked only for the one the scope hasn't, which it then takes from there. Every option is asked and the two kept, rather
    # than -OptionId 3, 6: asked by its number, one that isn't set is an error. A policy's or a class's values aren't
    # everyone's: left out. A value that isn't an IPv4 address fails the whole read (« réponse illisible du serveur »). On a
    # DHCP runspace, with $Server its DNS name.
    param([Parameter(Mandatory)] [string]$Server, [Parameter(Mandatory)] [string]$ScopeId)
    $read = [pscustomobject]@{ Server = $Server; ScopeId = $ScopeId; Gateway = @(); Dns = @(); Problem = ''; ReadAt = [datetime]::Now }
    $found = @{}
    $stage = ''
    try {
        Import-DhcpModule
        foreach ($from in 'Scope', 'Server') {
            if ($found.ContainsKey(3) -and $found.ContainsKey(6)) { break }
            $where = if ($from -eq 'Scope') { @{ ScopeId = $ScopeId } } else { @{} }
            $stage = ''
            $options = try { @(Get-DhcpServerv4OptionValue -ComputerName $Server @where -ErrorAction Stop) }
            catch { if (Test-DhcpNotFound $_ -For Option) { @() } else { throw } }
            $stage = 'rows'
            foreach ($option in $options) {
                $id = [int]$option.OptionId
                if ($id -notin 3, 6 -or $found.ContainsKey($id)) { continue }
                if (@('PolicyName', 'UserClass', 'VendorClass' | Where-Object { $option.PSObject.Properties[$_] -and "$($option.$_)" }).Count) { continue }
                $addresses = @($option.Value | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
                foreach ($address in $addresses) { if ($null -eq (ConvertTo-DhcpAddressNumber $address)) { throw 'Unreadable option value' } }
                # Set to nothing: as if it weren't, so that the server's is used.
                if ($addresses.Count) { $found[$id] = $addresses }
            }
        }
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        $read.Problem = if ($stage -eq 'rows') { Tr 'réponse illisible du serveur' } else { Get-DhcpFailureReason $_ }
        $read.ReadAt = [datetime]::Now
        return $read
    }
    if ($found.ContainsKey(3)) { $read.Gateway = @($found[3]) }
    if ($found.ContainsKey(6)) { $read.Dns = @($found[6]) }
    $read.ReadAt = [datetime]::Now
    $read
}

function Find-DhcpLease {
    # On a DHCP runspace. Lease: its row, or $null when the server has none; Problem: why it couldn't be asked. A
    # reservation without a lease isn't a lease: the server's entry for it (InactiveReservation) is Reservation, whose
    # name is its host name.
    param([Parameter(Mandatory)] [string]$Server, [Parameter(Mandatory)] [string]$Address)
    $result = [pscustomobject]@{ Server = $Server; Address = $Address; Lease = $null; Reservation = $null; Problem = ''; ReadAt = [datetime]::Now }
    $ip = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $result }
    try {
        Import-DhcpModule
        $entries = @(Get-DhcpServerv4Lease -ComputerName $Server -IPAddress $Address -ErrorAction Stop)
        $lease = $entries | Where-Object { "$($_.AddressState)" -ne 'InactiveReservation' } | Select-Object -First 1
        if ($lease) { $result.Lease = ConvertTo-DhcpLeaseRow $lease $Server }
        else {
            $entry = $entries | Select-Object -First 1
            if ($entry) {
                $result.Reservation = ConvertTo-DhcpReservationRow ([pscustomobject]@{
                        IPAddress = $entry.IPAddress; ScopeId = $entry.ScopeId; ClientId = $entry.ClientId; Name = $entry.HostName; Description = $entry.Description
                    }) $Server
            }
        }
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        if (-not (Test-DhcpNotFound $_ 'Lease')) { $result.Problem = Get-DhcpFailureReason $_ }
    }
    $result.ReadAt = [datetime]::Now
    $result
}

function Get-DhcpCacheEntry([string]$Server, [switch]$Create) {
    # $null when there's none, unless -Create.
    $key = $Server.ToLowerInvariant()
    if (-not $script:DhcpCache.ContainsKey($key)) {
        if (-not $Create) { return $null }
        $script:DhcpCache[$key] = @{ Server = $null; Scopes = @{}; Exclusions = @{}; Options = @{} }
    }
    $script:DhcpCache[$key]
}

function Set-DhcpServerCache($Read) {
    # Failed or not.
    (Get-DhcpCacheEntry $Read.Server -Create).Server = $Read
}

function Get-DhcpServerCache([string]$Server) {
    $entry = Get-DhcpCacheEntry $Server
    if ($entry) { $entry.Server }
}

function Set-DhcpScopeFigure([string]$Server, [string]$ScopeId, $Figures) {
    # In its server's read as it was kept, which the rail is made from. A copy of the row: the rows are shared with the
    # groups already drawn.
    $read = Get-DhcpServerCache $Server
    if (-not $read -or $read.Problem) { return }
    $read.Scopes = @(foreach ($scope in $read.Scopes) {
            if ($scope.ScopeId -ne $ScopeId) { $scope; continue }
            $copy = $scope.PSObject.Copy()
            foreach ($name in 'InUse', 'Free', 'Reserved', 'Percent') { $copy.$name = $Figures.$name }
            $copy
        })
}

function Set-DhcpScopeCache($Read) {
    # Failed or not.
    (Get-DhcpCacheEntry $Read.Server -Create).Scopes[[string]$Read.ScopeId] = $Read
}

function Get-DhcpScopeCache([string]$Server, [string]$ScopeId) {
    $entry = Get-DhcpCacheEntry $Server
    if ($entry -and $entry.Scopes.ContainsKey($ScopeId)) { $entry.Scopes[$ScopeId] }
}

function Set-DhcpExclusionCache($Read) {
    # Keeps a scope's exclusion read (Read-DhcpExclusion's, failed or not), apart from the scope's own read.
    (Get-DhcpCacheEntry $Read.Server -Create).Exclusions[[string]$Read.ScopeId] = $Read
}

function Get-DhcpExclusionCache([string]$Server, [string]$ScopeId) {
    # A scope's exclusion read as it was kept, or $null when it wasn't read.
    $entry = Get-DhcpCacheEntry $Server
    if ($entry -and $entry.Exclusions.ContainsKey($ScopeId)) { $entry.Exclusions[$ScopeId] }
}

function Clear-DhcpExclusionCache([string]$Server, [string]$ScopeId) {
    # Forgets one scope's exclusions, so that they're asked for again; the rest of what was read of its server stays.
    $entry = Get-DhcpCacheEntry $Server
    if ($entry) { $entry.Exclusions.Remove($ScopeId) }
}

function Set-DhcpOptionCache($Read) {
    # Keeps a scope's gateway and DNS servers (Read-DhcpOption's, failed or not), apart from the scope's own read.
    (Get-DhcpCacheEntry $Read.Server -Create).Options[[string]$Read.ScopeId] = $Read
}

function Get-DhcpOptionCache([string]$Server, [string]$ScopeId) {
    # A scope's gateway and DNS servers as they were kept, or $null when they weren't read.
    $entry = Get-DhcpCacheEntry $Server
    if ($entry -and $entry.Options.ContainsKey($ScopeId)) { $entry.Options[$ScopeId] }
}

function Clear-DhcpOptionCache([string]$Server, [string]$ScopeId) {
    # Forgets one scope's gateway and DNS servers, so that they're asked for again.
    $entry = Get-DhcpCacheEntry $Server
    if ($entry) { $entry.Options.Remove($ScopeId) }
}

function Get-DhcpCachedScopeId([string]$Server, [switch]$Unsorted) {
    # In address order: what Tout actualiser reads again after the scopes. -Unsorted: for a caller that makes a set of
    # them.
    $entry = Get-DhcpCacheEntry $Server
    if ($entry -and $Unsorted) { return @($entry.Scopes.Keys) }
    if ($entry) { @($entry.Scopes.Keys | Sort-Object { ConvertTo-DhcpAddressKey $_ }) } else { @() }
}

function Clear-DhcpCache([string]$Server) {
    # One server's, or everything: the list of servers too, which is then read again from AD.
    if ($Server) { $script:DhcpCache.Remove($Server.ToLowerInvariant()) }
    else { $script:DhcpCache.Clear(); $script:DhcpServerList = $null; $script:DhcpFindFailure = @{}; $script:DhcpCacheGeneration++ }
}

function Test-DhcpListRetry($List, [datetime]$Now = [datetime]::Now) {
    # Without it, the Réseau card, left out while the list says it couldn't be read, would stay so until Tout actualiser
    # on the DHCP tab.
    [bool]($List -and $List.Problem -and ($Now - [datetime]$List.ReadAt).TotalSeconds -ge $script:DhcpRetrySeconds)
}

function Set-DhcpFindAnswer([object[]]$Answer, [datetime]$Now = [datetime]::Now) {
    # An answer forgets the failure before. One that is a failure kept (Kept, not asked this time) changes nothing, or a
    # server that keeps failing would never be asked again.
    foreach ($each in @($Answer)) {
        $key = "$($each.Server)".ToLowerInvariant()
        if (-not $key -or $each.PSObject.Properties['Kept']) { continue }
        if ($each.Problem) { $script:DhcpFindFailure[$key] = @{ Problem = [string]$each.Problem; At = $Now } } else { $script:DhcpFindFailure.Remove($key) }
    }
}

function Get-DhcpRecentFailure([datetime]$Now = [datetime]::Now) {
    # By name (lower case), each with why. Only the card's own failures: a server the DHCP tab couldn't read may still
    # give one address's lease.
    $failed = @{}
    foreach ($key in @($script:DhcpFindFailure.Keys)) {
        $kept = $script:DhcpFindFailure[$key]
        if (($Now - $kept.At).TotalSeconds -lt $script:DhcpRetrySeconds) { $failed[$key] = $kept.Problem }
    }
    $failed
}

function Set-DhcpServerListCache($List) {
    $script:DhcpServerList = $List
}

function Get-DhcpServerListCache {
    $script:DhcpServerList
}

function Get-DhcpServerChoice {
    # As parametres.json keeps them (DhcpAdded: DNS names, lower case). A server AD authorizes later isn't read until
    # it's added: a site with many servers isn't asked all at once. Empty when the file has none, can't be read or has
    # something else than a list; what isn't a name in the list is left out.
    $saved = Read-JsonSetting $script:SettingsPath DhcpAdded
    if (-not $saved) { return @() }
    $value = $saved.DhcpAdded
    if ($value -isnot [array]) { return @() }
    # A set, not Select-Object -Unique, which grows with the square of the names (13 s for 20,000, on the window's
    # thread).
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $names = foreach ($each in $value) {
        if ($each -isnot [string]) { continue }
        $name = $each.Trim().TrimEnd('.').ToLowerInvariant()
        if ($name -and $seen.Add($name)) { $name }
    }
    @($names)
}

function Save-DhcpServerChoice {
    # Returns whether it was saved.
    param([string[]]$Added = @())
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $names = @(foreach ($each in $Added) { $name = "$each".Trim().TrimEnd('.').ToLowerInvariant(); if ($name -and $seen.Add($name)) { $name } })
    Save-JsonSetting $script:SettingsPath ([ordered]@{ DhcpAdded = $names }) -Merge -PassThru
}

function Test-DhcpSmallSite([object[]]$Servers = @()) {
    # One or two servers: they're all read, with nothing to add. Two may be a failover pair, which only reading them can
    # tell.
    @($Servers).Count -le 2
}

function Resolve-DhcpAdded {
    # Lower case: those added, and on a small site every one.
    param([object[]]$Servers = @(), [string[]]$Added = @())
    $names = [System.Collections.Generic.List[string]]::new()
    $all = if (Test-DhcpSmallSite $Servers) { @($Servers | ForEach-Object { $_.Name }) } else { @() }
    foreach ($each in @($all) + @($Added)) {
        $name = "$each".Trim().TrimEnd('.').ToLowerInvariant()
        if ($name -and -not $names.Contains($name)) { $names.Add($name) }
    }
    @($names)
}

function Test-DhcpAdded([string]$ServerName, [string[]]$Added = @()) {
    # $Added: Resolve-DhcpAdded's names.
    $name = "$ServerName".Trim().TrimEnd('.')
    [bool]($Added | Where-Object { "$_".Trim().TrimEnd('.') -eq $name })
}

function Get-DhcpAddedServer {
    param([object[]]$Servers = @(), [string[]]$Added = @())
    # A set, not Test-DhcpAdded for each server: it goes over every name added.
    $names = [System.Collections.Generic.HashSet[string]]::new([string[]]@(Resolve-DhcpAdded $Servers $Added), [System.StringComparer]::OrdinalIgnoreCase)
    @(foreach ($server in $Servers) { if ($names.Contains("$($server.Name)".Trim().TrimEnd('.'))) { $server } })
}

function Read-DhcpComputer {
    # On a search runspace. $Name: the row's LookupName. Asked of the domain its DNS suffix says when that's one of
    # $Domains, the forest's; else of $DefaultDomain, and a name whose suffix isn't a domain of the forest then counts
    # only if the computer's DNS name is that very name. Looked up by its account (still the PC's name once the object
    # was renamed in ADUC, which changes only its CN), else by its CN. An account is the host name cut to 15 characters,
    # which another computer's can share: it counts only if its DNS name starts with the whole host name. Computer: a
    # row of the Ordinateurs grid (New-ResultRow), or $null when AD has none of that name. A domain that doesn't answer
    # throws: the computer isn't absent. $SpecsPath: PCSpecs.ps1, whose Windows releases the row needs.
    param([string]$Name, [string[]]$Domains = @(), [string]$DefaultDomain = '', [datetime]$Today = [datetime]::Today, [string]$SpecsPath = '')
    $lookup = Get-DhcpLookupName $Name
    if (-not $lookup) { return @{ Computer = $null } }
    if ($SpecsPath -and -not (Get-Command Get-WindowsRelease -ErrorAction Ignore)) { . $SpecsPath }
    $label, $suffix = $lookup -split '\.', 2
    $known = $Domains | Where-Object { $suffix -and $_ -eq $suffix } | Select-Object -First 1
    $domain = if ($known) { $known } else { $DefaultDomain }
    # Its NetBIOS name and $.
    $account = $label.Substring(0, [Math]::Min(15, $label.Length)) + '$'
    $server = if ($domain) { @{ Server = $domain } } else { @{} }
    # $label is Get-DhcpLookupName's (letters, digits, - and _): no quote to escape.
    $filter = 'Name -eq ''{0}'' -or SamAccountName -eq ''{1}''' -f $label, $account
    $properties = 'Description', 'DistinguishedName', 'LastLogonDate', 'OperatingSystem', 'OperatingSystemVersion', 'DNSHostName'
    $computers = @(Get-ADComputer -Filter $filter -Properties $properties @server -ErrorAction Stop)
    $isHost = { param($Computer) ("$($Computer.DNSHostName)" -split '\.')[0] -eq $label }
    $computer = $computers | Where-Object { "$($_.SamAccountName)" -eq $account -and ($label.Length -le 15 -or (& $isHost $_)) } | Select-Object -First 1
    if (-not $computer) {
        $computer = $computers | Where-Object { "$($_.Name)" -eq $label } |
            Sort-Object @{ Expression = { -not (& $isHost $_) } }, { "$($_.DistinguishedName)" } | Select-Object -First 1
    }
    # A name whose domain isn't the forest's is that computer only if its DNS name says so.
    if ($computer -and $suffix -and -not $known -and "$($computer.DNSHostName)" -ne $lookup) { $computer = $null }
    @{ Computer = $(if ($computer) { New-ResultRow $computer $domain $Today @() @{} }) }
}

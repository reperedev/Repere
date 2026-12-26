# DHCP, only ever read: the one file that knows how it's reached. The DHCP tab (DhcpPage.ps1) and the Réseau (DHCP) card of
# a computer's Propriétés (ComputerDetails.ps1) ask it through the functions below; none of them holds a call of its own to
# the DHCP servers. No window here.
#
# The servers are read through the DhcpServer module (RSAT's DHCP Server tools), whose cmdlets call the DHCP WMI provider on
# this PC, which asks the server over RPC (not WinRM) when given -ComputerName: the servers authorized in AD
# (Get-DhcpServerList), then for each server its scopes, how full they are and its failover relationships (Read-DhcpServer),
# then a scope's leases and reservations (Read-DhcpScope) and what it excludes from its range (Read-DhcpExclusion), or the
# lease of one address (Find-DhcpLease). With the fake AD, FakeAD\FakeDhcp.psm1 stands in for the module, cmdlet for cmdlet.
#
# What asks a server runs on runspaces of its own (Start-BackgroundRead -Pool (Get-DhcpReadPool), given Get-DhcpReadFunction
# and Get-DhcpReadVariable): a server that doesn't answer holds its runspace until Windows gives up on it, which on the
# search runspaces would hold up the searches and the Propriétés reads. Up to eight, so that the servers are read side by
# side; one read at a time per server is for the page to see to. Each read says why it failed (Problem, in French, or ''),
# and never throws for a server's failure: only a read that ran out of time (Start-BackgroundRead -Timeout, Get-DhcpTimeout)
# has no answer, and Get-DhcpTimeoutReason says it.
#
# The rows the page shows (Get-DhcpServerList's servers, scope, lease and reservation rows, Merge-DhcpServerScope's groups)
# are plain objects with the properties plans\DHCP-PLAN.md §5 lists, made by the pure functions below, which the unit tests
# check. What was read stays in memory ($script:DhcpCache) until Tout actualiser clears it.
#
# Read-DhcpComputer is the only read that isn't DHCP's: it looks the computer of a lease up in AD, on the search runspaces.
# Dot-sourced by the main script, after Sccm.ps1.

# How long a read may wait for its server, in seconds, counted from when it starts on a runspace (Start-BackgroundRead's
# -Timeout; Get-DhcpTimeout gives it by kind). None of them is measured on a real server yet: tools\Test-DhcpRead.ps1 does.
# The list of servers (Get-DhcpServerInDC) is read from AD's configuration partition like any other AD read: the reads' own
# 30 seconds, which leave room for a domain controller found down and the one asked in its place.
$script:DhcpListSeconds = 30
# A server's scopes, their statistics and its failover: three calls, each an RPC connection of its own. A server that answers
# gives each in a second or two; one that's down makes Windows give up on the connection after about 21 seconds (TCP's
# retries) and the read stops at the first call. 60 seconds leave room for a server with hundreds of scopes, and for the
# one that takes its time to answer the first call, without waiting minutes for a server that doesn't.
$script:DhcpServerSeconds = 60
# A scope's leases, all of them (-AllLeases), and its reservations: what it takes grows with the scope, which can hold tens
# of thousands of addresses, so twice a server's. A scope that takes longer than this is said as such, never shown cut.
$script:DhcpScopeSeconds = 120
# The lease of one address: one call, as the reads' own 30 seconds.
$script:DhcpFindSeconds = 30
# The runspaces the DHCP reads share, at most (Get-DhcpReadPool): one per server read at the same time, opened as reads
# need them. A server that's down holds its own for about 21 seconds: with four, the servers a site usually has (two
# failover pairs), four that are down held up all the others. More load no server: each has one read at a time.
$script:DhcpReadRunspaces = 8

# What's been read, by server (its name, lower case): Server is the server read, Scopes the scope reads by ScopeId and
# Exclusions the scopes' exclusion reads by ScopeId. Failed reads are kept too, so a scope that can't be read isn't asked
# for again and again; Tout actualiser clears them.
$script:DhcpCache = @{}
# The servers authorized in AD, as Get-DhcpServerList gave them (its result object, Problem included): read once, by
# whichever of the DHCP tab and Propriétés' Réseau card asks first, and kept for the other. Tout actualiser reads it again.
$script:DhcpServerList = $null
# The servers that failed to give the Réseau card a lease (Find-DhcpLease's Problem), by name (lower case): Problem and At,
# when. A server that failed isn't asked again by the next Propriétés before DhcpRetrySeconds (Get-DhcpRecentFailure):
# one that doesn't answer makes each card wait for Windows to give up on it, about 21 seconds. Tout actualiser clears them.
$script:DhcpFindFailure = @{}
# How many times Tout actualiser cleared every cache (Clear-DhcpCache without a server): a card read that started before a
# clear doesn't write what it learned back into the new caches (Get-ComputerDhcpCacheMark).
$script:DhcpCacheGeneration = 0
# How long a failure is taken as the answer before it's asked again, in seconds: a server's for the card, and the list of
# servers' (Test-DhcpListRetry), so that a domain controller or a server that didn't answer once doesn't leave the card
# without it for the rest of the session.
$script:DhcpRetrySeconds = 300
# Whether the DhcpServer module was found: a positive answer is kept (Get-Module -ListAvailable looks through every module
# folder), a negative one is looked for again, as RSAT may be installed while Repère is open, but at most once a minute
# (DhcpModuleCheckedAt: when it last looked): every Propriétés of a computer asks, on the window's thread, and on a PC
# without the DHCP tools, most of them, each look would be a scan of every module folder.
$script:DhcpModuleFound = $false
$script:DhcpModuleCheckedAt = [datetime]::MinValue
$script:DhcpModuleRecheckSeconds = 60
# The runspaces' pool, made by the first read that needs it (Get-DhcpReadPool).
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
    # The time limit of a read, in seconds, for Start-BackgroundRead's -Timeout: Kind is List (Get-DhcpServerList), Server
    # (Read-DhcpServer), Scope (Read-DhcpScope) or Find (Find-DhcpLease).
    param([Parameter(Mandatory)] [ValidateSet('List', 'Server', 'Scope', 'Find')] [string]$Kind)
    switch ($Kind) {
        'List' { $script:DhcpListSeconds }
        'Server' { $script:DhcpServerSeconds }
        'Scope' { $script:DhcpScopeSeconds }
        'Find' { $script:DhcpFindSeconds }
    }
}

function Get-DhcpTimeoutReason([int]$Seconds) {
    # Why a read that ran out of time (Start-BackgroundRead's OnDone is told $TimedOut) had no answer, as a Problem says it.
    (Tr 'pas de réponse en {0} secondes') -f $Seconds
}

function Get-DhcpFakeModule {
    # The fake DhcpServer module's path when the fake AD is in use (the main script's $fakeADModule is then set), '' on a
    # domain.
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
        $versions = try { [System.IO.Directory]::GetDirectories($module) } catch { Write-Verbose "Dossier de module illisible : $_" }
        foreach ($version in $versions) {
            if (([System.IO.Path]::GetFileName($version) -as [version]) -and [System.IO.File]::Exists([System.IO.Path]::Combine($version, 'DhcpServer.psd1'))) { return $true }
        }
    }
    $false
}

function Get-DhcpModuleProblem {
    param([datetime]$Now = [datetime]::Now)
    # Why DHCP can't be read here, in words, or '' when it can: the DhcpServer module isn't installed (RSAT's DHCP Server
    # tools), or with the fake AD its module is missing, or REPERE_FAKEAD_DHCP_NOMODULE says to behave as if it were. Asked
    # on the window's thread before any read starts, so that the tab says it without waiting for a runspace to fail. A
    # module not found is looked for again after a minute, not at each call. $Now: the time, for the tests.
    $text = Tr 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
    $fake = Get-DhcpFakeModule
    if ($fake) {
        if ($env:REPERE_FAKEAD_DHCP_NOMODULE -or -not (Test-Path -LiteralPath $fake)) { return $text }
        return ''
    }
    if (-not $script:DhcpModuleFound -and ($Now - $script:DhcpModuleCheckedAt).TotalSeconds -ge $script:DhcpModuleRecheckSeconds) {
        # Its file first, the quick way; PowerShell's own search has the last word when it isn't there. -SkipEditionCheck:
        # PowerShell 7 hides a module under System32\WindowsPowerShell whose manifest doesn't list Core, which Import-Module
        # by name still loads (through the compatibility session), as DhcpServer is.
        $script:DhcpModuleFound = (Test-DhcpModuleFile) -or [bool](Get-Module -ListAvailable -SkipEditionCheck -Name DhcpServer -ErrorAction Ignore)
        $script:DhcpModuleCheckedAt = $Now
    }
    if ($script:DhcpModuleFound) { '' } else { $text }
}

function Reset-DhcpModuleCheck {
    # Forgets when the module was last looked for, so that the next Get-DhcpModuleProblem looks at once: Tout actualiser on the
    # DHCP tab, for whoever just installed the DHCP tools (a script variable is set in the one file that owns it).
    $script:DhcpModuleCheckedAt = [datetime]::MinValue
}

function Get-DhcpReadPool {
    # The runspaces the DHCP reads run on (Start-BackgroundRead -Pool), opened at the first: one can wait most of a minute
    # for a server, and on the search runspaces it would hold one that searches and Propriétés reads wait for. Up to eight
    # (DhcpReadRunspaces), the servers being read side by side. With no module and no AD module, which no DHCP read uses
    # (the AD match runs on the search runspaces) and which would take its time to load first: the DhcpServer module is
    # loaded by each read (Import-DhcpModule), not here, so that a module that's installed but won't load is a read's
    # problem, said in words, and not a pool that never opens, whose reads would all fail with a runspace error. (It loads
    # natively in each runspace, in about a second; only if that fails does a runspace start a powershell.exe of its own
    # for Windows PowerShell's compatibility session.) One that broke is disposed of for a new one.
    $pool = $script:DhcpReadPool
    if ($pool -and "$($pool.RunspacePoolStateInfo.State)" -notin 'Closing', 'Closed', 'Broken') { return $pool }
    if ($pool) { try { $pool.Dispose() } catch { Write-Verbose "Runspaces de DHCP : $_" } }
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $script:DhcpReadPool = [runspacefactory]::CreateRunspacePool(1, $script:DhcpReadRunspaces, $state, $Host)
    $null = $script:DhcpReadPool.BeginOpen($null, $null)
    $script:DhcpReadPool
}

function Stop-DhcpBackgroundRead([switch]$Tab) {
    # When Repère closes: the DHCP reads still under way, the tab's and the Réseau cards' (on their two pools), stopped
    # without waiting. A call to a server that hangs would otherwise keep a hidden pwsh alive until it returns (45 s with
    # a DHCP service held on a domain controller; stopped, it ends in about 0.1 s). Only these: they read and change
    # nothing, whereas another background job may be a change in AD, which ends as it began. No OnDone runs once the
    # window has closed. One still waiting for its runspaces is marked, and never starts. -Tab: the tab's alone, for Tout
    # actualiser, which drops their answers; each OnDone then runs once its read has stopped, or ended if it can't be.
    $pools = @(foreach ($name in @('DhcpReadPool') + @(if (-not $Tab) { 'ComputerDhcpReadPool' })) { Get-Variable -Name $name -Scope Script -ValueOnly -ErrorAction Ignore })
    foreach ($read in @($script:BackgroundReadList)) {
        if (-not @($pools | Where-Object { $_ -and [object]::ReferenceEquals($_, $read.Pool) }).Count) { continue }
        if (-not $read.Handle) { $read.Stopped = $true; continue }
        if ($read.Handle.IsCompleted) { continue }
        try { $null = $read.Shell.BeginStop($null, $null) } catch { Write-Verbose "Lecture DHCP non arrêtée : $_" }
    }
}

function Import-DhcpModule {
    # Loads the DhcpServer module on this runspace (the fake one with the fake AD: DhcpModule, a variable the read is sent
    # with, is its path or « DhcpServer »), the first time a read asks: not when that very module is loaded already
    # (Get-Module by its name, « DhcpServer » or the file's, « FakeDhcp »), so it costs once per runspace. Not by looking
    # for its cmdlets with Get-Command, which loads any module that has them: with the fake AD, on a machine that has RSAT's
    # DHCP tools, that would load the real DhcpServer, and the reads would go to the servers of the demo for real.
    # Get-Module without -ListAvailable never loads one. -Global: a module imported from a function is gone when the
    # function returns.
    # The real module is imported with -SkipEditionCheck first: its manifest declares no edition, so PowerShell 7 would
    # load it through the Windows PowerShell compatibility session: a powershell.exe for each runspace (about 160 MB and
    # a few seconds more), errors that reach Repère as copies Get-ErrorKind can't read, and big answers 15 times slower.
    # Natively (checked on a domain controller under PowerShell 7.7.1) it loads in about a second, every cmdlet works and
    # an error keeps its CimException and its code. If that import fails for any other reason than the module not being
    # there, the import by name (the compatibility session) is tried, as it was before. The fake module (with the fake
    # AD) is a file and is imported as it is.
    # A module that isn't there fails as Import-Module says it (Modules_ModuleNotFound), which Get-DhcpFailureReason
    # words; any other failure (a module that's installed but won't load) is given a mark (Data) for it to say « le
    # module ne se charge pas ». Called by each read inside its try, before its first cmdlet.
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
    # The functions a read needs on its runspace, as Start-BackgroundRead's -Functions: the reads themselves (the command
    # given is shipped with them) and what they call.
    'Get-DhcpServerList', 'Import-DhcpModule', 'ConvertTo-DhcpServer', 'Test-DhcpDnsName', 'ConvertTo-DhcpNoFqdnEntry', 'Read-DhcpServer', 'Read-DhcpScope', 'Find-DhcpLease', 'New-DhcpServerRead', 'New-DhcpScopeRead',
    'Read-DhcpExclusion', 'Read-DhcpOption', 'ConvertTo-DhcpAddressNumber',
    'ConvertTo-DhcpScopeRow', 'ConvertTo-DhcpScopeFigure', 'Get-DhcpStatisticValue', 'ConvertTo-DhcpLeaseRow', 'ConvertTo-DhcpReservationRow', 'Format-DhcpDuration', 'Format-DhcpExpiry', 'Format-DhcpMac',
    'ConvertTo-DhcpMacKey', 'ConvertTo-DhcpAddressKey', 'Get-DhcpStateText', 'Get-DhcpShortName', 'Get-DhcpLookupName', 'ConvertTo-DhcpShownName', 'Get-DhcpFailureReason',
    'Get-DhcpFirstSentence', 'Get-DhcpModuleFailure', 'Test-DhcpNotFound', 'Get-DhcpErrorCode', 'Get-ErrorKind', 'Get-DhcpRowText', 'Join-DhcpRowText', 'Limit-DhcpText',
    'ConvertTo-DhcpLeaseRowList', 'ConvertTo-DhcpReservationRowList', 'ConvertTo-DhcpTextCase', 'Get-DhcpHostDomain'
}

function Get-DhcpReadVariable {
    # And its variables, as Start-BackgroundRead's -Variables: the module Import-DhcpModule loads (the fake one's path with
    # the fake AD), the forest's domains, which Get-DhcpHostDomain needs on the runspace, and the class of the leases' rows.
    $fake = Get-DhcpFakeModule
    # Get-Variable writes the list as one object: taken first, then each name.
    $forest = Get-Variable -Name domainList -Scope Script -ValueOnly -ErrorAction Ignore
    $domains = @($forest | Where-Object { $_ } | ForEach-Object { "$_" })
    @{ DhcpModule = $(if ($fake) { $fake } else { 'DhcpServer' }); DhcpForestDomains = [string[]]$domains; DhcpLeaseRowType = $script:DhcpLeaseRowType }
}

function Get-DhcpFailureReason {
    # Why a DHCP server couldn't be read, in words, from the error of a call: not a sentence (the line that shows it, « dhcp-03
    # : … », adds its own period, as SCCM's reasons are). By the error's codes and type (Get-ErrorKind), whatever Windows'
    # language, never by its text, except for any other error, which keeps its first sentence. The module not found: the
    # command isn't there. Access denied is the DHCP server's (the account isn't in Utilisateurs DHCP). The DhcpServer
    # cmdlets reach a server over RPC, never WinRM: the RPC error (1722) is the server not answering at all, and 1753 (seen
    # on a domain controller) is its DHCP Server service stopped. WrongPrincipal is a stale DNS record, as Caractéristiques
    # says it.
    # Get-ErrorKind finds no kind in an error that came through Windows PowerShell's compatibility session (a copy of the
    # CIM error, with only its id: « WIN32 5,Get-DhcpServerv4Scope »): the codes Get-DhcpErrorCode finds say it then.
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
    # Any other: its first sentence, without its period, and the code when it has one (a Win32 or DHCP server's own: 1 to
    # 65535), so that the server's words read as what it said and not as Repère's. An error written by the cmdlet stops the
    # script (ErrorActionPreference), and comes wrapped in PowerShell's « La commande en cours d'exécution s'est arrêtée,
    # car… : ». The text is the server's: Get-DhcpFirstSentence neutralizes it and cuts it short.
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
    # The first sentence of a message, without its period: what a reason says of an error that has no words of its own.
    # It's what a server or a module wrote: its control and format characters are neutralized (ConvertTo-DhcpShownName)
    # and it's cut at 150 characters, so that a hostile or broken server can't show a link, a text read backwards or a page
    # as if Repère said it.
    $first = @("$Text" -split '\r?\n')[0].Trim()
    if ($first -match '^(.+?)[.!?](?:\s|$)') { $first = $Matches[1] }
    ConvertTo-DhcpShownName $first.TrimEnd('.') 150
}

function Get-DhcpModuleFailure($Failure) {
    # Whether a failure is about the module: 'Missing' when it isn't there (the command isn't found, or Import-Module found
    # no such module, told by its error's id, Modules_ModuleNotFound, and not by its text, in Windows' language), 'Load' when
    # it is there and won't load (Import-DhcpModule's mark on the error), '' for any other failure. An error that
    # Import-Module raised under -ErrorAction Stop may come wrapped, with its record inside.
    $exception = if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure.Exception } else { $Failure }
    if ($exception -is [System.Management.Automation.ActionPreferenceStopException] -and $exception.ErrorRecord) { $Failure = $exception.ErrorRecord; $exception = $Failure.Exception }
    $record = if ($Failure -is [System.Management.Automation.ErrorRecord]) { $Failure } elseif ($exception -is [System.Management.Automation.IContainsErrorRecord]) { $exception.ErrorRecord }
    if ($exception -is [System.Management.Automation.CommandNotFoundException] -or $exception -is [System.IO.FileNotFoundException] -or ($record -and "$($record.FullyQualifiedErrorId)" -like 'Modules_ModuleNotFound*')) { return 'Missing' }
    if ($exception.Data.Contains('DhcpModuleLoad')) { return 'Load' }
    ''
}

function Get-DhcpErrorCode($Failure) {
    # The codes a failure holds, each once, a Win32 code where it is one (an HRESULT of FACILITY_WIN32: 0x80070490 is
    # 1168): what Test-DhcpNotFound tells the DHCP server's own answers by. Looked for where Get-ErrorKind looks: the
    # ErrorRecord's id (a hex code, 0x80070490, or a decimal one the DhcpServer cmdlets and Windows write as « DHCP 20013,… »,
    # « WIN32 1168,… » or « Windows System Error 1168,… »), the exceptions inside it (InnerException, an
    # AggregateException's InnerExceptions, a remoting error's SerializedRemoteException), their HResult, their ErrorCode or
    # NativeErrorCode when it's a number (an enum's, a CimException's, isn't a Win32 code), a CIM error's error_Code and
    # MessageId. Self-contained, for the runspaces' -Functions.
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
    # Whether a failed call only says there's nothing to find, by the codes of that call and no others: the DhcpServer
    # cmdlets give those as errors from the DHCP server itself, worded in Windows' language, so they're told by their code.
    # - Lease (the default): no lease at an address: ERROR_DHCP_INVALID_DHCP_CLIENT (20016, what a free, excluded or
    #   out-of-scope address gives on a Windows Server 2022), ERROR_NOT_FOUND (1168, 0x80070490), and ERROR_DHCP_JET_ERROR
    #   (20013). Microsoft documents 20013 as « an error occurred while accessing the DHCP JET database » (the server's
    #   event log says which); it's kept as « no lease » for a lookup of one address, which an older server may end in when
    #   its database has no record of it (not seen on a server yet: a Windows Server 2022 gives 20016). The cost: a database
    #   that fails on that one lookup reads as no lease there (Find-DhcpLease); the tab's reads of a scope (Read-DhcpScope)
    #   don't ask this, and still say it failed.
    # - Failover: a server with none gives nothing (Windows Server 2022), not an error; an older one may say its failover
    #   isn't there (ERROR_DHCP_FO_RELATIONSHIP_DOES_NOT_EXIST, 20115, or 20114 in MS-DHCPM), end the list (ERROR_NO_MORE_ITEMS,
    #   259), or not know the call at all (a Windows Server 2008: RPC_S_UNKNOWN_IF, 1717, or RPC_S_PROCNUM_OUT_OF_RANGE,
    #   1745). Those last four are from Microsoft's documentation and not seen on a server yet.
    # - Exclusion: a scope that excludes nothing gives nothing (Windows Server 2022), not an error; an older server may say
    #   1168 or 259, neither seen on one yet. Not the code of a scope that isn't there (20005), nor the lease's: a database
    #   that fails (20013), read as « excludes nothing », would have its excluded addresses pass for free ones.
    # - Option: a scope or a server with no option set is expected to give nothing; ERROR_DHCP_OPTION_NOT_PRESENT (20010), 1168
    #   and 259 are read as none too. From Microsoft's documentation, not seen on a server yet.
    # Anything else is a failure, said as one: a code Repère knows (access denied, a server that doesn't answer, its service
    # stopped…), another DHCP server error (20121 and 20122 to 20124, the database…), a missing module, a read that was
    # stopped, and an error it doesn't know (a connection lost, a Kerberos refusal…), which isn't taken for a server that
    # has nothing: the card would say « no lease » for a server that failed. tools\Test-DhcpRead.ps1 shows the code a server
    # gives, and how it's read.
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
    # A MAC address, or part of one, as it's compared: lower case, without its separators (- : . and spaces). « 00-15-5D-0A »
    # and « 0015.5d0a » are both « 00155d0a ».
    ("$Text" -replace '[\s:.\-]', '').ToLowerInvariant()
}

function Format-DhcpMac([string]$ClientId) {
    # A client's ID as the grid shows a MAC address: « 00-15-5D-0A-12-01 », upper case, pairs of digits joined by dashes
    # whatever the separators it came with. An ID that isn't hex digits in pairs (a text) is kept as it is, upper case, and
    # as a name is (ConvertTo-DhcpShownName): it's what a client sent.
    $key = ConvertTo-DhcpMacKey $ClientId
    if ($key.Length -ge 2 -and $key -match '^(?:[0-9a-f]{2})+$') { return ([regex]::Matches($key.ToUpperInvariant(), '..').Value) -join '-' }
    ConvertTo-DhcpShownName "$ClientId".Trim().ToUpperInvariant()
}

function ConvertTo-DhcpAddressKey([string]$Address) {
    # An IPv4 address as a text that sorts in address order (010.000.001.000), the address itself for anything else.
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
    # A server's name as the page says it: its first label, upper case (« DHCP-01 »); an address as it is.
    if ($Name -match '^\d{1,3}(?:\.\d{1,3}){3}$') { return $Name }
    ("$Name" -split '\.')[0].ToUpperInvariant()
}

function Get-DhcpDistinctName {
    # A server's name as Repère says it: its first label (Get-DhcpShortName, « DHCP-01 »), or, when another server of
    # $Servers (AD's list: Get-DhcpServerList's, checked or not, so that ticking a box doesn't change what a server is
    # called) has the same first label in another domain (dhcp-01.demo.local and dhcp-01.nord.demo.local), its whole name,
    # which is all that tells them apart. The page's rail and lines, the groups' failures and the Réseau card say it so.
    # The list is gone over once, not for each server named: 300 servers named among 300 held the window 0.7 s.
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
    # The name of a lease or a reservation as AD is asked for it, or '' when there's none to ask for: a computer name (letters,
    # digits, - and _, as a computer's name has) with or without the domain it's in. Anything else (no name, a name with a
    # space) isn't looked up, which also keeps the query's text safe from what DHCP clients send. BAD_ADDRESS, the host name
    # the server gives a declined address, is of that form: ConvertTo-DhcpLeaseRow leaves it out by itself. The patterns end
    # with \z, not $, which also matches before a final line break (the name is trimmed first, so none is left to match).
    $text = "$Name".Trim().TrimEnd('.')
    if ($text -match '^[\p{L}\p{N}_-]{1,63}(?:\.[\p{L}\p{N}_.-]+)?\z') { $text } else { '' }
}

function Limit-DhcpText([string]$Text, [int]$Max = 255) {
    # A text cut to $Max characters at most, with « … » as its last when it was longer (never in the middle of a surrogate
    # pair): what a server sent has no size of its own, and a name or an error of a million characters would be held by
    # each row and shown in a line.
    if ($Text.Length -le $Max) { return $Text }
    $cut = [Math]::Max(0, $Max - 1)
    if ($cut -gt 0 -and [char]::IsHighSurrogate($Text[$cut - 1])) { $cut-- }
    $Text.Substring(0, $cut) + [string][char]0x2026
}

function ConvertTo-DhcpShownName([string]$Text, [int]$Max = 255) {
    # A name as DHCP has it, as Repère shows it: a lease's host name is the one the device gave itself, any device on the
    # network, and a scope's name or description, a reservation's, an error's words are set by whoever runs the server.
    # Their control and format characters (a line break, a zero-width space, a right-to-left mark that shows the rest
    # backwards…) are each shown as �, so that a name can't pass for another one in the grid or on the card, and isn't
    # looked up in AD as the name it looks like (Get-DhcpLookupName takes letters, digits, - and _ only). A text longer than
    # $Max (255, the longest a DHCP client's name can be) is cut (Limit-DhcpText).
    $shown = "$Text" -replace '[\p{Cc}\p{Cf}]', [string][char]0xFFFD
    if ($shown.Length -gt $Max) { Limit-DhcpText $shown $Max } else { $shown }
}

function Get-DhcpStateText([string]$State) {
    # What the grid says of an address state (plans\DHCP-PLAN.md §2). InactiveReservation is not a lease: it shows only under
    # Réservations, as « Libre ». A state this version doesn't know is said as the server gives it, as a name is shown.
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
    # What a scope's subtitle says of its failover relationship, in the state the server asked gives it (from its own point
    # of view): nothing when it's Normal, or not said; words for the states that call for someone to look; any other, which
    # passes by itself or that this version doesn't know, as the server gives it, shown as a name is.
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
    # When a lease expires, the way the grid says it: « dans 14 h », « dans 6 jours », « il y a 3 mois », and « jamais » for
    # none (a reservation's lease has no end). A day or more apart is counted in calendar days, as Format-Age says the last
    # logons (ComputerPage.ps1: hier, il y a 3 jours…, il y a 1 an), whose words it uses; less, in hours and minutes. « mois »
    # is the same for one or more in French, not in English, so one has its own text.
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
    # How long ago something was read, as the page says it after « lu » : « à l'instant » under a minute, and for a time to
    # come (a clock set back since), else as an expiry past is said (Format-DhcpExpiry): « il y a 5 min », « hier ».
    if (($Now - $At).TotalSeconds -lt 60) { return Tr 'à l''instant' }
    Format-DhcpExpiry $At $Now
}

function Update-DhcpExpiry([object[]]$Rows, [datetime]$Now = [datetime]::Now) {
    # The leases' rows as of $Now: what the Expire column says (ExpiresText) and whether it's past (Late), worked out again
    # for those that changed, which are given back. A lease's State stays as it was read: only a read changes it.
    # Format-DhcpExpiry is called once per minute apart (under an hour), per hour (under a day) or per calendar day (over),
    # which is all its text depends on: 65,000 rows in 0.1 s, not 0.9.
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
    # A scope's lease duration: in the largest unit that holds it whole (« 8 jours », « 4 heures », « 90 minutes »). A scope
    # whose leases never end has the largest duration the server holds (the DHCP server's is 0xFFFFFFFF seconds, about 136
    # years; not read from a real server yet), or a time span's maximum: any duration of ten years or more is « illimitée ».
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
    # The servers Get-DhcpServerInDC lists, as the page takes them: Name (the DNS name, lower case), Short (« DHCP-01 »),
    # Address (the first one) and Addresses (all of them, in the order found); each server once (AD registers one that has
    # several addresses once for each, so that a failover partner given by any of them is known), in name order. Only an
    # entry named by a DNS name is a server: dotted labels of letters, digits, - and _ (63 characters at most each, 255 in
    # all) that aren't an IP address. Whoever can write AD's list of authorized servers (netsh dhcp add server takes any
    # text) could otherwise have an address or a single label read with the technician's credentials (NTLM to whoever holds
    # the address; a single label goes through LLMNR and NetBIOS name resolution).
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
    # Whether an entry of AD's list of authorized servers is named by a DNS name (ConvertTo-DhcpServer says why only those are
    # servers): dotted labels of letters, digits, - and _, 63 characters at most each, 255 in all, that aren't an IP address.
    $ip = $null
    $Name.Length -le 255 -and $Name -match '^[\p{L}\p{N}_-]{1,63}(?:\.[\p{L}\p{N}_-]{1,63})+\z' -and -not [System.Net.IPAddress]::TryParse($Name, [ref]$ip)
}

function ConvertTo-DhcpNoFqdnEntry {
    # The entries of Get-DhcpServerInDC's list that ConvertTo-DhcpServer leaves out, as the rail shows them: an IP address, a
    # single label (« DHCPOLD »: netsh dhcp add server and Add-DhcpServerInDC both take one) or anything else that isn't a
    # DNS name. Never asked: the rail only says they're there, so that a server missing from the page has its reason. Name
    # (as AD has it, made safe to show, or its address when it has none) and Addresses, each once by name, in name order;
    # one is shown even when a server listed by its DNS name has the same address.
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
    # The DHCP servers authorized in AD (Get-DhcpServerInDC), read once per session: Servers (ConvertTo-DhcpServer's), NoFqdn
    # (the entries that aren't named by a DNS name: ConvertTo-DhcpNoFqdnEntry's, never asked), Problem ('' or why they
    # couldn't be read) and ReadAt. On a DHCP runspace.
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
    # A server read as Read-DhcpServer gives it: nothing read yet, and why if it's a failure. The page makes one too for a
    # read that ran out of time (Get-DhcpTimeoutReason).
    [pscustomobject]@{ Server = $Server; Scopes = @(); Failover = @(); Problem = $Problem; ReadAt = [datetime]::Now }
}

function New-DhcpScopeRead([string]$Server, [string]$ScopeId, [string]$Problem = '') {
    # A scope read as Read-DhcpScope gives it: nothing read yet, and why if it's a failure. Figures stays $null unless the
    # read was asked for them.
    [pscustomobject]@{ Server = $Server; ScopeId = $ScopeId; Leases = @(); Reservations = @(); Figures = $null; Problem = $Problem; ReadAt = [datetime]::Now }
}

function Get-DhcpStatisticValue($Statistics, [string]$Name, [string]$BaseName) {
    # One figure of a scope's statistics, $null when it has none. The CIM object's own properties are AddressesFree,
    # AddressesInUse, ReservedAddress and PendingOffers; Free, InUse, Reserved and Pending are the names the module's types
    # file adds, which are read when they're there and the CIM ones when they aren't (the module may not load its types in
    # every PowerShell). Through PSObject.Properties, which says there's none where strict mode would fail.
    foreach ($each in $Name, $BaseName) {
        $property = $Statistics.PSObject.Properties[$each]
        if ($property -and $null -ne $property.Value) { return $property.Value }
    }
}

function ConvertTo-DhcpScopeFigure($Statistics) {
    # How full a scope is, from its statistics (Get-DhcpServerv4ScopeStatistics, $null for one the server gave none: nothing
    # used, nothing free): InUse, Free, Reserved and Percent, as the scope's row has them. InUse is the server's
    # AddressesInUse, which already counts every reservation (in use or not) with the Active, Declined and Expired leases,
    # and Free its AddressesFree (the range less the exclusions and less InUse). Percent is the server's own figure
    # (PercentageInUse: InUse / (InUse + Free), reservations counted in InUse), rounded; worked out the same way when the
    # server gave none.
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
    # A scope as the page lists it: the scope Get-DhcpServerv4Scope gives and its figures, from its statistics
    # (ConvertTo-DhcpScopeFigure), on $Server, with the server it's in failover with ($Partner, '' when it isn't). A scope
    # without a name is called by its ScopeId. Its name and description are set by whoever runs the server: neutralized and
    # cut as a host name is (ConvertTo-DhcpShownName).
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
    # The DNS domain a server's name is in (« nord.demo.local » for dhcp-nord.nord.demo.local), '' for a name that has none
    # or is an address: the domain a lease's bare name is looked up in first (the device registers there, not necessarily in
    # this PC's domain), as the rows' LookupName says it. Only when it's a domain of the forest (DhcpForestDomains on a
    # read's runspace, domainList on the window's): a server whose DNS name is outside AD's domains (dhcp01.srv.example.com)
    # says nothing of where its clients' accounts are, and Read-DhcpComputer would take ORD-04.srv.example.com as a name
    # that only a computer of that very DNS name matches. Its bare names stay bare: this PC's domain, by account.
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
    # One lease as the grid lists it: ConvertTo-DhcpLeaseRowList' row, for one lease (the card's).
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
    # Leases as the grid lists them, from what Get-DhcpServerv4Lease gives, on $Server, in the scope called $ScopeName: a row
    # each, in the order given. Name is the host name's first label in upper case, as the Ordinateurs grid says computers; ''
    # without a host name. AddressKey is what the Adresse IP column sorts by (SortMemberPath), so that 10.0.1.9
    # comes before 10.0.1.10. The expiry's text is as of $Now, the time of the read (Update-DhcpExpiry brings it up to date
    # while the page shows it); an expiry before 1980 or after the year 9000 (what a server may give for none) is none.
    # The last four properties are what the grid needs of a row and are made
    # here, on the read's runspace, so that the window's thread doesn't do it for each row of a big scope: Late (expired as
    # of $Now) and Never (no expiry) are what the Expire column's colors read (a date can't be compared in XAML),
    # LookupName is the name Ouvrir l'ordinateur asks AD for (Read-DhcpComputer) and Text what the filters look in
    # (Get-DhcpRowText). LookupName is '' when there's none to look up, which a declined address has none of either: the
    # server shows BAD_ADDRESS as its host name, which isn't a computer. A name without a domain is asked for in the domain
    # of the server that gave the lease when it's one of the forest's (Get-DhcpHostDomain): in a forest of several, a bare
    # ORD-05 is not demo.local's whatever DHCP server says it.
    # What a server gives (names, descriptions, a client ID that isn't hex, a state this version doesn't know) is
    # neutralized and cut as ConvertTo-DhcpShownName does.
    # What the helpers do is written in it (Format-DhcpMac, ConvertTo-DhcpMacKey, ConvertTo-DhcpAddressKey,
    # Get-DhcpLookupName, Get-DhcpRowText, which it works as: tools and tests pin each to its own function), and a column at a
    # time, with operators: PowerShell 7.3 and later make each .NET method called cost 1 to 4 µs or more, whatever it does,
    # and -replace on a whole column is one operation. 65,000 leases take 2.7 s, not 8.6 with some 25 methods called for
    # each: call none in the loops over all the leases, but for the rare one that isn't as expected. And a row's Text is made
    # from these values, never by reading the row's PSObject.Properties, which gives each row a member table of its own (3.7 KB).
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
    # What the filter box and the column filters look in for a row, from the values it has: its name, host name and address,
    # its MAC as shown and without separators, its state and description, those that aren't empty, in lower case, a space
    # between (the grids' filters read a row's Text).
    $parts = foreach ($part in $SearchText, $MAC, $MacKey, $StateText, $Description) { if ($part) { $part } }
    ($parts -join ' ').ToLowerInvariant()
}

function Get-DhcpRowText([object]$Row) {
    # A row's Text (Join-DhcpRowText), from the row it was made for: read from its properties as they are, which never
    # builds the row a member table (what reading $Row.PSObject.Properties does, 3.7 KB a row: 400 MB on a big site). A
    # hand-made row that lacks one of them is read through PSObject.Properties, which says there's none.
    try { return Join-DhcpRowText "$($Row.SearchText)" "$($Row.MAC)" "$($Row.MacKey)" "$($Row.StateText)" "$($Row.Description)" }
    catch { Write-Verbose "Row without its text properties: $_" }
    $values = foreach ($name in 'SearchText', 'MAC', 'MacKey', 'StateText', 'Description') {
        $property = $Row.PSObject.Properties[$name]
        if ($property -and $property.Value) { "$($property.Value)" } else { '' }
    }
    Join-DhcpRowText @values
}

function Get-DhcpRowName($Row) {
    # The name the computer of a lease or reservation row is looked up in AD by (Ouvrir l'ordinateur): a lease's host name
    # (what the computer says it's called), a reservation's name. '' when it has none to look up (Get-DhcpLookupName). The
    # row builders already worked it out (LookupName); a row without that property (a hand-made one) is worked out.
    try { $known = $Row.LookupName; if ($null -ne $known) { return "$known" } }
    catch { Write-Verbose "Row without a LookupName: $_" }
    Get-DhcpLookupName $(if ($Row.PSObject.Properties['HostName']) { $Row.HostName } else { $Row.Name })
}

function Test-DhcpInScope($Scope, [string]$Address) {
    # Whether an IPv4 address is in a scope's subnet (its ScopeId and Mask): which servers can have a lease for it.
    $ip = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$ip) -or $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    # A scope whose id or mask isn't an address (what a broken or hostile server could give) holds none: it's no error for
    # the DHCP tab's search or the card, which ask every scope of every server.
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
    # What the page lists, from the servers read ($Read: Read-DhcpServer's) and the servers authorized in AD ($Server:
    # Get-DhcpServerList's, to know a failover partner given by its address or its short name): one group for a server, or
    # for the servers that are in failover with each other, each with the scopes it has. A failover pair has the same scopes
    # on both: each is taken from one, the first by name that answered (Scope.Server, the one to read its leases from), with
    # its partner's name in Partner (a copy of the row, its partner as a server known by name, as the failover may give it
    # by address) so that the other is asked only if it fails. When one was read before their failover was set up, its row has
    # no partner: the other's, which has one, is the one kept. A server that failed says so (Problem) when it's alone or all
    # its partners failed, and in Failed (« DHCP-02 : accès refusé ») when another one answered. A partner that wasn't read
    # (unchecked, or not in AD) is still in the group's Servers and Label: the relationship is there. Sub is what the
    # group's line says under its Label: « basculement » for a pair, the server's domain otherwise, the problem for a group
    # that couldn't be read. Groups are in the order of their first server's name, scopes in address order.
    # $Kept: the groups of the last call, by Id, for a caller that keeps them. A group whose servers' reads are the very ones it
    # was made from is given again, the same object, so that what was worked out from it still holds.
    param([object[]]$Read = @(), [object[]]$Server = @(), [hashtable]$Kept)
    $names = [System.Collections.Generic.List[string]]::new()
    $reads = @{}
    foreach ($each in $Read) { $key = "$($each.Server)".ToLowerInvariant(); if ($key -and -not $reads.ContainsKey($key)) { $reads[$key] = $each; $names.Add($key) } }
    foreach ($each in $Server) { $key = "$($each.Name)".ToLowerInvariant(); if ($key -and -not $names.Contains($key)) { $names.Add($key) } }
    # A partner as the failover gives it (a DNS name, a short name or an address) is one of the servers known, or itself.
    $resolve = {
        param([string]$Partner)
        $given = $Partner.Trim().TrimEnd('.').ToLowerInvariant()
        foreach ($known in $names) { if ($known -eq $given) { return $known } }
        foreach ($each in $Server) {
            # Every address of a server (a hand-made input may have only Address).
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
                    # Listed from the partner that knows of the failover: its row says which two servers have the scope, so
                    # that each can be asked when the other fails.
                    $own = "$key|$($scope.ScopeId)"
                    if (-not $shared.Contains($own) -and $seen.Add($own)) { $scope }
                    continue
                }
                # A scope in failover is on each partner: the first one's is kept. Told apart by the pair's first server, as
                # the page's key is (Get-DhcpScopeKey), not by its address alone: in a chain of failovers (A-B, B-C, C-D),
                # A-B and C-D may each have a scope of the same address.
                $partner = $partners["$($scope.Partner)"]
                $first = if ([string]::Compare($partner, $key, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $partner } else { $key }
                if (-not $seen.Add("$first|$($scope.ScopeId)")) { continue }
                # A copy with its partner as a server's name that reads work with: the failover gave it as it is on the
                # server (an address, a short name), and the page asks it for the scope's leases when the first fails.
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
    # One server's scopes, their statistics and its failover, in one go (three calls): the scope rows (ConvertTo-DhcpScopeRow,
    # in address order, each with its failover partner's name), Failover (Name, Partner, ScopeIds, Mode, State of each
    # relationship, none for a server that has none) and Problem ('' or why: a part that fails fails the whole, as a
    # scope without its statistics would look empty). A server without failover answers with nothing (a Windows Server 2022
    # does), or, an older one, with an error that says so, which counts as none (Test-DhcpNotFound -For Failover): only
    # that error, any other fails the read. The rows are made inside the try too: a value that can't be read (a date that
    # isn't one, a mask that isn't an address) is the server's, and is said as « réponse illisible », not as the error's
    # text, which would hold it. On a DHCP runspace, with $Server its DNS name.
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
            # The partner is a name the server gives, which the page shows (the group's label) and may keep (an unchecked box).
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
    # One scope's leases (all of them, -AllLeases: expired ones too) and reservations: Leases and Reservations as rows, in the
    # order the server gives them, Problem ('' or why). An InactiveReservation entry isn't a lease, so it's no row of
    # Leases: it only shows, as « Libre », under its reservation; a reservation is « Utilisée » when its address has an
    # ActiveReservation lease. $ScopeName only goes into the rows (ScopeName). With $Figures, the scope's statistics are
    # asked too, as Figures (ConvertTo-DhcpScopeFigure): a scope read again on its own (F5) brings its figures up to date
    # without the server's other scopes. A [bool], not a switch, as Start-BackgroundRead gives arguments by position. The
    # rows are made inside the try, as Read-DhcpServer's are (« réponse illisible du serveur » for a value that can't be
    # read). On a DHCP runspace, with $Server its DNS name.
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
    # The lease of one address on one server (Propriétés' Réseau card, from the address the computer's DNS name gives, and
    # the DHCP tab, for an address searched): Lease is its row (ConvertTo-DhcpLeaseRow, whose ScopeName is empty) or $null
    # when the server has none, and Problem says why it couldn't be asked ('' otherwise). Asked of each server that can have
    # it (Test-DhcpInScope tells which, once the scopes are known); a failover partner has the same lease. A reservation
    # without a lease isn't a lease: the server's entry for it (InactiveReservation) is Reservation, $null otherwise, a row
    # as a scope's reservations have (ConvertTo-DhcpReservationRow), so that the tab says it the same whichever read told it.
    # The entry has no name of its own: the row's is its host name, '' when the server gives none. On a DHCP runspace.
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
    # A server's place in the cache: Server (its read), Scopes (its scope reads by ScopeId), Exclusions and Options (its
    # scopes' exclusion and option reads by ScopeId), made when asked for with -Create, $null without it when there's none.
    $key = $Server.ToLowerInvariant()
    if (-not $script:DhcpCache.ContainsKey($key)) {
        if (-not $Create) { return $null }
        $script:DhcpCache[$key] = @{ Server = $null; Scopes = @{}; Exclusions = @{}; Options = @{} }
    }
    $script:DhcpCache[$key]
}

function Set-DhcpServerCache($Read) {
    # Keeps a server read (Read-DhcpServer's, failed or not) for the page to come back to.
    (Get-DhcpCacheEntry $Read.Server -Create).Server = $Read
}

function Get-DhcpServerCache([string]$Server) {
    # A server's read as it was kept, or $null when it wasn't read.
    $entry = Get-DhcpCacheEntry $Server
    if ($entry) { $entry.Server }
}

function Set-DhcpScopeFigure([string]$Server, [string]$ScopeId, $Figures) {
    # A scope's new figures (ConvertTo-DhcpScopeFigure's) in its server's read as it was kept, which the rail is made from:
    # its row is replaced by a copy that has them. A copy, as the rows are shared with the groups already drawn, which must
    # still say what they were drawn from. Nothing for a server that isn't kept or whose read failed.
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
    # Keeps a scope read (Read-DhcpScope's, failed or not).
    (Get-DhcpCacheEntry $Read.Server -Create).Scopes[[string]$Read.ScopeId] = $Read
}

function Get-DhcpScopeCache([string]$Server, [string]$ScopeId) {
    # A scope's read as it was kept, or $null when it wasn't read.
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
    # The scopes of a server whose leases were read, in address order: what Tout actualiser reads again after the scopes.
    # -Unsorted: in any order, for a caller that makes a set of them (Get-DhcpRefreshPlan).
    $entry = Get-DhcpCacheEntry $Server
    if ($entry -and $Unsorted) { return @($entry.Scopes.Keys) }
    if ($entry) { @($entry.Scopes.Keys | Sort-Object { ConvertTo-DhcpAddressKey $_ }) } else { @() }
}

function Clear-DhcpCache([string]$Server) {
    # Tout actualiser: what was kept of a server (its read and its scopes'), or of every server without one named, and then the
    # list of servers too, which Tout actualiser reads again from AD. One server's refresh leaves the list as it is.
    if ($Server) { $script:DhcpCache.Remove($Server.ToLowerInvariant()) }
    else { $script:DhcpCache.Clear(); $script:DhcpServerList = $null; $script:DhcpFindFailure = @{}; $script:DhcpCacheGeneration++ }
}

function Test-DhcpListRetry($List, [datetime]$Now = [datetime]::Now) {
    # Whether a list of servers that was kept is read again rather than taken as it is: one that couldn't be read, kept for
    # DhcpRetrySeconds or more. Without it, the Réseau card, left out while the list says it couldn't be read, would stay
    # so until Tout actualiser on the DHCP tab.
    [bool]($List -and $List.Problem -and ($Now - [datetime]$List.ReadAt).TotalSeconds -ge $script:DhcpRetrySeconds)
}

function Set-DhcpFindAnswer([object[]]$Answer, [datetime]$Now = [datetime]::Now) {
    # What the servers asked for a lease answered (Find-DhcpLease's), on the window's thread: a failure is kept with its
    # time (Get-DhcpRecentFailure), an answer forgets the one before. An answer that is a failure kept (Kept, not asked
    # this time) changes nothing, or a server that keeps failing would never be asked again.
    foreach ($each in @($Answer)) {
        $key = "$($each.Server)".ToLowerInvariant()
        if (-not $key -or $each.PSObject.Properties['Kept']) { continue }
        if ($each.Problem) { $script:DhcpFindFailure[$key] = @{ Problem = [string]$each.Problem; At = $Now } } else { $script:DhcpFindFailure.Remove($key) }
    }
}

function Get-DhcpRecentFailure([datetime]$Now = [datetime]::Now) {
    # The servers that failed to give the card a lease less than DhcpRetrySeconds ago (Set-DhcpFindAnswer), by name (lower
    # case), each with why. The card doesn't ask them again (Get-ComputerDhcpAnswer) and says why, as if it had. Only the
    # card's own failures: a server the DHCP tab couldn't read may still give one address's lease (its failover, or its
    # hundreds of scopes, may be what failed).
    $failed = @{}
    foreach ($key in @($script:DhcpFindFailure.Keys)) {
        $kept = $script:DhcpFindFailure[$key]
        if (($Now - $kept.At).TotalSeconds -lt $script:DhcpRetrySeconds) { $failed[$key] = $kept.Problem }
    }
    $failed
}

function Set-DhcpServerListCache($List) {
    # Keeps what Get-DhcpServerList gave (the object as read: Servers, Problem, ReadAt), for the other page to find.
    $script:DhcpServerList = $List
}

function Get-DhcpServerListCache {
    # The list of servers kept, or $null when none has been read (or Tout actualiser cleared it).
    $script:DhcpServerList
}

function Get-DhcpServerChoice {
    # The servers the technician added to the DHCP tab, as parametres.json keeps them (DhcpAdded: DNS names, lower case),
    # shared by the tab and Propriétés' Réseau card. A server AD authorizes later isn't read until it's added: a site with
    # many servers isn't asked all at once. Empty when the file has none, can't be read (Read-JsonSetting says so in the
    # console) or has something else than a list of names.
    $saved = Read-JsonSetting $script:SettingsPath DhcpAdded
    if (-not $saved) { return @() }
    $value = $saved.DhcpAdded
    if ($value -isnot [array] -or @($value | Where-Object { $_ -isnot [string] }).Count) { return @() }
    # Each name once, in the order of the file: a set, not Select-Object -Unique, which grows with the square of the names
    # (13 s for 20,000, on the window's thread at each tab load and each Propriétés).
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $names = foreach ($each in $value) {
        $name = $each.Trim().TrimEnd('.').ToLowerInvariant()
        if ($name -and $seen.Add($name)) { $name }
    }
    @($names)
}

function Save-DhcpServerChoice {
    # Keeps the servers added (Get-DhcpServerChoice), in parametres.json, whose other settings stay as they are (-Merge).
    # A list of names, so an array's depth is the default's: no more is needed. Returns whether it was saved.
    param([string[]]$Added = @())
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $names = @(foreach ($each in $Added) { $name = "$each".Trim().TrimEnd('.').ToLowerInvariant(); if ($name -and $seen.Add($name)) { $name } })
    Save-JsonSetting $script:SettingsPath ([ordered]@{ DhcpAdded = $names }) -Merge -PassThru
}

function Test-DhcpSmallSite([object[]]$Servers = @()) {
    # AD authorizes one or two servers: they're all read, with nothing to add (two may be a failover pair, which only reading
    # them can tell, and two reads are no load).
    @($Servers).Count -le 2
}

function Resolve-DhcpAdded {
    # The names of the servers to read (lower case): those added, and on a small site (Test-DhcpSmallSite) every one.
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
    # Whether a server is among those to read ($Added: Resolve-DhcpAdded's names, in any case).
    $name = "$ServerName".Trim().TrimEnd('.')
    [bool]($Added | Where-Object { "$_".Trim().TrimEnd('.') -eq $name })
}

function Get-DhcpAddedServer {
    # The servers (Get-DhcpServerList's rows) to read, in the tab and on the card: those added ($Added, as saved), or every
    # one on a small site.
    param([object[]]$Servers = @(), [string[]]$Added = @())
    # A set, not Test-DhcpAdded for each server: it goes over every name added.
    $names = [System.Collections.Generic.HashSet[string]]::new([string[]]@(Resolve-DhcpAdded $Servers $Added), [System.StringComparer]::OrdinalIgnoreCase)
    @(foreach ($server in $Servers) { if ($names.Contains("$($server.Name)".Trim().TrimEnd('.'))) { $server } })
}

function Read-DhcpComputer {
    # The computer a lease or a reservation is for, looked up in AD when its Propriétés are asked for (Ouvrir l'ordinateur).
    # $Name is the row's LookupName: the name DHCP has, with its domain or without. It's asked of the domain its DNS suffix
    # says when that's one of $Domains, the forest's; a name without a suffix is asked of $DefaultDomain, this computer's, and
    # so is one with a suffix that isn't a domain of the forest, which then counts only if the computer's DNS name is that
    # very name (the rows' names already have the domain of the DHCP server when they had none and it's one of the
    # forest's: Get-DhcpHostDomain).
    # A computer is looked up by its account (SamAccountName: the PC's own NetBIOS name and $, one per domain, still the PC's
    # name once the object was renamed in ADUC, which changes only its CN), else by its CN. A host name over 15 characters
    # is its NetBIOS name cut to 15, which another computer's can share: the account found counts only if its DNS name
    # starts with the whole host name. Several objects of that CN (in different OUs): the one whose DNS name starts with it,
    # else the first by DN, never one at random. On a search runspace, which has the AD module.
    # Computer is the row of the Ordinateurs grid for it, built with the same row builder (New-ResultRow), which is what
    # Show-ComputerDetail takes, or $null when AD has none of that name. A domain that doesn't answer throws: the computer
    # isn't absent. $Today dates the ages in the row; $SpecsPath is PCSpecs.ps1, whose Windows releases the row's Système
    # needs, loaded when the runspace doesn't have them yet.
    param([string]$Name, [string[]]$Domains = @(), [string]$DefaultDomain = '', [datetime]$Today = [datetime]::Today, [string]$SpecsPath = '')
    $lookup = Get-DhcpLookupName $Name
    if (-not $lookup) { return @{ Computer = $null } }
    if ($SpecsPath -and -not (Get-Command Get-WindowsRelease -ErrorAction Ignore)) { . $SpecsPath }
    $label, $suffix = $lookup -split '\.', 2
    $known = $Domains | Where-Object { $suffix -and $_ -eq $suffix } | Select-Object -First 1
    $domain = if ($known) { $known } else { $DefaultDomain }
    # The account a PC of that name has: its NetBIOS name (the host name cut to 15 characters) and $.
    $account = $label.Substring(0, [Math]::Min(15, $label.Length)) + '$'
    $server = if ($domain) { @{ Server = $domain } } else { @{} }
    # The name is Get-DhcpLookupName's (letters, digits, - and _): no quote to escape.
    $filter = 'Name -eq ''{0}'' -or SamAccountName -eq ''{1}''' -f $label, $account
    $properties = 'Description', 'DistinguishedName', 'LastLogonDate', 'OperatingSystem', 'OperatingSystemVersion', 'DNSHostName'
    $computers = @(Get-ADComputer -Filter $filter -Properties $properties @server -ErrorAction Stop)
    $isHost = { param($Computer) ("$($Computer.DNSHostName)" -split '\.')[0] -eq $label }
    $computer = $computers | Where-Object { "$($_.SamAccountName)" -eq $account -and ($label.Length -le 15 -or (& $isHost $_)) } | Select-Object -First 1
    if (-not $computer) {
        $computer = $computers | Where-Object { "$($_.Name)" -eq $label } |
            Sort-Object @{ Expression = { -not (& $isHost $_) } }, { "$($_.DistinguishedName)" } | Select-Object -First 1
    }
    # A name with a domain that isn't the forest's is that computer only if its DNS name says so.
    if ($computer -and $suffix -and -not $known -and "$($computer.DNSHostName)" -ne $lookup) { $computer = $null }
    @{ Computer = $(if ($computer) { New-ResultRow $computer $domain $Today @() @{} }) }
}

# Reads a computer's hardware, OS and network specs over CIM (WinRM, else DCOM), with the current user's rights: no
# agent is needed on the computer, but its administrators must include the user. Dot-sourced by the Caractéristiques
# window (SpecsWindow.ps1), in a background runspace. Can also run on its own: pwsh -File .\PCSpecs.ps1 PC-12345
# -AsText. Each section is read on its own: one that fails (no battery, access denied on root\wmi) goes in the result's
# Errors and doesn't keep the others from being returned.

[CmdletBinding()]
param(
    # The computer: a DNS name, a NetBIOS name or an IPv4 address. Empty or '.' for this computer.
    [Parameter(Position = 0)]
    [string]$ComputerName = '.',
    [ValidateRange(3, 120)]
    [int]$TimeoutSeconds = 15,
    # A text report instead of an object.
    [switch]$AsText
)

# Run on its own, the text is in the language chosen in Paramètres, or Windows's; copied without Language.ps1, in
# French. Not a function statement: dot-sourced with the main script, this file would define Tr a second time.
if ($MyInvocation.InvocationName -ne '.' -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Language.ps1')) -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Settings.ps1'))) {
    . (Join-Path $PSScriptRoot 'Settings.ps1')
    . (Join-Path $PSScriptRoot 'Language.ps1')
    Initialize-Language '' -ReadOnly
}
if (-not (Get-Command Tr -CommandType Function -ErrorAction Ignore)) { $null = New-Item -Path function:Tr -Value { param([string]$Text) $Text } }
# A reading's own runspace, or this file run on its own, takes Get-ErrorKind from its folder. Without it, no error is
# known by its codes.
if (-not (Get-Command Get-ErrorKind -CommandType Function -ErrorAction Ignore) -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Errors.ps1'))) {
    . (Join-Path $PSScriptRoot 'Errors.ps1')
}

if (-not (Get-Command Stop-Shell -CommandType Function -ErrorAction Ignore) -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'StopShell.ps1'))) {
    . (Join-Path $PSScriptRoot 'StopShell.ps1')
}

function Get-PCErrorKind($Failure) {
    @(if (Get-Command Get-ErrorKind -CommandType Function -ErrorAction Ignore) { Get-ErrorKind $Failure })
}

function Test-PCNameValid([string]$Name) {
    # Rejects anything that could be abused in a query.
    if ([string]::IsNullOrWhiteSpace($Name) -or $Name.Length -gt 253) { return $false }
    $Name -match '^(?!-)[A-Za-z0-9\-\.]+(?<!-)$'
}

function Get-PCSpecsLocalName {
    # As Windows keeps them, without a DNS query. Not $env:USERDNSDOMAIN: it's the user's domain, which in a forest
    # isn't always the computer's. Never throws: without an FQDN, no DNS name is taken for this computer.
    $hostName, $domainName = try {
        # Windows reads them only when asked, so the properties can fail as well as the call.
        $properties = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
        "$($properties.HostName)".TrimEnd('.'), "$($properties.DomainName)".Trim('.')
    }
    catch { '', '' }
    @{
        Names = @($env:COMPUTERNAME, $hostName | Where-Object { $_ })
        Fqdn  = @(if ($hostName -and $domainName) { "$hostName.$domainName" })
    }
}

function Test-PCSpecsLocal([string]$ComputerName) {
    # A DNS name is compared whole: PC-001.lyon.corp, read from PC-001.paris.corp, is another computer with the same
    # first label.
    $name = $ComputerName.Trim().TrimEnd('.')
    if ($name -in '', 'localhost') { return $true }
    $local = Get-PCSpecsLocalName
    if ($name.Contains('.')) { return $local.Fqdn -contains $name }
    $local.Names -contains $name
}

function Format-Byte([Nullable[double]]$Bytes) {
    if ($null -eq $Bytes -or $Bytes -le 0) { return Tr 'N/D' }
    $gb = $Bytes / 1GB
    if ($gb -ge 1000) { return ((Tr '{0:N2} To') -f ($gb / 1024)) }
    if ($gb -ge 10) { return ((Tr '{0:N0} Go') -f $gb) }
    (Tr '{0:N1} Go') -f $gb
}

function Get-CleanValue($Value) {
    # OEM boards often ship SMBIOS placeholders instead of real values.
    $text = "$Value".Trim()
    $placeholders = '^(|0+|N/?A|None|Default string|To be filled by O\.E\.M\.|System (Serial Number|Product Name|Manufacturer|SKU)|SKU|Not Applicable|Not Specified|Invalid)$'
    if ($text -match $placeholders) { return Tr 'N/D' }
    $text
}

function Get-UniqueText($Values) {
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($value in @($Values)) {
        $text = "$value".Trim()
        if ($text -and $seen.Add($text)) { $text }
    }
}

function Join-Unique($Values, [string]$Separator = ', ') {
    $unique = @(Get-UniqueText $Values)
    if (-not $unique.Count) { return Tr 'N/D' }
    $unique -join $Separator
}

# JEDEC manufacturer codes (JEP106), as SMBIOS gives them when the maker isn't spelled out: the bank's number (its
# continuation count, with a parity bit) and the maker's id, in either order.
$script:MemoryMakers = @{
    '80CE' = 'Samsung';  'CE00' = 'Samsung'
    '802C' = 'Micron';   '2C00' = 'Micron'
    '80AD' = 'SK hynix'; 'AD00' = 'SK hynix'
    '0198' = 'Kingston'; '9801' = 'Kingston'
    '859B' = 'Crucial';  '9B85' = 'Crucial'
    '029E' = 'Corsair';  '9E02' = 'Corsair'
    '04CD' = 'G.Skill';  'CD04' = 'G.Skill'
    '04CB' = 'A-DATA';   'CB04' = 'A-DATA'
}

function ConvertTo-PCMemoryMaker($Manufacturer) {
    # $null when SMBIOS has no real value.
    $text = "$Manufacturer".Trim([char]0, ' ', "`t")
    if ($text -match '^(|0+|Unknown|Undefined|N/?A|None|Not (Specified|Available)|Manufacturer\d*|Mfg\d*|To be filled by O\.E\.M\.|Default string)$') { return $null }
    $code = ($text -replace '^0x', '').ToUpperInvariant()
    if ($code -match '^[0-9A-F]{4}$' -and $script:MemoryMakers.ContainsKey($code)) { return $script:MemoryMakers[$code] }
    $text
}

function ConvertTo-PCMemoryPartNumber($PartNumber) {
    # $null when SMBIOS has no real value.
    $text = "$PartNumber".Trim([char]0, ' ', "`t")
    if ($text -match '^(|0+|Unknown|Undefined|N/?A|None|Not (Specified|Available)|Part ?Num(ber)?\d*|Array\d+_PartNumber|To be filled by O\.E\.M\.|Default string)$') { return $null }
    $text
}

function ConvertTo-PCMemory($Modules) {
    # Each one value for all the modules, or $null when none says.
    $read = { param($Module, [string]$Name) $property = $Module.PSObject.Properties[$Name]; if ($property) { $property.Value } }
    $makers = @(Get-UniqueText @($Modules | ForEach-Object { ConvertTo-PCMemoryMaker (& $read $_ 'Manufacturer') }))
    $parts = @(Get-UniqueText @($Modules | ForEach-Object { ConvertTo-PCMemoryPartNumber (& $read $_ 'PartNumber') }))
    @{ Maker = if ($makers) { $makers -join ' / ' }; Part = if ($parts) { $parts -join ' / ' } }
}

function Format-PCCpuName([string]$Name, [bool]$ClockShown = $true) {
    # Without what the other rows say: the core count, and « @ 2.60GHz » when Vitesse de base shows it (-ClockShown).
    $clean = $Name -replace '\((R|TM)\)', '' -replace '\bCPU\b', '' -replace '\s+(\d+|Dual|Quad)-Core\b', '' -replace '\s+Processor\b', ''
    if ($ClockShown) { $clean = $clean -replace '\s*@\s*\d+([.,]\d+)?\s*[GM]Hz\s*$', '' }
    $clean = ($clean -replace '\s+', ' ').Trim()
    if ($clean) { $clean } else { ($Name -replace '\s+', ' ').Trim() }
}

function Get-PCCpuVendor($Manufacturer, [string]$Model) {
    # $null when the model already names it, or when Windows says none.
    $text = "$Manufacturer".Trim()
    if ($text -match '^(|0+|Unknown|Undefined|N/?A|None|To be filled by O\.E\.M\.)$') { return $null }
    $maker = if ($text -match '^GenuineIntel$') { 'Intel' } elseif ($text -match '^AuthenticAMD$|^Advanced Micro Devices') { 'AMD' } else { $text }
    if ($Model -match "(?i)\b$([regex]::Escape($maker))\b") { return $null }
    $maker
}

function Test-PCSpecsPort([string]$Target, [int]$Port, [int]$TimeoutMilliseconds = 2000) {
    # The fake AD answers for its computers.
    if (Get-Command Test-ComputerPort -ErrorAction Ignore) { return [bool](Test-ComputerPort $Target $Port $TimeoutMilliseconds) }
    $client = [System.Net.Sockets.TcpClient]::new()
    try { $client.ConnectAsync($Target, $Port).Wait($TimeoutMilliseconds) }
    catch { $false }
    finally { $client.Dispose() }
}

function Test-PCConnectionLost($Failure, [string]$Protocol, [string]$Target, [int]$ElapsedMilliseconds, [int]$TimeoutSeconds) {
    # Whether the computer has stopped answering, so that the sections still to read don't each wait out their time
    # limit. By the error's codes first; a section that waited its whole time limit is checked by asking the
    # connection's port.
    if ($Protocol -notin 'WinRM', 'DCOM') { return $false }
    $kinds = @(Get-PCErrorKind $Failure)
    if ($kinds -contains 'AccessDenied') { return $false }
    if ($kinds -contains 'RpcUnavailable' -or $kinds -contains 'WinRMUnreachable') { return $true }
    if ($ElapsedMilliseconds -lt $TimeoutSeconds * 1000) { return $false }
    -not (Test-PCSpecsPort $Target $(if ($Protocol -eq 'WinRM') { 5985 } else { 135 }))
}

function New-PCSpecsCimSession([string]$Target, [int]$Timeout, [string]$Protocol) {
    # WinRM when its port answers, otherwise DCOM at once: a firewall that drops WinRM's port would make WinRM wait for
    # its time limit first. $Protocol, what the check found: DCOM, WinRM isn't tried; WinRM, its port isn't asked again,
    # and DCOM still follows a failure.
    $common = @{ ComputerName = $Target; OperationTimeoutSec = $Timeout; ErrorAction = 'Stop' }
    $dcom = { New-CimSession @common -SessionOption (New-CimSessionOption -Protocol Dcom) }
    if ($Protocol -eq 'DCOM') {
        try { return @{ Session = & $dcom; Protocol = 'DCOM' } }
        catch {
            $failure = [System.Exception]::new(((Tr 'DCOM : {0}') -f $_.Exception.Message.Trim()), $_.Exception)
            $failure.Data['Repere.Causes'] = @($_)
            throw $failure
        }
    }
    $wsmanError = Tr 'le port 5985 ne répond pas'
    $wsmanCause = $null
    if ($Protocol -eq 'WinRM' -or (Test-PCSpecsPort $Target 5985)) {
        try { return @{ Session = New-CimSession @common; Protocol = 'WinRM' } }
        catch { $wsmanError = $_.Exception.Message.Trim(); $wsmanCause = $_ }
    }
    try { @{ Session = & $dcom; Protocol = 'DCOM' } }
    catch {
        # The WinRM error is usually the more meaningful one. Both errors are kept, for their codes.
        $failure = [System.Exception]::new(((Tr 'WinRM : {0} | DCOM : {1}') -f $wsmanError, $_.Exception.Message.Trim()), $_.Exception)
        $failure.Data['Repere.Causes'] = @($wsmanCause, $_)
        throw $failure
    }
}

function Test-PCSpecsImported([string]$Name, [System.Management.Automation.CommandTypes]$Type = 'All') {
    # As a pattern: by its whole name, even -ListImported would load the command's module.
    [bool](Get-Command ($Name -replace '.$', '[$0]') -ListImported -CommandType $Type -ErrorAction Ignore)
}

function Test-PCSpecsFaked([string]$Name) {
    # The fake AD's commands are functions, Pester's mocks aliases: a command's own runspace has
    # neither.
    Test-PCSpecsImported $Name 'Function, Alias'
}

function Test-PCSpecsNameUnknown([string]$Name, [int]$TimeoutMilliseconds = 5000) {
    # Whether the DNS says the name has no address. By .NET: Resolve-DnsName's module takes up to a second to load. No
    # answer in time, or a server in trouble, doesn't say so: the connection then says what's wrong.
    if (Test-PCSpecsImported 'Resolve-DnsName') {
        try { $null = Resolve-DnsName -Name $Name -QuickTimeout -ErrorAction Stop; return $false }
        catch { return $true }
    }
    $lookup = [System.Net.Dns]::GetHostAddressesAsync($Name)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    # In slices, for a stopped reading to end.
    while (-not $lookup.IsCompleted) {
        if ($watch.ElapsedMilliseconds -ge $TimeoutMilliseconds) { return $false }
        $null = [System.Threading.Tasks.Task]::WaitAny([System.Threading.Tasks.Task[]]@($lookup), 50)
    }
    if (-not $lookup.IsFaulted) { return -not $lookup.Result.Count }
    $failure = $lookup.Exception.GetBaseException()
    $failure -is [System.Net.Sockets.SocketException] -and $failure.SocketErrorCode -in 'HostNotFound', 'NoData'
}

# Several reads are under way at once, without a script of their own: an antivirus once took the small script that ran
# them in runspaces for malware. A query is only CIM's (Start-PCQuery); a call is a command given by its name
# (Start-PCCommand). Neither is sent any script as a text here.

function Get-PCInnerError($Failure) {
    # What a .NET method called from PowerShell threw, or a command run by its name, without what PowerShell put around it.
    $exception = $Failure.Exception
    while ($exception -is [System.Management.Automation.RuntimeException] -and $exception.InnerException) { $exception = $exception.InnerException }
    if ($exception -is [System.Management.Automation.ActionPreferenceStopException] -and $exception.ErrorRecord) { return $exception.ErrorRecord }
    $exception
}

function Test-PCAntivirusBlock($Failure) {
    # Whether Windows' antivirus interface refused a script here: by PowerShell's own error id, the same in every language.
    $exception = if ($Failure -is [System.Management.Automation.ErrorRecord]) {
        if ($Failure.FullyQualifiedErrorId -like 'ScriptContainedMaliciousContent*') { return $true }
        $Failure.Exception
    }
    else { $Failure }
    while ($exception) {
        $record = $exception.PSObject.Properties['ErrorRecord']
        if ($record -and $record.Value -and $record.Value.FullyQualifiedErrorId -like 'ScriptContainedMaliciousContent*') { return $true }
        $exception = $exception.InnerException
    }
    $false
}

function Get-PCQueryKey([hashtable]$Query) {
    '{0}|{1}|{2}|{3}' -f $Query.Namespace, $Query.ClassName, $Query['Filter'], ($Query['Property'] -join ',')
}

function Start-PCQuery([hashtable]$Query, [System.Threading.CancellationToken]$Cancel) {
    # Get-CimInstance's query, asked now and received later (Receive-PCQuery): CIM sends it as soon as its enumerator is
    # made. $Cancel ends a wait that stopping the runspace wouldn't.
    $started = @{ Watch = [System.Diagnostics.Stopwatch]::StartNew(); Answers = $null; Failure = $null }
    $options = [Microsoft.Management.Infrastructure.Options.CimOperationOptions]::new()
    $options.Timeout = [timespan]::FromSeconds($Query.OperationTimeoutSec)
    $options.CancellationToken = $Cancel
    $wql = 'SELECT {0} FROM {1}' -f $(if ($Query['Property']) { $Query.Property -join ', ' } else { '*' }), $Query.ClassName
    if ($Query['Filter']) { $wql += " WHERE $($Query.Filter)" }
    try { $started.Answers = $Query.CimSession.QueryInstances($Query.Namespace, 'WQL', $wql, $options).GetEnumerator() }
    catch { $started.Failure = Get-PCInnerError $_ }
    $started
}

function Receive-PCQuery($Started) {
    if ($Started.Failure) { throw $Started.Failure }
    try { while ($Started.Answers.MoveNext()) { $Started.Answers.Current } }
    catch { throw (Get-PCInnerError $_) }
    finally { $Started.Answers.Dispose() }
}

function Test-PCQueryTimedOut($Failure) {
    # Whether the query itself ran out of time: WMI's codes (WBEM_S_TIMEDOUT, WBEM_E_TIMED_OUT), then WinRM's.
    $id = $Failure.Exception.PSObject.Properties['MessageId']
    [bool]($id -and "$($id.Value)" -match '^HRESULT 0x(0*40004|80041069|80338029)\b')
}

function Read-PCInstance([hashtable]$Query, $Started) {
    # Whole when a property asked for doesn't exist in this Windows' class. $Started: the same query, already asked.
    try { return @(if ($Started) { Receive-PCQuery $Started } else { Get-CimInstance @Query }) }
    catch {
        $code = $_.Exception.PSObject.Properties['NativeErrorCode']
        if (-not $Query.ContainsKey('Property') -or -not $code -or "$($code.Value)" -ne 'InvalidQuery') { throw }
    }
    $whole = $Query.Clone()
    $whole.Remove('Property')
    Get-CimInstance @whole
}

function New-PCSpecsSessionState { [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2() }

function Start-PCCommand([string]$Name, [hashtable]$Parameters, $Pool) {
    # One command, by its name, in a runspace of $Pool or of its own.
    $shell = if ($Pool) { [powershell]::Create() } else { [powershell]::Create((New-PCSpecsSessionState)) }
    if ($Pool) { $shell.RunspacePool = $Pool }
    $null = $shell.AddCommand($Name).AddParameters($Parameters)
    @{ Shell = $shell; Handle = $shell.BeginInvoke() }
}

function Receive-PCCommand($Command) {
    # In slices: a stop of this runspace isn't seen during a wait. The error as the command gave it, with its codes.
    while (-not $Command.Handle.AsyncWaitHandle.WaitOne(100)) { }
    try { $output = $Command.Shell.EndInvoke($Command.Handle) }
    catch { throw (Get-PCInnerError $_) }
    if ($Command.Shell.Streams.Error.Count) { throw $Command.Shell.Streams.Error[0] }
    $output
}

function Stop-PCCommand($Command) {
    # Never waits: one still running is told to stop, and left undisposed, as Dispose would wait for its end.
    if ($Command.Handle.IsCompleted) { $Command.Shell.Dispose() }
    # Without StopShell.ps1, this file was copied alone: it ends with its session, or the process.
    elseif (Get-Command Stop-Shell -CommandType Function -ErrorAction Ignore) { Stop-Shell $Command.Shell }
}

# How many of the remote registry's calls are under way at once: they mostly wait for the network.
$script:PCRegistryRunspaces = 4

function Invoke-PCRegistryCall($Session, [object[]]$Calls, [int]$TimeoutSeconds, $Pool) {
    # The answers of StdRegProv to $Calls (Method, Hive, Path, Name), in their order. $Pool: several at once, by
    # Invoke-CimMethod; without it, one after the other here.
    $common = @{ CimSession = $Session; Namespace = 'root\cimv2'; ClassName = 'StdRegProv'; OperationTimeoutSec = $TimeoutSeconds }
    $parameters = @(foreach ($call in $Calls) {
        $arguments = @{ hDefKey = $call.Hive; sSubKeyName = $call.Path }
        if ($call['Name']) { $arguments.sValueName = $call.Name }
        $common + @{ MethodName = $call.Method; Arguments = $arguments }
    })
    $running = [System.Collections.Generic.Queue[object]]::new()
    $next = 0
    try {
        for ($i = 0; $i -lt $parameters.Count; $i++) {
            $answer = if ($Pool) {
                # A few more than the runspaces, for none to wait for its next call. Not all: a stop would have each to end.
                while ($next -lt $parameters.Count -and $running.Count -lt 2 * $script:PCRegistryRunspaces) {
                    $running.Enqueue((Start-PCCommand 'Invoke-CimMethod' $parameters[$next] $Pool))
                    $next++
                }
                Receive-PCCommand $running.Peek()
                $running.Dequeue().Shell.Dispose()
            }
            else {
                $one = $parameters[$i]
                Invoke-CimMethod @one -ErrorAction Stop
            }
            $answer = $answer | Select-Object -First 1
            # 2: the key or value doesn't exist, which isn't an error.
            if ($answer.ReturnValue -notin 0, 2) { throw (Tr 'registre illisible ({0}, code {1}).') -f $Calls[$i].Method, $answer.ReturnValue }
            $answer
        }
    }
    finally { foreach ($command in $running) { Stop-PCCommand $command } }
}

function Read-PCRegistryProgram($Session, [int]$TimeoutSeconds, $Pool) {
    # The programs' Uninstall entries through StdRegProv, which works over DCOM too: nothing runs on the computer read.
    # About five calls a program, each step's asked together.
    $hklm = [uint32]2147483650
    $hku = [uint32]2147483651
    $uninstall = 'Software\Microsoft\Windows\CurrentVersion\Uninstall'
    $ask = { param([object[]]$Calls) if ($Calls) { Invoke-PCRegistryCall $Session $Calls $TimeoutSeconds $Pool } }
    $roots = @(
        @{ Hive = $hklm; Path = $uninstall; Scope = 'Computer' }
        @{ Hive = $hklm; Path = 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; Scope = 'Computer' }
    )
    foreach ($sid in @((& $ask @(@{ Method = 'EnumKey'; Hive = $hku; Path = '' })).sNames)) {
        if ($sid -match '^S-1-5-21-[\d-]+$') { $roots += @{ Hive = $hku; Path = "$sid\$uninstall"; Scope = 'User' } }
    }
    $lists = @(& $ask @($roots | ForEach-Object { @{ Method = 'EnumKey'; Hive = $_.Hive; Path = $_.Path } }))
    $keys = @(for ($i = 0; $i -lt $roots.Count; $i++) {
        foreach ($name in @($lists[$i].sNames)) { if ($name) { @{ Hive = $roots[$i].Hive; Path = "$($roots[$i].Path)\$name"; Scope = $roots[$i].Scope } } }
    })
    # One call lists a key's values, then only those it has are read.
    $values = @(& $ask @($keys | ForEach-Object { @{ Method = 'EnumValues'; Hive = $_.Hive; Path = $_.Path } }))
    $entries = @(for ($i = 0; $i -lt $keys.Count; $i++) {
        $types = @{}
        if ($values[$i].sNames) { for ($j = 0; $j -lt $values[$i].sNames.Count; $j++) { $types[$values[$i].sNames[$j]] = $values[$i].Types[$j] } }
        if (-not $types.ContainsKey('DisplayName') -or $types.ContainsKey('ParentKeyName')) { continue }
        @{ Key = $keys[$i]; Types = $types; Values = @{} }
    })
    # The system components first: nothing else is asked of them.
    foreach ($names in @(, @('SystemComponent')), @(, @('DisplayName', 'DisplayVersion', 'Publisher', 'InstallDate'))) {
        $wanted = @(foreach ($entry in $entries) {
            if ($entry.Values['SystemComponent'] -eq '1') { continue }
            foreach ($name in $names[0]) {
                # Each value by the method of its type: some installers write SystemComponent as text, or a date as a
                # number, and reading it as another type fails (type mismatch, 2147749893).
                $method, $property = switch ($entry.Types[$name]) {
                    1 { 'GetStringValue', 'sValue' }
                    2 { 'GetExpandedStringValue', 'sValue' }
                    4 { 'GetDWORDValue', 'uValue' }
                    11 { 'GetQWORDValue', 'uValue' }
                }
                if ($method) { @{ Entry = $entry; Property = $property; Method = $method; Hive = $entry.Key.Hive; Path = $entry.Key.Path; Name = $name } }
            }
        })
        $read = @(& $ask $wanted)
        for ($i = 0; $i -lt $wanted.Count; $i++) { $wanted[$i].Entry.Values[$wanted[$i].Name] = "$($read[$i].($wanted[$i].Property))".Trim() }
    }
    foreach ($entry in $entries) {
        if ($entry.Values['SystemComponent'] -eq '1') { continue }
        [pscustomobject]@{
            Scope = $entry.Key.Scope; SystemComponent = $entry.Values['SystemComponent']; DisplayName = $entry.Values['DisplayName']; DisplayVersion = $entry.Values['DisplayVersion']
            Publisher = $entry.Values['Publisher']; InstallDate = $entry.Values['InstallDate']; ParentKeyName = $null
        }
    }
}

# The programs' Uninstall entries, read on the computer in one call (Invoke-Command) or here for this one: the
# computer's and those of the users whose session is open. Windows PowerShell 5.1 runs it too.
$script:UninstallEntryReader = {
    $uninstall = 'Software\Microsoft\Windows\CurrentVersion\Uninstall'
    $roots = @(
        @{ Hive = [Microsoft.Win32.Registry]::LocalMachine; Path = $uninstall; Scope = 'Computer' }
        @{ Hive = [Microsoft.Win32.Registry]::LocalMachine; Path = 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; Scope = 'Computer' }
    )
    foreach ($sid in [Microsoft.Win32.Registry]::Users.GetSubKeyNames()) {
        if ($sid -match '^S-1-5-21-[\d-]+$') { $roots += @{ Hive = [Microsoft.Win32.Registry]::Users; Path = "$sid\$uninstall"; Scope = 'User' } }
    }
    foreach ($root in $roots) {
        # A user's key may not be readable: the others still are.
        $parent = try { $root.Hive.OpenSubKey($root.Path) } catch { $null }
        if (-not $parent) { continue }
        foreach ($name in $parent.GetSubKeyNames()) {
            $key = try { $parent.OpenSubKey($name) } catch { $null }
            if (-not $key) { continue }
            $entry = [ordered]@{ Scope = $root.Scope }
            foreach ($value in 'DisplayName', 'DisplayVersion', 'Publisher', 'InstallDate', 'SystemComponent', 'ParentKeyName') {
                $read = $key.GetValue($value)
                $entry[$value] = if ($null -ne $read) { "$read".Trim() } else { $null }
            }
            $key.Close()
            [pscustomobject]$entry
        }
        $parent.Close()
    }
}

function ConvertFrom-PCInstallDate($Value) {
    # $null when it isn't surely a date. Windows writes yyyyMMdd; some installers write yyyy-MM-dd or their locale's
    # form, read only when the day and the month can't be swapped. Before 1980 (0, 19700101) it's a default value.
    $text = "$Value".Trim()
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $date = [datetime]::MinValue
    $read = if ($text -match '^\d{8}$') {
        [datetime]::TryParseExact($text, 'yyyyMMdd', $invariant, [System.Globalization.DateTimeStyles]::None, [ref]$date)
    }
    elseif ($text -match '^\d{4}-\d{2}-\d{2}$') {
        [datetime]::TryParseExact($text, 'yyyy-MM-dd', $invariant, [System.Globalization.DateTimeStyles]::None, [ref]$date)
    }
    elseif ($text -match '^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$') {
        $first = [int]$Matches[1]
        $second = [int]$Matches[2]
        $year = [int]$Matches[3]
        $day, $month = if ($first -eq $second -or ($first -gt 12 -and $second -le 12)) { $first, $second }
        elseif ($second -gt 12 -and $first -le 12) { $second, $first }
        else { 0, 0 }
        if ($year -ge 1980 -and $day -ge 1 -and $month -ge 1 -and $month -le 12 -and $day -le [datetime]::DaysInMonth($year, $month)) {
            $date = [datetime]::new($year, $month, $day)
            $true
        }
        else { $false }
    }
    else { $false }
    if ($read -and $date.Year -ge 1980) { $date } else { $null }
}

function ConvertTo-PCSoftware($Entries) {
    # Without system components, updates of other programs and entries without a name, as Windows lists them; a program
    # in both the 64-bit and 32-bit keys, or installed for two users, once. InstallDate is for sorting and the JSON
    # export, InstallDateText for showing.
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $programs = foreach ($entry in @($Entries)) {
        if (-not $entry.DisplayName -or $null -ne $entry.ParentKeyName -or $entry.SystemComponent -eq '1') { continue }
        $installed = ConvertFrom-PCInstallDate $entry.InstallDate
        [pscustomobject]@{
            Name            = $entry.DisplayName
            Version         = $entry.DisplayVersion
            Publisher       = $entry.Publisher
            InstallDate     = if ($installed) { $installed.ToString('yyyy-MM-dd', $invariant) } else { '' }
            InstallDateText = if ($installed) { Format-TextDate $installed -Day } else { '' }
            Scope           = if ($entry.Scope -eq 'User') { Tr 'Utilisateur' } else { Tr 'Ordinateur' }
        }
    }
    $programs = @($programs | Sort-Object Name, Version, Scope -Unique)
    [pscustomobject]@{
        Programs = $programs
        Count    = if ($programs.Count -eq 1) { Tr '1 logiciel' } else { (Tr '{0} logiciels') -f $programs.Count }
        List     = if ($programs.Count) { ($programs | ForEach-Object { (@($_.Name, $_.Version, $(if ($_.Publisher) { "($($_.Publisher))" })) | Where-Object { $_ }) -join ' ' }) -join "`n" } else { Tr 'Aucun' }
    }
}

function ConvertTo-PCBatteryHealth($Full, $Static, $Portable) {
    # Matched by InstanceName and added up when there are two batteries. Many firmwares answer « Not supported » to
    # BatteryStaticData, or a DesignedCapacity of 0: then SMBIOS's original capacity (Win32_PortableBattery). Without
    # it, or for a % no battery has (units mixed up), the full charge alone.
    $charged = @($Full | Where-Object { $_ -and $_.FullChargedCapacity -gt 0 })
    if (-not $charged.Count) { return [pscustomobject]@{ Text = Tr 'N/D'; Percent = $null } }
    $designs = @{}
    foreach ($instance in @($Static | Where-Object { $_ -and $_.DesignedCapacity -gt 0 })) { $designs["$($instance.InstanceName)"] = [double]$instance.DesignedCapacity }
    $fullTotal = [double]($charged | Measure-Object FullChargedCapacity -Sum).Sum
    $designTotal = 0
    if (@($charged | Where-Object { $designs.ContainsKey("$($_.InstanceName)") }).Count -eq $charged.Count) {
        foreach ($instance in $charged) { $designTotal += $designs["$($instance.InstanceName)"] }
    }
    else {
        $smbios = @($Portable | Where-Object { $_ -and $_.DesignCapacity -gt 0 })
        if ($smbios.Count -eq $charged.Count) { $designTotal = [double]($smbios | Measure-Object DesignCapacity -Sum).Sum }
    }
    $percent = if ($designTotal -gt 0) { [math]::Round($fullTotal / $designTotal * 100) }
    if ($null -eq $percent -or $percent -lt 1 -or $percent -gt 150) {
        return [pscustomobject]@{ Text = (Tr '{0:N0} mWh (capacité d''origine inconnue)') -f $fullTotal; Percent = $null }
    }
    [pscustomobject]@{ Text = (Tr '{0:N0} % ({1:N0} / {2:N0} mWh)') -f $percent, $fullTotal, $designTotal; Percent = $percent }
}

function Test-PCVirtualAdapter([string]$Name, [string]$Description, [bool]$Flag) {
    # The Virtual flag alone isn't enough: a virtual machine's own network card (Hyper-V Network Adapter, VMXNET,
    # VirtIO) has it too, and that one is its real one.
    $text = "$Name $Description"
    if ($text -match 'vEthernet|Hyper-V Virtual Ethernet|Virtual(Box)? Host-Only|VMware Virtual Ethernet|VMnet\d|WSL|TAP-Windows|Wintun|WireGuard|OpenVPN|NordLynx|AnyConnect|GlobalProtect|PANGP|Fortinet|Juniper|Pulse Secure|Check Point|SonicWALL|Loopback|Npcap|Docker|Teredo|ISATAP|6to4|Wi-Fi Direct|Personal Area Network|\bVPN\b|Virtual Switch') { return $true }
    $Flag -and $text -notmatch 'Hyper-V Network Adapter|VMXNET|VirtIO|Xen|QEMU|Parallels|VirtualBox (PCI|Network|Adapter)'
}

function Split-PCNetworkAdapter($Configs, [scriptblock]$IsVirtual, [scriptblock]$HasGateway, [scriptblock]$Order) {
    # Main is the adapter with a default gateway (on a Hyper-V host, the vEthernet: a physical card without one is a
    # storage or iSCSI network), a physical one before a virtual one, then the first by $Order. It's never apart, even
    # virtual. The virtual ones are apart only when there's a physical one.
    $ranked = @($Configs | Sort-Object @{ Expression = { -not (& $HasGateway $_) } }, @{ Expression = { [bool](& $IsVirtual $_) } }, @{ Expression = { & $Order $_ } })
    $main = $ranked | Select-Object -First 1
    $virtual = @($ranked | Where-Object { & $IsVirtual $_ })
    $virtual = @(if ($virtual.Count -lt $ranked.Count) { $virtual | Where-Object { $_ -ne $main } })
    [pscustomobject]@{ Main = $main; Listed = @($ranked | Where-Object { $_ -notin $virtual }); Virtual = $virtual }
}

function Format-PCBuildText($text, $Build) {
    # The version usually ends with the build, which is then said once.
    $text = "$text".Trim()
    if (-not $text) { return "build $Build" }
    if ($text -match "(^|[.\s(])$([regex]::Escape("$Build"))\)?$") { return $text }
    "$text (build $Build)"
}

function Test-PCMobileChassis($ChassisTypes, $PCSystemType) {
    # $null when Windows doesn't say. First the chassis types (SMBIOS): 8 Portable, 9 Laptop, 10 Notebook, 11 Hand Held,
    # 14 Sub Notebook, 30 Tablet, 31 Convertible, 32 Detachable. When they say neither (1 Other and 2 Unknown, as
    # virtual machines and many custom-built computers say), the power profile (ACPI): 2 Mobile, 8 Slate.
    $types = @($ChassisTypes | Where-Object { $null -ne $_ } | ForEach-Object { [int]$_ })
    if (@($types | Where-Object { $_ -in 8, 9, 10, 11, 14, 30, 31, 32 }).Count) { return $true }
    if (@($types | Where-Object { $_ -in 3, 4, 5, 6, 7, 13, 15, 16, 17, 23, 24, 34, 35, 36 }).Count) { return $false }
    $powerProfile = "$PCSystemType"
    if ($powerProfile -in '2', '8') { return $true }
    if ($powerProfile -in '1', '3', '4', '5', '6', '7') { return $false }
    $null
}

function ConvertTo-PCDock($Devices, [scriptblock]$ReadDriver) {
    # Windows has no class that says « a dock is connected », so one is claimed on strong evidence only: a device on
    # USB, present now (Win32_PnPEntity also lists those seen before), with dock or docking in its name, or a USB id
    # only docks use (Dell's 413C:B06E and 413C:B06F, which Windows names as a generic hub; from fwupd's list). The ACPI
    # « Docking station » device some laptops declare says nothing reliable. USB network adapters and DisplayLink
    # devices are only hints, listed as such. Windows doesn't expose a dock's firmware version: its USB revision
    # (bcdDevice) is shown, as that. $ReadDriver may fail, which leaves N/D.
    $value = { param($Object, [string]$Name) $property = $Object.PSObject.Properties[$Name]; if ($property) { $property.Value } }
    $knownIds = @{ '413C:B06E' = 'Dell'; '413C:B06F' = 'Dell' }
    $strong = [System.Collections.Generic.List[object]]::new()
    $hints = [System.Collections.Generic.List[object]]::new()
    foreach ($device in @($Devices)) {
        if (-not $device) { continue }
        $deviceId = "$(& $value $device 'DeviceID')"
        if ($deviceId -notmatch '^USB') { continue }
        if ((& $value $device 'Present') -eq $false -or "$(& $value $device 'ConfigManagerErrorCode')" -eq '45') { continue }
        $name = "$(& $value $device 'Name')".Trim()
        $id = if ($deviceId -match '^USB\\VID_([0-9A-F]{4})&PID_([0-9A-F]{4})') { "$($Matches[1]):$($Matches[2])".ToUpperInvariant() } else { '' }
        $entry = [pscustomobject]@{ Device = $device; Name = $name; Id = $id; Named = $name -match '\bdock(ing)?\b' }
        if ($entry.Named -or ($id -and $knownIds.ContainsKey($id))) { $strong.Add($entry) }
        elseif ("$(& $value $device 'PNPClass')" -eq 'Net' -or $name -match 'DisplayLink' -or $id -like '17E9:*') { $hints.Add($entry) }
    }
    $notAvailable = Tr 'N/D'
    $label = { param($Entry) if ($Entry.Id) { "$($Entry.Name) (USB $($Entry.Id))" } else { $Entry.Name } }
    # A hub or an audio part has an entry per function or per port, with one name and one USB id: listed once.
    $seenHints = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $hints = @($hints | Where-Object { $seenHints.Add((& $label $_)) })
    if (-not $strong.Count) {
        $lines = if ($hints.Count) { @(Tr 'Indices seulement, pas la preuve d''une station :') + @($hints | ForEach-Object { '  ' + (& $label $_) }) }
        return [pscustomobject]@{
            Connected = $false
            Status    = if ($hints.Count) { Tr 'Aucune station reconnue' } else { Tr 'Aucune station détectée' }
            Model     = $notAvailable
            Firmware  = $notAvailable
            Driver    = $notAvailable
            Devices   = if ($lines) { $lines -join "`n" } else { Tr 'Aucun' }
        }
    }

    $named = @($strong | Where-Object Named)
    $main = if ($named.Count) { $named[0] } else { $strong[0] }
    $suffix = '\s+(USB\s+)?(Audio(\s+(Module|Headset|Device))?|(Gigabit\s+)?Ethernet(\s+Adapter)?|GbE|Hub|Billboard(\s+Device)?)$'
    $model = if ($named.Count) { Join-Unique @($named | ForEach-Object { $_.Name -replace $suffix, '' }) }
             else { (Tr 'Station {0} (modèle inconnu)') -f $knownIds[$main.Id] }
    # A USB hardware id ends with the device's revision, as BCD: REV_0102 is 01.02.
    $revision = @(& $value $main.Device 'HardwareID') | ForEach-Object { if ("$_" -match '&REV_([0-9A-F]{2})([0-9A-F]{2})') { "$($Matches[1]).$($Matches[2])" } } | Select-Object -First 1
    $driver = $notAvailable
    if ($ReadDriver) {
        try {
            $read = & $ReadDriver $main.Device
            if ($read -and $read.Version) {
                $driver = if ("$($read.Provider)" -match '^Microsoft') { (Tr 'Pilote standard de Windows ({0})') -f $read.Version }
                          elseif ($read.Provider) { '{0} ({1})' -f $read.Version, $read.Provider }
                          else { $read.Version }
            }
        }
        catch { Write-Verbose "Dock driver: $_" }
    }
    [pscustomobject]@{
        Connected = $true
        Status    = Tr 'Connectée'
        Model     = $model
        Firmware  = if ($revision) { (Tr 'Non communiqué par Windows (révision USB {0})') -f $revision } else { Tr 'Non communiqué par Windows' }
        Driver    = $driver
        # A device that is the model alone gives its USB id only: its name is the Modèle row.
        Devices   = (Get-UniqueText @($strong | ForEach-Object { if ($_.Id -and $_.Name -eq $model) { "USB $($_.Id)" } else { & $label $_ } })) -join "`n"
    }
}

function Test-PCSpecSectionShown([string]$Key, $Data, $Mobile, [bool]$Read = $true) {
    # Batterie and Station d'accueil only for a laptop, or another computer that has one. Before they're read
    # (-Read:$false), only for a laptop, so a desktop's never shows and goes. One that couldn't be read is shown, unless
    # the computer is surely not a laptop.
    if ($Key -notin 'Battery', 'Dock') { return $true }
    if ($Mobile -eq $true) { return $true }
    if (-not $Read) { return $false }
    if (-not $Data) { return $Mobile -ne $false }
    if ($Key -eq 'Battery') { [bool]$Data.Present } else { [bool]$Data.Connected }
}

function Get-PCSpec {
    # Each section is $null when it couldn't be read (its error is in Errors). SectionQueue: each is added to it as soon
    # as it's read, so a window can show them one by one. Protocol: how to connect when the check already knows.
    # Connection: the check's open session (Session, Protocol, and System, its Win32_OperatingSystem or $null), used
    # instead of connecting, and closed here. Cancel: ends the queries under way, which stopping the runspace alone
    # would wait for. ConnectionErrorKind: the connection's failure by its codes, whatever the
    # language of its message.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'SectionQueue', Justification = 'Read by the $report script block.')]
    [CmdletBinding()]
    param(
        [string]$ComputerName = '.',
        [int]$TimeoutSeconds = 15,
        [System.Collections.Concurrent.ConcurrentQueue[object]]$SectionQueue,
        [ValidateSet('', 'WinRM', 'DCOM')] [string]$Protocol = '',
        [hashtable]$Connection,
        [System.Threading.CancellationToken]$Cancel = [System.Threading.CancellationToken]::None
    )
    Set-StrictMode -Version Latest

    $isLocal = Test-PCSpecsLocal $ComputerName
    $result = [ordered]@{
        Query     = $ComputerName
        Timestamp = Get-Date
        Reachable = $false
        Errors    = [ordered]@{}
        Alerts    = @()
        General   = $null
        Network   = $null
        Processor = $null
        Memory    = $null
        Disk      = $null
        Monitor   = $null
        Battery   = $null
        Dock      = $null
        Software  = $null
        Timings   = [ordered]@{}
        Protocol  = $null
        ConnectionErrorKind = @()
        SoftwareVia = $null
        # Live, the computer itself, or SCCM (ConvertFrom-SccmInventory).
        Source    = 'Live'
        ScanDate  = $null
    }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $report = {
        param([string]$Name, $Data, $ErrorText)
        if ($SectionQueue) { $SectionQueue.Enqueue([pscustomobject]@{ Name = $Name; Data = $Data; Error = $ErrorText }) }
    }

    $session = $null
    # A name to look up in the DNS, not an address.
    $isName = $ComputerName -notmatch '^\d{1,3}(\.\d{1,3}){3}$'
    $unknownName = { (Tr "nom '{0}' introuvable dans le DNS.") -f $ComputerName }
    try {
        if ($Connection -and $Connection['Session']) {
            $session = $Connection['Session']
            $result.Protocol = $Connection['Protocol']
        }
        elseif ($isLocal) {
            $session = New-CimSession -OperationTimeoutSec $TimeoutSeconds -ErrorAction Stop
            $result.Protocol = 'Local'
        }
        else {
            if (-not (Test-PCNameValid $ComputerName)) { throw (Tr "nom d'ordinateur invalide : '{0}'") -f $ComputerName }
            # With $Protocol, the check has just reached the name: it's only looked up if the connection fails.
            if (-not $Protocol -and $isName -and (Test-PCSpecsNameUnknown $ComputerName)) { throw (& $unknownName) }
            try {
                $opened = New-PCSpecsCimSession -Target $ComputerName -Timeout $TimeoutSeconds -Protocol $Protocol
                $session = $opened.Session
                $result.Protocol = $opened.Protocol
            }
            catch {
                if ($Protocol -and $isName -and (Test-PCSpecsNameUnknown $ComputerName)) { throw (& $unknownName) }
                # WrongPrincipal: another computer answered, so neither the firewall nor the rights are at fault. The
                # ping is only sent now: a computer whose ping is blocked would make every reading wait its 2 seconds.
                $hint = if ((Get-PCErrorKind $_) -contains 'WrongPrincipal') { Tr "un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée. " }
                        elseif (-not (Test-Connection -TargetName $ComputerName -Count 1 -TimeoutSeconds 2 -Quiet -ErrorAction SilentlyContinue)) { Tr "l'ordinateur semble hors ligne (pas de réponse au ping). " }
                        else { Tr "l'ordinateur répond au ping : vérifiez WinRM, le pare-feu et vos droits d'administrateur. " }
                throw [System.Exception]::new("$hint$($_.Exception.Message)", $_.Exception)
            }
        }
        $result.Reachable = $true
        $result.Timings.Connexion = $watch.ElapsedMilliseconds
        & $report 'Connexion' $null $null
    }
    catch {
        $result.Errors.Connexion = (Tr 'Impossible de joindre {0} : {1}') -f $ComputerName, $_.Exception.Message.Trim()
        # The message goes to the window as text, in Windows' language.
        $result.ConnectionErrorKind = @(Get-PCErrorKind $_)
        $result.Timings.Connexion = $watch.ElapsedMilliseconds
        & $report 'Connexion' $null $result.Errors.Connexion
        return [pscustomobject]$result
    }

    function Get-CimQuery([string]$ClassName, [string]$Namespace = 'root\cimv2', [string]$Filter, [string[]]$Property) {
        $query = @{ CimSession = $session; ClassName = $ClassName; Namespace = $Namespace; OperationTimeoutSec = $TimeoutSeconds; ErrorAction = 'Stop' }
        if ($Filter) { $query.Filter = $Filter }
        if ($Property) { $query.Property = $Property }
        $query
    }

    function Invoke-Cim([string]$ClassName, [string]$Namespace = 'root\cimv2', [string]$Filter, [string[]]$Property) {
        $query = Get-CimQuery @PSBoundParameters
        $key = Get-PCQueryKey $query
        $started = $ahead[$key]
        $ahead.Remove($key)
        try { Read-PCInstance $query $started }
        catch {
            if (-not $started) { throw }
            # Asked with the others, it may have waited its whole time limit before its section came to it.
            $wait.Longest = [Math]::Max($wait.Longest, $started.Watch.ElapsedMilliseconds)
            # A slow computer had them all to answer in that time: asked again, alone, when it still answers.
            if (-not (Test-PCQueryTimedOut $_) -or (Test-PCConnectionLost $_ $result.Protocol $ComputerName ($TimeoutSeconds * 1000) $TimeoutSeconds)) { throw }
            Read-PCInstance $query (Start-PCQuery $query $cancelAll.Token)
        }
    }

    # The classes more than one section reads. One that failed isn't kept: the next section asks again, and says its own
    # error.
    $readOnce = @{}
    if ($Connection -and $Connection['System']) { $readOnce['Win32_OperatingSystem'] = $Connection['System'] }
    function Invoke-CimOnce([string]$ClassName) {
        if (-not $readOnce.ContainsKey($ClassName)) { $readOnce[$ClassName] = Invoke-Cim $ClassName | Select-Object -First 1 }
        $readOnce[$ClassName]
    }

    # The queries asked ahead, by Get-PCQueryKey, until their section receives them, and the longest wait of one that
    # failed in the section under way.
    $ahead = @{}
    $wait = @{ Longest = 0 }
    $cancelAll = [System.Threading.CancellationTokenSource]::CreateLinkedTokenSource($Cancel)
    $programs = $null
    $registryPool = $null
    $link = @{ Lost = $false }
    function Invoke-Section([string]$Name, [scriptblock]$Script) {
        # A section's error doesn't stop the others, unless the connection is lost.
        if ($link.Lost) {
            $result.Errors[$Name] = Tr "la connexion à l'ordinateur a été perdue pendant la lecture."
            $result.Timings[$Name] = 0
            & $report $Name $null $result.Errors[$Name]
            return
        }
        $sectionWatch = [System.Diagnostics.Stopwatch]::StartNew()
        $wait.Longest = 0
        try { $result[$Name] = & $Script }
        catch {
            $result.Errors[$Name] = if (Test-PCAntivirusBlock $_) { Tr "l'antivirus de votre ordinateur a bloqué cette lecture." } else { $_.Exception.Message.Trim() }
            if (Test-PCConnectionLost $_ $result.Protocol $ComputerName ([Math]::Max($sectionWatch.ElapsedMilliseconds, $wait.Longest)) $TimeoutSeconds) { $link.Lost = $true }
        }
        $result.Timings[$Name] = $sectionWatch.ElapsedMilliseconds
        & $report $Name $result[$Name] $result.Errors[$Name]
    }

    try {
        # Whole, Windows would measure LoadPercentage, for a second.
        $processor = @{ ClassName = 'Win32_Processor'; Property = 'Name', 'Manufacturer', 'Architecture', 'NumberOfCores', 'NumberOfLogicalProcessors', 'L3CacheSize', 'CurrentClockSpeed', 'MaxClockSpeed' }
        # Before Windows 10, the class has no Present and no PNPClass: it's then read whole.
        $usb = @{ ClassName = 'Win32_PnPEntity'; Filter = "DeviceID LIKE 'USB%'"; Property = 'DeviceID', 'Name', 'Present', 'ConfigManagerErrorCode', 'PNPClass', 'HardwareID' }
        # What every reading asks, all at once. The same as its section asks for: another query would be asked twice.
        if (-not (Test-PCSpecsFaked 'Get-CimInstance')) {
            $storage = 'root\Microsoft\Windows\Storage'
            $first = @(
                @{ ClassName = 'Win32_ComputerSystem' }
                if (-not $readOnce.ContainsKey('Win32_OperatingSystem')) { @{ ClassName = 'Win32_OperatingSystem' } }
                @{ ClassName = 'Win32_BIOS' }, @{ ClassName = 'Win32_ComputerSystemProduct' }, @{ ClassName = 'Win32_SystemEnclosure' }
                @{ ClassName = 'Win32_NetworkAdapterConfiguration'; Filter = 'IPEnabled = TRUE' }, @{ ClassName = 'MSFT_NetAdapter'; Namespace = 'root\StandardCimv2' }
                $processor
                @{ ClassName = 'Win32_PhysicalMemory' }
                @{ ClassName = 'Win32_LogicalDisk'; Filter = 'DriveType = 3' }, @{ ClassName = 'MSFT_Partition'; Namespace = $storage }, @{ ClassName = 'MSFT_PhysicalDisk'; Namespace = $storage }
                foreach ($class in 'WmiMonitorID', 'WmiMonitorBasicDisplayParams', 'WmiMonitorListedSupportedSourceModes', 'WmiMonitorConnectionParams') { @{ ClassName = $class; Namespace = 'root\wmi' } }
                @{ ClassName = 'Win32_Battery' }
                $usb
            )
            foreach ($one in $first) {
                $query = Get-CimQuery @one
                $ahead[(Get-PCQueryKey $query)] = Start-PCQuery $query $cancelAll.Token
            }
        }
        $remote = @{ ComputerName = $ComputerName; ScriptBlock = $script:UninstallEntryReader; SessionOption = $null }
        if ($result.Protocol -eq 'WinRM') {
            $remote.SessionOption = New-PSSessionOption -OpenTimeout ($TimeoutSeconds * 1000) -OperationTimeout 120000
            if (-not (Test-PCSpecsFaked 'Invoke-Command')) { $programs = Start-PCCommand 'Invoke-Command' $remote }
        }

        Invoke-Section General {
            $cs = Invoke-CimOnce Win32_ComputerSystem
            $os = Invoke-CimOnce Win32_OperatingSystem
            $bios = try { Invoke-Cim Win32_BIOS | Select-Object -First 1 } catch { $null }
            $product = try { Invoke-Cim Win32_ComputerSystemProduct | Select-Object -First 1 } catch { $null }
            $serial = if ($bios) { Get-CleanValue $bios.SerialNumber } else { Tr 'N/D' }
            # Lenovo puts the model's friendly name in Win32_ComputerSystemProduct.Version.
            $model = Get-CleanValue $cs.Model
            if ($product -and $cs.Manufacturer -match 'LENOVO' -and $product.Version) { $model = "$($product.Version) ($($cs.Model))" }
            if ($model -eq (Tr 'N/D')) {
                # Custom-built computers: the motherboard's model.
                $board = try { Invoke-Cim Win32_BaseBoard | Select-Object -First 1 } catch { $null }
                if ($board) { $model = Get-CleanValue "$($board.Product)" }
            }
            # Win32_ComputerSystem.UserName is empty for Remote Desktop sessions: the owners of explorer.exe instead.
            $user = "$($cs.UserName)"
            if (-not $user) {
                try {
                    $owners = Invoke-Cim Win32_Process -Filter "Name = 'explorer.exe'" | ForEach-Object {
                        $owner = Invoke-CimMethod -InputObject $_ -CimSession $session -MethodName GetOwner -ErrorAction Stop
                        if ($owner.User) { if ($owner.Domain) { "$($owner.Domain)\$($owner.User)" } else { $owner.User } }
                    }
                    $user = Join-Unique $owners
                }
                catch { $user = Tr 'N/D' }
                if ($user -eq (Tr 'N/D')) { $user = Tr 'Aucun utilisateur connecté' }
            }

            $bootText = Tr 'N/D'
            if ($os.LastBootUpTime) {
                $up = (Get-Date) - $os.LastBootUpTime
                $ago = if ($up.TotalDays -ge 1) { (Tr '{0} j {1} h') -f [int][math]::Floor($up.TotalDays), $up.Hours }
                       elseif ($up.TotalHours -ge 1) { '{0} h {1} min' -f [int][math]::Floor($up.TotalHours), $up.Minutes }
                       else { '{0} min' -f [int][math]::Floor($up.TotalMinutes) }
                $bootText = (Tr '{0} (il y a {1})') -f (Format-TextDate $os.LastBootUpTime), $ago
            }

            $enclosures = try { @(Invoke-Cim Win32_SystemEnclosure) } catch { @() }
            $mobile = Test-PCMobileChassis @($enclosures | ForEach-Object { $_.ChassisTypes }) $cs.PCSystemType

            $biosText = Tr 'N/D'
            if ($bios) {
                $biosVersion = Get-CleanValue $bios.SMBIOSBIOSVersion
                $biosText = if ($bios.ReleaseDate) { '{0} ({1})' -f $biosVersion, (Format-TextDate $bios.ReleaseDate -Day) } else { $biosVersion }
            }

            # A release this Repère doesn't know yet isn't an alert, as it may well be supported.
            $osName = $os.Caption -replace '^Microsoft\s+', ''
            $buildText = Format-PCBuildText $os.Version $os.BuildNumber
            $release = Get-WindowsRelease ([int]$os.BuildNumber) $osName
            if ($release -and -not $release.End) { $buildText += "`n$($release.Note)" }

            [pscustomobject]@{
                ComputerName = $cs.Name
                LoggedOnUser = $user
                Bios         = $biosText
                LastBoot     = $bootText
                UptimeDays   = if ($os.LastBootUpTime) { [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalDays, 1) } else { $null }
                Build        = [int]$os.BuildNumber
                SerialNumber = $serial
                OSType       = "Windows $($os.OSArchitecture)"
                SKU          = Get-CleanValue $cs.SystemSKUNumber
                OSName       = $osName
                BuildNumber  = $buildText
                Manufacturer = Get-CleanValue $cs.Manufacturer
                Model        = $model
                Mobile       = $mobile
            }
        }

        Invoke-Section Network {
            $ipv4 = '^\d{1,3}(\.\d{1,3}){3}$'
            $configs = @(Invoke-Cim Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = TRUE' |
                Where-Object { $_.IPAddress | Where-Object { $_ -match $ipv4 -and $_ -notlike '169.254.*' } })
            $cs = Invoke-CimOnce Win32_ComputerSystem

            # Each adapter's name, medium and link speed, by InterfaceIndex.
            $adapters = @{}
            try {
                foreach ($adapter in Invoke-Cim MSFT_NetAdapter -Namespace 'root\StandardCimv2') {
                    $medium = switch ([int]$adapter.NdisPhysicalMedium) {
                        14 { 'Ethernet' } 9 { 'Wi-Fi' } 10 { 'Bluetooth' } 8 { Tr 'Cellulaire' }
                        default { if ($adapter.Virtual) { Tr 'Virtuelle' } else { Tr 'Autre' } }
                    }
                    $adapters[[int]$adapter.InterfaceIndex] = [pscustomobject]@{
                        Name = $adapter.Name; Description = $adapter.InterfaceDescription; Medium = $medium
                        Speed = [double]$adapter.ReceiveLinkSpeed; Virtual = [bool]$adapter.Virtual
                    }
                }
            }
            catch {
                # Older systems: Win32_NetworkAdapter is less precise but always there.
                foreach ($adapter in Invoke-Cim Win32_NetworkAdapter -Filter 'NetEnabled = TRUE') {
                    $medium = if ($adapter.Name -match 'Wi-?Fi|Wireless|802\.11|WLAN') { 'Wi-Fi' }
                              elseif ($adapter.PhysicalAdapter) { 'Ethernet' } else { Tr 'Virtuelle' }
                    $adapters[[int]$adapter.InterfaceIndex] = [pscustomobject]@{
                        Name = $adapter.NetConnectionID; Description = $adapter.Name; Medium = $medium
                        Speed = [double]$adapter.Speed; Virtual = -not $adapter.PhysicalAdapter
                    }
                }
            }

            $formatSpeed = {
                param([double]$BitsPerSecond)
                if ($BitsPerSecond -le 0) { return $null }
                if ($BitsPerSecond -ge 1e9) { '{0:0.#} Gbit/s' -f ($BitsPerSecond / 1e9) } else { '{0:N0} Mbit/s' -f ($BitsPerSecond / 1e6) }
            }

            $isVirtual = {
                param($config)
                $a = $adapters[[int]$config.InterfaceIndex]
                Test-PCVirtualAdapter $(if ($a) { $a.Name }) $(if ($a) { $a.Description } else { $config.Description }) ([bool]($a -and $a.Virtual))
            }
            $split = Split-PCNetworkAdapter $configs $isVirtual { param($config) [bool]$config.DefaultIPGateway } { param($config) [int]$config.IPConnectionMetric }
            $primary = $split.Main
            $primaryAdapter = if ($primary) { $adapters[[int]$primary.InterfaceIndex] } else { $null }

            $line = {
                param($config)
                $ips = @($config.IPAddress | Where-Object { $_ -match $ipv4 })
                $adapter = $adapters[[int]$config.InterfaceIndex]
                $label = if ($adapter) { $adapter.Name } else { $config.Description }
                if ($config -eq $primary) { $ips -join ', ' } else { "$($ips -join ', ') ($label)" }
            }
            $ipLines = foreach ($config in $split.Listed) { & $line $config }
            $virtualLines = foreach ($config in $split.Virtual) { & $line $config }

            $adapterText = Tr 'N/D'
            $link = Tr 'N/D'
            if ($primary) {
                $adapterText = if ($primaryAdapter) { "$($primaryAdapter.Name) — $($primaryAdapter.Description)" } else { $primary.Description }
                if ($primaryAdapter) { $link = Join-Unique @($primaryAdapter.Medium, (& $formatSpeed $primaryAdapter.Speed)) ' · ' }
            }

            $fqdn = if ($cs.PartOfDomain -and $cs.DNSHostName) { "$($cs.DNSHostName).$($cs.Domain)" } else { $cs.DNSHostName }
            [pscustomobject]@{
                IPAddress = if ($ipLines) { @($ipLines) -join "`n" } else { Tr 'N/D' }
                VirtualIPAddress = if ($virtualLines) { @($virtualLines) -join "`n" } else { '' }
                Adapter   = $adapterText
                LinkType  = $link
                MAC       = if ($primary -and $primary.MACAddress) { $primary.MACAddress } else { Tr 'N/D' }
                DNS       = if ($primary) { Join-Unique ($primary.DNSServerSearchOrder) "`n" } else { Tr 'N/D' }
                FQDN      = if ($fqdn) { $fqdn } else { Tr 'N/D' }
                Domain    = if ($cs.PartOfDomain) { $cs.Domain } else { (Tr '{0} (groupe de travail)') -f $cs.Domain }
            }
        }

        Invoke-Section Processor {
            $cpus = @(Invoke-Cim @processor)
            if (-not $cpus.Count) { throw (Tr 'aucun processeur retourné.') }
            $first = $cpus[0]
            $cores = ($cpus | Measure-Object NumberOfCores -Sum).Sum
            $threads = ($cpus | Measure-Object NumberOfLogicalProcessors -Sum).Sum
            $architecture = switch ($first.Architecture) { 0 { 'x86' } 5 { 'ARM' } 9 { 'x64' } 12 { 'ARM64' } default { (Tr 'Inconnue ({0})') -f $first.Architecture } }
            $l3 = ($cpus | Measure-Object L3CacheSize -Sum).Sum
            # Only what the other rows don't say.
            $extra = @()
            if ($cpus.Count -gt 1) { $extra += ((Tr 'Sockets : {0}') -f $cpus.Count) }
            if ($first.CurrentClockSpeed -and $first.CurrentClockSpeed -ne $first.MaxClockSpeed) { $extra += ((Tr 'Actuelle : {0:N2} GHz') -f ($first.CurrentClockSpeed / 1000)) }
            $model = Format-PCCpuName $first.Name ([bool]$first.MaxClockSpeed)
            [pscustomobject]@{
                Name         = $model
                Vendor       = Get-PCCpuVendor $first.Manufacturer $model
                Architecture = $architecture
                Cores        = "$cores / $threads"
                BaseClock    = if ($first.MaxClockSpeed) { '{0:N2} GHz' -f ($first.MaxClockSpeed / 1000) } else { Tr 'N/D' }
                L3Cache      = if ($l3 -gt 0) { if ($l3 -ge 1024) { (Tr '{0:N0} Mo') -f ($l3 / 1024) } else { (Tr '{0} Ko') -f $l3 } } else { Tr 'N/D' }
                Extra        = if ($extra) { $extra -join ' · ' }
            }
        }

        Invoke-Section Memory {
            $modules = @(Invoke-Cim Win32_PhysicalMemory)
            if (-not $modules.Count) { throw (Tr 'aucun module mémoire retourné.') }
            $total = ($modules | Measure-Object Capacity -Sum).Sum
            $typeNames = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 34 = 'DDR5'; 28 = 'LPDDR2'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 35 = 'LPDDR5' }
            $types = $modules | ForEach-Object {
                $type = [int]$_.SMBIOSMemoryType
                if ($typeNames.ContainsKey($type)) { $typeNames[$type] } elseif ($type -in 0, 2) { $null } else { "Type $type" }
            }
            $speeds = $modules | ForEach-Object { if ($_.ConfiguredClockSpeed) { $_.ConfiguredClockSpeed } else { $_.Speed } } | Where-Object { $_ }
            $layout = ($modules | Group-Object Capacity | ForEach-Object { "$($_.Count) × $(Format-Byte ([double]$_.Name))" }) -join ' + '
            $made = ConvertTo-PCMemory $modules
            [pscustomobject]@{
                Total    = Format-Byte $total
                Speed    = if ($speeds) { "$(Join-Unique $speeds ' / ') MT/s" } else { Tr 'N/D' }
                Type     = Join-Unique $types
                Physical = $layout
                Maker    = $made.Maker
                Part     = $made.Part
            }
        }

        Invoke-Section Disk {
            $storage = 'root\Microsoft\Windows\Storage'
            $systemDrive = (Invoke-CimOnce Win32_OperatingSystem).SystemDrive

            $volumes = @(Invoke-Cim Win32_LogicalDisk -Filter 'DriveType = 3' | Sort-Object DeviceID | ForEach-Object {
                $size = [double]$_.Size
                $free = [double]$_.FreeSpace
                $percent = if ($size -gt 0) { [math]::Round((($size - $free) / $size) * 100) } else { 0 }
                [pscustomobject]@{
                    Drive       = $_.DeviceID
                    Label       = "$($_.VolumeName)"
                    IsSystem    = $_.DeviceID -eq $systemDrive
                    Size        = $size
                    Free        = $free
                    UsedPercent = $percent
                    Text        = (Tr '{0} / {1} · {2} libres ({3} %)') -f (Format-Byte ($size - $free)), (Format-Byte $size), (Format-Byte $free), $percent
                }
            })

            $mediaTypes = @{ 3 = 'HDD'; 4 = 'SSD'; 5 = 'SCM' }
            $busTypes = @{ 3 = 'ATA'; 7 = 'USB'; 8 = 'RAID'; 10 = 'SAS'; 11 = 'SATA'; 17 = 'NVMe'; 16 = 'Storage Spaces' }
            $drives = @()
            $diskOfVolume = @{}
            try {
                foreach ($partition in Invoke-Cim MSFT_Partition -Namespace $storage) {
                    $letter = "$($partition.DriveLetter)".Trim([char]0, ' ')
                    if ($letter) { $diskOfVolume["$($letter):"] = "$($partition.DiskNumber)" }
                }
                $drives = @(Invoke-Cim MSFT_PhysicalDisk -Namespace $storage | ForEach-Object {
                    [pscustomobject]@{
                        Number = "$($_.DeviceId)"
                        Model  = "$($_.FriendlyName)".Trim()
                        Size   = [double]$_.Size
                        Tech   = Join-Unique @($mediaTypes[[int]$_.MediaType], $busTypes[[int]$_.BusType]) ' '
                    }
                })
            }
            catch { $drives = @() }
            if (-not $drives.Count) {
                # Storage namespace unavailable (old Windows, rights): the disks, without their volumes.
                $drives = @(Invoke-Cim Win32_DiskDrive | ForEach-Object {
                    [pscustomobject]@{ Number = "$($_.Index)"; Model = "$($_.Model)".Trim(); Size = [double]$_.Size; Tech = Get-CleanValue $_.InterfaceType }
                })
            }
            if (-not $drives.Count -and -not $volumes.Count) { throw (Tr 'aucun disque retourné.') }

            $drives = @($drives | ForEach-Object {
                $number = $_.Number
                $onDisk = @($volumes | Where-Object { $diskOfVolume[$_.Drive] -eq $number })
                $_ | Add-Member -NotePropertyMembers @{
                    Volumes  = $onDisk
                    IsSystem = [bool]($onDisk | Where-Object IsSystem)
                    SizeText = Format-Byte $_.Size
                } -PassThru
            } | Sort-Object @{ Expression = { -not $_.IsSystem } }, @{ Expression = { [int]$_.Number } })

            $orphans = @($volumes | Where-Object { -not $diskOfVolume.ContainsKey($_.Drive) })
            if ($orphans.Count) {
                $drives += [pscustomobject]@{
                    Number = ''; Model = 'Volumes'; Size = 0; Tech = ''; Volumes = $orphans
                    IsSystem = [bool]($orphans | Where-Object IsSystem); SizeText = ''
                }
            }

            $size = ($volumes | Measure-Object Size -Sum).Sum
            $free = ($volumes | Measure-Object Free -Sum).Sum
            $details = foreach ($drive in $drives) {
                $flags = Join-Unique @($drive.Tech, $(if ($drive.IsSystem) { Tr 'système' })) ', '
                $head = if ($drive.SizeText) { "$($drive.Model) — $($drive.SizeText)" } else { $drive.Model }
                if ($flags -ne (Tr 'N/D')) { $head += " ($flags)" }
                $head
                foreach ($volume in $drive.Volumes) { "  $($volume.Drive) $($volume.Text)" }
            }

            [pscustomobject]@{
                Drives    = $drives
                DiskCount = @($drives | Where-Object Number).Count
                Storage   = if ($size -gt 0) { (Tr '{0} (utilisé {1} / libre {2})') -f (Format-Byte $size), (Format-Byte ($size - $free)), (Format-Byte $free) } else { Tr 'N/D' }
                Details   = $details -join "`n"
            }
        }

        Invoke-Section Monitor {
            # As their EDID tells Windows. The preferred mode is the screen's native resolution. A monitor no longer
            # connected isn't Active.
            $wmi = 'root\wmi'
            $ids = @(Invoke-Cim WmiMonitorID -Namespace $wmi | Where-Object { $_.Active -ne $false })
            # One class that can't be read only leaves its values N/D.
            $byInstance = {
                param([string]$Class)
                $table = @{}
                try { foreach ($item in @(Invoke-Cim $Class -Namespace $wmi)) { $table["$($item.InstanceName)"] = $item } } catch { Write-Verbose "$($Class) : $_" }
                $table
            }
            $sizes = & $byInstance WmiMonitorBasicDisplayParams
            $modes = & $byInstance WmiMonitorListedSupportedSourceModes
            $links = & $byInstance WmiMonitorConnectionParams
            # EDID text: UTF-16 codes, padded with zeros.
            $decode = { param($Codes) (-join @($Codes | Where-Object { $_ } | ForEach-Object { [char][int]$_ })).Trim() }
            # PNP codes; one that isn't here shows as it is.
            $makers = @{
                ACI = 'Asus'; ACR = 'Acer'; AOC = 'AOC'; APP = 'Apple'; AUO = 'AU Optronics'; AUS = 'Asus'; BNQ = 'BenQ'; BOE = 'BOE'
                CMN = 'Innolux'; CMO = 'Chi Mei'; DEL = 'Dell'; ENC = 'Eizo'; FUS = 'Fujitsu'; GBT = 'Gigabyte'; GSM = 'LG'; HKC = 'HKC'
                HPN = 'HP'; HSD = 'HannStar'; HWP = 'HP'; IVM = 'Iiyama'; IVO = 'InfoVision'; LEN = 'Lenovo'; LGD = 'LG Display'
                MEI = 'Panasonic'; MSI = 'MSI'; NEC = 'NEC'; PHL = 'Philips'; SAM = 'Samsung'; SDC = 'Samsung Display'; SHP = 'Sharp'
                SNY = 'Sony'; VSC = 'ViewSonic'
            }
            $monitors = @(foreach ($id in $ids) {
                $instance = "$($id.InstanceName)"
                $code = & $decode $id.ManufacturerName
                $maker = if ($makers.ContainsKey($code)) { $makers[$code] } elseif ($code) { $code } else { Tr 'N/D' }
                # 6, 11 and 13 (and the internal flag, 0x80000000) are a laptop's own screen.
                $technology = if ($links.ContainsKey($instance)) { [int64]$links[$instance].VideoOutputTechnology } else { -1 }
                $internal = $technology -in 6, 11, 13, 2147483648
                $connection = if ($internal) { Tr 'Intégré' }
                              else { switch ($technology) { 0 { 'VGA' } 4 { 'DVI' } 5 { 'HDMI' } 10 { 'DisplayPort' } 12 { 'UDI' } 15 { 'Miracast' } 16 { Tr 'Indirect (USB)' } default { '' } } }
                # A laptop's own screen often has no name: its product code.
                $friendly = & $decode $id.UserFriendlyName
                $model = if ($friendly) { $friendly } else { & $decode $id.ProductCodeID }
                $name = if ($maker -eq (Tr 'N/D') -or $model -like "$maker*") { $model } else { "$maker $model".Trim() }
                $size = Tr 'N/D'
                if ($sizes.ContainsKey($instance)) {
                    # In whole centimeters: the diagonal is close, not exact (15,6 po reads as about 15).
                    $width = [double]$sizes[$instance].MaxHorizontalImageSize
                    $height = [double]$sizes[$instance].MaxVerticalImageSize
                    if ($width -gt 0 -and $height -gt 0) { $size = (Tr '≈ {0:N0} po ({1} × {2} cm)') -f ([Math]::Sqrt($width * $width + $height * $height) / 2.54), $width, $height }
                }
                $resolution = Tr 'N/D'
                if ($modes.ContainsKey($instance)) {
                    $list = @($modes[$instance].MonitorSourceModes)
                    $index = [int]$modes[$instance].PreferredMonitorSourceModeIndex
                    if ($index -ge 0 -and $index -lt $list.Count) { $resolution = '{0} × {1}' -f $list[$index].HorizontalActivePixels, $list[$index].VerticalActivePixels }
                }
                [pscustomobject]@{
                    Instance     = $instance
                    Name         = $name
                    Manufacturer = $maker
                    Model        = if ($model) { $model } else { Tr 'N/D' }
                    Serial       = Get-CleanValue (& $decode $id.SerialNumberID)
                    Size         = $size
                    Resolution   = $resolution
                    Connection   = $connection
                    Internal     = $internal
                }
            })
            $monitors = @($monitors | Sort-Object @{ Expression = { -not $_.Internal } }, Instance)
            $details = foreach ($monitor in $monitors) {
                if ($monitor.Connection) { "$($monitor.Name) — $($monitor.Connection)" } else { $monitor.Name }
                '  ' + ((Tr 'Taille : {0}') -f $monitor.Size)
                '  ' + ((Tr 'Résolution native : {0}') -f $monitor.Resolution)
                '  ' + ((Tr 'Numéro de série : {0}') -f $monitor.Serial)
            }
            [pscustomobject]@{
                Monitors = $monitors
                Count    = switch ($monitors.Count) { 0 { Tr 'Aucun écran détecté' } 1 { Tr '1 écran' } default { (Tr '{0} écrans') -f $monitors.Count } }
                Details  = if ($monitors.Count) { $details -join "`n" } else { Tr 'Aucun' }
            }
        }

        Invoke-Section Battery {
            $batteries = @(Invoke-Cim Win32_Battery)
            if (-not $batteries.Count) {
                return [pscustomobject]@{ Present = $false; Capacity = Tr 'Aucune batterie'; Health = Tr 'N/D'; HealthPercent = $null; PowerStatus = Tr 'Secteur'; Cycles = Tr 'N/D' }
            }
            $statuses = @{
                1 = Tr 'Sur batterie'; 2 = Tr 'Secteur'; 3 = Tr 'Chargée'; 4 = Tr 'Faible'; 5 = Tr 'Critique'; 6 = Tr 'En charge'
                7 = Tr 'En charge (élevée)'; 8 = Tr 'En charge (faible)'; 9 = Tr 'En charge (critique)'; 11 = Tr 'Partiellement chargée'
            }
            $battery = $batteries[0]
            # Each class on its own: one the firmware doesn't support leaves the others.
            $full = try { @(Invoke-Cim BatteryFullChargedCapacity -Namespace 'root\wmi') } catch { @() }
            $static = try { @(Invoke-Cim BatteryStaticData -Namespace 'root\wmi') } catch { @() }
            $portable = try { @(Invoke-Cim Win32_PortableBattery) } catch { @() }
            $health = ConvertTo-PCBatteryHealth $full $static $portable
            # Many firmwares report 0 or 0xFFFFFFFF when they don't count cycles.
            $counts = try { @(Invoke-Cim BatteryCycleCount -Namespace 'root\wmi') } catch { @() }
            $count = $counts | Where-Object { $_ -and $_.CycleCount -gt 0 -and $_.CycleCount -lt 100000 } | Select-Object -First 1
            $cycles = if ($count) { "$($count.CycleCount)" } else { Tr 'N/D' }
            [pscustomobject]@{
                Present       = $true
                Capacity      = (Tr '{0} %') -f $battery.EstimatedChargeRemaining
                Health        = $health.Text
                HealthPercent = $health.Percent
                PowerStatus   = if ($statuses.ContainsKey([int]$battery.BatteryStatus)) { $statuses[[int]$battery.BatteryStatus] } else { (Tr 'Statut {0}') -f $battery.BatteryStatus }
                Cycles        = $cycles
            }
        }

        Invoke-Section Dock {
            # The driver is asked of the device itself: the class of signed drivers would be listed whole, which takes
            # seconds.
            $devices = @(Invoke-Cim @usb)
            ConvertTo-PCDock $devices {
                param($Device)
                $keys = [string[]]@('DEVPKEY_Device_DriverVersion', 'DEVPKEY_Device_DriverProvider')
                $answer = Invoke-CimMethod -InputObject $Device -CimSession $session -MethodName GetDeviceProperties -Arguments @{ devicePropertyKeys = $keys } -OperationTimeoutSec $TimeoutSeconds -ErrorAction Stop
                $properties = @{}
                foreach ($property in @($answer.deviceProperties)) { if ($property) { $properties["$($property.KeyName)"] = "$($property.Data)".Trim() } }
                @{ Version = $properties['DEVPKEY_Device_DriverVersion']; Provider = $properties['DEVPKEY_Device_DriverProvider'] }
            }
        }

        Invoke-Section Software {
            # In one call when WinRM answers, or here for this computer. Otherwise, or when PowerShell's remoting is
            # refused, through StdRegProv, which works over DCOM too: a few hundred calls, so seconds.
            $entries = $null
            if ($result.Protocol -eq 'Local') {
                $entries = @(& $script:UninstallEntryReader)
                $result.SoftwareVia = 'Local'
            }
            elseif ($result.Protocol -eq 'WinRM') {
                try {
                    $entries = @(if ($programs) { Receive-PCCommand $programs } else { Invoke-Command @remote -ErrorAction Stop })
                    $result.SoftwareVia = 'WinRM'
                }
                catch { Write-Verbose "Software read through the remote registry ($ComputerName): $_" }
            }
            if ($null -eq $entries) {
                $result.SoftwareVia = 'Registry'
                if (-not (Test-PCSpecsFaked 'Invoke-CimMethod')) {
                    $registryPool = [runspacefactory]::CreateRunspacePool(1, $script:PCRegistryRunspaces, (New-PCSpecsSessionState), $Host)
                    $registryPool.Open()
                }
                $entries = @(Read-PCRegistryProgram $session $TimeoutSeconds $registryPool)
            }
            ConvertTo-PCSoftware $entries
        }
    }
    finally {
        # What's still asked first: closing the session would wait for it.
        $cancelAll.Cancel()
        foreach ($started in $ahead.Values) { if ($started.Answers) { $started.Answers.Dispose() } }
        if ($programs) { Stop-PCCommand $programs }
        # On another thread, as closing it waits for the calls under way.
        if ($registryPool) { $null = [System.Threading.Tasks.Task]::Run([Action]$registryPool.Dispose) }
        if ($session) {
            Remove-CimSession $session -ErrorAction SilentlyContinue
            # The check's comes from another runspace, where Remove-CimSession doesn't close it.
            if ($session -is [System.IDisposable]) { $session.Dispose() }
        }
    }

    $result.Alerts = @(Get-PCSpecAlert $result)
    [pscustomobject]$result
}

function Get-SccmSpecRow($Inventory, [string]$Name) {
    $section = if ($Inventory) { $Inventory[$Name] }
    if ($section -and $section.Read) { @($section.Rows | Where-Object { $_ }) } else { @() }
}

function Get-SccmSpecFailure($Inventory, [string[]]$Name) {
    # The first one's. Never '' for one that wasn't read: the callers take an empty reason for a section read.
    foreach ($key in $Name) {
        $section = if ($Inventory) { $Inventory[$key] }
        if (-not $section) { return Tr "SCCM n'a pas été lu" }
        if (-not $section.Read) { return Get-SccmSectionReason $section }
    }
}

function Get-SccmSectionReason($Section) {
    $reason = [string]$Section.Reason
    if ($reason) { $reason } else { Tr "SCCM n'a pas dit pourquoi" }
}

function Get-SccmSpecText($Value) {
    # A list, or a text with commas.
    foreach ($item in @($Value)) { foreach ($part in ("$item" -split ',')) { if ($part.Trim()) { $part.Trim() } } }
}

function ConvertFrom-SccmInventory($Read, [string]$Query) {
    # SCCM's inventory ($Read: Get-SccmSpec's) in Get-PCSpec's shape. ScanFailure: why the scan's date couldn't be read.
    # Candidates: how many records may be this computer. Latest, LatestSkipped (Empty or Unread) and HasRows: whether
    # the record read is the latest, what the newer ones were, and whether it has any row. Doubtful: the record may not
    # be this computer's. Missing: the sections the inventory doesn't have. No « not restarted » alert, which the
    # inventory's age would make wrong. Strict, as Get-PCSpec: what SCCM doesn't give as expected fails its section, not
    # the window later.
    Set-StrictMode -Version Latest
    $inventory = $Read.Inventory
    $na = Tr 'N/D'
    $result = [ordered]@{
        Query = $Query; Timestamp = Get-Date; Reachable = $true; Errors = [ordered]@{}; Alerts = @()
        General = $null; Network = $null; Processor = $null; Memory = $null; Disk = $null; Monitor = $null; Battery = $null; Dock = $null; Software = $null
        Timings = [ordered]@{}; Protocol = $null; SoftwareVia = $null
        Source = 'SCCM'; ScanDate = $null; ScanFailure = ''; Candidates = [int]$Read.Count; Latest = $Read['Latest'] -ne $false; LatestSkipped = "$($Read['LatestSkipped'])"; HasRows = $Read['HasRows'] -ne $false; Doubtful = $Read.Answer -eq 'Ambiguous'
        Missing = [System.Collections.Generic.List[string]]::new()
    }
    foreach ($key in 'Monitor', 'Battery', 'Dock') { $result.Missing.Add($key) }
    $first = { param($name) Get-SccmSpecRow $inventory $name | Select-Object -First 1 }
    $scan = & $first 'Scan'
    if ($scan -and $scan.LastHardwareScan -is [datetime]) { $result.ScanDate = $scan.LastHardwareScan }
    $scanRead = if ($inventory) { $inventory['Scan'] }
    if ($scanRead -and -not $scanRead.Read) { $result.ScanFailure = Get-SccmSectionReason $scanRead }
    $section = {
        param([string]$Key, [string[]]$Classes, [scriptblock]$Make)
        $failure = Get-SccmSpecFailure $inventory $Classes
        if ($failure) { $result.Errors[$Key] = $failure; return }
        if (-not @($Classes | Where-Object { @(Get-SccmSpecRow $inventory $_).Count }).Count) { $result.Missing.Add($Key); return }
        try { $result[$Key] = & $Make }
        catch { $result.Errors[$Key] = $_.Exception.Message.Trim() }
    }
    $system = & $first 'System'

    & $section 'General' @('System', 'Bios', 'Windows') {
        $bios = & $first 'Bios'
        $os = & $first 'Windows'
        $osName = if ($os -and $os.Caption) { "$($os.Caption)" -replace '^Microsoft\s+', '' } else { $na }
        $build = if ($os) { [int]"$($os.BuildNumber)" } else { 0 }
        $buildText = if ($os -and $os.BuildNumber) { (Format-PCBuildText $os.Version $os.BuildNumber) } else { $na }
        $release = Get-WindowsRelease $build $osName
        if ($release -and -not $release.End) { $buildText += "`n$($release.Note)" }
        $biosText = $na
        if ($bios) {
            $version = Get-CleanValue $bios.SMBIOSBIOSVersion
            $biosText = if ($bios.ReleaseDate -is [datetime]) { '{0} ({1})' -f $version, (Format-TextDate $bios.ReleaseDate -Day) } else { $version }
        }
        $user = if ($system -and $system.UserName) { "$($system.UserName)" } else { Tr 'Aucun au dernier inventaire' }
        [pscustomobject]@{
            ComputerName = if ($system -and $system.Name) { "$($system.Name)" } else { $Query }
            LoggedOnUser = $user
            Bios         = $biosText
            LastBoot     = if ($os -and $os.LastBootUpTime -is [datetime]) { Format-TextDate $os.LastBootUpTime } else { $na }
            UptimeDays   = $null
            Build        = $build
            SerialNumber = if ($bios) { Get-CleanValue $bios.SerialNumber } else { $na }
            OSType       = if ($os -and $os.OSArchitecture) { "Windows $($os.OSArchitecture)" } else { $na }
            SKU          = $na
            OSName       = $osName
            BuildNumber  = $buildText
            Manufacturer = if ($system) { Get-CleanValue $system.Manufacturer } else { $na }
            Model        = if ($system) { Get-CleanValue $system.Model } else { $na }
            # SCCM's inventory doesn't say by default whether it's a laptop.
            Mobile       = $null
        }
    }

    & $section 'Network' @('Network') {
        $ipv4 = '^\d{1,3}(\.\d{1,3}){3}$'
        $enabled = { param($row) "$($row.IPEnabled)" -in '1', 'True' }
        $addresses = { param($row) @(Get-SccmSpecText $row.IPAddress | Where-Object { $_ -match $ipv4 -and $_ -notlike '169.254.*' }) }
        $configs = @(Get-SccmSpecRow $inventory 'Network' | Where-Object { (& $enabled $_) -and @(& $addresses $_).Count })
        # The description is all the inventory says of an adapter.
        $isVirtual = { param($row) Test-PCVirtualAdapter '' "$($row.Description)" $false }
        $split = Split-PCNetworkAdapter $configs $isVirtual { param($row) [bool]@(Get-SccmSpecText $row.DefaultIPGateway).Count } { param($row) [int]"$($row.Index)" }
        $primary = $split.Main
        $line = {
            param($config)
            $ips = (& $addresses $config) -join ', '
            if ($config -eq $primary) { $ips } else { "$ips ($($config.Description))" }
        }
        $lines = foreach ($config in $split.Listed) { & $line $config }
        $virtualLines = foreach ($config in $split.Virtual) { & $line $config }
        $domain = if ($system -and $system.Domain) { "$($system.Domain)" }
        [pscustomobject]@{
            IPAddress = if ($lines) { @($lines) -join "`n" } else { $na }
            VirtualIPAddress = if ($virtualLines) { @($virtualLines) -join "`n" } else { '' }
            Adapter   = if ($primary -and $primary.Description) { "$($primary.Description)" } else { $na }
            LinkType  = $na
            MAC       = if ($primary -and $primary.MACAddress) { "$($primary.MACAddress)" } else { $na }
            DNS       = if ($primary) { Join-Unique @(Get-SccmSpecText $primary.DNSServerSearchOrder) "`n" } else { $na }
            FQDN      = if ($system -and $system.Name -and $domain) { "$($system.Name).$domain" } else { $na }
            Domain    = if ($domain) { $domain } else { $na }
        }
    }

    & $section 'Processor' @('Processor') {
        $cpus = @(Get-SccmSpecRow $inventory 'Processor')
        $first = $cpus[0]
        $cores = ($cpus | ForEach-Object { [int]"$($_.NumberOfCores)" } | Measure-Object -Sum).Sum
        $threads = ($cpus | ForEach-Object { [int]"$($_.NumberOfLogicalProcessors)" } | Measure-Object -Sum).Sum
        $clock = [int]"$($first.MaxClockSpeed)"
        $value = { param($Row, [string]$Name) if ($Row) { $property = $Row.PSObject.Properties[$Name]; if ($property) { "$($property.Value)" } } }
        $code = & $value $first 'Architecture'
        $architecture = if (-not $code) { $na } else { switch ($code) { '0' { 'x86' } '5' { 'ARM' } '9' { 'x64' } '12' { 'ARM64' } default { (Tr 'Inconnue ({0})') -f $code } } }
        # A site's PROCESSOR class may only have AddressWidth: SystemType (« ARM64-based PC ») then tells ARM apart.
        $width = & $value $first 'AddressWidth'
        if (-not $code -and $width -in '32', '64') {
            $type = & $value $system 'SystemType'
            $architecture = if ($type -match '^ARM') { if ($width -eq '64') { 'ARM64' } else { 'ARM' } }
                            elseif ($type) { if ($width -eq '64') { 'x64' } else { 'x86' } }
                            else { (Tr '{0} bits') -f $width }
        }
        $model = Format-PCCpuName "$($first.Name)" ([bool]$clock)
        [pscustomobject]@{
            Name         = $model
            Vendor       = Get-PCCpuVendor $first.Manufacturer $model
            Architecture = $architecture
            Cores        = "$cores / $threads"
            BaseClock    = if ($clock) { '{0:N2} GHz' -f ($clock / 1000) } else { $na }
            L3Cache      = $na
            Extra        = if ($cpus.Count -gt 1) { (Tr 'Sockets : {0}') -f $cpus.Count }
        }
    }

    # The modules only when the site collects them: their absence is no error.
    & $section 'Memory' @('Memory') {
        $total = (& $first 'Memory').TotalPhysicalMemory
        # SCCM gives the total in KB, each module's capacity in MB.
        $modules = @(Get-SccmSpecRow $inventory 'Module')
        $typeNames = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4' }
        $types = $modules | ForEach-Object { $type = [int]"$($_.MemoryType)"; if ($typeNames.ContainsKey($type)) { $typeNames[$type] } }
        $speeds = $modules | ForEach-Object { $_.Speed } | Where-Object { $_ }
        $made = ConvertTo-PCMemory $modules
        [pscustomobject]@{
            Total    = if ($total) { Format-Byte ([double]$total * 1KB) } else { $na }
            Speed    = if ($speeds) { "$(Join-Unique $speeds ' / ') MT/s" } else { $na }
            Type     = Join-Unique $types
            Physical = if ($modules.Count) { ($modules | Group-Object { [double]"$($_.Capacity)" } | ForEach-Object { "$($_.Count) × $(Format-Byte ([double]$_.Name * 1MB))" }) -join ' + ' } else { $na }
            Maker    = $made.Maker
            Part     = $made.Part
        }
    }

    & $section 'Disk' @('Disk', 'Volume') {
        # Sizes in MB. SCCM doesn't say which volume is on which disk: on the disk when there's only one, else apart.
        $volumes = @(Get-SccmSpecRow $inventory 'Volume' | Where-Object { "$($_.DriveType)" -eq '3' } | Sort-Object { "$($_.DeviceID)" } | ForEach-Object {
            $size = [double]"$($_.Size)" * 1MB
            $free = [double]"$($_.FreeSpace)" * 1MB
            $percent = if ($size -gt 0) { [math]::Round((($size - $free) / $size) * 100) } else { 0 }
            [pscustomobject]@{
                Drive = "$($_.DeviceID)"; Label = "$($_.VolumeName)"; IsSystem = $false; Size = $size; Free = $free; UsedPercent = $percent
                Text  = (Tr '{0} / {1} · {2} libres ({3} %)') -f (Format-Byte ($size - $free)), (Format-Byte $size), (Format-Byte $free), $percent
            }
        })
        $disks = @(Get-SccmSpecRow $inventory 'Disk' | Sort-Object { [int]"$($_.Index)" })
        $apart = $disks.Count -ne 1
        $drives = @(foreach ($disk in $disks) {
                $size = [double]"$($disk.Size)" * 1MB
                [pscustomobject]@{
                    Number = "$($disk.Index)"; Model = "$($disk.Model)".Trim(); Size = $size; Tech = Get-CleanValue $disk.InterfaceType
                    Volumes = $(if ($apart) { @() } else { $volumes }); IsSystem = $false; SizeText = Format-Byte $size; VolumesApart = $apart
                }
            })
        if ($apart -and $volumes.Count) {
            $drives += [pscustomobject]@{ Number = ''; Model = 'Volumes'; Size = 0; Tech = ''; Volumes = $volumes; IsSystem = $false; SizeText = ''; VolumesApart = $false }
        }
        $size = ($volumes | Measure-Object Size -Sum).Sum
        $free = ($volumes | Measure-Object Free -Sum).Sum
        $details = foreach ($drive in $drives) {
            $head = if ($drive.SizeText) { "$($drive.Model) — $($drive.SizeText)" } else { $drive.Model }
            if ($drive.Tech -and $drive.Tech -ne $na) { $head += " ($($drive.Tech))" }
            $head
            foreach ($volume in $drive.Volumes) { "  $($volume.Drive) $($volume.Text)" }
        }
        [pscustomobject]@{
            Drives    = $drives
            DiskCount = @($drives | Where-Object Number).Count
            Storage   = if ($size -gt 0) { (Tr '{0} (utilisé {1} / libre {2})') -f (Format-Byte $size), (Format-Byte ($size - $free)), (Format-Byte $free) } else { $na }
            Details   = $details -join "`n"
        }
    }

    & $section 'Software' @('Program', 'Program64') {
        $entries = foreach ($row in @(Get-SccmSpecRow $inventory 'Program') + @(Get-SccmSpecRow $inventory 'Program64')) {
            [pscustomobject]@{ Scope = 'Computer'; DisplayName = "$($row.DisplayName)"; DisplayVersion = "$($row.Version)"; Publisher = "$($row.Publisher)"; InstallDate = "$($row.InstallDate)"; SystemComponent = $null; ParentKeyName = $null }
        }
        ConvertTo-PCSoftware $entries
    }

    $specs = [pscustomobject]$result
    $date = if ($specs.ScanDate) { Format-TextDate $specs.ScanDate -Day }
    $specs.Alerts = @(Get-PCSpecAlert $specs | ForEach-Object {
            if ($date) { $_.Message = '{0} {1}' -f $_.Message, ((Tr '(inventaire du {0})') -f $date) }
            $_
        })
    $specs
}

function Get-SccmRecordNote($Specs) {
    # What to say when the record read may not be this computer's.
    $more = { param($name) if ($Specs.PSObject.Properties[$name]) { $Specs.$name } }
    if ($Specs.Candidates -gt 1) {
        if ((& $more 'Latest') -eq $false) {
            # The first record that failed, after newer ones read and empty.
            if ((& $more 'HasRows') -eq $false) { return (Tr '{0} fiches SCCM à ce nom ; les plus récentes sont vides, et celle-ci n''a été lue qu''en partie.') -f $Specs.Candidates }
            # A newer one not read in full isn't known empty: it may well be the one with the inventory.
            if ((& $more 'LatestSkipped') -eq 'Unread') { return (Tr '{0} fiches SCCM à ce nom ; celle-ci est plus ancienne, car une plus récente n''a pas pu être lue.') -f $Specs.Candidates }
            return (Tr '{0} fiches SCCM à ce nom ; celle-ci est la plus récente avec un inventaire.') -f $Specs.Candidates
        }
        return (Tr '{0} fiches SCCM à ce nom ; celle-ci est la plus récente.') -f $Specs.Candidates
    }
    if (& $more 'Doubtful') { Tr "Cette fiche SCCM n'est peut-être pas celle de cet ordinateur." }
}

function Get-SccmScanAge($ScanDate, [int]$Days, [datetime]$Now = (Get-Date)) {
    # warn once two inventories are missed ($Days: how often the site inventories computers), crit after four or without
    # a date.
    if ($Days -lt 1) { $Days = 7 }
    if ($ScanDate -isnot [datetime]) { return @{ Level = 'crit'; Days = $null; Text = '' } }
    $age = [int][math]::Floor(($Now - $ScanDate).TotalDays)
    if ($age -lt 0) { $age = 0 }
    $level = if ($age -gt 4 * $Days) { 'crit' } elseif ($age -gt 2 * $Days) { 'warn' } else { 'info' }
    $text = switch ($age) { 0 { Tr "aujourd'hui" } 1 { Tr 'hier' } default { (Tr 'il y a {0} jours') -f $age } }
    @{ Level = $level; Days = $age; Text = $text }
}

function Get-PCSpecSource($Specs) {
    # Live for one made before Repère said it (an export read back).
    $source = if ($Specs -is [System.Collections.IDictionary]) { $Specs['Source'] } elseif ($Specs) { $property = $Specs.PSObject.Properties['Source']; if ($property) { $property.Value } }
    if ($source) { [string]$source } else { 'Live' }
}

# Each Windows build's end of servicing (Home and Pro, then Enterprise and Education), from
# learn.microsoft.com/windows/release-health: to update when new versions ship. tools\New-RepereRelease.ps1 warns when
# the newest's end for Pro is less than a year away, a sign that a newer release is missing. Esu: Extended Security
# Updates, which Repère can't see.
$script:WindowsReleases = @{
    19044 = @{ Name = 'Windows 10 21H2'; Pro = [datetime]'2023-06-13'; Ent = [datetime]'2024-06-11' }
    19045 = @{ Name = 'Windows 10 22H2'; Pro = [datetime]'2025-10-14'; Ent = [datetime]'2025-10-14'; Esu = $true }
    22000 = @{ Name = 'Windows 11 21H2'; Pro = [datetime]'2023-10-10'; Ent = [datetime]'2024-10-08' }
    22621 = @{ Name = 'Windows 11 22H2'; Pro = [datetime]'2024-10-08'; Ent = [datetime]'2025-10-14' }
    22631 = @{ Name = 'Windows 11 23H2'; Pro = [datetime]'2025-11-11'; Ent = [datetime]'2026-11-10' }
    26100 = @{ Name = 'Windows 11 24H2'; Pro = [datetime]'2026-10-13'; Ent = [datetime]'2027-10-12' }
    26200 = @{ Name = 'Windows 11 25H2'; Pro = [datetime]'2027-10-12'; Ent = [datetime]'2028-10-10' }
    26300 = @{ Name = 'Windows 11 26H2'; Pro = [datetime]'2028-10-10'; Ent = [datetime]'2029-10-09' }
    28000 = @{ Name = 'Windows 11 26H1'; Pro = [datetime]'2028-03-14'; Ent = [datetime]'2029-03-13' }
}

function Get-WindowsRelease([int]$Build, [string]$OSName) {
    # $null for LTSC and servers, whose support follows other rules, and for a build between the table's that it doesn't
    # know. Older Windows 10 builds have all reached their end. A build newer than the table's is named by its build,
    # with no End: it isn't said out of support.
    if ($OSName -match 'LTSC|LTSB|Server' -or $Build -le 0) { return $null }
    $release = $script:WindowsReleases[$Build]
    if ($release) {
        $end = if ($OSName -match 'Enterprise|Education|Entreprise|Éducation') { $release.Ent } else { $release.Pro }
        $note = if ($release['Esu']) { Tr 'Un ordinateur inscrit aux mises à jour de sécurité étendues (ESU) reste à jour pour la sécurité.' }
        return [pscustomobject]@{ Name = $release.Name; End = $end; Note = $note }
    }
    if ($Build -lt 19044) { return [pscustomobject]@{ Name = "Windows 10 (build $Build)"; End = [datetime]'2025-10-14'; Note = $null } }
    if ($Build -gt ($script:WindowsReleases.Keys | Measure-Object -Maximum).Maximum) {
        $major = if ($OSName -match 'Windows (\d+)') { $Matches[1] } else { '11' }
        return [pscustomobject]@{ Name = "Windows $major (build $Build)"; End = $null; Note = Tr "Repère ne connaît pas encore cette version de Windows : sa fin de support n'est pas connue." }
    }
}

function Get-PCSpecAlert($Specs) {
    # Field: a section's property, or Volume:C: for a volume. Level: warn or crit.

    # % used per volume, days since the last restart, % of the battery's original capacity.
    $limits = @{ DiskWarn = 80; DiskCrit = 90; UptimeWarn = 14; UptimeCrit = 30; BatteryWarn = 70; BatteryCrit = 50; EndOfSupportWarnDays = 90 }
    $new = { param($Section, $Field, $Level, $Message) [pscustomobject]@{ Section = $Section; Field = $Field; Level = $Level; Message = $Message } }

    $general = $Specs.General
    if ($general) {
        if ($null -ne $general.UptimeDays) {
            $days = [int]$general.UptimeDays
            if ($general.UptimeDays -ge $limits.UptimeCrit) { & $new General LastBoot crit ((Tr 'Pas redémarré depuis {0} jours.') -f $days) }
            elseif ($general.UptimeDays -ge $limits.UptimeWarn) { & $new General LastBoot warn ((Tr 'Pas redémarré depuis {0} jours.') -f $days) }
        }
        $release = Get-WindowsRelease $general.Build $general.OSName
        if ($release -and $release.End) {
            $label = $release.Name
            $end = $release.End
            $daysLeft = ($end - (Get-Date)).TotalDays
            $note = if ($release.Note) { " $($release.Note)" }
            if ($daysLeft -lt 0) { & $new General BuildNumber crit (((Tr "{0} n'est plus supporté depuis le {1}.") -f $label, (Format-TextDate $end -Day)) + $note) }
            elseif ($daysLeft -le $limits.EndOfSupportWarnDays) { & $new General BuildNumber warn (((Tr '{0} : fin de support le {1}.') -f $label, (Format-TextDate $end -Day)) + $note) }
        }
    }

    if ($Specs.Disk) {
        foreach ($volume in @($Specs.Disk.Drives | ForEach-Object { $_.Volumes })) {
            if (-not $volume) { continue }
            $message = (Tr 'Volume {0} plein à {1} % ({2} libres).') -f $volume.Drive, $volume.UsedPercent, (Format-Byte $volume.Free)
            if ($volume.UsedPercent -ge $limits.DiskCrit) { & $new Disk "Volume:$($volume.Drive)" crit $message }
            elseif ($volume.UsedPercent -ge $limits.DiskWarn) { & $new Disk "Volume:$($volume.Drive)" warn $message }
        }
    }

    $battery = $Specs.Battery
    if ($battery -and $null -ne $battery.HealthPercent) {
        $message = (Tr "Batterie usée : {0} % de sa capacité d'origine.") -f $battery.HealthPercent
        if ($battery.HealthPercent -lt $limits.BatteryCrit) { & $new Battery Health crit $message }
        elseif ($battery.HealthPercent -lt $limits.BatteryWarn) { & $new Battery Health warn $message }
    }
}

# In the order shown.
$script:SpecsSections = [ordered]@{
    General   = @{ Title = Tr 'Général';    Fields = [ordered]@{ ComputerName = Tr "Nom d'ordinateur"; LoggedOnUser = Tr 'Utilisateur connecté'; LastBoot = Tr 'Dernier démarrage'; Manufacturer = Tr 'Fabricant'; Model = Tr 'Modèle'; SerialNumber = Tr 'Numéro de série'; OSName = Tr "Système d'exploitation"; BuildNumber = Tr 'Numéro de build'; OSType = Tr "Type d'OS"; Bios = 'BIOS (version / date)'; SKU = Tr 'SKU système' } }
    Network   = @{ Title = Tr 'Réseau';     Fields = [ordered]@{ IPAddress = Tr 'Adresse IP'; VirtualIPAddress = Tr 'Cartes virtuelles'; DNS = Tr 'Serveurs DNS'; LinkType = Tr 'Type de lien'; Adapter = Tr 'Carte réseau'; MAC = Tr 'Adresse MAC'; FQDN = 'FQDN'; Domain = Tr 'Domaine' } }
    Processor = @{ Title = Tr 'Processeur'; Fields = [ordered]@{ Name = Tr 'Modèle'; Vendor = Tr 'Fabricant'; Extra = Tr 'Autres infos'; Cores = Tr 'Cœurs / threads'; Architecture = 'Architecture'; BaseClock = Tr 'Vitesse de base'; L3Cache = Tr 'Cache L3' } }
    Memory    = @{ Title = Tr 'Mémoire';    Fields = [ordered]@{ Total = Tr 'Capacité totale'; Type = 'Type'; Speed = Tr 'Vitesse'; Physical = 'Modules'; Maker = Tr 'Fabricant'; Part = Tr 'Référence' } }
    Disk      = @{ Title = Tr 'Disques';    Fields = [ordered]@{ Storage = Tr 'Stockage total'; Details = Tr 'Disques' } }
    Monitor   = @{ Title = Tr 'Écrans';     Fields = [ordered]@{ Count = Tr 'Écrans connectés'; Details = Tr 'Écrans' } }
    Battery   = @{ Title = Tr 'Batterie';   Fields = [ordered]@{ Capacity = Tr 'Charge'; PowerStatus = Tr 'Alimentation'; Health = Tr 'Santé'; Cycles = Tr 'Cycles de charge' } }
    Dock      = @{ Title = Tr "Station d'accueil"; Fields = [ordered]@{ Status = Tr 'État'; Model = Tr 'Modèle'; Firmware = Tr 'Micrologiciel'; Driver = Tr 'Pilote'; Devices = Tr 'Périphériques détectés' } }
    Software  = @{ Title = Tr 'Logiciels';  Fields = [ordered]@{ Count = Tr 'Logiciels installés'; List = Tr 'Liste' } }
}

# Shown only when they have a value.
$script:SpecsOptionalFields = @{
    Network   = 'VirtualIPAddress'
    Processor = 'Vendor', 'Extra'
    Memory    = 'Maker', 'Part'
}

function Get-PCSpecLabel([string]$Section, [string]$Field, [bool]$Sccm) {
    # The user an SCCM inventory names was signed in when it was made.
    if ($Sccm -and $Section -eq 'General' -and $Field -eq 'LoggedOnUser') { return Tr 'Dernier utilisateur' }
    $script:SpecsSections[$Section].Fields[$Field]
}

function Format-PCSpecReport($Specs, [string]$Section) {
    $text = [System.Text.StringBuilder]::new()
    $name = if ($Specs.General -and $Specs.General.ComputerName) { $Specs.General.ComputerName } else { $Specs.Query }
    $sccm = (Get-PCSpecSource $Specs) -eq 'SCCM'
    if ($sccm) {
        $read = Format-TextDate $Specs.Timestamp
        if ($Specs.ScanDate) { $null = $text.AppendLine(((Tr 'Caractéristiques de {0} — inventaire SCCM du {1}, lu le {2}') -f $name, (Format-TextDate $Specs.ScanDate -Day), $read)) }
        else {
            $null = $text.AppendLine(((Tr 'Caractéristiques de {0} — inventaire SCCM sans date, lu le {1}') -f $name, $read))
            $failure = if ($Specs.PSObject.Properties['ScanFailure']) { $Specs.ScanFailure }
            $null = $text.AppendLine($(if ($failure) { (Tr "La date de l'inventaire n'a pas été lue : {0}.") -f $failure } else { Tr "SCCM ne dit pas quand il l'a fait." }))
        }
        $record = Get-SccmRecordNote $Specs
        if ($record) { $null = $text.AppendLine($record) }
        $missing = @($Specs.Missing | Where-Object { -not $Section -or $_ -eq $Section } | ForEach-Object { $script:SpecsSections[$_].Title })
        if ($missing.Count) { $null = $text.AppendLine(((Tr "Pas dans l'inventaire SCCM : {0}.") -f ($missing -join ', '))) }
    }
    else { $null = $text.AppendLine(((Tr 'Caractéristiques de {0} — {1}') -f $name, (Format-TextDate $Specs.Timestamp))) }
    $keys = if ($Section) { @($Section) } else { @($script:SpecsSections.Keys) }
    # No padding to line the values up: pasted where the font is proportional (Teams, Outlook, a ticket), padded columns
    # no longer line up (#315).
    $mobile = if ($Specs.General) { $Specs.General.Mobile }
    foreach ($key in $keys) {
        $data = $Specs.$key
        if (-not $data -or -not (Test-PCSpecSectionShown $key $data $mobile)) { continue }
        $null = $text.AppendLine().AppendLine("[$($script:SpecsSections[$key].Title)]")
        foreach ($field in $script:SpecsSections[$key].Fields.GetEnumerator()) {
            if ($field.Key -in $script:SpecsOptionalFields[$key] -and -not "$($data.($field.Key))") { continue }
            $label = Get-PCSpecLabel $key $field.Key $sccm
            $lines = @("$($data.($field.Key))" -split "`r?`n")
            if ($lines.Count -gt 1) {
                $null = $text.AppendLine('  ' + ((Tr '{0} : {1}') -f $label, '').TrimEnd())
                foreach ($line in $lines) { $null = $text.AppendLine("    $line") }
            }
            else { $null = $text.AppendLine('  ' + ((Tr '{0} : {1}') -f $label, $lines[0])) }
        }
    }
    $alerts = @($Specs.Alerts | Where-Object { $_ -and (-not $Section -or $_.Section -eq $Section) })
    if ($alerts.Count) {
        $null = $text.AppendLine().AppendLine((Tr '[Alertes]'))
        foreach ($alert in $alerts) { $null = $text.AppendLine("  $(if ($alert.Level -eq 'crit') { '[!!]' } else { '[!] ' }) $($alert.Message)") }
    }
    if (-not $Section -and $Specs.Errors.Count) {
        $null = $text.AppendLine().AppendLine((Tr '[Erreurs]'))
        foreach ($entry in $Specs.Errors.GetEnumerator()) {
            $null = $text.AppendLine('  ' + ((Tr '{0} : {1}') -f $(if ($entry.Key -eq 'Connexion') { Tr 'Connexion' } else { $script:SpecsSections[$entry.Key].Title }), $entry.Value))
        }
    }
    $text.ToString()
}

if ($MyInvocation.InvocationName -ne '.') {
    $specs = Get-PCSpec -ComputerName $ComputerName -TimeoutSeconds $TimeoutSeconds
    if ($AsText) { Format-PCSpecReport $specs } else { $specs }
}

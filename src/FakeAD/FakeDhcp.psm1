# Fake DhcpServer module, for what reads the DHCP servers with the fake AD (Dhcp.ps1). Loaded in place of the real one, in the
# runspaces of Get-DhcpReadPool: the cmdlets Repère calls have the real ones' names and parameters, and return objects with
# their property names and types (IPAddress, ScopeId, SubnetMask, StartRange and EndRange are System.Net.IPAddress,
# LeaseDuration a TimeSpan, LeaseExpiryTime a DateTime or $null, ClientId a text such as 00-15-5d-0a-12-01, AddressState a
# text), so Dhcp.ps1 is the same with either. Everything is computed when asked, so the module keeps nothing between calls:
# each runspace that imports it answers the same. All of it is invented, but consistent with the fake AD (FakeAD.psm1):
# demo.local's computers have the addresses the fake DNS gives them, 10.0.1.x, and nord.demo.local's 10.0.2.x.
# - dhcp-01.demo.local and dhcp-02.demo.local, in failover for all their scopes (LoadBalance), which both answer with:
#   Postes 10.0.1.0/24 (the computers of demo.local, with the names DHCP knows them by: ORD-04's without its domain, ORD-08's
#   reserved, ORD-09's expired three months ago, ORD-03 and DC1 without a lease, some names AD doesn't have, a lease without
#   a name, a declined address (its host name BAD_ADDRESS, as the server says it) and an offered one; and the lease at
#   ORD-12's address is another computer's: its DNS record is stale), Wi-Fi invités 10.0.4.0/22 (980 leases, nearly full:
#   the case that's slow if anything is), Imprimantes 10.0.8.0/24 (mostly reservations, one of them unused), Téléphonie IP
#   10.0.12.0/24. Postes excludes 10.0.1.100 – 10.0.1.109 from its range (no lease is there); no other scope excludes any;
# - dhcp-nord.nord.demo.local, with no failover (the call answers nothing and no error, as a Windows Server 2022 does):
#   Nord – Postes 10.0.2.0/24, the computers of nord.demo.local (ORD-01 of the same name as demo.local's), and Nord –
#   Wi-Fi, an inactive scope (its statistics all 0, as the server gives them);
# - dhcp-03.demo.local, authorized in AD but refusing this account: every call to it is access denied.
# The statistics are the real ones' properties (Get-FakeStatistic: AddressesInUse, AddressesFree, ReservedAddress,
# PendingOffers, PercentageInUse), worked out as the server does from the leases and reservations: AddressesInUse counts
# every reservation (in use or not) and every Active, Declined and Expired lease, AddressesFree is the range less the
# exclusions and what's in use, PercentageInUse InUse / (InUse + Free), ReservedAddress the reservations,
# PendingOffers the offered ones. Addresses and scope ids are System.Net.IPAddress, as the module gives them natively.
# The errors are written as the real cmdlets write them, with an error id « DHCP 20016,Get-DhcpServerv4Lease » or « WIN32
# 1722,Get-DhcpServerv4Scope » (the code the server or Windows gave) and a CimException with that code in its error data
# (error_Code): nothing found for a lease by address is DHCP 20016 (category InvalidType), a scope that isn't there DHCP 20005,
# a server that doesn't answer (RPC: not WinRM, which the cmdlets never use) WIN32 1722, an account refused WIN32 5
# (PermissionDenied), a DHCP Server service that's stopped WIN32 1753. Repère knows them by those (Get-ErrorKind,
# Get-DhcpErrorCode), not by their text, which is in Windows' language.
#
# For the tests:
# - $env:REPERE_FAKEAD_DHCP_DENIED: servers separated by commas (a name, its first label or its address); the account is
#   refused there. dhcp-03 when not set; none for no server.
# - $env:REPERE_FAKEAD_DHCP_UNREACHABLE: servers separated by commas; they don't answer (RPC: WIN32 1722).
# - $env:REPERE_FAKEAD_DHCP_STOPPED: servers separated by commas; their DHCP Server service is stopped (WIN32 1753).
# - $env:REPERE_FAKEAD_DHCP_NOMODULE: when set, there is no DhcpServer module: every cmdlet is not found, and so are they
#   in the runspaces that don't import this module (Get-DhcpReadPool leaves it out), as on a computer without RSAT.
# - $env:REPERE_FAKEAD_DHCP_DELAY: seconds (a decimal number does); each call takes that long.
# - $env:REPERE_FAKEAD_DHCP_LOG: a file that gets each call, as « Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local
#   -AllLeases -ScopeId 10.0.4.0 », one line each.
# - $env:REPERE_FAKEAD_DHCP_LEASES: a number of leases, up to 65,534; dhcp-nord then also has Grand site 172.21.0.0/16 with
#   that many, to see how Repère copes with a large site without a server (DC01's test scope had 65,000). Their names,
#   POSTE-00001 and on, aren't in the fake AD; one in 33 is expired, one in 9 has no name.
# - $env:REPERE_FAKEAD_DHCP_NOFQDN: when set, AD's list also has entries that aren't DNS names, as netsh dhcp add server and
#   Add-DhcpServerInDC take them (tried on a Windows Server 2022): 10.0.0.40 (an address as its name), dhcpold (a single
#   label, stored in lower case, with two addresses: two entries) and 10.0.0.21, dhcp-01's address. Repère never asks them;
#   no cmdlet here knows them. A number above 1 (40) adds that many more, 10.0.200.1 on, for a long list.
# - $env:REPERE_FAKEAD_DHCP_FAILOVER: the state the pair's failover relationship is given in (PartnerDown,
#   CommunicationInterrupted…), instead of Normal.

# The servers authorized in AD (Get-DhcpServerInDC), and which scopes each has.
$script:Servers = @(
    [pscustomobject]@{ Name = 'dhcp-01.demo.local'; Address = '10.0.0.21' }
    [pscustomobject]@{ Name = 'dhcp-02.demo.local'; Address = '10.0.0.22' }
    [pscustomobject]@{ Name = 'dhcp-03.demo.local'; Address = '10.0.0.23' }
    [pscustomobject]@{ Name = 'dhcp-nord.nord.demo.local'; Address = '10.0.0.31' }
)
$script:Pair = 'dhcp-01.demo.local', 'dhcp-02.demo.local'
# The options set on the servers, by their number, which a scope without its own takes: the DNS servers (6) and the domain (15).
$script:ServerOptions = @{
    'dhcp-01.demo.local' = @{ 6 = '10.0.0.10', '10.0.0.11'; 15 = , 'demo.local' }
    'dhcp-02.demo.local' = @{ 6 = '10.0.0.10', '10.0.0.11'; 15 = , 'demo.local' }
    'dhcp-nord.nord.demo.local' = @{ 6 = , '10.0.0.30'; 15 = , 'nord.demo.local' }
}
$script:Scopes = @(
    @{ Id = '10.0.1.0'; Options = @{ 3 = , '10.0.1.1' }; Mask = '255.255.255.0'; Name = 'Postes'; Start = '10.0.1.10'; End = '10.0.1.209'; Hours = 192; Active = $true; Description = 'Ordinateurs du siège'; Servers = $script:Pair; Exclusions = , @{ Start = '10.0.1.100'; End = '10.0.1.109' } }
    @{ Id = '10.0.4.0'; Options = @{ 3 = , '10.0.4.1'; 6 = '9.9.9.9', '149.112.112.112' }; Mask = '255.255.252.0'; Name = 'Wi-Fi invités'; Start = '10.0.4.10'; End = '10.0.7.241'; Hours = 4; Active = $true; Description = 'Visiteurs, accès à Internet seulement'; Servers = $script:Pair }
    @{ Id = '10.0.8.0'; Options = @{ 3 = , '10.0.8.1' }; Mask = '255.255.255.0'; Name = 'Imprimantes'; Start = '10.0.8.10'; End = '10.0.8.200'; Hours = 720; Active = $true; Description = ''; Servers = $script:Pair }
    @{ Id = '10.0.12.0'; Options = @{ 3 = , '10.0.12.1' }; Mask = '255.255.255.0'; Name = 'Téléphonie IP'; Start = '10.0.12.10'; End = '10.0.12.250'; Hours = 72; Active = $true; Description = 'Téléphones SIP'; Servers = $script:Pair }
    @{ Id = '10.0.2.0'; Options = @{ 3 = , '10.0.2.1' }; Mask = '255.255.255.0'; Name = 'Nord – Postes'; Start = '10.0.2.10'; End = '10.0.2.200'; Hours = 192; Active = $true; Description = 'Ordinateurs de Nord'; Servers = , 'dhcp-nord.nord.demo.local' }
    @{ Id = '10.0.22.0'; Mask = '255.255.255.0'; Name = 'Nord – Wi-Fi'; Start = '10.0.22.10'; End = '10.0.22.250'; Hours = 4; Active = $false; Description = 'Pas encore ouvert'; Servers = , 'dhcp-nord.nord.demo.local' }
)

function Get-FakeLargeCount {
    # The leases REPERE_FAKEAD_DHCP_LEASES asks for in Grand site: 0 when it isn't set or isn't a number, at most the range.
    $count = 0
    if (-not [int]::TryParse("$env:REPERE_FAKEAD_DHCP_LEASES", [ref]$count)) { return 0 }
    [Math]::Max(0, [Math]::Min(65534, $count))
}

function Get-FakeScopeList {
    # The scopes, with Grand site when REPERE_FAKEAD_DHCP_LEASES asks for it: read at each call, as the other settings.
    $script:Scopes
    $count = Get-FakeLargeCount
    if ($count) {
        @{ Id = '172.21.0.0'; Mask = '255.255.0.0'; Name = 'Grand site'; Start = '172.21.0.1'; End = '172.21.255.254'; Hours = 192; Active = $true; Description = "$count baux (REPERE_FAKEAD_DHCP_LEASES)"; Servers = , 'dhcp-nord.nord.demo.local'; Large = $count }
    }
}

function Get-FakeLargeLeaseList([string]$ScopeId, [int]$Count) {
    # Grand site's leases, built in one loop: a function call per lease would take seconds more for 65,000. The address
    # is the lease's position from 172.21.0.1; one in 33 is expired, one in 9 has no name.
    $now = [datetime]::Now
    $scope = [System.Net.IPAddress]::Parse($ScopeId)
    for ($i = 1; $i -le $Count; $i++) {
        $expired = $i % 33 -eq 5
        [pscustomobject]@{
            IPAddress = [System.Net.IPAddress]::Parse("172.21.$($i -shr 8).$($i -band 255)"); ScopeId = $scope
            ClientId = '02-21-{0:x2}-{1:x2}-{2:x2}-{3:x2}' -f (($i * 7) % 256), (($i * 13 + 5) % 256), ($i -shr 8), ($i -band 255)
            HostName = $(if ($i % 9 -eq 4) { $null } else { 'POSTE-{0:D5}' -f $i }); AddressState = $(if ($expired) { 'Expired' } else { 'Active' })
            LeaseExpiryTime = $(if ($expired) { $now.AddHours(-1 - $i % 48) } else { $now.AddHours(1 + $i % 190) }); Description = $null; ClientType = 'Dhcp'
        }
    }
}

function New-FakeCimError([string]$Message, [int64]$Code, [string]$Prefix = 'WIN32') {
    # A CimException as the DhcpServer cmdlets give one: its message, and its code in its error data, as error_Code (a number
    # as it is, 5 or 20016) and MessageId (« WIN32 5 », « DHCP 20016 »: the DHCP server's own codes are « DHCP », Windows' «
    # WIN32 »).
    $data = CimCmdlets\New-CimInstance -ClassName MSFT_WmiError -Namespace root/cimv2 -ClientOnly -Property @{
        error_Code = [uint32]$Code; Message = $Message; MessageID = "$Prefix $Code"; CIMStatusCode = [uint32]1
    }
    [Microsoft.Management.Infrastructure.CimException]::new($data)
}

function Write-FakeError {
    # An error as the real cmdlets write it (WriteError, so that the caller's -ErrorAction decides: Stop makes it
    # terminating): an ErrorRecord of a CimException with the id « DHCP 20016,Get-DhcpServerv4Lease » (PowerShell adds the
    # command's name to the id it's given) in the category the real one has.
    param($Cmdlet, [string]$Prefix, [int]$Code, [string]$Message, [System.Management.Automation.ErrorCategory]$Category, $Target)
    $Cmdlet.WriteError([System.Management.Automation.ErrorRecord]::new((New-FakeCimError $Message $Code $Prefix), "$Prefix $Code", $Category, $Target))
}

function Write-FakeDhcpLog([string]$Text) {
    # One line in $env:REPERE_FAKEAD_DHCP_LOG. The reads of several servers run on runspaces of their own, each with this
    # module: a mutex of the system's, by name, lets one write at a time.
    if (-not $env:REPERE_FAKEAD_DHCP_LOG) { return }
    $mutex = [System.Threading.Mutex]::new($false, 'Local\RepereFakeDhcpLog')
    try {
        $null = $mutex.WaitOne()
        [System.IO.File]::AppendAllText($env:REPERE_FAKEAD_DHCP_LOG, $Text + [Environment]::NewLine)
    }
    finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}

function Format-FakeCall([string]$Command, [hashtable]$Bound) {
    # A call as the log says it: the command, -ComputerName, then the other parameters in name order, the common ones (-ErrorAction...) left out.
    $keys = @($Bound.Keys | Where-Object { $_ -ne 'ComputerName' -and $_ -notin [System.Management.Automation.PSCmdlet]::CommonParameters } | Sort-Object)
    if ($Bound.ContainsKey('ComputerName')) { $keys = @('ComputerName') + $keys }
    $parts = foreach ($key in $keys) { if ($Bound[$key] -is [switch]) { "-$key" } else { "-$key $(@($Bound[$key]) -join ',')" } }
    "$Command $($parts -join ' ')".Trim()
}

function Find-FakeServer([string]$ComputerName) {
    # The server a name stands for: its DNS name, its first label or its address. $null for any other.
    $given = $ComputerName.Trim().TrimEnd('.').ToLowerInvariant()
    $script:Servers | Where-Object { $_.Name -eq $given -or ($_.Name -split '\.')[0] -eq $given -or $_.Address -eq $given } | Select-Object -First 1
}

function Test-FakeListed($Server, [string]$List) {
    # Whether a server is one of those a hook lists, separated by commas.
    foreach ($each in "$List" -split '[,;\s]+' | Where-Object { $_ }) {
        $listed = Find-FakeServer $each
        if ($listed -and $listed.Name -eq $Server.Name) { return $true }
    }
    $false
}

function Enter-FakeCall {
    # What every call goes through: without the module, nothing; then the log, the time it takes, whether the server answers
    # (RPC: a name nobody knows, or one that's down, is WIN32 1722), whether its DHCP Server service runs (WIN32 1753) and
    # whether it lets this account in (WIN32 5). Returns the server called (none for Get-DhcpServerInDC, which asks AD), or
    # $false once the error is written: the caller returns (with -ErrorAction Continue the cmdlet goes on, as the real one
    # doesn't).
    param([string]$Command, [hashtable]$Bound, $Cmdlet = $null)
    if ($env:REPERE_FAKEAD_DHCP_NOMODULE) {
        throw [System.Management.Automation.CommandNotFoundException]::new("The term '$Command' is not recognized as a name of a cmdlet, function, script file, or executable program. Check the spelling of the name, or if a path was included, verify that the path is correct and try again.")
    }
    Write-FakeDhcpLog (Format-FakeCall $Command $Bound)
    $delay = 0.0
    if ([double]::TryParse("$env:REPERE_FAKEAD_DHCP_DELAY", [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$delay) -and $delay -gt 0) { Start-Sleep -Milliseconds ([int]($delay * 1000)) }
    if (-not $Bound.ContainsKey('ComputerName')) { return }
    $server = Find-FakeServer $Bound['ComputerName']
    $name = $Bound['ComputerName']
    if (-not $server -or (Test-FakeListed $server $env:REPERE_FAKEAD_DHCP_UNREACHABLE)) {
        Write-FakeError $Cmdlet 'WIN32' 1722 "Failed to get version of the DHCP server $name" ConnectionError $name
        return $false
    }
    if (Test-FakeListed $server $env:REPERE_FAKEAD_DHCP_STOPPED) {
        Write-FakeError $Cmdlet 'WIN32' 1753 "Failed to get version of the DHCP server $name" NotSpecified $name
        return $false
    }
    $denied = if ($null -eq $env:REPERE_FAKEAD_DHCP_DENIED) { 'dhcp-03' } else { $env:REPERE_FAKEAD_DHCP_DENIED }
    if (Test-FakeListed $server $denied) {
        Write-FakeError $Cmdlet 'WIN32' 5 "Failed to enumerate scopes on DHCP server $name" PermissionDenied $name
        return $false
    }
    $server
}

function Get-FakeMac([int]$Number, [string]$Prefix = '00-15-5d-0a-12') {
    # A client ID: the prefix and the number as a last byte.
    '{0}-{1:x2}' -f $Prefix, $Number
}

function Add-FakeAddress([string]$Address, [int]$Offset) {
    # An IPv4 address, $Offset further.
    $bytes = [System.Net.IPAddress]::Parse($Address).GetAddressBytes()
    [array]::Reverse($bytes)
    $next = [BitConverter]::GetBytes([uint32]([BitConverter]::ToUInt32($bytes, 0) + $Offset))
    [array]::Reverse($next)
    [System.Net.IPAddress]::new($next)
}

function Test-FakeInScope($Scope, [System.Net.IPAddress]$Address) {
    # Whether an address is in a scope's subnet.
    $net = [System.Net.IPAddress]::Parse($Scope.Id).GetAddressBytes()
    $mask = [System.Net.IPAddress]::Parse($Scope.Mask).GetAddressBytes()
    $bytes = $Address.GetAddressBytes()
    for ($i = 0; $i -lt 4; $i++) { if (($bytes[$i] -band $mask[$i]) -ne ($net[$i] -band $mask[$i])) { return $false } }
    $true
}

function Get-FakeAddressCount($Scope) {
    # How many addresses a scope's range has, or an exclusion's (each with its Start and End).
    $bytes = { param($Address) $b = [System.Net.IPAddress]::Parse($Address).GetAddressBytes(); [array]::Reverse($b); [BitConverter]::ToUInt32($b, 0) }
    [int]((& $bytes $Scope.End) - (& $bytes $Scope.Start) + 1)
}

function New-FakeLease([string]$ScopeId, [string]$Address, [string]$Mac, [string]$HostName, [string]$State, $Expires) {
    # A lease as Get-DhcpServerv4Lease gives it. A host name left out is $null, as the module gives it.
    [pscustomobject]@{
        IPAddress = [System.Net.IPAddress]::Parse($Address); ScopeId = [System.Net.IPAddress]::Parse($ScopeId); ClientId = $Mac
        HostName = $(if ($HostName) { $HostName } else { $null }); AddressState = $State; LeaseExpiryTime = $Expires
        Description = $null; ClientType = 'Dhcp'
    }
}

function New-FakeReservation([string]$ScopeId, [string]$Address, [string]$Mac, [string]$Name, [string]$Description = '') {
    # A reservation as Get-DhcpServerv4Reservation gives it.
    [pscustomobject]@{
        IPAddress = [System.Net.IPAddress]::Parse($Address); ScopeId = [System.Net.IPAddress]::Parse($ScopeId); ClientId = $Mac
        Name = $Name; Description = $Description; Type = 'Dhcp'
    }
}

function Get-FakeReservationList([string]$ScopeId) {
    # A scope's reservations. The printers' (Imprimantes) are all unused but the last: it has no lease.
    switch ($ScopeId) {
        '10.0.1.0' { New-FakeReservation $ScopeId '10.0.1.18' (Get-FakeMac 8) 'ord-08.demo.local' 'Laboratoire' }
        '10.0.8.0' {
            $printers = 'IMP-ACCUEIL', 'IMP-COMPTA', 'IMP-RH', 'IMP-LABO', 'IMP-ETAGE1', 'IMP-ETAGE2', 'PLOTTER-01', 'COPIEUR-DG', 'SCANNER-ENTREE', 'IMP-ARCHIVE'
            foreach ($i in 0..($printers.Count - 1)) { New-FakeReservation $ScopeId "10.0.8.$(11 + $i)" (Get-FakeMac (11 + $i) '00-17-c8-3a-5e') $printers[$i] $(if ($i -eq 9) { 'Retirée du service' } else { '' }) }
        }
    }
}

function Get-FakeLeaseList([string]$ScopeId) {
    # A scope's leases as -AllLeases gives them: every state, and the entry of a reservation nobody uses
    # (InactiveReservation). Their expiries are from now, so a lease says « dans 6 jours » whenever it's read.
    $now = [datetime]::Now
    switch ($ScopeId) {
        '172.21.0.0' { Get-FakeLargeLeaseList $ScopeId (Get-FakeLargeCount) }
        '10.0.1.0' {
            # The computers of the fake AD, at the address the fake DNS gives them (Resolve-DnsName). ORD-03 never logged on:
            # no name in the DNS, no lease. The lease at 10.0.1.22 is ORD-12's address in the DNS, but a tablet's.
            New-FakeLease $ScopeId '10.0.1.11' (Get-FakeMac 1) 'ord-01.demo.local' 'Active' $now.AddDays(6).AddHours(3)
            New-FakeLease $ScopeId '10.0.1.12' (Get-FakeMac 2) 'ord-02.demo.local' 'Active' $now.AddDays(3).AddHours(5)
            New-FakeLease $ScopeId '10.0.1.14' (Get-FakeMac 4) 'ORD-04' 'Active' $now.AddHours(14).AddMinutes(20)
            New-FakeLease $ScopeId '10.0.1.15' (Get-FakeMac 5) 'ord-05.demo.local' 'Active' $now.AddDays(2).AddHours(1)
            New-FakeLease $ScopeId '10.0.1.16' (Get-FakeMac 6) 'ord-06.demo.local' 'Active' $now.AddDays(5).AddHours(9)
            New-FakeLease $ScopeId '10.0.1.17' (Get-FakeMac 7) 'ord-07.demo.local' 'Active' $now.AddDays(1).AddHours(4)
            New-FakeLease $ScopeId '10.0.1.18' (Get-FakeMac 8) 'ord-08.demo.local' 'ActiveReservation' $null
            New-FakeLease $ScopeId '10.0.1.19' (Get-FakeMac 9) 'ord-09.demo.local' 'Expired' $now.AddDays(-95)
            New-FakeLease $ScopeId '10.0.1.20' (Get-FakeMac 10) 'ord-10.demo.local' 'Active' $now.AddDays(4).AddHours(2)
            New-FakeLease $ScopeId '10.0.1.21' (Get-FakeMac 11) 'ord-11.demo.local' 'Active' $now.AddDays(7).AddHours(1)
            New-FakeLease $ScopeId '10.0.1.22' '5c-86-4a-1d-90-22' 'tablette-reunion.demo.local' 'Active' $now.AddDays(2).AddHours(6)
            New-FakeLease $ScopeId '10.0.1.60' 'a4-bb-6d-31-0c-60' 'LAPTOP-3F9K2' 'Active' $now.AddDays(5).AddHours(2)
            New-FakeLease $ScopeId '10.0.1.61' '3c-52-82-77-e1-61' '' 'Active' $now.AddDays(2).AddHours(7)
            New-FakeLease $ScopeId '10.0.1.62' 'a4-bb-6d-31-0c-62' 'pc-compta-04.demo.local' 'Active' $now.AddHours(9).AddMinutes(40)
            New-FakeLease $ScopeId '10.0.1.63' '18-60-24-b4-02-63' 'pc-rh-02' 'Active' $now.AddDays(6).AddHours(20)
            New-FakeLease $ScopeId '10.0.1.70' '00-0c-29-6e-41-70' '' 'Offered' $now.AddMinutes(8)
            New-FakeLease $ScopeId '10.0.1.71' '00-00-00-00-00-71' 'BAD_ADDRESS' 'Declined' $now.AddDays(-2)
        }
        '10.0.4.0' {
            # 980 of the range's 1000 addresses, one in 33 expired: deterministic, from the position alone.
            foreach ($i in 0..979) {
                $mac = '02-4b-{0:x2}-{1:x2}-{2:x2}-{3:x2}' -f (($i * 7) % 256), (($i * 13 + 5) % 256), [int][math]::Floor($i / 256), ($i % 256)
                $name = switch ($i % 6) {
                    0 { 'android-{0:x8}' -f ($i * 2654435761 % 4294967296) }
                    1 { 'iPhone-de-{0}' -f ('Marie', 'Luc', 'Sophie', 'Marc', 'Julie', 'Hugo', 'Emma', 'Noah')[$i % 8] }
                    2 { 'DESKTOP-{0}' -f ('{0:X7}' -f ($i * 40503 % 268435456)) }
                    3 { '' }
                    4 { 'Galaxy-S{0}' -f (20 + $i % 5) }
                    5 { 'LAPTOP-{0}' -f ('{0:X6}' -f ($i * 7919 % 16777216)) }
                }
                if ($i % 33 -eq 5) { New-FakeLease $ScopeId (Add-FakeAddress '10.0.4.10' $i).ToString() $mac $name 'Expired' $now.AddMinutes(-30 - ($i * 11) % 300) }
                else { New-FakeLease $ScopeId (Add-FakeAddress '10.0.4.10' $i).ToString() $mac $name 'Active' $now.AddMinutes(10 + ($i * 37) % 230) }
            }
        }
        '10.0.8.0' {
            foreach ($reservation in Get-FakeReservationList $ScopeId) {
                $inUse = $reservation.Name -ne 'IMP-ARCHIVE'
                New-FakeLease $ScopeId $reservation.IPAddress.ToString() $reservation.ClientId $(if ($inUse) { $reservation.Name.ToLowerInvariant() }) $(if ($inUse) { 'ActiveReservation' } else { 'InactiveReservation' }) $null
            }
            New-FakeLease $ScopeId '10.0.8.100' '00-17-c8-3a-5e-a0' 'scan-hub' 'Active' $now.AddDays(21)
            New-FakeLease $ScopeId '10.0.8.101' '00-17-c8-3a-5e-a1' 'KM-C300i' 'Active' $now.AddDays(14).AddHours(3)
        }
        '10.0.12.0' {
            foreach ($i in 0..11) {
                $mac = '00-1b-d5-aa-bb-{0:x2}' -f (16 + $i)
                New-FakeLease $ScopeId "10.0.12.$(10 + $i)" $mac ('SEP001BD5AABB{0:X2}' -f (16 + $i)) 'Active' $now.AddHours(20 + ($i * 5) % 48)
            }
        }
        '10.0.2.0' {
            New-FakeLease $ScopeId '10.0.2.23' (Get-FakeMac 1 '00-15-5d-0b-12') 'ord-01.nord.demo.local' 'Active' $now.AddDays(4).AddHours(2)
            New-FakeLease $ScopeId '10.0.2.24' (Get-FakeMac 2 '00-15-5d-0b-12') 'nrd-01.nord.demo.local' 'Active' $now.AddDays(2).AddHours(8)
            New-FakeLease $ScopeId '10.0.2.25' (Get-FakeMac 3 '00-15-5d-0b-12') 'nrd-02.nord.demo.local' 'Active' $now.AddDays(1).AddHours(2)
            New-FakeLease $ScopeId '10.0.2.60' '9c-b6-d0-5f-33-60' 'portable-nord-3' 'Active' $now.AddHours(6).AddMinutes(15)
        }
    }
}

function Get-FakeStatistic($Scope) {
    # What Get-DhcpServerv4ScopeStatistics says of a scope, computed from its leases and reservations as the server does (read on
    # a Windows Server 2022): AddressesInUse counts every reservation (in use or not: the lease list has an entry for each,
    # ActiveReservation or InactiveReservation, counted once as the reservation) and every Active, Declined and Expired
    # lease; AddressesFree is the range less the exclusions and what's in use; PercentageInUse is InUse / (InUse + Free); an
    # inactive scope has nothing in any of them. The properties are the CIM object's own, not the aliases (InUse, Free…) the
    # module's types file adds.
    # Grand site's are worked out from its count (every lease Active or Expired, none offered), not by building 65,000
    # leases at each server read.
    $leases = if ($Scope['Large']) { @() } else { @(Get-FakeLeaseList $Scope.Id) }
    $reserved = @(Get-FakeReservationList $Scope.Id).Count
    $counted = if ($Scope['Large']) { [int]$Scope.Large } else { @($leases | Where-Object { $_.AddressState -in 'Active', 'Declined', 'Expired' }).Count }
    $inUse = if ($Scope.Active) { $counted + $reserved } else { 0 }
    $excluded = 0
    foreach ($range in $Scope['Exclusions']) { $excluded += Get-FakeAddressCount $range }
    $free = if ($Scope.Active) { [Math]::Max(0, (Get-FakeAddressCount $Scope) - $excluded - $inUse) } else { 0 }
    [pscustomobject]@{
        ScopeId = [System.Net.IPAddress]::Parse($Scope.Id); AddressesFree = [uint32]$free; AddressesInUse = [uint32]$inUse
        PendingOffers = [uint32]@($leases | Where-Object AddressState -EQ 'Offered').Count
        ReservedAddress = [uint32]$(if ($Scope.Active) { $reserved } else { 0 })
        PercentageInUse = [single]$(if ($inUse + $free) { 100.0 * $inUse / ($inUse + $free) } else { 0 })
    }
}

function Get-FakeScopeOf($Server, [System.Net.IPAddress[]]$ScopeId, $Cmdlet = $null) {
    # The scopes a server has: those asked for, or all of them. One it doesn't have is an error, DHCP 20005 (the specified
    # scope does not exist), as the module's.
    $mine = @(Get-FakeScopeList | Where-Object { $_.Servers -contains $Server.Name })
    if (-not $ScopeId) { return $mine }
    foreach ($id in $ScopeId) {
        $scope = $mine | Where-Object { $_.Id -eq $id.ToString() }
        if (-not $scope) { Write-FakeError $Cmdlet 'DHCP' 20005 "Failed to get the scope $id on the DHCP server $($Server.Name): the specified scope does not exist." ObjectNotFound $id.ToString(); continue }
        $scope
    }
}

function Get-DhcpServerInDC {
    # The servers authorized in AD: DnsName and IPAddress.
    [CmdletBinding()]
    param()
    $null = Enter-FakeCall 'Get-DhcpServerInDC' @{}
    foreach ($server in $script:Servers) { [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse($server.Address); DnsName = $server.Name } }
    if ($env:REPERE_FAKEAD_DHCP_NOFQDN) {
        foreach ($entry in @(@('10.0.0.40', '10.0.0.40'), @('dhcpold', '10.0.0.41'), @('dhcpold', '10.0.0.42'), @('10.0.0.21', '10.0.0.21'))) {
            [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse($entry[1]); DnsName = $entry[0] }
        }
        $more = 0
        if ([int]::TryParse($env:REPERE_FAKEAD_DHCP_NOFQDN, [ref]$more) -and $more -gt 1) {
            foreach ($i in 1..([Math]::Min($more, 250))) { [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse("10.0.200.$i"); DnsName = "10.0.200.$i" } }
        }
    }
}

function Get-DhcpServerv4Scope {
    [CmdletBinding()]
    param([string]$ComputerName, [System.Net.IPAddress[]]$ScopeId)
    $server = Enter-FakeCall 'Get-DhcpServerv4Scope' $PSBoundParameters $PSCmdlet
    if ($server -is [bool]) { return }
    foreach ($scope in Get-FakeScopeOf $server $ScopeId $PSCmdlet) {
        [pscustomobject]@{
            ScopeId = [System.Net.IPAddress]::Parse($scope.Id); SubnetMask = [System.Net.IPAddress]::Parse($scope.Mask); Name = $scope.Name
            Description = $scope.Description; StartRange = [System.Net.IPAddress]::Parse($scope.Start); EndRange = [System.Net.IPAddress]::Parse($scope.End)
            LeaseDuration = [timespan]::FromHours($scope.Hours); State = $(if ($scope.Active) { 'Active' } else { 'Inactive' }); Type = 'Dhcp'
            SuperscopeName = $null; MaxBootpClients = [uint32]4294967295; ActivatePolicies = $true; Delay = [uint16]0; NapEnable = $false
        }
    }
}

function Get-DhcpServerv4ScopeStatistics {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'The real cmdlet is called so.')]
    [CmdletBinding()]
    param([string]$ComputerName, [System.Net.IPAddress[]]$ScopeId)
    $server = Enter-FakeCall 'Get-DhcpServerv4ScopeStatistics' $PSBoundParameters $PSCmdlet
    if ($server -is [bool]) { return }
    foreach ($scope in Get-FakeScopeOf $server $ScopeId $PSCmdlet) { Get-FakeStatistic $scope }
}

function Get-DhcpServerv4ExclusionRange {
    # The ranges a scope excludes from its range (-ScopeId; every scope's without it): ScopeId, StartRange and EndRange each.
    # A scope with none answers with nothing and no error (read on a Windows Server 2022).
    [CmdletBinding()]
    param([string]$ComputerName, [System.Net.IPAddress[]]$ScopeId)
    $server = Enter-FakeCall 'Get-DhcpServerv4ExclusionRange' $PSBoundParameters $PSCmdlet
    if ($server -is [bool]) { return }
    foreach ($scope in Get-FakeScopeOf $server $ScopeId $PSCmdlet) {
        foreach ($range in $scope['Exclusions']) {
            [pscustomobject]@{ ScopeId = [System.Net.IPAddress]::Parse($scope.Id); StartRange = [System.Net.IPAddress]::Parse($range.Start); EndRange = [System.Net.IPAddress]::Parse($range.End) }
        }
    }
}

function Get-DhcpServerv4OptionValue {
    # The options set on a scope (-ScopeId), or on the server without it: a scope's don't have the server's, which it takes all
    # the same. One asked by its number (-OptionId) that isn't set is the error DHCP 20010, as Microsoft documents it.
    [CmdletBinding()]
    param([string]$ComputerName, [System.Net.IPAddress]$ScopeId, [uint32[]]$OptionId)
    $server = Enter-FakeCall 'Get-DhcpServerv4OptionValue' $PSBoundParameters $PSCmdlet
    if ($server -is [bool]) { return }
    $names = @{ 3 = 'Router'; 6 = 'DNS Servers'; 15 = 'DNS Domain Name' }
    $set = if ($ScopeId) {
        $scope = Get-FakeScopeOf $server $ScopeId $PSCmdlet
        if (-not $scope) { return }
        $scope['Options']
    }
    else { $script:ServerOptions[$server.Name] }
    if (-not $set) { $set = @{} }
    foreach ($id in $OptionId) { if (-not $set.ContainsKey([int]$id)) { Write-FakeError $PSCmdlet 'DHCP' 20010 "Failed to get the option $id on the DHCP server $($server.Name)." ObjectNotFound $id } }
    foreach ($id in $set.Keys | Sort-Object) {
        if ($OptionId -and $id -notin $OptionId) { continue }
        [pscustomobject]@{
            OptionId = [uint32]$id; Name = $names[$id]; Type = $(if ($id -eq 15) { 'String' } else { 'IPv4Address' }); Value = [string[]]$set[$id]
            VendorClass = ''; UserClass = ''; PolicyName = ''
        }
    }
}

function Get-DhcpServerv4Failover {
    # The server's failover relationships: a server that has none answers with nothing and no error (read on a Windows Server
    # 2022; an older one may say so with an error, which Dhcp.ps1 reads as none too: Test-DhcpNotFound -For Failover).
    [CmdletBinding()]
    param([string]$ComputerName, [string]$Name)
    $server = Enter-FakeCall 'Get-DhcpServerv4Failover' $PSBoundParameters $PSCmdlet
    if ($server -is [bool] -or $script:Pair -notcontains $server.Name) { return }
    $partner = $script:Pair | Where-Object { $_ -ne $server.Name }
    $relation = [pscustomobject]@{
        Name = $script:Pair -join '-'; PartnerServer = $partner; Mode = 'LoadBalance'
        State = $(if ($env:REPERE_FAKEAD_DHCP_FAILOVER) { $env:REPERE_FAKEAD_DHCP_FAILOVER } else { 'Normal' }); LoadBalancePercent = [uint32]50
        ServerRole = $null; ReservePercent = $null; MaxClientLeadTime = [timespan]::FromHours(1); AutoStateTransition = $true
        ScopeId = [System.Net.IPAddress[]]@(Get-FakeScopeList | Where-Object { $_.Servers -contains $server.Name } | ForEach-Object { [System.Net.IPAddress]::Parse($_.Id) })
    }
    if (-not $Name -or $Name -eq $relation.Name) { $relation }
}

function Get-DhcpServerv4Lease {
    # A scope's leases (-ScopeId; with -AllLeases the expired ones and the entries of unused reservations too), or the lease of
    # an address (-IPAddress): an address with none (free, excluded, in an inactive scope or in no scope) is the error DHCP
    # 20016, in the category InvalidType, as the real one gives it.
    [CmdletBinding(DefaultParameterSetName = 'ScopeId')]
    param(
        [string]$ComputerName,
        [Parameter(Mandatory, ParameterSetName = 'ScopeId')] [System.Net.IPAddress[]]$ScopeId,
        [Parameter(ParameterSetName = 'ScopeId')] [switch]$AllLeases,
        [Parameter(Mandatory, ParameterSetName = 'IPAddress')] [System.Net.IPAddress[]]$IPAddress
    )
    $server = Enter-FakeCall 'Get-DhcpServerv4Lease' $PSBoundParameters $PSCmdlet
    if ($server -is [bool]) { return }
    if ($PSCmdlet.ParameterSetName -eq 'IPAddress') {
        foreach ($address in $IPAddress) {
            # Only the scopes whose subnet holds it: Grand site's 65,000 leases aren't built for an address elsewhere.
            $lease = foreach ($scope in Get-FakeScopeOf $server) {
                if (-not (Test-FakeInScope $scope $address)) { continue }
                Get-FakeLeaseList $scope.Id | Where-Object { $_.IPAddress.Equals($address) }
            }
            if (-not $lease) {
                Write-FakeError $PSCmdlet 'DHCP' 20016 "Failed to get lease information for IP address $address on DHCP server $($server.Name)" InvalidType $address.ToString()
                continue
            }
            $lease
        }
        return
    }
    foreach ($scope in Get-FakeScopeOf $server $ScopeId $PSCmdlet) {
        Get-FakeLeaseList $scope.Id | Where-Object { $AllLeases -or $_.AddressState -in 'Active', 'ActiveReservation', 'Offered' }
    }
}

function Get-DhcpServerv4Reservation {
    # A scope's reservations (-ScopeId), or an address's (-IPAddress).
    [CmdletBinding(DefaultParameterSetName = 'ScopeId')]
    param(
        [string]$ComputerName,
        [Parameter(Mandatory, ParameterSetName = 'ScopeId')] [System.Net.IPAddress[]]$ScopeId,
        [Parameter(Mandatory, ParameterSetName = 'IPAddress')] [System.Net.IPAddress[]]$IPAddress
    )
    $server = Enter-FakeCall 'Get-DhcpServerv4Reservation' $PSBoundParameters $PSCmdlet
    if ($server -is [bool]) { return }
    if ($PSCmdlet.ParameterSetName -eq 'IPAddress') {
        foreach ($address in $IPAddress) {
            foreach ($scope in Get-FakeScopeOf $server) { Get-FakeReservationList $scope.Id | Where-Object { $_.IPAddress.Equals($address) } }
        }
        return
    }
    foreach ($scope in Get-FakeScopeOf $server $ScopeId $PSCmdlet) { Get-FakeReservationList $scope.Id }
}

Export-ModuleMember -Function Get-DhcpServerInDC, Get-DhcpServerv4Scope, Get-DhcpServerv4ScopeStatistics, Get-DhcpServerv4ExclusionRange, Get-DhcpServerv4OptionValue, Get-DhcpServerv4Failover, Get-DhcpServerv4Lease, Get-DhcpServerv4Reservation

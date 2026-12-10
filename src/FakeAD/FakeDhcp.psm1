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
#   a name, a declined address and an offered one; and the lease at ORD-12's address is another computer's: its DNS record
#   is stale), Wi-Fi invités 10.0.4.0/22 (980 leases, nearly full: the case that's slow if anything is), Imprimantes
#   10.0.8.0/24 (mostly reservations, one of them unused), Téléphonie IP 10.0.12.0/24;
# - dhcp-nord.nord.demo.local, with no failover (it answers with an error, as the real one does): Nord – Postes 10.0.2.0/24,
#   the computers of nord.demo.local (ORD-01 of the same name as demo.local's), and Nord – Wi-Fi, an inactive scope;
# - dhcp-03.demo.local, authorized in AD but refusing this account: every call to it is access denied.
# The statistics come from the leases (Get-FakeStatistic): InUse the active leases (Active and ActiveReservation), Reserved
# the reservations, Free the addresses of the range no entry of the lease list has, Pending the offered ones.
# The errors are thrown as Windows throws them, with their types and codes: Repère knows them by those (Get-ErrorKind), not
# by their text, which is in Windows' language. A CimException with the HRESULT in its error data for the server's own
# answers (0x80070005 access denied) and WinRM's (0x80338012), as the module's cmdlets give them over CIM.
#
# For the tests:
# - $env:REPERE_FAKEAD_DHCP_DENIED: servers separated by commas (a name, its first label or its address); the account is
#   refused there. dhcp-03 when not set; none for no server.
# - $env:REPERE_FAKEAD_DHCP_UNREACHABLE: servers separated by commas; they don't answer (WinRM can't connect).
# - $env:REPERE_FAKEAD_DHCP_NOMODULE: when set, there is no DhcpServer module: every cmdlet is not found, and so are they
#   in the runspaces that don't import this module (Get-DhcpReadPool leaves it out), as on a computer without RSAT.
# - $env:REPERE_FAKEAD_DHCP_DELAY: seconds (a decimal number does); each call takes that long.
# - $env:REPERE_FAKEAD_DHCP_LOG: a file that gets each call, as « Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local
#   -AllLeases -ScopeId 10.0.4.0 », one line each.

# The servers authorized in AD (Get-DhcpServerInDC), and which scopes each has.
$script:Servers = @(
    [pscustomobject]@{ Name = 'dhcp-01.demo.local'; Address = '10.0.0.21' }
    [pscustomobject]@{ Name = 'dhcp-02.demo.local'; Address = '10.0.0.22' }
    [pscustomobject]@{ Name = 'dhcp-03.demo.local'; Address = '10.0.0.23' }
    [pscustomobject]@{ Name = 'dhcp-nord.nord.demo.local'; Address = '10.0.0.31' }
)
$script:Pair = 'dhcp-01.demo.local', 'dhcp-02.demo.local'
$script:Scopes = @(
    @{ Id = '10.0.1.0'; Mask = '255.255.255.0'; Name = 'Postes'; Start = '10.0.1.10'; End = '10.0.1.209'; Hours = 192; Active = $true; Description = 'Ordinateurs du siège'; Servers = $script:Pair }
    @{ Id = '10.0.4.0'; Mask = '255.255.252.0'; Name = 'Wi-Fi invités'; Start = '10.0.4.10'; End = '10.0.7.241'; Hours = 4; Active = $true; Description = 'Visiteurs, accès à Internet seulement'; Servers = $script:Pair }
    @{ Id = '10.0.8.0'; Mask = '255.255.255.0'; Name = 'Imprimantes'; Start = '10.0.8.10'; End = '10.0.8.200'; Hours = 720; Active = $true; Description = ''; Servers = $script:Pair }
    @{ Id = '10.0.12.0'; Mask = '255.255.255.0'; Name = 'Téléphonie IP'; Start = '10.0.12.10'; End = '10.0.12.250'; Hours = 72; Active = $true; Description = 'Téléphones SIP'; Servers = $script:Pair }
    @{ Id = '10.0.2.0'; Mask = '255.255.255.0'; Name = 'Nord – Postes'; Start = '10.0.2.10'; End = '10.0.2.200'; Hours = 192; Active = $true; Description = 'Ordinateurs de Nord'; Servers = , 'dhcp-nord.nord.demo.local' }
    @{ Id = '10.0.22.0'; Mask = '255.255.255.0'; Name = 'Nord – Wi-Fi'; Start = '10.0.22.10'; End = '10.0.22.250'; Hours = 4; Active = $false; Description = 'Pas encore ouvert'; Servers = , 'dhcp-nord.nord.demo.local' }
)

function New-FakeCimError([string]$Message, [int64]$Code) {
    # A CimException as CIM gives one: its message, and its code (an HRESULT) in its error data, as error_Code and MessageId.
    $data = CimCmdlets\New-CimInstance -ClassName MSFT_WmiError -Namespace root/cimv2 -ClientOnly -Property @{
        error_Code = [uint32]$Code; Message = $Message; MessageID = 'HRESULT 0x{0:x8}' -f $Code; CIMStatusCode = [uint32]1
    }
    [Microsoft.Management.Infrastructure.CimException]::new($data)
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
    # and whether it lets this account in. Returns the server called (none for Get-DhcpServerInDC, which asks AD).
    param([string]$Command, [hashtable]$Bound)
    if ($env:REPERE_FAKEAD_DHCP_NOMODULE) {
        throw [System.Management.Automation.CommandNotFoundException]::new("The term '$Command' is not recognized as a name of a cmdlet, function, script file, or executable program. Check the spelling of the name, or if a path was included, verify that the path is correct and try again.")
    }
    Write-FakeDhcpLog (Format-FakeCall $Command $Bound)
    $delay = 0.0
    if ([double]::TryParse("$env:REPERE_FAKEAD_DHCP_DELAY", [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$delay) -and $delay -gt 0) { Start-Sleep -Milliseconds ([int]($delay * 1000)) }
    if (-not $Bound.ContainsKey('ComputerName')) { return }
    $server = Find-FakeServer $Bound['ComputerName']
    if (-not $server -or (Test-FakeListed $server $env:REPERE_FAKEAD_DHCP_UNREACHABLE)) {
        throw (New-FakeCimError 'The client cannot connect to the destination specified in the request. Verify that the service on the destination is running and is accepting requests.' 0x80338012L)
    }
    $denied = if ($null -eq $env:REPERE_FAKEAD_DHCP_DENIED) { 'dhcp-03' } else { $env:REPERE_FAKEAD_DHCP_DENIED }
    if (Test-FakeListed $server $denied) { throw (New-FakeCimError 'Access is denied.' 0x80070005L) }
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

function Get-FakeAddressCount($Scope) {
    # How many addresses a scope's range has.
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
            New-FakeLease $ScopeId '10.0.1.71' '00-00-00-00-00-71' '' 'Declined' $now.AddDays(-2)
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
    # What Get-DhcpServerv4ScopeStatistics says of a scope, computed from its leases and reservations.
    $leases = @(Get-FakeLeaseList $Scope.Id)
    $inUse = @($leases | Where-Object { $_.AddressState -in 'Active', 'ActiveReservation' }).Count
    $free = [Math]::Max(0, (Get-FakeAddressCount $Scope) - $leases.Count)
    [pscustomobject]@{
        ScopeId = [System.Net.IPAddress]::Parse($Scope.Id); Free = [uint32]$free; InUse = [uint32]$inUse; Reserved = [uint32]@(Get-FakeReservationList $Scope.Id).Count
        Pending = [uint32]@($leases | Where-Object AddressState -EQ 'Offered').Count
        PercentageInUse = [single]$(if ($inUse + $free) { 100.0 * $inUse / ($inUse + $free) } else { 0 })
    }
}

function Get-FakeScopeOf($Server, [System.Net.IPAddress[]]$ScopeId) {
    # The scopes a server has: those asked for, or all of them. One it doesn't have is an error, as the module's.
    $mine = @($script:Scopes | Where-Object { $_.Servers -contains $Server.Name })
    if (-not $ScopeId) { return $mine }
    foreach ($id in $ScopeId) {
        $scope = $mine | Where-Object { $_.Id -eq $id.ToString() }
        if (-not $scope) { throw (New-FakeCimError "Failed to get the scope $id on the DHCP server $($Server.Name): the specified scope does not exist." 0x80070490L) }
        $scope
    }
}

function Get-DhcpServerInDC {
    # The servers authorized in AD: DnsName and IPAddress.
    [CmdletBinding()]
    param()
    $null = Enter-FakeCall 'Get-DhcpServerInDC' @{}
    foreach ($server in $script:Servers) { [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse($server.Address); DnsName = $server.Name } }
}

function Get-DhcpServerv4Scope {
    [CmdletBinding()]
    param([string]$ComputerName, [System.Net.IPAddress[]]$ScopeId)
    $server = Enter-FakeCall 'Get-DhcpServerv4Scope' $PSBoundParameters
    foreach ($scope in Get-FakeScopeOf $server $ScopeId) {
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
    $server = Enter-FakeCall 'Get-DhcpServerv4ScopeStatistics' $PSBoundParameters
    foreach ($scope in Get-FakeScopeOf $server $ScopeId) { Get-FakeStatistic $scope }
}

function Get-DhcpServerv4Failover {
    # The server's failover relationships: none is an error, as the real cmdlet's. Its code isn't one of Get-ErrorKind's, as the
    # real one's isn't known; Dhcp.ps1 takes any error without such a code for none.
    [CmdletBinding()]
    param([string]$ComputerName, [string]$Name)
    $server = Enter-FakeCall 'Get-DhcpServerv4Failover' $PSBoundParameters
    if ($script:Pair -notcontains $server.Name) {
        throw (New-FakeCimError "Failed to get the failover relationship on the DHCP server $($server.Name): the specified DHCP failover relationship does not exist." 0x80070490L)
    }
    $partner = $script:Pair | Where-Object { $_ -ne $server.Name }
    $relation = [pscustomobject]@{
        Name = $script:Pair -join '-'; PartnerServer = $partner; Mode = 'LoadBalance'; State = 'Normal'; LoadBalancePercent = [uint32]50
        ServerRole = $null; ReservePercent = $null; MaxClientLeadTime = [timespan]::FromHours(1); AutoStateTransition = $true
        ScopeId = [System.Net.IPAddress[]]@($script:Scopes | Where-Object { $_.Servers -contains $server.Name } | ForEach-Object { [System.Net.IPAddress]::Parse($_.Id) })
    }
    if (-not $Name -or $Name -eq $relation.Name) { $relation }
}

function Get-DhcpServerv4Lease {
    # A scope's leases (-ScopeId; with -AllLeases the expired ones and the entries of unused reservations too), or the lease of
    # an address (-IPAddress), an error when it has none.
    [CmdletBinding(DefaultParameterSetName = 'ScopeId')]
    param(
        [string]$ComputerName,
        [Parameter(Mandatory, ParameterSetName = 'ScopeId')] [System.Net.IPAddress[]]$ScopeId,
        [Parameter(ParameterSetName = 'ScopeId')] [switch]$AllLeases,
        [Parameter(Mandatory, ParameterSetName = 'IPAddress')] [System.Net.IPAddress[]]$IPAddress
    )
    $server = Enter-FakeCall 'Get-DhcpServerv4Lease' $PSBoundParameters
    if ($PSCmdlet.ParameterSetName -eq 'IPAddress') {
        foreach ($address in $IPAddress) {
            $lease = foreach ($scope in Get-FakeScopeOf $server) { Get-FakeLeaseList $scope.Id | Where-Object { $_.IPAddress.Equals($address) } }
            if (-not $lease) { throw (New-FakeCimError "Failed to get the lease of the address $address on the DHCP server $($server.Name): the specified IP address was not found." 0x80070490L) }
            $lease
        }
        return
    }
    foreach ($scope in Get-FakeScopeOf $server $ScopeId) {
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
    $server = Enter-FakeCall 'Get-DhcpServerv4Reservation' $PSBoundParameters
    if ($PSCmdlet.ParameterSetName -eq 'IPAddress') {
        foreach ($address in $IPAddress) {
            foreach ($scope in Get-FakeScopeOf $server) { Get-FakeReservationList $scope.Id | Where-Object { $_.IPAddress.Equals($address) } }
        }
        return
    }
    foreach ($scope in Get-FakeScopeOf $server $ScopeId) { Get-FakeReservationList $scope.Id }
}

Export-ModuleMember -Function Get-DhcpServerInDC, Get-DhcpServerv4Scope, Get-DhcpServerv4ScopeStatistics, Get-DhcpServerv4Failover, Get-DhcpServerv4Lease, Get-DhcpServerv4Reservation

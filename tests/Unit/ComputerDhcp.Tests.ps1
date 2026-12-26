# The Réseau (DHCP) card of a computer's Propriétés (ComputerDetails.ps1), without its window: which servers are asked for a
# computer's address, what the card shows of each answer (a lease, a reservation, a name that isn't the computer's, no lease,
# every server failed, one of them, no DNS, a time out), when it's left out, what Copier makes of it, and the read itself,
# end to end on the DHCP runspaces with the fake DhcpServer module and the fake DNS, for ORD-01, ORD-12, ORD-03 and the
# hooks of the fake module.

# The fake servers are named in the calls on purpose: they are what the card asks about.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingComputerNameHardcoded', '', Justification = 'The servers asked are the fake ones.')]
param()

# Fixed, so that what's said of the dates doesn't change with the day the tests run (the test cases need it before BeforeAll runs).
$script:Now = [datetime]'2026-12-10 12:00'

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $script:FakeDhcpModule = Join-Path $script:RepereSource 'FakeAD\FakeDhcp.psm1'
    $script:FakeADFile = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'
    Import-Module $script:FakeDhcpModule -Force -Global -ErrorAction Stop
    # What the runspaces get their language and the row builder's helpers from.
    $script:rowBuilderScript = $script:LanguageScript + [Environment]::NewLine + [string](Get-RepereRowBuilder)
    $script:Now = [datetime]'2026-12-10 12:00'
    $env:REPERE_FAKEAD_DHCP_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-computer-dhcp-tests-$PID.log"
    # The styles the cards' XAML names (StaticResource), as Initialize-Theme gives them to the application.
    $app = [System.Windows.Application]::Current
    if (-not $app) { $app = [System.Windows.Application]::new() }
    if (-not $app.Resources.Contains('Field')) { $app.Resources = [System.Windows.Markup.XamlReader]::Parse($script:SharedResources) }

    function Reset-ComputerDhcp {
        # As Repère starts with the fake AD: the fake servers as they are by default, nothing kept, their module the one asked for.
        foreach ($name in 'DENIED', 'UNREACHABLE', 'NOMODULE', 'DELAY', 'LEASES') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
        if (Test-Path -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG) { Remove-Item -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG }
        Clear-DhcpCache
        $script:DhcpModuleFound = $false
        $script:DhcpModuleCheckedAt = [datetime]::MinValue
        $script:fakeADModule = $script:FakeADFile
        $script:DhcpModule = $script:FakeDhcpModule
        # Every fake server added to the DHCP tab, in a parametres.json of the test's own: with four, none is read until added.
        $script:SettingsPath = Join-Path $TestDrive "$([guid]::NewGuid())\parametres.json"
        $null = Save-DhcpServerChoice 'dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
    }

    function Get-DhcpCall {
        # What the fake servers were asked since Reset-ComputerDhcp, one text each (Format-FakeCall's).
        if (Test-Path -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG) { @([System.IO.File]::ReadAllLines($env:REPERE_FAKEAD_DHCP_LOG) | Where-Object { $_ }) }
    }

    function Get-AskedServer {
        # The servers asked for a lease (-IPAddress), in the order, by their short names.
        @(Get-DhcpCall | Where-Object { $_ -like 'Get-DhcpServerv4Lease -ComputerName * -IPAddress *' } | ForEach-Object { Get-DhcpShortName (($_ -split ' ')[2]) })
    }

    function New-TestServer([string[]]$Name = @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local')) {
        # The servers AD authorizes, as Get-DhcpServerList has them.
        ConvertTo-DhcpServer @($Name | ForEach-Object { [pscustomobject]@{ DnsName = $_; IPAddress = '10.0.0.1' } })
    }

    function New-TestLeaseRow([string]$Address = '10.0.1.11', [string]$HostName = 'ord-01.demo.local', [string]$State = 'Active', $Expires = $script:Now.AddDays(6).AddHours(3), [string]$Server = 'dhcp-01.demo.local', [datetime]$Now = $script:Now) {
        # A lease as Find-DhcpLease gives it (its ScopeName empty).
        ConvertTo-DhcpLeaseRow ([pscustomobject]@{
                IPAddress = [System.Net.IPAddress]::Parse($Address); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = '00-15-5d-0a-12-01'
                HostName = $HostName; AddressState = $State; LeaseExpiryTime = $Expires; Description = $null
            }) $Server '' $Now
    }

    function New-TestAnswer([string]$Server, $Lease = $null, [string]$Problem = '') {
        [pscustomobject]@{ Server = $Server; Address = '10.0.1.11'; Lease = $Lease; Problem = $Problem; ReadAt = $script:Now }
    }

    function New-TestResult {
        # Read-ComputerDhcp's answer: a computer found at 10.0.1.11 on four checked servers unless said otherwise.
        param([object[]]$Answers = @(), [string]$Name = 'ord-01.demo.local', [string]$Address = '10.0.1.11', [string]$DnsProblem = '', [string]$ListProblem = '', [int]$ServerCount = 4, [int]$CheckedCount = 4)
        [pscustomobject]@{
            Name = $Name; Address = $Address; DnsProblem = $DnsProblem; ServerList = $null; ListProblem = $ListProblem; ServerCount = $ServerCount
            CheckedCount = $CheckedCount; Answers = $Answers; ReadAt = $script:Now
        }
    }

    function Get-TestCard($Result, [string]$Name = 'ORD-01', [object[]]$Server = @(), [object[]]$Read = @()) {
        Get-ComputerDhcpCard @{ Result = $Result; Problem = '' } $Name $Server $Read $script:Now
    }

    function Get-CardRow($Card, [string]$Id) {
        # One row of a card: label, value, id and tone.
        foreach ($row in $Card.Rows) { if ($row[2] -eq $Id) { return , $row } }
    }

    function New-TestScope([string]$Id, [string]$Name) {
        [pscustomobject]@{
            ScopeId = [System.Net.IPAddress]::Parse($Id); SubnetMask = [System.Net.IPAddress]::Parse('255.255.255.0'); Name = $Name; State = 'Active'
            StartRange = [System.Net.IPAddress]::Parse(($Id -replace '\.0$', '.10')); EndRange = [System.Net.IPAddress]::Parse(($Id -replace '\.0$', '.209'))
            LeaseDuration = [timespan]::FromDays(8); Description = ''
        }
    }

    function New-TestServerRead([string]$Server, [string[]]$ScopeId = @(), [string]$Partner = '', [string]$Problem = '') {
        # A server read as Read-DhcpServer gives it, its scopes in failover with $Partner when it has one.
        $read = New-DhcpServerRead $Server $Problem
        $read.Scopes = @($ScopeId | ForEach-Object { ConvertTo-DhcpScopeRow (New-TestScope $_ "Scope $_") $null $Server $Partner })
        if ($Partner) { $read.Failover = @([pscustomobject]@{ Name = 'pair'; Partner = $Partner; ScopeIds = $ScopeId; Mode = 'LoadBalance'; State = 'Normal' }) }
        $read
    }

    function New-TestState([string]$Name = 'ORD-01', [string]$HostName = '') {
        # A Propriétés window's state as far as the DHCP card goes: the row as Show-ComputerDetail makes it, its copy of the
        # grid's row with the name the grid has for the computer.
        $computer = if ($HostName) { [pscustomobject]@{ HostName = $HostName } }
        @{ Row = [pscustomobject]@{ Name = $Name; Domain = 'demo.local'; DistinguishedName = "CN=$Name,OU=Postes,DC=demo,DC=local"; Computer = $computer }
           Dhcp = $null; DhcpStarted = $false; DhcpReading = $false; DhcpAgain = $false; Body = $null }
    }

    function Wait-ComputerDhcp($State) {
        # The card's read, ended: its OnDone has run (the window's timer does it in Repère).
        for ($i = 0; $i -lt 400 -and $State.DhcpReading; $i++) { Start-Sleep -Milliseconds 100; Complete-BackgroundRead }
        if ($State.DhcpReading) { throw 'The DHCP read did not end.' }
    }

    function Invoke-ComputerDhcpRead([string]$Name, [string]$HostName) {
        # The read of a computer, as the window starts it, on the DHCP runspaces; its state once it ended.
        $state = New-TestState $Name $HostName
        Start-ComputerDhcpRead $state
        Wait-ComputerDhcp $state
        $state
    }

    function Save-DhcpServerRead {
        # What the DHCP tab keeps once it has been opened: the servers AD authorizes and each one's read.
        $list = Get-DhcpServerList
        Set-DhcpServerListCache $list
        foreach ($each in $list.Servers) { Set-DhcpServerCache (Read-DhcpServer $each.Name) }
        $list
    }

    function Read-TestComputer([string]$Name, [string]$Domain = 'demo.local') {
        # Propriétés of a computer of the fake AD, read as the window reads it.
        $computer = Get-ADComputer -Server $Domain -Filter "Name -eq '$Name'" | Select-Object -First 1
        $row = [pscustomobject]@{ Name = $Name; Domain = $Domain; DistinguishedName = [string]$computer.DistinguishedName; Computer = $null }
        Read-ComputerDetail $row $Domain
    }
}

AfterAll {
    Reset-ComputerDhcp
    Remove-Item Env:\REPERE_FAKEAD_DHCP_LOG -ErrorAction Ignore
    if ($script:DhcpReadPool) { $script:DhcpReadPool.Dispose(); $script:DhcpReadPool = $null }
    if ($script:ComputerDhcpReadPool) { $script:ComputerDhcpReadPool.Dispose(); $script:ComputerDhcpReadPool = $null }
    if (Test-Path variable:script:fakeADModule) { Remove-Variable fakeADModule -Scope Script }
    Remove-Module FakeDhcp -Force -ErrorAction Ignore
}

Describe 'The DNS name the card asks for' {
    It '<Case>' -ForEach @(
        @{ Case = 'the grid''s own, when AD has it'; Row = @{ Name = 'ORD-01'; Domain = 'demo.local'; Computer = @{ HostName = 'ord-01.demo.local' } }; Expected = 'ord-01.demo.local' }
        @{ Case = 'a trailing dot goes'; Row = @{ Name = 'ORD-01'; Domain = 'demo.local'; Computer = @{ HostName = 'ord-01.demo.local.' } }; Expected = 'ord-01.demo.local' }
        @{ Case = 'the bare name the grid has when AD has no DNS name, with its domain'; Row = @{ Name = 'ORD-03'; Domain = 'demo.local'; Computer = @{ HostName = 'ORD-03' } }; Expected = 'ORD-03.demo.local' }
        @{ Case = 'the name and domain of the row when it has no grid row'; Row = @{ Name = 'ORD-03'; Domain = 'nord.demo.local'; Computer = $null }; Expected = 'ORD-03.nord.demo.local' }
        @{ Case = 'the bare name when there is no domain either'; Row = @{ Name = 'ORD-03'; Domain = ''; Computer = $null }; Expected = 'ORD-03' }
        @{ Case = 'none for a computer without a name'; Row = @{ Name = ''; Domain = 'demo.local'; Computer = $null }; Expected = '' }
    ) {
        $row = [pscustomobject]@{ Name = $Row.Name; Domain = $Row.Domain; Computer = $(if ($Row.Computer) { [pscustomobject]$Row.Computer }) }
        Get-ComputerDhcpName $row | Should -BeExactly $Expected
    }

    It 'a grid row with no HostName property is the row''s name and domain' {
        Get-ComputerDhcpName ([pscustomobject]@{ Name = 'ORD-02'; Domain = 'demo.local'; Computer = [pscustomobject]@{ ComputerName = 'ORD-02' } }) | Should -BeExactly 'ORD-02.demo.local'
    }

    It 'the address is asked of the DNS only, never of the local network (LLMNR, NetBIOS), where any machine can answer' {
        Mock Resolve-DnsName { [pscustomobject]@{ Name = $Name; Type = 'A'; IPAddress = '10.0.1.11' } }
        (Resolve-ComputerDhcpAddress 'ord-01.demo.local').Address | Should -BeExactly '10.0.1.11'
        Should -Invoke Resolve-DnsName -Times 1 -Exactly -ParameterFilter { $DnsOnly -and $Name -eq 'ord-01.demo.local' }
    }
}

Describe 'Which servers are asked' {
    BeforeAll { $script:Servers = New-TestServer }

    It 'every server given, in name order, when none was read yet' {
        @(Select-ComputerDhcpServer @($script:Servers[3], $script:Servers[1], $script:Servers[0], $script:Servers[2]) '10.0.1.11' @()).Short | Should -Be 'DHCP-01', 'DHCP-02', 'DHCP-03', 'DHCP-NORD'
    }

    It 'first those with a scope that holds the address, once their scopes are known, then those not read, each in name order' {
        $reads = @(
            New-TestServerRead 'dhcp-01.demo.local' @('10.0.1.0', '10.0.4.0') 'dhcp-02.demo.local'
            New-TestServerRead 'dhcp-02.demo.local' @('10.0.1.0', '10.0.4.0') 'dhcp-01.demo.local'
            New-TestServerRead 'dhcp-nord.nord.demo.local' @('10.0.2.0')
        )
        # dhcp-03 wasn't read: after the two that hold the address, though its name comes before dhcp-nord's.
        @(Select-ComputerDhcpServer $script:Servers '10.0.1.11' $reads).Short | Should -Be 'DHCP-01', 'DHCP-02', 'DHCP-03'
        @(Select-ComputerDhcpServer $script:Servers '10.0.2.23' $reads).Short | Should -Be 'DHCP-NORD', 'DHCP-03'
    }

    It 'a server not read comes after the ones whose scopes hold the address, whatever its name' {
        $reads = @((New-TestServerRead 'dhcp-nord.nord.demo.local' @('10.0.1.0')), (New-TestServerRead 'dhcp-02.demo.local' @('10.0.1.0')))
        @(Select-ComputerDhcpServer $script:Servers '10.0.1.11' $reads).Short | Should -Be 'DHCP-02', 'DHCP-NORD', 'DHCP-01', 'DHCP-03'
    }

    It 'a server read that failed doesn''t say what it has: it is asked' {
        $reads = @((New-TestServerRead 'dhcp-03.demo.local' @() '' 'accès refusé (Utilisateurs DHCP)'), (New-TestServerRead 'dhcp-nord.nord.demo.local' @('10.0.2.0')))
        @(Select-ComputerDhcpServer @($script:Servers[2], $script:Servers[3]) '10.0.1.11' $reads).Short | Should -Be 'DHCP-03'
    }

    It 'none for an address no scope holds, and nothing without servers' {
        $reads = @($script:Servers | ForEach-Object { New-TestServerRead $_.Name @('10.0.2.0') })
        @(Select-ComputerDhcpServer $script:Servers '10.0.9.9' $reads).Count | Should -Be 0
        @(Select-ComputerDhcpServer @() '10.0.1.11' @()).Count | Should -Be 0
    }
}

Describe 'The leases asked for, one server after the other' {
    BeforeEach { Reset-ComputerDhcp }
    AfterEach { Reset-ComputerDhcp }

    It 'servers not read are asked in name order, up to the first lease: the ones after it aren''t' {
        $servers = New-TestServer
        $answers = @(Get-ComputerDhcpAnswer $servers '10.0.1.11' @())
        $answers.Count | Should -Be 1
        $answers[0].Lease.Name | Should -BeExactly 'ORD-01'
        Get-AskedServer | Should -Be 'DHCP-01'
        Get-DhcpCall | Where-Object { $_ -match 'dhcp-(02|03|nord)' } | Should -BeNullOrEmpty
    }

    It 'the servers that hold the address are asked first, and once one gave the lease, its failover partner and the rest aren''t' {
        $list = Save-DhcpServerRead
        $reads = @($list.Servers | ForEach-Object { Get-DhcpServerCache $_.Name })
        Reset-ComputerDhcp
        $answers = @(Get-ComputerDhcpAnswer (Get-DhcpAddedServer $list.Servers @($list.Servers.Name)) '10.0.1.11' $reads)
        $answers.Count | Should -Be 1
        $answers[0].Lease.Name | Should -BeExactly 'ORD-01'
        Get-AskedServer | Should -Be 'DHCP-01'
        Get-DhcpCall | Where-Object { $_ -match 'dhcp-(02|03|nord)' } | Should -BeNullOrEmpty
    }

    It 'a partner is asked when the first one fails, and gives the lease: the server not read isn''t' {
        $list = Save-DhcpServerRead
        $reads = @($list.Servers | ForEach-Object { Get-DhcpServerCache $_.Name })
        Reset-ComputerDhcp
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-01'
        $answers = @(Get-ComputerDhcpAnswer (Get-DhcpAddedServer $list.Servers @($list.Servers.Name)) '10.0.1.11' $reads)
        Get-AskedServer | Should -Be 'DHCP-01', 'DHCP-02'
        $answers[0].Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        $answers[1].Lease.Name | Should -BeExactly 'ORD-01'
    }

    It 'no lease anywhere: every server that may have it is asked, not those whose scopes say they haven''t' {
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-02'
        $servers = New-TestServer
        $reads = @((New-TestServerRead 'dhcp-01.demo.local' @('10.0.2.0')), (New-TestServerRead 'dhcp-nord.nord.demo.local' @('10.0.2.0')))
        $answers = @(Get-ComputerDhcpAnswer $servers '10.0.9.9' $reads)
        # Neither read holds the address: only the servers not read are asked, dhcp-02 failing and dhcp-03 having no lease.
        $answers.Server | Should -Be 'dhcp-02.demo.local', 'dhcp-03.demo.local'
        Get-AskedServer | Should -Be 'DHCP-02', 'DHCP-03'
        $answers[0].Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
    }

    It 'a server that failed a moment ago isn''t asked again: its failure is its answer, marked Kept' {
        $servers = New-TestServer 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        $answers = @(Get-ComputerDhcpAnswer $servers '10.0.1.11' @() @{ 'dhcp-01.demo.local' = 'le serveur ne répond pas' })
        Get-AskedServer | Should -Be 'DHCP-02'
        $answers.Count | Should -Be 2
        $answers[0].Server | Should -BeExactly 'dhcp-01.demo.local'
        $answers[0].Problem | Should -BeExactly 'le serveur ne répond pas'
        $answers[0].Kept | Should -BeTrue
        $answers[1].Lease.Name | Should -BeExactly 'ORD-01'
        $answers[1].PSObject.Properties['Kept'] | Should -BeNullOrEmpty
    }

    It 'a server with no lease for the address says so without a problem' {
        $servers = New-TestServer 'dhcp-nord.nord.demo.local'
        $answers = @(Get-ComputerDhcpAnswer $servers '10.0.1.11' @())
        $answers.Count | Should -Be 1
        $answers[0].Lease | Should -BeNullOrEmpty
        $answers[0].Problem | Should -BeNullOrEmpty
    }
}

Describe 'What the card shows' {
    BeforeAll {
        $script:Servers = New-TestServer
        $script:Failed = New-TestAnswer 'dhcp-03.demo.local' $null 'accès refusé (Utilisateurs DHCP)'
    }

    It 'while it reads: one line, Lecture…, and nothing to look for yet' {
        $card = Get-ComputerDhcpCard @{ Result = $null; Problem = '' } 'ORD-01'
        $card.Reading | Should -BeTrue
        $card.Line | Should -BeExactly 'Lecture…'
        $card.Rows.Count | Should -Be 0
        $card.Address | Should -BeNullOrEmpty
    }

    It 'a read that failed or ran out of time: its reason, in amber' {
        $card = Get-ComputerDhcpCard @{ Result = $null; Problem = 'pas de réponse en 30 secondes' } 'ORD-01'
        $card.Reading | Should -BeFalse
        $card.Line | Should -BeExactly 'Non lu : pas de réponse en 30 secondes'
        $card.Tone | Should -BeExactly 'warn'
    }

    It 'a lease: its address, MAC, server, scope, expiry and reservation, none of it in amber, and the address to look for' {
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow))))
        $card.Rows.Count | Should -Be 6
        @($card.Rows | ForEach-Object { $_[2] }) | Should -Be 'ip', 'mac', 'server', 'scope', 'lease', 'reservation'
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.11 · bail actif'
        (Get-CardRow $card 'mac')[1] | Should -BeExactly '00-15-5D-0A-12-01'
        (Get-CardRow $card 'server')[1] | Should -BeExactly 'DHCP-01'
        (Get-CardRow $card 'scope')[1] | Should -BeExactly '10.0.1.0'
        (Get-CardRow $card 'lease')[1] | Should -BeExactly 'expire dans 6 jours'
        (Get-CardRow $card 'reservation')[1] | Should -BeExactly 'aucune'
        @($card.Rows | Where-Object { $_.Count -gt 3 -and $_[3] }).Count | Should -Be 0
        $card.Address | Should -BeExactly '10.0.1.11'
        $card.Warn | Should -BeNullOrEmpty
        $card.Note | Should -BeNullOrEmpty
        $card.Line | Should -BeNullOrEmpty
    }

    It 'a reservation: oui, and a lease that never ends' {
        $lease = New-TestLeaseRow -State 'ActiveReservation' -Expires $null
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease)))
        (Get-CardRow $card 'reservation')[1] | Should -BeExactly 'oui'
        (Get-CardRow $card 'lease')[1] | Should -BeExactly 'n''expire pas'
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.11 · réservé'
    }

    It 'a declined address is an address conflict, not a stale DNS record: no name row, its own warning' {
        $lease = New-TestLeaseRow -HostName 'BAD_ADDRESS' -State 'Declined'
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease)))
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.11 · refusé'
        Get-CardRow $card 'name' | Should -BeNullOrEmpty
        $card.Warn | Should -BeExactly 'Adresse refusée par un client : conflit d''adresse ?'
        $card.Warn | Should -Not -Match 'DNS'
        # Whatever name the server gives it.
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow -HostName 'BAD_ADDRESS' -State 'Active'))))
        $card.Warn | Should -BeExactly 'Adresse refusée par un client : conflit d''adresse ?'
    }

    It 'an expired lease at the address says its state and when it ended, and still names a computer that isn''t this one' {
        $lease = New-TestLeaseRow -State 'Expired' -HostName 'tablette-reunion.demo.local' -Expires $script:Now.AddDays(-3)
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease)))
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.11 · expiré'
        (Get-CardRow $card 'lease')[1] | Should -BeExactly 'expiré il y a 3 jours'
        (Get-CardRow $card 'name')[1] | Should -BeExactly 'tablette-reunion.demo.local'
    }

    It 'a lease that ended says how long ago, and its state' {
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow -State 'Expired' -Expires $script:Now.AddDays(-95)))))
        (Get-CardRow $card 'lease')[1] | Should -BeExactly 'expiré il y a 3 mois'
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.11 · expiré'
    }

    It 'the scope by its name and prefix, and the failover partner, when the reads kept know them' {
        $reads = @((New-TestServerRead 'dhcp-01.demo.local' @('10.0.1.0') 'dhcp-02.demo.local'), (New-TestServerRead 'dhcp-02.demo.local' @('10.0.1.0') 'dhcp-01.demo.local'))
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow)))) 'ORD-01' $script:Servers $reads
        (Get-CardRow $card 'server')[1] | Should -BeExactly 'DHCP-01 ⇄ DHCP-02, en basculement'
        (Get-CardRow $card 'scope')[1] | Should -BeExactly 'Scope 10.0.1.0 · 10.0.1.0/24'
    }

    It 'a server alone, though others were read: its short name only' {
        $reads = @((New-TestServerRead 'dhcp-01.demo.local' @('10.0.1.0')), (New-TestServerRead 'dhcp-02.demo.local' @('10.0.1.0')))
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow)))) 'ORD-01' $script:Servers $reads
        (Get-CardRow $card 'server')[1] | Should -BeExactly 'DHCP-01'
    }

    It 'a name in DHCP that is the computer''s, in any case and with any domain, isn''t a row' {
        foreach ($hostName in 'ord-01.demo.local', 'ORD-01', 'Ord-01.nord.demo.local') {
            $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow -HostName $hostName))))
            Get-CardRow $card 'name' | Should -BeNullOrEmpty -Because $hostName
            $card.Warn | Should -BeNullOrEmpty -Because $hostName
        }
    }

    It 'a lease with no name says nothing of one' {
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow -HostName ''))))
        Get-CardRow $card 'name' | Should -BeNullOrEmpty
        $card.Warn | Should -BeNullOrEmpty
    }

    It 'another computer''s name at the address: the stale DNS, in amber, with its sentence' {
        $lease = New-TestLeaseRow -Address '10.0.1.22' -HostName 'tablette-reunion.demo.local'
        $result = New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease)) -Name 'ord-12.demo.local' -Address '10.0.1.22'
        $card = Get-TestCard $result 'ORD-12'
        $name = Get-CardRow $card 'name'
        $name[0] | Should -BeExactly 'Nom dans DHCP'
        $name[1] | Should -BeExactly 'tablette-reunion.demo.local'
        $name[3] | Should -BeExactly 'warn'
        $card.Warn | Should -BeExactly 'Le DNS donne 10.0.1.22 pour ORD-12 : un ancien enregistrement ?'
        $card.Address | Should -BeExactly '10.0.1.22'
    }

    It 'the name of the computer''s DNS name in AD, not its own: shown, with no warning (renamed in AD, or pointed elsewhere)' {
        # SRV-PAIE's lease, found by a dNSHostName that names it: a computer renamed in AD, or one whose dNSHostName someone
        # set to another machine's. Not a stale DNS record, but the card says whose lease it is.
        $lease = New-TestLeaseRow -Address '10.0.1.40' -HostName 'srv-paie.demo.local'
        $result = New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease)) -Name 'srv-paie.demo.local' -Address '10.0.1.40'
        $card = Get-TestCard $result 'EVIL-PC'
        $name = Get-CardRow $card 'name'
        $name[0] | Should -BeExactly 'Nom dans DHCP'
        $name[1] | Should -BeExactly 'srv-paie.demo.local'
        $name.Count | Should -Be 3 -Because 'no amber tone'
        $card.Warn | Should -BeNullOrEmpty
        (Get-CardRow (Get-TestCard $result 'SRV-PAIE') 'name') | Should -BeNullOrEmpty
    }

    It 'no lease on the servers asked: one line, and the address to look for' {
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-nord.nord.demo.local')))
        $card.Line | Should -BeExactly 'Aucun bail pour 10.0.1.11 sur les serveurs DHCP ajoutés'
        $card.Tone | Should -BeNullOrEmpty
        $card.Note | Should -BeNullOrEmpty
        $card.Rows.Count | Should -Be 0
        $card.Address | Should -BeExactly '10.0.1.11'
    }

    It 'no lease, and no server to ask because no scope holds the address: a line that says so' {
        $card = Get-TestCard (New-TestResult @())
        $card.Line | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 10.0.1.11'
        $card.Tone | Should -BeNullOrEmpty
        $card.Address | Should -BeExactly '10.0.1.11'
    }

    It 'a name that is the computer''s in AD or in the DNS asked is not a stale record: <Case>' -ForEach @(
        # The DNS name differs from the computer's own: its Nom dans DHCP row is shown, without the warning (R2-12).
        @{ Case = 'the AD name differs, the DNS name is the PC''s'; HostName = 'vieux-pc.demo.local'; Name = 'vieux-pc.demo.local'; Warned = $false; Row = $true }
        @{ Case = 'the AD name is the PC''s'; HostName = 'ord-01.demo.local'; Name = 'vieux-pc.demo.local'; Warned = $false; Row = $false }
        @{ Case = 'neither is the lease''s'; HostName = 'tablette-reunion.demo.local'; Name = 'vieux-pc.demo.local'; Warned = $true; Row = $true }
    ) {
        $lease = New-TestLeaseRow -HostName $HostName
        $card = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease)) -Name $Name) 'ORD-01'
        [bool](Get-CardRow $card 'name') | Should -Be $Row
        [bool]$card.Warn | Should -Be $Warned
    }

    It 'every server asked failed: the reasons, each once, with the servers that gave it, in amber' {
        $answers = @($script:Failed, (New-TestAnswer 'dhcp-01.demo.local' $null 'le serveur ne répond pas'), (New-TestAnswer 'dhcp-02.demo.local' $null 'le serveur ne répond pas'))
        $card = Get-TestCard (New-TestResult $answers)
        $card.Line | Should -BeExactly 'DHCP-03 : accès refusé (Utilisateurs DHCP) ; DHCP-01, DHCP-02 : le serveur ne répond pas'
        $card.Tone | Should -BeExactly 'warn'
        $card.Rows.Count | Should -Be 0
    }

    It 'one server failed and another found the lease: the lease, and no word of the failure' {
        $card = Get-TestCard (New-TestResult @($script:Failed, (New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow))))
        $card.Rows.Count | Should -Be 6
        $card.Note | Should -BeNullOrEmpty
        $card.Line | Should -BeNullOrEmpty
    }

    It 'one server failed and the others had no lease: no lease, the failure under it' {
        $card = Get-TestCard (New-TestResult @($script:Failed, (New-TestAnswer 'dhcp-nord.nord.demo.local')))
        $card.Line | Should -BeExactly 'Aucun bail pour 10.0.1.11 sur les serveurs DHCP ajoutés'
        $card.Note | Should -BeExactly 'DHCP-03 : accès refusé (Utilisateurs DHCP)'
    }

    It 'no DNS name: one line' {
        (Get-TestCard (New-TestResult -Name '' -Address '')).Line | Should -BeExactly 'Pas de nom DNS pour cet ordinateur'
    }

    It 'no IPv4 address from the DNS: one line, with the DNS''s reason when it gave one, and nothing to look for' {
        $card = Get-TestCard (New-TestResult -Name 'ORD-03.demo.local' -Address '' -DnsProblem 'DNS name does not exist')
        $card.Line | Should -BeExactly 'Pas d''adresse IPv4 dans le DNS pour ORD-03.demo.local : DNS name does not exist'
        $card.Address | Should -BeNullOrEmpty
        (Get-TestCard (New-TestResult -Name 'ORD-03.demo.local' -Address '')).Line | Should -BeExactly 'Pas d''adresse IPv4 dans le DNS pour ORD-03.demo.local'
    }


    It 'a read that found no server to ask says why, as it was asked for: <Case>' -ForEach @(
        @{ Case = 'AD authorizes no server'; Parameters = @{ ServerCount = 0; CheckedCount = 0 }; Line = 'Aucun serveur DHCP n''est autorisé dans l''AD.'; Tone = '' }
        @{ Case = 'no server is added on the DHCP page'; Parameters = @{ CheckedCount = 0 }; Line = 'Aucun serveur ajouté sur la page DHCP.'; Tone = '' }
        @{ Case = 'the servers couldn''t be listed'; Parameters = @{ ListProblem = 'accès refusé' }; Line = 'Non lu : accès refusé'; Tone = 'warn' }
    ) {
        $card = Get-TestCard (New-TestResult -Address '' @Parameters)
        $card.Line | Should -BeExactly $Line
        $card.Tone | Should -BeExactly $Tone
        $card.Rows.Count | Should -Be 0
        $card.Address | Should -BeNullOrEmpty
    }

    It 'before the read is asked for: its button only, nothing said and nothing to look for' {
        $card = Get-ComputerDhcpCard @{ Result = $null; Problem = ''; Idle = $true } 'ORD-01'
        $card.Idle | Should -BeTrue
        $card.Reading | Should -BeFalse
        $card.Line | Should -BeNullOrEmpty
        $card.Address | Should -BeNullOrEmpty
        $body = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDhcpBodyXaml $card -Standalone))
        $body.FindName('computer_detail_dhcp_read').Content | Should -BeExactly 'Lire le bail'
        $body.Children.Count | Should -Be 1
        # Once asked, the button is gone.
        $reading = Get-ComputerDhcpCard @{ Result = $null; Problem = '' } 'ORD-01'
        ([System.Windows.Markup.XamlReader]::Parse((Get-ComputerDhcpBodyXaml $reading -Standalone))).FindName('computer_detail_dhcp_read') | Should -BeNullOrEmpty
    }

    It 'left out when there is no read at all (no module here, or no server in the list kept)' {
        Get-ComputerDhcpCard $null 'ORD-01' | Should -BeNullOrEmpty
    }
}

Describe 'The card''s XAML' {
    BeforeAll { $script:Detail = Read-TestComputer 'ORD-01' }
    BeforeEach { Reset-ComputerDhcp }
    AfterEach { Reset-ComputerDhcp }

    It 'comes after Connexion, read only, with Voir dans DHCP off until there is an address, and each name once' {
        $card = Get-ComputerDhcpCard @{ Result = $null; Problem = '' } 'ORD-01'
        $xaml = Get-ComputerDetailXaml $script:Detail $card
        foreach ($name in 'computer_detail_dhcp_card', 'computer_detail_dhcp_content', 'computer_detail_dhcp_state', 'user_section_reseau', 'user_section_body_reseau') { $xaml | Should -Match "x:Name=`"$name`"" }
        $xaml | Should -Match 'x:Name="computer_detail_dhcp_open"[^>]* IsEnabled="False"'
        $xaml.IndexOf('user_section_connexion') | Should -BeLessThan $xaml.IndexOf('user_section_reseau')
        $xaml.IndexOf('user_section_reseau') | Should -BeLessThan $xaml.IndexOf('user_section_securite')
        $twice = @([regex]::Matches($xaml, 'x:Name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
        $twice | Should -BeNullOrEmpty
        $body = [System.Windows.Markup.XamlReader]::Parse($xaml)
        $body.FindName('computer_detail_dhcp_state').Text | Should -BeExactly 'Lecture…'
        $body.FindName('computer_detail_dhcp_open').IsEnabled | Should -BeFalse
    }

    It 'has no card for a computer whose card is left out: no card, no line' {
        $xaml = Get-ComputerDetailXaml $script:Detail
        $xaml | Should -Not -Match 'computer_detail_dhcp'
        $xaml | Should -Not -Match 'user_section_reseau'
        $xaml = Get-ComputerDetailXaml $script:Detail $null
        $xaml | Should -Not -Match 'computer_detail_dhcp'
    }

    It 'shows a lease as rows named for UI Automation, and its warning' {
        $lease = New-TestLeaseRow -Address '10.0.1.22' -HostName 'tablette-reunion.demo.local'
        $result = New-TestResult @((New-TestAnswer 'dhcp-03.demo.local' $null 'accès refusé (Utilisateurs DHCP)'), (New-TestAnswer 'dhcp-01.demo.local' $lease)) -Address '10.0.1.22'
        $card = Get-TestCard $result 'ORD-12'
        $body = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDhcpBodyXaml $card -Standalone))
        $body.FindName('computer_detail_dhcp_ip').Text | Should -BeExactly '10.0.1.22 · bail actif'
        $body.FindName('computer_detail_dhcp_mac').Text | Should -BeExactly '00-15-5D-0A-12-01'
        $body.FindName('computer_detail_dhcp_name').Text | Should -BeExactly 'tablette-reunion.demo.local'
        $body.FindName('computer_detail_dhcp_warn').Text | Should -BeExactly 'Le DNS donne 10.0.1.22 pour ORD-12 : un ancien enregistrement ?'
        $body.FindName('computer_detail_dhcp_note') | Should -BeNullOrEmpty
        $body.FindName('computer_detail_dhcp_state') | Should -BeNullOrEmpty
        # Without a lease, the failures are the note, under the line.
        $none = Get-TestCard (New-TestResult @((New-TestAnswer 'dhcp-03.demo.local' $null 'accès refusé (Utilisateurs DHCP)'), (New-TestAnswer 'dhcp-nord.nord.demo.local')))
        $noLease = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDhcpBodyXaml $none -Standalone))
        $noLease.FindName('computer_detail_dhcp_state').Text | Should -BeExactly 'Aucun bail pour 10.0.1.11 sur les serveurs DHCP ajoutés'
        $noLease.FindName('computer_detail_dhcp_note').Text | Should -BeExactly 'DHCP-03 : accès refusé (Utilisateurs DHCP)'
        # Texts that read like markup or a binding are shown as they are.
        $hostile = Get-ComputerDhcpCard @{ Result = $null; Problem = '<b>{Binding Path=X}</b> & "x"' } 'ORD-01'
        ([System.Windows.Markup.XamlReader]::Parse((Get-ComputerDhcpBodyXaml $hostile -Standalone))).FindName('computer_detail_dhcp_state').Text | Should -BeExactly 'Non lu : <b>{Binding Path=X}</b> & "x"'
    }
}

Describe 'The card in the window, filled in place' {
    BeforeAll {
        $script:Detail = Read-TestComputer 'ORD-01'
        function New-TestWindowState {
            # The window's state with its cards built as Update-ComputerDetail builds them, the DHCP card as it stands.
            $state = New-TestState 'ORD-01' 'ord-01.demo.local'
            $state.Detail = $script:Detail
            $state.Dhcp = @{ Result = $null; Problem = '' }
            $holder = [System.Windows.Controls.ContentControl]::new()
            $holder.Content = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailXaml $script:Detail (Get-ComputerDhcpCardOf $state)))
            $state.Body = $holder
            $state
        }
        # The DHCP tab's search (DhcpPage.ps1), which the card's link calls: what it was asked for.
        function Show-DhcpSearch([string]$Address, [string]$Server) { $script:Searched = $Address; $script:SearchedAt = $Server }
        function Get-ShownText($State, [string]$Id) {
            $content = $State.Body.Content.FindName('computer_detail_dhcp_content').Content
            $control = $content.FindName("computer_detail_dhcp_$Id")
            if ($control) { $control.Text }
        }
    }
    BeforeEach {
        Reset-ComputerDhcp
        $script:Searched = $null
        Mock Show-DetailNotice { $script:Notice = $Text }
    }
    AfterEach { Reset-ComputerDhcp }

    It 'a lease replaces Lecture… in the card only, and Voir dans DHCP opens the DHCP tab on its address' {
        $state = New-TestWindowState
        $before = $state.Body.Content
        Get-ShownText $state 'state' | Should -BeExactly 'Lecture…'
        $state.Body.Content.FindName('computer_detail_dhcp_open').IsEnabled | Should -BeFalse
        $state.DhcpReading = $true
        Complete-ComputerDhcpRead @{ State = $state; Seconds = 30 } (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow)))) $null $false
        [object]::ReferenceEquals($state.Body.Content, $before) | Should -BeTrue -Because 'the body isn''t rebuilt'
        $state.DhcpReading | Should -BeFalse
        Get-ShownText $state 'ip' | Should -BeExactly '10.0.1.11 · bail actif'
        Get-ShownText $state 'state' | Should -BeNullOrEmpty
        $state.Body.Content.FindName('computer_detail_dhcp_card').Visibility | Should -Be 'Visible'
        $state.Body.Content.FindName('computer_detail_dhcp_open').IsEnabled | Should -BeTrue
        Show-ComputerDhcpSearch $state
        $script:Searched | Should -BeExactly '10.0.1.11'
        $script:SearchedAt | Should -BeExactly 'dhcp-01.demo.local' -Because 'its lease is on that server'
        $script:Notice | Should -BeExactly 'Recherche lancée dans DHCP.'
    }

    It 'a time out says why on the card''s line, with the AD cards as they are' {
        $state = New-TestWindowState
        $state.DhcpReading = $true
        Complete-ComputerDhcpRead @{ State = $state; Seconds = 45 } $null 'pas de réponse du contrôleur de domaine après 45 secondes' $true
        Get-ShownText $state 'state' | Should -BeExactly 'Non lu : pas de réponse en 45 secondes'
        $state.Body.Content.FindName('computer_detail_dhcp_open').IsEnabled | Should -BeFalse
        $state.Body.Content.FindName('computer_detail_name') | Should -Not -BeNullOrEmpty
    }

    It 'a read that failed says why too' {
        $state = New-TestWindowState
        Complete-ComputerDhcpRead @{ State = $state; Seconds = 45 } $null 'The running command stopped.' $false
        Get-ShownText $state 'state' | Should -BeExactly 'Non lu : The running command stopped.'
    }

    It 'a card that turns out to be left out goes, and comes back with the next read' {
        $state = New-TestWindowState
        $state.Dhcp = $null
        Update-ComputerDhcpCard $state
        $state.Body.Content.FindName('computer_detail_dhcp_card').Visibility | Should -Be 'Collapsed'
        $state.Body.Content.FindName('computer_detail_dhcp_open').IsEnabled | Should -BeFalse
        $state.Dhcp = @{ Result = $null; Problem = '' }
        Update-ComputerDhcpCard $state
        $state.Body.Content.FindName('computer_detail_dhcp_card').Visibility | Should -Be 'Visible'
        Get-ShownText $state 'state' | Should -BeExactly 'Lecture…'
    }

    It 'a body built while the card was left out has none to fill, and the next rebuild has it' {
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        $holder = [System.Windows.Controls.ContentControl]::new()
        $holder.Content = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailXaml $script:Detail $null))
        $state.Body = $holder
        $state.Dhcp = @{ Result = $null; Problem = '' }
        { Update-ComputerDhcpCard $state } | Should -Not -Throw
        $holder.Content.FindName('computer_detail_dhcp_card') | Should -BeNullOrEmpty
        $rebuilt = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailXaml $script:Detail (Get-ComputerDhcpCardOf $state)))
        $rebuilt.FindName('computer_detail_dhcp_state').Text | Should -BeExactly 'Lecture…'
    }

    It 'nothing to fill before the AD cards are there, or in a window that closed' {
        $state = New-TestState
        $state.Dhcp = @{ Result = $null; Problem = '' }
        { Update-ComputerDhcpCard $state } | Should -Not -Throw
        $state.Body = [System.Windows.Controls.ContentControl]::new()
        $state.Body.Content = [System.Windows.Controls.TextBlock]::new()
        { Update-ComputerDhcpCard $state } | Should -Not -Throw
        $state.Closed = $true
        $state.DhcpReading = $true
        Complete-ComputerDhcpRead @{ State = $state; Seconds = 30 } (New-TestResult) $null $false
        $state.DhcpReading | Should -BeTrue
        $state.Dhcp.Result | Should -BeNullOrEmpty
    }

    It 'the server list a read had to make is kept for the others' {
        $state = New-TestState
        $result = New-TestResult
        $result.ServerList = [pscustomobject]@{ Servers = New-TestServer; Problem = ''; ReadAt = $script:Now }
        Complete-ComputerDhcpRead @{ State = $state; Seconds = 30 } $result $null $false
        @((Get-DhcpServerListCache).Servers).Count | Should -Be 4
    }

    It 'a click on Lire le bail starts the read once, wherever the card was built' {
        Mock Start-ComputerDhcpRead { $script:ReadFor = $State }
        $state = New-TestWindowState
        $state.Dhcp = @{ Result = $null; Problem = ''; Idle = $true }
        $window = [System.Windows.Window]::new()
        $window.Tag = $state
        $click = [System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)
        # Built with the body, as Update-ComputerDetail does.
        $state.Body.Content = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailXaml $script:Detail (Get-ComputerDhcpCardOf $state)))
        $window.Content = $state.Body
        Register-ComputerDhcpRead $state.Body.Content
        $script:ReadFor = $null
        $state.Body.Content.FindName('computer_detail_dhcp_read').RaiseEvent($click)
        [object]::ReferenceEquals($script:ReadFor, $state) | Should -BeTrue
        # Filled in place.
        Update-ComputerDhcpCard $state
        $state.Body.Content.FindName('computer_detail_dhcp_content').Content.FindName('computer_detail_dhcp_read').RaiseEvent($click)
        Should -Invoke Start-ComputerDhcpRead -Times 2 -Exactly
    }

    It 'Voir dans DHCP does nothing without an address' {
        $state = New-TestWindowState
        $state.Dhcp = @{ Result = (New-TestResult -Address ''); Problem = '' }
        Show-ComputerDhcpSearch $state
        $script:Searched | Should -BeNullOrEmpty
    }

}

Describe 'Voir dans DHCP without the DHCP tab' {
    It 'stays off, and does nothing when asked' {
        # The tab's function isn't there until the main script has loaded DhcpPage.ps1: as if it weren't, when it is.
        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'Show-DhcpSearch' }
        Reset-ComputerDhcp
        $detail = Read-TestComputer 'ORD-01'
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        $state.Dhcp = @{ Result = (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' (New-TestLeaseRow)))); Problem = '' }
        $holder = [System.Windows.Controls.ContentControl]::new()
        $holder.Content = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailXaml $detail (Get-ComputerDhcpCardOf $state)))
        $state.Body = $holder
        Update-ComputerDhcpCard $state
        $holder.Content.FindName('computer_detail_dhcp_open').IsEnabled | Should -BeFalse
        { Show-ComputerDhcpSearch $state } | Should -Not -Throw
    }
}

Describe 'Copier' {
    BeforeAll { $script:Detail = Read-TestComputer 'ORD-01' }
    BeforeEach { Reset-ComputerDhcp }
    AfterEach { Reset-ComputerDhcp }

    It 'has the card''s lines once it is read, after Connexion' {
        # The card tells an expiry from the clock (Get-ComputerDhcpCard's -Now, which Copier can't pass): the lease is built
        # from today, at noon, so that « dans 6 jours » is true on any day and at any hour the test runs.
        $today = [datetime]::Today.AddHours(12)
        $lease = New-TestLeaseRow -Expires $today.AddDays(6).AddHours(3) -Now $today
        $state = @{ Row = $script:Detail.Row; Detail = $script:Detail; Dhcp = @{ Result = (New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease))); Problem = '' } }
        $lines = (Get-ComputerDetailText $state) -split "`r?`n"
        $at = [array]::IndexOf($lines, 'Réseau (DHCP)')
        $at | Should -BeGreaterThan ([array]::IndexOf($lines, 'Connexion'))
        $at | Should -BeLessThan ([array]::IndexOf($lines, 'Sécurité'))
        $lines[($at + 1)..($at + 4)] | Should -Be @('  Adresse IP : 10.0.1.11 · bail actif', '  Adresse MAC : 00-15-5D-0A-12-01', '  Serveur : DHCP-01', '  Étendue : 10.0.1.0')
        $lines[$at + 5] | Should -Be '  Bail : expire dans 6 jours'
        $lines[$at + 6] | Should -Be '  Réservation : aucune'
        $lines[$at + 7] | Should -BeExactly ''
    }

    It 'has its line, its warning and its note too' {
        $lease = New-TestLeaseRow -Address '10.0.1.22' -HostName 'tablette-reunion.demo.local'
        $result = New-TestResult @((New-TestAnswer 'dhcp-01.demo.local' $lease)) -Address '10.0.1.22'
        $state = @{ Row = $script:Detail.Row; Detail = $script:Detail; Dhcp = @{ Result = $result; Problem = '' } }
        $text = Get-ComputerDetailText $state
        $text | Should -Match '  Nom dans DHCP : tablette-reunion.demo.local'
        $text | Should -Match '  Le DNS donne 10.0.1.22 pour ORD-01 : un ancien enregistrement \?'
        $text | Should -Not -Match 'accès refusé' -Because 'a lease was found'
        $failed = New-TestResult @((New-TestAnswer 'dhcp-03.demo.local' $null 'accès refusé (Utilisateurs DHCP)'), (New-TestAnswer 'dhcp-nord.nord.demo.local'))
        $text = Get-ComputerDetailText @{ Row = $script:Detail.Row; Detail = $script:Detail; Dhcp = @{ Result = $failed; Problem = '' } }
        $text | Should -Match '(?m)^  Aucun bail pour 10.0.1.11'
        $text | Should -Match '  DHCP-03 : accès refusé \(Utilisateurs DHCP\)'
        $none = @{ Row = $script:Detail.Row; Detail = $script:Detail; Dhcp = @{ Result = (New-TestResult -Name '' -Address ''); Problem = '' } }
        (Get-ComputerDetailText $none) | Should -Match '(?m)^  Pas de nom DNS pour cet ordinateur'
    }

    It 'is as it was without the card: before its read is asked for, while it reads, when it is left out, and in a window that has no DHCP state' {
        $bare = Get-ComputerDetailText @{ Row = $script:Detail.Row; Detail = $script:Detail }
        $bare | Should -Not -Match 'DHCP'
        (Get-ComputerDetailText @{ Row = $script:Detail.Row; Detail = $script:Detail; Dhcp = @{ Result = $null; Problem = '' } }) | Should -Be $bare
        (Get-ComputerDetailText @{ Row = $script:Detail.Row; Detail = $script:Detail; Dhcp = $null }) | Should -Be $bare
        (Get-ComputerDetailText @{ Row = $script:Detail.Row; Detail = $script:Detail; Dhcp = @{ Result = $null; Problem = ''; Idle = $true } }) | Should -Be $bare
    }
}

Describe 'How long the read may take' {
    It 'the DNS''s time, the list''s when it has to be read, and a call''s for each server that may be asked' {
        $servers = New-TestServer
        $list = [pscustomobject]@{ Servers = $servers; Problem = ''; ReadAt = $script:Now }
        Get-ComputerDhcpTimeout $list @($servers.Name) | Should -Be (10 + 30 * 4)
        Get-ComputerDhcpTimeout $list @('dhcp-01.demo.local', 'dhcp-02.demo.local') | Should -Be (10 + 30 * 2)
        Get-ComputerDhcpTimeout $list @() | Should -Be (10 + 30)
        Get-ComputerDhcpTimeout $null @() | Should -Be (10 + 30 + 30 * 4)
    }
}

Describe 'Opening the window reads nothing of DHCP; once the lease was read, Actualiser and F5 read it again (Refresh)' {
    BeforeEach {
        Reset-ComputerDhcp
        $script:Started = 0
        Mock Start-DetailRead { }
        Mock Start-ComputerDhcpRead { $script:Started++; $State.DhcpStarted = $true }
    }

    AfterEach { Reset-ComputerDhcp }

    It 'opened, or read again before the lease was asked for: the card has its button, and neither AD''s list, the DNS nor a server is asked' {
        Mock Start-BackgroundRead { throw 'Nothing is to be read.' }
        $state = New-TestState
        Update-ComputerDetail $state $null
        (Get-ComputerDhcpCardOf $state).Idle | Should -BeTrue
        $state.Refresh = $true
        Update-ComputerDetail $state $null
        $state.Refresh | Should -BeFalse
        (Get-ComputerDhcpCardOf $state).Idle | Should -BeTrue
        $script:Started | Should -Be 0
        Get-DhcpCall | Should -BeNullOrEmpty
    }

    It 'left out as the window opens when what is known says there is nothing to ask: <Case>' -ForEach @(
        @{ Case = 'no DhcpServer module'; Module = $false; List = $null; Added = $true }
        @{ Case = 'no server authorized'; Module = $true; List = @{ Servers = @(); Problem = '' }; Added = $true }
        @{ Case = 'a list that couldn''t be read'; Module = $true; List = @{ Servers = @(); Problem = 'accès refusé' }; Added = $true }
        @{ Case = 'no server added'; Module = $true; List = @{ Servers = $null; Problem = '' }; Added = $false }
    ) {
        if (-not $Module) { $env:REPERE_FAKEAD_DHCP_NOMODULE = '1' }
        if (-not $Added) { Mock Get-DhcpServerChoice { @() } }
        if ($List) { Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(if ($Added) { $List.Servers } else { New-TestServer }); Problem = $List.Problem; ReadAt = [datetime]::Now }) }
        $state = New-TestState
        $script:useFakeAD = $true
        Update-ComputerDetail $state $null
        $script:useFakeAD = $false
        Get-ComputerDhcpCardOf $state | Should -BeNullOrEmpty
    }

    It 'once it was read: not for a change made from the window, again for Actualiser and F5' {
        $state = New-TestState
        Update-ComputerDetail $state $null
        $script:Started | Should -Be 0
        # Lire le bail.
        Start-ComputerDhcpRead $state
        $script:Started | Should -Be 1
        Should -Invoke Start-DetailRead -Times 1 -Exactly
        $state.NoticeAfterRead = 'Description enregistrée.'
        Update-ComputerDetail $state $null
        $script:Started | Should -Be 1
        # The notice isn't what says it: Refresh is, set by Actualiser and F5 (UserDetails.ps1), and cleared once seen.
        $state.NoticeAfterRead = 'Relu.'
        Update-ComputerDetail $state $null
        $script:Started | Should -Be 1
        $state.Refresh = $true
        Update-ComputerDetail $state $null
        $script:Started | Should -Be 2
        $state.Refresh | Should -BeFalse
        Update-ComputerDetail $state $null
        $script:Started | Should -Be 2
        Should -Invoke Start-DetailRead -Times 5 -Exactly
    }
}

Describe 'The read, on the DHCP runspaces with the fake module and the fake DNS' {
    BeforeEach { Reset-ComputerDhcp }
    AfterEach { Reset-ComputerDhcp }

    It 'never holds up the window: the call returns at once, the card reads, the server answers later' {
        $env:REPERE_FAKEAD_DHCP_DELAY = '1'
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Start-ComputerDhcpRead $state
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 1 -Because 'the servers take seconds to answer'
        $state.DhcpReading | Should -BeTrue
        $state.Dhcp.Result | Should -BeNullOrEmpty
        (Get-ComputerDhcpCardOf $state).Line | Should -BeExactly 'Lecture…'
        # A read asked while it runs follows it, and doesn't start a second.
        Start-ComputerDhcpRead $state
        $state.DhcpAgain | Should -BeTrue
        $script:BackgroundReadList.Count | Should -Be 1
        $env:REPERE_FAKEAD_DHCP_DELAY = $null
        Wait-ComputerDhcp $state
    }

    It 'ORD-01: its lease, found by the address the DNS gives, on the servers of its subnet' {
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        $state.Dhcp.Problem | Should -BeNullOrEmpty
        $result = $state.Dhcp.Result
        $result.Name | Should -BeExactly 'ord-01.demo.local'
        $result.Address | Should -BeExactly '10.0.1.11'
        # The list was read by the job and kept by the window's thread.
        @((Get-DhcpServerListCache).Servers).Count | Should -Be 4
        $card = Get-ComputerDhcpCardOf $state
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.11 · bail actif'
        (Get-CardRow $card 'mac')[1] | Should -BeExactly '00-15-5D-0A-12-01'
        (Get-CardRow $card 'server')[1] | Should -BeExactly 'DHCP-01'
        (Get-CardRow $card 'scope')[1] | Should -BeExactly '10.0.1.0'
        (Get-CardRow $card 'lease')[1] | Should -Match '^expire dans \d+ jours$'
        (Get-CardRow $card 'reservation')[1] | Should -BeExactly 'aucune'
        Get-CardRow $card 'name' | Should -BeNullOrEmpty
        $card.Warn | Should -BeNullOrEmpty
        # The first server asked gave the lease: no other was asked, so no word of dhcp-03, which refuses this account.
        $card.Note | Should -BeNullOrEmpty
        Get-AskedServer | Should -Be 'DHCP-01'
        Get-DhcpCall | Where-Object { $_ -match 'dhcp-(02|03|nord)' -and $_ -like 'Get-DhcpServerv4Lease*' } | Should -BeNullOrEmpty
        $card.Address | Should -BeExactly '10.0.1.11'
    }

    It 'ORD-01 again, the DHCP tab''s reads kept: the servers whose subnets hold the address first, and no more once one gave the lease' {
        $null = Save-DhcpServerRead
        # What the tab asked isn't what the card does: the log starts again.
        Remove-Item -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        # dhcp-01 holds the subnet and answered: its partner, dhcp-03 (read failed) and dhcp-nord aren't asked.
        Get-AskedServer | Should -Be 'DHCP-01'
        @(Get-DhcpCall | Where-Object { $_ -like 'Get-DhcpServerInDC*' }).Count | Should -Be 0 -Because 'the list is kept, not read again'
        $card = Get-ComputerDhcpCardOf $state
        (Get-CardRow $card 'server')[1] | Should -BeExactly 'DHCP-01 ⇄ DHCP-02, en basculement'
        (Get-CardRow $card 'scope')[1] | Should -BeExactly 'Postes · 10.0.1.0/24'
    }

    It 'the DHCP tab''s reads kept say no scope holds the address: no server asked and the line says why; Actualiser asks them anyway' {
        $null = Save-DhcpServerRead
        # The scopes the tab kept are all elsewhere (they have changed since, say): none holds 10.0.1.11.
        foreach ($name in 'dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local') { Set-DhcpServerCache (New-TestServerRead $name @('10.9.9.0')) }
        Remove-Item -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        Get-AskedServer | Should -BeNullOrEmpty
        $card = Get-ComputerDhcpCardOf $state
        $card.Line | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 10.0.1.11'
        $card.Rows.Count | Should -Be 0
        # Actualiser (F5): every checked server may be asked, in name order, up to the first lease.
        $state.Refresh = $true
        Start-ComputerDhcpRead $state
        $state.Refresh = $false
        Wait-ComputerDhcp $state
        Get-AskedServer | Should -Be 'DHCP-01'
        (Get-CardRow (Get-ComputerDhcpCardOf $state) 'ip')[1] | Should -BeExactly '10.0.1.11 · bail actif'
    }

    It 'ORD-12: the DNS address is another computer''s lease, in amber, with its sentence' {
        $state = Invoke-ComputerDhcpRead 'ORD-12' 'ord-12.demo.local'
        $card = Get-ComputerDhcpCardOf $state
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.22 · bail actif'
        $name = Get-CardRow $card 'name'
        $name[1] | Should -BeExactly 'tablette-reunion.demo.local'
        $name[3] | Should -BeExactly 'warn'
        $card.Warn | Should -BeExactly 'Le DNS donne 10.0.1.22 pour ORD-12 : un ancien enregistrement ?'
    }

    It 'ORD-08: a reservation that never ends' {
        $card = Get-ComputerDhcpCardOf (Invoke-ComputerDhcpRead 'ORD-08' 'ord-08.demo.local')
        (Get-CardRow $card 'reservation')[1] | Should -BeExactly 'oui'
        (Get-CardRow $card 'lease')[1] | Should -BeExactly 'n''expire pas'
    }

    It 'ORD-04: a name DHCP has without its domain is still the computer''s' {
        $card = Get-ComputerDhcpCardOf (Invoke-ComputerDhcpRead 'ORD-04' 'ord-04.demo.local')
        (Get-CardRow $card 'ip')[1] | Should -BeExactly '10.0.1.14 · bail actif'
        Get-CardRow $card 'name' | Should -BeNullOrEmpty
    }

    It 'ORD-03: no address in the DNS, its reason, and no server asked for a lease' {
        $state = Invoke-ComputerDhcpRead 'ORD-03' 'ORD-03'
        $result = $state.Dhcp.Result
        $result.Name | Should -BeExactly 'ORD-03.demo.local'
        $result.Address | Should -BeNullOrEmpty
        $result.DnsProblem | Should -BeExactly 'DNS name does not exist'
        Get-AskedServer | Should -BeNullOrEmpty
        $card = Get-ComputerDhcpCardOf $state
        $card.Line | Should -BeExactly 'Pas d''adresse IPv4 dans le DNS pour ORD-03.demo.local : DNS name does not exist'
        $card.Address | Should -BeNullOrEmpty
    }

    It 'every server asked refusing the account: their reasons, each once, and no lease' {
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-01,dhcp-02'
        $null = Save-DhcpServerRead
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        $card = Get-ComputerDhcpCardOf $state
        # dhcp-03 answers (it has no scope) and dhcp-nord holds another subnet, so only the pair is asked, and both refuse.
        $card.Line | Should -BeExactly 'DHCP-01, DHCP-02 : accès refusé (Utilisateurs DHCP)'
        $card.Tone | Should -BeExactly 'warn'
        $card.Rows.Count | Should -Be 0
    }
    It 'two failed servers of the same first label in two domains are named in full, the others by their first label' {
        $list = @('dhcp-01.demo.local', 'dhcp-01.nord.demo.local', 'dhcp-02.demo.local' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $failed = @((New-TestAnswer 'dhcp-01.demo.local' -Problem 'x'), (New-TestAnswer 'dhcp-01.nord.demo.local' -Problem 'x'), (New-TestAnswer 'dhcp-02.demo.local' -Problem 'x'))
        Get-ComputerDhcpFailureText $failed $list | Should -BeExactly 'dhcp-01.demo.local, dhcp-01.nord.demo.local, DHCP-02 : x'
        Get-ComputerDhcpFailureText $failed | Should -BeExactly 'DHCP-01, DHCP-01, DHCP-02 : x' -Because 'without AD''s list there''s nothing to tell apart'
    }

    It 'no server added in the DHCP tab: none asked' {
        Mock Get-DhcpServerChoice { @() }
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        # The card says so, and neither the servers nor the DNS were asked.
        (Get-ComputerDhcpCardOf $state).Line | Should -BeExactly 'Aucun serveur ajouté sur la page DHCP.'
        $state.Dhcp.Result.CheckedCount | Should -Be 0
        $state.Dhcp.Result.Address | Should -BeNullOrEmpty
        Get-AskedServer | Should -BeNullOrEmpty
    }
    It 'no server added, with the list kept: left out as the window opens, without a read nor « Lecture… » first' {
        $null = Save-DhcpServerRead
        Mock Get-DhcpServerChoice { @() }
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        Set-ComputerDhcpIdle $state
        $state.Dhcp | Should -BeNullOrEmpty
        $state.DhcpReading | Should -BeFalse -Because 'no job was started'
        Get-ComputerDhcpCardOf $state | Should -BeNullOrEmpty
    }

    It 'the servers the DHCP tab holds added are the ones asked, whatever parametres.json keeps' {
        Mock Get-DhcpServerChoice { @() }
        $page = $script:DhcpPage
        $saved = @{ ChoiceRead = $page.ChoiceRead; Saved = $page.Saved }
        try {
            $page.ChoiceRead = $false
            Get-ComputerDhcpAdded | Should -BeNullOrEmpty -Because 'the tab hasn''t read its choice: the file is all there is'
            $page.ChoiceRead = $true; $page.Saved = @('dhcp-02.demo.local', 'dhcp-nord.nord.demo.local')
            Get-ComputerDhcpAdded | Should -Be @('dhcp-02.demo.local', 'dhcp-nord.nord.demo.local') -Because 'saving it may have failed'
            $null = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
            Get-AskedServer | Should -Be 'DHCP-02'
            $page.Saved = @()
            Get-ComputerDhcpAdded | Should -BeNullOrEmpty -Because 'every server removed in the tab'
        }
        finally { foreach ($key in $saved.Keys) { $page[$key] = $saved[$key] } }
    }

    It 'the card''s reads run on runspaces of their own, not the DHCP tab''s, and a pool that broke is replaced' {
        $pool = Get-ComputerDhcpReadPool
        $pool | Should -Not -BeNullOrEmpty
        $pool.GetMaxRunspaces() | Should -Be 2
        [object]::ReferenceEquals($pool, (Get-DhcpReadPool)) | Should -BeFalse
        [object]::ReferenceEquals($pool, (Get-ComputerDhcpReadPool)) | Should -BeTrue -Because 'one pool, opened once'
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        Start-ComputerDhcpRead $state
        [object]::ReferenceEquals($script:BackgroundReadList[$script:BackgroundReadList.Count - 1].Pool, $pool) | Should -BeTrue
        Wait-ComputerDhcp $state
        $pool.Dispose()
        $again = Get-ComputerDhcpReadPool
        [object]::ReferenceEquals($again, $pool) | Should -BeFalse
    }

    It 'a read that began before Actualiser (Clear-DhcpCache) doesn''t write its old list and failures back' {
        $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
        $env:REPERE_FAKEAD_DHCP_DELAY = '1'
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        Start-ComputerDhcpRead $state
        Clear-DhcpCache
        $env:REPERE_FAKEAD_DHCP_DELAY = $null
        Wait-ComputerDhcp $state
        $state.Dhcp.Result.Answers.Count | Should -BeGreaterThan 0 -Because 'its card is shown all the same'
        Get-DhcpServerListCache | Should -BeNullOrEmpty
        (Get-DhcpRecentFailure).Count | Should -Be 0
        # One that began after it keeps both.
        $null = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        Get-DhcpServerListCache | Should -Not -BeNullOrEmpty
        (Get-DhcpRecentFailure).Keys | Should -Contain 'dhcp-01.demo.local'
    }

    It 'a server not added is never asked' {
        Mock Get-DhcpServerChoice { 'dhcp-02.demo.local', 'dhcp-nord.nord.demo.local' }
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        # dhcp-02 answers first, with the lease: dhcp-nord isn't asked.
        Get-AskedServer | Should -Be 'DHCP-02'
        (Get-CardRow (Get-ComputerDhcpCardOf $state) 'server')[1] | Should -BeExactly 'DHCP-02'
    }

    It 'no DhcpServer module: the card says so, as it was asked for, and nothing is read' {
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        $script:useFakeAD = $true
        Start-ComputerDhcpRead $state
        $script:useFakeAD = $false
        $state.DhcpReading | Should -BeFalse
        (Get-ComputerDhcpCardOf $state).Line | Should -BeExactly 'Non lu : Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
        $script:BackgroundReadList.Count | Should -Be 0
        Get-DhcpCall | Should -BeNullOrEmpty
    }

    It 'a module that goes missing during the read, as the list read finds it: the card says so' {
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        $result = Read-ComputerDhcp 'ord-01.demo.local' $null @() @()
        $result.ListProblem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
        $result.Address | Should -BeNullOrEmpty
        (Get-ComputerDhcpCard @{ Result = $result; Problem = '' } 'ORD-01').Line | Should -BeExactly 'Non lu : Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
    }

    It 'a list kept since the window opened that leaves nothing to ask: the card stays and says why, and nothing is asked: <Case>' -ForEach @(
        # Read a moment ago: one that couldn't be read is read again only after a while (the next test).
        @{ Case = 'no server in AD'; Listed = $false; Problem = ''; Line = 'Aucun serveur DHCP n''est autorisé dans l''AD.' }
        @{ Case = 'not read'; Listed = $false; Problem = 'accès refusé'; Line = 'Non lu : accès refusé' }
        @{ Case = 'no server added'; Listed = $true; Problem = ''; Line = 'Aucun serveur ajouté sur la page DHCP.' }
    ) {
        Mock Get-DhcpServerChoice { @() }
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(if ($Listed) { New-TestServer }); Problem = $Problem; ReadAt = [datetime]::Now })
        # Lire le bail, then F5.
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        (Get-ComputerDhcpCardOf $state).Line | Should -BeExactly $Line
        $state.Refresh = $true
        Start-ComputerDhcpRead $state
        Wait-ComputerDhcp $state
        (Get-ComputerDhcpCardOf $state).Line | Should -BeExactly $Line
        Get-DhcpCall | Should -BeNullOrEmpty
    }

    It 'a list kept that couldn''t be read is read again once a while has passed, and the new one is kept' {
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); Problem = 'accès refusé'; ReadAt = [datetime]::Now.AddSeconds(-$script:DhcpRetrySeconds - 1) })
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        @(Get-DhcpCall | Where-Object { $_ -like 'Get-DhcpServerInDC*' }).Count | Should -Be 1
        (Get-DhcpServerListCache).Problem | Should -BeNullOrEmpty
        @((Get-DhcpServerListCache).Servers).Count | Should -Be 4
        $state.Dhcp.Result.Address | Should -BeExactly '10.0.1.11'
        (Get-ComputerDhcpCardOf $state) | Should -Not -BeNullOrEmpty
    }

    It 'a read that runs out of time says so on the card' {
        $env:REPERE_FAKEAD_DHCP_DELAY = '5'
        Mock Get-ComputerDhcpTimeout { 1 }
        $state = New-TestState 'ORD-01' 'ord-01.demo.local'
        Start-ComputerDhcpRead $state
        Wait-ComputerDhcp $state
        (Get-ComputerDhcpCardOf $state).Line | Should -BeExactly 'Non lu : pas de réponse en 1 secondes'
        (Get-ComputerDhcpCardOf $state).Tone | Should -BeExactly 'warn'
    }

    It 'a server that failed isn''t asked by the next Propriétés for a while: Actualiser asks it, so does the one after the wait' {
        $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
        $first = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        Get-AskedServer | Should -Be 'DHCP-01', 'DHCP-02'
        Remove-Item -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG
        $second = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        Get-AskedServer | Should -Be 'DHCP-02'
        $second.Dhcp.Result.Answers[0].Kept | Should -BeTrue
        $second.Dhcp.Result.Answers[0].Problem | Should -BeExactly $first.Dhcp.Result.Answers[0].Problem
        (Get-CardRow (Get-ComputerDhcpCardOf $second) 'server')[1] | Should -BeExactly 'DHCP-02'
        Remove-Item -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG
        $second.Refresh = $true
        Start-ComputerDhcpRead $second
        $second.Refresh = $false
        Wait-ComputerDhcp $second
        Get-AskedServer | Should -Be 'DHCP-01', 'DHCP-02'
        # Once the wait is over, the next window asks it too.
        Remove-Item -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG
        $script:DhcpFindFailure['dhcp-01.demo.local'].At = [datetime]::Now.AddSeconds(-$script:DhcpRetrySeconds)
        $null = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        Get-AskedServer | Should -Be 'DHCP-01', 'DHCP-02'
    }

    It 'Actualiser asked during a read asks the failed servers in the read that follows' {
        $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        Remove-Item -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG
        $env:REPERE_FAKEAD_DHCP_DELAY = '1'
        # A read of the window (not Actualiser), then Actualiser while it runs: the read that follows it is Actualiser's.
        Start-ComputerDhcpRead $state
        $state.Refresh = $true
        Start-ComputerDhcpRead $state
        $state.Refresh = $false
        $state.DhcpAgain | Should -BeTrue
        $env:REPERE_FAKEAD_DHCP_DELAY = $null
        # Wait-ComputerDhcp waits for both: the second starts as the first ends.
        Wait-ComputerDhcp $state
        Get-AskedServer | Should -Be 'DHCP-02', 'DHCP-01', 'DHCP-02'
        @($state.Dhcp.Result.Answers | Where-Object { $_.PSObject.Properties['Kept'] }).Count | Should -Be 0
    }

    It 'a read asked while another runs follows it once, and Actualiser needs no new list' {
        $state = Invoke-ComputerDhcpRead 'ORD-01' 'ord-01.demo.local'
        $before = @(Get-DhcpCall | Where-Object { $_ -like 'Get-DhcpServerInDC*' }).Count
        $before | Should -Be 1
        Start-ComputerDhcpRead $state
        $state.Dhcp.Result | Should -BeNullOrEmpty -Because 'it reads again: Lecture… meanwhile'
        Wait-ComputerDhcp $state
        $state.Dhcp.Result.Address | Should -BeExactly '10.0.1.11'
        @(Get-DhcpCall | Where-Object { $_ -like 'Get-DhcpServerInDC*' }).Count | Should -Be 1
    }
}

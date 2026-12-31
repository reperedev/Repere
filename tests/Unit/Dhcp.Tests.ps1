# What reads the DHCP servers (Dhcp.ps1), with the fake DhcpServer module (FakeDhcp.psm1): the pure functions that make the rows
# the DHCP tab shows (scopes, leases, reservations), merge a failover pair into one group, match what's searched and say
# when a lease ends; why a server can't be read, in words; the fake module's own behaviour and each of its hooks; a server
# and a scope read through it; the cache; and the reads on their own runspaces, which load the module as the real ones do
# and read servers side by side. Then the AD match, which looks the names up in the fake AD.

# The fake servers are named in the calls on purpose: they are what the fake module is asked about.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingComputerNameHardcoded', '', Justification = 'The servers asked are the fake ones.')]
param()

# Fixed, so that what's said of the dates doesn't change with the day the tests run (the test cases need it before BeforeAll runs).
$script:Now = [datetime]'2026-12-10 12:00'

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $script:FakeDhcpModule = Join-Path $script:RepereSource 'FakeAD\FakeDhcp.psm1'
    Import-Module $script:FakeDhcpModule -Force -Global -ErrorAction Stop
    $script:SpecsPath = Join-Path $script:RepereSource 'PCSpecs.ps1'

    $script:Now = [datetime]'2026-12-10 12:00'

    function Reset-Dhcp {
        # As Repère starts: the fake server as it is by default, nothing kept, no module path (a test sets its own).
        foreach ($name in 'DENIED', 'UNREACHABLE', 'STOPPED', 'NOMODULE', 'DELAY', 'LOG', 'LEASES', 'NOFQDN', 'FAILOVER') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
        $env:REPERE_FAKEAD_LOG = $null
        Clear-DhcpCache
        $script:DhcpModuleFound = $false
        $script:DhcpModuleCheckedAt = [datetime]::MinValue
        if (Test-Path variable:script:fakeADModule) { Remove-Variable fakeADModule -Scope Script }
        # The module the reads load: the fake one, which these tests have loaded (a test that asks for another sets its own).
        $script:DhcpModule = $script:FakeDhcpModule
        if ($script:DhcpReadPool) { $script:DhcpReadPool.Dispose(); $script:DhcpReadPool = $null }
    }

    function ConvertTo-TestNumber($Address) {
        # An IPv4 address as a number, to count the addresses between two.
        $number = [int64]0
        foreach ($byte in [System.Net.IPAddress]::Parse("$Address").GetAddressBytes()) { $number = $number * 256 + $byte }
        $number
    }

    function Get-Failure([scriptblock]$Script) {
        # The error a script throws, as a catch gets it.
        try { & $Script } catch { return $_ }
        throw 'The script did not fail.'
    }

    function New-TestScope([string]$Id = '10.0.1.0', [string]$Name = 'Postes', [string]$State = 'Active', [timespan]$Duration = [timespan]::FromDays(8)) {
        [pscustomobject]@{
            ScopeId = [System.Net.IPAddress]::Parse($Id); SubnetMask = [System.Net.IPAddress]::Parse('255.255.255.0'); Name = $Name; State = $State
            StartRange = [System.Net.IPAddress]::Parse(($Id -replace '\.0$', '.10')); EndRange = [System.Net.IPAddress]::Parse(($Id -replace '\.0$', '.209'))
            LeaseDuration = $Duration; Description = 'Ordinateurs'
        }
    }

    function New-TestStatistic([string]$Id = '10.0.1.0', [int]$InUse = 50, [int]$Free = 150, [int]$Reserved = 2, $Percent = 25) {
        [pscustomobject]@{ ScopeId = [System.Net.IPAddress]::Parse($Id); InUse = [uint32]$InUse; Free = [uint32]$Free; Reserved = [uint32]$Reserved; Pending = [uint32]0; PercentageInUse = $Percent }
    }

    function New-TestLease([string]$Address = '10.0.1.11', [string]$ClientId = '00-15-5d-0a-12-01', $HostName = 'ord-01.demo.local', [string]$State = 'Active', $Expires = $script:Now.AddDays(6).AddHours(3)) {
        [pscustomobject]@{
            IPAddress = [System.Net.IPAddress]::Parse($Address); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = $ClientId; HostName = $HostName
            AddressState = $State; LeaseExpiryTime = $Expires; Description = $null
        }
    }

    function New-TestServerRead([string]$Server, [string[]]$ScopeId = @(), [string]$Partner = '', [string]$Problem = '', [string[]]$FailoverScope = $ScopeId) {
        # A server read as Read-DhcpServer gives it, its scopes in failover with $Partner when it has one.
        $read = New-DhcpServerRead $Server $Problem
        $read.Scopes = @($ScopeId | ForEach-Object { ConvertTo-DhcpScopeRow (New-TestScope $_ "Scope $_") (New-TestStatistic $_) $Server $(if ($Partner -and $_ -in $FailoverScope) { $Partner } else { '' }) })
        if ($Partner) { $read.Failover = @([pscustomobject]@{ Name = 'pair'; Partner = $Partner; ScopeIds = $FailoverScope; Mode = 'LoadBalance'; State = 'Normal' }) }
        $read
    }

    function Wait-Read($Done) { for ($i = 0; $i -lt 300 -and @($Done | Where-Object { -not $_.Ended }).Count; $i++) { Start-Sleep -Milliseconds 100; Complete-BackgroundRead } }

    function Start-TestRead([string]$Command, [object[]]$Arguments, $Pool, [int]$Timeout = 60) {
        # A read on the runspaces' own, with what Dhcp.ps1 gives it, and where its answer goes: Result, Problem, TimedOut, Ended.
        $done = @{ Result = $null; Problem = $null; TimedOut = $false; Ended = $false }
        $parameters = @{
            Command = $Command; Arguments = $Arguments; Functions = (Get-DhcpReadFunction); Variables = (Get-DhcpReadVariable); Timeout = $Timeout
            OnDone = { param($context, $result, $problem, $timedOut) $done.Result, $done.Problem, $done.TimedOut, $done.Ended = $result, $problem, $timedOut, $true }.GetNewClosure()
        }
        if ($Pool) { $parameters.Pool = $Pool }
        Start-BackgroundRead @parameters
        $done
    }
}

AfterAll {
    Reset-Dhcp
    Remove-Module FakeDhcp -Force -ErrorAction Ignore
}

Describe 'MACs: how they are shown and compared' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It 'ConvertTo-DhcpMacKey drops every separator and the case: <Text>' -ForEach @(
        @{ Text = '00-15-5D-0A-12-01' }, @{ Text = '00:15:5d:0a:12:01' }, @{ Text = '0015.5d0a.1201' }, @{ Text = '00155d0a1201' }, @{ Text = '00 15 5D 0A 12 01' }
    ) {
        ConvertTo-DhcpMacKey $Text | Should -BeExactly '00155d0a1201'
    }

    It 'Format-DhcpMac: pairs, dashes and capitals whatever it came as; a text ID as it is' {
        Format-DhcpMac '00-15-5d-0a-12-01' | Should -BeExactly '00-15-5D-0A-12-01'
        Format-DhcpMac '0015.5d0a.1201' | Should -BeExactly '00-15-5D-0A-12-01'
        Format-DhcpMac 'a4bb6d310c60' | Should -BeExactly 'A4-BB-6D-31-0C-60'
        Format-DhcpMac 'client-xyz' | Should -BeExactly 'CLIENT-XYZ'
        Format-DhcpMac '' | Should -BeExactly ''
    }
}

Describe 'When a lease ends' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It '<Expected>' -ForEach @(
        @{ Date = $script:Now.AddDays(6).AddHours(3); Expected = 'dans 6 jours' }
        @{ Date = $script:Now.AddHours(14).AddMinutes(20); Expected = 'dans 14 h' }
        @{ Date = $script:Now.AddDays(-95); Expected = 'il y a 3 mois' }
        @{ Date = $null; Expected = 'jamais' }
        @{ Date = $script:Now.AddMinutes(25); Expected = 'dans 25 min' }
        @{ Date = $script:Now.AddSeconds(20); Expected = 'dans 1 min' }
        @{ Date = $script:Now.AddMinutes(-5); Expected = 'il y a 5 min' }
        @{ Date = $script:Now.AddHours(-3).AddMinutes(-10); Expected = 'il y a 3 h' }
        @{ Date = $script:Now.AddDays(1); Expected = 'demain' }
        @{ Date = $script:Now.AddDays(-1); Expected = 'hier' }
        @{ Date = $script:Now.AddDays(-10); Expected = 'il y a 10 jours' }
        @{ Date = $script:Now.AddDays(-40); Expected = 'il y a 1 mois' }
        @{ Date = $script:Now.AddDays(-400); Expected = 'il y a 1 an' }
        @{ Date = $script:Now.AddDays(-800); Expected = 'il y a 2 ans' }
        @{ Date = $script:Now.AddDays(45); Expected = 'dans 1 mois' }
        @{ Date = $script:Now.AddDays(100); Expected = 'dans 3 mois' }
        @{ Date = $script:Now.AddDays(400); Expected = 'dans 1 an' }
        @{ Date = $script:Now.AddDays(800); Expected = 'dans 2 ans' }
    ) {
        Format-DhcpExpiry $Date $script:Now | Should -BeExactly $Expected
    }

    It 'Is in English too, with the words the other pages already have for the past' {
        $table = Read-TextTable (Join-Path $script:RepereSource 'Language.en.psd1')
        [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $table)
        try {
            Format-DhcpExpiry $script:Now.AddDays(6) $script:Now | Should -BeExactly 'in 6 days'
            Format-DhcpExpiry $script:Now.AddHours(14) $script:Now | Should -BeExactly 'in 14 h'
            Format-DhcpExpiry $script:Now.AddDays(-95) $script:Now | Should -BeExactly '3 months ago'
            Format-DhcpExpiry $script:Now.AddDays(-1) $script:Now | Should -BeExactly 'yesterday'
            Format-DhcpExpiry $null $script:Now | Should -BeExactly 'never'
            Get-DhcpStateText 'ActiveReservation' | Should -BeExactly 'Reserved'
            Format-DhcpDuration ([timespan]::FromDays(8)) | Should -BeExactly '8 days'
        }
        finally { [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null) }
    }

    It 'Format-DhcpAge: read <Case> is « <French> »' -ForEach @(
        @{ Case = 'just now'; At = $script:Now; French = 'à l''instant'; English = 'just now' }
        @{ Case = '59 s ago'; At = $script:Now.AddSeconds(-59); French = 'à l''instant'; English = 'just now' }
        @{ Case = '60 s ago'; At = $script:Now.AddSeconds(-60); French = 'il y a 1 min'; English = '1 min ago' }
        @{ Case = '23 h ago'; At = $script:Now.AddHours(-23); French = 'il y a 23 h'; English = '23 h ago' }
        @{ Case = 'yesterday'; At = $script:Now.AddDays(-1); French = 'hier'; English = 'yesterday' }
        @{ Case = '9 days ago'; At = $script:Now.AddDays(-9); French = 'il y a 9 jours'; English = '9 days ago' }
        @{ Case = 'with a clock since set back'; At = $script:Now.AddHours(3); French = 'à l''instant'; English = 'just now' }
    ) {
        Format-DhcpAge $At $script:Now | Should -BeExactly $French
        [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', (Read-TextTable (Join-Path $script:RepereSource 'Language.en.psd1')))
        try { Format-DhcpAge $At $script:Now | Should -BeExactly $English }
        finally { [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null) }
    }

    It 'Update-DhcpExpiry: <Case>' -ForEach @(
        @{ Case = 'a lease that ends is past, its state as read'; Read = $script:Now; Expires = $script:Now.AddMinutes(1); Later = $script:Now.AddMinutes(2); Before = 'dans 1 min'; After = 'il y a 1 min'; Late = $true }
        @{ Case = 'under a day, hours take the place of « demain »'; Read = $script:Now; Expires = $script:Now.AddHours(24).AddMinutes(5); Later = $script:Now.AddMinutes(10); Before = 'demain'; After = 'dans 23 h'; Late = $false }
        @{ Case = 'days are counted anew after midnight'; Read = [datetime]'2026-12-10 23:50'; Expires = [datetime]'2026-12-12 01:00'; Later = [datetime]'2026-12-11 00:10'; Before = 'dans 2 jours'; After = 'demain'; Late = $false }
    ) {
        $row = ConvertTo-DhcpLeaseRow (New-TestLease -Expires $Expires) 'dhcp-01.demo.local' 'Postes' $Read
        $row.ExpiresText | Should -BeExactly $Before
        @(Update-DhcpExpiry @($row) $Read).Count | Should -Be 0 -Because 'nothing changed'
        $changed = @(Update-DhcpExpiry @($row) $Later)
        $changed.Count | Should -Be 1
        [object]::ReferenceEquals($changed[0], $row) | Should -BeTrue
        $row.ExpiresText | Should -BeExactly $After
        $row.Late | Should -Be $Late
        $row.State | Should -BeExactly 'Active'
    }

    It 'Update-DhcpExpiry leaves a lease without an end as it is' {
        $row = ConvertTo-DhcpLeaseRow (New-TestLease -Expires $null) 'dhcp-01.demo.local' 'Postes' $script:Now
        @(Update-DhcpExpiry @($row) $script:Now.AddDays(30)).Count | Should -Be 0
        $row.ExpiresText | Should -BeExactly 'jamais'
        $row.Late | Should -BeFalse
        $row.Never | Should -BeTrue
    }

    It 'Update-DhcpExpiry says what Format-DhcpExpiry says, each minute from 3,000 before to 3,000 after' {
        $rows = @(foreach ($minute in -3000..3000) { [pscustomobject]@{ Expires = $script:Now.AddMinutes($minute).AddSeconds(20); ExpiresText = ''; Late = $false } })
        $null = Update-DhcpExpiry $rows $script:Now
        $wrong = @($rows | Where-Object { $_.ExpiresText -cne (Format-DhcpExpiry $_.Expires $script:Now) -or $_.Late -ne ($_.Expires -lt $script:Now) })
        $wrong.Count | Should -Be 0
    }

    It 'Update-DhcpExpiry says what Format-DhcpExpiry says at each limit, read at <Now>' -ForEach @(
        # Noon, midnight and the minute before; the clocks set forward and back (Canada and Europe); a leap day.
        '2026-12-10 12:00', '2026-12-10 00:00', '2026-12-10 23:59:59.999', '2026-03-08 01:59:30', '2026-03-08 03:00', '2026-11-01 01:30', '2026-03-29 02:30', '2026-10-25 02:59:59', '2028-02-29 08:00' |
            ForEach-Object { @{ Now = [datetime]$_ } }
    ) {
        # Around each limit of the texts: the tick before, the limit and the tick after, to come and past; then every quarter
        # of an hour for 5 days, every 7 hours for 3 years.
        $second = [timespan]::FromSeconds(1).Ticks
        $apart = [System.Collections.Generic.List[long]]::new()
        foreach ($limit in 0, 1, 59, 60, 61, 119, 120, 3599, 3600, 7199, 7200, 86399, 86400, 86401, 90000, 172799, 172800, 172801) { foreach ($tick in -1, 0, 1) { $apart.Add($limit * $second + $tick) } }
        foreach ($day in 1, 2, 3, 29, 30, 31, 59, 60, 61, 364, 365, 366, 729, 730, 731, 5000) { foreach ($hour in 0, 1, 11, 12, 13, 23) { $apart.Add((($day * 24 + $hour) * 3600) * $second) } }
        foreach ($quarter in 1..480) { $apart.Add($quarter * 900 * $second + 7) }
        foreach ($step in 1..3800) { $apart.Add($step * 25200 * $second) }
        $rows = @(foreach ($each in $apart) { foreach ($sign in 1, -1) { [pscustomobject]@{ Expires = $Now.AddTicks($sign * $each); ExpiresText = ''; Late = $null } } })
        $never = [pscustomobject]@{ Expires = $null; ExpiresText = 'jamais'; Late = $false }
        $changed = @(Update-DhcpExpiry ($rows + $never) $Now)
        $changed.Count | Should -Be $rows.Count -Because 'none had its text yet, and one without an end keeps its own'
        $wrong = @($rows | Where-Object { $_.ExpiresText -cne (Format-DhcpExpiry $_.Expires $Now) -or $_.Late -ne ($_.Expires -lt $Now) })
        @($wrong | Select-Object -First 3 | ForEach-Object { "$($_.Expires) : $($_.ExpiresText)" }) | Should -BeNullOrEmpty
        $never.ExpiresText | Should -BeExactly 'jamais'
        @(Update-DhcpExpiry $rows $Now).Count | Should -Be 0 -Because 'nothing changed since'
    }

    It 'Update-DhcpExpiry says what Format-DhcpExpiry says at random dates, most of them near an hour, a day and midnight' {
        $random = [Random]::new(5)
        $wrong = [System.Collections.Generic.List[string]]::new()
        foreach ($try in 1..20) {
            $now = [datetime]::new(2026, 1, 1).AddTicks($random.NextInt64(500 * [timespan]::TicksPerDay))
            # Every other one just before or after midnight.
            if ($try % 2) { $now = $now.Date.AddTicks($random.NextInt64(-6000000000, 6000000000)) }
            $rows = @(foreach ($i in 1..1000) {
                    $center = @(0, [timespan]::TicksPerHour, [timespan]::TicksPerDay, (24 * [timespan]::TicksPerHour - $now.TimeOfDay.Ticks), $now.TimeOfDay.Ticks)[$i % 5]
                    $spread = @([timespan]::TicksPerMinute, [timespan]::TicksPerHour, (3 * [timespan]::TicksPerDay))[$i % 3]
                    $apart = $center + $random.NextInt64(-$spread, $spread)
                    [pscustomobject]@{ Expires = $now.AddTicks($(if ($i % 7 -lt 3) { -$apart } else { $apart })); ExpiresText = ''; Late = $null }
                })
            $null = Update-DhcpExpiry $rows $now
            foreach ($row in $rows) {
                if ($row.ExpiresText -cne (Format-DhcpExpiry $row.Expires $now) -or $row.Late -ne ($row.Expires -lt $now)) { $wrong.Add("$($row.Expires.ToString('o')) at $($now.ToString('o')): $($row.ExpiresText)") }
            }
        }
        $wrong | Select-Object -First 3 | Should -BeNullOrEmpty
    }

    It 'Update-DhcpExpiry gives back a lease that is past now, even when its text stays' {
        $row = [pscustomobject]@{ Expires = $script:Now.AddMinutes(-5); ExpiresText = ''; Late = $false }
        $null = Update-DhcpExpiry @($row) $script:Now
        $row.Late = $false
        @(Update-DhcpExpiry @($row) $script:Now).Count | Should -Be 1
        $row.Late | Should -BeTrue
    }

    It 'Format-DhcpDuration: the largest unit that holds it whole' -ForEach @(
        @{ Duration = [timespan]::FromDays(8); Expected = '8 jours' }
        @{ Duration = [timespan]::FromDays(1); Expected = '1 jour' }
        @{ Duration = [timespan]::FromHours(4); Expected = '4 heures' }
        @{ Duration = [timespan]::FromHours(1); Expected = '1 heure' }
        @{ Duration = [timespan]::FromHours(36); Expected = '36 heures' }
        @{ Duration = [timespan]::FromMinutes(90); Expected = '90 minutes' }
        @{ Duration = [timespan]::FromMinutes(1); Expected = '1 minute' }
        @{ Duration = [timespan]::MaxValue; Expected = 'illimitée' }
    ) {
        Format-DhcpDuration $Duration | Should -BeExactly $Expected
    }

    It 'Get-DhcpStateText: what the grid says of each state' -ForEach @(
        @{ State = 'Active'; Expected = 'Actif' }, @{ State = 'ActiveReservation'; Expected = 'Réservé' }, @{ State = 'Expired'; Expected = 'Expiré' }
        @{ State = 'Declined'; Expected = 'Refusé' }, @{ State = 'Offered'; Expected = 'Offert' }, @{ State = 'InactiveReservation'; Expected = 'Libre' }
        @{ State = 'Quelque'; Expected = 'Quelque' }
    ) {
        Get-DhcpStateText $State | Should -BeExactly $Expected
    }

    It 'Get-DhcpFailoverText: nothing for Normal, words for the states to look at, else the server''s own word' -ForEach @(
        @{ State = ''; Expected = '' }, @{ State = 'Normal'; Expected = '' }
        @{ State = 'CommunicationInterrupted'; Expected = 'communication interrompue' }, @{ State = 'PartnerDown'; Expected = 'partenaire arrêté' }
        @{ State = 'PotentialConflict'; Expected = 'conflit possible' }, @{ State = 'RecoverWait'; Expected = 'RecoverWait' }
        @{ State = "Autre$([char]0x202E)"; Expected = "Autre$([char]0xFFFD)" }
    ) {
        Get-DhcpFailoverText $State | Should -BeExactly $Expected
    }
}

Describe 'The rows' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It 'A scope: what the list shows, from the scope and its statistics' {
        $row = ConvertTo-DhcpScopeRow (New-TestScope) (New-TestStatistic) 'dhcp-01.demo.local' 'dhcp-02.demo.local'
        $row.Server | Should -BeExactly 'dhcp-01.demo.local'
        $row.Partner | Should -BeExactly 'dhcp-02.demo.local'
        $row.ScopeId | Should -BeExactly '10.0.1.0'
        $row.Name | Should -BeExactly 'Postes'
        $row.Mask | Should -BeExactly '255.255.255.0'
        $row.Prefix | Should -BeExactly '10.0.1.0/24'
        $row.StartRange | Should -BeExactly '10.0.1.10'
        $row.EndRange | Should -BeExactly '10.0.1.209'
        $row.Range | Should -BeExactly '10.0.1.10 – 10.0.1.209'
        $row.LeaseDuration | Should -Be ([timespan]::FromDays(8))
        $row.DurationText | Should -BeExactly '8 jours'
        $row.Active | Should -BeTrue
        @($row.InUse, $row.Free, $row.Reserved, $row.Percent) | Should -Be @(50, 150, 2, 25)
        $row.Description | Should -BeExactly 'Ordinateurs'
        $row.PSObject.Properties.Name | Should -Be 'Server', 'Partner', 'ScopeId', 'Name', 'Mask', 'Prefix', 'StartRange', 'EndRange', 'Range', 'LeaseDuration', 'DurationText', 'Active', 'InUse', 'Free', 'Reserved', 'Percent', 'Description'
    }

    It 'A scope''s figures from its statistics: InUse, Free, Reserved and Percent; all 0 without any' {
        $figures = ConvertTo-DhcpScopeFigure (New-TestStatistic -InUse 30 -Free 90 -Percent $null)
        $figures.PSObject.Properties.Name | Should -Be 'InUse', 'Free', 'Reserved', 'Percent'
        @($figures.InUse, $figures.Free, $figures.Reserved, $figures.Percent) | Should -Be @(30, 90, 2, 25)
        $none = ConvertTo-DhcpScopeFigure $null
        @($none.InUse, $none.Free, $none.Reserved, $none.Percent) | Should -Be @(0, 0, 0, 0)
    }

    It 'A scope: the percentage is the server''s, rounded and kept in 0 to 100; worked out when it gave none; an inactive scope; no name' {
        (ConvertTo-DhcpScopeRow (New-TestScope) (New-TestStatistic -Percent 97.94) 's').Percent | Should -Be 98
        (ConvertTo-DhcpScopeRow (New-TestScope) (New-TestStatistic -Percent 140) 's').Percent | Should -Be 100
        (ConvertTo-DhcpScopeRow (New-TestScope) (New-TestStatistic -InUse 30 -Free 90 -Percent $null) 's').Percent | Should -Be 25
        (ConvertTo-DhcpScopeRow (New-TestScope) $null 's').Percent | Should -Be 0
        (ConvertTo-DhcpScopeRow (New-TestScope) $null 's').Free | Should -Be 0
        (ConvertTo-DhcpScopeRow (New-TestScope -State 'Inactive') $null 's').Active | Should -BeFalse
        (ConvertTo-DhcpScopeRow (New-TestScope -Name ' ') $null 's').Name | Should -BeExactly '10.0.1.0'
        (ConvertTo-DhcpScopeRow (New-TestScope -Duration ([timespan]::MaxValue)) $null 's').DurationText | Should -BeExactly 'illimitée'
    }

    It 'A scope: the statistics as the CIM object has them (AddressesFree...), when the module''s own names aren''t there' {
        $cim = [pscustomobject]@{ ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); AddressesInUse = [uint32]30; AddressesFree = [uint32]90; ReservedAddress = [uint32]4; PendingOffers = [uint32]1; PercentageInUse = [single]25 }
        $row = ConvertTo-DhcpScopeRow (New-TestScope) $cim 's'
        @($row.InUse, $row.Free, $row.Reserved, $row.Percent) | Should -Be @(30, 90, 4, 25)
        $noPercent = [pscustomobject]@{ AddressesInUse = [uint32]30; AddressesFree = [uint32]90; ReservedAddress = [uint32]4 }
        (ConvertTo-DhcpScopeRow (New-TestScope) $noPercent 's').Percent | Should -Be 25
        $both = [pscustomobject]@{ InUse = [uint32]5; AddressesInUse = [uint32]99; Free = [uint32]6; AddressesFree = [uint32]98; Reserved = [uint32]7; ReservedAddress = [uint32]97; PercentageInUse = [single]10 }
        $row = ConvertTo-DhcpScopeRow (New-TestScope) $both 's'
        @($row.InUse, $row.Free, $row.Reserved) | Should -Be @(5, 6, 7) -Because 'the module''s names are read first'
        $none = [pscustomobject]@{ ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0') }
        $row = ConvertTo-DhcpScopeRow (New-TestScope) $none 's'
        @($row.InUse, $row.Free, $row.Reserved, $row.Percent) | Should -Be @(0, 0, 0, 0)
    }

    It 'A scope: the prefix follows the mask' -ForEach @(
        @{ Mask = '255.255.252.0'; Expected = '10.0.4.0/22' }, @{ Mask = '255.255.255.128'; Expected = '10.0.4.0/25' }, @{ Mask = '255.255.0.0'; Expected = '10.0.4.0/16' }
    ) {
        $scope = New-TestScope '10.0.4.0'
        $scope.SubnetMask = [System.Net.IPAddress]::Parse($Mask)
        (ConvertTo-DhcpScopeRow $scope $null 's').Prefix | Should -BeExactly $Expected
    }

    It 'A lease: what the grid shows, and the AD fields to be filled later' {
        $row = ConvertTo-DhcpLeaseRow (New-TestLease) 'dhcp-01.demo.local' 'Postes' $script:Now
        $row.Server | Should -BeExactly 'dhcp-01.demo.local'
        $row.ScopeId | Should -BeExactly '10.0.1.0'
        $row.ScopeName | Should -BeExactly 'Postes'
        $row.IPAddress | Should -BeExactly '10.0.1.11'
        $row.AddressKey | Should -BeExactly '010.000.001.011'
        $row.MAC | Should -BeExactly '00-15-5D-0A-12-01'
        $row.MacKey | Should -BeExactly '00155d0a1201'
        $row.HostName | Should -BeExactly 'ord-01.demo.local'
        $row.Name | Should -BeExactly 'ORD-01'
        $row.State | Should -BeExactly 'Active'
        $row.StateText | Should -BeExactly 'Actif'
        $row.Expires | Should -Be $script:Now.AddDays(6).AddHours(3)
        $row.ExpiresText | Should -BeExactly 'dans 6 jours'
        $row.SearchText | Should -BeExactly 'ord-01 ord-01.demo.local 10.0.1.11'
        $row.PSObject.Properties.Name | Should -Be 'Server', 'ScopeId', 'ScopeName', 'IPAddress', 'AddressKey', 'MAC', 'MacKey', 'HostName', 'Name', 'State', 'StateText', 'Expires', 'ExpiresText', 'Description', 'SearchText', 'Late', 'Never', 'LookupName', 'Text', 'Number'
        # What the grid needs of a row is made with it: not late and not ending, the name AD is asked for, what the filters read.
        $row.Late | Should -BeFalse
        $row.Never | Should -BeFalse
        $row.LookupName | Should -BeExactly 'ord-01.demo.local'
        $row.Text | Should -BeExactly (Get-DhcpRowText $row)
        $row.Text | Should -BeExactly 'ord-01 ord-01.demo.local 10.0.1.11 00-15-5d-0a-12-01 00155d0a1201 actif'
    }

    It 'A lease has its address as a number, 0 when it isn''t an IPv4 one: <Address>' -ForEach @(
        foreach ($address in '10.0.1.11', '0.0.0.1', '1.2.3.4', '127.255.0.128', '128.0.0.0', '172.21.255.254', '255.255.255.255') { @{ Address = $address; Number = $null } }
        @{ Address = 'fe80::1'; Number = 0 }
    ) {
        $lease = New-TestLease
        $lease.IPAddress = [System.Net.IPAddress]::Parse($Address)
        $row = ConvertTo-DhcpLeaseRow $lease 's' '' $script:Now
        $row.IPAddress | Should -BeExactly $Address
        $row.Number | Should -Be $(if ($null -ne $Number) { $Number } else { ConvertTo-DhcpAddressNumber $Address })
    }

    It 'A lease: late when it ended before the read, never when it has no end' {
        (ConvertTo-DhcpLeaseRow (New-TestLease -Expires $script:Now.AddHours(-2)) 's' '' $script:Now).Late | Should -BeTrue
        (ConvertTo-DhcpLeaseRow (New-TestLease -Expires $script:Now.AddHours(2)) 's' '' $script:Now).Late | Should -BeFalse
        $never = ConvertTo-DhcpLeaseRow (New-TestLease -Expires $null) 's' '' $script:Now
        $never.Late | Should -BeFalse
        $never.Never | Should -BeTrue
    }

    It 'A declined address: BAD_ADDRESS is not a computer, so it is not looked up in AD' {
        $declined = ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'BAD_ADDRESS' -State 'Declined') 's'
        $declined.LookupName | Should -BeExactly ''
        Get-DhcpRowName $declined | Should -BeExactly ''
        # A lease of that name that isn't declined, in any case, is the same; a declined one with another name too.
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'BAD_ADDRESS' -State 'Active') 's').LookupName | Should -BeExactly ''
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'bad_address' -State 'Active') 's').LookupName | Should -BeExactly ''
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'ORD-01' -State 'Declined') 's').LookupName | Should -BeExactly ''
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'ORD-01' -State 'Active') 's').LookupName | Should -BeExactly 'ORD-01'
    }

    It 'A lease: without a name, without an end, from a MAC with other separators' {
        $none = ConvertTo-DhcpLeaseRow (New-TestLease -HostName $null) 's'
        $none.HostName | Should -BeExactly ''
        $none.Name | Should -BeExactly ''
        $none.LookupName | Should -BeExactly ''
        $reserved = ConvertTo-DhcpLeaseRow (New-TestLease -State 'ActiveReservation' -Expires $null) 's' '' $script:Now
        $reserved.Expires | Should -BeNullOrEmpty
        $reserved.ExpiresText | Should -BeExactly 'jamais'
        $reserved.StateText | Should -BeExactly 'Réservé'
        (ConvertTo-DhcpLeaseRow (New-TestLease -ClientId '0015.5d0a.1201') 's').MAC | Should -BeExactly '00-15-5D-0A-12-01'
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'BAD ADDRESS') 's').LookupName | Should -BeExactly ''
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'ORD-04') 's').Name | Should -BeExactly 'ORD-04'
    }

    It 'A name a device gave itself: its control and format characters are each shown as �, and it isn''t looked up in AD' {
        $mark = [string][char]0xFFFD
        # A zero-width space that makes « ORD-01 » look like ORD-01, and a right-to-left mark that shows the rest backwards.
        $hidden = ConvertTo-DhcpLeaseRow (New-TestLease -HostName "ord-01$([char]0x200B).demo.local") 's'
        $hidden.Name | Should -BeExactly "ORD-01$mark"
        $hidden.HostName | Should -BeExactly "ord-01$mark.demo.local"
        Get-DhcpRowName $hidden | Should -BeExactly '' -Because 'what the AD lookup goes by: nothing'
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName "pc$([char]0x202E)10-dro") 's').Name | Should -BeExactly "PC$($mark)10-DRO"
        $reservation = [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.8.11'); ScopeId = [System.Net.IPAddress]::Parse('10.0.8.0'); ClientId = '00-17-c8-3a-5e-0b'; Name = "IMP$([char]0x0A)ACCUEIL"; Description = ''; Type = 'Dhcp' }
        (ConvertTo-DhcpReservationRow $reservation 's').Name | Should -BeExactly "IMP$($mark)ACCUEIL"
        ConvertTo-DhcpShownName 'Poste-Réception_2.demo.local' | Should -BeExactly 'Poste-Réception_2.demo.local'
        ConvertTo-DhcpShownName '' | Should -BeExactly ''
    }

    It 'Gives each lease of a list its own values, whatever the others hold' {
        # The values are worked out a column at a time: a line break in one, or one that's missing, mustn't shift the next.
        $leases = @(
            New-TestLease
            New-TestLease -Address '10.0.1.200' -ClientId "line`nbreak" -HostName "ord`n02.demo.local" -State "Odd`nState" -Expires $script:Now.AddMinutes(-30)
            New-TestLease -Address '10.10.100.9' -ClientId '' -HostName $null -Expires $null
            New-TestLease -Address 'fe80::1' -ClientId 'été-1' -HostName ' ord-03. ' -State 'Expired' -Expires $script:Now.AddDays(-1)
            New-TestLease -Address '10.0.1.7' -ClientId '0015.5D0A.1204' -HostName ('n' * 300) -State 'expired' -Expires $script:Now.AddMinutes(30)
            [pscustomobject]@{ IPAddress = "not`nan address"; ScopeId = '10.0.1.0'; ClientId = $null; HostName = 'ORD-05'; AddressState = 'Declined'; LeaseExpiryTime = [datetime]::MaxValue; Description = "two`nlines" }
            New-TestLease -Address '10.0.1.12' -HostName 'ord-06.demo.local'
        )
        $rows = @(ConvertTo-DhcpLeaseRowList $leases 'dhcp-01.demo.local' 'Postes' $script:Now)
        $rows.Count | Should -Be $leases.Count
        for ($i = 0; $i -lt $leases.Count; $i++) {
            $alone = ConvertTo-DhcpLeaseRow $leases[$i] 'dhcp-01.demo.local' 'Postes' $script:Now
            ($rows[$i] | ConvertTo-Json) | Should -BeExactly ($alone | ConvertTo-Json) -Because "lease $i"
            # As the functions it does the work of say it.
            $rows[$i].MAC | Should -BeExactly (Format-DhcpMac "$($leases[$i].ClientId)")
            $rows[$i].MacKey | Should -BeExactly (ConvertTo-DhcpMacKey $rows[$i].MAC)
            $rows[$i].AddressKey | Should -BeExactly (ConvertTo-DhcpAddressKey "$($leases[$i].IPAddress)")
            $rows[$i].HostName | Should -BeExactly (ConvertTo-DhcpShownName "$($leases[$i].HostName)".Trim())
            $rows[$i].StateText | Should -BeExactly (Get-DhcpStateText $leases[$i].AddressState)
            $rows[$i].ExpiresText | Should -BeExactly (Format-DhcpExpiry $rows[$i].Expires $script:Now)
            $rows[$i].Text | Should -BeExactly (Get-DhcpRowText $rows[$i])
        }
        $rows[-1].Name | Should -BeExactly 'ORD-06'
        # A grid keeps its selection by hash code: rows that share one make Ctrl+A on a large scope hold the window for minutes.
        @($rows | ForEach-Object { $_.GetHashCode() } | Select-Object -Unique).Count | Should -BeGreaterThan 1
        @(ConvertTo-DhcpLeaseRowList @() 'dhcp-01.demo.local').Count | Should -Be 0
    }

    It 'A reservation: used when its address has its lease, free when not' {
        $reservation = [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.8.11'); ScopeId = [System.Net.IPAddress]::Parse('10.0.8.0'); ClientId = '00-17-c8-3a-5e-0b'; Name = 'IMP-ACCUEIL'; Description = 'RDC'; Type = 'Dhcp' }
        $used = ConvertTo-DhcpReservationRow $reservation 'dhcp-01.demo.local' 'Imprimantes' $true
        $used.InUse | Should -BeTrue
        $used.StateText | Should -BeExactly 'Utilisée'
        $used.MAC | Should -BeExactly '00-17-C8-3A-5E-0B'
        $used.MacKey | Should -BeExactly '0017c83a5e0b'
        $used.Name | Should -BeExactly 'IMP-ACCUEIL'
        $used.SearchText | Should -BeExactly 'imp-accueil 10.0.8.11'
        $free = ConvertTo-DhcpReservationRow $reservation 'dhcp-01.demo.local' 'Imprimantes' $false
        $free.InUse | Should -BeFalse
        $free.StateText | Should -BeExactly 'Libre'
        $used.PSObject.Properties.Name | Should -Be 'Server', 'ScopeId', 'ScopeName', 'IPAddress', 'AddressKey', 'MAC', 'MacKey', 'Name', 'Description', 'InUse', 'StateText', 'SearchText', 'Late', 'Never', 'LookupName', 'Text'
        $used.Late | Should -BeFalse
        $used.Never | Should -BeTrue
        $used.LookupName | Should -BeExactly 'IMP-ACCUEIL.demo.local' -Because 'a bare name is looked up in the DHCP server''s own domain'
        $used.Text | Should -BeExactly (Get-DhcpRowText $used)
        $reservation.Name = 'Imprimante RDC'
        (ConvertTo-DhcpReservationRow $reservation 's').LookupName | Should -BeExactly ''
    }

    It 'Gives each reservation of a list its own values, whatever the others hold' {
        # A column at a time, as the leases: nothing in one may shift the next, and each value is what its own function says.
        $wide = [char]::ConvertFromUtf32(0x1F5A8)
        $odd = @(
            @{ Address = '10.0.8.11'; Mac = '00-17-c8-3a-5e-0b'; Name = 'IMP-ACCUEIL'; Description = 'RDC' }
            @{ Address = '10.0.8.200'; Mac = "line`nbreak"; Name = "imp`ndeux"; Description = "two`nlines" }
            @{ Address = '10.10.100.9'; Mac = ''; Name = $null; Description = $null }
            @{ Address = 'fe80::1'; Mac = 'été-1'; Name = "$([char]0xA0) imp-03. `t"; Description = '' }
            @{ Address = '10.0.8.7'; Mac = '0017.C83A.5E12'; Name = 'n' * 300; Description = ('d' * 253) + $wide + 'fin' }
            @{ Address = '10.0.8.12'; Mac = '00:17:C8:3a:5e:1f:'; Name = "imp$([char]0x202E)xcod"; Description = 'Étage 2' }
            @{ Address = '10.0.8.13'; Mac = $null; Name = 'Imprimante RDC'; Description = 'İstanbul' }
            @{ Address = '10.0.8.14'; Mac = 'abc'; Name = 'IMP_4.nord.demo.local..'; Description = "  espaces  " }
            @{ Address = '10.0.8.15'; Mac = '  0017c83a5e20 '; Name = '...'; Description = '$1 {0}' }
        )
        $reservations = @(foreach ($one in $odd) { [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse($one.Address); ScopeId = [System.Net.IPAddress]::Parse('10.0.8.0'); ClientId = $one.Mac; Name = $one.Name; Description = $one.Description; Type = 'Dhcp' } })
        $reservations += [pscustomobject]@{ IPAddress = "not`nan address"; ScopeId = '10.0.8.0'; ClientId = '00-17-C8-3A-5E-21'; Name = 'IMP-9'; Description = 'texte' }
        $used = [System.Collections.Generic.HashSet[string]]::new([string[]]('10.0.8.11', '10.0.8.12', 'fe80::1'))
        $rows = @(ConvertTo-DhcpReservationRowList $reservations 'dhcp-01.demo.local' 'Imprimantes' $used)
        $rows.Count | Should -Be $reservations.Count
        for ($i = 0; $i -lt $rows.Count; $i++) {
            $row, $given = $rows[$i], $reservations[$i]
            $inUse = $used.Contains("$($given.IPAddress)")
            ($row | ConvertTo-Json) | Should -BeExactly (ConvertTo-DhcpReservationRow $given 'dhcp-01.demo.local' 'Imprimantes' $inUse | ConvertTo-Json) -Because "reservation $i"
            $row.InUse | Should -BeExactly $inUse -Because "reservation $i"
            $row.StateText | Should -BeExactly $(if ($inUse) { 'Utilisée' } else { 'Libre' })
            $row.IPAddress | Should -BeExactly "$($given.IPAddress)"
            $row.AddressKey | Should -BeExactly (ConvertTo-DhcpAddressKey "$($given.IPAddress)")
            $row.MAC | Should -BeExactly (Format-DhcpMac "$($given.ClientId)") -Because "reservation $i"
            $row.MacKey | Should -BeExactly (ConvertTo-DhcpMacKey $row.MAC) -Because "reservation $i"
            $row.Name | Should -BeExactly (ConvertTo-DhcpShownName "$($given.Name)".Trim()) -Because "reservation $i"
            $row.Description | Should -BeExactly (ConvertTo-DhcpShownName "$($given.Description)") -Because "reservation $i"
            $row.SearchText | Should -BeExactly "$($row.Name) $($row.IPAddress)".ToLowerInvariant() -Because "reservation $i"
            $lookup = Get-DhcpLookupName $row.Name
            $row.LookupName | Should -BeExactly $(if ($lookup -and -not $lookup.Contains('.')) { "$lookup.demo.local" } else { $lookup }) -Because "reservation $i"
            $row.Text | Should -BeExactly (Get-DhcpRowText $row) -Because "reservation $i"
        }
        @(ConvertTo-DhcpReservationRowList @($reservations[0]) 'dhcp-01.demo.local' 'Imprimantes' $used).Name | Should -BeExactly 'IMP-ACCUEIL'
        @(ConvertTo-DhcpReservationRowList @() 'dhcp-01.demo.local').Count | Should -Be 0
        (ConvertTo-DhcpReservationRowList @($reservations[0]) 'dhcp-01.demo.local').InUse | Should -BeFalse -Because 'no address was said to be used'
    }

    It 'The name an AD lookup goes by: the host name of a lease, the name of a reservation, none when it isn''t a computer''s' {
        Get-DhcpRowName (ConvertTo-DhcpLeaseRow (New-TestLease) 's') | Should -BeExactly 'ord-01.demo.local'
        Get-DhcpRowName (ConvertTo-DhcpLeaseRow (New-TestLease -HostName '') 's') | Should -BeExactly ''
        Get-DhcpLookupName 'ORD-04' | Should -BeExactly 'ORD-04'
        Get-DhcpLookupName 'ord-01.demo.local.' | Should -BeExactly 'ord-01.demo.local'
        Get-DhcpLookupName "x') -or (Name -like '*" | Should -BeExactly ''
        Get-DhcpLookupName 'a b' | Should -BeExactly ''
        Get-DhcpLookupName '' | Should -BeExactly ''
        # A row that has no LookupName (a hand-made one) is worked out; one that has it is read as it is.
        Get-DhcpRowName ([pscustomobject]@{ HostName = 'ord-02.demo.local'; Name = 'ORD-02' }) | Should -BeExactly 'ord-02.demo.local'
        Get-DhcpRowName ([pscustomobject]@{ Name = 'IMP-ACCUEIL' }) | Should -BeExactly 'IMP-ACCUEIL'
        Get-DhcpRowName ([pscustomobject]@{ HostName = 'ord-02'; LookupName = 'x' }) | Should -BeExactly 'x'
    }

    It 'A server''s short name: its first label in capitals, an address as it is' {
        Get-DhcpShortName 'dhcp-01.demo.local' | Should -BeExactly 'DHCP-01'
        Get-DhcpShortName 'dhcp-01' | Should -BeExactly 'DHCP-01'
        Get-DhcpShortName '10.0.0.21' | Should -BeExactly '10.0.0.21'
    }
}

Describe 'Which scope an address is in' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }

    It 'An address is in the scope whose subnet holds it' {
        $scope = ConvertTo-DhcpScopeRow (New-TestScope '10.0.4.0') $null 's'
        $scope.Mask = '255.255.252.0'
        Test-DhcpInScope $scope '10.0.7.200' | Should -BeTrue
        Test-DhcpInScope $scope '10.0.4.1' | Should -BeTrue
        Test-DhcpInScope $scope '10.0.8.1' | Should -BeFalse
        Test-DhcpInScope $scope 'fd00:10::11' | Should -BeFalse
        Test-DhcpInScope $scope 'pas une adresse' | Should -BeFalse
    }

    It 'Among many scopes, those that hold an address come in their order, the same as asked one by one' {
        $scopes = @(foreach ($each in @('10.0.4.0', '255.255.252.0'), @('10.0.7.0', '255.255.255.0'), @('10.0.0.0', '255.0.0.0'), @('10.0.7.128', '255.255.255.128'), @('10.0.8.0', '255.255.255.0'),
                    @('0.0.0.0', '0.0.0.0'), @('pas une adresse', '255.255.255.0'), @('10.0.7.0', 'x'), @('10.0.7.0', 'x'), @('', ''), @('::1', 'ffff::'), @('10.0.7.0', '')) { [pscustomobject]@{ ScopeId = $each[0]; Mask = $each[1] } })
        @(Get-DhcpHoldingScope $scopes '10.0.7.200' | ForEach-Object ScopeId) | Should -Be '10.0.4.0', '10.0.7.0', '10.0.0.0', '10.0.7.128', '0.0.0.0'
        foreach ($address in '10.0.7.200', '10.0.7.5', '10.0.8.1', '192.168.1.1', '255.255.255.255', '0.0.0.0', 'fd00:10::11', 'pas une adresse', '') {
            $one = @($scopes | Where-Object { Test-DhcpInScope $_ $address })
            $all = @(Get-DhcpHoldingScope $scopes $address)
            $all.Count | Should -Be $one.Count -Because "'$address'"
            for ($i = 0; $i -lt $one.Count; $i++) { [object]::ReferenceEquals($all[$i], $one[$i]) | Should -BeTrue -Because "'$address'" }
        }
        @(Get-DhcpHoldingScope @() '10.0.7.200').Count | Should -Be 0
        # Another list has its own subnets, whatever was kept of this one.
        @(Get-DhcpHoldingScope @($scopes[4], $scopes[0]) '10.0.8.1' | ForEach-Object ScopeId) | Should -Be '10.0.8.0'
    }
}

Describe 'An address as a number' {
    It '<Address> is <Number>, and back' -ForEach @(
        @{ Address = '0.0.0.0'; Number = 0L }
        @{ Address = '0.0.0.1'; Number = 1L }
        @{ Address = '10.0.1.100'; Number = 167772516L }
        @{ Address = '127.255.255.255'; Number = 2147483647L }
        @{ Address = '128.0.0.0'; Number = 2147483648L }
        @{ Address = '255.255.255.255'; Number = 4294967295L }
    ) {
        $found = ConvertTo-DhcpAddressNumber $Address
        $found | Should -BeOfType ([long])
        $found | Should -Be $Number
        ConvertFrom-DhcpAddressNumber $Number | Should -BeExactly $Address
    }

    It 'There is no number for « <Text> »' -ForEach @(
        @{ Text = '' }
        @{ Text = 'pas une adresse' }
        @{ Text = '10.0.0.256' }
        @{ Text = '10.0.1.0/24' }
        @{ Text = 'fe80::1' }
        @{ Text = '::ffff:10.0.0.1' }
    ) {
        $null -eq (ConvertTo-DhcpAddressNumber $Text) | Should -BeTrue
    }
}

Describe 'A scope''s exclusions' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    BeforeAll {
        function New-TestExclusion($Start, $End) { [pscustomobject]@{ ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); StartRange = $Start; EndRange = $End } }
        function Get-TestRange($Read) { @($Read.Exclusions | ForEach-Object { '{0}-{1}' -f (ConvertFrom-DhcpAddressNumber $_.Start), (ConvertFrom-DhcpAddressNumber $_.End) }) }
    }

    It 'Postes: its one range, as numbers, in one call' {
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
        $read = Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.1.0'
        $read.PSObject.Properties.Name | Should -Be 'Server', 'ScopeId', 'Exclusions', 'Problem', 'ReadAt'
        $read.Server | Should -BeExactly 'dhcp-01.demo.local'
        $read.ScopeId | Should -BeExactly '10.0.1.0'
        $read.Problem | Should -BeExactly ''
        $read.ReadAt | Should -BeOfType ([datetime])
        $read.Exclusions -is [array] | Should -BeTrue
        @($read.Exclusions).Count | Should -Be 1
        $read.Exclusions[0].PSObject.Properties.Name | Should -Be 'Start', 'End'
        @($read.Exclusions[0].Start, $read.Exclusions[0].End) | Should -Be @(167772516L, 167772525L)
        @(Get-Content $env:REPERE_FAKEAD_DHCP_LOG) | Should -Be @('Get-DhcpServerv4ExclusionRange -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0')
    }

    It 'The ranges are in address order, whatever order the server gives them' {
        Mock Get-DhcpServerv4ExclusionRange {
            New-TestExclusion ([System.Net.IPAddress]::Parse('10.0.1.100')) ([System.Net.IPAddress]::Parse('10.0.1.109'))
            New-TestExclusion ([System.Net.IPAddress]::Parse('10.0.1.3')) ([System.Net.IPAddress]::Parse('10.0.1.3'))
            New-TestExclusion '10.0.1.20' '10.0.1.29'
        }
        Get-TestRange (Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.1.0') | Should -Be '10.0.1.3-10.0.1.3', '10.0.1.20-10.0.1.29', '10.0.1.100-10.0.1.109'
    }

    It 'A scope with none has an empty list, not a problem' {
        $read = Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.4.0'
        $read.Problem | Should -BeExactly ''
        $read.Exclusions -is [array] | Should -BeTrue
        $read.Exclusions.Count | Should -Be 0
    }

    It '« Not found » (<Code>) counts as none' -ForEach @(@{ Code = 1168 }, @{ Code = 259 }) {
        Mock Get-DhcpServerv4ExclusionRange { throw [System.ComponentModel.Win32Exception]::new($Code) }
        $read = Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.1.0'
        $read.Problem | Should -BeExactly ''
        $read.Exclusions -is [array] | Should -BeTrue
        $read.Exclusions.Count | Should -Be 0
    }

    It 'A read that fails says why, throws nothing and gives no range: <Case>' -ForEach @(
        @{ Case = 'denied'; Server = 'dhcp-03.demo.local'; Setup = {}; Reason = 'accès refusé (Utilisateurs DHCP)' }
        @{ Case = 'unreachable'; Server = 'dhcp-01.demo.local'; Setup = { $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01' }; Reason = 'le serveur ne répond pas' }
        @{ Case = 'service stopped'; Server = 'dhcp-01.demo.local'; Setup = { $env:REPERE_FAKEAD_DHCP_STOPPED = 'dhcp-01' }; Reason = 'le service Serveur DHCP n''est pas démarré' }
        @{ Case = 'no module'; Server = 'dhcp-01.demo.local'; Setup = { $env:REPERE_FAKEAD_DHCP_NOMODULE = '1' }; Reason = 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP' }
    ) {
        & $Setup
        $read = Read-DhcpExclusion $Server '10.0.1.0'
        $read.Problem | Should -BeExactly $Reason
        $read.Exclusions.Count | Should -Be 0
    }

    It 'A server whose database fails is a failure, not a scope without exclusions: its excluded addresses would pass for free' {
        Mock Get-DhcpServerv4ExclusionRange { throw [System.ComponentModel.Win32Exception]::new(20013) }
        $read = Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.1.0'
        $read.Problem | Should -Not -BeNullOrEmpty
        $read.Exclusions.Count | Should -Be 0
    }

    It 'A scope the server hasn''t is a failure, not a scope without exclusions' {
        $read = Read-DhcpExclusion 'dhcp-nord.nord.demo.local' '10.0.1.0'
        $read.Problem | Should -Not -BeNullOrEmpty
        $read.Exclusions.Count | Should -Be 0
    }

    It 'A range that can''t be read fails the whole read: <Case>' -ForEach @(
        @{ Case = 'a start that isn''t an address'; Start = 'pas une adresse'; End = '10.0.1.60' }
        @{ Case = 'no end'; Start = '10.0.1.50'; End = $null }
        @{ Case = 'an IPv6 address'; Start = 'fe80::1'; End = 'fe80::2' }
        @{ Case = 'an end before its start'; Start = '10.0.1.60'; End = '10.0.1.50' }
    ) {
        Mock Get-DhcpServerv4ExclusionRange { New-TestExclusion '10.0.1.20' '10.0.1.29'; New-TestExclusion $Start $End }
        $read = Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.1.0'
        $read.Problem | Should -BeExactly 'réponse illisible du serveur'
        $read.Exclusions.Count | Should -Be 0 -Because 'a list with a range left out would say its addresses are free'
    }

    It 'A range without its properties is unreadable too' {
        Mock Get-DhcpServerv4ExclusionRange { [pscustomobject]@{ ScopeId = '10.0.1.0' } }
        (Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.1.0').Problem | Should -BeExactly 'réponse illisible du serveur'
    }
}

Describe 'A scope''s gateway and DNS servers' {
    BeforeEach { Reset-Dhcp; $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log" }
    AfterEach { Reset-Dhcp }
    BeforeAll {
        function New-TestOption([int]$Id, $Value, [string]$Policy = '', [string]$Class = '') { [pscustomobject]@{ OptionId = [uint32]$Id; Value = $Value; PolicyName = $Policy; UserClass = $Class; VendorClass = '' } }
    }

    It 'Postes: its own gateway, and the server''s DNS servers, which it has none of' {
        $read = Read-DhcpOption 'dhcp-01.demo.local' '10.0.1.0'
        $read.PSObject.Properties.Name | Should -Be 'Server', 'ScopeId', 'Gateway', 'Dns', 'Problem', 'ReadAt'
        $read.Problem | Should -BeExactly ''
        $read.Gateway | Should -Be '10.0.1.1'
        $read.Dns | Should -Be '10.0.0.10', '10.0.0.11'
        @(Get-Content $env:REPERE_FAKEAD_DHCP_LOG) | Should -Be 'Get-DhcpServerv4OptionValue -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0', 'Get-DhcpServerv4OptionValue -ComputerName dhcp-01.demo.local'
    }

    It 'Wi-Fi invités has both: its own win, and the server''s aren''t asked for' {
        $read = Read-DhcpOption 'dhcp-01.demo.local' '10.0.4.0'
        $read.Gateway | Should -Be '10.0.4.1'
        $read.Dns | Should -Be '9.9.9.9', '149.112.112.112'
        @(Get-Content $env:REPERE_FAKEAD_DHCP_LOG).Count | Should -Be 1
    }

    It 'One set nowhere is an empty list, not a problem' {
        $read = Read-DhcpOption 'dhcp-nord.nord.demo.local' '10.0.22.0'
        $read.Problem | Should -BeExactly ''
        $read.Gateway -is [array] | Should -BeTrue
        $read.Gateway.Count | Should -Be 0
        $read.Dns | Should -Be '10.0.0.30'
    }

    It 'An error that only says no option is set (<Code>) counts as none' -ForEach @(@{ Code = 20010 }, @{ Code = 1168 }, @{ Code = 259 }) {
        Mock Get-DhcpServerv4OptionValue { throw [System.ComponentModel.Win32Exception]::new($Code) }
        $read = Read-DhcpOption 'dhcp-01.demo.local' '10.0.1.0'
        $read.Problem | Should -BeExactly ''
        @($read.Gateway).Count + @($read.Dns).Count | Should -Be 0
    }

    It 'What a policy or a class gives isn''t everyone''s: left out, and a value set to nothing is the server''s' {
        Mock Get-DhcpServerv4OptionValue {
            if ($ScopeId) { New-TestOption 3 @('10.0.1.9') 'Invités'; New-TestOption 3 @('10.0.1.8') '' 'Classe'; New-TestOption 3 @('10.0.1.1'); New-TestOption 6 @() }
            else { New-TestOption 3 @('10.9.9.9'); New-TestOption 6 @('10.0.0.10') }
        }
        $read = Read-DhcpOption 'dhcp-01.demo.local' '10.0.1.0'
        $read.Gateway | Should -Be '10.0.1.1'
        $read.Dns | Should -Be '10.0.0.10'
    }

    It 'A value that isn''t an address fails the whole read' {
        Mock Get-DhcpServerv4OptionValue { New-TestOption 3 @('pas une adresse') }
        $read = Read-DhcpOption 'dhcp-01.demo.local' '10.0.1.0'
        $read.Problem | Should -BeExactly 'réponse illisible du serveur'
        $read.Gateway.Count | Should -Be 0
    }

    It 'A read that fails says why and throws nothing: <Case>' -ForEach @(
        @{ Case = 'denied'; Server = 'dhcp-03.demo.local'; Setup = {}; Reason = 'accès refusé (Utilisateurs DHCP)' }
        @{ Case = 'unreachable'; Server = 'dhcp-01.demo.local'; Setup = { $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01' }; Reason = 'le serveur ne répond pas' }
    ) {
        & $Setup
        (Read-DhcpOption $Server '10.0.1.0').Problem | Should -BeExactly $Reason
    }

    It 'A scope the server hasn''t is a failure, not a scope without options' {
        (Read-DhcpOption 'dhcp-nord.nord.demo.local' '10.0.1.0').Problem | Should -Not -BeNullOrEmpty
    }

    It 'Is kept apart from the scope''s read, failed or not, and forgotten alone' {
        Set-DhcpOptionCache (Read-DhcpOption 'dhcp-01.demo.local' '10.0.1.0')
        Set-DhcpOptionCache (Read-DhcpOption 'dhcp-01.demo.local' '10.0.4.0')
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        Clear-DhcpOptionCache 'DHCP-01.demo.local' '10.0.1.0'
        Get-DhcpOptionCache 'dhcp-01.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        (Get-DhcpOptionCache 'dhcp-01.demo.local' '10.0.4.0').Gateway | Should -Be '10.0.4.1'
        Clear-DhcpCache
        Get-DhcpOptionCache 'dhcp-01.demo.local' '10.0.4.0' | Should -BeNullOrEmpty
    }
}

Describe 'A failover pair is one group' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It 'Two servers in failover for all their scopes: one group, each scope once, from the first by name' {
        $one = New-TestServerRead 'dhcp-01.demo.local' '10.0.1.0', '10.0.4.0' 'dhcp-02.demo.local'
        $two = New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0', '10.0.4.0' 'dhcp-01.demo.local'
        $groups = @(Merge-DhcpServerScope @($two, $one))
        $groups.Count | Should -Be 1
        $groups[0].Id | Should -BeExactly 'dhcp-01.demo.local+dhcp-02.demo.local'
        $groups[0].Servers | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        $groups[0].Label | Should -BeExactly 'DHCP-01 ⇄ DHCP-02'
        $groups[0].Sub | Should -BeExactly 'basculement'
        $groups[0].Problem | Should -BeExactly ''
        @($groups[0].Failed).Count | Should -Be 0
        @($groups[0].Scopes).Count | Should -Be 2
        @($groups[0].Scopes | ForEach-Object Server | Select-Object -Unique) | Should -Be 'dhcp-01.demo.local'
        @($groups[0].Scopes | ForEach-Object Partner | Select-Object -Unique) | Should -Be 'dhcp-02.demo.local'
        $groups[0].PSObject.Properties.Name | Should -Be 'Id', 'Servers', 'Label', 'Sub', 'Problem', 'Failed', 'Scopes'
    }

    It 'The first partner failed: the scopes come from the other, said in Failed' {
        $one = New-TestServerRead 'dhcp-01.demo.local' @() '' 'accès refusé (Utilisateurs DHCP)'
        $two = New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0' 'dhcp-01.demo.local'
        $group = @(Merge-DhcpServerScope @($one, $two))
        $group.Count | Should -Be 1
        $group[0].Scopes[0].Server | Should -BeExactly 'dhcp-02.demo.local'
        $group[0].Scopes[0].Partner | Should -BeExactly 'dhcp-01.demo.local'
        $group[0].Problem | Should -BeExactly ''
        @($group[0].Failed) | Should -Be 'DHCP-01 : accès refusé (Utilisateurs DHCP)'
    }

    It 'Two servers of the same first label in two domains are told apart by their whole name, in Label and Failed' {
        $list = @(ConvertTo-DhcpServer @([pscustomobject]@{ DnsName = 'dhcp-01.demo.local'; IPAddress = '10.0.0.21' }, [pscustomobject]@{ DnsName = 'dhcp-01.nord.demo.local'; IPAddress = '10.1.0.21' }, [pscustomobject]@{ DnsName = 'dhcp-02.demo.local'; IPAddress = '10.0.0.22' }))
        $one = New-TestServerRead 'dhcp-01.demo.local' @() '' 'accès refusé (Utilisateurs DHCP)'
        $two = New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0' 'dhcp-01.demo.local'
        $group = @(Merge-DhcpServerScope @($one, $two) $list)
        @($group[0].Failed) | Should -Be 'dhcp-01.demo.local : accès refusé (Utilisateurs DHCP)'
        $group[0].Label | Should -BeExactly 'dhcp-01.demo.local ⇄ DHCP-02' -Because 'DHCP-02 has no namesake'
        $alone = @(Merge-DhcpServerScope @((New-TestServerRead 'dhcp-01.nord.demo.local' @() '' 'le serveur ne répond pas'), (New-TestServerRead 'dhcp-01.demo.local' @() '' 'accès refusé (Utilisateurs DHCP)')) $list)
        @($alone | ForEach-Object { $_.Label }) | Should -Be 'dhcp-01.demo.local', 'dhcp-01.nord.demo.local'
        @(Merge-DhcpServerScope @($one, $two))[0].Failed | Should -Be 'DHCP-01 : accès refusé (Utilisateurs DHCP)' -Because 'without AD''s list there''s nothing to tell apart'
    }

    It 'Both failed: a group with the problem, the one reason said once when it''s the same' {
        $same = @(Merge-DhcpServerScope @((New-TestServerRead 'dhcp-01.demo.local' @() '' 'le serveur ne répond pas'), (New-TestServerRead 'dhcp-02.demo.local' @() '' 'le serveur ne répond pas')))
        $same.Count | Should -Be 2
        $same[0].Problem | Should -BeExactly 'le serveur ne répond pas'
        $same[0].Sub | Should -BeExactly 'le serveur ne répond pas'
        @($same[0].Scopes).Count | Should -Be 0
    }

    It 'Two failed that are in failover (known from the one that answered before) say each reason' {
        # Their failover isn't known from a read that failed: the servers list is what ties them, when a partner is told.
        $one = New-TestServerRead 'dhcp-01.demo.local' @() '' 'accès refusé (Utilisateurs DHCP)'
        $one.Failover = @([pscustomobject]@{ Name = 'pair'; Partner = 'dhcp-02.demo.local'; ScopeIds = @('10.0.1.0'); Mode = 'LoadBalance'; State = 'Normal' })
        $two = New-TestServerRead 'dhcp-02.demo.local' @() '' 'le serveur ne répond pas'
        $group = @(Merge-DhcpServerScope @($one, $two))
        $group.Count | Should -Be 1
        $group[0].Problem | Should -BeExactly 'DHCP-01 : accès refusé (Utilisateurs DHCP) ; DHCP-02 : le serveur ne répond pas'
    }

    It 'A server with no failover is a group of its own, with its domain; a server that failed says why' {
        $groups = @(Merge-DhcpServerScope @(
                (New-TestServerRead 'dhcp-nord.nord.demo.local' '10.0.2.0'),
                (New-TestServerRead 'dhcp-03.demo.local' @() '' 'accès refusé (Utilisateurs DHCP)'),
                (New-TestServerRead 'dhcp-01.demo.local' '10.0.1.0' 'dhcp-02.demo.local')
            ))
        $groups.Count | Should -Be 3
        @($groups.Label) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03', 'DHCP-NORD'
        $nord = $groups | Where-Object Label -EQ 'DHCP-NORD'
        $nord.Sub | Should -BeExactly 'nord.demo.local'
        $nord.Scopes[0].Partner | Should -BeExactly ''
        $three = $groups | Where-Object Label -EQ 'DHCP-03'
        $three.Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        $three.Sub | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
    }

    It 'A partner not read (unchecked) is in the group all the same, and its servers'' scopes still come once' {
        $group = @(Merge-DhcpServerScope @(New-TestServerRead 'dhcp-01.demo.local' '10.0.1.0', '10.0.4.0' 'dhcp-02.demo.local'))
        $group.Count | Should -Be 1
        $group[0].Servers | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        $group[0].Label | Should -BeExactly 'DHCP-01 ⇄ DHCP-02'
        @($group[0].Scopes).Count | Should -Be 2
    }

    It 'A partner given by its short name or its address is found among the servers' {
        $servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local'; Short = 'DHCP-01'; Address = '10.0.0.21' }, [pscustomobject]@{ Name = 'dhcp-02.demo.local'; Short = 'DHCP-02'; Address = '10.0.0.22' })
        foreach ($given in 'DHCP-02', '10.0.0.22', 'dhcp-02.demo.local.') {
            $one = New-TestServerRead 'dhcp-01.demo.local' '10.0.1.0' $given
            $two = New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0' 'dhcp-01.demo.local'
            $groups = @(Merge-DhcpServerScope @($one, $two) $servers)
            $groups.Count | Should -Be 1 -Because $given
            @($groups[0].Scopes).Count | Should -Be 1 -Because $given
            # The row's partner is the server's name, which a read works with; the row the read kept is as it was.
            $groups[0].Scopes[0].Partner | Should -BeExactly 'dhcp-02.demo.local' -Because $given
            $one.Scopes[0].Partner | Should -BeExactly $given        }
    }

    It 'A server AD lists once for each address: all its addresses are kept, and a partner given by any of them is that server' {
        $found = @(
            [pscustomobject]@{ DnsName = 'dhcp-02.demo.local'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.22') }
            [pscustomobject]@{ DnsName = 'dhcp-02.demo.local'; IPAddress = [System.Net.IPAddress]::Parse('10.0.5.22') }
            [pscustomobject]@{ DnsName = 'dhcp-02.demo.local.'; IPAddress = [System.Net.IPAddress]::Parse('10.0.5.22') }
            [pscustomobject]@{ DnsName = 'dhcp-01.demo.local'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.21') }
        )
        $servers = @(ConvertTo-DhcpServer $found)
        $servers.Count | Should -Be 2
        $servers[1].Address | Should -BeExactly '10.0.0.22'
        @($servers[1].Addresses) | Should -Be '10.0.0.22', '10.0.5.22'
        @($servers[0].Addresses) | Should -Be '10.0.0.21'
        $one = New-TestServerRead 'dhcp-01.demo.local' '10.0.1.0' '10.0.5.22'
        $two = New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0' 'dhcp-01.demo.local'
        $groups = @(Merge-DhcpServerScope @($one, $two) $servers)
        $groups.Count | Should -Be 1
        $groups[0].Servers | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        $groups[0].Scopes[0].Partner | Should -BeExactly 'dhcp-02.demo.local'
    }

    It 'Only some scopes in failover: those come once, the others from their own server, in address order' {
        $one = New-TestServerRead 'dhcp-01.demo.local' '10.0.4.0', '10.0.1.0', '10.0.9.0' 'dhcp-02.demo.local' -FailoverScope '10.0.1.0', '10.0.4.0'
        $two = New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0', '10.0.4.0', '10.0.12.0' 'dhcp-01.demo.local' -FailoverScope '10.0.1.0', '10.0.4.0'
        $group = @(Merge-DhcpServerScope @($one, $two))
        @($group[0].Scopes.ScopeId) | Should -Be '10.0.1.0', '10.0.4.0', '10.0.9.0', '10.0.12.0'
        @($group[0].Scopes | Where-Object ScopeId -EQ '10.0.12.0').Server | Should -BeExactly 'dhcp-02.demo.local'
        @($group[0].Scopes | Where-Object ScopeId -EQ '10.0.9.0').Partner | Should -BeExactly ''
    }

    It 'A failover set up between the two reads: the scope comes once, from the partner that knows of it, whichever was read first' {
        # The one read before (its row has no partner) sorts first, then last.
        foreach ($case in @('dhcp-01.demo.local', 'dhcp-02.demo.local'), @('dhcp-02.demo.local', 'dhcp-01.demo.local')) {
            $before = New-TestServerRead $case[0] '10.0.1.0', '10.0.4.0'
            $after = New-TestServerRead $case[1] '10.0.1.0', '10.0.9.0' $case[0] -FailoverScope '10.0.1.0'
            $group = @(Merge-DhcpServerScope @($before, $after))
            $group.Count | Should -Be 1
            @($group[0].Scopes.ScopeId) | Should -Be '10.0.1.0', '10.0.4.0', '10.0.9.0' -Because "$($case[0]) was read first"
            $group[0].Scopes[0].Server | Should -BeExactly $case[1]
            $group[0].Scopes[0].Partner | Should -BeExactly $case[0] -Because 'its leases are asked of the other when one fails'
            $group[0].Scopes[1].Server | Should -BeExactly $case[0] -Because 'a scope out of the failover stays its own server''s'
        }
        # The partner given by its address, as a failover may.
        $servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local'; Address = '10.0.0.21' }, [pscustomobject]@{ Name = 'dhcp-02.demo.local'; Address = '10.0.0.22' })
        $group = @(Merge-DhcpServerScope @((New-TestServerRead 'dhcp-01.demo.local' '10.0.1.0'), (New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0' '10.0.0.21')) $servers)
        @($group[0].Scopes).Count | Should -Be 1
        $group[0].Scopes[0].Partner | Should -BeExactly 'dhcp-01.demo.local'
    }

    It 'A chain of failovers (A-B, B-C, C-D): the scope of A-B and the one of C-D with the same address are both listed' {
        $reads = @(
            New-TestServerRead 'a.demo.local' '10.0.1.0' 'b.demo.local'
            New-TestServerRead 'b.demo.local' '10.0.1.0', '10.0.2.0' 'a.demo.local' -FailoverScope '10.0.1.0'
            New-TestServerRead 'c.demo.local' '10.0.1.0', '10.0.2.0' 'd.demo.local' -FailoverScope '10.0.1.0'
            New-TestServerRead 'd.demo.local' '10.0.1.0' 'c.demo.local')
        # B-C, for 10.0.2.0.
        $reads[1].Scopes[1].Partner = 'c.demo.local'
        $reads[1].Failover += [pscustomobject]@{ Name = 'b-c'; Partner = 'c.demo.local'; ScopeIds = @('10.0.2.0'); Mode = 'LoadBalance'; State = 'Normal' }
        $reads[2].Scopes[1].Partner = 'b.demo.local'
        $reads[2].Failover += [pscustomobject]@{ Name = 'b-c'; Partner = 'b.demo.local'; ScopeIds = @('10.0.2.0'); Mode = 'LoadBalance'; State = 'Normal' }
        $group = @(Merge-DhcpServerScope $reads)
        $group.Count | Should -Be 1
        @($group[0].Scopes | ForEach-Object { "$($_.ScopeId) $($_.Server) $($_.Partner)" } | Sort-Object) | Should -Be @(
            '10.0.1.0 a.demo.local b.demo.local', '10.0.1.0 c.demo.local d.demo.local', '10.0.2.0 b.demo.local c.demo.local')
    }

    It 'Scopes are in address order, those of one address as given, with or without an id that isn''t an address' {
        $row = { param($id, $name) [pscustomobject]@{ ScopeId = $id; Name = $name } }
        $scopes = @((& $row '10.0.12.0' 'a'), (& $row '10.0.4.0' 'b'), (& $row '192.168.0.0' 'c'), (& $row '10.0.4.0' 'd'), (& $row '9.0.0.0' 'e'), (& $row '255.255.255.255' 'f'), (& $row '10.0.4.0' 'g'))
        @(Get-DhcpSortedScope $scopes | ForEach-Object Name) -join '' | Should -BeExactly 'ebdgacf'
        @(Get-DhcpSortedScope @($scopes[0], $scopes[1])).Name | Should -Be 'b', 'a'
        @(Get-DhcpSortedScope @($scopes[0])).Name | Should -Be 'a'
        @(Get-DhcpSortedScope @()).Count | Should -Be 0
        $mixed = $scopes + (& $row 'pas une adresse' 'h')
        @(Get-DhcpSortedScope $mixed | ForEach-Object Name) -join '' | Should -BeExactly (@($mixed | Sort-Object { ConvertTo-DhcpAddressKey $_.ScopeId } | ForEach-Object Name) -join '')
    }

    It 'Gives a group again, the same one, while the reads it''s made from are the same' {
        $servers = @(foreach ($n in 1..3) { [pscustomobject]@{ Name = "dhcp-0$n.demo.local"; Address = "10.0.0.2$n" } })
        $one = New-TestServerRead 'dhcp-01.demo.local' '10.0.4.0', '10.0.1.0' 'dhcp-02.demo.local'
        $two = New-TestServerRead 'dhcp-02.demo.local' '10.0.1.0', '10.0.4.0' 'dhcp-01.demo.local'
        $three = New-TestServerRead 'dhcp-03.demo.local' '10.0.9.0'
        $kept = @{}
        $same = { param($a, $b) [object]::ReferenceEquals($a, $b) }
        $pair = @(Merge-DhcpServerScope @($one) $servers $kept)[0]
        $first = @(Merge-DhcpServerScope @($one, $three) $servers $kept)
        & $same $first[0] $pair | Should -BeTrue -Because 'another server came in'
        # The partner's answer makes the pair again.
        $second = @(Merge-DhcpServerScope @($one, $two, $three) $servers $kept)
        & $same $second[0] $first[0] | Should -BeFalse
        & $same $second[1] $first[1] | Should -BeTrue
        # A percent (F5): the read is the same, its scopes aren't.
        $three.Scopes = @($three.Scopes[0].PSObject.Copy())
        $third = @(Merge-DhcpServerScope @($one, $two, $three) $servers $kept)
        & $same $third[0] $second[0] | Should -BeTrue
        & $same $third[1] $second[1] | Should -BeFalse
        & $same $third[1].Scopes[0] $three.Scopes[0] | Should -BeTrue
        # Another list of servers, which names them: all again. One that's gone isn't kept.
        $fourth = @(Merge-DhcpServerScope @($one, $two) @($servers) $kept)
        & $same $fourth[0] $third[0] | Should -BeFalse
        @($kept.Keys) | Should -Be $fourth[0].Id
        # Without a place to keep them, or with it, they are the same groups.
        ConvertTo-Json -Depth 5 $fourth | Should -BeExactly (ConvertTo-Json -Depth 5 @(Merge-DhcpServerScope @($one, $two) $servers))
        & $same @(Merge-DhcpServerScope @($one) $servers)[0] @(Merge-DhcpServerScope @($one) $servers)[0] | Should -BeFalse
    }

    It 'Nothing read is no group' {
        @(Merge-DhcpServerScope @()).Count | Should -Be 0
    }
}

Describe 'The cache' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It 'A list of servers that couldn''t be read is read again after DhcpRetrySeconds; one that could, never' {
        $now = $script:Now
        Test-DhcpListRetry $null $now | Should -BeFalse
        Test-DhcpListRetry ([pscustomobject]@{ Servers = @(); Problem = 'accès refusé'; ReadAt = $now.AddSeconds(-299) }) $now | Should -BeFalse
        Test-DhcpListRetry ([pscustomobject]@{ Servers = @(); Problem = 'accès refusé'; ReadAt = $now.AddSeconds(-300) }) $now | Should -BeTrue
        Test-DhcpListRetry ([pscustomobject]@{ Servers = @(); Problem = ''; ReadAt = $now.AddDays(-1) }) $now | Should -BeFalse
    }

    It 'A server that failed the card is kept for DhcpRetrySeconds; an answer, or Actualiser, forgets it; a failure only repeated changes nothing' {
        $now = $script:Now
        Set-DhcpFindAnswer @([pscustomobject]@{ Server = 'DHCP-01.demo.local'; Problem = 'le serveur ne répond pas' }, [pscustomobject]@{ Server = 'dhcp-02.demo.local'; Problem = '' }) $now
        $failed = Get-DhcpRecentFailure $now.AddSeconds(299)
        $failed.Count | Should -Be 1
        $failed['dhcp-01.demo.local'] | Should -BeExactly 'le serveur ne répond pas'
        (Get-DhcpRecentFailure $now.AddSeconds(300)).Count | Should -Be 0
        # A failure the card gave again without asking (Kept) doesn't start the wait again: the server is asked once it's over.
        Set-DhcpFindAnswer @([pscustomobject]@{ Server = 'dhcp-01.demo.local'; Problem = 'le serveur ne répond pas'; Kept = $true }) $now.AddSeconds(200)
        (Get-DhcpRecentFailure $now.AddSeconds(300)).Count | Should -Be 0
        Set-DhcpFindAnswer @([pscustomobject]@{ Server = 'dhcp-01.demo.local'; Problem = '' }) $now
        (Get-DhcpRecentFailure $now).Count | Should -Be 0
        Set-DhcpFindAnswer @([pscustomobject]@{ Server = 'dhcp-01.demo.local'; Problem = 'x' }) $now
        Clear-DhcpCache 'dhcp-01.demo.local'
        (Get-DhcpRecentFailure $now).Count | Should -Be 1 -Because 'only Actualiser, which clears it all, forgets them'
        Clear-DhcpCache
        (Get-DhcpRecentFailure $now).Count | Should -Be 0
    }

    It 'Counts the full clears, which a card read that started before one reads (one server''s clear isn''t one)' {
        $before = $script:DhcpCacheGeneration
        Clear-DhcpCache 'dhcp-01.demo.local'
        $script:DhcpCacheGeneration | Should -Be $before
        Clear-DhcpCache
        $script:DhcpCacheGeneration | Should -Be ($before + 1)
    }

    It 'Keeps a server''s read and its scopes'' by server and scope, whatever the case of the name' {
        $server = New-DhcpServerRead 'DHCP-01.demo.local'
        Set-DhcpServerCache $server
        Get-DhcpServerCache 'dhcp-01.demo.local' | Should -Be $server
        Get-DhcpServerCache 'dhcp-02.demo.local' | Should -BeNullOrEmpty
        $scope = New-DhcpScopeRead 'dhcp-01.demo.local' '10.0.1.0'
        Set-DhcpScopeCache $scope
        Set-DhcpScopeCache (New-DhcpScopeRead 'dhcp-01.demo.local' '10.0.4.0' 'accès refusé (Utilisateurs DHCP)')
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0' | Should -Be $scope
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.8.0' | Should -BeNullOrEmpty
        Get-DhcpScopeCache 'dhcp-02.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.4.0').Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        @(Get-DhcpCachedScopeId 'dhcp-01.demo.local') | Should -Be '10.0.1.0', '10.0.4.0'
        @(Get-DhcpCachedScopeId 'dhcp-01.demo.local' -Unsorted | Sort-Object) | Should -Be '10.0.1.0', '10.0.4.0'
        @(Get-DhcpCachedScopeId 'dhcp-02.demo.local').Count | Should -Be 0
        @(Get-DhcpCachedScopeId 'dhcp-02.demo.local' -Unsorted).Count | Should -Be 0
    }

    It 'Keeps the list of servers as it was read, for whichever page asks first; a server''s refresh leaves it, Actualiser clears it' {
        Get-DhcpServerListCache | Should -BeNullOrEmpty
        $list = Get-DhcpServerList
        Set-DhcpServerListCache $list
        Get-DhcpServerListCache | Should -Be $list
        @((Get-DhcpServerListCache).Servers).Count | Should -Be 4
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.demo.local')
        Clear-DhcpCache 'dhcp-01.demo.local'
        Get-DhcpServerListCache | Should -Be $list
        Clear-DhcpCache
        Get-DhcpServerListCache | Should -BeNullOrEmpty
    }

    It 'A scope''s new figures replace its row in its server''s read by a copy, and touch nothing else' {
        $read = New-TestServerRead 'dhcp-01.demo.local' @('10.0.1.0', '10.0.4.0')
        Set-DhcpServerCache $read
        $before = @((Get-DhcpServerCache 'dhcp-01.demo.local').Scopes)
        $figures = ConvertTo-DhcpScopeFigure (New-TestStatistic -InUse 180 -Free 20 -Reserved 3 -Percent 90)
        Set-DhcpScopeFigure 'DHCP-01.demo.local' '10.0.1.0' $figures
        $after = @((Get-DhcpServerCache 'dhcp-01.demo.local').Scopes)
        @($after.ScopeId) | Should -Be '10.0.1.0', '10.0.4.0'
        @($after[0].InUse, $after[0].Free, $after[0].Reserved, $after[0].Percent) | Should -Be @(180, 20, 3, 90)
        $after[0].Name | Should -BeExactly 'Scope 10.0.1.0'
        @($before[0].InUse, $before[0].Free, $before[0].Percent) | Should -Be @(50, 150, 25) -Because 'the rows drawn keep what they were drawn from'
        [object]::ReferenceEquals($after[1], $before[1]) | Should -BeTrue
    }

    It 'New figures for a server that isn''t kept, or whose read failed, keep nothing' {
        $figures = ConvertTo-DhcpScopeFigure (New-TestStatistic)
        Set-DhcpScopeFigure 'dhcp-01.demo.local' '10.0.1.0' $figures
        Get-DhcpServerCache 'dhcp-01.demo.local' | Should -BeNullOrEmpty
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-02.demo.local' 'accès refusé')
        Set-DhcpScopeFigure 'dhcp-02.demo.local' '10.0.1.0' $figures
        @((Get-DhcpServerCache 'dhcp-02.demo.local').Scopes).Count | Should -Be 0
    }

    It 'Keeps a scope''s exclusions by server and scope, apart from its read, and forgets one scope''s alone' {
        Get-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        $postes = Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.1.0'
        $postes.Server = 'DHCP-01.demo.local'
        Set-DhcpExclusionCache $postes
        Set-DhcpExclusionCache (Read-DhcpExclusion 'dhcp-03.demo.local' '10.0.1.0')
        Set-DhcpExclusionCache (Read-DhcpExclusion 'dhcp-01.demo.local' '10.0.4.0')
        Get-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.1.0' | Should -Be $postes
        Get-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.8.0' | Should -BeNullOrEmpty
        Get-DhcpExclusionCache 'dhcp-02.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        (Get-DhcpExclusionCache 'dhcp-03.demo.local' '10.0.1.0').Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)' -Because 'a failed read is kept too'
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        @(Get-DhcpCachedScopeId 'dhcp-01.demo.local').Count | Should -Be 0 -Because 'its leases weren''t read'
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.demo.local')
        Set-DhcpScopeCache (New-DhcpScopeRead 'dhcp-01.demo.local' '10.0.1.0')

        Clear-DhcpExclusionCache 'Dhcp-01.demo.local' '10.0.1.0'
        Get-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        Get-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.4.0' | Should -Not -BeNullOrEmpty
        Get-DhcpExclusionCache 'dhcp-03.demo.local' '10.0.1.0' | Should -Not -BeNullOrEmpty
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0' | Should -Not -BeNullOrEmpty
        Get-DhcpServerCache 'dhcp-01.demo.local' | Should -Not -BeNullOrEmpty
        Clear-DhcpExclusionCache 'dhcp-02.demo.local' '10.0.1.0'
        Get-DhcpCacheEntry 'dhcp-02.demo.local' | Should -BeNullOrEmpty -Because 'forgetting keeps nothing'

        Clear-DhcpCache 'dhcp-01.demo.local'
        Get-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.4.0' | Should -BeNullOrEmpty
        Get-DhcpExclusionCache 'dhcp-03.demo.local' '10.0.1.0' | Should -Not -BeNullOrEmpty
        Clear-DhcpCache
        Get-DhcpExclusionCache 'dhcp-03.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
    }

    It 'Clearing a server leaves the others; clearing none leaves nothing' {
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.demo.local')
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-02.demo.local')
        Set-DhcpScopeCache (New-DhcpScopeRead 'dhcp-01.demo.local' '10.0.1.0')
        Clear-DhcpCache 'DHCP-01.demo.local'
        Get-DhcpServerCache 'dhcp-01.demo.local' | Should -BeNullOrEmpty
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0' | Should -BeNullOrEmpty
        Get-DhcpServerCache 'dhcp-02.demo.local' | Should -Not -BeNullOrEmpty
        Clear-DhcpCache
        Get-DhcpServerCache 'dhcp-02.demo.local' | Should -BeNullOrEmpty
    }
}

Describe 'Why a server can''t be read' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It 'Access denied, as the real cmdlets say it' {
        $failure = Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local -ErrorAction Stop }
        $failure.Exception | Should -BeOfType ([Microsoft.Management.Infrastructure.CimException])
        Get-ErrorKind $failure | Should -Contain 'AccessDenied'
        Get-DhcpFailureReason $failure | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
    }

    It 'A server that doesn''t answer: WIN32 1722, as the real cmdlets say it (RPC, never WinRM)' {
        $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
        $failure = Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local -ErrorAction Stop }
        $failure.FullyQualifiedErrorId | Should -BeExactly 'WIN32 1722,Get-DhcpServerv4Scope'
        Get-ErrorKind $failure | Should -Contain 'RpcUnavailable'
        Get-DhcpFailureReason $failure | Should -BeExactly 'le serveur ne répond pas'
    }

    It 'A server whose DHCP Server service is stopped: WIN32 1753' {
        $env:REPERE_FAKEAD_DHCP_STOPPED = 'dhcp-01'
        $failure = Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local -ErrorAction Stop }
        $failure.FullyQualifiedErrorId | Should -BeExactly 'WIN32 1753,Get-DhcpServerv4Scope'
        Get-DhcpFailureReason $failure | Should -BeExactly 'le service Serveur DHCP n''est pas démarré'
        # Not « nothing there »: that server has nothing to say, and the page must say so.
        Test-DhcpNotFound $failure | Should -BeFalse
        Test-DhcpNotFound $failure -For Failover | Should -BeFalse
    }

    It 'Through the compatibility session only the error''s id is left: its code still says what it was: <Id>' -ForEach @(
        @{ Id = 'WIN32 5,Get-DhcpServerv4Scope'; Expected = 'accès refusé (Utilisateurs DHCP)' }
        @{ Id = 'WIN32 1722,Get-DhcpServerv4Scope'; Expected = 'le serveur ne répond pas' }
        @{ Id = 'WIN32 1753,Get-DhcpServerv4Scope'; Expected = 'le service Serveur DHCP n''est pas démarré' }
    ) {
        $record = [System.Management.Automation.ErrorRecord]::new([System.Management.Automation.RemoteException]::new('x'), $Id, [System.Management.Automation.ErrorCategory]::NotSpecified, $null)
        Get-DhcpFailureReason $record | Should -BeExactly $Expected
    }

    It 'The module not found' {
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        $failure = Get-Failure { Get-DhcpServerInDC -ErrorAction Stop }
        $failure.Exception | Should -BeOfType ([System.Management.Automation.CommandNotFoundException])
        Get-DhcpFailureReason $failure | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
    }

    It 'A server that doesn''t answer (RPC), a stale DNS record (the wrong principal), the time limit' {
        $rpc = [System.Runtime.InteropServices.COMException]::new('The RPC server is unavailable.', 0x800706BA)
        Get-DhcpFailureReason $rpc | Should -BeExactly 'le serveur ne répond pas'
        $principal = [System.InvalidOperationException]::new('The WinRM client cannot process the request. errorcode 0x80090322')
        Get-DhcpFailureReason $principal | Should -BeExactly 'un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée'
        Get-DhcpTimeoutReason 60 | Should -BeExactly 'pas de réponse en 60 secondes'
    }

    It 'Any other error: its first sentence, in French when it has a translation, without its period' {
        Get-DhcpFailureReason ([System.InvalidOperationException]::new('Le service DHCP est arrêté. Voir le journal.')) | Should -BeExactly 'Le service DHCP est arrêté'
        Get-DhcpFailureReason ([System.InvalidOperationException]::new('The network path was not found.')) | Should -BeExactly 'Chemin réseau introuvable'
        $stopped = Get-Failure { Write-Error 'Échec complet' -ErrorAction Stop }
        Get-DhcpFailureReason $stopped | Should -BeExactly 'Échec complet'
    }

    It 'A call that only found nothing isn''t a failure: the others are' {
        # A server without failover answers nothing (Windows Server 2022), it doesn't throw; an address with no lease throws DHCP 20016.
        @(Get-DhcpServerv4Failover -ComputerName dhcp-nord.nord.demo.local -ErrorAction Stop).Count | Should -Be 0
        $none = Get-Failure { Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.250 -ErrorAction Stop }
        $none.FullyQualifiedErrorId | Should -BeExactly 'DHCP 20016,Get-DhcpServerv4Lease'
        Test-DhcpNotFound $none | Should -BeTrue
        Test-DhcpNotFound (Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local -ErrorAction Stop }) | Should -BeFalse
        $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
        Test-DhcpNotFound (Get-Failure { Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.250 -ErrorAction Stop }) | Should -BeFalse
        Test-DhcpNotFound ([System.Management.Automation.PipelineStoppedException]::new()) | Should -BeFalse
        Test-DhcpNotFound ([System.Management.Automation.CommandNotFoundException]::new('not found')) | Should -BeFalse
    }

    It 'Only what the call itself says is « nothing there » is nothing found: <Case>' -ForEach @(
        @{ Case = 'ERROR_NOT_FOUND, for an address'; Failure = [System.ComponentModel.Win32Exception]::new(1168); For = 'Lease'; Expected = $true }
        @{ Case = 'ERROR_NOT_FOUND, for the failover'; Failure = [System.ComponentModel.Win32Exception]::new(1168); For = 'Failover'; Expected = $true }
        @{ Case = 'an address with no lease: DHCP 20016'; Failure = [System.ComponentModel.Win32Exception]::new(20016); For = 'Lease'; Expected = $true }
        @{ Case = 'an address with no lease: DHCP 20013'; Failure = [System.ComponentModel.Win32Exception]::new(20013); For = 'Lease'; Expected = $true }
        @{ Case = 'a missing scope (20005) is not an address with no lease'; Failure = [System.ComponentModel.Win32Exception]::new(20005); For = 'Lease'; Expected = $false }
        @{ Case = 'the lease''s codes aren''t the failover''s'; Failure = [System.ComponentModel.Win32Exception]::new(20016); For = 'Failover'; Expected = $false }
        @{ Case = 'the failover''s codes aren''t the lease''s'; Failure = [System.ComponentModel.Win32Exception]::new(20114); For = 'Lease'; Expected = $false }
        @{ Case = 'no failover relationship: 20114'; Failure = [System.ComponentModel.Win32Exception]::new(20114); For = 'Failover'; Expected = $true }
        @{ Case = 'ERROR_NOT_FOUND, for the exclusions'; Failure = [System.ComponentModel.Win32Exception]::new(1168); For = 'Exclusion'; Expected = $true }
        @{ Case = 'the end of the list (259), for the exclusions'; Failure = [System.ComponentModel.Win32Exception]::new(259); For = 'Exclusion'; Expected = $true }
        @{ Case = 'a database that fails (20013) is not a scope without exclusions'; Failure = [System.ComponentModel.Win32Exception]::new(20013); For = 'Exclusion'; Expected = $false }
        @{ Case = 'the lease''s 20016 isn''t the exclusions'''; Failure = [System.ComponentModel.Win32Exception]::new(20016); For = 'Exclusion'; Expected = $false }
        @{ Case = 'the range 20000 to 20999 isn''t one'; Failure = [System.ComponentModel.Win32Exception]::new(20999); For = 'Lease'; Expected = $false }
        @{ Case = 'inside another error'; Failure = [System.InvalidOperationException]::new('x', [System.ComponentModel.Win32Exception]::new(1168)); For = 'Lease'; Expected = $true }
        @{ Case = 'an error with no code: a connection lost'; Failure = [System.InvalidOperationException]::new('The connection was lost.'); For = 'Lease'; Expected = $false }
        @{ Case = 'a code that isn''t one of them'; Failure = [System.ComponentModel.Win32Exception]::new(87); For = 'Lease'; Expected = $false }
        @{ Case = 'the DHCP Server service stopped (1753)'; Failure = [System.ComponentModel.Win32Exception]::new(1753); For = 'Failover'; Expected = $false }
        @{ Case = 'access denied around it: denied'; Failure = [System.UnauthorizedAccessException]::new('x', [System.ComponentModel.Win32Exception]::new(1168)); For = 'Lease'; Expected = $false }
    ) {
        Test-DhcpNotFound $Failure -For $For | Should -Be $Expected
        # With no -For, it's an address.
        if ($For -eq 'Lease') { Test-DhcpNotFound $Failure | Should -Be $Expected }
    }

    It 'The codes of an error: a Win32 code where it is one, each once' {
        $none = Get-Failure { Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.250 -ErrorAction Stop }
        @(Get-DhcpErrorCode $none) | Should -Contain 20016
        @(Get-DhcpErrorCode $none | Where-Object { $_ -eq 20016 }).Count | Should -Be 1
        @(Get-DhcpErrorCode ([System.ComponentModel.Win32Exception]::new(1168))) | Should -Contain 1168
        @(Get-DhcpErrorCode ([System.ComponentModel.Win32Exception]::new(20013))) | Should -Contain 20013
        @(Get-DhcpErrorCode $null).Count | Should -Be 0
    }

    It 'A CIM error whose code is a decimal, with no hex id, is read: the DHCP server''s own code' {
        # As New-FakeCimError makes one, but with error_Code 20013 as it is and without the MessageId that says it in hex.
        $data = CimCmdlets\New-CimInstance -ClassName MSFT_WmiError -Namespace root/cimv2 -ClientOnly -Property @{ error_Code = [uint32]20013; Message = 'x'; CIMStatusCode = [uint32]1 }
        $failure = [Microsoft.Management.Infrastructure.CimException]::new($data)
        @(Get-DhcpErrorCode $failure) | Should -Contain 20013
        Test-DhcpNotFound $failure | Should -BeTrue
    }

    It 'The code in an error record''s id: <Id>' -ForEach @(
        @{ Id = 'DHCP 20013,Get-DhcpServerv4Lease'; Code = 20013; Expected = $true }
        @{ Id = 'DHCP 20016,Get-DhcpServerv4Lease'; Code = 20016; Expected = $true }
        @{ Id = 'Windows System Error 1168,Get-DhcpServerv4Lease'; Code = 1168; Expected = $true }
        @{ Id = 'WIN32 1168,Get-DhcpServerv4Lease'; Code = 1168; Expected = $true }
        @{ Id = 'WIN32 5,Get-DhcpServerv4Scope'; Code = 5; Expected = $false }
    ) {
        $record = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('x'), $Id, [System.Management.Automation.ErrorCategory]::NotSpecified, $null)
        @(Get-DhcpErrorCode $record) | Should -Contain $Code
        Test-DhcpNotFound $record | Should -Be $Expected
    }

    It 'The codes inside an AggregateException or a remoting error are read too' {
        $aggregate = [System.AggregateException]::new('x', [System.InvalidOperationException]::new('y'), [System.ComponentModel.Win32Exception]::new(1168))
        @(Get-DhcpErrorCode $aggregate) | Should -Contain 1168
        Test-DhcpNotFound $aggregate | Should -BeTrue
        $remote = [System.Management.Automation.RemoteException]::new('x', [System.Management.Automation.PSObject]::AsPSObject([System.ComponentModel.Win32Exception]::new(1168)))
        @(Get-DhcpErrorCode $remote) | Should -Contain 1168
    }

    It 'An error Repère has no code for is a failure, said as one: the card doesn''t say « no lease », the page doesn''t say « no failover »' {
        Mock Get-DhcpServerv4Lease { throw [System.InvalidOperationException]::new('The connection was lost.') }
        $find = Find-DhcpLease 'dhcp-01.demo.local' '10.0.1.250'
        $find.Problem | Should -BeExactly 'The connection was lost' -Because 'the first sentence of the error, as Get-DhcpFailureReason gives it'
        $find.Lease | Should -BeNullOrEmpty
        Mock Get-DhcpServerv4Failover { throw [System.InvalidOperationException]::new('The connection was lost.') }
        (Read-DhcpServer 'dhcp-nord.nord.demo.local').Problem | Should -BeExactly 'The connection was lost'
    }

    It 'The module the page checks before it reads: with the fake AD, the fake module, unless it''s said to be missing' {
        # Without the fake AD, whether the module is installed: asked of a scan that says it is not.
        Mock Test-DhcpModuleFile { $false }
        Mock Get-Module { } -ParameterFilter { $ListAvailable -and $SkipEditionCheck } -Verifiable
        Get-DhcpModuleProblem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
        $script:fakeADModule = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'
        Get-DhcpModuleProblem | Should -BeExactly ''
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        Get-DhcpModuleProblem | Should -BeExactly '' -Because 'the fake AD isn''t in use'
        $script:useFakeAD = $true
        Get-DhcpModuleProblem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
        $script:useFakeAD = $false
        $env:REPERE_FAKEAD_DHCP_NOMODULE = $null
        $script:fakeADModule = Join-Path $TestDrive 'FakeAD\FakeAD.psm1'
        Get-DhcpModuleProblem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
    }

    It 'A module not found is looked for again after a minute, not at each call; one found is kept for good' {
        # Without the fake AD, the real scan of the module folders: counted, and answered as asked.
        Mock Test-DhcpModuleFile { $false }
        $script:Scans = 0
        $script:Installed = $false
        Mock Get-Module { $script:Scans++; if ($script:Installed) { [pscustomobject]@{ Name = 'DhcpServer' } } } -ParameterFilter { $ListAvailable }
        $text = 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
        $start = [datetime]'2026-12-10 12:00:00'
        Get-DhcpModuleProblem $start | Should -BeExactly $text
        $script:Scans | Should -Be 1
        Get-DhcpModuleProblem $start.AddSeconds(1) | Should -BeExactly $text
        Get-DhcpModuleProblem $start.AddSeconds(59) | Should -BeExactly $text
        $script:Scans | Should -Be 1 -Because 'the answer is kept for a minute'
        $script:Installed = $true
        Get-DhcpModuleProblem $start.AddSeconds(59) | Should -BeExactly $text
        Get-DhcpModuleProblem $start.AddSeconds(60) | Should -BeExactly ''
        $script:Scans | Should -Be 2
        $script:Installed = $false
        Get-DhcpModuleProblem $start.AddHours(5) | Should -BeExactly ''
        $script:Scans | Should -Be 2
    }

    It 'The module''s file is looked for first: PowerShell''s own search is made only when it isn''t in the module folders' {
        $script:Scans = 0
        Mock Get-Module { $script:Scans++ } -ParameterFilter { $ListAvailable }
        $folder = Join-Path $TestDrive 'modules-first'
        $null = New-Item (Join-Path $folder 'DhcpServer\DhcpServer.psd1') -ItemType File -Force
        $saved = $env:PSModulePath
        try {
            $env:PSModulePath = "$(Join-Path $TestDrive 'none');$folder"
            Get-DhcpModuleProblem | Should -BeExactly ''
            $script:Scans | Should -Be 0
            $script:DhcpModuleFound | Should -BeTrue -Because 'the answer is kept, as one the search gave'
            $script:DhcpModuleFound = $false
            $script:DhcpModuleCheckedAt = [datetime]::MinValue
            $env:PSModulePath = Join-Path $TestDrive 'none'
            Get-DhcpModuleProblem | Should -Not -BeNullOrEmpty
            $script:Scans | Should -Be 1
        }
        finally { $env:PSModulePath = $saved }
    }

    It 'Test-DhcpModuleFile: <Case>' -ForEach @(
        @{ Case = 'in a folder of its name'; Files = 'a\DhcpServer\DhcpServer.psd1'; Path = '{0}\none;{0}\a'; Found = $true }
        @{ Case = 'in one of its versions, beside other folders'; Files = 'b\DhcpServer\en-US\x.txt', 'b\DhcpServer\2.0.0.0\DhcpServer.psd1'; Path = '{0}\b'; Found = $true }
        @{ Case = 'not one in a folder that is no version, which PowerShell doesn''t look in'; Files = 'c\DhcpServer\old\DhcpServer.psd1'; Path = '{0}\c'; Found = $false }
        @{ Case = 'not a folder of that name without it, nor another module'; Files = 'd\DhcpServer\1.0.0\readme.txt', 'd\DhcpClient\DhcpClient.psd1'; Path = '{0}\d'; Found = $false }
        @{ Case = 'past what is no folder: empty, relative, on no drive, impossible, a file'; Files = 'e\DhcpServer\DhcpServer.psd1', 'file'; Path = ';;  ;modules;Q:\none;{0}\|<>?*;{0}\file;{0}\e'; Found = $true }
        @{ Case = 'no path at all'; Files = @(); Path = ''; Found = $false }
    ) {
        $root = Join-Path $TestDrive 'module-file'
        foreach ($file in $Files) { $null = New-Item (Join-Path $root $file) -ItemType File -Force }
        Test-DhcpModuleFile ($Path -f $root) | Should -Be $Found
    }

    It 'Test-DhcpModuleFile: a folder that can''t be read doesn''t hold it, and the next ones are still looked in' {
        $root = Join-Path $TestDrive 'module-denied'
        $denied = Join-Path $root 'denied\DhcpServer'
        $null = New-Item (Join-Path $denied '1.0.0.0\DhcpServer.psd1') -ItemType File -Force
        $null = New-Item (Join-Path $root 'next\DhcpServer\DhcpServer.psd1') -ItemType File -Force
        $me = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new($me, 'ListDirectory', 'Deny')
        $acl = Get-Acl -LiteralPath $denied
        $acl.AddAccessRule($rule)
        Set-Acl -LiteralPath $denied -AclObject $acl
        try {
            { [System.IO.Directory]::GetDirectories($denied) } | Should -Throw -Because 'the folder is one that can''t be read'
            Test-DhcpModuleFile (Join-Path $root 'denied') | Should -BeFalse
            Test-DhcpModuleFile "$(Join-Path $root 'denied');$(Join-Path $root 'next')" | Should -BeTrue
        }
        finally {
            $null = $acl.RemoveAccessRule($rule)
            Set-Acl -LiteralPath $denied -AclObject $acl
        }
    }

    It 'Reset-DhcpModuleCheck makes the next call look again at once, within the minute' {
        Mock Test-DhcpModuleFile { $false }
        $script:Scans = 0
        $script:Installed = $false
        Mock Get-Module { $script:Scans++; if ($script:Installed) { [pscustomobject]@{ Name = 'DhcpServer' } } } -ParameterFilter { $ListAvailable }
        $text = 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
        $start = [datetime]'2026-12-10 12:00:00'
        Get-DhcpModuleProblem $start | Should -BeExactly $text
        $script:Installed = $true
        Get-DhcpModuleProblem $start.AddSeconds(5) | Should -BeExactly $text -Because 'kept for a minute'
        Reset-DhcpModuleCheck
        Get-DhcpModuleProblem $start.AddSeconds(6) | Should -BeExactly ''
        $script:Scans | Should -Be 2
    }

    It 'The fake AD''s module is never looked for with a scan' {
        $script:Scans = 0
        Mock Get-Module { $script:Scans++ } -ParameterFilter { $ListAvailable }
        $script:fakeADModule = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'
        Get-DhcpModuleProblem | Should -BeExactly ''
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        $script:useFakeAD = $true
        Get-DhcpModuleProblem | Should -Not -BeNullOrEmpty
        $script:useFakeAD = $false
        $script:Scans | Should -Be 0
    }
}

Describe 'The fake DhcpServer module' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It 'Has the real cmdlets'' names and parameters' {
        $commands = Get-Command -Module FakeDhcp
        @($commands.Name | Sort-Object) | Should -Be 'Get-DhcpServerInDC', 'Get-DhcpServerv4ExclusionRange', 'Get-DhcpServerv4Failover', 'Get-DhcpServerv4Lease', 'Get-DhcpServerv4OptionValue', 'Get-DhcpServerv4Reservation', 'Get-DhcpServerv4Scope', 'Get-DhcpServerv4ScopeStatistics'
        $lease = (Get-Command Get-DhcpServerv4Lease).Parameters
        $lease.Keys | Should -Contain 'ComputerName'
        $lease.Keys | Should -Contain 'ScopeId'
        $lease.Keys | Should -Contain 'AllLeases'
        $lease.Keys | Should -Contain 'IPAddress'
        $lease.ScopeId.ParameterType | Should -Be ([System.Net.IPAddress[]])
        (Get-Command Get-DhcpServerv4Reservation).Parameters.Keys | Should -Contain 'ScopeId'
        (Get-Command Get-DhcpServerv4ScopeStatistics).Parameters.Keys | Should -Contain 'ComputerName'
        $exclusion = (Get-Command Get-DhcpServerv4ExclusionRange).Parameters
        $exclusion.Keys | Should -Contain 'ComputerName'
        $exclusion.ScopeId.ParameterType | Should -Be ([System.Net.IPAddress[]])
    }

    It 'REPERE_FAKEAD_DHCP_LEASES gives dhcp-nord a large scope with that many leases, and its statistics, without building them' {
        @(Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local).Name | Should -Not -Contain 'Grand site' -Because 'not set'
        $env:REPERE_FAKEAD_DHCP_LEASES = '1000'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local).Name | Should -Contain 'Grand site'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local).Name | Should -Not -Contain 'Grand site'
        $leases = @(Get-DhcpServerv4Lease -ComputerName dhcp-nord.nord.demo.local -ScopeId 172.21.0.0 -AllLeases)
        $leases.Count | Should -Be 1000
        @($leases.IPAddress | ForEach-Object { "$_" } | Sort-Object -Unique).Count | Should -Be 1000
        $leases[0].IPAddress | Should -BeOfType ([System.Net.IPAddress])
        "$($leases[0].IPAddress) $($leases[0].HostName)" | Should -Be '172.21.0.1 POSTE-00001'
        $stat = Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-nord.nord.demo.local -ScopeId 172.21.0.0
        $stat.AddressesInUse | Should -Be @($leases | Where-Object { $_.AddressState -in 'Active', 'Declined', 'Expired' }).Count
        $stat.AddressesFree | Should -Be (65534 - 1000)
        (Get-DhcpServerv4Lease -ComputerName dhcp-nord.nord.demo.local -IPAddress 172.21.3.232).HostName | Should -Be 'POSTE-01000' -Because 'the 1,000th address from 172.21.0.1'
        $env:REPERE_FAKEAD_DHCP_LEASES = '999999'
        (Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-nord.nord.demo.local -ScopeId 172.21.0.0).AddressesFree | Should -Be 0 -Because 'no more leases than the range'
        $env:REPERE_FAKEAD_DHCP_LEASES = 'beaucoup'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local).Name | Should -Not -Contain 'Grand site'
    }
    It 'Lists the servers authorized in AD, with the real property names and types' {
        $servers = @(Get-DhcpServerInDC)
        @($servers.DnsName) | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
        $servers[0].IPAddress | Should -BeOfType ([System.Net.IPAddress])
    }

    It 'A scope: its properties, with their types' {
        $scope = @(Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local) | Where-Object Name -EQ 'Wi-Fi invités'
        foreach ($property in 'ScopeId', 'SubnetMask', 'StartRange', 'EndRange') { $scope.$property | Should -BeOfType ([System.Net.IPAddress]) -Because $property }
        $scope.LeaseDuration | Should -BeOfType ([timespan])
        $scope.State | Should -BeExactly 'Active'
        $scope.SubnetMask.ToString() | Should -BeExactly '255.255.252.0'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local -ScopeId 10.0.8.0).Name | Should -BeExactly 'Imprimantes'
    }

    It 'The scopes of each server: the pair''s are the same, Nord''s are its own' {
        @(Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local).Name | Should -Be 'Postes', 'Wi-Fi invités', 'Imprimantes', 'Téléphonie IP'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-02.demo.local).Name | Should -Be 'Postes', 'Wi-Fi invités', 'Imprimantes', 'Téléphonie IP'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local).Name | Should -Be 'Nord – Postes', 'Nord – Wi-Fi'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local | Where-Object State -EQ 'Inactive').Name | Should -BeExactly 'Nord – Wi-Fi'
        (Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local -ScopeId 10.0.1.0 -ErrorAction Stop }).Exception | Should -BeOfType ([Microsoft.Management.Infrastructure.CimException])
    }

    It 'A server is found by its name, its short name or its address' {
        @(Get-DhcpServerv4Scope -ComputerName DHCP-01).Count | Should -Be 4
        @(Get-DhcpServerv4Scope -ComputerName 10.0.0.22).Count | Should -Be 4
        Get-ErrorKind (Get-Failure { Get-DhcpServerv4Scope -ComputerName inconnu.demo.local -ErrorAction Stop }) | Should -Contain 'RpcUnavailable'
    }

    It 'The statistics are the leases'' own: in use, free, reserved, and the percentage' {
        foreach ($scope in Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local) {
            $statistics = @(Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-01.demo.local -ScopeId $scope.ScopeId)
            $statistics.Count | Should -Be 1
            $leases = @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId $scope.ScopeId -AllLeases)
            $size = (ConvertTo-TestNumber $scope.EndRange) - (ConvertTo-TestNumber $scope.StartRange) + 1
            foreach ($range in Get-DhcpServerv4ExclusionRange -ComputerName dhcp-01.demo.local -ScopeId $scope.ScopeId) { $size -= (ConvertTo-TestNumber $range.EndRange) - (ConvertTo-TestNumber $range.StartRange) + 1 }
            $reservations = @(Get-DhcpServerv4Reservation -ComputerName dhcp-01.demo.local -ScopeId $scope.ScopeId).Count
            # As the real server counts: every reservation (used or not) and every Active, Declined and Expired lease are in use,
            # an offer is pending, and the percentage is in use of in use plus free.
            $counted = @($leases | Where-Object { $_.AddressState -in 'Active', 'Declined', 'Expired' }).Count + $reservations
            $statistics[0].AddressesInUse | Should -Be $counted -Because $scope.Name
            $statistics[0].AddressesFree | Should -Be ($size - $counted) -Because $scope.Name
            $statistics[0].ReservedAddress | Should -Be $reservations -Because $scope.Name
            $statistics[0].PendingOffers | Should -Be @($leases | Where-Object AddressState -EQ 'Offered').Count -Because $scope.Name
            $statistics[0].PercentageInUse | Should -BeOfType ([single])
            [Math]::Round($statistics[0].PercentageInUse, 2) | Should -Be ([Math]::Round(100.0 * $counted / $size, 2)) -Because $scope.Name
            # Not the module's aliases: the CIM object's own names, which Dhcp.ps1 reads second.
            $statistics[0].PSObject.Properties['InUse'] | Should -BeNullOrEmpty
        }
        $all = @(Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-01.demo.local)
        $all.Count | Should -Be 4
        ($all | Where-Object { $_.ScopeId.ToString() -eq '10.0.4.0' }).PercentageInUse | Should -BeGreaterThan 90
    }

    It 'Wi-Fi invités: about 980 leases, nearly full, the same each time' {
        $first = @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.4.0 -AllLeases)
        $second = @(Get-DhcpServerv4Lease -ComputerName dhcp-02.demo.local -ScopeId 10.0.4.0 -AllLeases)
        $first.Count | Should -Be 980
        @($first | Where-Object AddressState -EQ 'Expired').Count | Should -BeGreaterThan 20
        @($first.IPAddress | ForEach-Object ToString | Select-Object -Unique).Count | Should -Be 980
        @($first.ClientId | Select-Object -Unique).Count | Should -Be 980
        ($first | ForEach-Object { "$($_.IPAddress) $($_.ClientId) $($_.HostName) $($_.AddressState)" }) | Should -Be ($second | ForEach-Object { "$($_.IPAddress) $($_.ClientId) $($_.HostName) $($_.AddressState)" })
        @($first | Where-Object { -not $_.HostName }).Count | Should -BeGreaterThan 100
    }

    It 'Without -AllLeases, the expired leases and the unused reservations are left out' {
        @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0 | Where-Object AddressState -EQ 'Expired').Count | Should -Be 0
        @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0 -AllLeases | Where-Object AddressState -EQ 'Expired').Count | Should -Be 1
        @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.8.0 -AllLeases | Where-Object AddressState -EQ 'InactiveReservation').Count | Should -Be 1
        @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.8.0 | Where-Object AddressState -EQ 'InactiveReservation').Count | Should -Be 0
    }

    It 'Postes: the cases the grid and AD have to handle' {
        $leases = @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0 -AllLeases)
        $leases[0].IPAddress | Should -BeOfType ([System.Net.IPAddress])
        $leases[0].ClientId | Should -Match '^[0-9a-f]{2}(-[0-9a-f]{2}){5}$'
        $leases[0].LeaseExpiryTime | Should -BeOfType ([datetime])
        @($leases | Where-Object { -not $_.HostName }).Count | Should -BeGreaterOrEqual 1 -Because 'a lease with no name'
        @($leases | Where-Object AddressState -EQ 'Expired').Count | Should -Be 1
        ($leases | Where-Object HostName -EQ 'ord-08.demo.local').AddressState | Should -BeExactly 'ActiveReservation'
        ($leases | Where-Object HostName -EQ 'ord-08.demo.local').LeaseExpiryTime | Should -BeNullOrEmpty
        @($leases | Where-Object HostName -EQ 'LAPTOP-3F9K2').Count | Should -Be 1 -Because 'a name AD doesn''t have'
        @($leases | Where-Object HostName -EQ 'ORD-04').Count | Should -Be 1 -Because 'a name without its domain'
        @($leases | Where-Object AddressState -In 'Declined', 'Offered').Count | Should -Be 2
        @(Get-DhcpServerv4Reservation -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0).Name | Should -BeExactly 'ord-08.demo.local'
    }

    It 'The leases are at the addresses the fake DNS gives the fake AD''s computers, but the one of a stale DNS record' {
        $leases = @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0 -AllLeases) + @(Get-DhcpServerv4Lease -ComputerName dhcp-nord.nord.demo.local -ScopeId 10.0.2.0 -AllLeases)
        $byAddress = @{}
        foreach ($lease in $leases) { $byAddress[$lease.IPAddress.ToString()] = $lease }
        $withLease = 'ord-01', 'ord-02', 'ord-04', 'ord-05', 'ord-06', 'ord-07', 'ord-08', 'ord-09', 'ord-10', 'ord-11'
        foreach ($name in $withLease) {
            $address = (Resolve-DnsName "$name.demo.local" -Type A | Where-Object Type -EQ 'A').IPAddress
            $byAddress.ContainsKey($address) | Should -BeTrue -Because "$name has a lease at $address"
            ($byAddress[$address].HostName -split '\.')[0] | Should -Be $name
        }
        foreach ($name in 'ord-01.nord.demo.local', 'nrd-01.nord.demo.local', 'nrd-02.nord.demo.local') {
            $address = (Resolve-DnsName $name -Type A | Where-Object Type -EQ 'A').IPAddress
            $byAddress.ContainsKey($address) | Should -BeTrue -Because $name
            $byAddress[$address].HostName | Should -BeExactly $name
        }
        # ORD-12's address in the DNS is a tablet's, ORD-03 has no address and DC1 isn't a DHCP client.
        $stale = (Resolve-DnsName 'ord-12.demo.local' -Type A).IPAddress
        $byAddress[$stale].HostName | Should -BeExactly 'tablette-reunion.demo.local'
        { Resolve-DnsName 'ord-03.demo.local' } | Should -Throw
        $byAddress.ContainsKey((Resolve-DnsName 'dc1.demo.local' -Type A).IPAddress) | Should -BeFalse
    }

    It 'Imprimantes: mostly reservations, one that nobody uses, with no lease' {
        $reservations = @(Get-DhcpServerv4Reservation -ComputerName dhcp-01.demo.local -ScopeId 10.0.8.0)
        $reservations.Count | Should -Be 10
        $reservations[0].IPAddress | Should -BeOfType ([System.Net.IPAddress])
        $reservations[0].Type | Should -BeExactly 'Dhcp'
        $leases = @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.8.0 -AllLeases)
        @($leases | Where-Object AddressState -EQ 'ActiveReservation').Count | Should -Be 9
        @($leases | Where-Object AddressState -EQ 'Active').Count | Should -BeLessThan 3
    }

    It 'The lease of one address, or an error when it has none, which only says there is none' {
        (Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.11).HostName | Should -BeExactly 'ord-01.demo.local'
        $failure = Get-Failure { Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.250 -ErrorAction Stop }
        Test-DhcpNotFound $failure | Should -BeTrue
    }

    It 'The exclusions: Postes has one range, where nothing is leased or reserved, and no other scope has any' {
        $all = @(Get-DhcpServerv4ExclusionRange -ComputerName dhcp-01.demo.local)
        $all.Count | Should -Be 1
        foreach ($property in 'ScopeId', 'StartRange', 'EndRange') { $all[0].$property | Should -BeOfType ([System.Net.IPAddress]) -Because $property }
        "$($all[0].ScopeId) $($all[0].StartRange) $($all[0].EndRange)" | Should -BeExactly '10.0.1.0 10.0.1.100 10.0.1.109'
        @(Get-DhcpServerv4ExclusionRange -ComputerName dhcp-02.demo.local -ScopeId 10.0.1.0).Count | Should -Be 1
        @(Get-DhcpServerv4ExclusionRange -ComputerName dhcp-01.demo.local -ScopeId 10.0.4.0 -ErrorAction Stop).Count | Should -Be 0
        @(Get-DhcpServerv4ExclusionRange -ComputerName dhcp-nord.nord.demo.local -ErrorAction Stop).Count | Should -Be 0
        $taken = @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0 -AllLeases) + @(Get-DhcpServerv4Reservation -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0)
        @($taken | Where-Object { (ConvertTo-TestNumber $_.IPAddress) -ge 167772516 -and (ConvertTo-TestNumber $_.IPAddress) -le 167772525 }).Count | Should -Be 0
        $statistics = Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0
        @($statistics.AddressesInUse, $statistics.AddressesFree) | Should -Be @(16, 174)
    }

    It 'The exclusions of a refused server are refused like any call' {
        Get-ErrorKind (Get-Failure { Get-DhcpServerv4ExclusionRange -ComputerName dhcp-03.demo.local -ScopeId 10.0.1.0 -ErrorAction Stop }) | Should -Contain 'AccessDenied'
    }

    It 'The failover: both partners of the pair, none for Nord, each with the other as its partner' {
        $one = Get-DhcpServerv4Failover -ComputerName dhcp-01.demo.local
        $two = Get-DhcpServerv4Failover -ComputerName dhcp-02.demo.local
        $one.PartnerServer | Should -BeExactly 'dhcp-02.demo.local'
        $two.PartnerServer | Should -BeExactly 'dhcp-01.demo.local'
        $one.Mode | Should -BeExactly 'LoadBalance'
        $one.State | Should -BeExactly 'Normal'
        @($one.ScopeId).Count | Should -Be 4
        $one.ScopeId[0] | Should -BeOfType ([System.Net.IPAddress])
        # A server with none answers nothing, as a Windows Server 2022's does; it doesn't throw.
        @(Get-DhcpServerv4Failover -ComputerName dhcp-nord.nord.demo.local -ErrorAction Stop).Count | Should -Be 0
    }

    It 'REPERE_FAKEAD_DHCP_FAILOVER: the state both partners give, instead of Normal' {
        $env:REPERE_FAKEAD_DHCP_FAILOVER = 'PartnerDown'
        foreach ($server in 'dhcp-01.demo.local', 'dhcp-02.demo.local') { (Get-DhcpServerv4Failover -ComputerName $server).State | Should -BeExactly 'PartnerDown' }
        @(Get-DhcpServerv4Failover -ComputerName dhcp-nord.nord.demo.local -ErrorAction Stop).Count | Should -Be 0
    }

    It 'The errors are the real module''s: the id says the code, the CIM error has it, and a missing scope or address is its own' {
        $scope = Get-Failure { Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-01.demo.local -ScopeId 10.9.9.0 -ErrorAction Stop }
        $scope.FullyQualifiedErrorId | Should -BeExactly 'DHCP 20005,Get-DhcpServerv4ScopeStatistics'
        $scope.Exception | Should -BeOfType ([Microsoft.Management.Infrastructure.CimException])
        $lease = Get-Failure { Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.250 -ErrorAction Stop }
        $lease.FullyQualifiedErrorId | Should -BeExactly 'DHCP 20016,Get-DhcpServerv4Lease'
        $lease.CategoryInfo.Category | Should -BeExactly 'InvalidType'
        @(Get-DhcpErrorCode $lease) | Should -Contain 20016
        $denied = Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local -ErrorAction Stop }
        $denied.FullyQualifiedErrorId | Should -BeExactly 'WIN32 5,Get-DhcpServerv4Scope'
        $denied.CategoryInfo.Category | Should -BeExactly 'PermissionDenied'
        @(Get-DhcpErrorCode $denied) | Should -Contain 5
        # A scope the server hasn't isn't « no lease ».
        Test-DhcpNotFound $scope | Should -BeFalse
    }

    It 'A declined address has the host name the real server gives it: BAD_ADDRESS' {
        $declined = @(Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0 -AllLeases | Where-Object AddressState -EQ 'Declined')
        $declined.Count | Should -Be 1
        $declined[0].HostName | Should -BeExactly 'BAD_ADDRESS'
    }

    It 'dhcp-03 refuses by default, whatever is asked' -ForEach @(
        @{ Script = { Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local -ErrorAction Stop } }
        @{ Script = { Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-03.demo.local -ErrorAction Stop } }
        @{ Script = { Get-DhcpServerv4Failover -ComputerName dhcp-03.demo.local -ErrorAction Stop } }
        @{ Script = { Get-DhcpServerv4Lease -ComputerName dhcp-03.demo.local -ScopeId 10.0.1.0 -AllLeases -ErrorAction Stop } }
    ) {
        Get-ErrorKind (Get-Failure $Script) | Should -Contain 'AccessDenied'
    }

    It 'REPERE_FAKEAD_DHCP_DENIED: the servers it lists are refused, and dhcp-03 no more, or none at all' {
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-01, dhcp-nord.nord.demo.local'
        Get-ErrorKind (Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local -ErrorAction Stop }) | Should -Contain 'AccessDenied'
        Get-ErrorKind (Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local -ErrorAction Stop }) | Should -Contain 'AccessDenied'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local).Count | Should -Be 0
        @(Get-DhcpServerv4Scope -ComputerName dhcp-02.demo.local).Count | Should -Be 4
        $env:REPERE_FAKEAD_DHCP_DENIED = 'none'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local).Count | Should -Be 4
        { Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local -ErrorAction Stop } | Should -Not -Throw
    }

    It 'REPERE_FAKEAD_DHCP_UNREACHABLE: the servers it lists don''t answer, the others do' {
        $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-02.demo.local,10.0.0.31'
        Get-ErrorKind (Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-02.demo.local -ErrorAction Stop }) | Should -Contain 'RpcUnavailable'
        Get-ErrorKind (Get-Failure { Get-DhcpServerv4Scope -ComputerName dhcp-nord.nord.demo.local -ErrorAction Stop }) | Should -Contain 'RpcUnavailable'
        @(Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local).Count | Should -Be 4
        @(Get-DhcpServerInDC).Count | Should -Be 4
    }

    It 'REPERE_FAKEAD_DHCP_NOMODULE: no cmdlet is found, the list of servers included' {
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        foreach ($script in { Get-DhcpServerInDC -ErrorAction Stop }, { Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local -ErrorAction Stop }, { Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.11 -ErrorAction Stop }) {
            (Get-Failure $script).Exception | Should -BeOfType ([System.Management.Automation.CommandNotFoundException])
        }
    }

    It 'REPERE_FAKEAD_DHCP_DELAY: each call takes that long' {
        $env:REPERE_FAKEAD_DHCP_DELAY = '0.4'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $null = Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local
        $null = Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-01.demo.local
        $watch.ElapsedMilliseconds | Should -BeGreaterOrEqual 750
        $env:REPERE_FAKEAD_DHCP_DELAY = $null
        $watch.Restart()
        $null = Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local
        $watch.ElapsedMilliseconds | Should -BeLessThan 700
    }

    It 'REPERE_FAKEAD_DHCP_LOG: each call, one line, the refused ones too, none without the module' {
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'dhcp.log'
        $null = Get-DhcpServerInDC
        $null = Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -ScopeId 10.0.8.0 -AllLeases
        $null = Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.11
        try { Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local -ErrorAction Stop } catch { Write-Verbose "refused: $_" }
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        try { Get-DhcpServerv4Scope -ComputerName dhcp-01.demo.local -ErrorAction Stop } catch { Write-Verbose "absent: $_" }
        @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG) | Should -Be @(
            'Get-DhcpServerInDC'
            'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -AllLeases -ScopeId 10.0.8.0'
            'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.1.11'
            'Get-DhcpServerv4Scope -ComputerName dhcp-03.demo.local'
        )
    }
}

Describe 'A server and a scope read through the fake module' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    It 'The servers authorized in AD: their name, short name and address' {
        $list = Get-DhcpServerList
        $list.Problem | Should -BeExactly ''
        @($list.Servers.Name) | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
        @($list.Servers.Short) | Should -Be 'DHCP-01', 'DHCP-02', 'DHCP-03', 'DHCP-NORD'
        $list.Servers[0].Address | Should -BeExactly '10.0.0.21'
        $list.Servers[0].PSObject.Properties.Name | Should -Be 'Name', 'Short', 'Address', 'Addresses'
    }

    It 'Each server once, the one without a name left out, the names in lower case' {
        $found = @(
            [pscustomobject]@{ DnsName = 'DHCP-02.Demo.Local.'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.22') }
            [pscustomobject]@{ DnsName = 'dhcp-02.demo.local'; IPAddress = [System.Net.IPAddress]::Parse('10.0.1.22') }
            [pscustomobject]@{ DnsName = ''; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.99') }
            [pscustomobject]@{ DnsName = 'dhcp-01.demo.local'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.21') }
        )
        $servers = @(ConvertTo-DhcpServer $found)
        @($servers.Name) | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        $servers[1].Address | Should -BeExactly '10.0.0.22'
    }

    It 'The entries that aren''t DNS names: kept apart (NoFqdn), never servers, each once by name with its addresses' {
        $found = @(
            [pscustomobject]@{ DnsName = 'dhcpold'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.42') }
            [pscustomobject]@{ DnsName = '10.0.0.40'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.40') }
            [pscustomobject]@{ DnsName = 'DHCPOLD.'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.41') }
            [pscustomobject]@{ DnsName = 'dhcp-01.demo.local'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.21') }
            [pscustomobject]@{ DnsName = '10.0.0.21'; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.21') }
            [pscustomobject]@{ DnsName = ''; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.99') }
            [pscustomobject]@{ DnsName = "evil`u{202E}moc.local"; IPAddress = [System.Net.IPAddress]::Parse('10.0.0.98') }
            [pscustomobject]@{ DnsName = 'fe80::1'; IPAddress = $null }
        )
        @((ConvertTo-DhcpServer $found).Name) | Should -Be 'dhcp-01.demo.local'
        $entries = @(ConvertTo-DhcpNoFqdnEntry $found)
        @($entries | ForEach-Object { "$($_.Name)=$($_.Addresses -join '+')" }) |
            Should -Be '10.0.0.21=10.0.0.21', '10.0.0.40=10.0.0.40', '10.0.0.99=10.0.0.99', 'dhcpold=10.0.0.42+10.0.0.41', "evil$([char]0xFFFD)moc.local=10.0.0.98", 'fe80::1='
        # Through the fake AD, with REPERE_FAKEAD_DHCP_NOFQDN: the servers as they are, the others apart.
        $env:REPERE_FAKEAD_DHCP_NOFQDN = '1'
        $list = Get-DhcpServerList
        @($list.Servers.Name) | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
        @($list.NoFqdn.Name) | Should -Be '10.0.0.21', '10.0.0.40', 'dhcpold'
        @($list.NoFqdn[2].Addresses) | Should -Be '10.0.0.41', '10.0.0.42'
        Remove-Item Env:\REPERE_FAKEAD_DHCP_NOFQDN
        @((Get-DhcpServerList).NoFqdn).Count | Should -Be 0
    }

    It 'The list when AD can''t be read, or the module is missing, says why' {
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        $list = Get-DhcpServerList
        @($list.Servers).Count | Should -Be 0
        $list.Problem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
    }

    It 'A server: its scopes in address order with their statistics, and its failover' {
        $read = Read-DhcpServer 'dhcp-01.demo.local'
        $read.Problem | Should -BeExactly ''
        $read.Server | Should -BeExactly 'dhcp-01.demo.local'
        @($read.Scopes.ScopeId) | Should -Be '10.0.1.0', '10.0.4.0', '10.0.8.0', '10.0.12.0'
        @($read.Scopes.Partner | Select-Object -Unique) | Should -Be 'dhcp-02.demo.local'
        $wifi = $read.Scopes | Where-Object ScopeId -EQ '10.0.4.0'
        $wifi.Name | Should -BeExactly 'Wi-Fi invités'
        $wifi.Prefix | Should -BeExactly '10.0.4.0/22'
        $wifi.Range | Should -BeExactly '10.0.4.10 – 10.0.7.241'
        $wifi.DurationText | Should -BeExactly '4 heures'
        $wifi.Percent | Should -BeGreaterThan 90
        $wifi.InUse + $wifi.Free | Should -BeLessThan 1001
        $read.Failover.Count | Should -Be 1
        $read.Failover[0].Partner | Should -BeExactly 'dhcp-02.demo.local'
        $read.Failover[0].Mode | Should -BeExactly 'LoadBalance'
        $read.Failover[0].State | Should -BeExactly 'Normal'
        @($read.Failover[0].ScopeIds) | Should -Be '10.0.1.0', '10.0.4.0', '10.0.8.0', '10.0.12.0'
        $read.PSObject.Properties.Name | Should -Be 'Server', 'Scopes', 'Failover', 'Problem', 'ReadAt'
    }

    It 'A server without failover is read all the same, its inactive scope listed' {
        $read = Read-DhcpServer 'dhcp-nord.nord.demo.local'
        $read.Problem | Should -BeExactly ''
        @($read.Failover).Count | Should -Be 0
        @($read.Scopes.Name) | Should -Be 'Nord – Postes', 'Nord – Wi-Fi'
        ($read.Scopes | Where-Object Name -EQ 'Nord – Wi-Fi').Active | Should -BeFalse
        ($read.Scopes | Where-Object Name -EQ 'Nord – Wi-Fi').Percent | Should -Be 0
        @($read.Scopes.Partner | Select-Object -Unique) | Should -Be ''
    }

    It 'A server that fails says why, and has no scopes: <Case>' -ForEach @(
        @{ Case = 'denied'; Server = 'dhcp-03.demo.local'; Setup = {}; Reason = 'accès refusé (Utilisateurs DHCP)' }
        @{ Case = 'unreachable'; Server = 'dhcp-01.demo.local'; Setup = { $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01' }; Reason = 'le serveur ne répond pas' }
        @{ Case = 'service stopped'; Server = 'dhcp-01.demo.local'; Setup = { $env:REPERE_FAKEAD_DHCP_STOPPED = 'dhcp-01' }; Reason = 'le service Serveur DHCP n''est pas démarré' }
        @{ Case = 'no module'; Server = 'dhcp-01.demo.local'; Setup = { $env:REPERE_FAKEAD_DHCP_NOMODULE = '1' }; Reason = 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP' }
        @{ Case = 'not in AD'; Server = 'dhcp-99.demo.local'; Setup = {}; Reason = 'le serveur ne répond pas' }
    ) {
        & $Setup
        $read = Read-DhcpServer $Server
        $read.Problem | Should -BeExactly $Reason
        @($read.Scopes).Count | Should -Be 0
        @($read.Failover).Count | Should -Be 0
    }

    It 'The servers read, merged: the pair, Nord, and the server that refuses' {
        $reads = 'dhcp-03.demo.local', 'dhcp-02.demo.local', 'dhcp-nord.nord.demo.local', 'dhcp-01.demo.local' | ForEach-Object { Read-DhcpServer $_ }
        $groups = @(Merge-DhcpServerScope $reads (Get-DhcpServerList).Servers)
        @($groups.Label) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03', 'DHCP-NORD'
        @($groups[0].Scopes).Count | Should -Be 4
        @($groups[0].Scopes.Server | Select-Object -Unique) | Should -Be 'dhcp-01.demo.local'
        $groups[1].Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        @($groups[2].Scopes).Count | Should -Be 2
    }

    It 'A scope: its leases without the unused reservation, its reservations used or free' {
        $read = Read-DhcpScope 'dhcp-01.demo.local' '10.0.8.0' 'Imprimantes'
        $read.Problem | Should -BeExactly ''
        $read.Server | Should -BeExactly 'dhcp-01.demo.local'
        $read.ScopeId | Should -BeExactly '10.0.8.0'
        @($read.Leases).Count | Should -Be 11
        @($read.Leases | Where-Object State -EQ 'InactiveReservation').Count | Should -Be 0
        @($read.Leases.ScopeName | Select-Object -Unique) | Should -Be 'Imprimantes'
        @($read.Reservations).Count | Should -Be 10
        @($read.Reservations | Where-Object InUse).Count | Should -Be 9
        $free = $read.Reservations | Where-Object { -not $_.InUse }
        $free.Name | Should -BeExactly 'IMP-ARCHIVE'
        $free.StateText | Should -BeExactly 'Libre'
        ($read.Reservations | Where-Object Name -EQ 'IMP-ACCUEIL').StateText | Should -BeExactly 'Utilisée'
        $read.PSObject.Properties.Name | Should -Be 'Server', 'ScopeId', 'Leases', 'Reservations', 'Figures', 'Problem', 'ReadAt'
        $read.Figures | Should -BeNullOrEmpty -Because 'they weren''t asked for'
    }

    It 'A scope asked with its figures: its statistics too, first, with its id; a failure of that call fails the read' {
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
        $read = Read-DhcpScope 'dhcp-01.demo.local' '10.0.1.0' 'Postes' $true
        $read.Problem | Should -BeExactly ''
        @($read.Figures.InUse, $read.Figures.Free, $read.Figures.Reserved, $read.Figures.Percent) | Should -Be @(16, 174, 1, 8)
        @(Get-Content $env:REPERE_FAKEAD_DHCP_LOG) | Should -Be @(
            'Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0'
            'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -AllLeases -ScopeId 10.0.1.0'
            'Get-DhcpServerv4Reservation -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0')
        Mock Get-DhcpServerv4ScopeStatistics { throw 'boom' }
        $read = Read-DhcpScope 'dhcp-01.demo.local' '10.0.1.0' 'Postes' $true
        $read.Problem | Should -Not -BeNullOrEmpty
        @($read.Leases).Count | Should -Be 0
        $read.Figures | Should -BeNullOrEmpty
    }

    It 'Postes: the reserved computer is used, its lease never ends; the expired one says when' {
        $read = Read-DhcpScope 'dhcp-02.demo.local' '10.0.1.0' 'Postes'
        $reserved = $read.Leases | Where-Object HostName -EQ 'ord-08.demo.local'
        $reserved.StateText | Should -BeExactly 'Réservé'
        $reserved.ExpiresText | Should -BeExactly 'jamais'
        ($read.Reservations | Where-Object Name -EQ 'ord-08.demo.local').InUse | Should -BeTrue
        $expired = $read.Leases | Where-Object HostName -EQ 'ord-09.demo.local'
        $expired.StateText | Should -BeExactly 'Expiré'
        $expired.ExpiresText | Should -BeExactly 'il y a 3 mois'
        ($read.Leases | Where-Object HostName -EQ 'ORD-04').ExpiresText | Should -Match '^dans (13|14) h$'
        ($read.Leases | Where-Object HostName -EQ 'ord-01.demo.local').ExpiresText | Should -Match '^dans [567] jours$'
        @($read.Leases | Where-Object LookupName -EQ '').Count | Should -Be 3 -Because 'the leases without a name, and the declined one'
    }

    It 'A scope read the page can filter: a MAC without separators finds one lease, and a part of an address several' {
        $read = Read-DhcpScope 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $read.Leases.Count | Should -Be 980
        $mac = $read.Leases[123].MAC
        @($read.Leases | Where-Object { $_.Text.Contains($mac.Replace('-', '').ToLowerInvariant()) }).Count | Should -Be 1
        @($read.Leases | Where-Object { $_.Text.Contains('10.0.5.') }).Count | Should -BeGreaterThan 200
    }

    It 'A scope that fails says why; one that isn''t on that server too' {
        (Read-DhcpScope 'dhcp-03.demo.local' '10.0.1.0').Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        $read = Read-DhcpScope 'dhcp-nord.nord.demo.local' '10.0.1.0'
        $read.Problem | Should -Not -BeNullOrEmpty
        @($read.Leases).Count | Should -Be 0
        (Read-DhcpScope 'dhcp-nord.nord.demo.local' '10.0.22.0').Leases.Count | Should -Be 0
    }

    It 'The lease of an address: found, with its row; none; a server that refuses' {
        $found = Find-DhcpLease 'dhcp-01.demo.local' '10.0.1.16'
        $found.Problem | Should -BeExactly ''
        $found.Lease.HostName | Should -BeExactly 'ord-06.demo.local'
        $found.Lease.Server | Should -BeExactly 'dhcp-01.demo.local'
        $found.Lease.ExpiresText | Should -Match '^dans [0-9]+ (jours|h)$'
        $found.PSObject.Properties.Name | Should -Be 'Server', 'Address', 'Lease', 'Reservation', 'Problem', 'ReadAt'
        $found.Reservation | Should -BeNullOrEmpty
        $none = Find-DhcpLease 'dhcp-01.demo.local' '10.0.1.250'
        $none.Lease | Should -BeNullOrEmpty
        $none.Reservation | Should -BeNullOrEmpty
        $none.Problem | Should -BeExactly ''
        (Find-DhcpLease 'dhcp-nord.nord.demo.local' '10.0.1.16').Lease | Should -BeNullOrEmpty
        (Find-DhcpLease 'dhcp-03.demo.local' '10.0.1.16').Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        (Find-DhcpLease 'dhcp-01.demo.local' 'fd00:10::11').Lease | Should -BeNullOrEmpty
        (Find-DhcpLease 'dhcp-01.demo.local' 'pas une adresse').Problem | Should -BeExactly ''
        # An unused reservation isn't a lease.
        (Find-DhcpLease 'dhcp-01.demo.local' '10.0.8.20').Lease | Should -BeNullOrEmpty
    }

    It 'The address of an unused reservation: no lease, and the reservation as a scope''s read has it' {
        $found = Find-DhcpLease 'dhcp-01.demo.local' '10.0.8.20'
        $found.Problem | Should -BeExactly ''
        $found.Lease | Should -BeNullOrEmpty
        $found.Reservation.IPAddress | Should -BeExactly '10.0.8.20'
        $found.Reservation.ScopeId | Should -BeExactly '10.0.8.0'
        $found.Reservation.Server | Should -BeExactly 'dhcp-01.demo.local'
        $found.Reservation.MAC | Should -BeExactly '00-17-C8-3A-5E-14'
        $found.Reservation.InUse | Should -BeFalse
        $listed = @((Read-DhcpScope 'dhcp-01.demo.local' '10.0.8.0').Reservations | Where-Object IPAddress -EQ '10.0.8.20')[0]
        @($found.Reservation.PSObject.Properties.Name) | Should -Be @($listed.PSObject.Properties.Name)
        # A reservation in use has its lease: that's what's given.
        $used = Find-DhcpLease 'dhcp-01.demo.local' '10.0.8.11'
        $used.Lease.State | Should -BeExactly 'ActiveReservation'
        $used.Reservation | Should -BeNullOrEmpty
    }

    It 'The entry of an unused reservation: its host name and description are the row''s' {
        Mock Get-DhcpServerv4Lease {
            [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.8.20'); ScopeId = [System.Net.IPAddress]::Parse('10.0.8.0'); ClientId = '00-17-c8-3a-5e-14'
                HostName = 'imp-archive'; AddressState = 'InactiveReservation'; LeaseExpiryTime = $null; Description = 'Retirée du service' }
        }
        $row = (Find-DhcpLease 'dhcp-01.demo.local' '10.0.8.20').Reservation
        $row.Name | Should -BeExactly 'imp-archive'
        $row.Description | Should -BeExactly 'Retirée du service'
        $row.LookupName | Should -BeExactly 'imp-archive.demo.local'
    }

    It 'A computer''s own address: its lease, or another computer''s when the DNS is stale' {
        $own = (Resolve-DnsName 'ord-02.demo.local' -Type A | Where-Object Type -EQ 'A').IPAddress
        (Find-DhcpLease 'dhcp-02.demo.local' $own).Lease.Name | Should -BeExactly 'ORD-02'
        $stale = (Resolve-DnsName 'ord-12.demo.local' -Type A).IPAddress
        (Find-DhcpLease 'dhcp-02.demo.local' $stale).Lease.Name | Should -BeExactly 'TABLETTE-REUNION'
    }
}

Describe 'The reads on their own runspaces' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    BeforeAll {
        $script:rowBuilderScript = $script:LanguageScript + [Environment]::NewLine + [string](Get-RepereRowBuilder)
    }

    BeforeEach { $script:fakeADModule = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1' }

    AfterAll {
        if (Test-Path variable:script:fakeADModule) { Remove-Variable fakeADModule -Scope Script }
    }

    It 'The pool has no module of its own: a read loads it, so that a module that won''t load is the read''s problem' {
        $pool = Get-DhcpReadPool
        # Opened first, as a read waits for it.
        for ($i = 0; $i -lt 100 -and "$($pool.RunspacePoolStateInfo.State)" -ne 'Opened'; $i++) { Start-Sleep -Milliseconds 100 }
        $shell = [powershell]::Create()
        try {
            $shell.RunspacePool = $pool
            # What's loaded, not Get-Command: given a name, it loads the module that has it (through the compatibility
            # session for the DhcpServer of RSAT, which PowerShell 7 doesn't list), so it would find one wherever it's installed.
            $null = $shell.AddScript('[bool](Get-Module | Where-Object { $_.ExportedCommands.ContainsKey(''Get-DhcpServerv4Scope'') }) -or (Test-Path -Path function:Get-DhcpServerv4Scope)')
            $found = $shell.Invoke()
            $found[0] | Should -BeFalse -Because 'a read imports the module itself (Import-DhcpModule), installed or not'
        }
        finally { $shell.Dispose() }
    }

    It 'A read loads the fake module as the real one would, in up to eight runspaces made once' {
        $pool = Get-DhcpReadPool
        $pool.GetMaxRunspaces() | Should -Be 8
        $pool.GetMinRunspaces() | Should -Be 1 -Because 'the others are opened as reads need them'
        Get-DhcpReadPool | Should -Be $pool
        $pool.RunspacePoolStateInfo.State | Should -BeIn 'Opened', 'Opening', 'BeforeOpen'
        $done = Start-TestRead 'Get-DhcpServerList' @() $pool
        Wait-Read $done
        $done.Problem | Should -BeNullOrEmpty
        @($done.Result.Servers).Count | Should -Be 4
        $done.Result.Servers[0].Name | Should -BeExactly 'dhcp-01.demo.local'
    }

    It 'A pool that broke is made again' {
        $pool = Get-DhcpReadPool
        $pool.Dispose()
        $new = Get-DhcpReadPool
        $new | Should -Not -Be $pool
        $new.RunspacePoolStateInfo.State | Should -Not -BeIn 'Closed', 'Broken'
    }

    It 'A server and a scope read there give what they give here' {
        $pool = Get-DhcpReadPool
        $server = Start-TestRead 'Read-DhcpServer' @('dhcp-01.demo.local') $pool
        $scope = Start-TestRead 'Read-DhcpScope' @('dhcp-01.demo.local', '10.0.1.0', 'Postes') $pool
        $lease = Start-TestRead 'Find-DhcpLease' @('dhcp-01.demo.local', '10.0.1.11') $pool
        Wait-Read @($server, $scope, $lease)
        @($server.Result.Scopes).Count | Should -Be 4
        $server.Result.Failover[0].Partner | Should -BeExactly 'dhcp-02.demo.local'
        @($scope.Result.Leases).Count | Should -Be 17
        $scope.Result.Reservations[0].Name | Should -BeExactly 'ord-08.demo.local'
        $lease.Result.Lease.HostName | Should -BeExactly 'ord-01.demo.local'
        $scope.Result.Leases[0].ExpiresText | Should -Match '^dans '
    }

    It 'The address of an unused reservation read there gives the reservation: its row''s functions are sent with it' {
        $pool = Get-DhcpReadPool
        $done = Start-TestRead 'Find-DhcpLease' @('dhcp-01.demo.local', '10.0.8.20') $pool
        Wait-Read $done
        $done.Problem | Should -BeNullOrEmpty
        $done.Result.Problem | Should -BeExactly ''
        $done.Result.Reservation.MAC | Should -BeExactly '00-17-C8-3A-5E-14'
        $done.Result.Reservation.StateText | Should -BeExactly 'Libre'
    }

    It 'A scope''s exclusions read there: what the read calls is sent with it' {
        $pool = Get-DhcpReadPool
        $done = Start-TestRead 'Read-DhcpExclusion' @('dhcp-01.demo.local', '10.0.1.0') $pool
        $denied = Start-TestRead 'Read-DhcpExclusion' @('dhcp-03.demo.local', '10.0.1.0') $pool
        Wait-Read @($done, $denied)
        $done.Problem | Should -BeNullOrEmpty
        $done.Result.Problem | Should -BeExactly ''
        @($done.Result.Exclusions).Count | Should -Be 1
        @($done.Result.Exclusions)[0].Start | Should -Be 167772516
        @($done.Result.Exclusions)[0].End | Should -Be 167772525
        $denied.Problem | Should -BeNullOrEmpty
        $denied.Result.Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
    }

    It 'A refusing server and a missing module come back as the read''s Problem, not as an error' {
        $pool = Get-DhcpReadPool
        $denied = Start-TestRead 'Read-DhcpServer' @('dhcp-03.demo.local') $pool
        Wait-Read $denied
        $denied.Problem | Should -BeNullOrEmpty
        $denied.Result.Problem | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        $script:DhcpReadPool.Dispose()
        $script:DhcpReadPool = $null
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        $pool = Get-DhcpReadPool
        $missing = Start-TestRead 'Get-DhcpServerList' @() $pool
        Wait-Read $missing
        $missing.Result.Problem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
    }

    It 'Servers are read side by side, not one after the other' {
        $env:REPERE_FAKEAD_DHCP_DELAY = '1'
        $pool = Get-DhcpReadPool
        # Every runspace of the pool is opened and has loaded the module first (as many reads at once as the pool has, each
        # held a second by the delay), so that what's timed is the reads, not the pool growing and its imports.
        $warm = 1..$script:DhcpReadRunspaces | ForEach-Object { Start-TestRead 'Find-DhcpLease' @('dhcp-03.demo.local', '10.0.1.11') $pool }
        Wait-Read $warm
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $reads = 'dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-nord.nord.demo.local' | ForEach-Object { Start-TestRead 'Read-DhcpServer' @($_) $pool }
        Wait-Read $reads
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 7 -Because 'three servers of three calls of a second each, one after the other, would take nine'
        @($reads | ForEach-Object { @($_.Result.Scopes).Count }) | Should -Be 4, 4, 2
    }

    It 'A read that takes longer than its limit is stopped, with the time limit as its problem' {
        $env:REPERE_FAKEAD_DHCP_DELAY = '5'
        $pool = Get-DhcpReadPool
        $slow = Start-TestRead 'Read-DhcpServer' @('dhcp-01.demo.local') $pool 1
        Wait-Read $slow
        $slow.TimedOut | Should -BeTrue
        $slow.Result | Should -BeNullOrEmpty
        Get-DhcpTimeoutReason 1 | Should -BeExactly 'pas de réponse en 1 secondes'
    }

    It 'Closing Repère stops the DHCP reads under way, and no other background job (an AD change ends as it began)' {
        $env:REPERE_FAKEAD_DHCP_DELAY = '20'
        $pool = Get-DhcpReadPool
        $other = [runspacefactory]::CreateRunspacePool(1, 1)
        $other.Open()
        try {
            function Get-TestSlowChange { Start-Sleep -Seconds 2; 'done' }
            $slow = Start-TestRead 'Read-DhcpServer' @('dhcp-01.demo.local') $pool
            $change = Start-TestRead 'Get-TestSlowChange' @() $other
            # The read on its runspace, inside the fake's delay.
            for ($i = 0; $i -lt 100 -and -not @($script:BackgroundReadList | Where-Object { $_.Handle -and [object]::ReferenceEquals($_.Pool, $pool) }).Count; $i++) {
                Start-Sleep -Milliseconds 100
                Complete-BackgroundRead
            }
            $second = Start-TestRead 'Find-DhcpLease' @('dhcp-02.demo.local', '10.0.1.11') $pool
            Start-Sleep -Milliseconds 500
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            Stop-DhcpBackgroundRead
            Wait-Read @($slow, $second, $change)
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 10 -Because 'the fake server holds each of its calls 20 s'
            foreach ($read in $slow, $second) {
                $read.Result | Should -BeNullOrEmpty
                $read.Problem | Should -Not -BeNullOrEmpty -Because 'a stopped read says so'
            }
            $change.Problem | Should -BeNullOrEmpty
            $change.Result | Should -BeExactly 'done' -Because 'a job on another pool isn''t DHCP''s to stop'
        }
        finally { $other.Dispose() }
    }

    It 'Four servers that are down leave the others their turn: a fifth answers meanwhile' {
        $pool = Get-DhcpReadPool
        $env:REPERE_FAKEAD_DHCP_DELAY = '20'
        $down = 1..4 | ForEach-Object { Start-TestRead 'Find-DhcpLease' @('dhcp-03.demo.local', '10.0.1.11') $pool }
        try {
            # Each on its runspace, held by the fake's delay.
            for ($i = 0; $i -lt 200 -and @($script:BackgroundReadList | Where-Object { -not $_.Clock.Started }).Count; $i++) { Complete-BackgroundRead; Start-Sleep -Milliseconds 50 }
            Start-Sleep -Milliseconds 1500
            Remove-Item Env:\REPERE_FAKEAD_DHCP_DELAY
            $up = Start-TestRead 'Read-DhcpServer' @('dhcp-01.demo.local') $pool
            Wait-Read $up
            $up.Problem | Should -BeNullOrEmpty
            @($up.Result.Scopes).Count | Should -Be 4
            @($script:BackgroundReadList | Where-Object { -not $_.Handle.IsCompleted }).Count | Should -Be 4 -Because 'the four still wait for their server'
        }
        finally {
            Stop-DhcpBackgroundRead
            Wait-Read $down
        }
    }

    It 'Stop-DhcpBackgroundRead -Tab stops the tab''s reads, not a Réseau card''s, and asked twice does no more' {
        $pool = Get-DhcpReadPool
        $saved = Get-Variable -Name ComputerDhcpReadPool -Scope Script -ValueOnly -ErrorAction Ignore
        $script:ComputerDhcpReadPool = [runspacefactory]::CreateRunspacePool(1, 1)
        $script:ComputerDhcpReadPool.Open()
        try {
            function Get-TestSlowCard { Start-Sleep -Seconds 2; 'done' }
            function Wait-TestLong { Start-Sleep -Seconds 30 }
            $slow = Start-TestRead 'Wait-TestLong' @() $pool
            $card = Start-TestRead 'Get-TestSlowCard' @() $script:ComputerDhcpReadPool
            for ($i = 0; $i -lt 200 -and @($script:BackgroundReadList | Where-Object { -not $_.Clock.Started }).Count; $i++) { Complete-BackgroundRead; Start-Sleep -Milliseconds 50 }
            Stop-DhcpBackgroundRead -Tab
            { Stop-DhcpBackgroundRead -Tab } | Should -Not -Throw
            Wait-Read @($slow, $card)
            $slow.Result | Should -BeNullOrEmpty
            $slow.Problem | Should -Not -BeNullOrEmpty
            $card.Result | Should -BeExactly 'done'
        }
        finally { $script:ComputerDhcpReadPool.Dispose(); $script:ComputerDhcpReadPool = $saved }
    }

    It 'Without -Pool, a read goes where it always did: to the search runspaces' {
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2)
        $script:searchPool.Open()
        try {
            function Get-WhichPool { 'search' }
            $done = Start-TestRead 'Get-WhichPool' @() $null
            Wait-Read $done
            $done.Result | Should -BeExactly 'search'
            $script:BackgroundReadList.Count | Should -Be 0
        }
        finally { $script:searchPool.Dispose(); $script:searchPool = $null }
    }

    It 'The time limits, by kind' {
        Get-DhcpTimeout 'List' | Should -Be $script:DhcpListSeconds
        Get-DhcpTimeout 'Server' | Should -Be 60
        Get-DhcpTimeout 'Scope' | Should -Be 120
        Get-DhcpTimeout 'Find' | Should -Be 30
        { Get-DhcpTimeout 'Autre' } | Should -Throw
    }

    It 'Every function a read needs is there to be sent' {
        foreach ($name in Get-DhcpReadFunction) { Get-Command $name -CommandType Function -ErrorAction Stop | Should -Not -BeNullOrEmpty -Because $name }
    }
}

Describe 'Loading the DhcpServer module' {
    BeforeEach { Reset-Dhcp }
    AfterEach {
        Reset-Dhcp
        # The fake module as the other tests have it.
        if (-not (Get-Module FakeDhcp)) { Import-Module $script:FakeDhcpModule -Force -Global }
    }

    It 'Does nothing when the module asked for is loaded already' {
        Get-Module FakeDhcp | Should -Not -BeNullOrEmpty
        { Import-DhcpModule } | Should -Not -Throw
    }

    It 'Asks for the module by its own name: another module with the same cmdlets isn''t it, and isn''t loaded in its place' {
        # A machine with RSAT's DHCP tools, under the fake AD: Get-Command on a cmdlet would have loaded the real DhcpServer.
        Remove-Module FakeDhcp -Force
        $standIn = New-Module -Name DhcpServer -ScriptBlock {
            function Get-DhcpServerv4Scope { [pscustomobject]@{ Name = 'REAL' } }
            Export-ModuleMember -Function Get-DhcpServerv4Scope
        }
        try {
            $standIn | Import-Module -Global
            $script:DhcpModule = $script:FakeDhcpModule
            Import-DhcpModule
            Get-Module FakeDhcp | Should -Not -BeNullOrEmpty -Because 'the fake one was asked for'
            # The fake, loaded last, is the one a read finds.
            $read = Read-DhcpServer 'dhcp-01.demo.local'
            $read.Problem | Should -BeExactly ''
            @($read.Scopes).Count | Should -Be 4
            @($read.Scopes.Name) | Should -Not -Contain 'REAL'
            # And the stand-in is the module asked for by default, found loaded: nothing more is loaded.
            Remove-Module FakeDhcp -Force
            Remove-Variable DhcpModule -Scope Script
            Import-DhcpModule
            Get-Module FakeDhcp | Should -BeNullOrEmpty
        }
        finally { Remove-Module DhcpServer -Force -ErrorAction Ignore }
    }

    It 'A module that isn''t there is the missing module''s reason, said for any language by the error''s id' -Skip:([bool](Get-Module -ListAvailable -Name DhcpServer)) {
        Remove-Module FakeDhcp -Force
        $script:DhcpModule = Join-Path $TestDrive 'Absent\Absent.psm1'
        $failure = Get-Failure { Import-DhcpModule }
        "$($failure.FullyQualifiedErrorId)" | Should -BeLike 'Modules_ModuleNotFound*'
        Get-DhcpFailureReason $failure | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
        (Read-DhcpServer 'dhcp-01.demo.local').Problem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
        (Get-DhcpServerList).Problem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
        (Read-DhcpScope 'dhcp-01.demo.local' '10.0.1.0').Problem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
        (Find-DhcpLease 'dhcp-01.demo.local' '10.0.1.11').Problem | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
    }

    It 'A module that is there and won''t load says so, with what it says' -Skip:([bool](Get-Module -ListAvailable -Name DhcpServer)) {
        Remove-Module FakeDhcp -Force
        $broken = Join-Path $TestDrive 'Broken.psm1'
        Set-Content -LiteralPath $broken -Value "throw 'Le fichier est cassé. Autre phrase.'" -Encoding utf8
        $script:DhcpModule = $broken
        $reason = (Read-DhcpServer 'dhcp-01.demo.local').Problem
        $reason | Should -BeLike 'le module DhcpServer ne se charge pas : *'
        $reason | Should -Not -BeLike '*introuvable*'
        $reason | Should -Not -BeLike '*Autre phrase*' -Because 'its first sentence'
        (Get-DhcpServerList).Problem | Should -BeLike 'le module DhcpServer ne se charge pas : *'
        (Find-DhcpLease 'dhcp-01.demo.local' '10.0.1.11').Problem | Should -BeLike 'le module DhcpServer ne se charge pas : *'
    }

    It 'The fake module is loaded by the read that finds it missing, for good' {
        Remove-Module FakeDhcp -Force
        $script:DhcpModule = $script:FakeDhcpModule
        (Read-DhcpServer 'dhcp-01.demo.local').Problem | Should -BeExactly ''
        Get-Module FakeDhcp | Should -Not -BeNullOrEmpty
        (Read-DhcpScope 'dhcp-01.demo.local' '10.0.8.0').Problem | Should -BeExactly ''
    }

    It 'Every kind of missing module is the same reason: the command, the file, the module' {
        $text = 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
        Get-DhcpFailureReason ([System.Management.Automation.CommandNotFoundException]::new('x')) | Should -BeExactly $text
        Get-DhcpFailureReason ([System.IO.FileNotFoundException]::new('x')) | Should -BeExactly $text
        $record = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('Le module est introuvable.'), 'Modules_ModuleNotFound,Microsoft.PowerShell.Commands.ImportModuleCommand', 'ResourceUnavailable', 'DhcpServer')
        Get-DhcpFailureReason $record | Should -BeExactly $text
    }

    It 'The module to load is sent with the read: the fake one with the fake AD, DhcpServer on a domain' {
        (Get-DhcpReadVariable).DhcpModule | Should -BeExactly 'DhcpServer'
        $script:fakeADModule = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'
        (Get-DhcpReadVariable).DhcpModule | Should -BeExactly $script:FakeDhcpModule
        'Import-DhcpModule' | Should -BeIn (Get-DhcpReadFunction)
    }
}

Describe 'Which servers are read: the choice kept in parametres.json' {
    BeforeEach {
        Reset-Dhcp
        $script:SavedSettingsPath = $script:SettingsPath
        $script:SettingsPath = Join-Path $TestDrive "$([guid]::NewGuid())\parametres.json"
    }
    AfterEach {
        $script:SettingsPath = $script:SavedSettingsPath
        $script:UnreadableSettings.Remove('parametres.json')
        Reset-Dhcp
    }

    It 'Keeps the servers added, in lower case, once each, and gives them back' {
        Save-DhcpServerChoice 'DHCP-03.demo.local', 'dhcp-01.demo.local', 'dhcp-03.demo.local' | Should -BeTrue
        @(Get-DhcpServerChoice) | Should -Be 'dhcp-03.demo.local', 'dhcp-01.demo.local'
        Save-DhcpServerChoice 'dhcp-nord.nord.demo.local' | Should -BeTrue
        @(Get-DhcpServerChoice) | Should -Be 'dhcp-nord.nord.demo.local'
        (Get-Content -LiteralPath $script:SettingsPath -Raw) | Should -Match '"DhcpAdded":\s*\[\s*"dhcp-nord.nord.demo.local"\s*\]' -Because 'a single name is still a list'
    }

    It 'Removing every server leaves none added' {
        Save-DhcpServerChoice 'dhcp-03.demo.local' | Should -BeTrue
        Save-DhcpServerChoice @() | Should -BeTrue
        @(Get-DhcpServerChoice).Count | Should -Be 0
        (Get-Content -LiteralPath $script:SettingsPath -Raw) | Should -Match '"DhcpAdded":\s*\[\s*\]'
    }

    It 'Is none without a file, or without the setting' {
        @(Get-DhcpServerChoice).Count | Should -Be 0
        Save-JsonSetting $script:SettingsPath ([ordered]@{ Language = 'en' })
        @(Get-DhcpServerChoice).Count | Should -Be 0
    }

    It 'Is none when the file can''t be read, and the file is left to the one who reads it' {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $script:SettingsPath)
        Set-Content -LiteralPath $script:SettingsPath -Value '{ "DhcpAdded": [' -Encoding utf8
        Mock Write-Host { }
        @(Get-DhcpServerChoice).Count | Should -Be 0
    }

    It 'Is none when what''s there isn''t a list of names: <Text>' -ForEach @(
        @{ Text = 'a name alone'; Json = '{ "DhcpAdded": "dhcp-01.demo.local" }' }
        @{ Text = 'numbers'; Json = '{ "DhcpAdded": [1, 2] }' }
        @{ Text = 'an object'; Json = '{ "DhcpAdded": { "a": 1 } }' }
        @{ Text = 'null'; Json = '{ "DhcpAdded": null }' }
    ) {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $script:SettingsPath)
        Set-Content -LiteralPath $script:SettingsPath -Value $Json -Encoding utf8
        @(Get-DhcpServerChoice).Count | Should -Be 0
    }

    It 'Leaves out only what isn''t a name' {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $script:SettingsPath)
        Set-Content -LiteralPath $script:SettingsPath -Value '{ "DhcpAdded": ["dhcp-01.demo.local", 2, null, { "a": 1 }, "dhcp-03.demo.local"] }' -Encoding utf8
        @(Get-DhcpServerChoice) | Should -Be 'dhcp-01.demo.local', 'dhcp-03.demo.local'
    }

    It 'Keeps the file''s other settings, as the language and the OUs are' {
        Save-JsonSetting $script:SettingsPath ([ordered]@{ Language = 'en'; SccmSite = 'DEM'; MoveRoots = @('OU=Postes,DC=demo,DC=local') })
        Save-DhcpServerChoice 'dhcp-03.demo.local' | Should -BeTrue
        $saved = Read-JsonSetting $script:SettingsPath
        "$($saved.Language) $($saved.SccmSite)" | Should -BeExactly 'en DEM'
        @($saved.MoveRoots) | Should -Be 'OU=Postes,DC=demo,DC=local'
        @($saved.DhcpAdded) | Should -Be 'dhcp-03.demo.local'
        Save-JsonSetting $script:SettingsPath ([ordered]@{ Language = 'fr' }) -Merge
        @(Get-DhcpServerChoice) | Should -Be 'dhcp-03.demo.local'
    }

    It 'A server is read only once added, whatever the case: a new one isn''t' {
        Test-DhcpAdded 'dhcp-01.demo.local' @('dhcp-03.demo.local') | Should -BeFalse
        Test-DhcpAdded 'DHCP-03.demo.local' @('dhcp-03.demo.local') | Should -BeTrue
        Test-DhcpAdded 'dhcp-03.demo.local.' @('dhcp-03.demo.local') | Should -BeTrue
        Test-DhcpAdded 'dhcp-neuf.demo.local' @('dhcp-03.demo.local') | Should -BeFalse
        Test-DhcpAdded 'dhcp-03.demo.local' @() | Should -BeFalse
        Test-DhcpAdded 'dhcp-03.demo.local' | Should -BeFalse
    }

    It 'The servers to read are those added, in AD''s order; on a small site, every one' {
        $servers = (Get-DhcpServerList).Servers
        @((Get-DhcpAddedServer $servers @('dhcp-03.demo.local', 'DHCP-NORD.nord.demo.local')).Name) | Should -Be 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
        @(Get-DhcpAddedServer $servers @()).Count | Should -Be 0 -Because 'four servers: none is read until it''s added'
        @(Get-DhcpAddedServer $servers).Count | Should -Be 0
        @(Get-DhcpAddedServer @() @('dhcp-03.demo.local')).Count | Should -Be 0
        @((Get-DhcpAddedServer $servers @($servers.Name)).Name).Count | Should -Be 4
        # One or two servers (two may be a failover pair, which only reading them tells): read with nothing added.
        @((Get-DhcpAddedServer @($servers[0]) @()).Name) | Should -Be 'dhcp-01.demo.local'
        @((Get-DhcpAddedServer @($servers[0], $servers[2]) @()).Name) | Should -Be 'dhcp-01.demo.local', 'dhcp-03.demo.local'
        @(Resolve-DhcpAdded @($servers[0], $servers[2]) @('dhcp-nord.nord.demo.local', 'DHCP-01.demo.local')) | Should -Be 'dhcp-01.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local' -Because 'what''s added stays so, once'
        @((Get-DhcpAddedServer @($servers[0], $servers[2]) @('dhcp-nord.nord.demo.local')).Name) | Should -Be 'dhcp-01.demo.local', 'dhcp-03.demo.local' -Because 'only AD''s servers are read'
        @(Resolve-DhcpAdded $servers @('DHCP-03.demo.local.')) | Should -Be 'dhcp-03.demo.local'
    }
}

Describe 'The computer of a lease, looked up in AD' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }
    BeforeAll {
        $script:Domains = 'demo.local', 'nord.demo.local'
        function Find-Computer([string]$Name, [string[]]$In = $script:Domains) { (Read-DhcpComputer $Name $In 'demo.local' $script:Now.Date $script:SpecsPath).Computer }
        function New-ADAnswer([string]$Name, [string]$Account, [string]$Dns, [string]$OU = 'Postes') {
            # A computer as Get-ADComputer gives it, with what the lookup reads.
            [pscustomobject]@{
                Name = $Name; SamAccountName = $Account; DNSHostName = $Dns; Enabled = $true; DistinguishedName = "CN=$Name,OU=$OU,DC=demo,DC=local"
                Description = ''; LastLogonDate = $null; OperatingSystem = $null; OperatingSystemVersion = $null
            }
        }
    }

    It 'Is the Ordinateurs grid''s row for that computer, which Propriétés opens' {
        $computer = Find-Computer 'ord-02.demo.local'
        $computer.ComputerName | Should -BeExactly 'ORD-02'
        $computer.Domain | Should -BeExactly 'demo.local'
        $computer.DistinguishedName | Should -BeExactly 'CN=ORD-02,OU=Postes,DC=demo,DC=local'
        $computer.OUPath | Should -BeExactly 'Postes'
        $computer.HostName | Should -BeExactly 'ord-02.demo.local'
        $computer.Description | Should -BeExactly 'Salle de réunion 1'
        $computer.IsOn | Should -BeTrue
        $computer.OSShort | Should -Not -BeNullOrEmpty -Because 'Get-WindowsRelease was loaded for it'
        $computer.PSObject.Copy().DistinguishedName | Should -BeExactly $computer.DistinguishedName -Because 'Show-ComputerDetail keeps a copy'
        $reference = New-ResultRow ([pscustomobject]@{ Name = 'ORD-02'; Description = 'Salle de réunion 1'; Enabled = $true; DistinguishedName = $computer.DistinguishedName; LastLogonDate = $null; OperatingSystem = $null; OperatingSystemVersion = $null; DNSHostName = 'ord-02.demo.local' }) 'demo.local' $script:Now.Date @() @{}
        $computer.PSObject.Properties.Name | Should -Be $reference.PSObject.Properties.Name
    }

    It 'Is found whatever the case of the name, without a domain, and when it''s off in AD' {
        (Find-Computer 'ORD-02.DEMO.LOCAL').ComputerName | Should -BeExactly 'ORD-02'
        (Find-Computer 'ORD-04').ComputerName | Should -BeExactly 'ORD-04'
        $off = Find-Computer 'ord-05.demo.local'
        $off.ComputerName | Should -BeExactly 'ORD-05'
        $off.IsOn | Should -BeFalse
    }

    It 'Is none for a name AD doesn''t have; no name, or not a computer''s, asks AD nothing' {
        Find-Computer 'LAPTOP-3F9K2' | Should -BeNullOrEmpty
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'ad-none.log'
        foreach ($name in '', 'BAD ADDRESS', "x') -or (Name -like '*") { Find-Computer $name | Should -BeNullOrEmpty }
        @(Read-FakeADLog | Where-Object Command -EQ 'Get-ADComputer').Count | Should -Be 0
    }

    It 'Makes one query, to the domain the name says' {
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'ad-one.log'
        $computer = Find-Computer 'ord-01.nord.demo.local'
        $computer.Domain | Should -BeExactly 'nord.demo.local'
        $computer.DistinguishedName | Should -BeExactly 'CN=ORD-01,OU=Postes,DC=nord,DC=demo,DC=local'
        @(Read-FakeADLog | Where-Object Command -EQ 'Get-ADComputer' | ForEach-Object Server) | Should -Be 'nord.demo.local'
        (Find-Computer 'ord-01.demo.local').Domain | Should -BeExactly 'demo.local'
        (Find-Computer 'ORD-01').Domain | Should -BeExactly 'demo.local' -Because 'a name without a domain is asked of this computer''s'
    }

    It 'A name with a domain that isn''t the forest''s is that computer only when its DNS name says so' {
        Find-Computer 'ord-01.exemple.com' | Should -BeNullOrEmpty
        Find-Computer 'serveur.exemple.com' | Should -BeNullOrEmpty
        (Find-Computer 'ord-01.demo.local' @('autre.local')).ComputerName | Should -BeExactly 'ORD-01'
    }

    It 'A computer renamed in ADUC is found by its account, which is still the PC''s own name, and by its new name' {
        # ORD-10 was SALLE-REU2: its CN changed, its account (SALLE-REU2$) didn't, and the PC still calls itself SALLE-REU2.
        (Find-Computer 'salle-reu2.demo.local').ComputerName | Should -BeExactly 'ORD-10'
        (Find-Computer 'ord-10.demo.local').ComputerName | Should -BeExactly 'ORD-10'
    }

    It 'A host name of 15 characters or less is found by its account; one of 16 or more only if the computer''s DNS name starts with it' {
        # NetBIOS names are cut to 15 characters: two computers can share them. 15 characters is the account's whole name.
        $script:Answer = New-ADAnswer 'ABCDEFGHIJKLMNO' 'ABCDEFGHIJKLMNO$' 'another-host.demo.local'
        Mock Get-ADComputer { $script:Answer }
        (Find-Computer 'abcdefghijklmno.demo.local').ComputerName | Should -BeExactly 'ABCDEFGHIJKLMNO' -Because 'the DNS name needn''t say it'
        Find-Computer 'abcdefghijklmnop.demo.local' | Should -BeNullOrEmpty -Because 'it''s the account of another computer, unless its DNS name is this one'
        $script:Answer = New-ADAnswer 'ABCDEFGHIJKLMNO' 'ABCDEFGHIJKLMNO$' 'abcdefghijklmnop.demo.local'
        (Find-Computer 'abcdefghijklmnop.demo.local').ComputerName | Should -BeExactly 'ABCDEFGHIJKLMNO'
        Should -Invoke Get-ADComputer -Times 2 -Exactly -ParameterFilter { $Filter -eq 'Name -eq ''abcdefghijklmnop'' -or SamAccountName -eq ''abcdefghijklmno$''' }
    }

    It 'Several objects of the same name: the one whose DNS name is that host''s, else the first by its place in AD, never the last AD gave' {
        $script:Twins = @((New-ADAnswer 'PC-DOUBLE' 'PCD-1$' 'pc-double.demo.local' 'Postes'), (New-ADAnswer 'PC-DOUBLE' 'PCD-2$' 'autre.demo.local' 'Anciens'))
        Mock Get-ADComputer { $script:Twins }
        (Find-Computer 'pc-double.demo.local').OUPath | Should -BeExactly 'Postes'
        $script:Twins = @((New-ADAnswer 'PC-DOUBLE' 'PCD-1$' $null 'Postes'), (New-ADAnswer 'PC-DOUBLE' 'PCD-2$' $null 'Anciens'))
        (Find-Computer 'pc-double.demo.local').OUPath | Should -BeExactly 'Anciens'
    }

    It 'A domain that doesn''t answer is an error, not a computer AD doesn''t have' {
        $env:REPERE_FAKEAD_UNREACHABLE = 'nord.demo.local'
        try { { Read-DhcpComputer 'ord-01.nord.demo.local' $script:Domains 'demo.local' $script:Now.Date $script:SpecsPath } | Should -Throw }
        finally { $env:REPERE_FAKEAD_UNREACHABLE = $null }
    }

    It 'Runs on the search runspaces, with the AD module and the row builder they have' {
        $script:rowBuilderScript = $script:LanguageScript + [Environment]::NewLine + [string](Get-RepereRowBuilder)
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $state.ImportPSModule((Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'))
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2, $state, $Host)
        $script:searchPool.Open()
        try {
            $done = Start-TestRead 'Read-DhcpComputer' @('ord-01.demo.local', $script:Domains, 'demo.local', $script:Now.Date, $script:SpecsPath) $null
            Wait-Read $done
            $done.Problem | Should -BeNullOrEmpty
            $done.Result.Computer.DistinguishedName | Should -BeExactly 'CN=ORD-01,OU=Postes,DC=demo,DC=local'
            $done.Result.Computer.OSShort | Should -Not -BeNullOrEmpty
            $done = Start-TestRead 'Read-DhcpComputer' @('LAPTOP-3F9K2', $script:Domains, 'demo.local', $script:Now.Date, $script:SpecsPath) $null
            Wait-Read $done
            $done.Problem | Should -BeNullOrEmpty
            $done.Result.ContainsKey('Computer') | Should -BeTrue -Because 'an answer: AD has none'
            $done.Result.Computer | Should -BeNullOrEmpty
        }
        finally { $script:searchPool.Dispose(); $script:searchPool = $null }
    }
}

Describe 'The functions a background read calls are sent with it' {
    BeforeAll {
        # Every function defined in src (a nested one too), by name, with its parsed definitions: what a read may call.
        $script:SrcFunctions = @{}
        foreach ($file in Get-ChildItem -LiteralPath $script:RepereSource -Filter '*.ps1' -File) {
            $tree = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($definition in $tree.FindAll({ param($ast) $ast -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                if (-not $script:SrcFunctions.ContainsKey($definition.Name)) { $script:SrcFunctions[$definition.Name] = [System.Collections.Generic.List[object]]::new() }
                $script:SrcFunctions[$definition.Name].Add($definition)
            }
        }
        # Not listed on purpose: Tr (the language script every runspace gets), New-ResultRow (the row builder script that
        # Read-DhcpComputer's read is shipped with) and ConvertTo-FrenchError (which Start-BackgroundRead adds).
        $script:SentOtherwise = 'Tr', 'New-ResultRow', 'ConvertTo-FrenchError'

        function Get-UnlistedCall([string[]]$Listed) {
            # The functions of src that the listed ones call and that aren't listed (nor sent otherwise).
            foreach ($name in $Listed) {
                foreach ($definition in @($script:SrcFunctions[$name])) {
                    if (-not $definition) { continue }
                    foreach ($command in $definition.FindAll({ param($ast) $ast -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                        $called = $command.GetCommandName()
                        if ($called -and $script:SrcFunctions.ContainsKey($called) -and $called -notin $Listed -and $called -notin $script:SentOtherwise) { "$name calls $called" }
                    }
                }
            }
        }
    }

    It 'The DHCP reads: everything they call that src defines is in Get-DhcpReadFunction' {
        $list = @(Get-DhcpReadFunction)
        $list.Count | Should -BeGreaterThan 10
        @(Get-UnlistedCall $list | Select-Object -Unique) | Should -Be @()
    }

    It 'The lookup of a lease''s computer: Get-DhcpLookupName is all it calls, and what Open-DhcpComputer sends' {
        # Get-WindowsRelease is PCSpecs.ps1's, which it loads itself.
        @(Get-UnlistedCall 'Read-DhcpComputer', 'Get-DhcpLookupName' | Select-Object -Unique) | Should -Be @()
        @($script:SrcFunctions['Open-DhcpComputer'])[0].Extent.Text | Should -Match "-Command 'Read-DhcpComputer' -Functions 'Get-DhcpLookupName'"
    }

    It 'A computer''s DHCP read: the same, with Get-ComputerDhcpReadFunction' {
        $list = @(Get-ComputerDhcpReadFunction)
        $list | Should -Contain 'Resolve-ComputerDhcpAddress'
        @(Get-UnlistedCall $list | Select-Object -Unique) | Should -Be @()
    }

    It 'A name missing from a list is found' {
        $list = @(Get-DhcpReadFunction | Where-Object { $_ -ne 'Get-DhcpShortName' })
        @(Get-UnlistedCall $list) | Should -Contain 'ConvertTo-DhcpServer calls Get-DhcpShortName'
    }
}

Describe 'Loading the real DhcpServer module: natively first' {
    BeforeAll { $script:RealImportModule = Get-Command Import-Module -CommandType Cmdlet }
    BeforeEach {
        Reset-Dhcp
        Remove-Module FakeDhcp -Force -ErrorAction Ignore
        $script:DhcpModule = 'DhcpServer'
        $script:ImportCalls = [System.Collections.Generic.List[string]]::new()
    }
    AfterEach {
        Reset-Dhcp
        # By the command itself: the mocks below, still there, answer to its name.
        if (-not (Get-Module FakeDhcp)) { & $script:RealImportModule $script:FakeDhcpModule -Force -Global }
    }

    It 'Imports it with -SkipEditionCheck, once, and no more' {
        Mock Import-Module -ParameterFilter { -not $Force } { $script:ImportCalls.Add("skip=$($SkipEditionCheck.IsPresent)") }
        Import-DhcpModule
        @($script:ImportCalls) | Should -Be 'skip=True' -Because 'the compatibility session costs a powershell.exe and loses the errors'' codes'
    }

    It 'Imports it by name, the compatibility session, when the native import fails for another reason than the module being missing' {
        Mock Import-Module -ParameterFilter { -not $Force } {
            $script:ImportCalls.Add("skip=$($SkipEditionCheck.IsPresent)")
            if ($SkipEditionCheck) { throw [System.InvalidOperationException]::new('The module can''t load natively.') }
        }
        { Import-DhcpModule } | Should -Not -Throw
        @($script:ImportCalls) | Should -Be 'skip=True', 'skip=False'
    }

    It 'Doesn''t try again when the module isn''t there: the reason is the missing module''s' {
        Mock Import-Module -ParameterFilter { -not $Force } { $script:ImportCalls.Add("skip=$($SkipEditionCheck.IsPresent)"); throw [System.IO.FileNotFoundException]::new('x') }
        $failure = Get-Failure { Import-DhcpModule }
        @($script:ImportCalls) | Should -Be 'skip=True'
        Get-DhcpFailureReason $failure | Should -BeExactly 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP'
    }

    It 'A module that fails both ways says it won''t load, with the second error' {
        Mock Import-Module -ParameterFilter { -not $Force } { $script:ImportCalls.Add("skip=$($SkipEditionCheck.IsPresent)"); throw [System.InvalidOperationException]::new("Échec $($script:ImportCalls.Count). Suite.") }
        $failure = Get-Failure { Import-DhcpModule }
        @($script:ImportCalls) | Should -Be 'skip=True', 'skip=False'
        Get-DhcpFailureReason $failure | Should -BeExactly 'le module DhcpServer ne se charge pas : Échec 2'
    }

    It 'The fake module (with the fake AD) is a file, imported as it is' {
        $script:DhcpModule = $script:FakeDhcpModule
        Mock Import-Module -ParameterFilter { -not $Force } { $script:ImportCalls.Add("skip=$($SkipEditionCheck.IsPresent)") }
        Import-DhcpModule
        @($script:ImportCalls) | Should -Be 'skip=False'
    }
}

Describe 'What a failed call says, whatever the server wrote' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }

    It 'Any other error with a code starts with it: its first sentence follows' {
        $failure = [System.ComponentModel.Win32Exception]::new(1450, 'Quelque chose a échoué. La suite ne se lit pas.')
        Get-DhcpFailureReason $failure | Should -BeExactly 'erreur 1450 : Quelque chose a échoué'
        Get-DhcpFailureReason ([System.ComponentModel.Win32Exception]::new(1450, '')) | Should -BeExactly '1450' -Because 'no words, only the code'
        # A code that isn't one of a Win32's or the DHCP server's (the HRESULTs' range) isn't put before the words.
        Get-DhcpFailureReason ([System.ComponentModel.Win32Exception]::new(70000, 'Autre chose.')) | Should -BeExactly 'Autre chose'
    }

    It 'Its words are the server''s: control and format characters are shown as �, and they are cut short' {
        $mark = [string][char]0xFFFD
        $reason = Get-DhcpFailureReason ([System.InvalidOperationException]::new("Mauvais$([char]0x202E)nom$([char]0x07)ici."))
        $reason | Should -BeExactly "Mauvais$($mark)nom$($mark)ici"
        $long = Get-DhcpFailureReason ([System.InvalidOperationException]::new(('a' * 2000)))
        $long.Length | Should -BeLessOrEqual 150
        $long | Should -BeLike 'aaa*…'
        (Get-DhcpFailureReason ([System.ComponentModel.Win32Exception]::new(1450, ('b' * 2000)))).Length | Should -BeLessOrEqual 170
    }
}

Describe 'What a server wrote is shown neutralized and cut short, in every row' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }

    It 'A scope: its name, its description, its id and an unknown state' {
        $mark = [string][char]0xFFFD
        $scope = New-TestScope '10.0.1.0' "Postes$([char]0x202E)"
        $scope.Description = "RDC$([char]0x200B)" + ('x' * 1000)
        $row = ConvertTo-DhcpScopeRow $scope $null 's'
        $row.Name | Should -BeExactly "Postes$mark"
        $row.Description | Should -BeLike "RDC$mark*"
        $row.Description.Length | Should -BeLessOrEqual 255
        (Get-DhcpStateText "Inconnu$([char]0x202E)") | Should -BeExactly "Inconnu$mark"
        (Get-DhcpStateText ('z' * 500)).Length | Should -BeLessOrEqual 64
    }

    It 'A lease: its host name, its description and its client ID when it isn''t a MAC address' {
        $mark = [string][char]0xFFFD
        $lease = New-TestLease -HostName ("pc$([char]0x202E)" + ('n' * 600)) -ClientId "id$([char]0x200B)bizarre"
        $lease.Description = "note$([char]0x07)"
        $row = ConvertTo-DhcpLeaseRow $lease 's'
        $row.HostName | Should -BeLike "pc$mark*"
        $row.HostName.Length | Should -BeLessOrEqual 255
        $row.Description | Should -BeExactly "note$mark"
        $row.MAC | Should -BeExactly "ID$($mark)BIZARRE"
        $row.Text | Should -Not -Match '[\p{Cc}\p{Cf}]'
    }

    It 'A reservation: its name and its description' {
        $mark = [string][char]0xFFFD
        $reservation = [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.8.11'); ScopeId = [System.Net.IPAddress]::Parse('10.0.8.0'); ClientId = '00-17-c8-3a-5e-0b'; Name = 'IMP'; Description = "RDC$([char]0x202E)"; Type = 'Dhcp' }
        (ConvertTo-DhcpReservationRow $reservation 's').Description | Should -BeExactly "RDC$mark"
    }

    It 'A failover partner and a relationship''s name are neutralized in Read-DhcpServer' {
        $mark = [string][char]0xFFFD
        Mock Get-DhcpServerv4Failover { [pscustomobject]@{ Name = "pair$([char]0x202E)"; PartnerServer = "dhcp-02.demo.local$([char]0x200B)"; Mode = 'LoadBalance'; State = 'Normal'; ScopeId = @([System.Net.IPAddress]::Parse('10.0.1.0')) } }
        $read = Read-DhcpServer 'dhcp-01.demo.local'
        $read.Problem | Should -BeExactly ''
        $read.Failover[0].Partner | Should -BeExactly "dhcp-02.demo.local$mark"
        $read.Failover[0].Name | Should -BeExactly "pair$mark"
    }

    It 'A row that can''t be made is « réponse illisible du serveur », not an error that stops the read' {
        $broken = New-TestScope
        $broken.SubnetMask = 'pas un masque'
        Mock Get-DhcpServerv4Scope { $broken }
        $read = Read-DhcpServer 'dhcp-01.demo.local'
        $read.Problem | Should -BeExactly 'réponse illisible du serveur'
        @($read.Scopes).Count | Should -Be 0
        Mock Get-DhcpServerv4Reservation { }
        Mock Get-DhcpServerv4Lease { $lease = New-TestLease; $lease.LeaseExpiryTime = 'pas une date'; $lease }
        (Read-DhcpScope 'dhcp-01.demo.local' '10.0.1.0').Problem | Should -BeExactly 'réponse illisible du serveur'
    }
}

Describe 'The servers AD lists, and the names a lease has' {
    BeforeEach { Reset-Dhcp }
    AfterEach { Reset-Dhcp }

    It 'Only a dotted DNS name is a server: an address, a single label, a name with other characters or too long is left out' {
        $found = @(
            [pscustomobject]@{ DnsName = 'dhcp-01.demo.local'; IPAddress = '10.0.0.21' }
            [pscustomobject]@{ DnsName = '10.0.0.77'; IPAddress = '10.0.0.77' }
            [pscustomobject]@{ DnsName = '[::1]'; IPAddress = '::1' }
            [pscustomobject]@{ DnsName = 'DHCP-03'; IPAddress = '10.0.0.3' }
            [pscustomobject]@{ DnsName = 'dhcp 04.demo.local'; IPAddress = '10.0.0.4' }
            [pscustomobject]@{ DnsName = '\\evil\share.demo.local'; IPAddress = '10.0.0.5' }
            [pscustomobject]@{ DnsName = ('a' * 64) + '.demo.local'; IPAddress = '10.0.0.6' }
            [pscustomobject]@{ DnsName = (('a' * 60 + '.') * 5) + 'local'; IPAddress = '10.0.0.7' }
            [pscustomobject]@{ DnsName = "dhcp-08.demo.local`n"; IPAddress = '10.0.0.8' }
            [pscustomobject]@{ DnsName = 'dhcp-09.demo.local'; IPAddress = ('1' * 500) }
        )
        $servers = @(ConvertTo-DhcpServer $found)
        @($servers.Name) | Should -Be 'dhcp-01.demo.local', 'dhcp-08.demo.local', 'dhcp-09.demo.local'
        $servers[2].Address.Length | Should -BeLessOrEqual 45
    }

    It 'A lookup name is one line: a line break inside a name is not a name' {
        Get-DhcpLookupName "ord-01`nx" | Should -BeExactly ''
        Get-DhcpLookupName "ord-01.demo.local`nx" | Should -BeExactly ''
        Get-DhcpLookupName "ord-01`n" | Should -BeExactly 'ord-01'
        Get-DhcpLookupName 'ord-01' | Should -BeExactly 'ord-01'
    }

    It 'The DNS domain of a server: what follows its first label, none for an address or a bare name' {
        Get-DhcpHostDomain 'dhcp-nord.nord.demo.local' | Should -BeExactly 'nord.demo.local'
        Get-DhcpHostDomain 'DHCP-01.Demo.Local.' | Should -BeExactly 'demo.local'
        Get-DhcpHostDomain 'dhcp-01' | Should -BeExactly ''
        Get-DhcpHostDomain '10.0.0.21' | Should -BeExactly ''
        Get-DhcpHostDomain '' | Should -BeExactly ''
    }

    It 'A bare name is looked up in the DHCP server''s own domain first; a name with its domain is left as it is' {
        $lease = New-TestLease -HostName 'ORD-04'
        $row = ConvertTo-DhcpLeaseRow $lease 'dhcp-nord.nord.demo.local'
        $row.LookupName | Should -BeExactly 'ORD-04.nord.demo.local'
        $row.Name | Should -BeExactly 'ORD-04' -Because 'what the grid shows is what the server gave'
        Get-DhcpRowName $row | Should -BeExactly 'ORD-04.nord.demo.local'
        (ConvertTo-DhcpLeaseRow $lease 'dhcp-01').LookupName | Should -BeExactly 'ORD-04'
        (ConvertTo-DhcpLeaseRow $lease '10.0.0.21').LookupName | Should -BeExactly 'ORD-04'
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'ord-01.demo.local') 'dhcp-nord.nord.demo.local').LookupName | Should -BeExactly 'ord-01.demo.local'
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'BAD_ADDRESS' -State 'Declined') 'dhcp-nord.nord.demo.local').LookupName | Should -BeExactly ''
    }

    It 'A server whose DNS domain isn''t one of the forest''s leaves its bare names bare (this PC''s domain, by account)' {
        Get-DhcpHostDomain 'dhcp01.srv.example.com' | Should -BeExactly '' -Because 'Read-DhcpComputer would take ORD-04.srv.example.com as a strict name'
        (ConvertTo-DhcpLeaseRow (New-TestLease -HostName 'ORD-04') 'dhcp01.srv.example.com').LookupName | Should -BeExactly 'ORD-04'
        (Get-DhcpReadVariable).DhcpForestDomains | Should -Be @('demo.local', 'nord.demo.local') -Because 'a read''s runspace has no domainList'
        $script:DhcpForestDomains = @('srv.example.com')
        try {
            Get-DhcpHostDomain 'dhcp01.srv.example.com' | Should -BeExactly 'srv.example.com' -Because 'on a runspace, the forest is the variable the read was sent'
            Get-DhcpHostDomain 'dhcp-01.demo.local' | Should -BeExactly ''
        }
        finally { Remove-Variable -Name DhcpForestDomains -Scope Script }
    }

    It 'A scope whose id or mask isn''t an address holds no address, and is no error' {
        $good = [pscustomobject]@{ ScopeId = '10.0.1.0'; Mask = '255.255.255.0' }
        Test-DhcpInScope $good '10.0.1.5' | Should -BeTrue
        Test-DhcpInScope ([pscustomobject]@{ ScopeId = 'not an address'; Mask = '255.255.255.0' }) '10.0.1.5' | Should -BeFalse
        Test-DhcpInScope ([pscustomobject]@{ ScopeId = '10.0.1.0'; Mask = 'x' }) '10.0.1.5' | Should -BeFalse
        Test-DhcpInScope ([pscustomobject]@{ ScopeId = ''; Mask = '' }) '10.0.1.5' | Should -BeFalse
        Test-DhcpInScope ([pscustomobject]@{ ScopeId = '::1'; Mask = 'ffff::' }) '10.0.1.5' | Should -BeFalse
    }

    It 'The servers added: each once, in the order of the file, fast for a long list' {
        $script:SavedSettings = $script:SettingsPath
        $script:SettingsPath = Join-Path $TestDrive "$([guid]::NewGuid())\parametres.json"
        try {
            $names = 1..6000 | ForEach-Object { "dhcp-$($_ % 3000).demo.local" }
            Save-DhcpServerChoice $names | Should -BeTrue
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            $kept = @(Get-DhcpServerChoice)
            $watch.Stop()
            $kept.Count | Should -Be 3000
            $kept[0] | Should -BeExactly 'dhcp-1.demo.local'
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 5
        }
        finally { $script:SettingsPath = $script:SavedSettings; $script:UnreadableSettings.Remove('parametres.json') }
    }
}

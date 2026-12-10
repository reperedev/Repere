# The DHCP tab (DhcpPage.ps1), without Repère's window: what it decides with no window (the per-server queue of reads, what
# a box saves, the rail, a scope's figures, what a search finds, AD's names in the rows, what Actualiser reads again, why a
# grid is empty); the page built offscreen, with the controls the tests and the window name; and the page end to end on the
# DHCP runspaces with the fake DhcpServer module and the fake AD: the rail it makes, a scope read, a search, a box unticked,
# Actualiser, the hooks of the fake module.

# The fake servers are named in the calls on purpose: they are what the page asks about.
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
    $script:defaultDomain = 'demo.local'
    $script:showDomains = $true
    # The styles the page's XAML names (StaticResource), as Initialize-Theme gives them to the application.
    $app = [System.Windows.Application]::Current
    if (-not $app) { $app = [System.Windows.Application]::new() }
    if (-not $app.Resources.Contains('Field')) { $app.Resources = [System.Windows.Markup.XamlReader]::Parse($script:SharedResources) }

    # What the main script gives the page: its window, ConvertTo-Visibility, the toast, Show-Page, Show-ComputerDetail.
    $script:win = [System.Windows.Window]::new()
    $script:windowIcon = $null
    $script:Notices = [System.Collections.Generic.List[string]]::new()
    $script:Opened = [System.Collections.Generic.List[object]]::new()
    $script:PageShown = ''
    function ConvertTo-Visibility([bool]$Visible) { if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed } }
    function Show-ActionNotice([string]$Title, [string]$Text, [string]$Details) { $script:Notices.Add($Text) }
    function Show-Page([string]$Name) { $script:PageShown = $Name }
    function Show-ComputerDetail($Computer, $Owner, $Icon) { $script:Opened.Add($Computer) }
    function Open-ButtonMenu($Button) {}

    function Reset-DhcpPage {
        # As the tab is before its first read: the fake servers as they are by default, nothing kept (in the cache, in the
        # page, in parametres.json, which is a file of the test's own).
        foreach ($name in 'DENIED', 'UNREACHABLE', 'NOMODULE', 'DELAY', 'LOG') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
        Clear-DhcpCache
        $script:DhcpModuleFound = $false
        $script:fakeADModule = $script:FakeADFile
        $script:DhcpModule = $script:FakeDhcpModule
        $script:SettingsPath = Join-Path $TestDrive "$([guid]::NewGuid())\parametres.json"
        $script:Notices.Clear()
        $script:Opened.Clear()
        $page = $script:DhcpPage
        $page.Shown = $true; $page.Started = $false; $page.Mode = 'Leases'
        $page.ModuleProblem = ''; $page.ListProblem = ''; $page.ListReading = $false; $page.Servers = @(); $page.Unchecked = @()
        $page.Groups = @(); $page.Selected = $null; $page.Query = ''; $page.Typed = ''
        $page.Queue = New-DhcpQueue; $page.Epoch = 0; $page.Plan = @{}
        $page.ADCache = @{}; $page.ADPending.Clear(); $page.ADProblems = @()
        $page.ReadVersion = 0; $page.Model = $null; $page.ModelKey = ''; $page.RailKey = ''; $page.RailItems = @{}; $page.RailState = @{}
        $page.SearchMemo = @{ Query = ''; ByScope = @{} }
        $page.RowsAt = [datetime]::MinValue
        if ($page.RowTimer) { $page.RowTimer.Stop() }
        if ($page.Root) {
            $page.Root.FindName('dhcp_query').Clear()
            $page.Root.FindName('dhcp_filter').Clear()
            Set-DhcpMode 'Leases'
            Update-DhcpADNote
            # Clearing the boxes started the pauses before a search and a filter: not wanted.
            foreach ($timer in $page.SearchTimer, $page.FilterTimer) { $timer.Stop() }
            Update-PageColumn $page.Leases
            Update-PageColumn $page.Reservations
        }
        foreach ($grid in $page.Leases, $page.Reservations) { if ($grid.Rows) { $grid.Rows.Clear() } }
    }

    function Wait-DhcpPage([int]$Seconds = 60) {
        # Until nothing is being read or asked of AD (the timer of the real window does what this loop does).
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        do {
            Start-Sleep -Milliseconds 100
            Complete-BackgroundRead
        } while ($watch.Elapsed.TotalSeconds -lt $Seconds -and ($script:DhcpPage.ListReading -or @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count -or $script:DhcpPage.ADPending.Count -or $script:BackgroundReadList.Count))
        Start-Sleep -Milliseconds 100
        Complete-BackgroundRead
    }

    function New-TestLeaseRow([string]$Address, [string]$HostName, [string]$ClientId, [string]$State = 'Active', $Expires = $script:Now.AddDays(3), [string]$Server = 'dhcp-01.demo.local', [string]$ScopeName = 'Postes') {
        $lease = [pscustomobject]@{
            IPAddress = [System.Net.IPAddress]::Parse($Address); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = $ClientId; HostName = $HostName
            AddressState = $State; LeaseExpiryTime = $Expires; Description = $null
        }
        ConvertTo-DhcpLeaseRow $lease $Server $ScopeName $script:Now
    }

    function New-TestScopeRead([string]$Server, [string]$ScopeId, [object[]]$Leases = @(), [object[]]$Reservations = @(), [string]$Problem = '') {
        $read = New-DhcpScopeRead $Server $ScopeId $Problem
        $read.Leases = $Leases
        $read.Reservations = $Reservations
        $read
    }

    function New-TestScopeRow([string]$Server, [string]$Id, [string]$Name, [string]$Partner = '', [int]$Percent = 25, [bool]$Active = $true) {
        $row = ConvertTo-DhcpScopeRow ([pscustomobject]@{
                ScopeId = [System.Net.IPAddress]::Parse($Id); SubnetMask = [System.Net.IPAddress]::Parse('255.255.255.0'); Name = $Name; State = $(if ($Active) { 'Active' } else { 'InActive' })
                StartRange = [System.Net.IPAddress]::Parse(($Id -replace '\.0$', '.10')); EndRange = [System.Net.IPAddress]::Parse(($Id -replace '\.0$', '.209'))
                LeaseDuration = [timespan]::FromDays(8); Description = ''
            }) ([pscustomobject]@{ InUse = [uint32]$Percent; Free = [uint32](100 - $Percent); Reserved = [uint32]2; PercentageInUse = $Percent }) $Server $Partner
        $row
    }

    function New-TestGroup([string[]]$Servers, [object[]]$Scopes, [string]$Problem = '', [string[]]$Failed = @()) {
        [pscustomobject]@{
            Id = ($Servers -join '+'); Servers = $Servers; Label = (@($Servers | ForEach-Object { Get-DhcpShortName $_ }) -join ' ⇄ ')
            Sub = $(if ($Problem) { $Problem } elseif ($Servers.Count -gt 1) { 'basculement' } else { 'demo.local' }); Problem = $Problem; Failed = $Failed; Scopes = $Scopes
        }
    }
}

AfterAll {
    # The page's timers (the search's pause, the filter's) stopped: a later file's tests pump the dispatcher, which would tick them.
    foreach ($timer in $script:DhcpPage.SearchTimer, $script:DhcpPage.FilterTimer, $script:DhcpPage.RowTimer) { if ($timer) { $timer.Stop() } }
    # A tick already queued when its timer stopped still runs once the dispatcher is pumped, by whichever file does it next, in
    # its own state: it runs here, where the page is.
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
    foreach ($timer in $script:DhcpPage.SearchTimer, $script:DhcpPage.FilterTimer, $script:DhcpPage.RowTimer) { if ($timer) { $timer.Stop() } }
    foreach ($name in 'DENIED', 'UNREACHABLE', 'NOMODULE', 'DELAY', 'LOG') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
    Clear-DhcpCache
    Remove-Module FakeDhcp -Force -ErrorAction Ignore
    if ($script:DhcpReadPool) { $script:DhcpReadPool.Dispose(); $script:DhcpReadPool = $null }
}

Describe 'The queue of reads: one at a time for a server, the servers side by side' {
    BeforeEach { $script:Queue = New-DhcpQueue }

    It 'Starts the first read of each server, and no second one while it runs' {
        foreach ($id in 1..3) { $null = Add-DhcpQueueItem $script:Queue @{ Key = "scope|a|$id"; Target = 'a'; Why = 'Search' } }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|b|1'; Target = 'b'; Why = 'Search' }
        $first = @(Get-DhcpQueueStart $script:Queue)
        @($first | ForEach-Object Key) | Should -Be 'scope|a|1', 'scope|b|1'
        @(Get-DhcpQueueStart $script:Queue).Count | Should -Be 0 -Because 'both servers have a read running'
    }

    It 'Goes on in the order asked (first in, first out) as each read ends' {
        foreach ($id in 1..3) { $null = Add-DhcpQueueItem $script:Queue @{ Key = "scope|a|$id"; Target = 'a'; Why = 'Search' } }
        $order = foreach ($i in 1..3) {
            $item = @(Get-DhcpQueueStart $script:Queue)[0]
            $item.Key
            Complete-DhcpQueueItem $script:Queue $item
        }
        $order | Should -Be 'scope|a|1', 'scope|a|2', 'scope|a|3'
        @(Get-DhcpQueueBusy $script:Queue).Count | Should -Be 0
    }

    It 'Asks for the same read once, whether it waits or runs' {
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Search' } | Should -BeTrue
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' } | Should -BeFalse
        $item = @(Get-DhcpQueueStart $script:Queue)[0]
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' } | Should -BeFalse -Because 'it runs'
        Complete-DhcpQueueItem $script:Queue $item
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' } | Should -BeTrue -Because 'it is done: asked again, it is another read'
    }

    It '-Front puts a read before those waiting, and brings one that waits to the front' {
        foreach ($id in 1..3) { $null = Add-DhcpQueueItem $script:Queue @{ Key = "scope|a|$id"; Target = 'a'; Why = 'Search' } }
        $null = Get-DhcpQueueStart $script:Queue
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|9'; Target = 'a'; Why = 'Select' } -Front
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|3'; Target = 'a'; Why = 'Select' } -Front
        @($script:Queue.Servers['a'].Pending | ForEach-Object Key) | Should -Be 'scope|a|3', 'scope|a|9', 'scope|a|2'
    }

    It 'Asks nothing of a server unchecked meanwhile: its reads are dropped, not started' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a.demo.local|1'; Target = 'a.demo.local'; Why = 'Search' }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|b.demo.local|1'; Target = 'b.demo.local'; Why = 'Search' }
        $started = @(Get-DhcpQueueStart $script:Queue @('a.demo.local'))
        @($started | ForEach-Object Target) | Should -Be 'b.demo.local'
        $script:Queue.Wanted.Contains('scope|a.demo.local|1') | Should -BeFalse -Because 'it can be asked again once the server is checked'
    }

    It 'Clear-DhcpQueuePending drops the reads a search asked for and leaves the others and the running one' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|2'; Target = 'a'; Why = 'Search' }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|3'; Target = 'a'; Why = 'Search' }
        $running = @(Get-DhcpQueueStart $script:Queue)[0]
        Clear-DhcpQueuePending $script:Queue 'Search'
        @($script:Queue.Servers['a'].Pending).Count | Should -Be 0
        $script:Queue.Servers['a'].Running | Should -Be $running
        $script:Queue.Wanted.Contains('scope|a|2') | Should -BeFalse
    }

    It 'Complete-DhcpQueueItem -KeepWanted: a read that goes on with the partner is still wanted' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' }
        $item = @(Get-DhcpQueueStart $script:Queue)[0]
        Complete-DhcpQueueItem $script:Queue $item -KeepWanted
        $script:Queue.Wanted.Contains('scope|a|1') | Should -BeTrue
        $script:Queue.Servers['a'].Running | Should -BeNullOrEmpty
    }

    It 'Get-DhcpQueueBusy names the servers with a read running or waiting' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|b|1'; Target = 'b'; Why = 'Search' }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Search' }
        @(Get-DhcpQueueBusy $script:Queue) | Should -Be 'a', 'b'
        $null = Get-DhcpQueueStart $script:Queue
        @(Get-DhcpQueueBusy $script:Queue) | Should -Be 'a', 'b' -Because 'running counts'
    }
}

Describe 'The boxes: what is kept when a group is ticked or unticked' {
    It 'Unticking a pair keeps both servers unchecked, once each, lower case' {
        @(Get-DhcpUncheckedAfter @() @('DHCP-01.demo.local', 'dhcp-02.demo.local') $false) | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
    }

    It 'Ticking a group takes its servers off the list and leaves the others, even one AD no longer lists' {
        $kept = @(Get-DhcpUncheckedAfter @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'old.demo.local') @('dhcp-01.demo.local', 'dhcp-02.demo.local') $true)
        $kept | Should -Be 'old.demo.local'
    }

    It 'Ticking the last one gives an empty list, which is still a list' {
        $kept = @(Get-DhcpUncheckedAfter @('a.demo.local') @('a.demo.local') $true)
        $kept.Count | Should -Be 0
    }

    It 'Unticking twice adds nothing twice' {
        @(Get-DhcpUncheckedAfter @('a.demo.local') @('a.demo.local') $false) | Should -Be 'a.demo.local'
    }
}

Describe 'The rail' {
    BeforeAll {
        $script:Pair = New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @(
            (New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' 'dhcp-02.demo.local' 84),
            (New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités' 'dhcp-02.demo.local' 95),
            (New-TestScopeRow 'dhcp-01.demo.local' '10.0.9.0' 'Vieux' 'dhcp-02.demo.local' 0 $false))
        $script:Refused = New-TestGroup @('dhcp-03.demo.local') @() 'accès refusé (Utilisateurs DHCP)'
        $script:Nord = New-TestGroup @('dhcp-nord.nord.demo.local') @((New-TestScopeRow 'dhcp-nord.nord.demo.local' '10.0.2.0' 'Nord – Postes'))
        $script:Groups = @($script:Pair, $script:Refused, $script:Nord)
    }

    It 'Has a box for each group, checked unless its servers are unchecked' {
        $view = @(Get-DhcpRailView $script:Groups @('dhcp-nord.nord.demo.local'))
        @($view | ForEach-Object Label) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03', 'DHCP-NORD'
        @($view | ForEach-Object Checked) | Should -Be $true, $true, $false
    }

    It 'Lists the scopes of the groups checked, and none of those unchecked' {
        $view = @(Get-DhcpRailView $script:Groups @('dhcp-nord.nord.demo.local'))
        @($view[0].Scopes | ForEach-Object Name) | Should -Be 'Postes', 'Wi-Fi invités', 'Vieux'
        @($view[2].Scopes).Count | Should -Be 0
    }

    It 'Says what a group unchecked hides: its scopes, or that it is no longer asked when it could not be read' {
        $view = @(Get-DhcpRailView $script:Groups @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'))
        $view[0].Sub | Should -BeExactly 'masqué · 3 étendues'
        $view[1].Sub | Should -BeExactly 'masqué · plus interrogé'
        $view[2].Sub | Should -BeExactly 'masqué · 1 étendue'
    }

    It 'Shows the problem of a group checked in warn, and its Sub as it is otherwise' {
        $view = @(Get-DhcpRailView $script:Groups)
        $view[1].Sub | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        @($view | ForEach-Object Warn) | Should -Be $false, $true, $false
    }

    It 'Says the Failed servers of a group, a line each' {
        $group = New-TestGroup @('a.demo.local', 'b.demo.local') @((New-TestScopeRow 'a.demo.local' '10.0.1.0' 'Postes')) -Failed @('B : accès refusé')
        @((Get-DhcpRailView @($group))[0].Failed) | Should -Be 'B : accès refusé'
    }

    It 'Marks the scope chosen, but not during a search' {
        $key = Get-DhcpScopeKey $script:Pair.Scopes[1]
        $key | Should -BeExactly 'dhcp-01.demo.local|10.0.4.0'
        @((Get-DhcpRailView $script:Groups @() $key)[0].Scopes | ForEach-Object Selected) | Should -Be $false, $true, $false
        @((Get-DhcpRailView $script:Groups @() $key $true)[0].Scopes | ForEach-Object Selected) | Should -Be $false, $false, $false
    }

    It 'Gives each scope its percent, its prefix and whether it is on, and a full one is known by its percent' {
        $scopes = @((Get-DhcpRailView $script:Groups)[0].Scopes)
        @($scopes | ForEach-Object Percent) | Should -Be 84, 95, 0
        @($scopes | ForEach-Object Prefix) | Should -Be '10.0.1.0/24', '10.0.4.0/24', '10.0.9.0/24'
        @($scopes | ForEach-Object Active) | Should -Be $true, $true, $false
    }

    It 'During a search, counts hits, says which scopes are still to be read or failed, and dims those without a hit' {
        $postes = Get-DhcpScopeKey $script:Pair.Scopes[0]
        $wifi = Get-DhcpScopeKey $script:Pair.Scopes[1]
        $scopes = @((Get-DhcpRailView $script:Groups @() '' $true @{ $postes = 3; $wifi = 0 } @())[0].Scopes)
        @($scopes | ForEach-Object Badge) | Should -Be 'Hits', 'Hits', 'Waiting'
        @($scopes | ForEach-Object HitCount) | Should -Be 3, 0, 0
        @($scopes | ForEach-Object Dim) | Should -Be $false, $true, $false
        $failed = @((Get-DhcpRailView $script:Groups @() '' $true @{} @($postes))[0].Scopes)
        $failed[0].Badge | Should -Be 'Failed'
        $failed[0].Dim | Should -BeTrue
    }

    It 'Get-DhcpCheckedGroup: a group is checked while one of its servers is' {
        @(Get-DhcpCheckedGroup $script:Groups @('dhcp-01.demo.local')).Count | Should -Be 3
        @(Get-DhcpCheckedGroup $script:Groups @('dhcp-01.demo.local', 'dhcp-02.demo.local')).Count | Should -Be 2
    }
}

Describe 'The figures of a scope' {
    It 'Splits the bar into leases, reservations and what is free, and says the percent' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 50
        $scope.Reserved = 10; $scope.InUse = 40; $scope.Free = 50
        $strip = Get-DhcpStrip $scope
        $strip.Leases | Should -Be 40
        $strip.Reserved | Should -Be 10
        $strip.Free | Should -Be 50
        $strip.Total | Should -Be 100
        $strip.LeaseShare | Should -Be 0.4
        $strip.ReservedShare | Should -Be 0.1
        $strip.PercentText | Should -BeExactly '50 % utilisée'
    }

    It 'Does not divide by zero for a scope with no address' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Vide' '' 0
        $scope.InUse = 0; $scope.Free = 0; $scope.Reserved = 0
        (Get-DhcpStrip $scope).LeaseShare | Should -Be 0
    }

    It 'Format-DhcpCount: one or many, thousands apart' {
        Format-DhcpCount 1 '1 bail' '{0} baux' | Should -BeExactly '1 bail'
        Format-DhcpCount 0 '1 bail' '{0} baux' | Should -BeExactly '0 baux'
        (Format-DhcpCount 1234 '1 bail' '{0} baux') -replace '\s', '' | Should -BeExactly '1234baux'
    }

    It 'Join-DhcpName says names as a sentence' {
        Join-DhcpName @() | Should -BeExactly ''
        Join-DhcpName @('A') | Should -BeExactly 'A'
        Join-DhcpName @('A', 'B') | Should -BeExactly 'A et B'
        Join-DhcpName @('A', 'B', 'C') | Should -BeExactly 'A, B et C'
    }
}

Describe 'What a search finds in the scopes read' {
    BeforeAll {
        $postes = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $wifi = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $nord = New-TestScopeRow 'dhcp-nord.nord.demo.local' '10.0.2.0' 'Nord – Postes'
        $script:SearchGroups = @(
            (New-TestGroup @('dhcp-01.demo.local') @($postes, $wifi)),
            (New-TestGroup @('dhcp-nord.nord.demo.local') @($nord)))
        $res = ConvertTo-DhcpReservationRow ([pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.1.50'); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = '00-15-5d-0a-12-50'; Name = 'imprimante-1'; Description = '' }) 'dhcp-01.demo.local' 'Postes' $true
        $script:Reads = @{
            'dhcp-01.demo.local|10.0.1.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @(
                (New-TestLeaseRow '10.0.1.11' 'ord-01.demo.local' '00-15-5d-0a-12-01'),
                (New-TestLeaseRow '10.0.1.12' 'ord-02.demo.local' '00-15-5d-0a-12-02')) @($res)
            'dhcp-01.demo.local|10.0.4.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0' @(
                (New-TestLeaseRow '10.0.4.11' 'phone-ord-01' 'aa-bb-cc-00-11-22'))
        }
        $script:GetRead = { param($scope) $script:Reads[(Get-DhcpScopeKey $scope)] }
    }

    It 'Finds a name, an address, part of an address and a MAC fragment, in the rail''s order' {
        $result = Get-DhcpSearchResult $script:SearchGroups @() 'ord-01' $script:GetRead
        @($result.Leases | ForEach-Object IPAddress) | Should -Be '10.0.1.11', '10.0.4.11'
        @((Get-DhcpSearchResult $script:SearchGroups @() '10.0.1.12' $script:GetRead).Leases | ForEach-Object Name) | Should -Be 'ORD-02'
        @((Get-DhcpSearchResult $script:SearchGroups @() '0a:12:02' $script:GetRead).Leases | ForEach-Object Name) | Should -Be 'ORD-02'
        @((Get-DhcpSearchResult $script:SearchGroups @() 'aabb' $script:GetRead).Leases | ForEach-Object Name) | Should -Be 'PHONE-ORD-01'
    }

    It 'Counts the hits of each scope, for the leases and for the reservations apart' {
        $result = Get-DhcpSearchResult $script:SearchGroups @() 'ord-01' $script:GetRead
        $result.Hits.Leases['dhcp-01.demo.local|10.0.1.0'] | Should -Be 1
        $result.Hits.Leases['dhcp-01.demo.local|10.0.4.0'] | Should -Be 1
        $result.Hits.Reservations['dhcp-01.demo.local|10.0.1.0'] | Should -Be 0
        @((Get-DhcpSearchResult $script:SearchGroups @() 'imprimante' $script:GetRead).Reservations).Count | Should -Be 1
    }

    It 'Counts the scopes read of those searched, and leaves out the scope not read from the hits' {
        $result = Get-DhcpSearchResult $script:SearchGroups @() 'ord' $script:GetRead
        $result.Total | Should -Be 3
        $result.Read | Should -Be 2
        $result.Hits.Leases.ContainsKey('dhcp-nord.nord.demo.local|10.0.2.0') | Should -BeFalse
    }

    It 'Does not search the servers unchecked' {
        $result = Get-DhcpSearchResult $script:SearchGroups @('dhcp-01.demo.local') 'ord' $script:GetRead
        $result.Total | Should -Be 1
        $result.Read | Should -Be 0
        @($result.Leases).Count | Should -Be 0
    }

    It 'Says the scopes that failed, and finds nothing in them' {
        $failing = @{ 'dhcp-01.demo.local|10.0.1.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'délai dépassé' }
        $result = Get-DhcpSearchResult $script:SearchGroups @() 'ord' { param($scope) $failing[(Get-DhcpScopeKey $scope)] }
        $result.Failed | Should -Be 'dhcp-01.demo.local|10.0.1.0'
        $result.Read | Should -Be 1
    }

    It 'Finds every row when there is no text' {
        @((Get-DhcpSearchResult $script:SearchGroups @() '' $script:GetRead).Leases).Count | Should -Be 3
    }
}

Describe 'A search that grows is matched once per scope, and an exact address only looks where it can be' {
    BeforeAll {
        $script:A = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $script:B = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $script:C = New-TestScopeRow 'dhcp-01.demo.local' '10.0.8.0' 'Imprimantes'
        $script:MemoGroups = @((New-TestGroup @('dhcp-01.demo.local') @($script:A, $script:B, $script:C)))
        $script:MemoReads = @{
            'dhcp-01.demo.local|10.0.1.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.11' 'ord-01' '00-15-5d-0a-12-01'), (New-TestLeaseRow '10.0.1.12' 'ord-02' '00-15-5d-0a-12-02'))
            'dhcp-01.demo.local|10.0.4.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0' @((New-TestLeaseRow '10.0.4.11' 'ord-77' 'aa-bb-cc-00-11-22'))
        }
        $script:MemoGetRead = { param($scope) $script:MemoReads[(Get-DhcpScopeKey $scope)] }
    }

    It 'Matches the rows of a scope already read once, not again when another scope arrives' {
        $script:MatchCalls = 0
        Mock Test-DhcpMatch { $script:MatchCalls++; $Row.SearchText.Contains(([string]$Text).Trim().ToLowerInvariant()) }
        $memo = @{ Query = 'ord'; ByScope = @{} }
        $first = Get-DhcpSearchResult $script:MemoGroups @() 'ord' $script:MemoGetRead $memo
        $first.Leases.Count | Should -Be 3
        $afterFirst = $script:MatchCalls
        $afterFirst | Should -Be 3 -Because 'three leases, matched for the leases, and no reservation'
        # One more scope is read: only its rows are matched.
        $script:MemoReads['dhcp-01.demo.local|10.0.8.0'] = New-TestScopeRead 'dhcp-01.demo.local' '10.0.8.0' @((New-TestLeaseRow '10.0.8.5' 'imprimante-1' '00-15-5d-0a-12-99'), (New-TestLeaseRow '10.0.8.6' 'ord-99' '00-15-5d-0a-12-98'))
        try {
            $second = Get-DhcpSearchResult $script:MemoGroups @() 'ord' $script:MemoGetRead $memo
            $script:MatchCalls - $afterFirst | Should -Be 2 -Because 'only the new scope''s two rows'
            $second.Leases.Count | Should -Be 4
            @($second.Leases | ForEach-Object IPAddress) | Should -Be '10.0.1.11', '10.0.1.12', '10.0.4.11', '10.0.8.6' -Because 'still in the rail''s order'
            $second.Read | Should -Be 3
        }
        finally { $script:MemoReads.Remove('dhcp-01.demo.local|10.0.8.0') }
    }

    It 'Matches a scope again when its read is another one (Actualiser), and everything when the text changes' {
        $script:MatchCalls = 0
        Mock Test-DhcpMatch { $script:MatchCalls++; $Row.SearchText.Contains(([string]$Text).Trim().ToLowerInvariant()) }
        $memo = @{ Query = 'ord'; ByScope = @{} }
        $null = Get-DhcpSearchResult $script:MemoGroups @() 'ord' $script:MemoGetRead $memo
        $script:MatchCalls = 0
        $null = Get-DhcpSearchResult $script:MemoGroups @() 'ord' $script:MemoGetRead $memo
        $script:MatchCalls | Should -Be 0
        $old = $script:MemoReads['dhcp-01.demo.local|10.0.4.0']
        $script:MemoReads['dhcp-01.demo.local|10.0.4.0'] = New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0' @($old.Leases)
        try {
            $null = Get-DhcpSearchResult $script:MemoGroups @() 'ord' $script:MemoGetRead $memo
            $script:MatchCalls | Should -Be 1
            $script:MatchCalls = 0
            $null = Get-DhcpSearchResult $script:MemoGroups @() 'ord-0' $script:MemoGetRead $memo
            $script:MatchCalls | Should -Be 3 -Because 'a memo made for another text is not used'
        }
        finally { $script:MemoReads['dhcp-01.demo.local|10.0.4.0'] = $old }
    }

    It 'Test-DhcpSearchScope: a full address belongs to the scope that holds it, any other text to every scope' {
        Test-DhcpSearchScope $script:A '10.0.1.200' | Should -BeTrue
        Test-DhcpSearchScope $script:B '10.0.1.200' | Should -BeFalse
        Test-DhcpSearchScope $script:B ' 10.0.4.7 ' | Should -BeTrue -Because 'the text is trimmed'
        foreach ($text in 'ord', '10.0.1', '10.0.1.', '10.0', '0a:12:01', '10.0.1.300', '10.1', '::1') { Test-DhcpSearchScope $script:B $text | Should -BeTrue -Because "'$text' is looked for everywhere" }
    }

    It 'Counts only the scopes that can hold the address, as read and as total' {
        $result = Get-DhcpSearchResult $script:MemoGroups @() '10.0.4.11' $script:MemoGetRead
        $result.Total | Should -Be 1
        $result.Read | Should -Be 1
        @($result.Leases | ForEach-Object IPAddress) | Should -Be '10.0.4.11'
        $result.Hits.Leases.ContainsKey('dhcp-01.demo.local|10.0.1.0') | Should -BeFalse
        $none = Get-DhcpSearchResult $script:MemoGroups @() '10.9.9.9' $script:MemoGetRead
        $none.Total | Should -Be 0
    }

    It 'Shows the scopes left out dimmed, with their percent, no hits and no « … »' {
        $view = @(Get-DhcpRailView $script:MemoGroups @() '' $true @{ 'dhcp-01.demo.local|10.0.4.0' = 1 } @() '10.0.4.11')
        $scopes = @($view[0].Scopes)
        @($scopes | ForEach-Object Badge) | Should -Be 'Count', 'Hits', 'Count'
        @($scopes | ForEach-Object Dim) | Should -Be $true, $false, $true
        $name = @(Get-DhcpRailView $script:MemoGroups @() '' $true @{} @() 'ord')[0].Scopes
        @($name | ForEach-Object Badge) | Should -Be 'Waiting', 'Waiting', 'Waiting'
    }
}

Describe 'The rail is built once and updated in place' {
    BeforeAll {
        $script:RailHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:RailHost }
        $script:Root = $script:DhcpPage.Root
        function Get-RailButton { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { foreach ($child in $_.Children) { if ($child -is [System.Windows.Controls.Button]) { $child } } }) }
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Keeps the buttons when only the hits and the scope chosen change, and shows the new values' {
        $page = $script:DhcpPage
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 40
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités' '' 95
        $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' })
        $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($a, $b)))
        $page.Selected = Get-DhcpScopeKey $a
        Update-DhcpRail
        $first = @(Get-RailButton)
        $first.Count | Should -Be 2
        $first[0].FindName('scope_count').Text | Should -Be '40 %'
        $first[1].FindName('scope_count').Text | Should -Be '95 %'
        $first[0].Opacity | Should -Be 1
        # A search: hits, Wi-Fi dimmed, and the other scope chosen.
        $page.Query = 'zzz'
        $page.SearchMemo = @{ Query = 'zzz'; ByScope = @{} }
        $page.ReadVersion++
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.11' 'zzz-01' '00-15-5d-0a-12-01')))
        Update-DhcpRail
        $second = @(Get-RailButton)
        [object]::ReferenceEquals($second[0], $first[0]) | Should -BeTrue
        [object]::ReferenceEquals($second[1], $first[1]) | Should -BeTrue
        $second[0].FindName('scope_hits').Visibility | Should -Be 'Visible'
        $second[0].FindName('scope_hits_text').Text | Should -Be '1'
        $second[1].FindName('scope_count').Text | Should -Be ([string][char]0x2026)
        # The search ends, the other scope is chosen.
        $page.Query = ''
        $page.Selected = Get-DhcpScopeKey $b
        $page.ReadVersion++
        Update-DhcpRail
        $third = @(Get-RailButton)
        [object]::ReferenceEquals($third[1], $first[1]) | Should -BeTrue
        $third[0].FindName('scope_hits').Visibility | Should -Be 'Collapsed'
        $third[0].FindName('scope_count').Text | Should -Be '40 %'
        $third[0].Opacity | Should -Be 1
        $page.RailState[(Get-DhcpScopeKey $b)] | Should -Match '^True\|' -Because 'the scope chosen is the one marked'
        $page.RailState[(Get-DhcpScopeKey $a)] | Should -Match '^False\|'
    }

    It 'Builds it again when the structure changes: a scope more, a group unticked, a name' {
        $page = $script:DhcpPage
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' })
        $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($a)))
        Update-DhcpRail
        $one = @(Get-RailButton)
        $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($a, $b)))
        Update-DhcpRail
        $two = @(Get-RailButton)
        $two.Count | Should -Be 2
        [object]::ReferenceEquals($two[0], $one[0]) | Should -BeFalse -Because 'the blocks were built again'
        $page.Unchecked = @('dhcp-01.demo.local')
        Update-DhcpRail
        @(Get-RailButton).Count | Should -Be 0
    }
}

Describe 'Baux and Réservations keep their own filtering up to date, and what Actualiser forgets' {
    BeforeAll {
        $script:ModeHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:ModeHost }
        $script:Root = $script:DhcpPage.Root
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $state.ImportPSModule($script:FakeADFile)
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2, $state, $Host)
        $script:searchPool.Open()
    }
    AfterAll { $script:searchPool.Dispose(); $script:searchPool = $null }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Refreshes the filter of the grid that comes on show, which the box set while it was hidden' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpMode 'Reservations'
        @($script:DhcpPage.Reservations.View).Count | Should -Be 1
        Set-DhcpMode 'Leases'
        $script:Root.FindName('dhcp_filter').Text = 'zzz-rien'
        @($script:DhcpPage.Leases.View).Count | Should -Be 0
        Set-DhcpMode 'Reservations'
        @($script:DhcpPage.Reservations.View).Count | Should -Be 0 -Because 'the reservations were filtered by what was typed on Baux'
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Rien ne correspond au filtre.'
        $script:Root.FindName('dhcp_filter').Text = ''
    }

    It 'Actualiser looks for the DhcpServer module again at once, and forgets what the search matched' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpModuleCheckedAt = [datetime]::Now
        $script:DhcpPage.SearchMemo = @{ Query = 'ord'; ByScope = @{ 'x|y' = @{} } }
        Invoke-DhcpRefresh
        $script:DhcpModuleCheckedAt | Should -Be ([datetime]::MinValue)
        $script:DhcpPage.SearchMemo.ByScope.Count | Should -Be 0
        Wait-DhcpPage
    }

    It 'An exact address reads only the scope that can hold it, and a name reads them all' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = '10.0.12.5'
        Start-DhcpSearch
        Wait-DhcpPage
        $cached = @(Get-DhcpCachedScopeId 'dhcp-01.demo.local' | Sort-Object)
        $cached | Should -Contain '10.0.12.0'
        $cached | Should -Not -Contain '10.0.4.0'
        $cached | Should -Not -Contain '10.0.8.0'
        $script:Root.FindName('dhcp_count').Text | Should -Match 'étendues lues : 1 sur 1$'
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        Wait-DhcpPage
        $all = @($script:DhcpPage.Groups | ForEach-Object { $_.Scopes } | ForEach-Object { Get-DhcpScopeKey $_ })
        foreach ($key in $all) { $server, $id = $key -split '\|'; Get-DhcpScopeCache $server $id | Should -Not -BeNullOrEmpty -Because "$key is read for a name" }
    }

    It 'Going from a name to an exact address drops what the name still had to read' {
        Enter-DhcpPage
        Wait-DhcpPage
        Clear-DhcpCache
        $script:DhcpPage.Selected = $null
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        $pending = @($script:DhcpPage.Queue.Servers.Values | ForEach-Object { $_.Pending } | Where-Object { $_ })
        $pending.Count | Should -BeGreaterThan 0 -Because 'a name waits to read the other scopes'
        $script:Root.FindName('dhcp_query').Text = '10.0.12.5'
        Start-DhcpSearch
        $keys = @($script:DhcpPage.Queue.Servers.Values | ForEach-Object { $_.Pending } | Where-Object { $_ } | ForEach-Object { $_.Key })
        @($keys | Where-Object { $_ -notmatch '10\.0\.12\.0' }).Count | Should -Be 0 -Because "only the scope that holds the address is still to read: $($keys -join ', ')"
        $script:Root.FindName('dhcp_query').Text = ''
        Start-DhcpSearch
        Wait-DhcpPage
    }

    It 'One character is not a search: the scope stays, nothing is queued, the count says why' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = '1'
        Start-DhcpSearch
        $script:DhcpPage.Query | Should -Be ''
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
        $script:Root.FindName('dhcp_count').Text | Should -Match 'Au moins 2 caractères pour chercher$'
        # Entrée does the same.
        Start-DhcpSearch
        $script:DhcpPage.Query | Should -Be ''
        $script:Root.FindName('dhcp_count').Text | Should -Match 'Au moins 2 caractères pour chercher$'
        $script:Root.FindName('dhcp_query').Text = ''
        Start-DhcpSearch
        $script:Root.FindName('dhcp_count').Text | Should -Not -Match 'Au moins'
    }

    It 'Two characters search, and going back to one ends the search and drops what it still had to read' {
        Enter-DhcpPage
        Wait-DhcpPage
        Clear-DhcpCache
        $script:DhcpPage.Selected = $null
        $script:Root.FindName('dhcp_query').Text = '10'
        Start-DhcpSearch
        $script:DhcpPage.Query | Should -Be '10'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Résultats pour « 10 »'
        $script:Root.FindName('dhcp_count').Text | Should -Not -Match 'Au moins'
        $pending = @($script:DhcpPage.Queue.Servers.Values | ForEach-Object { $_.Pending } | Where-Object { $_ -and $_.Why -eq 'Search' })
        $pending.Count | Should -BeGreaterThan 0
        $script:Root.FindName('dhcp_query').Text = '1'
        Start-DhcpSearch
        $script:DhcpPage.Query | Should -Be ''
        @($script:DhcpPage.Queue.Servers.Values | ForEach-Object { $_.Pending } | Where-Object { $_ -and $_.Why -eq 'Search' }).Count | Should -Be 0
        $script:Root.FindName('dhcp_title').Text | Should -Not -Match '^Résultats'
        $script:Root.FindName('dhcp_query').Text = ''
        Start-DhcpSearch
        Wait-DhcpPage
    }
}

Describe 'The grid''s rows during a search: at most once a second, at once otherwise' {
    BeforeAll {
        $script:RowHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:RowHost }
        $script:Root = $script:DhcpPage.Root
        function Set-TestRowSearch([int]$ScopeCount) {
            # A search for « ord » over $ScopeCount scopes, none read: the page's state set by hand, the tab not shown (so that
            # nothing is asked of the servers), the rows' replacements counted (Set-DhcpRow itself is mocked by the test).
            $page = $script:DhcpPage
            $scopes = @(1..$ScopeCount | ForEach-Object { New-TestScopeRow 'dhcp-01.demo.local' "10.0.$($_).0" "Etendue-$_" })
            $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' })
            $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') $scopes))
            $page.Shown = $false
            $page.Query = 'ord'
            $page.SearchMemo = @{ Query = 'ord'; ByScope = @{} }
            $script:RowSets = 0
            $scopes
        }
        function Add-TestArrival($Scope) {
            # What a scope's read does when it ends: cached, the rail's groups and the view told.
            $id = "$($Scope.ScopeId)"
            $reservation = ConvertTo-DhcpReservationRow ([pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse(($id -replace '\.0$', '.50')); ScopeId = [System.Net.IPAddress]::Parse($id); ClientId = '00-15-5d-0a-12-50'; Name = "ord-res-$id"; Description = '' }) $Scope.Server $Scope.Name $true
            Set-DhcpScopeCache (New-TestScopeRead $Scope.Server $id @((New-TestLeaseRow ($id -replace '\.0$', '.11') "ord-$id" '00-15-5d-0a-12-01')) @($reservation))
            $script:DhcpPage.ReadVersion++
            Update-DhcpGrid
        }
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Test-DhcpRowRedraw: always outside a search, once a second during one' {
        $now = [datetime]'2026-12-10 12:00:00'
        Test-DhcpRowRedraw $now $now $false | Should -BeTrue
        Test-DhcpRowRedraw $now $now.AddMilliseconds(10) $false | Should -BeTrue
        Test-DhcpRowRedraw $now $now.AddMilliseconds(999) $true | Should -BeFalse
        Test-DhcpRowRedraw $now $now.AddMilliseconds(1000) $true | Should -BeTrue
        Test-DhcpRowRedraw ([datetime]::MinValue) $now $true | Should -BeTrue -Because 'the first redraw, or one asked for by the user'
    }

    It 'Three arrivals within a second replace the rows once, and the timer brings the rest' {
        Mock Set-DhcpRow { $script:RowSets++ }
        $scopes = Set-TestRowSearch 4
        Add-TestArrival $scopes[0]
        $script:RowSets | Should -Be 1
        Add-TestArrival $scopes[1]
        Add-TestArrival $scopes[2]
        $script:RowSets | Should -Be 1 -Because 'the rows were replaced a moment ago and the search goes on'
        $script:DhcpPage.RowTimer.IsEnabled | Should -BeTrue
        # The rail and the count follow each arrival.
        $script:Root.FindName('dhcp_count').Text | Should -Match 'étendues lues : 3 sur 4$'
        Update-DhcpRowLate
        $script:RowSets | Should -Be 2
        $script:DhcpPage.RowTimer.IsEnabled | Should -BeFalse
    }

    It 'The last arrival replaces the rows at once' {
        Mock Set-DhcpRow { $script:RowSets++ }
        $scopes = Set-TestRowSearch 3
        Add-TestArrival $scopes[0]
        Add-TestArrival $scopes[1]
        $script:RowSets | Should -Be 1
        Add-TestArrival $scopes[2]
        $script:RowSets | Should -Be 2
        $script:DhcpPage.RowTimer.IsEnabled | Should -BeFalse
    }

    It 'A new query replaces the rows at once, whatever came a moment ago' {
        Mock Set-DhcpRow { $script:RowSets++ }
        $scopes = Set-TestRowSearch 4
        Add-TestArrival $scopes[0]
        Add-TestArrival $scopes[1]
        $script:RowSets | Should -Be 1
        $script:Root.FindName('dhcp_query').Text = 'ord-1'
        Start-DhcpSearch
        $script:RowSets | Should -Be 2
        $script:DhcpPage.SearchTimer.Stop()
    }

    It 'Baux and Réservations replace the rows at once too' {
        Mock Set-DhcpRow { $script:RowSets++ }
        $scopes = Set-TestRowSearch 4
        Add-TestArrival $scopes[0]
        Add-TestArrival $scopes[1]
        $script:RowSets | Should -Be 1
        Add-TestArrival $scopes[2]
        Set-DhcpMode 'Reservations'
        $script:RowSets | Should -Be 2 -Because 'the reservations of the scopes read so far'
    }

    It 'Outside a search, the read of a scope replaces the rows at once, as before' {
        Mock Set-DhcpRow { $script:RowSets++ }
        $scopes = Set-TestRowSearch 2
        $page = $script:DhcpPage
        $page.Query = ''
        $page.Selected = Get-DhcpScopeKey $scopes[0]
        Add-TestArrival $scopes[0]
        $script:RowSets | Should -Be 1
        $page.Selected = Get-DhcpScopeKey $scopes[1]
        Add-TestArrival $scopes[1]
        $script:RowSets | Should -Be 2
        $page.RowTimer.IsEnabled | Should -BeFalse
    }
}

Describe 'AD''s names in the rows' {
    BeforeEach { $script:Rows = @((New-TestLeaseRow '10.0.1.11' 'ord-01.demo.local' '00-15-5d-0a-12-01'), (New-TestLeaseRow '10.0.1.12' 'ORD-01' '00-15-5d-0a-12-02'), (New-TestLeaseRow '10.0.1.13' '' '00-15-5d-0a-12-03'), (New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04')) }

    It 'Asks for each name once whatever its case, and never for a lease with no name' {
        $names = @(Get-DhcpADName $script:Rows @{} ([System.Collections.Generic.HashSet[string]]::new()))
        $names.Count | Should -Be 3 -Because 'ord-01.demo.local and ORD-01 are two names to AD'
        $names | Should -Contain 'ord-04'
    }

    It 'Leaves out the names AD answered and those it is being asked' {
        $pending = [System.Collections.Generic.HashSet[string]]::new()
        $null = $pending.Add('ord-04')
        $names = @(Get-DhcpADName $script:Rows @{ 'ord-01' = @{} } $pending)
        $names | Should -Be 'ord-01.demo.local'
    }

    It 'Fills the rows from the answers, in the Text the filters read too, and says how many' {
        $cache = @{ 'ord-01.demo.local' = [pscustomobject]@{ Name = 'ord-01.demo.local'; ADKind = 'Found'; ADText = 'Postes › Accueil'; ADComputer = [pscustomobject]@{ Name = 'ORD-01' } } }
        foreach ($row in $script:Rows) { Initialize-DhcpRow $row }
        Set-DhcpADMatch $script:Rows $cache | Should -Be 1
        $script:Rows[0].ADKind | Should -Be 'Found'
        $script:Rows[0].ADText | Should -Be 'Postes › Accueil'
        $script:Rows[0].ADComputer.Name | Should -Be 'ORD-01'
        $script:Rows[0].Text | Should -Match 'postes › accueil'
        $script:Rows[1].ADKind | Should -Be '' -Because 'its name is not the one answered'
    }

    It 'Does not touch a row already looked up, nor one with no name to look up' {
        $script:Rows[0].ADKind = 'Absent'
        $script:Rows[0].ADText = 'Absent d''AD'
        $cache = @{ 'ord-01.demo.local' = [pscustomobject]@{ Name = 'x'; ADKind = 'Found'; ADText = 'ailleurs'; ADComputer = $null } }
        Set-DhcpADMatch $script:Rows $cache | Should -Be 0
        $script:Rows[0].ADText | Should -Be 'Absent d''AD'
        $script:Rows[2].ADKind | Should -Be 'None'
    }

    It 'Initialize-DhcpRow gives a row the Text the filters read, once, and Late and Never for the Expire column' {
        $past = New-TestLeaseRow '10.0.1.20' 'vieux' '00-15-5d-0a-12-20' 'Expired' $script:Now.AddDays(-30)
        $never = New-TestLeaseRow '10.0.1.21' 'fixe' '00-15-5d-0a-12-21' 'ActiveReservation' $null
        $future = New-TestLeaseRow '10.0.1.22' 'ok' '00-15-5d-0a-12-22' 'Active' ([datetime]::Now.AddDays(3))
        foreach ($row in $past, $never, $future) { Initialize-DhcpRow $row }
        $past.Late | Should -BeTrue
        $past.Never | Should -BeFalse
        $never.Never | Should -BeTrue
        $never.Late | Should -BeFalse
        $future.Late | Should -BeFalse
        $past.Text | Should -Match 'vieux'
        $past.Text | Should -Match '00155d0a1220' -Because 'the MAC without separators is found too'
        $text = $past.Text
        Initialize-DhcpRow $past
        $past.Text | Should -BeExactly $text
    }
}

Describe 'What Actualiser reads again' {
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Lists the scopes whose leases were read, of the servers checked, before the cache is cleared' {
        $servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }, [pscustomobject]@{ Name = 'dhcp-02.demo.local' }, [pscustomobject]@{ Name = 'dhcp-nord.nord.demo.local' })
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0')
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0')
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-nord.nord.demo.local' '10.0.2.0')
        $plan = Get-DhcpRefreshPlan $servers @('dhcp-nord.nord.demo.local')
        @($plan.Keys | Sort-Object) | Should -Be 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.4.0'
    }

    It 'Lists nothing when nothing was read' {
        (Get-DhcpRefreshPlan @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }) @()).Count | Should -Be 0
    }
}

Describe 'Why the grid is empty' {
    BeforeAll {
        function New-EmptyState([hashtable]$Change) {
            $state = @{ Mode = 'Leases'; Searching = $false; Query = ''; Names = @('DHCP-01', 'DHCP-02'); Scope = $null; Read = $null; Filtered = $false; Waiting = $false; Checked = $true }
            foreach ($key in $Change.Keys) { $state[$key] = $Change[$key] }
            [pscustomobject]$state
        }
        $script:Scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
    }

    It 'Says nothing is checked before anything else' {
        Get-DhcpEmptyText (New-EmptyState @{ Checked = $false; Filtered = $true }) | Should -BeExactly 'Aucun serveur coché : cochez-en un à gauche.'
    }

    It 'Says the filter hides every row' {
        Get-DhcpEmptyText (New-EmptyState @{ Filtered = $true; Scope = $script:Scope }) | Should -BeExactly 'Rien ne correspond au filtre.'
    }

    It 'Says what a search found nothing of, in the servers it looked in, once it has read them all' {
        $state = @{ Searching = $true; Query = 'xyz' }
        Get-DhcpEmptyText (New-EmptyState $state) | Should -BeExactly 'Aucun bail ne contient « xyz » sur DHCP-01 et DHCP-02.'
        Get-DhcpEmptyText (New-EmptyState ($state + @{ Mode = 'Reservations' })) | Should -BeExactly 'Aucune réservation ne contient « xyz » sur DHCP-01 et DHCP-02.'
        Get-DhcpEmptyText (New-EmptyState ($state + @{ Waiting = $true })) | Should -BeExactly 'Recherche dans les étendues…'
    }

    It 'Says a scope is being read, could not be read, is off, or holds nothing' {
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $script:Scope }) | Should -BeExactly 'Lecture de l''étendue…'
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $script:Scope; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'accès refusé') }) | Should -BeExactly 'Étendue illisible : accès refusé'
        $off = New-TestScopeRow 'dhcp-01.demo.local' '10.0.9.0' 'Vieux' '' 0 $false
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $off; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.9.0') }) | Should -BeExactly 'Étendue désactivée : elle ne donne pas d''adresses.'
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $script:Scope; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') }) | Should -BeExactly 'Aucun bail dans cette étendue.'
        Get-DhcpEmptyText (New-EmptyState @{ Mode = 'Reservations'; Scope = $script:Scope; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') }) | Should -BeExactly 'Aucune réservation dans cette étendue.'
    }
}

Describe 'The page built offscreen' {
    BeforeAll {
        $script:PageHost = [System.Windows.Controls.ContentControl]::new()
        Initialize-DhcpPage $script:PageHost
        $script:Root = $script:DhcpPage.Root
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Has the controls the window, the keys and the UI tests name' -ForEach @(
        'dhcp_main', 'dhcp_message', 'dhcp_message_text', 'dhcp_message_refresh', 'dhcp_query', 'dhcp_query_clear', 'dhcp_rail', 'dhcp_rail_footer', 'dhcp_refresh',
        'dhcp_title', 'dhcp_subtitle', 'dhcp_selection', 'dhcp_strip', 'dhcp_strip_leases', 'dhcp_strip_reserved', 'dhcp_strip_free', 'dhcp_strip_percent',
        'dhcp_mode_leases', 'dhcp_mode_reservations', 'dhcp_open', 'dhcp_copy', 'dhcp_export', 'dhcp_columns', 'dhcpr_columns', 'dhcp_column_filters', 'dhcpr_column_filters',
        'dhcp_filter', 'dhcp_grid', 'dhcpr_grid', 'dhcp_empty', 'dhcp_empty_text', 'dhcp_count', 'dhcp_time', 'dhcpr_time', 'dhcp_ad_note',
        'dhcp_menu_open', 'dhcp_menu_copy_ip', 'dhcp_menu_copy_mac', 'dhcp_menu_copy_name', 'dhcp_menu_copy_rows',
        'dhcpr_menu_open', 'dhcpr_menu_copy_ip', 'dhcpr_menu_copy_mac', 'dhcpr_menu_copy_name', 'dhcpr_menu_copy_rows'
    ) { $script:Root.FindName($_) | Should -Not -BeNullOrEmpty -Because "$_ is named in the page" }

    It 'Puts the page in its host, as the other pages do' {
        $script:PageHost.Content | Should -Be $script:Root
    }

    It 'Has the leases'' columns, Serveur and Étendue and the hidden ones apart' {
        $headers = @($script:Root.FindName('dhcp_grid').Columns | ForEach-Object { [string]$_.Header })
        $headers | Should -Be 'État', 'Nom', 'Adresse IP', 'Adresse MAC', 'Expire', "Nom d'hôte", 'Description', 'Emplacement AD', 'Serveur', 'Étendue'
        $keys = $script:DhcpPage.Leases.Columns.ByKey.Keys
        @($keys) | Should -Be 'StateText', 'Name', 'AddressKey', 'MacKey', 'Expires', 'HostName', 'Description', 'ADText', 'Server', 'ScopeName'
        $shown = @($script:DhcpPage.Leases.Columns.Shown.Keys | Where-Object { $script:DhcpPage.Leases.Columns.Shown[$_] } | Sort-Object)
        $shown | Should -Be 'AddressKey', 'ADText', 'Expires', 'MacKey', 'Name', 'StateText' -Because 'AD is shown by default, the rest on request'
    }

    It 'Has the reservations'' columns' {
        $headers = @($script:Root.FindName('dhcpr_grid').Columns | ForEach-Object { [string]$_.Header })
        $headers | Should -Be 'État', 'Nom', 'Adresse IP', 'Adresse MAC', 'Description', 'Emplacement AD', 'Serveur', 'Étendue'
        $shown = @($script:DhcpPage.Reservations.Columns.Shown.Keys | Where-Object { $script:DhcpPage.Reservations.Columns.Shown[$_] } | Sort-Object)
        $shown | Should -Be 'AddressKey', 'ADText', 'Description', 'MacKey', 'Name', 'StateText'
    }

    It 'Sorts the addresses by their key, not as text' {
        $column = $script:Root.FindName('dhcp_grid').Columns | Where-Object { [string]$_.Header -eq 'Adresse IP' }
        $column.SortMemberPath | Should -Be 'AddressKey'
    }

    It 'Shows Serveur and Étendue for a search, whatever was chosen, and not otherwise' {
        $grid = $script:Root.FindName('dhcp_grid')
        $column = { param($name) $grid.Columns | Where-Object { [string]$_.Header -eq $name } }
        (& $column 'Serveur').Visibility | Should -Be 'Collapsed'
        $script:DhcpPage.Query = 'ord'
        Update-PageColumn $script:DhcpPage.Leases
        (& $column 'Serveur').Visibility | Should -Be 'Visible'
        (& $column 'Étendue').Visibility | Should -Be 'Visible'
        $script:DhcpPage.Leases.Columns.Items['Server'].IsEnabled | Should -BeFalse -Because 'it cannot be unticked meanwhile'
        $script:DhcpPage.Query = ''
        Update-PageColumn $script:DhcpPage.Leases
        (& $column 'Serveur').Visibility | Should -Be 'Collapsed'
        $script:DhcpPage.Leases.Columns.Items['Server'].IsEnabled | Should -BeTrue
    }

    It 'Has the same menu on both grids, in the words of the other pages' {
        foreach ($prefix in 'dhcp', 'dhcpr') {
            $menu = $script:Root.FindName("$($prefix)_grid").ContextMenu
            $menu.Items[0].Header | Should -Be "Ouvrir l'ordinateur"
            $copy = $script:Root.FindName("$($prefix)_menu_group_copy")
            @($copy.Items | ForEach-Object { if ($_.Header) { [string]$_.Header } }) | Should -Be "Copier l'adresse IP", "Copier l'adresse MAC", 'Copier le nom', 'Copier les lignes'
            $script:Root.FindName("$($prefix)_menu_copy_rows").InputGestureText | Should -Be 'Ctrl+Maj+C'
        }
    }

    It 'Is registered for the helpers that find a page by the start of its control names' {
        $script:SearchPages['dhcp'] | Should -Be $script:DhcpPage.Leases
        $script:SearchPages['dhcpr'] | Should -Be $script:DhcpPage.Reservations
    }

    It 'Starts on the leases with nothing to open or copy' {
        $script:Root.FindName('dhcp_open').IsEnabled | Should -BeFalse
        $script:Root.FindName('dhcp_copy').IsEnabled | Should -BeFalse
        $script:Root.FindName('dhcp_selection').Text | Should -Be 'Aucune sélection'
        $script:Root.FindName('dhcp_grid').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcpr_grid').Visibility | Should -Be 'Collapsed'
    }

    It 'Says why DHCP cannot be read, instead of the page, and reads nothing' {
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        Enter-DhcpPage
        $script:Root.FindName('dhcp_message').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_main').Visibility | Should -Be 'Collapsed'
        $script:Root.FindName('dhcp_message_text').Text | Should -Be 'Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.'
        $script:BackgroundReadList.Count | Should -Be 0
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0
    }

    It 'Switches between the grids with Baux and Réservations, each with its own Colonnes' {
        Set-DhcpMode 'Reservations'
        $script:Root.FindName('dhcp_grid').Visibility | Should -Be 'Collapsed'
        $script:Root.FindName('dhcpr_grid').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_columns').Visibility | Should -Be 'Collapsed'
        $script:Root.FindName('dhcpr_columns').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_mode_reservations').IsChecked | Should -BeTrue
        Set-DhcpMode 'Leases'
        $script:Root.FindName('dhcp_mode_leases').IsChecked | Should -BeTrue
    }

    It 'Show-DhcpSearch shows the tab and searches the text at once' {
        $script:PageShown = ''
        Show-DhcpSearch 'ord-01'
        $script:PageShown | Should -Be 'dhcp'
        $script:Root.FindName('dhcp_query').Text | Should -Be 'ord-01'
        $script:DhcpPage.Query | Should -Be 'ord-01'
        $script:DhcpPage.SearchTimer.Stop()
    }
}

Describe 'The page end to end, on the fake servers' {
    BeforeAll {
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $state.ImportPSModule($script:FakeADFile)
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2, $state, $Host)
        $script:searchPool.Open()
        $script:PageHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:PageHost }
        $script:Root = $script:DhcpPage.Root
        function Get-RailLabel { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { [System.Windows.Automation.AutomationProperties]::GetName($_.Children[0]) }) }
        function Get-RailScope { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { foreach ($child in $_.Children) { if ($child -is [System.Windows.Controls.Button]) { [System.Windows.Automation.AutomationProperties]::GetName($child) } } }) }
        function Get-RowName([string]$Prefix = 'dhcp') { @($script:DhcpPage[$(if ($Prefix -eq 'dhcp') { 'Leases' } else { 'Reservations' })].View | ForEach-Object { $_.Name }) }
    }
    AfterAll {
        $script:searchPool.Dispose()
        $script:searchPool = $null
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Makes the rail from the servers: the pair as one box, the one refused and the other domain''s, with the first scope chosen' {
        Enter-DhcpPage
        Wait-DhcpPage
        Get-RailLabel | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03', 'DHCP-NORD'
        Get-RailScope | Should -Contain 'Wi-Fi invités'
        Get-RailScope | Should -Contain 'Nord – Postes'
        $script:DhcpPage.Selected | Should -Be 'dhcp-01.demo.local|10.0.1.0'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^10\.0\.1\.0/24 · 10\.0\.1\.\d+ – 10\.0\.1\.\d+ · bail de 8 jours · DHCP-01 ⇄ DHCP-02$'
        $script:Root.FindName('dhcp_main').Visibility | Should -Be 'Visible'
    }

    It 'Says in the rail the server it cannot read, in its place' {
        Enter-DhcpPage
        Wait-DhcpPage
        $refused = @($script:DhcpPage.Groups | Where-Object { $_.Label -eq 'DHCP-03' })[0]
        $refused.Problem | Should -Be 'accès refusé (Utilisateurs DHCP)'
        $block = $script:Root.FindName('dhcp_rail').Children[1]
        @($block.Children[0].Content.Children | ForEach-Object Text) | Should -Be 'DHCP-03', 'accès refusé (Utilisateurs DHCP)'
    }

    It 'Reads the scope chosen once, and shows its leases with their AD location, the strip and the counts' {
        Enter-DhcpPage
        Wait-DhcpPage
        @(Get-RowName).Count | Should -Be 17
        $script:Root.FindName('dhcp_mode_leases').Content | Should -Be 'Baux (17)'
        $script:Root.FindName('dhcp_mode_reservations').Content | Should -Be 'Réservations (1)'
        $script:Root.FindName('dhcp_strip').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_strip_leases').Text | Should -Match 'baux?$'
        $script:Root.FindName('dhcp_count').Text | Should -Match '^17 baux · Postes · lu à \d\d:\d\d sur DHCP-01$'
        $rows = @($script:DhcpPage.Leases.Rows)
        $ord = @($rows | Where-Object { $_.Name -eq 'ORD-01' })[0]
        $ord.ADKind | Should -Be 'Found'
        $ord.ADText | Should -Not -BeNullOrEmpty
        $ord.ADComputer.DistinguishedName | Should -BeExactly 'CN=ORD-01,OU=Postes,DC=demo,DC=local'
        @($rows | Where-Object { $_.ADKind -eq '' }).Count | Should -Be 0 -Because 'AD has answered for every name'
    }

    It 'Asks AD on the search runspaces, once for all the names, and not again for names it answered' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpPage.ADCache.ContainsKey('ord-01.demo.local') | Should -BeTrue -Because 'the cache is by lower-case name'
        $before = $script:DhcpPage.ADCache.Count
        Set-DhcpMode 'Reservations'
        Wait-DhcpPage
        Set-DhcpMode 'Leases'
        Wait-DhcpPage
        $script:DhcpPage.ADCache.Count | Should -BeGreaterOrEqual $before
        $script:DhcpPage.ADPending.Count | Should -Be 0
    }

    It 'Shows the reservations of the scope with Baux and Réservations' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpMode 'Reservations'
        @(Get-RowName 'dhcpr') | Should -Match '^ord-08'
        $script:Root.FindName('dhcp_count').Text | Should -Match '^1 réservation · Postes'
    }

    It 'Reads the scope clicked: Wi-Fi invités has about 980 leases, shown in one go' {
        Enter-DhcpPage
        Wait-DhcpPage
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Wi-Fi invités'
        @($script:DhcpPage.Leases.Rows).Count | Should -BeGreaterThan 900
        $script:Root.FindName('dhcp_grid').Items.Count | Should -Be @($script:DhcpPage.Leases.Rows).Count
    }

    It 'Shows the scope that is off without a strip, and says so' {
        Enter-DhcpPage
        Wait-DhcpPage
        $off = @($script:DhcpPage.Groups | ForEach-Object { $_.Scopes } | Where-Object { -not $_.Active })[0]
        Select-DhcpScope (Get-DhcpScopeKey $off)
        Wait-DhcpPage
        $script:Root.FindName('dhcp_strip').Visibility | Should -Be 'Collapsed'
        $script:Root.FindName('dhcp_empty').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Étendue désactivée : elle ne donne pas d''adresses.'
    }

    It 'Searches an address in every scope of the servers checked, with the hits in the rail and Serveur and Étendue shown' {
        Enter-DhcpPage
        Wait-DhcpPage
        $box = $script:Root.FindName('dhcp_query')
        $box.Text = '10.0.1.11'
        Start-DhcpSearch
        Wait-DhcpPage
        $script:DhcpPage.Query | Should -Be '10.0.1.11'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Résultats pour « 10.0.1.11 »'
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 1
        $script:DhcpPage.Leases.Rows[0].IPAddress | Should -Be '10.0.1.11'
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^Dans les \d+ étendues de DHCP-01, DHCP-02 et DHCP-NORD$|^Dans les \d+ étendues de DHCP-01 et DHCP-NORD$|^Dans les \d+ étendues de .+$'
        $grid = $script:Root.FindName('dhcp_grid')
        @($grid.Columns | Where-Object { [string]$_.Header -in 'Serveur', 'Étendue' } | ForEach-Object Visibility) | Should -Be 'Visible', 'Visible'
        # Every scope was read for it, and the rail counts the hits.
        $script:Root.FindName('dhcp_count').Text | Should -Match 'étendues lues : (\d+) sur \1$'
        $badges = @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { foreach ($child in $_.Children) { if ($child -is [System.Windows.Controls.Button]) { $child.FindName('scope_hits_text').Text } } })
        $badges | Should -Contain '1'
    }

    It 'Finds a MAC fragment, and Baux and Réservations count the hits of each' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = '5d:0a:12:01'
        Start-DhcpSearch
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows).Count | Should -BeGreaterThan 0
        $script:Root.FindName('dhcp_mode_leases').Content | Should -Match '^Baux \(\d+\)$'
        $script:Root.FindName('dhcp_mode_reservations').Content | Should -Match '^Réservations \(\d+\)$'
    }

    It 'A search with no hit says where it looked, and clearing the box goes back to the scope' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = 'zzz-introuvable'
        Start-DhcpSearch
        Wait-DhcpPage
        $script:Root.FindName('dhcp_empty').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_empty_text').Text | Should -Match '^Aucun bail ne contient « zzz-introuvable » sur DHCP-01'
        Clear-DhcpSearch
        $script:DhcpPage.Query | Should -Be ''
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 17
    }

    It 'Clicking a scope during a search ends the search and the filter, and shows that scope' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        $script:Root.FindName('dhcp_filter').Text = 'xyz'
        Wait-DhcpPage
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        $script:DhcpPage.Query | Should -Be ''
        $script:Root.FindName('dhcp_query').Text | Should -Be ''
        $script:Root.FindName('dhcp_filter').Text | Should -Be ''
        $script:DhcpPage.Selected | Should -Be 'dhcp-01.demo.local|10.0.4.0'
    }

    It 'Filters the rows with the box, and the count says how many of how many' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_filter').Text = 'ord-01'
        @(Get-RowName) | Should -Be 'ORD-01'
        $script:Root.FindName('dhcp_count').Text | Should -Match '^1 bail sur 17 · Postes'
        $script:Root.FindName('dhcp_filter').Text = 'rien-de-tel'
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Rien ne correspond au filtre.'
    }

    It 'Unticking a group removes its scopes at once, keeps the choice, and asks its servers nothing more' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'calls.log'
        Set-DhcpGroupChecked 'dhcp-01.demo.local+dhcp-02.demo.local' $false
        Get-RailScope | Should -Not -Contain 'Wi-Fi invités'
        Get-RailScope | Should -Contain 'Nord – Postes'
        Get-DhcpServerChoice | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        $script:DhcpPage.Selected | Should -Be 'dhcp-nord.nord.demo.local|10.0.2.0' -Because 'the scope chosen went with its group'
        $view = @($script:Root.FindName('dhcp_rail').Children[0].Children[0].Content.Children | ForEach-Object Text)
        $view[1] | Should -Match '^masqué · \d+ étendues$'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        Wait-DhcpPage
        $calls = if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw } else { '' }
        $calls | Should -Not -Match 'dhcp-0[12]' -Because 'nothing is asked of a server unchecked, not even by a search'
        $calls | Should -Match 'dhcp-nord'
    }

    It 'Ticking it again reads it again only if it was not read, and keeps the choice' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpGroupChecked 'dhcp-01.demo.local+dhcp-02.demo.local' $false
        Wait-DhcpPage
        Set-DhcpGroupChecked 'dhcp-01.demo.local+dhcp-02.demo.local' $true
        Get-DhcpServerChoice | Should -BeNullOrEmpty
        Get-RailScope | Should -Contain 'Wi-Fi invités'
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0 -Because 'it is in the cache'
    }

    It 'Starts with the boxes as they were kept: a server unchecked is not read at all' {
        $null = Save-DhcpServerChoice @('dhcp-nord.nord.demo.local')
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'calls2.log'
        Enter-DhcpPage
        Wait-DhcpPage
        $calls = if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw } else { '' }
        $calls | Should -Not -Match 'dhcp-nord'
        $labels = Get-RailLabel
        $labels | Should -Contain 'DHCP-NORD'
        Get-RailScope | Should -Not -Contain 'Nord – Postes'
    }

    It 'Opens the computer behind a row AD has, and only that one' {
        Enter-DhcpPage
        Wait-DhcpPage
        $grid = $script:Root.FindName('dhcp_grid')
        $withAD = @($script:DhcpPage.Leases.Rows | Where-Object { $_.ADComputer })[0]
        $without = @($script:DhcpPage.Leases.Rows | Where-Object { -not $_.ADComputer })[0]
        $grid.SelectedItem = $withAD
        $script:Root.FindName('dhcp_open').IsEnabled | Should -BeTrue
        $script:Root.FindName('dhcp_menu_open').IsEnabled | Should -BeTrue
        Open-DhcpComputer
        $script:Opened.Count | Should -Be 1
        $script:Opened[0] | Should -Be $withAD.ADComputer
        $grid.SelectedItem = $without
        $script:Root.FindName('dhcp_open').IsEnabled | Should -BeFalse
        Open-DhcpComputer
        $script:Opened.Count | Should -Be 1
        $grid.SelectedItems.Clear()
        $script:Root.FindName('dhcp_selection').Text | Should -Be 'Aucune sélection'
    }

    It 'Copies the address, the MAC and the name of the rows selected, one a line, and says so' {
        Enter-DhcpPage
        Wait-DhcpPage
        $grid = $script:Root.FindName('dhcp_grid')
        $rows = @($script:DhcpPage.Leases.Rows | Select-Object -First 2)
        $grid.SelectedItem = $rows[0]
        Copy-DhcpText 'IPAddress'
        (Get-Clipboard) | Should -Be $rows[0].IPAddress
        $script:Notices[-1] | Should -Be "✔ $($rows[0].IPAddress)"
        $grid.SelectedItems.Add($rows[1])
        Copy-DhcpText 'MAC'
        @(Get-Clipboard) | Should -Be $rows[0].MAC, $rows[1].MAC
        $script:Notices[-1] | Should -Be '✔ 2 adresses MAC copiées'
        $script:Root.FindName('dhcp_selection').Text | Should -Be '2 lignes sélectionnées'
        Copy-PageRow $script:DhcpPage.Leases
        @(Get-Clipboard).Count | Should -Be 2
    }

    It 'Exports what is shown, named after the scope, with the address as shown and the AD location' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD = '1'
        $script:useFakeAD = $true
        $path = Join-Path $TestDrive 'export.csv'
        $env:REPERE_EXPORT_PATH = $path
        try {
            Export-DhcpRow
            $script:DhcpPage.Leases.Export.FileName | Should -Match '^Repere_dhcp_baux_Postes_\{0:yyyy-MM-dd\}\.csv$'
            $script:DhcpPage.Leases.Export.Title | Should -Be 'Exporter les baux : Postes'
            $rows = @(Import-Csv -LiteralPath $path -Delimiter (Get-Culture).TextInfo.ListSeparator -Encoding utf8)
            $rows.Count | Should -Be 17
            $rows[0].PSObject.Properties.Name | Should -Contain 'Adresse IP'
            $rows[0].'Adresse IP' | Should -Match '^10\.0\.1\.\d+$'
            $rows[0].PSObject.Properties.Name | Should -Contain 'Emplacement AD'
            $rows[0].PSObject.Properties.Name | Should -Not -Contain 'Serveur' -Because 'a column hidden stays out of the file'
        }
        finally {
            Remove-Item Env:\REPERE_EXPORT_PATH -ErrorAction Ignore
            Remove-Item Env:\REPERE_FAKEAD -ErrorAction Ignore
            $script:useFakeAD = $false
        }
    }

    It 'Actualiser reads everything again, then the scopes that were read, and shows what is read' {
        Enter-DhcpPage
        Wait-DhcpPage
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        Wait-DhcpPage
        $before = (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.4.0')
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'refresh.log'
        Invoke-DhcpRefresh
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Match '^Lecture '
        Wait-DhcpPage
        $after = Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.4.0'
        $after | Should -Not -BeNullOrEmpty
        $after.ReadAt | Should -BeGreaterThan $before.ReadAt
        $script:DhcpPage.Selected | Should -Be 'dhcp-01.demo.local|10.0.4.0' -Because 'what was on show comes back'
        Get-DhcpScopeCache 'dhcp-nord.nord.demo.local' '10.0.2.0' | Should -BeNullOrEmpty -Because 'only the scopes that were read are read again'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Match '^Lu à \d\d:\d\d$'
        $script:DhcpPage.Plan.Count | Should -Be 0
    }

    It 'Ignores a read of an earlier Actualiser when it ends' {
        Enter-DhcpPage
        $stale = @{ Key = 'scope|x|1'; Kind = 'Scope'; Target = 'dhcp-01.demo.local'; Why = 'Select'; Epoch = $script:DhcpPage.Epoch - 1; Server = 'dhcp-01.demo.local'; ScopeId = '10.0.9.9'; ScopeName = 'x'; Partner = '' }
        Complete-DhcpRead $stale (New-TestScopeRead 'dhcp-01.demo.local' '10.0.9.9') $null $false
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.9.9' | Should -BeNullOrEmpty
        Wait-DhcpPage
    }

    It 'Asks the failover partner for a scope the first server cannot give, and keeps it under the first' {
        Enter-DhcpPage
        Wait-DhcpPage
        $scope = @($script:DhcpPage.Groups[0].Scopes | Where-Object { $_.ScopeId -eq '10.0.8.0' })[0]
        $scope | Should -Not -BeNullOrEmpty
        $scope.Partner | Should -Be 'dhcp-02.demo.local'
        $item = @{ Key = "scope|$(Get-DhcpScopeKey $scope)"; Kind = 'Scope'; Target = $scope.Server; Why = 'Select'; Epoch = $script:DhcpPage.Epoch; Server = $scope.Server; ScopeId = $scope.ScopeId; ScopeName = $scope.Name; Partner = $scope.Partner }
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue $item
        $null = Get-DhcpQueueStart $script:DhcpPage.Queue
        Complete-DhcpRead $item $null 'hors service' $false
        Get-DhcpScopeCache $scope.Server $scope.ScopeId | Should -BeNullOrEmpty -Because 'the partner is asked before it is said to have failed'
        $script:DhcpPage.Queue.Servers['dhcp-02.demo.local'].Pending.Count + $(if ($script:DhcpPage.Queue.Servers['dhcp-02.demo.local'].Running) { 1 } else { 0 }) | Should -Be 1
        Invoke-DhcpQueue
        Wait-DhcpPage
        $kept = Get-DhcpScopeCache $scope.Server $scope.ScopeId
        $kept | Should -Not -BeNullOrEmpty
        $kept.Problem | Should -BeNullOrEmpty
        $kept.Server | Should -Be $scope.Server
    }

    It 'Says the problem of a scope both servers failed on, and caches it so nothing asks again' {
        Enter-DhcpPage
        Wait-DhcpPage
        $scope = @($script:DhcpPage.Groups[0].Scopes | Where-Object { $_.ScopeId -eq '10.0.8.0' })[0]
        $item = @{ Key = "scope|$(Get-DhcpScopeKey $scope)"; Kind = 'Scope'; Target = $scope.Partner; Why = 'Select'; Epoch = $script:DhcpPage.Epoch; Server = $scope.Server; ScopeId = $scope.ScopeId; ScopeName = $scope.Name; Partner = '' }
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue $item
        $null = Get-DhcpQueueStart $script:DhcpPage.Queue
        Complete-DhcpRead $item $null 'pas de réponse' $true
        $kept = Get-DhcpScopeCache $scope.Server $scope.ScopeId
        $kept.Problem | Should -Match 'pas de réponse en \d+ secondes'
        $kept.Server | Should -Be $scope.Server
    }

    It 'A server that ran out of time is a failed read, cached, and its group says why' {
        Enter-DhcpPage
        Wait-DhcpPage
        $item = @{ Key = 'server|dhcp-nord.nord.demo.local'; Kind = 'Server'; Target = 'dhcp-nord.nord.demo.local'; Why = 'Server'; Epoch = $script:DhcpPage.Epoch }
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue $item
        $null = Get-DhcpQueueStart $script:DhcpPage.Queue
        Complete-DhcpRead $item $null 'x' $true
        (Get-DhcpServerCache 'dhcp-nord.nord.demo.local').Problem | Should -Match 'pas de réponse en 60 secondes'
        $group = @($script:DhcpPage.Groups | Where-Object { $_.Label -eq 'DHCP-NORD' })[0]
        $group.Problem | Should -Match 'pas de réponse en 60 secondes'
    }

    It 'Says AD''s problems in a short line under the grid and does not ask the same names again' {
        Enter-DhcpPage
        Wait-DhcpPage
        $names = @('inconnu-1.demo.local')
        $null = $script:DhcpPage.ADPending.Add('inconnu-1.demo.local')
        Complete-DhcpADLookup @{ Epoch = $script:DhcpPage.Epoch; Names = $names } ([pscustomobject]@{ Matches = @(); Problems = @('nord.demo.local : refusé'); ReadAt = [datetime]::Now }) $null $false
        $note = $script:Root.FindName('dhcp_ad_note')
        $note.Visibility | Should -Be 'Visible'
        $note.Text | Should -Be 'AD : nord.demo.local : refusé'
        $script:DhcpPage.ADCache['inconnu-1.demo.local'].ADKind | Should -Be 'Unread'
        $script:DhcpPage.ADPending.Count | Should -Be 0
    }

    It 'Has nothing to read for a server list that cannot be read, and says why' {
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); Problem = 'accès refusé à l''AD'; ReadAt = [datetime]::Now })
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_message').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_message_text').Text | Should -Be 'accès refusé à l''AD'
    }

    It 'Says no server is authorized when AD lists none' {
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); Problem = ''; ReadAt = [datetime]::Now })
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_message_text').Text | Should -Be 'Aucun serveur DHCP n''est autorisé dans l''AD.'
    }

    It 'Says nothing is checked when every group is unticked' {
        Enter-DhcpPage
        Wait-DhcpPage
        foreach ($group in @($script:DhcpPage.Groups)) { Set-DhcpGroupChecked $group.Id $false }
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Aucun serveur coché : cochez-en un à gauche.'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Be 'Aucun serveur coché'
        $script:Root.FindName('dhcp_main').Visibility | Should -Be 'Visible'
    }

    It 'Asks nothing new while the tab is not shown, and reads what it lacks once it shows again' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpPage.Shown = $false
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0
        $script:DhcpPage.Shown = $true
        Enter-DhcpPage
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -BeGreaterThan 0
        Wait-DhcpPage
    }

    It 'Reads each server one at a time: never two reads of a server at once' {
        Enter-DhcpPage
        $worst = 0
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $script:Root.FindName('dhcp_query').Text = 'ord'
        while ($watch.Elapsed.TotalSeconds -lt 60) {
            Start-Sleep -Milliseconds 50
            Complete-BackgroundRead
            foreach ($slot in $script:DhcpPage.Queue.Servers.Values) { if ($slot.Running -and @($slot.Running).Count -gt 1) { $worst = 2 } }
            $running = @($script:BackgroundReadList | Where-Object { $_.Context -is [hashtable] -and $_.Context.ContainsKey('Target') } | Group-Object { $_.Context.Target } | Where-Object Count -gt 1)
            if ($running.Count) { $worst = 2 }
            if (-not $script:DhcpPage.ListReading -and $script:DhcpPage.Servers.Count -and -not @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count) { break }
        }
        $worst | Should -Be 0
        Wait-DhcpPage
    }
}

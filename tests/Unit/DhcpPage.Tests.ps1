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

    $script:AllServers = @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local')
    function Get-TestAll([object[]]$Groups) {
        # The names of the groups' servers: every one of them added.
        @($Groups | ForEach-Object { $_.Servers })
    }

    function Reset-DhcpPage {
        # As the tab is before its first read: the fake servers as they are by default, nothing kept (in the cache, in the
        # page, in parametres.json, which is a file of the test's own).
        foreach ($name in 'DENIED', 'UNREACHABLE', 'NOMODULE', 'DELAY', 'LOG', 'LEASES', 'NOFQDN') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
        Remove-Item Env:\REPERE_FAKEAD_LOG -ErrorAction Ignore
        Clear-DhcpCache
        $script:DhcpModuleFound = $false
        $script:fakeADModule = $script:FakeADFile
        $script:DhcpModule = $script:FakeDhcpModule
        $script:SettingsPath = Join-Path $TestDrive "$([guid]::NewGuid())\parametres.json"
        # The four fake servers added (with four, none is read until it is), as the tab and parametres.json have them.
        $null = Save-DhcpServerChoice $script:AllServers
        $script:Notices.Clear()
        $script:Opened.Clear()
        $page = $script:DhcpPage
        $page.Shown = $true; $page.Started = $false; $page.Mode = 'Leases'
        $page.ModuleProblem = ''; $page.ListProblem = ''; $page.ListReading = $false; $page.Servers = @(); $page.NoFqdn = @(); $page.Saved = @($script:AllServers); $page.Added = @($script:AllServers); $page.ChoiceRead = $false
        $page.Groups = @(); $page.Selected = $null; $page.Query = ''; $page.Typed = ''
        $page.Queue = New-DhcpQueue; $page.Epoch = 0; $page.Plan = @{}; $page.InQueue = $false; $page.QueueAgain = $false; $page.ViewAgain = $false
        $page.Leases.NameRows = $null; $page.Reservations.NameRows = $null
        $page.ADCache = @{}; $page.ADPending.Clear(); $page.ADProblems = @(); $page.ADBusy = $false; $page.ADWanted = $false
        $page.ReadVersion = 0; $page.Model = $null; $page.ModelKey = ''; $page.RailKey = ''; $page.RailBlocks = @{}; $page.RailOrder = @(); $page.RailItems = @{}; $page.RailState = @{}; $page.RailFind = ''; $page.RailFocus = $null
        $page.SearchMemo = @{ Query = ''; ByScope = @{} }
        $page.RowsAt = [datetime]::MinValue; $page.Timing = $null
        if ($page.RowTimer) { $page.RowTimer.Stop() }
        if ($page.Root) {
            $page.Root.FindName('dhcp_query').Clear()
            $page.Root.FindName('dhcp_filter').Clear()
            # The toggle and the grid too, when the test before left them on Réservations: Mode alone, set above, doesn't change them.
            if ($page.Root.FindName('dhcp_mode_reservations').IsChecked) { $page.Mode = 'Reservations' }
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
    foreach ($name in 'DENIED', 'UNREACHABLE', 'NOMODULE', 'DELAY', 'LOG', 'LEASES', 'NOFQDN') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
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

    It 'Asks nothing of a server removed meanwhile: its reads are dropped, not started' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a.demo.local|1'; Target = 'a.demo.local'; Why = 'Search' }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|b.demo.local|1'; Target = 'b.demo.local'; Why = 'Search' }
        $started = @(Get-DhcpQueueStart $script:Queue @('b.demo.local'))
        @($started | ForEach-Object Target) | Should -Be 'b.demo.local'
        $script:Queue.Wanted.Contains('scope|a.demo.local|1') | Should -BeFalse -Because 'it can be asked again once the server is added'
        # None added: nothing starts.
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|c.demo.local|1'; Target = 'c.demo.local'; Why = 'Search' }
        @(Get-DhcpQueueStart $script:Queue @()).Count | Should -Be 0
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

Describe 'The servers added: what is kept when a group is added or removed' {
    It 'Adding a pair adds both servers, once each, lower case' {
        @(Get-DhcpAddedAfter @() @('DHCP-01.demo.local', 'dhcp-02.demo.local') $true) | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
    }

    It 'Removing a group takes its servers off the list and leaves the others, even one AD no longer lists' {
        $kept = @(Get-DhcpAddedAfter @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'old.demo.local') @('dhcp-01.demo.local', 'dhcp-02.demo.local') $false)
        $kept | Should -Be 'old.demo.local'
    }

    It 'Removing the last one gives an empty list, which is still a list' {
        $kept = @(Get-DhcpAddedAfter @('a.demo.local') @('a.demo.local') $false)
        $kept.Count | Should -Be 0
    }

    It 'Adding twice adds nothing twice' {
        @(Get-DhcpAddedAfter @('a.demo.local') @('a.demo.local') $true) | Should -Be 'a.demo.local'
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

    It 'Draws the groups added only, a pair while one of its servers is' {
        $view = @(Get-DhcpRailView $script:Groups @('dhcp-01.demo.local', 'dhcp-nord.nord.demo.local'))
        @($view | ForEach-Object Label) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-NORD'
        @($view[0].Scopes | ForEach-Object Name) | Should -Be 'Postes', 'Wi-Fi invités', 'Vieux'
        @(Get-DhcpRailView $script:Groups @()).Count | Should -Be 0 -Because 'none added: the rail has only Ajouter des serveurs…'
    }

    It 'Gives each group its Retirer, but not on a small site' {
        @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) | ForEach-Object Removable) | Should -Be $true, $true, $true
        @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' $false @{} @() '' @{} $false | ForEach-Object Removable) | Should -Be $false, $false, $false
    }

    It 'Shows the problem of a group checked in warn, and its Sub as it is otherwise' {
        $view = @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups))
        $view[1].Sub | Should -BeExactly 'accès refusé (Utilisateurs DHCP)'
        @($view | ForEach-Object Warn) | Should -Be $false, $true, $false
    }

    It 'Says the Failed servers of a group, a line each' {
        $group = New-TestGroup @('a.demo.local', 'b.demo.local') @((New-TestScopeRow 'a.demo.local' '10.0.1.0' 'Postes')) -Failed @('B : accès refusé')
        @((Get-DhcpRailView @($group) @($group.Servers))[0].Failed) | Should -Be 'B : accès refusé'
    }

    It 'Marks the scope chosen, but not during a search' {
        $key = Get-DhcpScopeKey $script:Pair.Scopes[1]
        $key | Should -BeExactly 'dhcp-01.demo.local|10.0.4.0'
        @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) $key)[0].Scopes | ForEach-Object Selected) | Should -Be $false, $true, $false
        @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) $key $true)[0].Scopes | ForEach-Object Selected) | Should -Be $false, $false, $false
    }

    It 'Gives each scope its percent, its prefix and whether it is on, and a full one is known by its percent' {
        $scopes = @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups))[0].Scopes)
        @($scopes | ForEach-Object Percent) | Should -Be 84, 95, 0
        @($scopes | ForEach-Object Prefix) | Should -Be '10.0.1.0/24', '10.0.4.0/24', '10.0.9.0/24'
        @($scopes | ForEach-Object Active) | Should -Be $true, $true, $false
    }

    It 'During a search, counts hits, says which scopes are still to be read or failed, and dims those without a hit' {
        $postes = Get-DhcpScopeKey $script:Pair.Scopes[0]
        $wifi = Get-DhcpScopeKey $script:Pair.Scopes[1]
        $scopes = @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' $true @{ $postes = 3; $wifi = 0 } @())[0].Scopes)
        @($scopes | ForEach-Object Badge) | Should -Be 'Hits', 'Hits', 'Waiting'
        @($scopes | ForEach-Object HitCount) | Should -Be 3, 0, 0
        @($scopes | ForEach-Object Dim) | Should -Be $false, $true, $false
        $failed = @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' $true @{} @($postes))[0].Scopes)
        $failed[0].Badge | Should -Be 'Failed'
        $failed[0].Dim | Should -BeFalse -Because 'a scope that could not be read is not a scope with nothing in it: its « ! » is read at full contrast'
    }

    It 'Get-DhcpAddedGroup: a group is added while one of its servers is' {
        @(Get-DhcpAddedGroup $script:Groups @('dhcp-01.demo.local')).Count | Should -Be 1
        @(Get-DhcpAddedGroup $script:Groups @('dhcp-03.demo.local', 'dhcp-nord.nord.demo.local')).Count | Should -Be 2
        @(Get-DhcpAddedGroup $script:Groups @()).Count | Should -Be 0
    }
}

Describe 'The figures of a scope' {
    It 'Splits the bar into leases, reservations and what is free, and says the percent' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 50
        # The server's InUse counts the 10 reservations: 40 leases and 10 reservations are 50 in use.
        $scope.Reserved = 10; $scope.InUse = 50; $scope.Free = 50
        $strip = Get-DhcpStrip $scope
        $strip.Leases | Should -Be 40
        $strip.Reserved | Should -Be 10
        $strip.Free | Should -Be 50
        $strip.Total | Should -Be 100
        $strip.LeaseShare | Should -Be 0.4
        $strip.ReservedShare | Should -Be 0.1
        $strip.PercentText | Should -BeExactly '50 % utilisée'
    }

    It 'Counts a reservation once: the server''s in-use figure already has them (DC01: in use 10, reserved 5, free 210)' {
        $scope = New-TestScopeRow 'dc01.demo.local' '172.20.2.0' 'REPERE-TEST réservations' '' 50
        $scope.InUse = 10; $scope.Reserved = 5; $scope.Free = 210
        $strip = Get-DhcpStrip $scope
        $strip.Leases | Should -Be 5
        $strip.Reserved | Should -Be 5
        $strip.Free | Should -Be 210
        $strip.Total | Should -Be 220
        $strip.LeaseShare | Should -BeExactly (5 / 220)
        $strip.ReservedShare | Should -BeExactly (5 / 220)
        (Format-DhcpCount $strip.Leases '1 bail' '{0} baux') | Should -BeExactly '5 baux'
    }

    It 'Has no negative leases when the server says fewer in use than reserved' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 50
        $scope.InUse = 3; $scope.Reserved = 5; $scope.Free = 20
        $strip = Get-DhcpStrip $scope
        $strip.Leases | Should -Be 0
        $strip.Total | Should -Be 23
        ($strip.LeaseShare + $strip.ReservedShare) | Should -BeLessOrEqual 1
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
        $result = Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) 'ord-01' $script:GetRead
        @($result.Leases | ForEach-Object IPAddress) | Should -Be '10.0.1.11', '10.0.4.11'
        @((Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) '10.0.1.12' $script:GetRead).Leases | ForEach-Object Name) | Should -Be 'ORD-02'
        @((Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) '0a:12:02' $script:GetRead).Leases | ForEach-Object Name) | Should -Be 'ORD-02'
        @((Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) 'aabb' $script:GetRead).Leases | ForEach-Object Name) | Should -Be 'PHONE-ORD-01'
    }

    It 'Counts the hits of each scope, for the leases and for the reservations apart' {
        $result = Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) 'ord-01' $script:GetRead
        $result.Hits.Leases['dhcp-01.demo.local|10.0.1.0'] | Should -Be 1
        $result.Hits.Leases['dhcp-01.demo.local|10.0.4.0'] | Should -Be 1
        $result.Hits.Reservations['dhcp-01.demo.local|10.0.1.0'] | Should -Be 0
        @((Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) 'imprimante' $script:GetRead).Reservations).Count | Should -Be 1
    }

    It 'Counts the scopes read of those searched, and leaves out the scope not read from the hits' {
        $result = Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) 'ord' $script:GetRead
        $result.Total | Should -Be 3
        $result.Read | Should -Be 2
        $result.Hits.Leases.ContainsKey('dhcp-nord.nord.demo.local|10.0.2.0') | Should -BeFalse
    }

    It 'Does not search the servers not added' {
        $result = Get-DhcpSearchResult $script:SearchGroups @(Get-TestAll $script:SearchGroups | Where-Object { $_ -ne 'dhcp-01.demo.local' }) 'ord' $script:GetRead
        $result.Total | Should -Be 1
        $result.Read | Should -Be 0
        @($result.Leases).Count | Should -Be 0
    }

    It 'Says the scopes that failed, and finds nothing in them' {
        $failing = @{ 'dhcp-01.demo.local|10.0.1.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'délai dépassé' }
        $result = Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) 'ord' { param($scope) $failing[(Get-DhcpScopeKey $scope)] }
        $result.Failed | Should -Be 'dhcp-01.demo.local|10.0.1.0'
        $result.Read | Should -Be 1
    }

    It 'Finds every row when there is no text' {
        @((Get-DhcpSearchResult $script:SearchGroups (Get-TestAll $script:SearchGroups) '' $script:GetRead).Leases).Count | Should -Be 3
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
        Mock Select-DhcpMatch { $script:MatchCalls += @($Rows).Count; $needle = ([string]$Text).Trim().ToLowerInvariant(); $kept = [object[]]@($Rows | Where-Object { $_.SearchText.Contains($needle) }); , $kept }
        $memo = @{ Query = 'ord'; ByScope = @{} }
        $first = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) 'ord' $script:MemoGetRead $memo
        $first.Leases.Count | Should -Be 3
        $afterFirst = $script:MatchCalls
        $afterFirst | Should -Be 3 -Because 'three leases, matched for the leases, and no reservation'
        # One more scope is read: only its rows are matched.
        $script:MemoReads['dhcp-01.demo.local|10.0.8.0'] = New-TestScopeRead 'dhcp-01.demo.local' '10.0.8.0' @((New-TestLeaseRow '10.0.8.5' 'imprimante-1' '00-15-5d-0a-12-99'), (New-TestLeaseRow '10.0.8.6' 'ord-99' '00-15-5d-0a-12-98'))
        try {
            $second = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) 'ord' $script:MemoGetRead $memo
            $script:MatchCalls - $afterFirst | Should -Be 2 -Because 'only the new scope''s two rows'
            $second.Leases.Count | Should -Be 4
            @($second.Leases | ForEach-Object IPAddress) | Should -Be '10.0.1.11', '10.0.1.12', '10.0.4.11', '10.0.8.6' -Because 'still in the rail''s order'
            $second.Read | Should -Be 3
        }
        finally { $script:MemoReads.Remove('dhcp-01.demo.local|10.0.8.0') }
    }

    It 'Matches a scope again when its read is another one (Actualiser), and everything when the text changes' {
        $script:MatchCalls = 0
        Mock Select-DhcpMatch { $script:MatchCalls += @($Rows).Count; $needle = ([string]$Text).Trim().ToLowerInvariant(); $kept = [object[]]@($Rows | Where-Object { $_.SearchText.Contains($needle) }); , $kept }
        $memo = @{ Query = 'ord'; ByScope = @{} }
        $null = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) 'ord' $script:MemoGetRead $memo
        $script:MatchCalls = 0
        $null = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) 'ord' $script:MemoGetRead $memo
        $script:MatchCalls | Should -Be 0
        $old = $script:MemoReads['dhcp-01.demo.local|10.0.4.0']
        $script:MemoReads['dhcp-01.demo.local|10.0.4.0'] = New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0' @($old.Leases)
        try {
            $null = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) 'ord' $script:MemoGetRead $memo
            $script:MatchCalls | Should -Be 1
            $script:MatchCalls = 0
            $null = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) 'ord-0' $script:MemoGetRead $memo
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
        $result = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) '10.0.4.11' $script:MemoGetRead
        $result.Total | Should -Be 1
        $result.Read | Should -Be 1
        @($result.Leases | ForEach-Object IPAddress) | Should -Be '10.0.4.11'
        $result.Hits.Leases.ContainsKey('dhcp-01.demo.local|10.0.1.0') | Should -BeFalse
        $none = Get-DhcpSearchResult $script:MemoGroups (Get-TestAll $script:MemoGroups) '10.9.9.9' $script:MemoGetRead
        $none.Total | Should -Be 0
    }

    It 'Shows the scopes left out dimmed, with their percent, no hits and no « … »' {
        $view = @(Get-DhcpRailView $script:MemoGroups (Get-TestAll $script:MemoGroups) '' $true @{ 'dhcp-01.demo.local|10.0.4.0' = 1 } @() '10.0.4.11')
        $scopes = @($view[0].Scopes)
        @($scopes | ForEach-Object Badge) | Should -Be 'Count', 'Hits', 'Count'
        @($scopes | ForEach-Object Dim) | Should -Be $true, $false, $true
        $name = @(Get-DhcpRailView $script:MemoGroups (Get-TestAll $script:MemoGroups) '' $true @{} @() 'ord')[0].Scopes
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

    It 'Builds it again when the structure changes: a scope more, a group removed, a name' {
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
        $page.Added = @()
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

    It 'Looks for no name in an empty grid, and raises no error for it (strict mode lists those that are caught too)' {
        $pending = [System.Collections.Generic.HashSet[string]]::new()
        $before = $Error.Count
        (Get-DhcpNameRow @()).Count | Should -Be 0
        @(Get-DhcpADName @() @{} $pending).Count | Should -Be 0
        $Error.Count | Should -Be $before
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
        $script:Root.FindName('dhcp_count').Text | Should -Match 'étendues lues : 1 sur 1 · lu à \d\d:\d\d$'
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        Wait-DhcpPage
        # As the page finds a read: under either partner, whichever answered first (Get-DhcpScopeRead).
        foreach ($scope in @($script:DhcpPage.Groups | ForEach-Object { $_.Scopes })) { Get-DhcpScopeRead $scope | Should -Not -BeNullOrEmpty -Because "$(Get-DhcpScopeKey $scope) is read for a name" }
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
        $script:Root.FindName('dhcp_count').Text | Should -Match 'étendues lues : 3 sur 4 · lu à \d\d:\d\d$'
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

    It 'The second between two redraws starts when a redraw ends: one that takes over a second leaves the next arrival its second' {
        Mock Set-DhcpRow { $script:RowSets++; Start-Sleep -Milliseconds 1100 }
        $scopes = Set-TestRowSearch 4
        Add-TestArrival $scopes[0]
        $script:RowSets | Should -Be 1
        Add-TestArrival $scopes[1]
        $script:RowSets | Should -Be 1 -Because 'the time of the first redraw is taken when it''s done, so the second hasn''t gone by'
        $script:DhcpPage.RowTimer.IsEnabled | Should -BeTrue
        $script:DhcpPage.RowsAt | Should -BeGreaterThan ([datetime]::Now.AddMilliseconds(-900))
    }

    It 'Test-DhcpSameRow: the same objects in the same order, and nothing else' {
        $rows = @(1..4 | ForEach-Object { [pscustomobject]@{ N = $_ } })
        $current = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
        foreach ($row in $rows) { $current.Add($row) }
        Test-DhcpSameRow $rows $current | Should -BeTrue
        Test-DhcpSameRow @($rows[1], $rows[0], $rows[2], $rows[3]) $current | Should -BeFalse -Because 'the order'
        Test-DhcpSameRow $rows[0..2] $current | Should -BeFalse -Because 'one row less'
        Test-DhcpSameRow @($rows[0], $rows[1], $rows[2], [pscustomobject]@{ N = 4 }) $current | Should -BeFalse -Because 'an equal row that is not the same object'
        Test-DhcpSameRow @() ([System.Collections.ObjectModel.ObservableCollection[object]]::new()) | Should -BeTrue
        Test-DhcpSameRow @() $current | Should -BeFalse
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
        $names.Count | Should -Be 2 -Because 'a bare ORD-01 is asked for in the DHCP server''s domain, which makes it ord-01.demo.local'
        $names | Should -Contain 'ord-04.demo.local'
        @($names | Where-Object { $_ -eq 'ord-01.demo.local' }).Count | Should -Be 1
    }

    It 'Asks for a bare name in the domain of the server that gave it, so the same name on two domains is two names' {
        $north = New-TestLeaseRow '10.5.1.20' 'ORD-01' '00-15-5d-0a-12-20' 'Active' $script:Now.AddDays(3) 'dhcp-nord.nord.demo.local'
        $names = @(Get-DhcpADName @($script:Rows[1], $north) @{} ([System.Collections.Generic.HashSet[string]]::new()))
        $names.Count | Should -Be 2
        $names | Should -Contain 'ORD-01.nord.demo.local'
    }

    It 'Leaves out the names AD answered and those it is being asked, whatever their case' {
        $pending = [System.Collections.Generic.HashSet[string]]::new()
        $null = $pending.Add('ORD-04.demo.local')
        $names = @(Get-DhcpADName $script:Rows @{ 'ord-01.demo.local' = @{} } $pending)
        $names.Count | Should -Be 0
        $pending.Clear()
        $names = @(Get-DhcpADName $script:Rows @{} $pending)
        $names.Count | Should -Be 2
        $null = $pending.Add('ord-04.demo.local')
        @(Get-DhcpADName $script:Rows @{} $pending) | Should -Be 'ord-01.demo.local'
    }

    It 'Works out the name of a row that has no LookupName (a hand-made one), as Get-DhcpRowName does' {
        $row = [pscustomobject]@{ Name = 'ORD-09'; HostName = 'ord-09'; ADKind = '' }
        @(Get-DhcpADName @($row, $script:Rows[0]) @{} ([System.Collections.Generic.HashSet[string]]::new())).Count | Should -Be 2
        @(Get-DhcpADName @() @{} ([System.Collections.Generic.HashSet[string]]::new())).Count | Should -Be 0
    }

    It 'Indexes the rows to look up by name, whatever its case, and leaves out those looked up and those with no name' {
        $script:Rows[3].ADKind = 'Absent'
        $index = Get-DhcpNameRow $script:Rows
        $index.Count | Should -Be 1
        $index['ORD-01.DEMO.LOCAL'].Count | Should -Be 2
        $index.ContainsKey('ord-04.demo.local') | Should -BeFalse
    }

    It 'Fills the rows from the answers, in the Text the filters read too, and says how many' {
        $cache = @{ 'ord-01.demo.local' = [pscustomobject]@{ Name = 'ord-01.demo.local'; ADKind = 'Found'; ADText = 'Postes › Accueil'; ADComputer = [pscustomobject]@{ Name = 'ORD-01' } } }
        Set-DhcpADMatch (Get-DhcpNameRow $script:Rows) $cache | Should -Be 2 -Because 'both rows are the one name'
        $script:Rows[0].ADKind | Should -Be 'Found'
        $script:Rows[0].ADText | Should -Be 'Postes › Accueil'
        $script:Rows[0].ADComputer.Name | Should -Be 'ORD-01'
        $script:Rows[0].Text | Should -Match 'postes › accueil'
        foreach ($row in $script:Rows) { $row.Text | Should -BeExactly (Get-DhcpRowText $row) -Because 'adding the location to the Text is what working it out again gives' }
        $script:Rows[1].ADKind | Should -Be 'Found'
        $script:Rows[3].ADKind | Should -Be '' -Because 'its name is not the one answered'
    }

    It 'Fills only the rows of the names named, when it is told which AD has just answered' {
        $found = { param($n) [pscustomobject]@{ Name = $n; ADKind = 'Found'; ADText = "où $n"; ADComputer = $null } }
        $cache = @{ 'ord-01.demo.local' = (& $found 'ord-01.demo.local'); 'ord-04.demo.local' = (& $found 'ord-04.demo.local') }
        $index = Get-DhcpNameRow $script:Rows
        Set-DhcpADMatch $index $cache ([string[]]@('ORD-04.demo.local')) | Should -Be 1
        $script:Rows[3].ADKind | Should -Be 'Found'
        $script:Rows[0].ADKind | Should -Be '' -Because 'AD hasn''t just answered for it'
        Set-DhcpADMatch $index $cache ([string[]]@()) | Should -Be 0
        Set-DhcpADMatch $index $cache | Should -Be 2 -Because 'with no names named, every name on show that AD answered is filled'
    }

    It 'Does not touch a row already looked up, nor one with no name to look up' {
        $script:Rows[0].ADKind = 'Absent'
        $script:Rows[0].ADText = 'Absent d''AD'
        $cache = @{ 'ord-01.demo.local' = [pscustomobject]@{ Name = 'x'; ADKind = 'Found'; ADText = 'ailleurs'; ADComputer = $null } }
        Set-DhcpADMatch (Get-DhcpNameRow $script:Rows) $cache | Should -Be 1
        $script:Rows[0].ADText | Should -Be 'Absent d''AD'
        $script:Rows[1].ADText | Should -Be 'ailleurs'
        $script:Rows[2].ADKind | Should -Be 'None'
        Set-DhcpADMatch (Get-DhcpNameRow $script:Rows) @{} | Should -Be 0
        Set-DhcpADMatch $null $cache | Should -Be 0
    }

    It 'Has in a row from the builder what the grid needs: its Text, and Late and Never for the Expire column' {
        $past = New-TestLeaseRow '10.0.1.20' 'vieux' '00-15-5d-0a-12-20' 'Expired' $script:Now.AddDays(-30)
        $never = New-TestLeaseRow '10.0.1.21' 'fixe' '00-15-5d-0a-12-21' 'ActiveReservation' $null
        $future = New-TestLeaseRow '10.0.1.22' 'ok' '00-15-5d-0a-12-22' 'Active' ([datetime]::Now.AddDays(3))
        $past.Late | Should -BeTrue
        $past.Never | Should -BeFalse
        $never.Never | Should -BeTrue
        $never.Late | Should -BeFalse
        $future.Late | Should -BeFalse
        $past.Text | Should -Match 'vieux'
        $past.Text | Should -Match '00155d0a1220' -Because 'the MAC without separators is found too'
    }
}

Describe 'What Actualiser reads again' {
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Lists the scopes whose leases were read, of the servers added, before the cache is cleared' {
        $servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }, [pscustomobject]@{ Name = 'dhcp-02.demo.local' }, [pscustomobject]@{ Name = 'dhcp-nord.nord.demo.local' })
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0')
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0')
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-nord.nord.demo.local' '10.0.2.0')
        $plan = Get-DhcpRefreshPlan $servers @('dhcp-01.demo.local', 'dhcp-02.demo.local')
        @($plan.Keys | Sort-Object) | Should -Be 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.4.0'
    }

    It 'Lists nothing when nothing was read' {
        (Get-DhcpRefreshPlan @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }) @()).Count | Should -Be 0
    }
}

Describe 'Why the grid is empty' {
    BeforeAll {
        function New-EmptyState([hashtable]$Change) {
            $state = @{
                Mode = 'Leases'; Searching = $false; Query = ''; Names = @('DHCP-01', 'DHCP-02'); Scope = $null; Read = $null; Filtered = $false; Waiting = $false; Added = $true
                Reading = $false; Failed = $false
            }
            foreach ($key in $Change.Keys) { $state[$key] = $Change[$key] }
            [pscustomobject]$state
        }
        $script:Scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
    }

    It 'Says nothing is checked before anything else' {
        Get-DhcpEmptyText (New-EmptyState @{ Added = $false; Filtered = $true }) | Should -BeExactly 'Aucun serveur ajouté : ajoutez-en un à gauche.'
    }

    It 'Says the servers are being read, not that none is checked, while the list is still to come' {
        Get-DhcpEmptyText (New-EmptyState @{ Added = $false; Reading = $true }) | Should -BeExactly 'Lecture des serveurs…'
    }

    It 'With no scope chosen: the servers are read, or none could be, or none has a scope' {
        Get-DhcpEmptyText (New-EmptyState @{ Reading = $true }) | Should -BeExactly 'Lecture des serveurs…'
        Get-DhcpEmptyText (New-EmptyState @{ Failed = $true }) | Should -BeExactly 'Aucune étendue lisible : la raison est à gauche.'
        Get-DhcpEmptyText (New-EmptyState @{ Reading = $true; Failed = $true }) | Should -BeExactly 'Lecture des serveurs…' -Because 'a server still to read may have scopes'
        Get-DhcpEmptyText (New-EmptyState @{}) | Should -BeExactly 'Aucune étendue sur les serveurs ajoutés.'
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
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $off; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.9.0') }) | Should -BeExactly 'Étendue inactive : elle ne donne pas d''adresses.'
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

Describe 'Select-DhcpMatch with a read''s index' {
    It 'Finds the same rows, in the same order, as the loop does, whatever the text' {
        $rows = @(
            New-TestLeaseRow '10.0.1.11' 'ord-01.demo.local' '00-15-5d-0a-12-01'
            New-TestLeaseRow '10.0.1.110' 'PC-COMPTA-04' 'a4-bb-6d-31-0c-62'
            New-TestLeaseRow '10.0.1.111' '' '00-15-5d-0a-12-0b'
            New-TestLeaseRow '10.0.2.11' 'ord-11' '3c-52-82-77-e1-61' 'Expired'
            New-TestLeaseRow '10.0.1.12' 'tablette-reunion' '5c-86-4a-1d-90-22'
            New-TestLeaseRow '10.0.1.13' 'ord-0a' '00-15-5d-0a-0a-0a'
        )
        $index = New-DhcpSearchIndex $rows
        $texts = '10.0.1.11', '10.0.1.1', '10.0.1', '10.0.', 'ord', 'ORD-1', '00:15:5D', '0015.5d0a', '5d0a12', '0a', 'a',
                 'compta', 'expir', 'zzzz', '12-0b', '1', 'reunion', ' 10.0.2.11 '
        foreach ($text in $texts) {
            # As Get-DhcpSearchResult takes them: the array the function returns whole.
            $loop = Select-DhcpMatch $rows $text
            $indexed = Select-DhcpMatch $rows $text $index
            $indexed.Count | Should -Be $loop.Count -Because "« $text »"
            for ($i = 0; $i -lt $loop.Count; $i++) { [object]::ReferenceEquals($indexed[$i], $loop[$i]) | Should -BeTrue -Because "« $text », row $i" }
        }
        (Select-DhcpMatch $rows '10.0.1.11' $index).Count | Should -Be 1 -Because 'a whole address is that one, not 10.0.1.110 or .111'
        (Select-DhcpMatch $rows 'ord' $index).Count | Should -BeGreaterThan 1
        # A text in most rows (past a quarter, 16 at least): the index gives up and the loop finds them, the same.
        $many = @(for ($i = 1; $i -le 80; $i++) { New-TestLeaseRow "10.0.9.$i" ('ord-{0:d2}' -f $i) ('00-15-5d-00-00-{0:x2}' -f $i) })
        $manyIndex = New-DhcpSearchIndex $many
        foreach ($text in 'ord', 'ord-1', '15-5d', '10.0.9.') {
            $loop = Select-DhcpMatch $many $text
            $indexed = Select-DhcpMatch $many $text $manyIndex
            ($indexed | ForEach-Object IPAddress) -join ',' | Should -BeExactly (($loop | ForEach-Object IPAddress) -join ',') -Because "« $text »"
        }
        (Select-DhcpMatch $many 'ord' $manyIndex).Count | Should -Be 80
        # The give-ups are counted for the text ($Hint), in rows: past 200, and four times the rows searched to the end, the
        # next scopes go to the loop at once, with the same rows; rows the index searched to the end count the other way.
        $hint = @{}
        for ($i = 0; $i -lt 8; $i++) { $null = Select-DhcpMatch $many 'ord' $manyIndex $hint }
        "$($hint.Gave) $([int]$hint['Kept'])" | Should -Be '240 0' -Because 'three scopes of 80 gave up, then the loop'
        (Select-DhcpMatch $rows 'compta' $index $hint).Name | Should -Be 'PC-COMPTA-04'
        "$($hint.Gave) $([int]$hint['Kept'])" | Should -Be '240 0' -Because 'the loop did it: nothing counted'
        $narrow = @{}
        $null = Select-DhcpMatch $many 'ord-42' $manyIndex $narrow
        "$([int]$narrow['Gave']) $($narrow.Kept)" | Should -Be '0 80' -Because 'one row: the index found it'
        # An index made for other rows isn't used: the loop is.
        (Select-DhcpMatch $rows[0..2] 'ord' $index).Count | Should -Be (Select-DhcpMatch $rows[0..2] 'ord').Count
        # A line break in a value can't make a row match across two.
        $odd = @((New-TestLeaseRow '10.0.3.1' 'abc' '00-00-00-00-00-01'), (New-TestLeaseRow '10.0.3.2' 'def' '00-00-00-00-00-02'))
        $odd[0].SearchText = "abc`nde"
        (Select-DhcpMatch $odd "c`nd" (New-DhcpSearchIndex $odd)).Count | Should -Be 0
    }
}

Describe 'The search time: where it went' {
    BeforeAll {
        $script:TimingPostes = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' 'dhcp-02.demo.local'
        $script:TimingPrinters = New-TestScopeRow 'dhcp-01.demo.local' '10.0.2.0' 'Imprimantes' 'dhcp-02.demo.local'
        $script:TimingNord = New-TestScopeRow 'dhcp-nord.nord.demo.local' '10.1.1.0' 'Nord – Postes'
        $script:TimingGroups = @(
            (New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @($script:TimingPostes, $script:TimingPrinters))
            (New-TestGroup @('dhcp-03.demo.local') @() 'accès refusé (Utilisateurs DHCP)')
            (New-TestGroup @('dhcp-nord.nord.demo.local') @($script:TimingNord))
        )
        $script:PostesKey = Get-DhcpScopeKey $script:TimingPostes
        $script:PrintersKey = Get-DhcpScopeKey $script:TimingPrinters
        $script:NordKey = Get-DhcpScopeKey $script:TimingNord
    }

    It 'Get-DhcpTimingServer: a whole address, only the groups it looked in, each with when its last read came in' {
        $result = [pscustomobject]@{ Hits = @{ Leases = @{ $script:PostesKey = 1 }; Reservations = @{ $script:PostesKey = 0 } }; Failed = @() }
        $arrived = @{ "scope|$($script:PostesKey)" = 120; 'server|dhcp-01.demo.local' = 30; 'server|dhcp-03.demo.local' = 40; "scope|$($script:NordKey)" = 900 }
        $lines = @(Get-DhcpTimingServer $script:TimingGroups (Get-TestAll $script:TimingGroups) ([pscustomobject]@{ Result = $result }) '10.0.1.11' '' $arrived)
        $lines.Count | Should -Be 2 -Because 'no scope of Nord can hold 10.0.1.11: it wasn''t looked in'
        $lines[0].Name | Should -Be 'DHCP-01 ⇄ DHCP-02'
        $lines[0].At | Should -Be 120 -Because 'the last of its reads the search waited for, not Nord''s'
        $lines[0].Scopes | Should -Be 1
        $lines[0].Leases | Should -Be 1
        $lines[0].Failed | Should -BeFalse
        $lines[1].Name | Should -Be 'DHCP-03'
        $lines[1].Failed | Should -BeTrue
        $lines[1].Scopes | Should -Be 0
    }

    It 'Get-DhcpTimingServer: any other text looks in every scope; nothing read meanwhile is in memory, all scopes failed is unreadable' {
        $result = [pscustomobject]@{
            Hits = @{ Leases = @{ $script:PostesKey = 3; $script:PrintersKey = 2 }; Reservations = @{ $script:PostesKey = 1; $script:PrintersKey = 0 } }
            Failed = @($script:NordKey)
        }
        $lines = @(Get-DhcpTimingServer $script:TimingGroups (Get-TestAll $script:TimingGroups) ([pscustomobject]@{ Result = $result }) 'ord' '' @{})
        $lines.Count | Should -Be 3
        $null -eq $lines[0].At | Should -BeTrue -Because 'its scopes were all read before the search'
        $lines[0].Scopes | Should -Be 2
        $lines[0].Leases | Should -Be 5
        $lines[0].Reservations | Should -Be 1
        $lines[2].Name | Should -Be 'DHCP-NORD'
        $lines[2].Failed | Should -BeTrue -Because 'its one scope searched couldn''t be read'
        # Not added: not in the lines.
        @(Get-DhcpTimingServer $script:TimingGroups @(Get-TestAll $script:TimingGroups | Where-Object { $_ -notlike 'dhcp-nord.*' }) ([pscustomobject]@{ Result = $result }) 'ord' '' @{}).Count | Should -Be 2
    }

    It 'Get-DhcpTimingServer: a scope shown is its group''s line, with its read''s rows' {
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @(1, 2) @(3)
        $model = [pscustomobject]@{ Result = $null; Read = $read }
        $lines = @(Get-DhcpTimingServer $script:TimingGroups (Get-TestAll $script:TimingGroups) $model '' $script:PostesKey @{ "scope|$($script:PostesKey)" = 75 })
        $lines.Count | Should -Be 1
        $lines[0].Name | Should -Be 'DHCP-01 ⇄ DHCP-02'
        $lines[0].At | Should -Be 75
        $lines[0].Scopes | Should -Be 1
        $lines[0].Leases | Should -Be 2
        $lines[0].Reservations | Should -Be 1
        $failed = [pscustomobject]@{ Result = $null; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'hors service') }
        @(Get-DhcpTimingServer $script:TimingGroups (Get-TestAll $script:TimingGroups) $failed '' $script:PostesKey @{})[0].Failed | Should -BeTrue
    }

    It 'Get-DhcpTimingTable: the other pages'' table, with DHCP, Étendues and the rows of the grid shown, and AD once it''s done' {
        $timing = @{
            Grid = 85; AD = 56; ADCount = 1
            Servers = @(
                [pscustomobject]@{ Name = 'DHCP-01 ⇄ DHCP-02'; At = 120; Scopes = 4; Leases = 12; Reservations = 1; Failed = $false }
                [pscustomobject]@{ Name = 'DHCP-03'; At = $null; Scopes = 0; Leases = 0; Reservations = 0; Failed = $true }
                [pscustomobject]@{ Name = 'DHCP-NORD'; At = $null; Scopes = 2; Leases = 3; Reservations = 0; Failed = $false }
            )
        }
        $table = Get-DhcpTimingTable $timing 'Leases' $true
        $table.Columns | Should -Be 'DHCP', 'Étendues', 'Baux'
        $table.Domains[0].Cells | Should -Be '120 ms', '4', '12'
        $table.Domains[1].Cells | Should -Be 'illisible', '0', '0'
        $table.Domains[2].Cells | Should -Be 'en mémoire', '2', '3'
        $table.Grid | Should -Be '85 ms'
        $table.Extra[0].Name | Should -Be 'Emplacement AD'
        $table.Extra[0].Text | Should -Be '56 ms'
        $table.Lines | Should -Be @(
            'DHCP-01 ⇄ DHCP-02 : DHCP 120 ms, étendues : 4, baux : 12'
            'DHCP-03 : DHCP illisible, étendues : 0, baux : 0'
            'DHCP-NORD : DHCP en mémoire, étendues : 2, baux : 3'
            'Grille : 85 ms'
            'Emplacement AD : 56 ms'
        )
        $reservations = Get-DhcpTimingTable $timing 'Reservations' $false
        $reservations.Columns[2] | Should -Be 'Réservations'
        $reservations.Domains[0].Cells[2] | Should -Be '1'
        @($reservations.Extra).Count | Should -Be 0 -Because 'AD''s lookup is still under way'
        $reservations.Lines[-1] | Should -Be 'Grille : 85 ms'
        $reservations.Lines[0] | Should -Be 'DHCP-01 ⇄ DHCP-02 : DHCP 120 ms, étendues : 4, réservations : 1'
        $timing.ADCount = 0
        @((Get-DhcpTimingTable $timing 'Leases' $true).Extra).Count | Should -Be 0 -Because 'AD wasn''t asked'
    }

    It 'New-SearchTimingTip draws the extra lines under the grid''s' {
        $table = Get-DhcpTimingTable @{ Grid = 85; AD = 56; ADCount = 1; Servers = @([pscustomobject]@{ Name = 'DHCP-03'; At = 10; Scopes = 1; Leases = 1; Reservations = 0; Failed = $false }) } 'Leases' $true
        $grid = (New-SearchTimingTip $table).Content
        $texts = @($grid.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] } | ForEach-Object Text)
        $texts[-2..-1] | Should -Be 'Emplacement AD', '56 ms'
        $grid.RowDefinitions.Count | Should -Be 5 -Because 'the header, the line, the rule, the grid and AD'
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
        function Get-RailLabel { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { $_.Children[0].Children[0].Children[0].Text }) }
        function Get-RailScope { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { foreach ($child in $_.Children) { if ($child -is [System.Windows.Controls.Button]) { $child.FindName('scope_name').Text } } }) }
        function Invoke-TestExport {
            # Exporter on the page shown, to a file of the test's own, read back as the rows an Excel would show.
            $env:REPERE_FAKEAD = '1'
            $script:useFakeAD = $true
            $path = Join-Path $TestDrive "$([guid]::NewGuid()).csv"
            $env:REPERE_EXPORT_PATH = $path
            try {
                Export-DhcpRow
                Import-Csv -LiteralPath $path -Delimiter (Get-Culture).TextInfo.ListSeparator -Encoding utf8
            }
            finally {
                Remove-Item Env:\REPERE_EXPORT_PATH -ErrorAction Ignore
                Remove-Item Env:\REPERE_FAKEAD -ErrorAction Ignore
                $script:useFakeAD = $false
            }
        }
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
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^10\.0\.1\.0/24 · 10\.0\.1\.\d+ – 10\.0\.1\.\d+ · bail : 8 jours · DHCP-01 ⇄ DHCP-02$'
        $script:Root.FindName('dhcp_main').Visibility | Should -Be 'Visible'
    }

    It 'Says in the rail the server it cannot read, in its place' {
        Enter-DhcpPage
        Wait-DhcpPage
        $refused = @($script:DhcpPage.Groups | Where-Object { $_.Label -eq 'DHCP-03' })[0]
        $refused.Problem | Should -Be 'accès refusé (Utilisateurs DHCP)'
        $block = $script:Root.FindName('dhcp_rail').Children[1]
        @($block.Children[0].Children[0].Children | ForEach-Object Text) | Should -Be 'DHCP-03', 'accès refusé (Utilisateurs DHCP)'
    }

    It 'Gives no count of a scope still being read, nor of one that couldn''t be: « 0 baux » would say it''s empty' {
        Enter-DhcpPage
        $script:Root.FindName('dhcp_count').Text | Should -BeExactly '' -Because 'the servers are still being read'
        $script:Root.FindName('dhcp_mode_leases').Content | Should -BeExactly 'Baux'
        Wait-DhcpPage
        $scope = @($script:DhcpPage.Groups.Scopes | Where-Object { $_.Name -eq 'Wi-Fi invités' })[0]
        Select-DhcpScope (Get-DhcpScopeKey $scope)
        Get-DhcpScopeRead $scope | Should -BeNullOrEmpty -Because 'its read is still under way'
        $script:Root.FindName('dhcp_count').Text | Should -BeExactly 'Wi-Fi invités'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_count').Text | Should -Match '^\d+ baux · Wi-Fi invités · lu à '
        (Get-DhcpScopeRead $scope).Problem = 'ne répond pas'
        $script:DhcpPage.ReadVersion++
        Update-DhcpGrid
        $script:Root.FindName('dhcp_count').Text | Should -BeExactly 'Wi-Fi invités'
    }

    It 'Reads the scope chosen once, and shows its leases with their AD location, the strip and the counts' {
        Enter-DhcpPage
        Wait-DhcpPage
        @(Get-RowName).Count | Should -Be 17
        $script:Root.FindName('dhcp_mode_leases').Content | Should -Be 'Baux (17)'
        $script:Root.FindName('dhcp_mode_reservations').Content | Should -Be 'Réservations (1)'
        $script:Root.FindName('dhcp_strip').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_strip_leases').Text | Should -Match 'baux?$'
        # The scope is read from the first of the pair to have answered with its scopes, which isn't always DHCP-01: on a busy
        # machine DHCP-02's list may come first. The count says the one the rows came from, and the read says it too.
        $read = Get-DhcpScopeRead (Get-DhcpSelectedScope)
        $from = if ($read.PSObject.Properties['From']) { $read.From } else { $read.Server }
        $from | Should -BeIn 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        $script:Root.FindName('dhcp_count').Text | Should -BeExactly "17 baux · Postes · lu à $($read.ReadAt.ToString('HH:mm')) sur $(Get-DhcpShortName $from)"
        $rows = @($script:DhcpPage.Leases.Rows)
        $ord = @($rows | Where-Object { $_.Name -eq 'ORD-01' })[0]
        $ord.ADKind | Should -Be 'Found'
        $ord.ADText | Should -BeExactly 'demo.local/Postes'
        $ord.ADComputer.DistinguishedName | Should -BeExactly 'CN=ORD-01,OU=Postes,DC=demo,DC=local'
        @($rows | Where-Object { $_.ADKind -eq '' }).Count | Should -Be 0 -Because 'AD has answered for every name'
    }

    It 'Asks AD on the search runspaces, once for all the names, and not again for names it answered' {
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'ad-calls.log'
        $calls = { if (Test-Path $env:REPERE_FAKEAD_LOG) { @(Get-Content $env:REPERE_FAKEAD_LOG | ConvertFrom-Json | Where-Object Command -EQ 'Get-ADComputer').Count } else { 0 } }
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpPage.ADCache.ContainsKey('ord-01.demo.local') | Should -BeTrue -Because 'the cache finds a name whatever its case'
        $script:DhcpPage.ADCache.ContainsKey('ORD-01.DEMO.LOCAL') | Should -BeTrue
        $before = & $calls
        $before | Should -BeGreaterThan 0
        $before | Should -BeLessOrEqual 2 -Because 'one query for each domain, for every name at once'
        $names = $script:DhcpPage.ADCache.Count
        Set-DhcpMode 'Reservations'
        Wait-DhcpPage
        Set-DhcpMode 'Leases'
        Wait-DhcpPage
        & $calls | Should -Be $before -Because 'the names were answered: Baux and Réservations ask nothing'
        $script:DhcpPage.ADCache.Count | Should -Be $names
        $script:DhcpPage.ADPending.Count | Should -Be 0
    }

    It 'Fills the rows of both grids when AD answers, whichever is shown: Baux, Réservations, Baux before it does' {
        $env:REPERE_FAKEAD_SLOW = 'demo.local=1500'
        try {
            Enter-DhcpPage
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            while (-not @($script:DhcpPage.Leases.Rows).Count -and $watch.Elapsed.TotalSeconds -lt 30) { Start-Sleep -Milliseconds 50; Complete-BackgroundRead }
            @($script:DhcpPage.Leases.Rows).Count | Should -Be 17
            $script:DhcpPage.ADBusy | Should -BeTrue -Because 'the lookup of the leases'' names is still under way'
            Set-DhcpMode 'Reservations'
            Wait-DhcpPage
            Set-DhcpMode 'Leases'
            Wait-DhcpPage
        }
        finally { Remove-Item Env:\REPERE_FAKEAD_SLOW -ErrorAction Ignore }
        @($script:DhcpPage.Leases.Rows | Where-Object { $_.ADKind -eq '' -and $_.LookupName }).Count | Should -Be 0 -Because 'AD answered while the reservations were shown'
        @($script:DhcpPage.Reservations.Rows | Where-Object { $_.ADKind -eq '' -and $_.LookupName }).Count | Should -Be 0 -Because 'their names were asked when they came on show'
        @($script:DhcpPage.Leases.Rows | Where-Object { $_.Name -eq 'ORD-01' })[0].ADKind | Should -Be 'Found'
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
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Étendue inactive : elle ne donne pas d''adresses.'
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
        # A whole address is looked for in the scopes that can hold it: Postes alone, the pair's.
        $script:Root.FindName('dhcp_subtitle').Text | Should -BeExactly 'Dans 1 étendue de DHCP-01, DHCP-02 et DHCP-NORD'
        $grid = $script:Root.FindName('dhcp_grid')
        @($grid.Columns | Where-Object { [string]$_.Header -in 'Serveur', 'Étendue' } | ForEach-Object Visibility) | Should -Be 'Visible', 'Visible'
        # Every scope was read for it, and the rail counts the hits.
        $script:Root.FindName('dhcp_count').Text | Should -Match 'étendues lues : (\d+) sur \1(, dont \d+ illisibles?)? · lu à \d\d:\d\d$'
        $badges = @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { foreach ($child in $_.Children) { if ($child -is [System.Windows.Controls.Button]) { $child.FindName('scope_hits_text').Text } } })
        $badges | Should -Contain '1'
    }

    It 'Times the scope shown and each search as the other pages do: « · en N ms », with where the time went in its tooltip' {
        $ms = '[\d\u202F\u00A0 ]+ ms'
        $time = $script:Root.FindName('dhcp_time')
        $help = { param($Target) @([System.Windows.Automation.AutomationProperties]::GetHelpText($Target) -split "`n") }
        Enter-DhcpPage
        Wait-DhcpPage
        $time.Text | Should -Match "^· en $ms$"
        $time.ToolTip | Should -BeOfType [System.Windows.Controls.ToolTip]
        $lines = & $help $time
        $lines[0] | Should -Match "^DHCP-01 ⇄ DHCP-02 : DHCP $ms, étendues : 1, baux : 17$" -Because 'the scope chosen, read after its servers'
        $lines[-2] | Should -Match "^Grille : $ms$"
        $lines[-1] | Should -Match "^Emplacement AD : $ms$" -Because 'AD answered for the leases'' names'
        # A whole address: the scope that can hold it was read already, the refused server is said, Nord isn't looked in.
        $script:Root.FindName('dhcp_query').Text = '10.0.1.11'
        Start-DhcpSearch
        Wait-DhcpPage
        $time.Text | Should -Match "^· en $ms$"
        $lines = & $help $time
        $lines[0..1] | Should -Be 'DHCP-01 ⇄ DHCP-02 : DHCP en mémoire, étendues : 1, baux : 1', 'DHCP-03 : DHCP illisible, étendues : 0, baux : 0'
        $lines.Count | Should -Be 3 -Because 'the name found was already known to AD: no lookup, no AD line'
        # Any other text: every scope, those not read yet are read for it.
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        Wait-DhcpPage
        $lines = & $help $time
        $lines[0] | Should -Match "^DHCP-01 ⇄ DHCP-02 : DHCP $ms, étendues : 4, baux : \d+$"
        $lines | Should -Contain 'DHCP-03 : DHCP illisible, étendues : 0, baux : 0'
        @($lines -match "^DHCP-NORD : DHCP $ms, étendues : 2, baux : \d+$").Count | Should -Be 1
        # Réservations: the same search's time, under its grid, with its rows.
        Set-DhcpMode 'Reservations'
        $reservationsTime = $script:Root.FindName('dhcpr_time')
        $reservationsTime.Text | Should -Match "^· en $ms$"
        $time.Text | Should -Be ''
        (& $help $reservationsTime)[0] | Should -Match "^DHCP-01 ⇄ DHCP-02 : DHCP $ms, étendues : 4, réservations : \d+$"
        # Actualiser times it all again, from the servers' reads.
        $before = $script:DhcpPage.Timing
        Invoke-DhcpRefresh
        $reservationsTime.Text | Should -Be ''
        [object]::ReferenceEquals($before, $script:DhcpPage.Timing) | Should -BeFalse
        Wait-DhcpPage
        $reservationsTime.Text | Should -Match "^· en $ms$"
        (& $help $reservationsTime)[0] | Should -Match "^DHCP-01 ⇄ DHCP-02 : DHCP $ms, étendues : 4, réservations : \d+$" -Because 'everything was read again'
    }

    It 'Finds a MAC fragment, and Baux and Réservations count the hits of each' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = '5d:0a:12:01'
        Start-DhcpSearch
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows).Count | Should -BeGreaterThan 0
        @($script:DhcpPage.Leases.Rows | Where-Object { $_.MAC -notlike '*5D-0A-12-01*' }).Count | Should -Be 0 -Because 'every row found has the MAC fragment'
        $script:Root.FindName('dhcp_mode_leases').Content | Should -Match '^Baux \(\d+\)$'
        $script:Root.FindName('dhcp_mode_reservations').Content | Should -Match '^Réservations \(\d+\)$'
        # Not an address: every scope of the servers read is searched, and the subtitle counts them.
        $script:Root.FindName('dhcp_subtitle').Text | Should -BeExactly "Dans les $($script:DhcpPage.Model.Result.Total) étendues de DHCP-01, DHCP-02 et DHCP-NORD"
        $script:DhcpPage.Model.Result.Total | Should -Be 6 -Because 'the pair''s 4 scopes once, and Nord''s 2'
    }

    It 'A search started before the servers are read waits for them, and says so' {
        # As Voir dans DHCP does, from Propriétés, when the tab hasn't read its servers yet.
        Enter-DhcpPage
        $script:DhcpPage.ListReading | Should -BeTrue
        $script:Root.FindName('dhcp_query').Text = '10.0.1.11'
        Start-DhcpSearch
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Lecture des serveurs…' -Because 'the list is still to come'
        # The list in, the servers not yet: not « Aucun bail ne contient… », which isn't known.
        $env:REPERE_FAKEAD_DHCP_DELAY = '1'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while ($watch.Elapsed.TotalSeconds -lt 30 -and $script:DhcpPage.ListReading) { Start-Sleep -Milliseconds 50; Complete-BackgroundRead }
        $script:DhcpPage.ListReading | Should -BeFalse
        Get-DhcpServerCache 'dhcp-01.demo.local' | Should -BeNullOrEmpty
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Recherche dans les étendues…'
        Wait-DhcpPage
        $script:DhcpPage.Leases.Rows[0].IPAddress | Should -Be '10.0.1.11'
    }

    It 'Says why the grid is empty when no server checked could be read' {
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-01,dhcp-02,dhcp-03,dhcp-nord'
        Enter-DhcpPage
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Lecture des serveurs…' -Because 'nothing is said to be checked before the list is in'
        Wait-DhcpPage
        $script:DhcpPage.Selected | Should -BeNullOrEmpty
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Aucune étendue lisible : la raison est à gauche.'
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

    It 'Removing a group takes its scopes at once, keeps the choice, and asks its servers nothing more' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'calls.log'
        $script:Root.FindName('dhcp_add').Visibility | Should -Be 'Collapsed' -Because 'every server is added'
        Remove-DhcpGroup 'dhcp-01.demo.local+dhcp-02.demo.local'
        Get-RailScope | Should -Not -Contain 'Wi-Fi invités'
        Get-RailScope | Should -Contain 'Nord – Postes'
        Get-RailLabel | Should -Be 'DHCP-03', 'DHCP-NORD'
        Get-DhcpServerChoice | Should -Be 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
        $script:DhcpPage.Selected | Should -Be 'dhcp-nord.nord.demo.local|10.0.2.0' -Because 'the scope chosen went with its group'
        # Ajouter des serveurs… offers it back, the pair as one entry: it was read.
        $script:Root.FindName('dhcp_add').Visibility | Should -Be 'Visible'
        @(Get-DhcpPickGroup | ForEach-Object Label) | Should -Be 'DHCP-01 ⇄ DHCP-02'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        Wait-DhcpPage
        $calls = if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw } else { '' }
        $calls | Should -Not -Match 'dhcp-0[12]' -Because 'nothing is asked of a server removed, not even by a search'
        $calls | Should -Match 'dhcp-nord'
    }
    It 'Builds again only the block of the group that changed: the others keep theirs, buttons and all' {
        Enter-DhcpPage
        Wait-DhcpPage
        $panel = $script:Root.FindName('dhcp_rail')
        $before = @($panel.Children)
        $before.Count | Should -Be 3
        $button = $script:DhcpPage.RailItems['dhcp-01.demo.local|10.0.1.0']
        $refused = @($script:DhcpPage.Groups | Where-Object { $_.Label -eq 'DHCP-03' })[0]
        Remove-DhcpGroup $refused.Id
        $after = @($panel.Children)
        $after.Count | Should -Be 2 -Because 'DHCP-03 is removed'
        [object]::ReferenceEquals($before[0], $after[0]) | Should -BeTrue -Because 'the pair''s block didn''t change'
        [object]::ReferenceEquals($before[2], $after[1]) | Should -BeTrue
        [object]::ReferenceEquals($button, $script:DhcpPage.RailItems['dhcp-01.demo.local|10.0.1.0']) | Should -BeTrue
        # A full rebuild (RailKey '', as Actualiser does) builds every block anew.
        $script:DhcpPage.RailKey = ''
        Update-DhcpRail
        [object]::ReferenceEquals($after[0], $panel.Children[0]) | Should -BeFalse
        $script:DhcpPage.RailItems['dhcp-01.demo.local|10.0.1.0'] | Should -Not -BeNullOrEmpty
    }

    It 'F5 empties the rail, and what had the keys there gets them back in the rail that comes next, if they went nowhere else' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:FocusRecord = @{ Id = 'dhcp_scope_test'; Block = 1 }
        $script:FocusGiven = $false
        $script:FocusAsked = @()
        # The keys on a scope of the rail as it was, once: the rails after it are built while they're nowhere.
        Mock Get-DhcpRailFocus { if (-not $script:FocusGiven -and $Panel.Children.Count -gt 0) { $script:FocusGiven = $true; $script:FocusRecord } }
        Mock Find-DhcpRailElement { $script:FocusAsked += , @{ Id = $Focus.Id; Same = [bool]$Same }; $null }
        Mock Test-DhcpFocusFree { $true }
        Invoke-DhcpRefresh
        $script:DhcpPage.RailFocus | Should -Be $script:FocusRecord -Because 'the rail was emptied while the servers are read again'
        Wait-DhcpPage
        @($script:FocusAsked | ForEach-Object { $_.Id } | Select-Object -Unique) | Should -BeExactly 'dhcp_scope_test'
        $script:FocusAsked[-1].Same | Should -BeFalse -Because 'every server is back without it: what is in its place will do'
        @($script:FocusAsked | Where-Object { -not $_.Same }).Count | Should -Be 1 -Because 'until then, only that scope will'
        $script:DhcpPage.RailFocus | Should -BeNullOrEmpty
        # The keys went to the search box meanwhile: the rail doesn't take them back.
        $script:FocusGiven = $false
        $script:FocusAsked = @()
        Mock Test-DhcpFocusFree { $false }
        Invoke-DhcpRefresh
        Wait-DhcpPage
        @($script:FocusAsked).Count | Should -Be 0
        $script:DhcpPage.RailFocus | Should -BeNullOrEmpty
    }

    It 'After F5, the first server back does not get the keys of a scope still to come: its Retirer would be pressed by Espace' {
        Enter-DhcpPage
        Wait-DhcpPage
        $panel = $script:Root.FindName('dhcp_rail')
        $here = [System.Windows.Automation.AutomationProperties]::GetAutomationId($script:DhcpPage.RailItems['dhcp-01.demo.local|10.0.4.0'])
        $gone = @{ Id = 'dhcp_scope_gone'; Block = 0 }
        Find-DhcpRailElement $panel $gone -Same | Should -BeNullOrEmpty
        [System.Windows.Automation.AutomationProperties]::GetAutomationId((Find-DhcpRailElement $panel @{ Id = $here; Block = 2 } -Same)) | Should -BeExactly $here
        [System.Windows.Automation.AutomationProperties]::GetAutomationId((Find-DhcpRailElement $panel $gone)) | Should -BeLike 'dhcp_remove_*'
        Mock Test-DhcpFocusFree { $true }
        Mock Test-DhcpReadPending { $true }
        $script:DhcpPage.RailFocus = $gone
        Restore-DhcpRailFocus $panel
        $script:DhcpPage.RailFocus | Should -Be $gone -Because 'a server is still read: it may bring the scope'
        Mock Test-DhcpReadPending { $false }
        Restore-DhcpRailFocus $panel
        $script:DhcpPage.RailFocus | Should -BeNullOrEmpty
        # The keys went somewhere else: nothing is kept for later either.
        Mock Test-DhcpFocusFree { $false }
        Mock Test-DhcpReadPending { $true }
        $script:DhcpPage.RailFocus = $gone
        Restore-DhcpRailFocus $panel
        $script:DhcpPage.RailFocus | Should -BeNullOrEmpty
    }

    It 'Actualiser keeps the servers as the page has them: a server removed whose choice couldn''t be saved isn''t asked again' {
        Mock Save-DhcpServerChoice { $false }
        Enter-DhcpPage
        Wait-DhcpPage
        Remove-DhcpGroup 'dhcp-01.demo.local+dhcp-02.demo.local'
        Get-DhcpServerChoice | Should -Be $script:AllServers -Because 'the save failed: parametres.json still has every server'
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'refresh-calls.log'
        Invoke-DhcpRefresh
        Wait-DhcpPage
        $script:DhcpPage.Saved | Should -Be 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
        $calls = if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw } else { '' }
        $calls | Should -Not -Match 'dhcp-0[12]' -Because 'a server removed is never asked'
        $calls | Should -Match 'dhcp-nord'
    }
    It 'Adding it again reads it again only if it was not read, and keeps the choice' {
        Enter-DhcpPage
        Wait-DhcpPage
        Remove-DhcpGroup 'dhcp-01.demo.local+dhcp-02.demo.local'
        Wait-DhcpPage
        Add-DhcpChoice @(Get-DhcpPickGroup)
        Get-DhcpServerChoice | Should -Be 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local', 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        Get-RailScope | Should -Contain 'Wi-Fi invités'
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0 -Because 'it is in the cache'
        $script:Root.FindName('dhcp_add').Visibility | Should -Be 'Collapsed' -Because 'there''s none left to add'
    }

    It 'Starts with the servers as they were kept: a server not added is not read at all' {
        $null = Save-DhcpServerChoice @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local')
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'calls2.log'
        Enter-DhcpPage
        Wait-DhcpPage
        $calls = if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw } else { '' }
        $calls | Should -Not -Match 'dhcp-nord'
        Get-RailLabel | Should -Not -Contain 'DHCP-NORD'
        Get-RailScope | Should -Not -Contain 'Nord – Postes'
        @(Get-DhcpPickGroup | ForEach-Object Label) | Should -Be 'DHCP-NORD'
    }

    It 'With none added, reads no server: the rail has only Ajouter des serveurs…, which offers each of them' {
        $null = Save-DhcpServerChoice @()
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
        Enter-DhcpPage
        Wait-DhcpPage
        $calls = if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw } else { '' }
        $calls | Should -Not -Match 'Get-DhcpServerv4' -Because 'only AD''s list was read'
        @(Get-RailLabel).Count | Should -Be 0
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Aucun serveur ajouté : ajoutez-en un à gauche.'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Be 'Aucun serveur ajouté'
        $script:Root.FindName('dhcp_add').Visibility | Should -Be 'Visible'
        # A pair never read is two entries: nothing says yet that they're one.
        @(Get-DhcpPickGroup | ForEach-Object Label) | Should -Be 'DHCP-01', 'DHCP-02', 'DHCP-03', 'DHCP-NORD'
    }

    It 'Ajouter des serveurs…: what''s ticked stays so while the filter hides it, and Ajouter adds it' {
        $null = Save-DhcpServerChoice @()
        Enter-DhcpPage
        Wait-DhcpPage
        $pick = New-DhcpAddPick @(Get-DhcpPickGroup)
        $box = $pick.Content.FindName('dhcp_add_filter')
        $box.Tag | Should -BeExactly 'Filtrer les serveurs' -Because 'Text.Bare shows the Tag as the placeholder'
        $box.Text = 'nord'
        @($pick.List.Items | ForEach-Object Name) | Should -Be 'DHCP-NORD' -Because 'typing filters'
        $box.Text = ''
        @($pick.List.Items).Count | Should -Be 4
        @($pick.List.Items | ForEach-Object Details) | Should -Be 'demo.local', 'demo.local', 'demo.local', 'nord.demo.local'
        $null = $pick.List.SelectedItems.Add($pick.List.Items[0])
        Set-DhcpAddFilter $pick 'NORD'
        @($pick.List.Items | ForEach-Object Name) | Should -Be 'DHCP-NORD'
        @($pick.Picked | ForEach-Object Name) | Should -Be 'DHCP-01' -Because 'hidden by the filter, it''s still ticked'
        $null = $pick.List.SelectedItems.Add($pick.List.Items[0])
        Set-DhcpAddFilter $pick 'dhcp-02.demo'
        @($pick.List.Items | ForEach-Object Name) | Should -Be 'DHCP-02' -Because 'a server''s DNS name is searched too'
        Set-DhcpAddFilter $pick ''
        @($pick.List.SelectedItems | ForEach-Object Name | Sort-Object) | Should -Be 'DHCP-01', 'DHCP-NORD' -Because 'they show ticked again'
        $null = $pick.List.SelectedItems.Remove($pick.List.Items[0])
        @($pick.Picked | ForEach-Object Name) | Should -Be 'DHCP-NORD'
        Add-DhcpChoice @($pick.Picked | ForEach-Object Group)
        Wait-DhcpPage
        Get-DhcpServerChoice | Should -Be 'dhcp-nord.nord.demo.local'
        Get-RailLabel | Should -Be 'DHCP-NORD'
        Get-RailScope | Should -Contain 'Nord – Postes'
    }

    It 'A server added brings its failover partner once the pair is known: one entry, read and removed together' {
        $null = Save-DhcpServerChoice @('dhcp-02.demo.local')
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpPage.Added | Should -Contain 'dhcp-01.demo.local'
        Get-RailLabel | Should -Be 'DHCP-01 ⇄ DHCP-02'
        Get-DhcpServerChoice | Should -Be 'dhcp-02.demo.local' -Because 'the partner is read with it, not saved'
        @(Get-DhcpPickGroup | ForEach-Object Label) | Should -Be 'DHCP-03', 'DHCP-NORD'
        Remove-DhcpGroup 'dhcp-01.demo.local+dhcp-02.demo.local'
        @(Get-DhcpServerChoice).Count | Should -Be 0
        @(Get-RailLabel).Count | Should -Be 0
    }

    It 'A site with one or two servers reads them all, with nothing to add nor remove' {
        $null = Save-DhcpServerChoice @()
        $list = Get-DhcpServerList
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @($list.Servers | Where-Object { $_.Name -like 'dhcp-0[12].*' }); NoFqdn = @(); Problem = ''; ReadAt = [datetime]::Now })
        Enter-DhcpPage
        Wait-DhcpPage
        Get-RailLabel | Should -Be 'DHCP-01 ⇄ DHCP-02'
        $script:Root.FindName('dhcp_add').Visibility | Should -Be 'Collapsed'
        @($script:Root.FindName('dhcp_rail').Children[0].Children[0].Children | Where-Object { $_ -is [System.Windows.Controls.Button] }).Count | Should -Be 0 -Because 'no Retirer'
        Get-RailScope | Should -Contain 'Wi-Fi invités'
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

    It 'Copies a name Excel would take for a formula behind an apostrophe, as Exporter writes it' {
        Enter-DhcpPage
        Wait-DhcpPage
        $grid = $script:Root.FindName('dhcp_grid')
        $row = @($script:DhcpPage.Leases.Rows | Where-Object { $_.Name } | Select-Object -First 1)[0]
        $row.Name = '=HYPERLINK("http://exemple.test","ORD-01")'
        $grid.SelectedItem = $row
        Copy-DhcpText 'Name'
        (Get-Clipboard) | Should -BeExactly '''=HYPERLINK("http://exemple.test","ORD-01")'
        Copy-DhcpText 'IPAddress'
        (Get-Clipboard) | Should -BeExactly $row.IPAddress
        # A value with a line break is one line: its second line would be a cell of its own, and a formula.
        $row.MAC = "AB`r`n=cmd|' /C calc'!A0"
        Copy-DhcpText 'MAC'
        @(Get-Clipboard) | Should -BeExactly "AB =cmd|' /C calc'!A0"
        $row.MAC = "`r`n=1+1"
        Copy-DhcpText 'MAC'
        @(Get-Clipboard) | Should -BeExactly ' =1+1' -Because 'a leading space: Excel takes it as text'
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
            # Expire as a date, as the other pages export theirs; empty for the reserved computer's lease, which never ends.
            @($rows | Where-Object { $_.Expire -notmatch '^(\d{4}-\d\d-\d\d \d\d:\d\d)?$' }).Count | Should -Be 0
            @($rows | Where-Object { $_.'Adresse IP' -eq '10.0.1.18' })[0].Expire | Should -BeExactly ''
            $lease = @($script:DhcpPage.Leases.Rows | Where-Object { $_.IPAddress -eq '10.0.1.11' })[0]
            @($rows | Where-Object { $_.'Adresse IP' -eq '10.0.1.11' })[0].Expire | Should -BeExactly $lease.Expires.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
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
        # The read of the scope chosen, from whichever partner listed it first: after Actualiser, DHCP-02's list may come
        # first on a busy machine, and the scope is then read from DHCP-02 and kept under it.
        $before = Get-DhcpScopeRead (Get-DhcpSelectedScope)
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'refresh.log'
        Invoke-DhcpRefresh
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Match '^Lecture '
        Wait-DhcpPage
        $after = Get-DhcpScopeRead (Get-DhcpSelectedScope)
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

    It 'Says in the count which server gave the rows: the partner, when the first could not' {
        Enter-DhcpPage
        Wait-DhcpPage
        $scope = @($script:DhcpPage.Groups[0].Scopes | Where-Object { $_.ScopeId -eq '10.0.8.0' })[0]
        $item = @{ Key = "scope|$(Get-DhcpScopeKey $scope)"; Kind = 'Scope'; Target = $scope.Server; Why = 'Select'; Epoch = $script:DhcpPage.Epoch; Server = $scope.Server; ScopeId = $scope.ScopeId; ScopeName = $scope.Name; Partner = $scope.Partner }
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue $item
        $null = Get-DhcpQueueStart $script:DhcpPage.Queue
        Complete-DhcpRead $item $null 'hors service' $false
        Invoke-DhcpQueue
        Wait-DhcpPage
        $kept = Get-DhcpScopeCache $scope.Server $scope.ScopeId
        $kept.Server | Should -Be 'dhcp-01.demo.local'
        $kept.From | Should -Be 'dhcp-02.demo.local'
        Select-DhcpScope (Get-DhcpScopeKey $scope)
        Wait-DhcpPage
        $script:Root.FindName('dhcp_count').Text | Should -Match '^\d+ baux · Imprimantes · lu à \d\d:\d\d sur DHCP-02$'
    }

    It 'Says why each server of the pair failed, once when it is the same reason' {
        Enter-DhcpPage
        Wait-DhcpPage
        $scope = @($script:DhcpPage.Groups[0].Scopes | Where-Object { $_.ScopeId -eq '10.0.8.0' })[0]
        $first = ConvertTo-FrenchError 'hors service'
        $item = @{
            Key = "scope|$(Get-DhcpScopeKey $scope)"; Kind = 'Scope'; Target = $scope.Partner; Why = 'Select'; Epoch = $script:DhcpPage.Epoch; Server = $scope.Server; ScopeId = $scope.ScopeId
            ScopeName = $scope.Name; Partner = ''; FirstServer = $scope.Server; FirstProblem = $first
        }
        Complete-DhcpRead $item $null 'accès refusé' $false
        (Get-DhcpScopeCache $scope.Server $scope.ScopeId).Problem | Should -BeExactly "DHCP-01 : $first ; DHCP-02 : $(ConvertTo-FrenchError 'accès refusé')"
        Complete-DhcpRead $item $null 'hors service' $false
        (Get-DhcpScopeCache $scope.Server $scope.ScopeId).Problem | Should -BeExactly $first
        Wait-DhcpPage
    }

    It 'Asks the partner of a pair through the first server''s failure end to end, and both reasons are kept when it fails too' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-02'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.12.0'
        Wait-DhcpPage
        $problem = (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.12.0').Problem
        $problem | Should -BeExactly 'DHCP-01 : le serveur ne répond pas ; DHCP-02 : accès refusé (Utilisateurs DHCP)'
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly "Étendue illisible : $problem"
    }

    It 'Does not ask a partner AD doesn''t list (a failover may name it by an address): the scope says why the first failed' {
        Enter-DhcpPage
        Wait-DhcpPage
        $scope = @($script:DhcpPage.Groups[0].Scopes | Where-Object { $_.ScopeId -eq '10.0.8.0' })[0]
        $item = @{ Key = "scope|$(Get-DhcpScopeKey $scope)"; Kind = 'Scope'; Target = $scope.Server; Why = 'Select'; Epoch = $script:DhcpPage.Epoch; Server = $scope.Server; ScopeId = $scope.ScopeId; ScopeName = $scope.Name; Partner = '10.0.0.2' }
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue $item
        $null = Get-DhcpQueueStart $script:DhcpPage.Queue
        Complete-DhcpRead $item $null 'hors service' $false
        (Get-DhcpScopeCache $scope.Server $scope.ScopeId).Problem | Should -BeExactly (ConvertTo-FrenchError 'hors service')
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue) | Should -Not -Contain '10.0.0.2'
        $script:DhcpPage.Queue.Servers['10.0.0.2'] | Should -BeNullOrEmpty
        Wait-DhcpPage
    }

    It 'Actualiser keeps a server busy with a read still under way, and frees it when that read ends' {
        Enter-DhcpPage
        Wait-DhcpPage
        $old = @{ Key = 'scope|dhcp-01.demo.local|10.0.12.0'; Kind = 'Scope'; Target = 'dhcp-01.demo.local'; Why = 'Select'; Epoch = $script:DhcpPage.Epoch; Server = 'dhcp-01.demo.local'; ScopeId = '10.0.12.0'; ScopeName = 'Téléphonie IP'; Partner = '' }
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue $old
        $null = Get-DhcpQueueStart $script:DhcpPage.Queue
        Invoke-DhcpRefresh
        $slot = $script:DhcpPage.Queue.Servers['dhcp-01.demo.local']
        [object]::ReferenceEquals($slot.Running, $old) | Should -BeTrue
        # The list comes in, and dhcp-01's read waits behind the one under way.
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while ($watch.Elapsed.TotalSeconds -lt 30 -and -not $slot.Pending.Count) { Start-Sleep -Milliseconds 50; Complete-BackgroundRead }
        $slot.Pending.Count | Should -BeGreaterThan 0
        [object]::ReferenceEquals($slot.Running, $old) | Should -BeTrue
        Complete-DhcpRead $old $null 'x' $false
        [object]::ReferenceEquals($slot.Running, $old) | Should -BeFalse
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.12.0' | Should -BeNullOrEmpty -Because 'the read of before Actualiser is dropped'
        Wait-DhcpPage
        (Get-DhcpServerCache 'dhcp-01.demo.local').Problem | Should -BeExactly ''
    }

    It 'An answer of AD from before Actualiser leaves the names asked since as they are' {
        Enter-DhcpPage
        Wait-DhcpPage
        $null = $script:DhcpPage.ADPending.Add('ord-99')
        Complete-DhcpADLookup @{ Epoch = $script:DhcpPage.Epoch - 1; Names = @('ORD-99') } $null 'x' $false
        $script:DhcpPage.ADPending.Contains('ord-99') | Should -BeTrue
        $script:DhcpPage.ADCache.ContainsKey('ord-99') | Should -BeFalse
        $script:DhcpPage.ADPending.Clear()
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
        Complete-DhcpADLookup @{ Epoch = $script:DhcpPage.Epoch; Names = $names; Seconds = 30 } ([pscustomobject]@{ Matches = @(); Problems = @('nord.demo.local : refusé'); ReadAt = [datetime]::Now }) $null $false
        $note = $script:Root.FindName('dhcp_ad_note')
        $note.Visibility | Should -Be 'Visible'
        $note.Text | Should -Be 'Emplacement AD non lu : nord.demo.local : refusé'
        $script:DhcpPage.ADProblems = @('a : refusé', 'b : pas de réponse')
        Update-DhcpADNote
        $note.Text | Should -Be 'Emplacement AD non lu : a : refusé ; b : pas de réponse'
        $script:DhcpPage.ADCache['inconnu-1.demo.local'].ADKind | Should -Be 'Unread'
        $script:DhcpPage.ADPending.Count | Should -Be 0
    }

    It 'Has nothing to read for a server list that cannot be read, and says why' {
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); Problem = 'accès refusé à l''AD'; ReadAt = [datetime]::Now })
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_message').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_message_text').Text | Should -Be 'Liste des serveurs illisible : accès refusé à l''AD'
    }

    It 'Reads again a server list kept that couldn''t be read a while ago' {
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); Problem = 'accès refusé à l''AD'; ReadAt = [datetime]::Now.AddSeconds(-$script:DhcpRetrySeconds - 1) })
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_message').Visibility | Should -Not -Be 'Visible'
        @($script:DhcpPage.Servers).Count | Should -Be 4
        (Get-DhcpServerListCache).Problem | Should -BeNullOrEmpty
    }

    It 'Says no server is authorized when AD lists none' {
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); Problem = ''; ReadAt = [datetime]::Now })
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_message_text').Text | Should -Be 'Aucun serveur DHCP n''est autorisé dans l''AD.'
    }

    It 'Says AD''s entries without a FQDN in a note under the rail and in Ajouter des serveurs…, and never asks them' {
        $env:REPERE_FAKEAD_DHCP_NOFQDN = '1'
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
        Enter-DhcpPage
        Wait-DhcpPage
        @($script:Root.FindName('dhcp_rail').Children).Count | Should -Be 3 -Because 'the pair, DHCP-03 and DHCP-NORD: the entries aren''t in the rail'
        $panel = $script:Root.FindName('dhcp_nofqdn')
        $panel.Visibility | Should -Be 'Visible'
        $note = $script:Root.FindName('dhcp_nofqdn_note')
        # How many, on one line; why in the tooltip, which a screen reader gives as help; Tout afficher names them.
        $note.Text | Should -BeExactly '3 entrées de l''AD sans FQDN, jamais lues'
        $note.ToolTip | Should -BeExactly 'Repère n''interroge que les serveurs autorisés sous leur FQDN dans l''AD.'
        [System.Windows.Automation.AutomationProperties]::GetHelpText($note) | Should -BeExactly $note.ToolTip
        $script:Root.FindName('dhcp_nofqdn_more').Visibility | Should -Be 'Visible'
        # Never asked: no call names them, and the servers are those of AD's list with a DNS name.
        $calls = Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw
        $calls | Should -Not -Match '10\.0\.0\.(21|40|41|42)\b|dhcpold'
        @($script:DhcpPage.Servers).Count | Should -Be 4
        # Ajouter des serveurs… says them under its list, where a server that's missing is looked for.
        Remove-DhcpGroup @($script:DhcpPage.Groups)[1].Id
        $pick = New-DhcpAddPick @(Get-DhcpPickGroup) $script:DhcpPage.NoFqdn
        $pick.Content.FindName('dhcp_add_nofqdn').Visibility | Should -Be 'Visible'
        $pick.Content.FindName('dhcp_add_nofqdn_note').Text | Should -BeExactly $note.Text
        # And without any, neither note shows.
        (New-DhcpAddPick @(Get-DhcpPickGroup)).Content.FindName('dhcp_add_nofqdn').Visibility | Should -Be 'Collapsed'
        $script:DhcpPage.NoFqdn = @()
        Update-DhcpView
        $panel.Visibility | Should -Be 'Collapsed'
    }

    It 'Fits in the narrowest window: the filter box and the buttons end within the page, none cut at its right edge' {
        # Get-MainMinWidth's, without the Domaine list, less the page's margins, which come from the theme, not loaded here.
        $width = 1122 - 32
        $script:Root.Measure([System.Windows.Size]::new($width, 700))
        $script:Root.Arrange([System.Windows.Rect]::new(0, 0, $width, 700))
        $script:Root.UpdateLayout()
        $getRight = { param($control) $control.TransformToAncestor($script:Root).Transform([System.Windows.Point]::new($control.ActualWidth, 0)).X }
        $edge = & $getRight $script:Root.FindName('dhcp_empty').Parent
        foreach ($id in 'dhcp_filter', 'dhcp_column_filters', 'dhcp_open', 'dhcp_copy') {
            $control = $script:Root.FindName($id)
            $control.ActualWidth | Should -BeGreaterThan 30 -Because "$id shows"
            & $getRight $control | Should -BeLessOrEqual ($edge + 1) -Because "$id ends where the grid does, or before"
        }
        $script:Root.FindName('dhcp_filter').ActualWidth | Should -BeGreaterThan 150 -Because 'its placeholder shows whole'
    }
    It 'Says every button by its text, and every column''s cells by the text they show, to a screen reader' {
        $name = { param($element) [System.Windows.Automation.AutomationProperties]::GetName($element) }
        & $name $script:Root.FindName('dhcp_add') | Should -BeExactly 'Ajouter des serveurs…'
        & $name $script:Root.FindName('dhcp_refresh') | Should -BeExactly 'Actualiser'
        & $name $script:Root.FindName('dhcp_export') | Should -BeExactly 'Exporter'
        foreach ($id in 'dhcp_message_refresh', 'dhcp_open', 'dhcp_columns', 'dhcpr_columns', 'dhcp_column_filters', 'dhcpr_column_filters') { & $name $script:Root.FindName($id) | Should -Not -BeNullOrEmpty -Because $id }
        foreach ($id in 'dhcp_grid', 'dhcpr_grid') {
            $grid = $script:Root.FindName($id)
            & $name $grid | Should -Not -BeNullOrEmpty
            foreach ($column in $grid.Columns) {
                @($column.CellStyle.Setters | Where-Object { $_.Property -eq [System.Windows.Automation.AutomationProperties]::NameProperty }).Count | Should -Be 1 -Because "$id, $($column.SortMemberPath)"
            }
        }
    }

    It 'Baux and Réservations change the grid as they''re checked, which a screen reader or voice control does without a click' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_mode_reservations').IsChecked = $true
        $script:DhcpPage.Mode | Should -Be 'Reservations'
        $script:Root.FindName('dhcpr_grid').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_grid').Visibility | Should -Be 'Collapsed'
        $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
        $script:DhcpPage.Mode | Should -Be 'Leases'
        $script:Root.FindName('dhcp_grid').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_mode_reservations').IsChecked | Should -BeFalse
    }

    It 'Tout afficher names every entry without a FQDN, in a scroll of its own, and Afficher moins says only how many again' {
        Enter-DhcpPage
        Wait-DhcpPage
        $entries = foreach ($i in 1..12) { [pscustomobject]@{ Name = "10.0.9.$i"; Addresses = @("10.0.9.$i") } }
        $script:DhcpPage.NoFqdn = @($entries)
        Update-DhcpView
        $note = $script:Root.FindName('dhcp_nofqdn_note')
        $more = $script:Root.FindName('dhcp_nofqdn_more')
        $click = { param($button) $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent)) }
        $note.Text | Should -BeExactly '12 entrées de l''AD sans FQDN, jamais lues'
        $more.Content | Should -Be 'Tout afficher'
        & $click $more
        $note.Text | Should -BeLike "12 entrées de l'AD sans FQDN, jamais lues`n10.0.9.1, 10.0.9.2, *, 10.0.9.11, 10.0.9.12"
        $more.Content | Should -Be 'Afficher moins'
        $note.Parent.MaxHeight | Should -Be 150 -Because 'fifty would push the rail''s servers away'
        Update-DhcpView
        $note.Text | Should -BeLike '*10.0.9.12' -Because 'a redraw keeps them named'
        & $click $more
        $note.Text | Should -BeExactly '12 entrées de l''AD sans FQDN, jamais lues'
        # Ajouter des serveurs… has its own.
        $pick = New-DhcpAddPick @() $entries
        $dialogMore = $pick.Content.FindName('dhcp_add_nofqdn_more')
        $dialogMore.Content | Should -Be 'Tout afficher'
        & $click $dialogMore
        $pick.Content.FindName('dhcp_add_nofqdn_note').Text | Should -BeLike '*10.0.9.12'
        $note.Text | Should -BeExactly '12 entrées de l''AD sans FQDN, jamais lues' -Because 'the rail''s note is left as it was'
    }

    It 'Says how many entries have no FQDN, or names them all, in address order with a short name''s addresses' {
        Get-DhcpNoFqdnText @() | Should -BeExactly ''
        Get-DhcpNoFqdnText @() -All | Should -BeExactly ''
        $old = [pscustomobject]@{ Name = 'dhcpold'; Addresses = @('10.0.0.41', '10.0.0.42') }
        Get-DhcpNoFqdnText @($old) | Should -BeExactly '1 entrée de l''AD sans FQDN, jamais lue'
        Get-DhcpNoFqdnText @($old) -All | Should -BeExactly "1 entrée de l'AD sans FQDN, jamais lue`ndhcpold (10.0.0.41, 10.0.0.42)"
        $mixed = @($old) + @(foreach ($name in '10.0.200.10', '10.0.200.2') { [pscustomobject]@{ Name = $name; Addresses = @($name) } })
        Get-DhcpNoFqdnText $mixed | Should -BeExactly '3 entrées de l''AD sans FQDN, jamais lues'
        Get-DhcpNoFqdnText $mixed -All | Should -BeExactly "3 entrées de l'AD sans FQDN, jamais lues`n10.0.200.2, 10.0.200.10, dhcpold (10.0.0.41, 10.0.0.42)" -Because 'in address order, the short names after'
    }
    It 'Says why no server can be read when AD''s entries have no FQDN at all' {
        Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); NoFqdn = @([pscustomobject]@{ Name = '10.0.0.40'; Addresses = @('10.0.0.40') }, [pscustomobject]@{ Name = 'dhcpold'; Addresses = @('10.0.0.41') }); Problem = ''; ReadAt = [datetime]::Now })
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_message_text').Text | Should -Be 'Aucun serveur DHCP n''a de FQDN dans l''AD : 10.0.0.40, dhcpold.'
    }

    It 'Says none is added when every group is removed' {
        Enter-DhcpPage
        Wait-DhcpPage
        foreach ($group in @(Get-DhcpAddedGroup $script:DhcpPage.Groups $script:DhcpPage.Added)) { Remove-DhcpGroup $group.Id }
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Aucun serveur ajouté : ajoutez-en un à gauche.'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Be 'Aucun serveur ajouté'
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

    It 'Reads each server one at a time: never two reads of a server at once, search and Actualiser included' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        $script:DhcpPage.Query | Should -Be 'ord'
        $worst = 0
        $seen = 0
        $refreshed = $false
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while ($watch.Elapsed.TotalSeconds -lt 90) {
            Start-Sleep -Milliseconds 20
            Complete-BackgroundRead
            $reads = @($script:BackgroundReadList | Where-Object { $_.Context -is [hashtable] -and $_.Context.ContainsKey('Target') })
            $seen = [Math]::Max($seen, $reads.Count)
            foreach ($group in @($reads | Group-Object { $_.Context.Target })) { $worst = [Math]::Max($worst, $group.Count) }
            # Actualiser midway, while reads of the search are under way.
            if (-not $refreshed -and @($reads | Where-Object { $_.Context.Kind -eq 'Scope' }).Count) { $refreshed = $true; Invoke-DhcpRefresh }
            if ($refreshed -and -not $script:DhcpPage.ListReading -and $script:DhcpPage.Servers.Count -and -not @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count -and -not $script:BackgroundReadList.Count) { break }
        }
        $refreshed | Should -BeTrue -Because 'the search had scopes to read'
        $seen | Should -BeGreaterThan 1 -Because 'the servers are read side by side'
        $worst | Should -Be 1 -Because 'never two reads of one server under way at once'
        Wait-DhcpPage
        $script:DhcpPage.Model.Result.Read | Should -Be $script:DhcpPage.Model.Result.Total
    }

    It 'Keeps a pair''s scope chosen and read once when the partner that sorts first answers after the other' {
        $page = $script:DhcpPage
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'pair.log'
        $page.Started = $true
        $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local'; Address = '10.0.0.21' }, [pscustomobject]@{ Name = 'dhcp-02.demo.local'; Address = '10.0.0.22' })
        # dhcp-01's read is under way (as a read of it that hasn't come back); dhcp-02's came first.
        $slow = @{ Key = 'server|dhcp-01.demo.local'; Kind = 'Server'; Target = 'dhcp-01.demo.local'; Why = 'Server'; Epoch = $page.Epoch }
        $null = Add-DhcpQueueItem $page.Queue $slow
        $null = Get-DhcpQueueStart $page.Queue
        Set-DhcpServerCache (Read-DhcpServer 'dhcp-02.demo.local')
        Update-DhcpGroup
        $scope = @($page.Groups[0].Scopes)[0]
        $scope.Server | Should -Be 'dhcp-02.demo.local'
        Select-DhcpScope (Get-DhcpScopeKey $scope)
        $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
        # dhcp-01 answers: the scope is now listed from it.
        Complete-DhcpRead $slow (Read-DhcpServer 'dhcp-01.demo.local') $null $false
        (Get-DhcpSelectedScope).Server | Should -Be 'dhcp-01.demo.local'
        $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0' -Because 'the key is the same whichever partner the scope is listed from'
        @($page.Queue.Servers.Values | ForEach-Object { $_.Pending.Count } | Where-Object { $_ }).Count | Should -Be 0 -Because 'no second read of the scope is queued'
        @($page.Queue.Wanted | Where-Object { $_ -like 'scope|*' }).Count | Should -Be 1
        Wait-DhcpPage
        $reads = @(Get-Content $env:REPERE_FAKEAD_DHCP_LOG | Where-Object { $_ -match '10\.0\.1\.0' -and $_ -match 'Lease' })
        $reads.Count | Should -Be 1 -Because 'the scope was read once, from the partner that answered first'
        @($page.Leases.Rows).Count | Should -Be 17
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
        $script:Root.FindName('dhcp_count').Text | Should -Match '^17 baux · Postes'
    }

    It 'Says in the rail the scope''s percent with the language''s space' {
        Enter-DhcpPage
        Wait-DhcpPage
        $buttons = @($script:Root.FindName('dhcp_rail').Children[0].Children | Where-Object { $_ -is [System.Windows.Controls.Button] })
        $buttons[0].FindName('scope_count').Text | Should -Match '^\d+ %$'
    }

    It 'A search that finds nothing says so when a scope could not be read' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0' -Problem 'accès refusé')
        $script:Root.FindName('dhcp_query').Text = 'zzz-introuvable'
        Start-DhcpSearch
        Wait-DhcpPage
        $script:DhcpPage.Model.Result.Failed.Count | Should -Be 1
        # DHCP-03 refuses this account: it was not looked in, and it is said apart.
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Aucun bail ne contient « zzz-introuvable » sur DHCP-01, DHCP-02 et DHCP-NORD. DHCP-03 n''a pas pu être lu. 1 étendue n''a pas pu être lue.'
        Set-DhcpMode 'Reservations'
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Aucune réservation ne contient « zzz-introuvable » sur DHCP-01, DHCP-02 et DHCP-NORD. DHCP-03 n''a pas pu être lu. 1 étendue n''a pas pu être lue.'
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^Dans les \d+ étendues de DHCP-01, DHCP-02 et DHCP-NORD$' -Because 'the server that failed has no scope in the count'
    }

    It 'A search of servers that all failed says nothing was looked in, and no lease was missing' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-01,dhcp-02,dhcp-03,dhcp-nord'
        Invoke-DhcpRefresh
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = 'zzz-introuvable'
        Start-DhcpSearch
        Wait-DhcpPage
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Aucun serveur ajouté n''a pu être lu : la raison est à gauche.'
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^Dans aucune étendue de DHCP-01, DHCP-02, DHCP-03 et DHCP-NORD$'
        $script:Root.FindName('dhcp_count').Text | Should -Match 'étendues lues : 0 sur 0$' -Because 'no time is said: nothing was read'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -BeExactly '' -Because 'a read that failed gave nothing to say « Lu à » of'
    }

    It 'A whole address outside every scope says no scope holds it' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = '192.168.250.7'
        Start-DhcpSearch
        Wait-DhcpPage
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 192.168.250.7. DHCP-03 n''a pas pu être lu.'
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^Dans aucune étendue de '
    }

    It 'A search says how many scopes could not be read and when they were read, with hits too' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0' -Problem 'accès refusé')
        $script:Root.FindName('dhcp_query').Text = 'ORD-01'
        Start-DhcpSearch
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows).Count | Should -BeGreaterThan 0
        $script:Root.FindName('dhcp_count').Text | Should -Match '^\d+ baux? · étendues lues : \d+ sur \d+, dont 1 illisible · lu à \d\d:\d\d$'
        $script:Root.FindName('dhcp_empty').Visibility | Should -Be 'Collapsed'
    }

    It 'A second Actualiser before the first one is back keeps the scopes the first had to read again' {
        Enter-DhcpPage
        Wait-DhcpPage
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        Wait-DhcpPage
        Invoke-DhcpRefresh
        @($script:DhcpPage.Plan.Keys | Sort-Object) | Should -Be 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.4.0'
        Invoke-DhcpRefresh
        @($script:DhcpPage.Plan.Keys | Sort-Object) | Should -Be 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.4.0' -Because 'the second finds an empty cache'
        Wait-DhcpPage
        # Read from whichever partner the rail names: DHCP-02 when its list came back first.
        foreach ($id in '10.0.1.0', '10.0.4.0') {
            Get-DhcpScopeRead ([pscustomobject]@{ Server = 'dhcp-01.demo.local'; Partner = 'dhcp-02.demo.local'; ScopeId = $id }) | Should -Not -BeNullOrEmpty -Because $id
        }
        $script:DhcpPage.Selected | Should -Be 'dhcp-01.demo.local|10.0.4.0'
    }

    It 'Actualiser puts the grid in its loading state: no old rows, title or time, nothing to copy or export' {
        Enter-DhcpPage
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 17
        Invoke-DhcpRefresh
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 0
        @((Get-DhcpViewRow).Rows).Count | Should -Be 0
        $script:Root.FindName('dhcp_title').Text | Should -Be 'DHCP'
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Lecture des serveurs…'
        $script:Root.FindName('dhcp_count').Text | Should -Not -Match 'lu à'
        $script:Root.FindName('dhcp_export').IsEnabled | Should -BeFalse
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 17
    }

    It 'Does not ask the partner of a pair whose own server could not be read' {
        Enter-DhcpPage
        Wait-DhcpPage
        $scope = @($script:DhcpPage.Groups[0].Scopes | Where-Object { $_.ScopeId -eq '10.0.8.0' })[0]
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-02.demo.local' 'hors service')
        $item = @{ Key = "scope|$(Get-DhcpScopeKey $scope)"; Kind = 'Scope'; Target = $scope.Server; Why = 'Select'; Epoch = $script:DhcpPage.Epoch; Server = $scope.Server; ScopeId = $scope.ScopeId; ScopeName = $scope.Name; Partner = $scope.Partner }
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue $item
        $null = Get-DhcpQueueStart $script:DhcpPage.Queue
        Complete-DhcpRead $item $null 'hors service' $false
        $kept = Get-DhcpScopeCache $scope.Server $scope.ScopeId
        $kept | Should -Not -BeNullOrEmpty -Because 'the scope is said to have failed, not asked of a server that is down'
        $kept.Problem | Should -BeExactly (ConvertTo-FrenchError 'hors service')
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue) | Should -Not -Contain 'dhcp-02.demo.local'
    }

    It 'The export''s « lignes exportées » goes when the rows shown change, and stays on a redraw of the same rows' {
        Enter-DhcpPage
        Wait-DhcpPage
        $time = $script:Root.FindName('dhcp_time')
        $reservationsTime = $script:Root.FindName('dhcpr_time')
        $mark = {
            foreach ($box in $time, $reservationsTime) { $box.Text = '· 17 lignes exportées'; $box.ToolTip = 'C:\export.csv' }
        }
        & $mark
        Update-DhcpView
        Update-DhcpGrid
        $time.Text | Should -Be '· 17 lignes exportées' -Because 'the same rows are drawn again'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        Wait-DhcpPage
        # The scope's time in its place (Show-DhcpTiming).
        $time.Text | Should -Match '^· en [\d\u202F\u00A0 ]+ ms$'
        $reservationsTime.Text | Should -Be ''
        $reservationsTime.ToolTip | Should -BeNullOrEmpty
        & $mark
        Set-DhcpMode 'Reservations'
        $time.Text | Should -Be '' -Because 'Réservations'
        & $mark
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        Wait-DhcpPage
        $time.Text | Should -Be '' -Because 'a search'
        & $mark
        Invoke-DhcpRefresh
        $time.Text | Should -Be '' -Because 'Actualiser'
        $reservationsTime.ToolTip | Should -BeNullOrEmpty
        Wait-DhcpPage
    }

    It 'Filters a long list after a pause: 1,000 rows or more wait for the filter''s timer' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = '10.0'
        Start-DhcpSearch
        Wait-DhcpPage
        $all = @($script:DhcpPage.Leases.Rows).Count
        $all | Should -BeGreaterThan 1000
        $script:Root.FindName('dhcp_filter').Text = 'ord-01'
        $script:DhcpPage.FilterTimer.IsEnabled | Should -BeTrue -Because 'a long list is not filtered at each key'
        @($script:DhcpPage.Leases.View).Count | Should -Be $all -Because 'not yet'
        # The timer's tick, run on the dispatcher as the window does.
        $frame = [System.Windows.Threading.DispatcherFrame]::new()
        $stop = [System.Windows.Threading.DispatcherTimer]::new()
        $stop.Interval = [timespan]::FromMilliseconds(600)
        $stop.Add_Tick({ $stop.Stop(); $frame.Continue = $false }.GetNewClosure())
        $stop.Start()
        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
        $script:DhcpPage.FilterTimer.IsEnabled | Should -BeFalse
        $kept = @($script:DhcpPage.Leases.View | ForEach-Object Name)
        $kept | Should -Contain 'ORD-01'
        @($kept | Where-Object { $_ -notmatch 'ord-01' }).Count | Should -Be 0
        $kept.Count | Should -BeLessThan $all
        $script:Root.FindName('dhcp_count').Text | Should -Match '^\d+ baux? sur .+ · étendues lues : '
        $script:Root.FindName('dhcp_filter').Text = ''
        $script:DhcpPage.FilterTimer.Stop()
    }

    It 'Exports the reservations: named after the scope, with their own columns' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpMode 'Reservations'
        $rows = Invoke-TestExport
        $script:DhcpPage.Reservations.Export.FileName | Should -Match '^Repere_dhcp_reservations_Postes_\{0:yyyy-MM-dd\}\.csv$'
        $script:DhcpPage.Reservations.Export.Title | Should -Be 'Exporter les réservations : Postes'
        $rows.Count | Should -Be 1
        @($rows[0].PSObject.Properties.Name) | Should -Be 'État', 'Nom', 'Adresse IP', 'Adresse MAC', 'Description', 'Emplacement AD'
        $rows[0].'Adresse IP' | Should -Be '10.0.1.18'
        $rows[0].Nom | Should -Match '^ORD-08'
        $script:Root.FindName('dhcpr_time').Text | Should -Be '· 1 ligne exportée'
    }

    It 'Exports a search: named after the search, with Serveur and Étendue' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = 'ord-0'
        Start-DhcpSearch
        Wait-DhcpPage
        $rows = Invoke-TestExport
        $script:DhcpPage.Leases.Export.FileName | Should -Match '^Repere_dhcp_baux_recherche-ord-0_\{0:yyyy-MM-dd\}\.csv$'
        $script:DhcpPage.Leases.Export.Title | Should -Be 'Exporter les baux : recherche « ord-0 »'
        $rows.Count | Should -Be @($script:DhcpPage.Leases.Rows).Count
        $rows.Count | Should -BeGreaterThan 3
        @($rows[0].PSObject.Properties.Name) | Should -Contain 'Serveur'
        @($rows[0].PSObject.Properties.Name) | Should -Contain 'Étendue'
        @($rows | Where-Object { $_.Étendue -eq 'Postes' }).Count | Should -BeGreaterThan 0
    }

    It 'Exports a name that starts with = behind an apostrophe' {
        Enter-DhcpPage
        Wait-DhcpPage
        $row = @($script:DhcpPage.Leases.Rows | Where-Object { $_.IPAddress -eq '10.0.1.11' })[0]
        $row.Name = '=HYPERLINK("http://exemple.test","ORD-01")'
        $row.HostName = '=cmd|calc'
        $rows = Invoke-TestExport
        @($rows | Where-Object { $_.'Adresse IP' -eq '10.0.1.11' })[0].Nom | Should -BeExactly '''=HYPERLINK("http://exemple.test","ORD-01")'
    }

}

Describe 'A failover scope has one key, whichever partner it was read from' {
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Get-DhcpScopeKey: the partner that sorts first by name, lower case, for a scope in failover; the server itself otherwise' {
        $fromSecond = New-TestScopeRow 'dhcp-02.demo.local' '10.0.1.0' 'Postes' 'DHCP-01.demo.local'
        $fromFirst = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' 'dhcp-02.demo.local'
        Get-DhcpScopeKey $fromSecond | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
        Get-DhcpScopeKey $fromFirst | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
        Get-DhcpScopeKey (New-TestScopeRow 'DHCP-02.demo.local' '10.0.1.0' 'Postes') | Should -BeExactly 'dhcp-02.demo.local|10.0.1.0'
    }

    It 'Get-DhcpScopeRead: the read kept under the server, else the one kept under the partner, else nothing' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' 'dhcp-02.demo.local'
        Get-DhcpScopeRead $scope | Should -BeNullOrEmpty
        $underPartner = New-TestScopeRead 'dhcp-02.demo.local' '10.0.1.0'
        Set-DhcpScopeCache $underPartner
        [object]::ReferenceEquals((Get-DhcpScopeRead $scope), $underPartner) | Should -BeTrue
        $underServer = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0'
        Set-DhcpScopeCache $underServer
        [object]::ReferenceEquals((Get-DhcpScopeRead $scope), $underServer) | Should -BeTrue
        Get-DhcpScopeRead (New-TestScopeRow 'dhcp-03.demo.local' '10.0.1.0' 'Postes') | Should -BeNullOrEmpty
    }

    It 'The refresh plan names a pair''s scope by its key, read from either partner' {
        $servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }, [pscustomobject]@{ Name = 'dhcp-02.demo.local' })
        $groups = @(New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @((New-TestScopeRow 'dhcp-02.demo.local' '10.0.1.0' 'Postes' 'dhcp-01.demo.local'), (New-TestScopeRow 'dhcp-02.demo.local' '10.0.4.0' 'Wi-Fi' 'dhcp-01.demo.local')))
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-02.demo.local' '10.0.1.0')
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0')
        @((Get-DhcpRefreshPlan $servers @() $groups).Keys | Sort-Object) | Should -Be 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.4.0'
    }
}

Describe 'Select-DhcpMatch keeps the rows Test-DhcpMatch keeps, in the same order' {
    BeforeAll {
        $macs = '00-15-5d-0a-12-01', '00:15:5D:0A:12:02', '0015.5d0a.1203', 'aa-bb-cc-00-11-22', '5d0a12ff0001', 'AA-BB-CC-DD-EE-FF', '00-15-5d-10-00-01'
        $script:MatchLeases = @(foreach ($i in 1..70) {
                $address = "10.0.$(($i % 5) + 1).$(10 + $i)"
                $name = switch ($i % 6) { 0 { "poste-$i.demo.local" } 1 { "ORD-$i" } 2 { "phone-ord-$i" } 3 { $null } 4 { "Imprimante-$i" } default { "tablette-$i.nord.demo.local" } }
                New-TestLeaseRow $address $name $macs[$i % $macs.Count]
            })
        $script:MatchReservations = @(foreach ($i in 1..30) {
                ConvertTo-DhcpReservationRow ([pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse("10.0.1.$(100 + $i)"); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = $macs[$i % $macs.Count]; Name = "res-$i.demo.local"; Description = 'Réservée' }) 'dhcp-01.demo.local' 'Postes' ($i % 2 -eq 0)
            })
        $script:Needles = '10.0.1.11', '10.0.1.', '10.0.', '10.0.1.1', '10', '10.', '1.1', '0a:12:02', '0A-12-03', '00:15:5d', '0015.5d', '00155d', '0015.5d0a', 'aa-bb', 'aabb', 'AA:BB:CC', 'a', '5', 'f', 'ord-1', 'ORD', 'poste', 'phone-ord', 'res-1', 'réservée', 'zzz-rien', '', '   ', ' ord ', 'DHCP-01', 'nord.demo', '10.0.1.101', '10.0.1.200', '1001', '0.1', 'ff:00:01', '12 03'
    }

    It 'Gives the same leases and reservations for every needle' {
        foreach ($rows in $script:MatchLeases, $script:MatchReservations) {
            foreach ($needle in $script:Needles) {
                $expected = @($rows | Where-Object { Test-DhcpMatch $_ $needle })
                $actual = @((Select-DhcpMatch $rows $needle))
                $actual.Count | Should -Be $expected.Count -Because "'$needle' keeps $($expected.Count) rows"
                for ($i = 0; $i -lt $expected.Count; $i++) { [object]::ReferenceEquals($actual[$i], $expected[$i]) | Should -BeTrue -Because "'$needle': row $i is the same row" }
            }
        }
    }

    It 'Is an array in every case: none, one or many rows, and no rows to look in' {
        (Select-DhcpMatch $script:MatchLeases 'zzz-rien').GetType().Name | Should -Be 'Object[]'
        (Select-DhcpMatch $script:MatchLeases 'zzz-rien').Count | Should -Be 0
        (Select-DhcpMatch $script:MatchLeases '10.0.2.11').Count | Should -Be 1
        (Select-DhcpMatch $null 'ord').Count | Should -Be 0
        (Select-DhcpMatch @() '').Count | Should -Be 0
        (Select-DhcpMatch $script:MatchLeases '').Count | Should -Be $script:MatchLeases.Count
    }
}

Describe 'A search that found nothing says when scopes could not be read' {
    BeforeAll {
        function New-SearchEmptyState([hashtable]$Change) {
            $state = @{ Mode = 'Leases'; Searching = $true; Query = 'xyz'; Names = @('DHCP-01', 'DHCP-02'); FailedServers = @(); Searched = 6; Scope = $null; Read = $null; Filtered = $false; Waiting = $false; Added = $true; Reading = $false; Failed = $false; FailedScopes = 0 }
            foreach ($key in $Change.Keys) { $state[$key] = $Change[$key] }
            [pscustomobject]$state
        }
    }

    It 'Adds a sentence for one scope or several, for leases and reservations alike' {
        Get-DhcpEmptyText (New-SearchEmptyState @{ FailedScopes = 1 }) | Should -BeExactly 'Aucun bail ne contient « xyz » sur DHCP-01 et DHCP-02. 1 étendue n''a pas pu être lue.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ FailedScopes = 3 }) | Should -BeExactly 'Aucun bail ne contient « xyz » sur DHCP-01 et DHCP-02. 3 étendues n''ont pas pu être lues.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ FailedScopes = 2; Mode = 'Reservations' }) | Should -BeExactly 'Aucune réservation ne contient « xyz » sur DHCP-01 et DHCP-02. 2 étendues n''ont pas pu être lues.'
    }

    It 'Says nothing more when every scope was read, or while the search goes on' {
        Get-DhcpEmptyText (New-SearchEmptyState @{}) | Should -BeExactly 'Aucun bail ne contient « xyz » sur DHCP-01 et DHCP-02.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ FailedScopes = 2; Waiting = $true }) | Should -BeExactly 'Recherche dans les étendues…'
    }

    It 'Names the servers read, and says apart the ones that could not be read' {
        Get-DhcpEmptyText (New-SearchEmptyState @{ Names = @('DHCP-01', 'DHCP-02'); FailedServers = @('DHCP-03') }) | Should -BeExactly 'Aucun bail ne contient « xyz » sur DHCP-01 et DHCP-02. DHCP-03 n''a pas pu être lu.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ Names = @('DHCP-01'); FailedServers = @('DHCP-02', 'DHCP-03'); Mode = 'Reservations' }) | Should -BeExactly 'Aucune réservation ne contient « xyz » sur DHCP-01. DHCP-02 et DHCP-03 n''ont pas pu être lus.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ Names = @('DHCP-01'); FailedServers = @('DHCP-03'); FailedScopes = 2 }) | Should -BeExactly 'Aucun bail ne contient « xyz » sur DHCP-01. DHCP-03 n''a pas pu être lu. 2 étendues n''ont pas pu être lues.'
    }

    It 'Says nothing was searched when every server checked failed, and no « Aucun bail »' {
        $text = Get-DhcpEmptyText (New-SearchEmptyState @{ Names = @(); FailedServers = @('DHCP-01', 'DHCP-03'); Searched = 0 })
        $text | Should -BeExactly 'Aucun serveur ajouté n''a pu être lu : la raison est à gauche.'
        $text | Should -Not -Match 'Aucun bail'
    }

    It 'A whole address that no scope can hold says so, not that no lease has it' {
        Get-DhcpEmptyText (New-SearchEmptyState @{ Query = '192.168.50.7'; Searched = 0 }) | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 192.168.50.7.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ Query = '192.168.50.7'; Searched = 0; Mode = 'Reservations' }) | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 192.168.50.7.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ Query = '192.168.50.7'; Searched = 0; FailedServers = @('DHCP-03') }) | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 192.168.50.7. DHCP-03 n''a pas pu être lu.'
        Get-DhcpEmptyText (New-SearchEmptyState @{ Query = '10.0.1.9'; Searched = 1 }) | Should -BeExactly 'Aucun bail ne contient « 10.0.1.9 » sur DHCP-01 et DHCP-02.' -Because 'a scope held it and had no lease'
        Get-DhcpEmptyText (New-SearchEmptyState @{ Query = '10.0.1'; Searched = 0 }) | Should -Match '^Aucun bail ne contient' -Because 'part of an address is looked for in every scope'
    }

    It 'Says the read time of the oldest read that gave rows, and none when nothing did' {
        $one = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $two = New-TestScopeRow 'dhcp-01.demo.local' '10.0.2.0' 'Wi-Fi'
        $three = New-TestScopeRow 'dhcp-01.demo.local' '10.0.3.0' 'Serveurs'
        $reads = @{
            '10.0.1.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0'
            '10.0.2.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.2.0'
            '10.0.3.0' = New-TestScopeRead 'dhcp-01.demo.local' '10.0.3.0' -Problem 'accès refusé'
        }
        $reads['10.0.1.0'].ReadAt = [datetime]'2026-12-10 09:30'
        $reads['10.0.2.0'].ReadAt = [datetime]'2026-12-10 09:02'
        $reads['10.0.3.0'].ReadAt = [datetime]'2026-12-10 08:00'
        $groups = @(New-TestGroup @('dhcp-01.demo.local') @($one, $two, $three))
        $result = Get-DhcpSearchResult $groups (Get-TestAll $groups) 'xyz' { param($scope) $reads["$($scope.ScopeId)"] }
        $result.ReadAt | Should -Be ([datetime]'2026-12-10 09:02') -Because 'the failed read gave no rows, and the oldest of the others is the one the rows are as of'
        $none = Get-DhcpSearchResult $groups (Get-TestAll $groups) 'xyz' { $null }
        $none.ReadAt | Should -BeNullOrEmpty
    }

    It 'Counts a failed scope as read and as failed' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $unreadable = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'accès refusé'
        $result = Get-DhcpSearchResult @(New-TestGroup @('dhcp-01.demo.local') @($scope)) @('dhcp-01.demo.local') 'xyz' { param($scope) if ($scope) { $unreadable } }
        $result.Failed | Should -Be 'dhcp-01.demo.local|10.0.1.0'
        $result.Read | Should -Be 1
        $result.Total | Should -Be 1
    }
}

Describe 'Actualiser, the queue and AD''s lookups, as the page keeps them' {
    BeforeAll {
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage ([System.Windows.Controls.ContentControl]::new()) }
        $script:Root = $script:DhcpPage.Root
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Complete-DhcpRead frees the server when handling the answer throws, and the next read of it can start' {
        $page = $script:DhcpPage
        $item = @{ Key = 'scope|dhcp-01.demo.local|10.0.1.0'; Kind = 'Scope'; Target = 'dhcp-01.demo.local'; Why = 'Select'; Epoch = $page.Epoch; Server = 'dhcp-01.demo.local'; ScopeId = '10.0.1.0'; ScopeName = 'Postes'; Partner = '' }
        $null = Add-DhcpQueueItem $page.Queue $item
        $null = Get-DhcpQueueStart $page.Queue
        Mock Set-DhcpScopeCache { throw 'boom' }
        Mock Invoke-DhcpQueue {}
        { Complete-DhcpRead $item (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null $false } | Should -Throw 'boom'
        $page.Queue.Servers['dhcp-01.demo.local'].Running | Should -BeNullOrEmpty
        $page.Queue.Wanted.Contains($item.Key) | Should -BeFalse
        Should -Invoke Invoke-DhcpQueue -Times 1 -Because 'the queue goes on with what waits'
    }

    It 'Invoke-DhcpQueue handles each item''s start failure on its own' {
        $page = $script:DhcpPage
        $page.Added = @('dhcp-a.demo.local', 'dhcp-b.demo.local', 'dhcp-c.demo.local')
        foreach ($name in 'a', 'b', 'c') { $null = Add-DhcpQueueItem $page.Queue @{ Key = "scope|$name"; Kind = 'Scope'; Target = "dhcp-$name.demo.local"; Why = 'Search'; Epoch = $page.Epoch } }
        $script:Started = [System.Collections.Generic.List[string]]::new()
        Mock Start-DhcpItemRead { $script:Started.Add($Item.Key); if ($Item.Key -ne 'scope|c') { throw 'start' } }
        Mock Complete-DhcpRead { Complete-DhcpQueueItem $script:DhcpPage.Queue $Item; if ($Item.Key -eq 'scope|a') { throw 'complete' } }
        Invoke-DhcpQueue
        @($script:Started) | Should -Be 'scope|a', 'scope|b', 'scope|c' -Because 'the failure of the first leaves the others started'
        foreach ($name in 'a', 'b') { $page.Queue.Servers["dhcp-$name.demo.local"].Running | Should -BeNullOrEmpty -Because "dhcp-$name is not left running" }
        $page.Queue.Servers['dhcp-c.demo.local'].Running.Key | Should -Be 'scope|c'
    }

    It 'Asks AD for one lookup at a time, remembers another is wanted, and asks for the rows shown when the first ends' {
        $page = $script:DhcpPage
        $script:Lookups = [System.Collections.Generic.List[object]]::new()
        Mock Start-BackgroundRead { $script:Lookups.Add(@{ Arguments = $Arguments; Context = $Context; Timeout = $Timeout }) } -ParameterFilter { $Command -eq 'Read-DhcpADMatch' }
        $first = New-TestLeaseRow '10.0.1.11' 'ord-31.demo.local' '00-15-5d-0a-12-31'
        $second = New-TestLeaseRow '10.0.1.12' 'ord-32.demo.local' '00-15-5d-0a-12-32'
        Start-DhcpADLookup @($first)
        $script:Lookups.Count | Should -Be 1
        $page.ADBusy | Should -BeTrue
        Start-DhcpADLookup @($first, $second)
        $script:Lookups.Count | Should -Be 1 -Because 'one is under way'
        $page.ADWanted | Should -BeTrue
        $page.ADPending.Contains('ord-32.demo.local') | Should -BeFalse
        # The rows shown when the first ends are the second's.
        $page.Leases.Rows.Add($second)
        Complete-DhcpADLookup $script:Lookups[0].Context ([pscustomobject]@{ Matches = @(); Problems = @(); ReadAt = [datetime]::Now }) $null $false
        $script:Lookups.Count | Should -Be 2
        @($script:Lookups[1].Arguments[0]) | Should -Be 'ord-32.demo.local' -Because 'the names AD answered or was asked are left out'
        $page.ADWanted | Should -BeFalse
        # Nothing wanted meanwhile: nothing more is asked when it ends.
        Complete-DhcpADLookup $script:Lookups[1].Context ([pscustomobject]@{ Matches = @(); Problems = @(); ReadAt = [datetime]::Now }) $null $false
        $script:Lookups.Count | Should -Be 2
        $page.ADBusy | Should -BeFalse
    }

    It 'A second Actualiser keeps the scopes the first had queued or started, not those a search or the choice asked for' {
        $page = $script:DhcpPage
        Mock Start-DhcpLoad {}
        $scopes = foreach ($id in '10.0.1.0', '10.0.2.0', '10.0.3.0', '10.0.4.0') { New-TestScopeRow 'dhcp-01.demo.local' $id "Étendue $id" }
        Request-DhcpScope $scopes[0] 'Plan'
        Request-DhcpScope $scopes[1] 'Plan'
        Request-DhcpScope $scopes[2] 'Search'
        Request-DhcpScope $scopes[3] 'Select'
        $null = Get-DhcpQueueStart $page.Queue
        $page.Queue.Servers['dhcp-01.demo.local'].Running.Key | Should -Be 'scope|dhcp-01.demo.local|10.0.1.0' -Because 'the first of the line runs, the others wait'
        $page.Plan['dhcp-01.demo.local|10.0.9.0'] = $true
        Invoke-DhcpRefresh
        @($page.Plan.Keys | Sort-Object) | Should -Be 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.2.0', 'dhcp-01.demo.local|10.0.9.0'
    }

    It 'A list read that cannot start is a list that could not be read, not a tab reading for good' {
        $page = $script:DhcpPage
        Mock Start-BackgroundRead { throw 'pas de pool' } -ParameterFilter { $Command -eq 'Get-DhcpServerList' }
        Start-DhcpLoad
        $page.ListReading | Should -BeFalse
        $page.ListProblem | Should -Match 'pas de pool'
        $script:Root.FindName('dhcp_message_text').Text | Should -Match '^Liste des serveurs illisible : '
        $script:Root.FindName('dhcp_message').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_main').Visibility | Should -Be 'Collapsed'
    }

    It 'Invoke-DhcpQueue does not nest when starts fail one after the other: hundreds of failures, a flat stack, one redraw' {
        $page = $script:DhcpPage
        $page.Added = @('dhcp-big.demo.local')
        foreach ($i in 1..400) { $null = Add-DhcpQueueItem $page.Queue @{ Key = "scope|big|$i"; Kind = 'Scope'; Target = 'dhcp-big.demo.local'; Why = 'Search'; Epoch = $page.Epoch } }
        $script:Depth = 0
        $script:Done = 0
        $script:Views = 0
        Mock Start-DhcpItemRead { throw 'start' }
        # What Complete-DhcpRead does after a read: frees the server, asks for the queue, redraws.
        Mock Complete-DhcpRead {
            $script:Done++
            $script:Depth = [Math]::Max($script:Depth, @(Get-PSCallStack).Count)
            Complete-DhcpQueueItem $script:DhcpPage.Queue $Item
            Invoke-DhcpQueue
            Update-DhcpView
        }
        Mock Update-DhcpRail { $script:Views++ }
        Mock Update-DhcpGrid {}
        Mock Update-DhcpFooter {}
        Invoke-DhcpQueue
        $script:Done | Should -Be 400 -Because 'every read that could not start is handled, once'
        $script:Depth | Should -BeLessThan 40 -Because 'a start inside the handling of the one before made the stack grow by frames for each of them'
        $script:Views | Should -Be 1 -Because 'the redraws asked meanwhile are made once, when the queue is done'
        $page.Queue.Servers['dhcp-big.demo.local'].Running | Should -BeNullOrEmpty
        $page.Queue.Wanted.Count | Should -Be 0
        $page.InQueue | Should -BeFalse
    }

    It 'Invoke-DhcpQueue is free again after a start throws out of it' {
        $page = $script:DhcpPage
        $null = Add-DhcpQueueItem $page.Queue @{ Key = 'scope|x|1'; Kind = 'Scope'; Target = 'dhcp-x.demo.local'; Why = 'Search'; Epoch = $page.Epoch }
        Mock Get-DhcpQueueStart { throw 'queue' }
        { Invoke-DhcpQueue } | Should -Throw 'queue'
        $page.InQueue | Should -BeFalse
    }

    It 'Update-DhcpView, asked while the queue is starting reads, waits for it to be done' {
        $page = $script:DhcpPage
        Mock Update-DhcpRail {}
        Mock Update-DhcpGrid {}
        Mock Update-DhcpFooter {}
        $page.InQueue = $true
        Update-DhcpView
        Should -Invoke Update-DhcpRail -Times 0
        $page.ViewAgain | Should -BeTrue
        $page.InQueue = $false
        Update-DhcpView
        Should -Invoke Update-DhcpRail -Times 1
    }

    It 'Actualiser forgets the lookup under way and the one wanted' {
        $page = $script:DhcpPage
        $page.ADBusy = $true
        $page.ADWanted = $true
        Invoke-DhcpRefresh
        $page.ADBusy | Should -BeFalse
        $page.ADWanted | Should -BeFalse
        Wait-DhcpPage
    }

    It 'The time a lookup is given is the one in its Context, and the time-out says it' {
        $page = $script:DhcpPage
        $script:Lookups = [System.Collections.Generic.List[object]]::new()
        Mock Start-BackgroundRead { $script:Lookups.Add(@{ Context = $Context; Timeout = $Timeout }) } -ParameterFilter { $Command -eq 'Read-DhcpADMatch' }
        $row = New-TestLeaseRow '10.0.1.11' 'ord-33.demo.local' '00-15-5d-0a-12-33'
        Start-DhcpADLookup @($row)
        $script:Lookups[0].Context.Seconds | Should -Be $script:Lookups[0].Timeout
        $context = @{ Epoch = $page.Epoch; Names = @('ord-33.demo.local'); Seconds = 77 }
        Complete-DhcpADLookup $context $null 'x' $true
        $page.ADProblems | Should -Contain 'pas de réponse en 77 secondes'
        $page.ADCache['ord-33.demo.local'].ADKind | Should -Be 'Unread'
    }

    It 'A lookup that fails says why, and ends the one under way' {
        $page = $script:DhcpPage
        $null = $page.ADPending.Add('ord-34.demo.local')
        $page.ADBusy = $true
        Complete-DhcpADLookup @{ Epoch = $page.Epoch; Names = @('ord-34.demo.local'); Seconds = 30 } $null 'accès refusé' $false
        $page.ADProblems | Should -Contain (ConvertTo-FrenchError 'accès refusé')
        $page.ADBusy | Should -BeFalse
        $page.ADPending.Count | Should -Be 0
    }

    It 'A scope''s read changes no group: Update-DhcpGroup runs for a server''s read only' {
        $page = $script:DhcpPage
        $script:GroupCalls = 0
        Mock Update-DhcpGroup { $script:GroupCalls++ }
        Mock Update-DhcpWork {}
        Mock Update-DhcpView {}
        $scope = @{ Key = 'scope|dhcp-01.demo.local|10.0.1.0'; Kind = 'Scope'; Target = 'dhcp-01.demo.local'; Why = 'Select'; Epoch = $page.Epoch; Server = 'dhcp-01.demo.local'; ScopeId = '10.0.1.0'; ScopeName = 'Postes'; Partner = '' }
        $version = $page.ReadVersion
        Complete-DhcpRead $scope (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null $false
        $script:GroupCalls | Should -Be 0
        $page.ReadVersion | Should -Be ($version + 1) -Because 'the rows are still worked out again'
        Complete-DhcpRead @{ Key = 'server|dhcp-01.demo.local'; Kind = 'Server'; Target = 'dhcp-01.demo.local'; Why = 'Server'; Epoch = $page.Epoch } (New-DhcpServerRead 'dhcp-01.demo.local' 'x') $null $false
        $script:GroupCalls | Should -Be 1
    }

    It 'Invoke-DhcpKey: F5 is Actualiser, Ctrl+F the search box; other keys are left alone' {
        Mock Invoke-DhcpRefresh {}
        $f5 = [pscustomobject]@{ Key = 'F5'; Handled = $false }
        Invoke-DhcpKey $f5
        $f5.Handled | Should -BeTrue
        Should -Invoke Invoke-DhcpRefresh -Times 1
        $plain = [pscustomobject]@{ Key = 'F'; Handled = $false }
        Invoke-DhcpKey $plain
        $plain.Handled | Should -BeFalse -Because 'F alone is a letter'
        Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::Control }
        $ctrl = [pscustomobject]@{ Key = 'F'; Handled = $false }
        $script:DhcpPage.Root.FindName('dhcp_query').Text = 'texte'
        Invoke-DhcpKey $ctrl
        $ctrl.Handled | Should -BeTrue
        $script:DhcpPage.Root.FindName('dhcp_query').SelectedText | Should -Be 'texte' -Because 'the box is focused with its text selected'
        $script:DhcpPage.SearchTimer.Stop()
    }

    It 'Invoke-DhcpKey: Échap clears the search, then the filter, then does nothing' {
        $page = $script:DhcpPage
        $root = $page.Root
        $root.FindName('dhcp_query').Text = 'ord'
        Start-DhcpSearch
        $page.Query | Should -Be 'ord'
        $root.FindName('dhcp_filter').Text = 'xyz'
        $page.FilterTimer.Stop()
        $escape = [pscustomobject]@{ Key = 'Escape'; Handled = $false }
        Invoke-DhcpKey $escape
        $escape.Handled | Should -BeTrue
        $page.Query | Should -Be ''
        $root.FindName('dhcp_query').Text | Should -Be ''
        $root.FindName('dhcp_filter').Text | Should -Be 'xyz' -Because 'the filter stays for the second Échap'
        $escape = [pscustomobject]@{ Key = 'Escape'; Handled = $false }
        Invoke-DhcpKey $escape
        $escape.Handled | Should -BeTrue
        $root.FindName('dhcp_filter').Text | Should -Be ''
        $escape = [pscustomobject]@{ Key = 'Escape'; Handled = $false }
        Invoke-DhcpKey $escape
        $escape.Handled | Should -BeFalse
        foreach ($timer in $page.SearchTimer, $page.FilterTimer) { $timer.Stop() }
    }
}

Describe 'The rail for the keyboard, a screen reader and a large site' {
    BeforeAll {
        $script:KeyHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:KeyHost }
        $script:Root = $script:DhcpPage.Root
        function Get-RailButton { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { foreach ($child in $_.Children) { if ($child -is [System.Windows.Controls.Button]) { $child } } }) }
        function Get-RailRemove { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { $_.Children[0].Children | Where-Object { $_ -is [System.Windows.Controls.Button] } }) }
        function Get-Speech($Element) { [System.Windows.Automation.AutomationProperties]::GetName($Element) }
        function Set-TestRail([object[]]$Groups, [string]$Query = '') {
            $page = $script:DhcpPage
            $page.Servers = @($Groups | ForEach-Object { $_.Servers } | ForEach-Object { [pscustomobject]@{ Name = $_ } })
            $page.Groups = $Groups
            $page.Query = $Query
            $page.SearchMemo = @{ Query = $Query; ByScope = @{} }
            $page.ReadVersion++
        }
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Is one Tab stop for the whole rail, the arrows going from a Retirer or a scope to the next' {
        $rail = $script:Root.FindName('dhcp_rail')
        [System.Windows.Input.KeyboardNavigation]::GetTabNavigation($rail) | Should -Be 'Once'
        [System.Windows.Input.KeyboardNavigation]::GetDirectionalNavigation($rail) | Should -Be 'Contained'
    }

    It 'Finds again, in a rail built anew, the scope or the Retirer that had the keys' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $c = New-TestScopeRow 'dhcp-03.demo.local' '10.0.7.0' 'Salles'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a, $b)), (New-TestGroup @('dhcp-03.demo.local') @($c)))
        Update-DhcpRail
        $rail = $script:Root.FindName('dhcp_rail')
        $scope = @(Get-RailButton)[1]
        $focus = @{ Id = [System.Windows.Automation.AutomationProperties]::GetAutomationId($scope); Block = 0 }
        $focus.Id | Should -Match '^dhcp_scope_'
        # A server added: the rail is built anew, and the scope is another button, found by its id.
        $script:DhcpPage.RailKey = ''
        Update-DhcpRail
        $found = Find-DhcpRailElement $rail $focus
        $found | Should -BeOfType ([System.Windows.Controls.Button])
        [object]::ReferenceEquals($found, $scope) | Should -BeFalse
        $found.FindName('scope_name').Text | Should -Be 'Wi-Fi invités'
        # The block gone (its server removed): the keys go to the first of the block that took its place, its Retirer (three
        # servers: not a small site).
        $script:DhcpPage.Servers = @($script:DhcpPage.Servers) + [pscustomobject]@{ Name = 'dhcp-nord.nord.demo.local' }
        $script:DhcpPage.Added = @('dhcp-03.demo.local')
        Update-DhcpRail
        $found = Find-DhcpRailElement $rail $focus
        $found | Should -BeOfType ([System.Windows.Controls.Button])
        [System.Windows.Automation.AutomationProperties]::GetAutomationId($found) | Should -Be 'dhcp_remove_DHCP_03'
        Find-DhcpRailElement $rail $null | Should -BeNullOrEmpty
        # A block past the rail's end now: the first of the last one.
        $found = Find-DhcpRailElement $rail @{ Id = 'dhcp_scope_parti'; Block = 1 }
        [System.Windows.Automation.AutomationProperties]::GetAutomationId($found) | Should -Be 'dhcp_remove_DHCP_03'
    }

    It 'Does not take the keys from where they are: nothing is remembered when the rail has none' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a)))
        Update-DhcpRail
        Get-DhcpRailFocus $script:Root.FindName('dhcp_rail') | Should -BeNullOrEmpty
    }

    It 'Entrée in the search box gives the grid shown the keys, as the other pages do' {
        Mock Set-ResultFocus {}
        $script:Root.FindName('dhcp_query').Text = 'ord'
        Set-DhcpResultFocus
        Should -Invoke Set-ResultFocus -Times 1 -Exactly -ParameterFilter { $Grid.Name -eq 'dhcp_grid' -and $Typed -eq 'ord' -and @($SearchControls)[0].Name -eq 'dhcp_query' }
        $script:DhcpPage.Mode = 'Reservations'
        try { Set-DhcpResultFocus } finally { $script:DhcpPage.Mode = 'Leases' }
        Should -Invoke Set-ResultFocus -Times 1 -Exactly -ParameterFilter { $Grid.Name -eq 'dhcpr_grid' }
        $script:DhcpPage.SearchTimer.Stop()
    }

    It 'During a search, does not dim a scope whose name or prefix holds the text, hits or not' {
        $postes = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $wifi = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Bât-B Wi-Fi'
        $old = New-TestScopeRow 'dhcp-01.demo.local' '10.0.9.0' 'Vieux'
        $group = New-TestGroup @('dhcp-01.demo.local') @($postes, $wifi, $old)
        $hits = @{ (Get-DhcpScopeKey $postes) = 0; (Get-DhcpScopeKey $wifi) = 0; (Get-DhcpScopeKey $old) = 0 }
        $byName = @((Get-DhcpRailView @($group) @($group.Servers) '' $true $hits @() 'bât-b').Scopes)
        @($byName | ForEach-Object Match) | Should -Be $false, $true, $false
        @($byName | ForEach-Object Dim) | Should -Be $true, $false, $true
        $byPrefix = @((Get-DhcpRailView @($group) @($group.Servers) '' $true $hits @() '10.0.9').Scopes)
        @($byPrefix | ForEach-Object Dim) | Should -Be $true, $true, $false
        @((Get-DhcpRailView @($group) @($group.Servers) '' $true $hits @() 'zzz').Scopes | ForEach-Object Dim) | Should -Be $true, $true, $true
        @((Get-DhcpRailView @($group) @($group.Servers) '' $false $hits @() 'bât-b').Scopes | ForEach-Object Match) | Should -Be $false, $false, $false
    }

    It 'Scrolls the rail to the first scope that holds the text once for the search, without a read' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a, $b))) 'wi-fi'
        Update-DhcpRail
        $script:DhcpPage.RailFind | Should -BeExactly 'wi-fi'
        @($script:DhcpPage.Queue.Servers.Values | ForEach-Object { $_.Pending.Count } | Where-Object { $_ }).Count | Should -Be 0
        # Another text with no scope to show leaves it as it was; the end of the search clears it.
        $script:DhcpPage.Query = 'zzz'
        Update-DhcpRail
        $script:DhcpPage.RailFind | Should -BeExactly 'wi-fi'
        $script:DhcpPage.Query = ''
        Update-DhcpRail
        $script:DhcpPage.RailFind | Should -BeExactly ''
    }

    It 'Says why a scope could not be read, at full strength, and keeps it from the dimmed ones' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a, $b))) 'zzz'
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @() @() 'accès refusé')
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.4.0' @((New-TestLeaseRow '10.0.4.11' 'zzz-01' '00-15-5d-0a-12-01')))
        Update-DhcpRail
        $buttons = @(Get-RailButton)
        $buttons[0].FindName('scope_count').Text | Should -Be '!'
        $buttons[0].Opacity | Should -Be 1
        $buttons[0].ToolTip | Should -Be 'Étendue illisible : accès refusé'
        $buttons[1].ToolTip | Should -BeNullOrEmpty
        Get-Speech $buttons[0] | Should -Be 'Postes, 10.0.1.0/24, Étendue illisible : accès refusé'
    }

    It 'Gives each scope a name a screen reader can use: prefix, how full or its hits, and whether it is chosen' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 40
        $off = New-TestScopeRow 'dhcp-01.demo.local' '10.0.9.0' 'Vieux' '' 0 $false
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a, $off)))
        $script:DhcpPage.Selected = Get-DhcpScopeKey $a
        Update-DhcpRail
        $buttons = @(Get-RailButton)
        Get-Speech $buttons[0] | Should -Be 'Postes, 10.0.1.0/24, remplie à 40 %, choisie'
        Get-Speech $buttons[1] | Should -Be 'Vieux, 10.0.9.0/24, inactive'
        # A search: waiting for the read, then the hits.
        $script:DhcpPage.Query = 'zzz'
        $script:DhcpPage.SearchMemo = @{ Query = 'zzz'; ByScope = @{} }
        $script:DhcpPage.ReadVersion++
        Update-DhcpRail
        Get-Speech $buttons[0] | Should -Be 'Postes, 10.0.1.0/24, pas encore lue'
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.11' 'zzz-01' '00-15-5d-0a-12-01')))
        $script:DhcpPage.ReadVersion++
        Update-DhcpRail
        Get-Speech $buttons[0] | Should -Be 'Postes, 10.0.1.0/24, 1 résultat'
    }

    It 'Gives a server''s Retirer its name, and as help what is under it: its domain, « basculement », what went wrong' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $pair = New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @($a) -Failed @('DHCP-02 : accès refusé')
        $refused = New-TestGroup @('dhcp-03.demo.local') @() 'accès refusé'
        Set-TestRail @($pair, $refused)
        Update-DhcpRail
        $removes = @(Get-RailRemove)
        Get-Speech $removes[0] | Should -Be 'Retirer DHCP-01 ⇄ DHCP-02'
        [System.Windows.Automation.AutomationProperties]::GetHelpText($removes[0]) | Should -Be 'basculement, DHCP-02 : accès refusé'
        Get-Speech $removes[1] | Should -Be 'Retirer DHCP-03'
        [System.Windows.Automation.AutomationProperties]::GetHelpText($removes[1]) | Should -Be 'accès refusé'
        $removes[1].ToolTip | Should -Be 'Retirer DHCP-03 : il n''est plus interrogé'
    }

    It 'Draws the bars'' track in the control''s color with an outline, which the high-contrast themes keep apart from the fill' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a)))
        Update-DhcpRail
        $track = (@(Get-RailButton)[0].FindName('scope_bar')).Parent.Parent
        $track.BorderThickness.Left | Should -Be 1
        $outer = $script:Root.FindName('dhcp_strip').Child.Children[0]
        $outer.BorderThickness.Left | Should -Be 1
        # The brushes are theme resources, which this test's application doesn't have: the XAML says which.
        $outline = 'Background="\{DynamicResource R\.Control\}" BorderBrush="\{DynamicResource R\.Border\}" BorderThickness="1"'
        $script:DhcpScopeItemXaml | Should -Match "Margin=`"0,5,0,4`" ClipToBounds=`"True`" $outline"
        $script:DhcpPageXamlTemplate | Should -Match "CornerRadius=`"5`" ClipToBounds=`"True`" $outline"
    }

    It 'Says on the Emplacement AD header that the match is by the name the device gave itself, on both grids, with the funnel kept' {
        # The funnel's style is based on the column's own, so the tooltip is looked for down the chain.
        function Get-HeaderTip($Style) {
            while ($Style) {
                $setter = $Style.Setters | Where-Object { $_.Property -eq [System.Windows.FrameworkElement]::ToolTipProperty } | Select-Object -First 1
                if ($setter) { return $setter.Value }
                $Style = $Style.BasedOn
            }
        }
        foreach ($name in 'dhcp_grid', 'dhcpr_grid') {
            $grid = $script:Root.FindName($name)
            $ad = @($grid.Columns | Where-Object { $_.SortMemberPath -eq 'ADText' })[0]
            Get-HeaderTip $ad.HeaderStyle | Should -Be 'Cherché d''après le nom que l''appareil s''est donné'
            @($ad.HeaderStyle.Setters | Where-Object { $_.Property -eq [System.Windows.FrameworkElement]::TagProperty } | ForEach-Object Value) | Should -Be 'Filter' -Because 'the funnel is still there'
            Get-HeaderTip (@($grid.Columns | Where-Object { $_.SortMemberPath -ne 'ADText' })[0]).HeaderStyle | Should -BeNullOrEmpty
        }
    }

    It 'Has a tooltip on the Actualiser of the message, as the rail''s has' {
        $script:Root.FindName('dhcp_message_refresh').ToolTip | Should -Be $script:Root.FindName('dhcp_refresh').ToolTip
    }
}

Describe 'The width of the rail' {
    BeforeAll {
        $script:WidthHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:WidthHost }
        $script:Root = $script:DhcpPage.Root
        $script:RailColumn = $script:Root.FindName('dhcp_rail_column')

        function Set-TestWidth([double]$Width) {
            # The page laid out in a window of that width (the grid's margins left out).
            $size = [System.Windows.Size]::new($Width, 700)
            $script:Root.Measure($size)
            $script:Root.Arrange([System.Windows.Rect]::new($size))
            $script:Root.UpdateLayout()
        }
        function Move-TestSplitter([double]$By) {
            # As the arrows and a screen reader move it.
            [System.Windows.Automation.Peers.GridSplitterAutomationPeer]::new($script:Root.FindName('dhcp_splitter')).GetPattern('Transform').Move($By, 0)
            $script:Root.UpdateLayout()
        }
    }
    BeforeEach {
        Mock Save-Appearance {}
        $script:Appearance.DhcpRailWidth = 0.0
        $script:RailColumn.Width = [System.Windows.GridLength]::new(300)
        Set-TestWidth 1600
    }
    AfterAll {
        $script:Appearance.DhcpRailWidth = 0.0
        $script:RailColumn.Width = [System.Windows.GridLength]::new(300)
    }

    It 'Opens at 300, or as it was left, within its bounds' {
        Get-DhcpRailWidth | Should -Be 300
        $script:Appearance.DhcpRailWidth = 420.0
        Get-DhcpRailWidth | Should -Be 420
        $script:Appearance.DhcpRailWidth = 12.0
        Get-DhcpRailWidth | Should -Be 220
        $script:Appearance.DhcpRailWidth = 5000.0
        Get-DhcpRailWidth | Should -Be 600
    }

    It 'Goes to 600 at most, leaves the other side its room, and keeps its own least in a window too narrow for both' {
        Get-DhcpRailLimit 3840 | Should -Be 600
        Get-DhcpRailLimit 1090 | Should -Be 434
        Get-DhcpRailLimit 500 | Should -Be 220
    }

    It 'Follows its edge, between 220 and 600' {
        $script:RailColumn.ActualWidth | Should -Be 300
        Move-TestSplitter 100
        $script:RailColumn.ActualWidth | Should -Be 400
        Move-TestSplitter -5000
        $script:RailColumn.ActualWidth | Should -Be 220
        Move-TestSplitter 5000
        $script:RailColumn.ActualWidth | Should -Be 600
    }

    It 'Gives way in a narrower window, and has its width back in a wider one' {
        Move-TestSplitter 300
        Set-TestWidth 1122
        $script:RailColumn.ActualWidth | Should -Be (Get-DhcpRailLimit $script:Root.FindName('dhcp_body').ActualWidth)
        $script:RailColumn.ActualWidth | Should -BeLessThan 600
        Set-TestWidth 1600
        $script:RailColumn.ActualWidth | Should -Be 600
    }

    It 'Is kept when it changed, and only then; back at 300, nothing is kept' {
        Save-DhcpRailWidth
        Should -Invoke Save-Appearance -Times 0 -Exactly
        Move-TestSplitter 80
        Save-DhcpRailWidth
        $script:Appearance.DhcpRailWidth | Should -Be 380
        Save-DhcpRailWidth
        Should -Invoke Save-Appearance -Times 1 -Exactly
        Move-TestSplitter -80
        Save-DhcpRailWidth
        $script:Appearance.DhcpRailWidth | Should -Be 0
        Should -Invoke Save-Appearance -Times 2 -Exactly
    }

    It 'Goes back to 300 with a double-click on its edge' {
        Move-TestSplitter 80
        $click = [System.Windows.Input.MouseButtonEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0, 'Left')
        $click.RoutedEvent = [System.Windows.Controls.Control]::MouseDoubleClickEvent
        $script:Root.FindName('dhcp_splitter').RaiseEvent($click)
        $click.Handled | Should -BeTrue -Because 'the second click must not start a drag'
        $script:Root.UpdateLayout()
        $script:RailColumn.ActualWidth | Should -Be 300
    }
}

Describe 'Servers that share a first label, and a hub with several partners' {
    BeforeAll {
        $script:LabelHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:LabelHost }
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Says a server by its first label, or by its whole name when another server of the list has the same one' {
        $list = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }, [pscustomobject]@{ Name = 'dhcp-01.nord.demo.local' }, [pscustomobject]@{ Name = 'dhcp-02.demo.local' })
        Get-DhcpDistinctName 'dhcp-02.demo.local' $list | Should -Be 'DHCP-02'
        Get-DhcpDistinctName 'dhcp-01.demo.local' $list | Should -Be 'dhcp-01.demo.local'
        Get-DhcpDistinctName 'dhcp-01.nord.demo.local' $list | Should -Be 'dhcp-01.nord.demo.local'
        Get-DhcpDistinctName '10.0.0.5' $list | Should -Be '10.0.0.5'
        Get-DhcpDistinctName 'dhcp-01.demo.local' @() | Should -Be 'DHCP-01'
    }

    It 'A server down while its failover partner answered is neither named as searched nor as failed: the pair was searched' {
        $page = $script:DhcpPage
        $page.Servers = @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $page.Saved = @($page.Servers.Name)
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.demo.local' 'le serveur ne répond pas')
        $two = New-DhcpServerRead 'dhcp-02.demo.local'
        $two.Failover = @([pscustomobject]@{ Name = 'pair'; Partner = 'dhcp-01.demo.local'; ScopeIds = @(); Mode = 'LoadBalance'; State = 'Normal' })
        Set-DhcpServerCache $two
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-03.demo.local' 'accès refusé (Utilisateurs DHCP)')
        Update-DhcpGroup
        @(Get-DhcpAddedName) | Should -Be 'DHCP-02'
        @(Get-DhcpAddedName -Failed) | Should -Be 'DHCP-03' -Because 'DHCP-03 has no partner that answered'
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-02.demo.local' 'le serveur ne répond pas')
        Update-DhcpGroup
        @(Get-DhcpAddedName -Failed) | Should -Be 'DHCP-01', 'DHCP-02', 'DHCP-03' -Because 'a pair whose two servers failed wasn''t searched'
    }
    It 'Labels a pair with ⇄ and a hub with its partners with commas' {
        Get-DhcpGroupLabel @('dhcp-01.demo.local', 'dhcp-02.demo.local') | Should -Be 'DHCP-01 ⇄ DHCP-02'
        Get-DhcpGroupLabel @('br1.demo.local', 'br2.demo.local', 'hub.demo.local') | Should -Be 'BR1, BR2, HUB'
        Get-DhcpGroupLabel @('dhcp-01.demo.local') | Should -Be 'DHCP-01'
    }

    It 'Gives the rail''s groups the page''s labels, and the other lines the same names' {
        $page = $script:DhcpPage
        $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }, [pscustomobject]@{ Name = 'dhcp-01.nord.demo.local' })
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.demo.local' 'hors service')
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.nord.demo.local' 'hors service')
        Update-DhcpGroup
        @($page.Groups | ForEach-Object Label) | Should -Be 'dhcp-01.demo.local', 'dhcp-01.nord.demo.local'
        @(Get-DhcpAddedName -Failed) | Should -Be 'dhcp-01.demo.local', 'dhcp-01.nord.demo.local'
        $hub = New-DhcpServerRead 'hub.demo.local'
        $hub.Failover = @([pscustomobject]@{ Name = 'a'; Partner = 'br1.demo.local'; ScopeIds = @(); Mode = 'LoadBalance'; State = 'Normal' }, [pscustomobject]@{ Name = 'b'; Partner = 'br2.demo.local'; ScopeIds = @(); Mode = 'LoadBalance'; State = 'Normal' })
        $page.Servers = @([pscustomobject]@{ Name = 'hub.demo.local' }, [pscustomobject]@{ Name = 'br1.demo.local' }, [pscustomobject]@{ Name = 'br2.demo.local' })
        Clear-DhcpCache
        Set-DhcpServerCache $hub
        Update-DhcpGroup
        $page.Groups[0].Label | Should -Be 'BR1, BR2, HUB'
        $page.Groups[0].Sub | Should -Be 'basculement'
    }
}

Describe 'The server whose scopes are scrolled stays named at the top of the rail' {
    BeforeAll {
        $script:PinHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:PinHost }
        $script:Root = $script:DhcpPage.Root
        $script:Rail = $script:Root.FindName('dhcp_rail')
        $script:Scroll = $script:Root.FindName('dhcp_rail_scroll')

        function Update-TestLayout {
            $size = [System.Windows.Size]::new(1200, 700)
            $script:Root.Measure($size)
            $script:Root.Arrange([System.Windows.Rect]::new($size))
            $script:Root.UpdateLayout()
        }
        function Set-TestScroll([double]$Offset) {
            $script:Scroll.ScrollToVerticalOffset($Offset)
            Update-TestLayout
            $script:Scroll.VerticalOffset | Should -Be $Offset
        }
        function Get-TestTop($Element) {
            # Where it shows: from the top of what the rail's scroll leaves in sight.
            $Element.TranslatePoint([System.Windows.Point]::new(0, 0), $script:Scroll).Y
        }
        function Get-TestHeader([int]$Index) { $script:Rail.Children[$Index].Children[0] }
        function Get-TestScope([int]$Block, [int]$Index) { @($script:Rail.Children[$Block].Children | Where-Object { $_ -is [System.Windows.Controls.Button] })[$Index] }
        function Get-TestBlockTop([int]$Index) { [System.Windows.Media.VisualTreeHelper]::GetOffset($script:Rail.Children[$Index]).Y }
    }
    BeforeEach {
        Reset-DhcpPage
        # Three servers (not a small site: each has its Retirer) of 15 scopes: far more than the rail shows.
        $page = $script:DhcpPage
        $page.Groups = @(foreach ($n in 1..3) {
                New-TestGroup @("dhcp-0$n.demo.local") @(foreach ($i in 1..15) { New-TestScopeRow "dhcp-0$n.demo.local" "10.$n.$i.0" "Étendue $n-$i" })
            })
        $page.Servers = @($page.Groups | ForEach-Object { [pscustomobject]@{ Name = $_.Servers[0] } })
        $page.Added = @($page.Servers | ForEach-Object Name)
        $page.ReadVersion++
        $page.RailKey = ''
        $script:Scroll.ScrollToVerticalOffset(0)
        Update-DhcpRail
        Update-TestLayout
    }
    AfterAll {
        $script:Scroll.ScrollToVerticalOffset(0)
        Reset-DhcpPage
    }

    It 'Leaves every header in its place while nothing is scrolled' {
        $script:DhcpPage.RailPinned | Should -BeNullOrEmpty
        foreach ($i in 0..2) {
            Get-TestTop (Get-TestHeader $i) | Should -Be (Get-TestBlockTop $i)
            (Get-TestHeader $i).Tag.Visibility | Should -Be 'Collapsed'
        }
    }

    It 'Holds the header of the server scrolled at the top, over its scopes, and no other' {
        Set-TestScroll 300
        Get-TestTop (Get-TestHeader 0) | Should -Be 0
        (Get-TestHeader 0).Tag.Visibility | Should -Be 'Visible'
        Get-TestTop (Get-TestHeader 1) | Should -Be ((Get-TestBlockTop 1) - 300)
        [System.Windows.Controls.Panel]::GetZIndex((Get-TestHeader 0)) | Should -Be 1
        # The card's own background (no theme is loaded here): the scopes don't show through.
        $script:Root.Resources['R.Surface'] = [System.Windows.Media.Brushes]::Beige
        try { (Get-TestHeader 0).Background | Should -Be ([System.Windows.Media.Brushes]::Beige) } finally { $script:Root.Resources.Remove('R.Surface') }
        (Get-TestHeader 0).ActualWidth | Should -Be (Get-TestScope 0 0).ActualWidth
        # The next server: its own, and the first one's back where it was.
        $offset = [Math]::Round((Get-TestBlockTop 1) + 200)
        Set-TestScroll $offset
        Get-TestTop (Get-TestHeader 1) | Should -Be 0
        Get-TestTop (Get-TestHeader 0) | Should -Be ((Get-TestBlockTop 0) - $offset)
        (Get-TestHeader 0).Tag.Visibility | Should -Be 'Collapsed'
        Set-TestScroll 0
        $script:DhcpPage.RailPinned | Should -BeNullOrEmpty
        Get-TestTop (Get-TestHeader 1) | Should -Be (Get-TestBlockTop 1)
    }

    It 'Is pushed out by the next server, never over it' {
        $offset = [Math]::Round((Get-TestBlockTop 1) - 20)
        Set-TestScroll $offset
        $header = Get-TestHeader 0
        $top = Get-TestTop $header
        $top | Should -BeLessThan 0
        $top + $header.ActualHeight | Should -BeLessOrEqual (Get-TestTop (Get-TestHeader 1))
    }

    It 'Holds the new header of a block built again while it is scrolled' {
        Set-TestScroll 300
        $old = Get-TestHeader 0
        # Same scopes, the same height: the scroll itself doesn't change.
        $script:DhcpPage.Groups[0].Sub = 'autre.local'
        Update-DhcpRail
        Update-TestLayout
        $new = Get-TestHeader 0
        [object]::ReferenceEquals($new, $old) | Should -BeFalse
        Get-TestTop $new | Should -Be 0
        [object]::ReferenceEquals($script:DhcpPage.RailPinned, $new) | Should -BeTrue
    }

    It 'Brings a scope into view below the header, not under it, and leaves one in sight where it is' {
        Set-TestScroll 500
        (Get-TestScope 0 3).BringIntoView()
        Update-TestLayout
        Get-TestTop (Get-TestHeader 0) | Should -Be 0
        [Math]::Round((Get-TestTop (Get-TestScope 0 3)) - (Get-TestHeader 0).ActualHeight, 3) | Should -Be 0
        $offset = $script:Scroll.VerticalOffset
        (Get-TestScope 0 4).BringIntoView()
        Update-TestLayout
        $script:Scroll.VerticalOffset | Should -Be $offset
        # Down the rail: at the bottom, as before.
        (Get-TestScope 2 14).BringIntoView()
        Update-TestLayout
        [Math]::Round((Get-TestTop (Get-TestScope 2 14)) + (Get-TestScope 2 14).ActualHeight, 3) | Should -BeLessOrEqual ([Math]::Round($script:Scroll.ViewportHeight, 3))
    }

    It 'Shows a search''s match below its server''s header, in a rail just built' {
        $page = $script:DhcpPage
        $page.Query = 'Étendue 2-1'
        $page.SearchMemo = @{ Query = $page.Query; ByScope = @{} }
        $page.ReadVersion++
        $page.RailKey = ''
        Set-TestScroll $script:Scroll.ScrollableHeight
        Update-DhcpRail
        Update-TestLayout
        $page.RailFind | Should -BeExactly 'Étendue 2-1'
        (Get-TestTop (Get-TestScope 1 0)) | Should -BeGreaterOrEqual (Get-TestHeader 1).ActualHeight
        (Get-TestTop (Get-TestScope 1 0)) | Should -BeLessThan $script:Scroll.ViewportHeight
    }

    It 'Goes up and down in the rail''s order, whatever is held at the top' {
        Set-TestScroll 300
        $first = @(Get-DhcpBlockElement $script:Rail.Children[0])
        $second = @(Get-DhcpBlockElement $script:Rail.Children[1])
        foreach ($i in 1..15) {
            [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $first[$i] -1), $first[$i - 1]) | Should -BeTrue
            [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $first[$i - 1] 1), $first[$i]) | Should -BeTrue
        }
        # From a server to the next, by its Retirer; none past the ends, nor from elsewhere.
        [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $first[15] 1), $second[0]) | Should -BeTrue
        [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $second[0] -1), $first[15]) | Should -BeTrue
        Get-DhcpRailNext $script:Rail $first[0] -1 | Should -BeNullOrEmpty
        Get-DhcpRailNext $script:Rail (Get-TestScope 2 14) 1 | Should -BeNullOrEmpty
        Get-DhcpRailNext $script:Rail $script:Root.FindName('dhcp_query') 1 | Should -BeNullOrEmpty
    }

    It 'Leaves a server with no scope to scroll away' {
        $script:DhcpPage.Groups = @(New-TestGroup @('dhcp-01.demo.local') @() 'injoignable') + @($script:DhcpPage.Groups[1, 2])
        Update-DhcpRail
        Update-TestLayout
        Set-TestScroll 15
        $script:DhcpPage.RailPinned | Should -BeNullOrEmpty
        Get-TestTop (Get-TestHeader 0) | Should -Be ((Get-TestBlockTop 0) - 15)
    }
}

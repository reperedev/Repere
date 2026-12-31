# The DHCP tab (DhcpPage.ps1, DhcpAnswer.ps1), without Repère's window: what it decides with no window (the per-server queue of reads, what
# a box saves, the rail and what its search finds, a scope's figures, what the filter looks for, what Actualiser reads
# again, why a grid is empty); the page built offscreen, with the controls the tests and the window name; and the page end to
# end on the DHCP runspaces with the fake DhcpServer module and the fake AD: the rail it makes, a scope read, a search, a
# server removed, Actualiser, the hooks of the fake module.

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
    function Show-ActionReport([string[]]$Lines, [string]$Title) { $script:Notices.Add("$Title | $($Lines -join ' / ')") }
    function Show-Page([string]$Name) { $script:PageShown = $Name }
    function Show-ComputerDetail($Computer, $Owner, $Icon) { $script:Opened.Add($Computer) }
    function Open-ButtonMenu($Button) {}

    $script:AllServers = @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local')
    function Remove-TestServer([string]$Label) {
        # As unticked in Ajouter ou retirer des serveurs…, by its name.
        Set-DhcpPick @() @(Get-DhcpPickGroup | Where-Object { $_.Added -and $_.Label -eq $Label })
    }
    function Get-TestAll([object[]]$Groups) {
        # The names of the groups' servers: every one of them added.
        @($Groups | ForEach-Object { $_.Servers })
    }
    function Set-TestSite([object[]]$Groups) {
        # The groups as Update-DhcpGroup leaves them, every server added.
        $page = $script:DhcpPage
        $page.Servers = @(Get-TestAll $Groups | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $page.Added = @(Get-TestAll $Groups)
        $page.Groups = $Groups
        $page.ReadVersion++
    }

    function Reset-DhcpPage {
        # As the tab is before its first read: the fake servers as they are by default, nothing kept (in the cache, in the
        # page, in parametres.json, which is a file of the test's own).
        foreach ($name in 'DENIED', 'UNREACHABLE', 'NOMODULE', 'DELAY', 'LOG', 'LEASES', 'NOFQDN', 'FAILOVER') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
        Remove-Item Env:\REPERE_FAKEAD_LOG -ErrorAction Ignore
        Clear-DhcpCache
        $script:DhcpModuleFound = $false
        $script:fakeADModule = $script:FakeADFile
        $script:DhcpModule = $script:FakeDhcpModule
        $script:SettingsPath = Join-Path $TestDrive "$([guid]::NewGuid())\parametres.json"
        $script:AppearancePath = Join-Path $TestDrive "$([guid]::NewGuid())\apparence.json"
        $script:Appearance.FoldedDhcpServers = @()
        # The four fake servers added (with four, none is read until it is), as the tab and parametres.json have them.
        $null = Save-DhcpServerChoice $script:AllServers
        $script:Notices.Clear()
        $script:Opened.Clear()
        $page = $script:DhcpPage
        $page.Shown = $true; $page.Started = $false; $page.Mode = 'Leases'
        $page.ModuleProblem = ''; $page.ListProblem = ''; $page.ListReading = $false; $page.Servers = @(); $page.NoFqdn = @(); $page.Saved = @($script:AllServers); $page.Added = @($script:AllServers); $page.ChoiceRead = $false
        $page.Groups = @(); $page.Selected = $null; $page.Query = ''; $page.SearchFolded = @(); $page.FoundFor = ''; $page.LeaseOf = ''; $page.LeaseAt = ''
        $page.Answer = ''; $page.AnswerScope = ''; $page.Find = $null; $page.AnswerSince = [datetime]::MinValue; $page.SelectAddress = ''; $page.SelectTried = @(); $page.AnswerKept = $null; $page.AnswerSaid = ''
        $page.Queue = New-DhcpQueue; $page.Epoch = 0; $page.Plan = @{}; $page.Refreshing = @{}; $page.InQueue = $false; $page.QueueAgain = $false; $page.ViewAgain = $false; $page.RowScope = @{}
        $page.ReadVersion = 0; $page.Model = $null; $page.ModelKey = ''; $page.ScopeIndex = $null; $page.Merged = @{}; $page.RailDrawn = $null; $page.RailSpare = $null; $page.RailKey = ''; $page.RailBlocks = @{}; $page.RailOrder = @(); $page.RailItems = @{}; $page.RailState = @{}; $page.RailFocus = $null
        $page.ViewAt = [long]0; $page.Timing = $null; $page.OptionAsked.Clear()
        $page.Map = $null; $page.MapAt = $null; $page.MapBlock = $null; $page.MapTile = $null; $page.MapTileClicked = $false; $page.MapScope = ''; $page.MapAnswered = $false; $page.MapKeys = $false; $page.MapFocused = $false
        foreach ($timer in $page.ViewTimer, $page.ScopeTimer, $page.ClockTimer) { if ($timer) { $timer.Stop() } }
        $page.ClockTurn = 0
        $page.ClockLeft = @()
        if ($page.Root) {
            $page.Root.FindName('dhcp_query').Clear()
            $page.Root.FindName('dhcp_filter').Clear()
            # The toggle and the grid too, when the test before left them on Réservations or Adresses: Mode alone, set above,
            # doesn't change them.
            if ($page.Root.FindName('dhcp_mode_reservations').IsChecked) { $page.Mode = 'Reservations' }
            if ($page.Root.FindName('dhcp_mode_addresses').IsChecked) { $page.Mode = 'Addresses' }
            Set-DhcpMode 'Leases'
            # Clearing the boxes started the pauses before a search and a filter: not wanted.
            foreach ($timer in $page.SearchTimer, $page.FilterTimer) { $timer.Stop() }
            Update-PageColumn $page.Leases
            Update-PageColumn $page.Reservations
        }
        foreach ($grid in $page.Leases, $page.Reservations) { if ($grid.Rows) { $grid.Rows.Clear() } }
        # The Border a window's test left the page in (Close-TestWindow) changed for a new one: once something has had it
        # laid out, it holds up the layout of the page in the tests that follow.
        if ($page.Root -and $page.Root.Parent -is [System.Windows.Controls.Border]) {
            $page.Root.Parent.Child = $null
            $null = [System.Windows.Controls.Border]@{ Child = $page.Root }
        }
    }

    function Wait-DhcpPage([int]$Seconds = 60) {
        # Until nothing is being read (the timers of the real window do what this does: the reads that ended, and the redraw put
        # off while others were still to come). Short sleeps: nearly every test of the page waits here, most of them for 0.5 s.
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        do {
            Start-Sleep -Milliseconds 10
            Complete-BackgroundRead
        } while ($watch.Elapsed.TotalSeconds -lt $Seconds -and ($script:DhcpPage.ListReading -or @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count -or $script:BackgroundReadList.Count))
        Start-Sleep -Milliseconds 10
        Complete-BackgroundRead
        if ($script:DhcpPage.ViewTimer -and $script:DhcpPage.ViewTimer.IsEnabled) { Update-DhcpViewLate }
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
    # The page's timers (the search's pause, the filter's, the clock) stopped: a later file's tests pump the dispatcher, which
    # would tick them.
    foreach ($timer in $script:DhcpPage.SearchTimer, $script:DhcpPage.FilterTimer, $script:DhcpPage.ViewTimer, $script:DhcpPage.ScopeTimer, $script:DhcpPage.ClockTimer) { if ($timer) { $timer.Stop() } }
    # A tick already queued when its timer stopped still runs once the dispatcher is pumped, by whichever file does it next, in
    # its own state: it runs here, where the page is.
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
    foreach ($timer in $script:DhcpPage.SearchTimer, $script:DhcpPage.FilterTimer, $script:DhcpPage.ViewTimer, $script:DhcpPage.ScopeTimer, $script:DhcpPage.ClockTimer) { if ($timer) { $timer.Stop() } }
    foreach ($name in 'DENIED', 'UNREACHABLE', 'NOMODULE', 'DELAY', 'LOG', 'LEASES', 'NOFQDN', 'FAILOVER') { Remove-Item "Env:\REPERE_FAKEAD_DHCP_$name" -ErrorAction Ignore }
    Clear-DhcpCache
    Remove-Module FakeDhcp -Force -ErrorAction Ignore
    if ($script:DhcpReadPool) { $script:DhcpReadPool.Dispose(); $script:DhcpReadPool = $null }
}

Describe 'The queue of reads: one at a time for a server, the servers side by side' {
    BeforeEach { $script:Queue = New-DhcpQueue }

    It 'Starts the first read of each server, and no second one while it runs' {
        foreach ($id in 1..3) { $null = Add-DhcpQueueItem $script:Queue @{ Key = "scope|a|$id"; Target = 'a'; Why = 'Plan' } }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|b|1'; Target = 'b'; Why = 'Plan' }
        $first = @(Get-DhcpQueueStart $script:Queue)
        @($first | ForEach-Object Key) | Should -Be 'scope|a|1', 'scope|b|1'
        @(Get-DhcpQueueStart $script:Queue).Count | Should -Be 0 -Because 'both servers have a read running'
    }

    It 'Goes on in the order asked (first in, first out) as each read ends' {
        foreach ($id in 1..3) { $null = Add-DhcpQueueItem $script:Queue @{ Key = "scope|a|$id"; Target = 'a'; Why = 'Plan' } }
        $order = foreach ($i in 1..3) {
            $item = @(Get-DhcpQueueStart $script:Queue)[0]
            $item.Key
            Complete-DhcpQueueItem $script:Queue $item
        }
        $order | Should -Be 'scope|a|1', 'scope|a|2', 'scope|a|3'
        @(Get-DhcpQueueBusy $script:Queue).Count | Should -Be 0
    }

    It 'Asks for the same read once, whether it waits or runs' {
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Plan' } | Should -BeTrue
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' } | Should -BeFalse
        $item = @(Get-DhcpQueueStart $script:Queue)[0]
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' } | Should -BeFalse -Because 'it runs'
        Complete-DhcpQueueItem $script:Queue $item
        Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' } | Should -BeTrue -Because 'it is done: asked again, it is another read'
    }

    It '-Front puts a read before those waiting, and brings one that waits to the front' {
        foreach ($id in 1..3) { $null = Add-DhcpQueueItem $script:Queue @{ Key = "scope|a|$id"; Target = 'a'; Why = 'Plan' } }
        $null = Get-DhcpQueueStart $script:Queue
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|9'; Target = 'a'; Why = 'Select' } -Front
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|3'; Target = 'a'; Why = 'Select' } -Front
        @($script:Queue.Servers['a'].Pending | ForEach-Object Key) | Should -Be 'scope|a|3', 'scope|a|9', 'scope|a|2'
    }

    It 'Asks nothing of a server removed meanwhile: its reads are dropped, not started' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a.demo.local|1'; Target = 'a.demo.local'; Why = 'Plan' }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|b.demo.local|1'; Target = 'b.demo.local'; Why = 'Plan' }
        $started = @(Get-DhcpQueueStart $script:Queue @('b.demo.local'))
        @($started | ForEach-Object Target) | Should -Be 'b.demo.local'
        $script:Queue.Wanted.Contains('scope|a.demo.local|1') | Should -BeFalse -Because 'it can be asked again once the server is added'
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|c.demo.local|1'; Target = 'c.demo.local'; Why = 'Plan' }
        @(Get-DhcpQueueStart $script:Queue @()).Count | Should -Be 0
    }

    It 'Remove-DhcpQueueItem -Why takes out the scopes a choice asked for, not what something else wants' {
        # The first of the server runs; the others wait.
        foreach ($item in @(
            @{ Key = 'scope|a|1'; Why = 'Select' }, @{ Key = 'scope|a|2'; Why = 'Select' }, @{ Key = 'scope|a|3'; Why = 'Plan' }, @{ Key = 'scope|a|4'; Why = 'Refresh' }
            @{ Key = 'scope|a|5'; Why = 'Select'; Figures = $true }, @{ Key = 'scope|a|6'; Why = 'Select'; FirstServer = 'b' }, @{ Key = 'scope|a|7'; Why = 'Select'; Figures = $false }
            @{ Key = 'find|a|8'; Kind = 'Find'; Why = 'Select' })) {
            $item.Target = 'a'
            if (-not $item['Kind']) { $item.Kind = 'Scope' }
            $null = Add-DhcpQueueItem $script:Queue $item
        }
        $null = Get-DhcpQueueStart $script:Queue
        Remove-DhcpQueueItem $script:Queue 'Scope' 'scope|a|7' -Why 'Select'
        @($script:Queue.Servers['a'].Pending | ForEach-Object Key) | Should -Be 'scope|a|3', 'scope|a|4', 'scope|a|5', 'scope|a|6', 'scope|a|7', 'find|a|8' -Because 'only the second was wanted for the choice alone'
        $script:Queue.Servers['a'].Running.Key | Should -Be 'scope|a|1' -Because 'one under way goes on'
        $script:Queue.Wanted.Contains('scope|a|1') | Should -BeTrue
        $script:Queue.Wanted.Contains('scope|a|2') | Should -BeFalse -Because 'it can be asked again'
    }

    It 'Complete-DhcpQueueItem -KeepWanted: a read that goes on with the partner is still wanted' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Select' }
        $item = @(Get-DhcpQueueStart $script:Queue)[0]
        Complete-DhcpQueueItem $script:Queue $item -KeepWanted
        $script:Queue.Wanted.Contains('scope|a|1') | Should -BeTrue
        $script:Queue.Servers['a'].Running | Should -BeNullOrEmpty
    }

    It 'Get-DhcpQueueBusy names the servers with a read running or waiting' {
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|b|1'; Target = 'b'; Why = 'Plan' }
        $null = Add-DhcpQueueItem $script:Queue @{ Key = 'scope|a|1'; Target = 'a'; Why = 'Plan' }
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
        @(Get-DhcpRailView $script:Groups @()).Count | Should -Be 0 -Because 'none added: the rail has only Ajouter ou retirer des serveurs…'
    }

    It 'Folded, a server keeps its place and none of its scopes is in sight: a pair is folded by either of its two' {
        $all = Get-TestAll $script:Groups
        @(Get-DhcpRailView $script:Groups $all | ForEach-Object Folded) | Should -Be $false, $false, $false
        foreach ($name in 'dhcp-01.demo.local', 'dhcp-02.demo.local') {
            $view = @(Get-DhcpRailView $script:Groups $all '' '' @($name))
            @($view | ForEach-Object Folded) | Should -Be $true, $false, $false -Because $name
            @($view | ForEach-Object Shown) | Should -Be $true, $true, $true
            @($view[0].Scopes | Where-Object Shown).Count | Should -Be 0
            @($view[2].Scopes | Where-Object { -not $_.Shown }).Count | Should -Be 0
        }
        # What a search finds in it still brings its header.
        $view = @(Get-DhcpRailView $script:Groups $all '' 'invités' @('dhcp-01.demo.local'))
        $view[0].Shown | Should -BeTrue
        @($view[0].Scopes | Where-Object Shown).Count | Should -Be 0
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

    It 'Marks the scope chosen, during a search too' {
        $key = Get-DhcpScopeKey $script:Pair.Scopes[1]
        $key | Should -BeExactly 'dhcp-01.demo.local|10.0.4.0'
        @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) $key)[0].Scopes | ForEach-Object Selected) | Should -Be $false, $true, $false
        @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) $key 'postes')[0].Scopes | ForEach-Object Selected) | Should -Be $false, $true, $false
    }

    It 'Gives each scope its percent, its prefix and whether it is on, and a full one is known by its percent' {
        $scopes = @((Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups))[0].Scopes)
        @($scopes | ForEach-Object Percent) | Should -Be 84, 95, 0
        @($scopes | ForEach-Object Prefix) | Should -Be '10.0.1.0/24', '10.0.4.0/24', '10.0.9.0/24'
        @($scopes | ForEach-Object Active) | Should -Be $true, $true, $false
    }

    It 'A search leaves in sight the scopes it finds, with their server' {
        $view = @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' ' postes ')
        @($view | ForEach-Object Label) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03', 'DHCP-NORD' -Because 'the others are hidden, not taken out of the rail'
        @($view | ForEach-Object Shown) | Should -Be $true, $false, $true
        @($view[0].Scopes | ForEach-Object Shown) | Should -Be $true, $false, $false
        @($view[2].Scopes | ForEach-Object Shown) | Should -Be $true
        $address = @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' '10.0.4.77')
        @($address | ForEach-Object Shown) | Should -Be $true, $false, $false
        @($address[0].Scopes | ForEach-Object Shown) | Should -Be $false, $true, $false
        @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' 'zzz' | ForEach-Object Shown) | Should -Be $false, $false, $false
    }

    It 'A server found is in sight with all its scopes, by either name of a pair, even when it couldn''t be read' {
        $view = @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' 'DHCP-02')
        @($view | ForEach-Object Shown) | Should -Be $true, $false, $false
        @($view[0].Scopes | ForEach-Object Shown) | Should -Be $true, $true, $true
        @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' 'dhcp-03' | ForEach-Object Shown) | Should -Be $false, $true, $false
    }

    It 'With no search, everything is in sight' {
        $view = @(Get-DhcpRailView $script:Groups (Get-TestAll $script:Groups) '' '   ')
        @($view | ForEach-Object Shown) | Should -Be $true, $true, $true
        @($view.Scopes | Where-Object { -not $_.Shown }).Count | Should -Be 0
    }

    It 'Get-DhcpAddedGroup: a group is added while one of its servers is' {
        @(Get-DhcpAddedGroup $script:Groups @('dhcp-01.demo.local')).Count | Should -Be 1
        @(Get-DhcpAddedGroup $script:Groups @('dhcp-03.demo.local', 'dhcp-nord.nord.demo.local')).Count | Should -Be 2
        @(Get-DhcpAddedGroup $script:Groups @()).Count | Should -Be 0
        # Whatever the case, or the dot a DNS name may end with; each group once, in the rail's order.
        @(Get-DhcpAddedGroup $script:Groups @('dhcp-nord.nord.demo.local', 'DHCP-02.demo.local.', 'dhcp-01.demo.local') | ForEach-Object Label) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-NORD'
    }
}

Describe 'The figures of a scope' {
    It 'Says how many addresses are in use out of those the server can give, how many are free, and the share of the bar' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $scope.InUse = 16; $scope.Free = 184; $scope.Percent = 8
        $usage = Get-DhcpUsage $scope
        $usage.Used | Should -Be 16
        $usage.Free | Should -Be 184
        $usage.Total | Should -Be 200
        $usage.Share | Should -BeExactly 0.08
        $usage.Text | Should -BeExactly '16 sur 200 utilisées'
        $usage.FreeText | Should -BeExactly '184 libres'
        $usage.Full | Should -BeFalse
    }

    It 'Counts a reservation once: the server''s in-use figure already has them (DC01: in use 10, reserved 5, free 210)' {
        $scope = New-TestScopeRow 'dc01.demo.local' '172.20.2.0' 'REPERE-TEST réservations' '' 50
        $scope.InUse = 10; $scope.Reserved = 5; $scope.Free = 210
        $usage = Get-DhcpUsage $scope
        $usage.Used | Should -Be 10
        $usage.Total | Should -Be 220
        $usage.Share | Should -BeExactly (10 / 220)
        $usage.Text | Should -BeExactly '10 sur 220 utilisées'
    }

    It 'Takes nothing off for the reservations, even when the server says fewer in use than reserved' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 50
        $scope.InUse = 3; $scope.Reserved = 5; $scope.Free = 20
        $usage = Get-DhcpUsage $scope
        $usage.Used | Should -Be 3
        $usage.Total | Should -Be 23
    }

    It 'Says one, none and thousands: <Used> in use, <Free> free' -ForEach @(
        @{ Used = 1; Free = 199; Text = '1sur200utilisée'; FreeText = '199libres' }
        @{ Used = 0; Free = 200; Text = '0sur200utilisées'; FreeText = '200libres' }
        @{ Used = 199; Free = 1; Text = '199sur200utilisées'; FreeText = '1libre' }
        @{ Used = 200; Free = 0; Text = '200sur200utilisées'; FreeText = '0libres' }
        @{ Used = 1; Free = 65533; Text = '1sur65534utilisée'; FreeText = '65533libres' }
        @{ Used = 64000; Free = 1534; Text = '64000sur65534utilisées'; FreeText = '1534libres' }
    ) {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $scope.InUse = $Used; $scope.Free = $Free
        $usage = Get-DhcpUsage $scope
        # The thousands' separator is the culture's: any space, taken out here.
        $usage.Text -replace '\s', '' | Should -BeExactly $Text
        $usage.FreeText -replace '\s', '' | Should -BeExactly $FreeText
        if ($Used -ge 1000) { $usage.Text | Should -Not -Match '64000' -Because 'thousands are set apart' }
    }

    It 'Is full from 90 %, as the rail''s bar, and not at 89' {
        (Get-DhcpUsage (New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 89)).Full | Should -BeFalse
        (Get-DhcpUsage (New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 90)).Full | Should -BeTrue
    }

    It 'Does not divide by zero for a scope with no address' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Vide' '' 0
        $scope.InUse = 0; $scope.Free = 0; $scope.Reserved = 0
        $usage = Get-DhcpUsage $scope
        $usage.Total | Should -Be 0
        $usage.Share | Should -Be 0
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

Describe 'What the rail''s search finds' {
    BeforeAll {
        # 10.0.4.0/22: from 10.0.4.0 to 10.0.7.255.
        $script:Wide = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $script:Wide.Mask = '255.255.252.0'
        $script:Wide.Prefix = '10.0.4.0/22'
    }

    It 'A scope by its name, in any case, or by its prefix' {
        foreach ($text in 'WI-FI', 'invités', 'fi inv', '10.0.4', '10.0.4.0/22', '/22', '4') { Test-DhcpFoundScope $script:Wide $text | Should -BeTrue -Because "'$text' is in its name or its prefix" }
        foreach ($text in 'postes', '10.0.1', '/24', 'dhcp-01') { Test-DhcpFoundScope $script:Wide $text | Should -BeFalse -Because "'$text' isn't" }
    }

    It 'A full address, by the subnet that holds it' {
        Test-DhcpFoundScope $script:Wide '10.0.4.17' | Should -BeTrue
        Test-DhcpFoundScope $script:Wide '10.0.7.200' | Should -BeTrue
        Test-DhcpFoundScope $script:Wide '10.0.8.1' | Should -BeFalse
        Test-DhcpFoundScope $script:Wide '10.0.4.300' | Should -BeFalse -Because 'it isn''t an address'
    }

    It 'The start of an address, by the subnet it begins: 10.0.6 is in 10.0.4.0/22' {
        foreach ($text in '10.0.6', '10.0.6.', '10.0', '10.0.') { Test-DhcpFoundScope $script:Wide $text | Should -BeTrue -Because "'$text' begins addresses of the scope" }
        foreach ($text in '10.0.8', '10.0.8.', '10.1', '10.0.600') { Test-DhcpFoundScope $script:Wide $text | Should -BeFalse -Because "'$text' doesn't" }
    }

    It 'A start of an address with a part that starts with a zero is no address: 10.010 would be 10.8, read in octal' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.8.0.0' 'Postes'
        Test-DhcpFoundScope $scope '10.8' | Should -BeTrue
        foreach ($text in '10.010', '10.010.', '10.010.0', '012.8', '10.8.00') { Test-DhcpFoundScope $scope $text | Should -BeFalse -Because "'$text' isn't how an address is written" }
        # Still looked for as a text.
        $scope.Name = 'Salle 10.010'
        Test-DhcpFoundScope $scope '10.010' | Should -BeTrue
    }

    It 'A server by its short name, or by its whole name from the start; not by its domain, which they all have' {
        $pair = 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        foreach ($text in 'DHCP-02', 'dhcp', '-01', 'dhcp-01.demo', 'DHCP-02.demo.local') { Test-DhcpFoundServer $pair $text | Should -BeTrue -Because "'$text' names one of them" }
        foreach ($text in 'demo', '.local', 'dhcp-03', 'postes') { Test-DhcpFoundServer $pair $text | Should -BeFalse -Because "'$text' names neither" }
    }

    It 'Says nothing when something is found, and why nothing is' {
        Get-DhcpFindText '' $false $false | Should -BeExactly ''
        Get-DhcpFindText 'postes' $true $false | Should -BeExactly ''
        Get-DhcpFindText 'zzz' $false $true | Should -BeExactly 'Lecture des serveurs…' -Because 'a server still to come may have it'
        Get-DhcpFindText 'zzz' $false $false | Should -BeExactly 'Aucune étendue ni aucun serveur ajouté ne contient « zzz ».'
        Get-DhcpFindText '192.168.50.7' $false $false | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 192.168.50.7.'
    }

    It 'Names the servers that couldn''t be read, found or not: their scopes aren''t known' {
        Get-DhcpFindText 'postes' $true $false @('DHCP-03') | Should -BeExactly 'DHCP-03 n''a pas pu être lu.'
        Get-DhcpFindText 'zzz' $false $false @('DHCP-02', 'DHCP-03') | Should -BeExactly 'Aucune étendue ni aucun serveur ajouté ne contient « zzz ». DHCP-02 et DHCP-03 n''ont pas pu être lus.'
        Get-DhcpFindText '' $true $false @('DHCP-03') | Should -BeExactly '' -Because 'without a search, its block says it'
    }

    It 'Offers to filter the scope shown for a text that is no full address, found nowhere once all is read, when it has rows' {
        Get-DhcpFindFilterText 'ORD-01' $false $false $script:Wide 17 | Should -BeExactly 'Filtrer Wi-Fi invités sur « ORD-01 »'
        Get-DhcpFindFilterText '' $false $false $script:Wide 17 | Should -BeExactly '' -Because 'no search'
        Get-DhcpFindFilterText 'ORD-01' $true $false $script:Wide 17 | Should -BeExactly '' -Because 'the rail shows what it found'
        Get-DhcpFindFilterText 'ORD-01' $false $true $script:Wide 17 | Should -BeExactly '' -Because 'a server still to come may have it'
        Get-DhcpFindFilterText 'ORD-01' $false $false $null 0 | Should -BeExactly '' -Because 'no scope is shown'
        Get-DhcpFindFilterText 'ORD-01' $false $false $script:Wide 0 | Should -BeExactly '' -Because 'there is no row to filter'
        Get-DhcpFindFilterText '192.168.50.7' $false $false $script:Wide 17 | Should -BeExactly '' -Because 'a full address: the note says no scope holds it'
    }

    It 'Cuts the scope''s name to 40 characters and the text to 30 in the button, and takes braces and _ as they are' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.9.0' ("{0} _a`r`n{" + 'N' * 300)
        $query = '{1}_{' + 'q' * 60
        $said = Get-DhcpFindFilterText $query $false $false $scope 3
        $said | Should -BeExactly ('Filtrer {0} sur « {1} »' -f ($scope.Name.Substring(0, 39) + '…'), ($query.Substring(0, 29) + '…'))
        $said | Should -Not -Match '[\r\n]'
    }
}

Describe 'What the rail''s search finds among many scopes' {
    It 'Is what it finds one by one: <Text>' -ForEach @(
        foreach ($text in 'invit', 'POSTES', '10.0.4', '10.0.6', '10.0.6.', '10.0.', '10.', '10', '4', '/22', '10.0.600', '10.010', '10.8', '0.0', 'zzz', '.', '(', '*') { @{ Text = $text } }
    ) {
        $scopes = @(
            New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
            New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes (nord)'
            New-TestScopeRow 'dhcp-01.demo.local' '10.8.0.0' 'Étage 10.0.6'
            New-TestScopeRow 'dhcp-01.demo.local' '10.0.7.0' ''
        )
        $scopes[0].Mask = '255.255.252.0'
        $scopes[0].Prefix = '10.0.4.0/22'
        $scopes[3].Mask = 'pas un masque'
        # Two rows of the same values are two scopes.
        $scopes += $scopes[1].PSObject.Copy()
        $flags = Get-DhcpFoundFlag $scopes $Text
        $flags | Should -Be @($scopes | ForEach-Object { Test-DhcpFoundScope $_ $Text })
        (Get-DhcpFoundFlag @() $Text).Count | Should -Be 0
    }
}

Describe 'What Filtrer les résultats looks for in a row' {
    BeforeAll {
        $script:FilterRow = New-TestLeaseRow '10.0.1.11' 'ord-01.demo.local' '00-15-5d-0a-12-01'
        $script:FilterReservation = ConvertTo-DhcpReservationRow ([pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.1.50'); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = '00-17-c8-3a-5e-0b'; Name = 'IMP-1'; Description = '' }) 'dhcp-01.demo.local' 'Postes' $true
        function Test-FilterKept($Row, [string]$Text) { $Row.Text.Contains((ConvertTo-DhcpFilterText $Text)) }
    }

    It 'A full address is that one only: 10.0.1.1 isn''t 10.0.1.11, with a name or not, in Baux and in Réservations' {
        $nameless = New-TestLeaseRow '10.0.1.12' '' '00-15-5d-0a-12-02'
        Test-FilterKept $script:FilterRow '10.0.1.11' | Should -BeTrue
        Test-FilterKept $script:FilterRow ' 10.0.1.11 ' | Should -BeTrue
        Test-FilterKept $script:FilterRow '10.0.1.1' | Should -BeFalse
        Test-FilterKept $nameless '10.0.1.12' | Should -BeTrue
        Test-FilterKept $nameless '10.0.1.1' | Should -BeFalse
        Test-FilterKept $script:FilterReservation '10.0.1.50' | Should -BeTrue
        Test-FilterKept $script:FilterReservation '10.0.1.5' | Should -BeFalse
        Test-FilterKept $script:FilterRow '10.0.1.' | Should -BeTrue -Because 'the start of an address is any that begins so'
        Test-FilterKept $script:FilterRow '1.11' | Should -BeTrue
    }

    It 'A MAC address, whole or its start, with <Case>: <Text>' -ForEach @(
        @{ Case = 'dashes'; Text = '00-15-5D-0A-12-01' }, @{ Case = 'colons'; Text = '00:15:5d:0a:12:01' }, @{ Case = 'colons, its start'; Text = '00:15:5D' }, @{ Case = 'colons, being typed'; Text = '00:15:5' }
        @{ Case = 'dots in fours (Cisco)'; Text = '0015.5d0a.1201' }, @{ Case = 'dots, its start'; Text = '0015.5d' }, @{ Case = 'spaces'; Text = '00 15 5d' }, @{ Case = 'no separator'; Text = '00155d0a1201' }
        @{ Case = 'colons, a part from the middle'; Text = '5D:0A' }, @{ Case = 'no separator, a part from the middle'; Text = 'a1201' }
    ) {
        Test-FilterKept $script:FilterRow $Text | Should -BeTrue
        Test-FilterKept $script:FilterReservation $Text | Should -BeFalse
    }

    It 'Digits and dots are an address, not a MAC: 10.0.1 isn''t 1001' {
        $other = New-TestLeaseRow '10.0.2.5' 'pc-x.demo.local' '00-10-01-aa-bb-cc'
        $other.MacKey | Should -BeLike '*1001*'
        Test-FilterKept $other '10.0.1' | Should -BeFalse
    }

    It 'Anything else as it was typed, in lower case, without the spaces around it' {
        ConvertTo-DhcpFilterText '  ORD-01 ' | Should -BeExactly 'ord-01'
        ConvertTo-DhcpFilterText 'PC-10-20' | Should -BeExactly 'pc-10-20' -Because 'a name may look like a MAC with dashes'
        ConvertTo-DhcpFilterText '' | Should -BeExactly ''
        ConvertTo-DhcpFilterText '   ' | Should -BeExactly ''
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

    It 'Keeps the buttons when only the search and the scope chosen change, and hides those the search doesn''t find' {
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
        $block = $script:Root.FindName('dhcp_rail').Children[0]
        $page.Query = 'wi-fi'
        Update-DhcpRail
        $second = @(Get-RailButton)
        [object]::ReferenceEquals($second[0], $first[0]) | Should -BeTrue
        [object]::ReferenceEquals($second[1], $first[1]) | Should -BeTrue
        @($second | ForEach-Object Visibility) | Should -Be 'Collapsed', 'Visible'
        $block.Visibility | Should -Be 'Visible'
        # Nothing found: the server's header goes too.
        $page.Query = 'zzz'
        Update-DhcpRail
        $block.Visibility | Should -Be 'Collapsed'
        $page.Query = ''
        $page.Selected = Get-DhcpScopeKey $b
        Update-DhcpRail
        $third = @(Get-RailButton)
        [object]::ReferenceEquals($third[1], $first[1]) | Should -BeTrue
        [object]::ReferenceEquals($script:Root.FindName('dhcp_rail').Children[0], $block) | Should -BeTrue
        $block.Visibility | Should -Be 'Visible'
        @($third | ForEach-Object Visibility) | Should -Be 'Visible', 'Visible'
        $page.RailState[(Get-DhcpScopeKey $b)] | Should -Match '^True\|' -Because 'the scope chosen is the one marked'
        $page.RailState[(Get-DhcpScopeKey $a)] | Should -Match '^False\|'
    }

    It 'A block built again during a search hides what the search doesn''t find' {
        $page = $script:DhcpPage
        $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' }, [pscustomobject]@{ Name = 'dhcp-03.demo.local' })
        $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') @((New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'), (New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'))), (New-TestGroup @('dhcp-03.demo.local') @() 'accès refusé'))
        $page.Query = 'wi-fi'
        Update-DhcpRail
        @(Get-RailButton | ForEach-Object Visibility) | Should -Be 'Collapsed', 'Visible'
        @($script:Root.FindName('dhcp_rail').Children | ForEach-Object Visibility) | Should -Be 'Visible', 'Collapsed'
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

    It 'A search that hides a scope changes nothing else of its button, and what changed meanwhile is there when it shows again' {
        $page = $script:DhcpPage
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 40
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités' '' 30
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') @($a, $b)))
        $page.Selected = Get-DhcpScopeKey $b
        Update-DhcpRail
        $button = @(Get-RailButton)[0]
        # A mark in the button: what draws it again would write over it.
        $button.FindName('scope_count').Text = 'marque'
        foreach ($query in 'wi-fi', '') {
            $page.Query = $query
            Update-DhcpRail
            $button.Visibility | Should -Be $(if ($query) { 'Collapsed' } else { 'Visible' })
            $button.FindName('scope_count').Text | Should -Be 'marque'
        }
        # Hidden, it's chosen and fuller.
        $page.Query = 'wi-fi'
        Update-DhcpRail
        $fuller = $a.PSObject.Copy()
        $fuller.Percent = 95
        $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($fuller, $b)))
        $page.Selected = Get-DhcpScopeKey $a
        Update-DhcpRail
        $button.Visibility | Should -Be 'Collapsed'
        $page.Query = ''
        Update-DhcpRail
        [object]::ReferenceEquals(@(Get-RailButton)[0], $button) | Should -BeTrue
        $button.Visibility | Should -Be 'Visible'
        $button.FindName('scope_count').Text | Should -Be '95 %'
        $button.FindName('scope_fill').Width.Value | Should -Be 95
        [System.Windows.Automation.AutomationProperties]::GetName($button) | Should -BeExactly 'Postes, 10.0.1.0/24, remplie à 95 %, choisie'
    }

    It 'A click changes the button that was chosen and the one that is, and no other' {
        $page = $script:DhcpPage
        $scopes = @(foreach ($i in 1..4) { New-TestScopeRow 'dhcp-01.demo.local' "10.0.$i.0" "Étendue $i" '' 40 })
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') $scopes))
        $keys = @($scopes | ForEach-Object { Get-DhcpScopeKey $_ })
        $page.Selected = $keys[0]
        Update-DhcpView
        $speech = { @(Get-RailButton | ForEach-Object { [System.Windows.Automation.AutomationProperties]::GetName($_) -match 'choisie$' }) }
        Mock Update-DhcpWork {}
        Mock Get-DhcpRailView { throw 'the whole rail was worked out for a click' }
        Select-DhcpScope $keys[2]
        & $speech | Should -Be $false, $false, $true, $false
        Select-DhcpScope $keys[2]
        & $speech | Should -Be $false, $false, $true, $false
        Select-DhcpScope $keys[1]
        & $speech | Should -Be $false, $true, $false, $false
        @($page.RailDrawn.View[0].Scopes | ForEach-Object Selected) | Should -Be $false, $true, $false, $false
    }

    It 'A click says what else changed since the rail was drawn: <What>' -ForEach @(
        @{ What = 'the groups'; Change = { $fuller = $scopes[3].PSObject.Copy(); $fuller.Percent = 95; $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($scopes[0..2] + $fuller))) }; Counts = '40 %', '40 %', '40 %', '95 %'; Shown = 4 }
        @{ What = 'the servers added'; Change = { $page.Added = @() }; Counts = @(); Shown = 0 }
        @{ What = 'the search'; Change = { $page.Query = 'étendue 2' }; Counts = '40 %', '40 %', '40 %', '40 %'; Shown = 1 }
        @{ What = 'a fold'; Change = { $script:Appearance.FoldedDhcpServers = @('dhcp-01.demo.local') }; Counts = '40 %', '40 %', '40 %', '40 %'; Shown = 0 }
    ) {
        $page = $script:DhcpPage
        $scopes = @(foreach ($i in 1..4) { New-TestScopeRow 'dhcp-01.demo.local' "10.0.$i.0" "Étendue $i" '' 40 })
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') $scopes))
        $page.Selected = Get-DhcpScopeKey $scopes[0]
        Update-DhcpView
        Mock Update-DhcpWork {}
        . $Change
        Select-DhcpScope (Get-DhcpScopeKey $scopes[1])
        @(Get-RailButton | ForEach-Object { $_.FindName('scope_count').Text }) | Should -Be $Counts
        @(Get-RailButton | Where-Object Visibility -EQ 'Visible').Count | Should -Be $Shown
    }

    It 'A click on a scope''s button chooses it, and one on a server''s header folds it and chooses nothing' {
        Mock Update-DhcpWork {}
        $page = $script:DhcpPage
        $scopes = @(foreach ($i in 1..3) { New-TestScopeRow 'dhcp-01.demo.local' "10.0.$i.0" "Étendue $i" })
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') $scopes))
        $page.Selected = Get-DhcpScopeKey $scopes[0]
        Update-DhcpView
        $click = { param($element) $element.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)) }
        & $click @(Get-RailButton)[2]
        $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.3.0'
        # As a screen reader or voice control presses it.
        $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement(@(Get-RailButton)[1])
        $peer.GetPattern([System.Windows.Automation.Peers.PatternInterface]::Invoke).Invoke()
        [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
        $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.2.0'
        & $click $script:Root.FindName('dhcp_rail').Children[0].Children[0].FindName('server_fold')
        $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.2.0'
        @(Get-RailButton | Where-Object Visibility -EQ 'Visible').Count | Should -Be 0 -Because 'the server is folded'
    }

    It 'A server that comes in is put at its place, and one that goes is taken out: the others never leave the rail' {
        $panel = $script:Root.FindName('dhcp_rail')
        $group = @{}
        foreach ($i in 1..5) { $group[$i] = New-TestGroup @("dhcp-0$i.demo.local") @((New-TestScopeRow "dhcp-0$i.demo.local" "10.0.$i.0" "Étendue $i")) }
        $labels = { @($panel.Children | ForEach-Object { $_.Children[0].FindName('server_label').Text }) }
        Set-TestSite @($group[2], $group[4])
        Update-DhcpRail
        # A block taken off the panel loses what it inherits from it, which is said even when it's put back at once.
        $script:Left = 0
        $panel.DataContext = 'the rail''s'
        try {
            $kept = @($panel.Children)
            foreach ($block in $kept) { $block.Add_DataContextChanged({ $script:Left++ }) }
            foreach ($step in @(2, 4, 5), @(1, 2, 4, 5), @(1, 2, 3, 4, 5), @(2, 3, 4), @(2, 4)) {
                Set-TestSite @($step | ForEach-Object { $group[$_] })
                Update-DhcpRail
                & $labels | Should -Be @($step | ForEach-Object { "DHCP-0$_" })
                @(Get-RailButton | ForEach-Object CommandParameter) | Should -Be @($step | ForEach-Object { "dhcp-0$_.demo.local|10.0.$_.0" })
            }
            @(0, 1 | Where-Object { [object]::ReferenceEquals($panel.Children[$_], $kept[$_]) }).Count | Should -Be 2
            $script:Left | Should -Be 0
            # In another order, each is still there once.
            Set-TestSite @($group[4], $group[2])
            Update-DhcpRail
            & $labels | Should -Be 'DHCP-04', 'DHCP-02'
        }
        finally { $panel.ClearValue([System.Windows.FrameworkElement]::DataContextProperty) }
    }
}

Describe 'The rail brought up to date is the one a build from nothing gives' {
    BeforeAll {
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage ([System.Windows.Controls.ContentControl]::new()) }
        $script:Root = $script:DhcpPage.Root
        $script:Panel = $script:Root.FindName('dhcp_rail')

        function Get-TestRailText {
            # All the rail shows and says, a line for each server and each scope.
            $auto = [System.Windows.Automation.AutomationProperties]
            foreach ($block in $script:Panel.Children) {
                $header = $block.Children[0]
                $fold = $header.FindName('server_fold')
                "[$($header.FindName('server_label').Text)] $($header.FindName('server_sub').Text) $($block.Visibility) $($fold.IsChecked) $($header.FindName('server_chevron').RenderTransform.Angle) $($auto::GetHelpText($fold))"
                foreach ($child in $block.Children) {
                    if ($child -is [System.Windows.Controls.TextBlock]) { "  $($child.Text)"; continue }
                    if ($child -isnot [System.Windows.Controls.Button]) { continue }
                    $local = foreach ($property in [System.Windows.Controls.Control]::BackgroundProperty, [System.Windows.Controls.Control]::ForegroundProperty) { $child.ReadLocalValue($property) -ne [System.Windows.DependencyProperty]::UnsetValue }
                    "  $($child.CommandParameter) $($child.Visibility) $($auto::GetAutomationId($child)) $($auto::GetName($child)) $($child.FindName('scope_count').Text) $($child.FindName('scope_fill').Width) $($child.FindName('scope_track').Visibility) $local"
                }
            }
        }

        function Get-TestNewRailText {
            # The same of a rail built from nothing for what the page has now. The one there is put back as it was.
            $page = $script:DhcpPage
            $names = 'RailKey', 'RailBlocks', 'RailOrder', 'RailItems', 'RailState', 'RailDrawn', 'RailSpare'
            $was = @{}
            foreach ($name in $names) { $was[$name] = $page[$name] }
            $blocks = @($script:Panel.Children)
            $script:Panel.Children.Clear()
            $page.RailKey = ''
            Update-DhcpRail
            Get-TestRailText
            $script:Panel.Children.Clear()
            foreach ($block in $blocks) { $null = $script:Panel.Children.Add($block) }
            foreach ($name in $names) { $page[$name] = $was[$name] }
        }

        function Send-TestServer([int]$Number, [string[]]$Scopes, [string]$Problem = '') {
            # A server's answer: its scopes as « id name percent », none in use when it has no percent.
            $name = "dhcp-0$Number.demo.local"
            $read = New-DhcpServerRead $name $Problem
            $read.Scopes = @(foreach ($each in $Scopes) {
                    $id, $label, $percent = $each -split ' '
                    New-TestScopeRow $name $id $label '' ([int]$percent) ([bool]$percent)
                })
            Complete-DhcpRead @{ Key = "server|$name"; Kind = 'Server'; Target = $name; Why = 'Server'; Epoch = $script:DhcpPage.Epoch } $read '' $false
        }

        function Switch-TestFold([int]$Number) {
            # A server that isn't in the rail has no header to click.
            if ($script:DhcpPage.RailBlocks.ContainsKey("dhcp-0$Number.demo.local")) { Switch-DhcpFold "dhcp-0$Number.demo.local" }
        }

        function Find-TestText([string]$Text) { $script:Root.FindName('dhcp_query').Text = $Text; Start-DhcpSearch }

        # What can happen to the rail, by a letter each.
        $script:RailSteps = [ordered]@{
            a = { Send-TestServer 1 '10.1.1.0 Postes 40', '10.1.4.0 Wi-Fi 95', '10.1.9.0 Salles' }
            b = { Send-TestServer 2 '10.2.1.0 Postes 10', '10.2.4.0 Invités 20' }
            c = { Send-TestServer 3 @() 'accès refusé' }
            d = { Send-TestServer 1 '10.1.1.0 Postes 91', '10.1.4.0 Wi-Fi 95', '10.1.9.0 Salles 5' }
            e = { Send-TestServer 2 '10.2.1.0 Bureaux 10', '10.2.3.0 Postes 0', '10.2.4.0 Invités 20' }
            f = { Switch-TestFold 1 }
            g = { Switch-TestFold 2 }
            h = { Find-TestText 'postes' }
            i = { Find-TestText '10.1' }
            j = { Find-TestText '10.2.4.7' }
            k = { Find-TestText 'dhcp-02' }
            l = { Find-TestText 'zzz' }
            m = { Find-TestText '' }
            n = { Select-DhcpScope 'dhcp-01.demo.local|10.1.4.0' }
            o = { Select-DhcpScope 'dhcp-02.demo.local|10.2.4.0' }
            p = { $script:DhcpPage.Saved = @('dhcp-02.demo.local'); Update-DhcpGroup; Update-DhcpView }
            q = { $script:DhcpPage.Saved = @($script:DhcpPage.Servers.Name); Update-DhcpGroup; Update-DhcpView }
            r = { Update-DhcpView }
        }
    }
    BeforeEach {
        Reset-DhcpPage
        Mock Update-DhcpWork {}
        Mock Invoke-DhcpQueue {}
        Mock Save-Appearance {}
        $page = $script:DhcpPage
        $page.Servers = @(foreach ($n in 1..3) { [pscustomobject]@{ Name = "dhcp-0$n.demo.local"; Address = "10.0.0.2$n" } })
        $page.Saved = @($page.Servers.Name)
        $page.Started = $true
        Update-DhcpGroup
        Update-DhcpView
    }
    AfterEach { Reset-DhcpPage }

    It 'In the order <Order>' -ForEach @(
        foreach ($order in 'abcfghmnomfr', 'hbanfocidmgk', 'bakgnlodmjea', 'nafjboemfcdr', 'abnpoqhfpqme', 'cjabdlnkmgfo', 'abfhfnmigdjm', 'ahnbiofekgmc') { @{ Order = $order } }
    ) {
        foreach ($step in $Order.ToCharArray()) {
            . $script:RailSteps["$step"]
            $shown = @(Get-TestRailText)
            $shown | Should -BeExactly @(Get-TestNewRailText) -Because "that's the rail after step $step"
        }
        @($shown).Count | Should -BeGreaterThan 3
        $script:Panel.Children.Count | Should -Be $script:DhcpPage.RailBlocks.Count
    }

    It 'In orders drawn by lot, always the same ones' {
        $random = [Random]::new(20)
        $letters = @($script:RailSteps.Keys)
        $done = ''
        foreach ($step in 1..150) {
            $letter = $letters[$random.Next($letters.Count)]
            $done += $letter
            . $script:RailSteps[$letter]
            $same = (@(Get-TestRailText) -join "`n") -ceq (@(Get-TestNewRailText) -join "`n")
            if (-not $same) { @(Get-TestRailText) | Should -BeExactly @(Get-TestNewRailText) -Because "that's the rail after $done" }
        }
        $done.Length | Should -Be 150
    }

    Context 'After Tout actualiser' {
        BeforeEach {
            # AD's list is read when the test says so (Send-TestList), and nothing else is.
            Mock Start-BackgroundRead {}
            . $script:RailSteps.a
            . $script:RailSteps.b
            . $script:RailSteps.n
            $script:Before = @($script:Panel.Children)
            $script:Look = @($script:DhcpPage.Servers)
            $script:Text = @(Get-TestRailText)
            function Send-TestList([object[]]$Servers = $script:Look, [string]$Problem = '') {
                $list = [pscustomobject]@{ Servers = $Servers; Problem = $Problem; NoFqdn = @(); ReadAt = [datetime]::Now }
                Complete-DhcpListRead @{ Epoch = $script:DhcpPage.Epoch } $list '' $false
            }
            function Test-TestBlock([int]$Index, [int]$Was) { [object]::ReferenceEquals($script:Panel.Children[$Index], $script:Before[$Was]) }
        }

        It 'A server that gives the same scopes again has its block back, with what changed in it, and one that doesn''t has a new one' {
            Invoke-DhcpRefresh
            $script:Panel.Children.Count | Should -Be 0
            Send-TestList
            . $script:RailSteps.d
            Test-TestBlock 0 0 | Should -BeTrue
            $script:DhcpPage.RailItems['dhcp-01.demo.local|10.1.1.0'].FindName('scope_count').Text | Should -Be '91 %'
            @(Get-TestRailText) | Should -BeExactly @(Get-TestNewRailText)
            . $script:RailSteps.h
            . $script:RailSteps.e
            Test-TestBlock 1 1 | Should -BeFalse -Because 'one scope more, and another name'
            @(Get-TestRailText) | Should -BeExactly @(Get-TestNewRailText)
            $script:DhcpPage.RailSpare | Should -Not -BeNullOrEmpty -Because 'a server is still read'
            . $script:RailSteps.c
            $script:DhcpPage.RailSpare | Should -BeNullOrEmpty
            . $script:RailSteps.m
            @(Get-TestRailText) | Should -BeExactly @(Get-TestNewRailText)
        }

        It 'With nothing changed, the rail is the one it was' {
            Invoke-DhcpRefresh
            Send-TestList
            . $script:RailSteps.b
            . $script:RailSteps.a
            Test-TestBlock 0 0 | Should -BeTrue
            Test-TestBlock 1 1 | Should -BeTrue
            @(Get-TestRailText) | Should -BeExactly $script:Text
            . $script:RailSteps.o
            @(Get-TestRailText) | Should -BeExactly @(Get-TestNewRailText)
        }

        It 'Pressed again before every server is back, those that were and those that weren''t have their blocks back' {
            Invoke-DhcpRefresh
            Send-TestList
            . $script:RailSteps.b
            Invoke-DhcpRefresh
            $script:Panel.Children.Count | Should -Be 0
            Send-TestList
            . $script:RailSteps.a
            . $script:RailSteps.b
            Test-TestBlock 0 0 | Should -BeTrue
            Test-TestBlock 1 1 | Should -BeTrue
            @(Get-TestRailText) | Should -BeExactly $script:Text
        }

        It 'No block comes back once <What> changed' -ForEach @(
            @{ What = 'the theme'; Change = { $script:Root.Resources['R.Accent'] = [System.Windows.Media.SolidColorBrush]::new('Red') } }
            @{ What = 'the density'; Change = { $script:Root.Resources['R.ItemPadding'] = [System.Windows.Thickness]::new(3) } }
            @{ What = 'the font'; Change = { $script:Root.Resources['R.FontFamily'] = [System.Windows.Media.FontFamily]::new('Verdana') } }
            @{ What = 'the language'; Change = { Mock Get-TextCulture { [System.Globalization.CultureInfo]::GetCultureInfo('de-DE') } } }
            @{ What = 'the structure, emptied by another,'; Change = { $script:DhcpPage.RailKey = '' } }
        ) {
            try {
                Invoke-DhcpRefresh
                Send-TestList
                . $Change
                . $script:RailSteps.a
                Test-TestBlock 0 0 | Should -BeFalse
                $script:DhcpPage.RailSpare | Should -BeNullOrEmpty
                @(Get-TestRailText) | Should -BeExactly @(Get-TestNewRailText)
            }
            finally { foreach ($name in 'R.Accent', 'R.ItemPadding', 'R.FontFamily') { $script:Root.Resources.Remove($name) } }
        }

        It 'Nothing is held when no server can come back: <What>' -ForEach @(
            @{ What = 'the list can''t be read'; Answer = { Send-TestList @() 'délai dépassé' } }
            @{ What = 'the list ran out of time'; Answer = { Complete-DhcpListRead @{ Epoch = $script:DhcpPage.Epoch } $null '' $true } }
            @{ What = 'the list is empty'; Answer = { Send-TestList @() } }
            @{ What = 'every server fails'; Answer = { Send-TestList; foreach ($n in 1..3) { Send-TestServer $n @() 'le serveur ne répond pas' } } }
        ) {
            Invoke-DhcpRefresh
            $script:DhcpPage.RailSpare.Blocks.Count | Should -Be 2
            . $Answer
            $script:DhcpPage.RailSpare | Should -BeNullOrEmpty
        }

        It 'Nothing is held when the list''s read can''t start, nor when DHCP can''t be read here' {
            Mock Start-BackgroundRead { throw 'pas de pool' }
            Invoke-DhcpRefresh
            $script:DhcpPage.ListProblem | Should -Not -BeNullOrEmpty
            $script:DhcpPage.RailSpare | Should -BeNullOrEmpty
            Mock Get-DhcpModuleProblem { 'pas de module' }
            Invoke-DhcpRefresh
            $script:DhcpPage.RailSpare | Should -BeNullOrEmpty
        }

        It 'A server that fails gives up its block at once, while the others are still read' {
            Invoke-DhcpRefresh
            Send-TestList
            Send-TestServer 1 @() 'le serveur ne répond pas'
            @($script:DhcpPage.RailSpare.Blocks.Keys) | Should -Be 'dhcp-02.demo.local'
            @(Get-TestRailText) | Should -BeExactly @(Get-TestNewRailText)
        }
    }

    It 'A server that comes in leaves the others'' scopes alone: none is worked out or updated again' {
        . $script:RailSteps.a
        Mock Update-DhcpScopeItem {}
        . $script:RailSteps.b
        Should -Invoke Update-DhcpScopeItem -ParameterFilter { $Scope.Key -like 'dhcp-01*' } -Times 0 -Exactly
        Should -Invoke Update-DhcpScopeItem -ParameterFilter { $Scope.Key -like 'dhcp-02*' } -Times 1
    }
}

Describe 'A scope found by its key' {
    BeforeAll {
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage ([System.Windows.Controls.ContentControl]::new()) }
        $script:Root = $script:DhcpPage.Root
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'The first of two rows with one key is the one found, and only those of the servers added are' {
        $page = $script:DhcpPage
        $first = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $second = New-TestScopeRow 'dhcp-02.demo.local' '10.0.1.0' 'Postes, vue de l''autre' 'dhcp-01.demo.local'
        $other = New-TestScopeRow 'dhcp-03.demo.local' '10.0.3.0' 'Salles'
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @($first, $second)), (New-TestGroup @('dhcp-03.demo.local') @($other)))
        $page.Selected = Get-DhcpScopeKey $second
        [object]::ReferenceEquals((Get-DhcpSelectedScope), $first) | Should -BeTrue
        $page.Selected = Get-DhcpScopeKey $other
        (Get-DhcpSelectedScope).Name | Should -Be 'Salles'
        $page.Added = @('dhcp-02.demo.local')
        Get-DhcpSelectedScope | Should -BeNullOrEmpty -Because 'its server was removed'
        $page.Selected = $null
        Get-DhcpSelectedScope | Should -BeNullOrEmpty
    }

    It 'Is the row of the groups as they are now, never of those before' {
        $page = $script:DhcpPage
        $row = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') @($row)))
        $page.Selected = Get-DhcpScopeKey $row
        (Get-DhcpSelectedScope).Percent | Should -Be 25
        @((Get-DhcpHolding '10.0.1.7').Scopes).Count | Should -Be 1
        $again = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 80
        $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($again)))
        (Get-DhcpSelectedScope).Percent | Should -Be 80
        [object]::ReferenceEquals((Get-DhcpHolding '10.0.1.7').Scopes[0], $again) | Should -BeTrue
        $page.Groups = @()
        Get-DhcpSelectedScope | Should -BeNullOrEmpty
        @((Get-DhcpHolding '10.0.1.7').Scopes).Count | Should -Be 0
    }

    It 'The keys of a group''s scopes are worked out once, and again when it has other scopes' {
        $a = New-TestScopeRow 'dhcp-02.demo.local' '10.0.1.0' 'Postes' 'DHCP-01.demo.local'
        $b = New-TestScopeRow 'dhcp-02.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $group = New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @($a, $b)
        $same = New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @($b)
        (Get-DhcpGroupKey $group) | Should -BeExactly @((Get-DhcpScopeKey $a), (Get-DhcpScopeKey $b))
        (Get-DhcpGroupKey $same) | Should -BeExactly (Get-DhcpScopeKey $b) -Because 'another group has its own, even with the same servers'
        Mock Get-DhcpScopeKey { throw 'worked out again' }
        (Get-DhcpGroupKey $group) | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0', 'dhcp-02.demo.local|10.0.4.0'
        Mock Get-DhcpScopeKey { 'autre' }
        $group.Scopes = @($a)
        (Get-DhcpGroupKey $group) | Should -BeExactly 'autre'
        $group.Scopes = @()
        (Get-DhcpGroupKey $group).Count | Should -Be 0
    }

    It 'What Tout actualiser reads again is asked in the rail''s order, the scope shown first' {
        Mock Start-DhcpItemRead {}
        $page = $script:DhcpPage
        $scopes = @(foreach ($i in 1..12) { New-TestScopeRow 'dhcp-01.demo.local' "10.0.$i.0" "Étendue $i" })
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') $scopes))
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.demo.local')
        # The server has a read under way: all of these wait.
        $null = Add-DhcpQueueItem $page.Queue @{ Key = 'server|dhcp-01.demo.local'; Kind = 'Server'; Target = 'dhcp-01.demo.local'; Why = 'Server'; Epoch = $page.Epoch }
        $null = Get-DhcpQueueStart $page.Queue
        foreach ($scope in @($scopes[11..0])) { $page.Plan[(Get-DhcpScopeKey $scope)] = $true }
        $page.Plan['dhcp-09.demo.local|10.9.0.0'] = $true
        $page.Selected = Get-DhcpScopeKey $scopes[6]
        # One already read isn't read again.
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.3.0')
        Update-DhcpWork
        @($page.Queue.Servers['dhcp-01.demo.local'].Pending | ForEach-Object ScopeId) | Should -Be @(7, 1, 2, 4, 5, 6, 8, 9, 10, 11, 12 | ForEach-Object { "10.0.$_.0" })
        @($page.Plan.Keys) | Should -Be 'dhcp-09.demo.local|10.9.0.0' -Because 'its server isn''t read yet'
    }

    It 'An address searched is looked for in the scopes once, for the scope shown, the rail and the card, and again when a server comes in' {
        Mock Update-DhcpWork {}
        $page = $script:DhcpPage
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $c = New-TestScopeRow 'dhcp-03.demo.local' '10.0.4.0' 'Wi-Fi du 3'
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') @($a, $b)))
        $script:Looked = 0
        $script:RealHolding = (Get-Item function:Get-DhcpHoldingScope).ScriptBlock
        Mock Get-DhcpHoldingScope { $script:Looked++; & $script:RealHolding $Scopes $Address }
        $page.Root.FindName('dhcp_query').Text = '10.0.4.9'
        Start-DhcpSearch
        $script:Looked | Should -Be 1
        $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.4.0'
        $page.RailItems['dhcp-01.demo.local|10.0.1.0'].Visibility | Should -Be 'Collapsed'
        $page.RailItems['dhcp-01.demo.local|10.0.4.0'].Visibility | Should -Be 'Visible'
        @((Get-DhcpAnswer).Others).Count | Should -Be 0
        Set-TestSite @((New-TestGroup @('dhcp-01.demo.local') @($a, $b)), (New-TestGroup @('dhcp-03.demo.local') @($c)))
        Update-DhcpView
        $script:Looked | Should -Be 2
        $page.RailItems['dhcp-03.demo.local|10.0.4.0'].Visibility | Should -Be 'Visible'
        @((Get-DhcpAnswer).Others) | Should -Be 'Wi-Fi du 3, sur DHCP-03'
        # Held by none: that's an answer too, not looked for again at each redraw.
        $page.Root.FindName('dhcp_query').Text = '192.168.1.1'
        Start-DhcpSearch
        Update-DhcpView
        $script:Looked | Should -Be 3
        @($page.RailItems.Values | Where-Object Visibility -EQ 'Visible').Count | Should -Be 0
    }
}

Describe 'Baux and Réservations keep their own filtering up to date, and what a search reads' {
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

    It 'Actualiser looks for the DhcpServer module again at once' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpModuleCheckedAt = [datetime]::Now
        Invoke-DhcpRefresh
        $script:DhcpModuleCheckedAt | Should -Be ([datetime]::MinValue)
        Wait-DhcpPage
    }

    It 'An address reads the scope that holds it, that one only; any other text reads nothing' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_query').Text = '10.0.12.5'
        Start-DhcpSearch
        Wait-DhcpPage
        # As the page finds a read: under either partner, whichever answered first (Get-DhcpScopeRead).
        $read = { @($script:DhcpPage.Groups | ForEach-Object { $_.Scopes } | Where-Object { Get-DhcpScopeRead $_ } | ForEach-Object ScopeId | Sort-Object) }
        & $read | Should -Be '10.0.1.0', '10.0.12.0' -Because 'the first scope, chosen as the tab opened, then the address''s'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Téléphonie IP'
        $script:Root.FindName('dhcp_count').Text | Should -Match ' · Téléphonie IP · lu (à l''instant|il y a \d+ min) sur '
        foreach ($text in 'ord-01', 'wi-fi', 'dhcp-nord', '8') {
            $script:Root.FindName('dhcp_query').Text = $text
            Start-DhcpSearch
            $script:DhcpPage.Query | Should -Be $text
            @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0 -Because "'$text' is looked for in what was read of the servers"
            $script:Root.FindName('dhcp_title').Text | Should -Be 'Téléphonie IP' -Because 'the scope shown stays'
        }
        & $read | Should -Be '10.0.1.0', '10.0.12.0'
    }

}

Describe 'The grid''s rows: replaced when they change, and only then' {
    BeforeAll {
        $script:RowHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:RowHost }
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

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

    It 'The read of the scope shown replaces them at once; another scope''s read and a search leave them alone' {
        $page = $script:DhcpPage
        $scopes = @(1..2 | ForEach-Object { New-TestScopeRow 'dhcp-01.demo.local' "10.0.$($_).0" "Etendue-$_" })
        $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' })
        $page.Groups = @((New-TestGroup @('dhcp-01.demo.local') $scopes))
        $page.Shown = $false
        $page.Selected = Get-DhcpScopeKey $scopes[0]
        $script:RowSets = 0
        Mock Set-DhcpRow { $script:RowSets++; Set-PageRow (Get-DhcpPageActive) $Rows }
        foreach ($scope in $scopes) {
            $id = "$($scope.ScopeId)"
            Set-DhcpScopeCache (New-TestScopeRead $scope.Server $id @((New-TestLeaseRow ($id -replace '\.0$', '.11') "ord-$id" '00-15-5d-0a-12-01')))
            $page.ReadVersion++
            Update-DhcpGrid
            $script:RowSets | Should -Be 1 -Because 'only the first scope is shown'
        }
        $page.Root.FindName('dhcp_query').Text = 'Etendue-2'
        Start-DhcpSearch
        $script:RowSets | Should -Be 1
        @($page.Leases.Rows | ForEach-Object IPAddress) | Should -Be '10.0.1.11'
        Select-DhcpScope (Get-DhcpScopeKey $scopes[1])
        $script:RowSets | Should -Be 2
        @($page.Leases.Rows | ForEach-Object IPAddress) | Should -Be '10.0.2.11'
    }
}

Describe 'The page drawn again as the scopes Actualiser reads come in: at most four times a second' {
    BeforeAll {
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage ([System.Windows.Controls.ContentControl]::new()) }
        function Start-TestScopeRead([int]$Count) {
            # $Count scopes of one server in line, the first being read, the page's state set by hand; their items.
            $page = $script:DhcpPage
            $page.Added = @('dhcp-01.demo.local')
            $page.Servers = @([pscustomobject]@{ Name = 'dhcp-01.demo.local' })
            $script:Views = 0
            foreach ($i in 1..$Count) {
                $item = @{ Key = "scope|dhcp-01.demo.local|10.0.$i.0"; Kind = 'Scope'; Target = 'dhcp-01.demo.local'; Why = 'Plan'; Epoch = $page.Epoch; Server = 'dhcp-01.demo.local'; ScopeId = "10.0.$i.0"; ScopeName = "Etendue-$i"; Partner = '' }
                $null = Add-DhcpQueueItem $page.Queue $item
                $item
            }
            $null = Get-DhcpQueueStart $page.Queue
        }
        function Complete-TestScopeRead($Item) { Complete-DhcpRead $Item (New-TestScopeRead 'dhcp-01.demo.local' $Item.ScopeId) $null $false }
        function Set-TestJustDrawn {
            # As if the page was drawn just now, however slow this machine is: 10 seconds ahead.
            $script:DhcpPage.ViewAt = [System.Diagnostics.Stopwatch]::GetTimestamp() + 10 * [System.Diagnostics.Stopwatch]::Frequency
        }
    }
    BeforeEach {
        Reset-DhcpPage
        $script:Works = 0
        Mock Start-DhcpItemRead {}
        Mock Update-DhcpWork { $script:Works++ }
        Mock Update-DhcpGroup {}
        # What Update-DhcpView does of the pace, without drawing.
        Mock Update-DhcpView { $script:Views++; $script:DhcpPage.ViewTimer.Stop(); $script:DhcpPage.ViewAt = [System.Diagnostics.Stopwatch]::GetTimestamp() }
    }
    AfterEach { Reset-DhcpPage }

    It 'Starts the server''s next read, and works out what''s to read again for a server''s read only' {
        $items = @(Start-TestScopeRead 3)
        Complete-TestScopeRead $items[0]
        $script:Works | Should -Be 0 -Because 'a scope''s read gives nothing more to read'
        $script:DhcpPage.Queue.Servers['dhcp-01.demo.local'].Running.Key | Should -Be $items[1].Key
        Should -Invoke Start-DhcpItemRead -Times 1 -Exactly
        Complete-DhcpRead @{ Key = 'server|dhcp-02.demo.local'; Kind = 'Server'; Target = 'dhcp-02.demo.local'; Why = 'Server'; Epoch = $script:DhcpPage.Epoch } (New-DhcpServerRead 'dhcp-02.demo.local' '') $null $false
        $script:Works | Should -Be 1 -Because 'its scopes may be ones to read'
    }

    It 'Draws the first arrival at once, leaves those that follow to the timer, and draws the last at once' {
        $items = @(Start-TestScopeRead 4)
        Complete-TestScopeRead $items[0]
        $script:Views | Should -Be 1
        Set-TestJustDrawn
        Complete-TestScopeRead $items[1]
        Complete-TestScopeRead $items[2]
        $script:Views | Should -Be 1 -Because 'it was drawn a moment ago and a scope is still to come'
        $script:DhcpPage.ViewTimer.IsEnabled | Should -BeTrue
        Complete-TestScopeRead $items[3]
        $script:Views | Should -Be 2 -Because 'nothing more is to come'
        $script:DhcpPage.ViewTimer.IsEnabled | Should -BeFalse
    }

    It 'Draws again a quarter of a second after the last time, and with the timer' {
        $items = @(Start-TestScopeRead 4)
        $script:DhcpPage.ViewAt = [System.Diagnostics.Stopwatch]::GetTimestamp() - [long]([System.Diagnostics.Stopwatch]::Frequency * 0.25)
        Complete-TestScopeRead $items[0]
        $script:Views | Should -Be 1
        Set-TestJustDrawn
        Complete-TestScopeRead $items[1]
        $script:DhcpPage.ViewTimer.IsEnabled | Should -BeTrue
        Update-DhcpViewLate
        $script:Views | Should -Be 2
        $script:DhcpPage.ViewTimer.IsEnabled | Should -BeFalse
    }

    It 'Draws the scope shown at once, whatever else is being read' {
        $items = @(Start-TestScopeRead 4)
        $script:DhcpPage.Selected = 'dhcp-01.demo.local|10.0.2.0'
        Set-TestJustDrawn
        Complete-TestScopeRead $items[0]
        $script:Views | Should -Be 0 -Because 'another scope, which Actualiser reads again'
        Complete-TestScopeRead $items[1]
        $script:Views | Should -Be 1
    }
}

Describe 'What the grid needs of a row' {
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
                Mode = 'Leases'; Scope = $null; Read = $null; Filtered = $false; Added = $true; Reading = $false; Failed = $false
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

    It 'Says a scope is being read, could not be read, is off, or holds nothing' {
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $script:Scope }) | Should -BeExactly 'Lecture de l''étendue…'
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $script:Scope; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'accès refusé') }) | Should -BeExactly 'Étendue illisible : accès refusé'
        $off = New-TestScopeRow 'dhcp-01.demo.local' '10.0.9.0' 'Vieux' '' 0 $false
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $off; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.9.0') }) | Should -BeExactly 'Étendue inactive : elle ne donne pas d''adresses.'
        Get-DhcpEmptyText (New-EmptyState @{ Scope = $script:Scope; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') }) | Should -BeExactly 'Aucun bail dans cette étendue.'
        Get-DhcpEmptyText (New-EmptyState @{ Mode = 'Reservations'; Scope = $script:Scope; Read = (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') }) | Should -BeExactly 'Aucune réservation dans cette étendue.'
    }
}

Describe 'What the answer says of one address' {
    BeforeAll {
        $script:AnswerScope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'

        function New-TestReservationRow([string]$Address, [string]$Name = 'IMPRIMANTE', [string]$ClientId = '00-17-C8-3A-5E-14', [bool]$InUse = $false) {
            ConvertTo-DhcpReservationRow ([pscustomobject]@{
                    IPAddress = [System.Net.IPAddress]::Parse($Address); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = $ClientId; Name = $Name; Description = $null
                }) 'dhcp-01.demo.local' 'Postes' $InUse
        }
        function New-TestFind([string]$Address, $Lease = $null, $Reservation = $null, [string]$Problem = '', [string]$Server = 'dhcp-01.demo.local') {
            [pscustomobject]@{ Key = "find|dhcp-01.demo.local|10.0.1.0|$Address"; Server = $Server; Lease = $Lease; Reservation = $Reservation; Problem = $Problem; ReadAt = $script:Now }
        }
        function Get-TestAnswer {
            # As the card says it: the state, then its words, with the server by the name it's shown by.
            param([string]$Address, $Read = $null, $Find = $null, $Scope = $script:AnswerScope, [string[]]$Others = @(), [datetime]$Now = $script:Now, [object[]]$Exclusions = @())
            $answer = Get-DhcpAnswerState $Address $Scope $Read $Find -Exclusions $Exclusions
            $shown = if ($answer.Server) { Get-DhcpShortName $answer.Server } else { '' }
            $said = Get-DhcpAnswerText $Address $answer.State $answer.Row $Scope $shown $answer.Problem $Others $Now
            [pscustomobject]@{ State = $answer.State; Server = $answer.Server; Row = $answer.Row; Title = $said.Title; Detail = $said.Detail; Tone = $said.Tone }
        }
        function New-TestExclusion([string]$From = '10.0.1.100', [string]$To = '10.0.1.109') {
            [pscustomobject]@{ Start = (ConvertTo-DhcpAddressNumber $From); End = (ConvertTo-DhcpAddressNumber $To) }
        }
        function Use-TestEnglish([scriptblock]$Script) {
            # What $Script makes is made in English: a row's state words as much as the answer's.
            [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', (Read-TextTable (Join-Path $script:RepereSource 'Language.en.psd1')))
            try { & $Script }
            finally { [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null) }
        }
    }

    It 'Says a lease that is <Lease>, with its expiry, in French and in English' -ForEach @(
        @{ Lease = 'Active'; Hours = 14
            French = 'Actif · 00-15-5D-0A-12-04 · expire dans 14 h · Postes, sur DHCP-01'
            English = 'Active · 00-15-5D-0A-12-04 · expires in 14 h · Postes, on DHCP-01' }
        @{ Lease = 'ActiveReservation'; Hours = $null
            French = 'Réservé · 00-15-5D-0A-12-04 · n''expire pas · Postes, sur DHCP-01'
            English = 'Reserved · 00-15-5D-0A-12-04 · doesn''t expire · Postes, on DHCP-01' }
        @{ Lease = 'Expired'; Hours = -2280
            French = 'Expiré · 00-15-5D-0A-12-04 · expiré il y a 3 mois · Postes, sur DHCP-01'
            English = 'Expired · 00-15-5D-0A-12-04 · expired 3 months ago · Postes, on DHCP-01' }
    ) {
        $expires = if ($null -ne $Hours) { $script:Now.AddHours($Hours) }
        $say = {
            $row = New-TestLeaseRow '10.0.1.14' 'ord-04.demo.local' '00-15-5d-0a-12-04' $Lease $expires
            Get-TestAnswer '10.0.1.14' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row))
        }
        $saidFr = & $say
        $saidFr.State | Should -BeExactly $Lease
        $saidFr.Title | Should -BeExactly $(if ($Lease -eq 'Expired') { '10.0.1.14 : dernier bail, ORD-04' } else { '10.0.1.14 : ORD-04' })
        $saidFr.Detail | Should -BeExactly $French
        $saidFr.Tone | Should -BeExactly ''
        $saidEn = Use-TestEnglish $say
        $saidEn.Title | Should -BeExactly $(if ($Lease -eq 'Expired') { '10.0.1.14: last lease, ORD-04' } else { '10.0.1.14: ORD-04' })
        $saidEn.Detail | Should -BeExactly $English
    }

    It 'Says an offered lease, without an expiry' {
        $row = New-TestLeaseRow '10.0.1.70' 'ord-70' '00-15-5d-0a-12-46' 'Offered' $script:Now.AddMinutes(2)
        $said = Get-TestAnswer '10.0.1.70' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row))
        $said.State | Should -BeExactly 'Offered'
        $said.Title | Should -BeExactly '10.0.1.70 : ORD-70'
        $said.Detail | Should -BeExactly 'Offert · 00-15-5D-0A-12-46 · Postes, sur DHCP-01'
        $said.Tone | Should -BeExactly ''
    }

    It 'Says a lease in a state this version does not know, as the server gives it' {
        $row = New-TestLeaseRow '10.0.1.70' 'ord-70' '00-15-5d-0a-12-46' 'Doomed'
        $said = Get-TestAnswer '10.0.1.70' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row))
        $said.State | Should -BeExactly 'Doomed'
        $said.Detail | Should -BeExactly 'Doomed · 00-15-5D-0A-12-46 · Postes, sur DHCP-01'
    }

    It 'Says a lease whose state is empty is a lease, not an address without one' {
        $row = New-TestLeaseRow '10.0.1.70' 'ord-70' '00-15-5d-0a-12-46'
        $row.State = ''
        $row.StateText = ''
        $said = Get-TestAnswer '10.0.1.70' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row))
        $said.Title | Should -BeExactly '10.0.1.70 : ORD-70'
        $said.Detail | Should -BeExactly '00-15-5D-0A-12-46 · Postes, sur DHCP-01'
    }

    It 'Takes <Text> as a full address: <Whole>' -ForEach @(
        @{ Text = '10.0.1.14'; Whole = $true }
        @{ Text = ' 10.0.1.0 '; Whole = $true }
        @{ Text = '0.0.0.0'; Whole = $true }
        @{ Text = '10.0.1.014'; Whole = $false }
        @{ Text = '010.0.1.14'; Whole = $false }
        @{ Text = '10.0.1.256'; Whole = $false }
        @{ Text = '10.0.1'; Whole = $false }
    ) {
        Test-DhcpWholeAddress $Text | Should -Be $Whole
    }

    It 'Calls a device without a name so, and leaves out a MAC address there isn''t' {
        $row = New-TestLeaseRow '10.0.1.61' '' '' 'Active' $script:Now.AddHours(14)
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row)
        $said = Get-TestAnswer '10.0.1.61' $read
        $said.Title | Should -BeExactly '10.0.1.61 : appareil sans nom'
        $said.Detail | Should -BeExactly 'Actif · expire dans 14 h · Postes, sur DHCP-01'
        (Use-TestEnglish { Get-TestAnswer '10.0.1.61' $read }).Title | Should -BeExactly '10.0.1.61: device without a name'
    }

    It 'Words the expiry from its date as of now, not as the row had it when it was read' {
        $row = New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04' 'Active' $script:Now.AddHours(14)
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row)
        (Get-TestAnswer '10.0.1.14' $read -Now $script:Now.AddHours(13)).Detail | Should -BeLike '* · expire dans 1 h · *'
        (Get-TestAnswer '10.0.1.14' $read -Now $script:Now.AddHours(17)).Detail | Should -BeLike '* · expiré il y a 3 h · *'
        $row.ExpiresText | Should -BeExactly 'dans 14 h' -Because 'the row is left as it was'
    }

    It 'Says a declined address, as a warning' {
        $row = New-TestLeaseRow '10.0.1.71' 'BAD_ADDRESS' '00-00' 'Declined'
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row)
        $said = Get-TestAnswer '10.0.1.71' $read
        $said.State | Should -BeExactly 'Declined'
        $said.Title | Should -BeExactly '10.0.1.71 : adresse refusée'
        $said.Detail | Should -BeExactly 'Adresse refusée par un client : conflit d''adresse ? · Postes, sur DHCP-01'
        $said.Tone | Should -BeExactly 'warn'
        $saidEn = Use-TestEnglish { Get-TestAnswer '10.0.1.71' $read }
        $saidEn.Title | Should -BeExactly '10.0.1.71: declined address'
        $saidEn.Detail | Should -BeExactly 'Address declined by a client: an address conflict? · Postes, on DHCP-01'
    }

    It 'Says a reservation without a lease, for whom when it has a name' {
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @() @((New-TestReservationRow '10.0.1.20'))
        $said = Get-TestAnswer '10.0.1.20' $read
        $said.State | Should -BeExactly 'Reserved'
        $said.Title | Should -BeExactly '10.0.1.20 : réservée pour IMPRIMANTE'
        $said.Detail | Should -BeExactly 'Aucun bail en ce moment · 00-17-C8-3A-5E-14 · Postes, sur DHCP-01'
        $said.Tone | Should -BeExactly ''
        $saidEn = Use-TestEnglish { Get-TestAnswer '10.0.1.20' $read }
        $saidEn.Title | Should -BeExactly '10.0.1.20: reserved for IMPRIMANTE'
        $saidEn.Detail | Should -BeExactly 'No lease right now · 00-17-C8-3A-5E-14 · Postes, on DHCP-01'
    }

    It 'Says a reservation without a name is reserved, and names nobody; the scope''s read, which has the name, says it' {
        $find = New-TestFind '10.0.1.20' -Reservation (New-TestReservationRow '10.0.1.20' '')
        $said = Get-TestAnswer '10.0.1.20' -Find $find
        $said.State | Should -BeExactly 'Reserved'
        $said.Title | Should -BeExactly '10.0.1.20 : réservée'
        (Use-TestEnglish { Get-TestAnswer '10.0.1.20' -Find $find }).Title | Should -BeExactly '10.0.1.20: reserved'
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @() @((New-TestReservationRow '10.0.1.20'))
        (Get-TestAnswer '10.0.1.20' $read $find).Title | Should -BeExactly '10.0.1.20 : réservée pour IMPRIMANTE'
    }

    It 'Says no lease for an address that is <State>' -ForEach @(
        @{ State = 'Free'; Address = '10.0.1.150'; Active = $true
            French = 'Dans la plage de Postes (10.0.1.10 – 10.0.1.209)'
            English = 'In the range of Postes (10.0.1.10 – 10.0.1.209)' }
        @{ State = 'Outside'; Address = '10.0.1.5'; Active = $true
            French = 'Hors de la plage de Postes (10.0.1.10 – 10.0.1.209) : une adresse fixe, si un appareil l''utilise'
            English = 'Outside the range of Postes (10.0.1.10 – 10.0.1.209): a static address, if a device uses it' }
        @{ State = 'Off'; Address = '10.0.1.150'; Active = $false
            French = 'Postes est inactive'
            English = 'Postes is inactive' }
    ) {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 25 $Active
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0'
        $said = Get-TestAnswer $Address $read -Scope $scope
        $said.State | Should -BeExactly $State
        $said.Row | Should -BeNullOrEmpty
        $said.Title | Should -BeExactly "$Address : aucun bail"
        $said.Detail | Should -BeExactly $French
        $said.Tone | Should -BeExactly ''
        $saidEn = Use-TestEnglish { Get-TestAnswer $Address $read -Scope $scope }
        $saidEn.Title | Should -BeExactly "${Address}: no lease"
        $saidEn.Detail | Should -BeExactly $English
    }

    It 'Says <Address> is the <State> address of its subnet, which no device can have' -ForEach @(
        @{ Address = '10.0.1.0'; State = 'Network'; French = 'Adresse du réseau de Postes (10.0.1.0/24)'; English = 'Network address of Postes (10.0.1.0/24)' }
        @{ Address = '10.0.1.255'; State = 'Broadcast'; French = 'Adresse de diffusion de Postes (10.0.1.0/24)'; English = 'Broadcast address of Postes (10.0.1.0/24)' }
    ) {
        $said = Get-TestAnswer $Address (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') -Others 'Postes, sur DHCP-03'
        $said.State | Should -BeExactly $State
        $said.Title | Should -BeExactly "$Address : aucun bail"
        $said.Detail | Should -BeExactly $French
        (Use-TestEnglish { Get-TestAnswer $Address (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') }).Detail | Should -BeExactly $English
    }

    It 'Finds the edges of a subnet by its mask: <Address>, <Mask> is ''<Edge>''' -ForEach @(
        @{ Address = '10.0.4.0'; Mask = '255.255.252.0'; Edge = 'Network' }
        @{ Address = '10.0.5.0'; Mask = '255.255.252.0'; Edge = '' }
        @{ Address = '10.0.4.255'; Mask = '255.255.252.0'; Edge = '' }
        @{ Address = '10.0.7.255'; Mask = '255.255.252.0'; Edge = 'Broadcast' }
        @{ Address = '10.0.1.128'; Mask = '255.255.255.128'; Edge = 'Network' }
        @{ Address = '10.0.1.0'; Mask = '255.255.255.254'; Edge = '' }
        @{ Address = '10.0.1.0'; Mask = ''; Edge = '' }
    ) {
        Get-DhcpSubnetEdge ([pscustomobject]@{ Mask = $Mask }) $Address | Should -BeExactly $Edge
    }

    It 'Answers from a read of the scope too old only when the address could not be asked since' {
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.14' 'ancien' '00-15-5d-0a-12-99'))
        $read.ReadAt = $script:Now.AddHours(-3)
        $since = $script:Now.AddMinutes(-1)
        (Get-DhcpAnswerState '10.0.1.14' $script:AnswerScope $read $null $since).State | Should -BeExactly 'Reading'
        $now = Get-DhcpAnswerState '10.0.1.14' $script:AnswerScope $read (New-TestFind '10.0.1.14' (New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04')) $since
        $now.Row.Name | Should -BeExactly 'ORD-04'
        $now.ReadAt | Should -Be $script:Now
        $old = Get-DhcpAnswerState '10.0.1.14' $script:AnswerScope $read (New-TestFind '10.0.1.14' -Problem 'le serveur ne répond pas') $since
        $old.Row.Name | Should -BeExactly 'ANCIEN'
        $old.ReadAt | Should -Be $read.ReadAt
        $read.Problem = 'accès refusé'
        (Get-DhcpAnswerState '10.0.1.14' $script:AnswerScope $read $null $since).State | Should -BeExactly 'Reading' -Because 'that failure is old too'
    }

    It 'Says how long ago it was read, from five minutes on' {
        $say = { param($minutes) (Get-DhcpAnswerText '10.0.1.150' 'Free' $null $script:AnswerScope '' '' @() $script:Now $script:Now.AddMinutes(-$minutes)).Detail }
        & $say 4 | Should -BeExactly 'Dans la plage de Postes (10.0.1.10 – 10.0.1.209)'
        & $say 5 | Should -BeExactly 'Dans la plage de Postes (10.0.1.10 – 10.0.1.209) · lu il y a 5 min'
        Use-TestEnglish { & $say 180 } | Should -BeExactly 'In the range of Postes (10.0.1.10 – 10.0.1.209) · read 3 h ago'
    }

    It 'Says it is reading while nothing has come in' {
        $said = Get-TestAnswer '10.0.1.14'
        $said.State | Should -BeExactly 'Reading'
        $said.Server | Should -BeExactly ''
        $said.Title | Should -BeExactly '10.0.1.14'
        $said.Detail | Should -BeExactly 'Lecture…'
        $said.Tone | Should -BeExactly ''
        (Use-TestEnglish { Get-TestAnswer '10.0.1.14' }).Detail | Should -BeExactly 'Reading…'
    }

    It 'Says the address was not read, and why, as a warning' {
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'le serveur ne répond pas'
        $said = Get-TestAnswer '10.0.1.14' $read
        $said.State | Should -BeExactly 'Failed'
        $said.Server | Should -BeExactly 'dhcp-01.demo.local'
        $said.Title | Should -BeExactly '10.0.1.14 : non lue'
        $said.Detail | Should -BeExactly 'le serveur ne répond pas'
        $said.Tone | Should -BeExactly 'warn'
        (Use-TestEnglish { Get-TestAnswer '10.0.1.14' $read }).Title | Should -BeExactly '10.0.1.14: not read'
    }

    It 'Takes the range as numbers, its first and last addresses in it: <Address> is <State>' -ForEach @(
        @{ Address = '10.0.1.9'; State = 'Outside' }
        @{ Address = '10.0.1.10'; State = 'Free' }
        @{ Address = '10.0.1.30'; State = 'Free' }
        @{ Address = '10.0.1.209'; State = 'Free' }
        @{ Address = '10.0.1.210'; State = 'Outside' }
    ) {
        (Get-DhcpAnswerState $Address $script:AnswerScope (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null).State | Should -BeExactly $State
    }

    It 'Takes the lease of that very address, not of one that begins with it' {
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @(
            (New-TestLeaseRow '10.0.1.140' 'ord-140' '00-15-5d-0a-12-8c')
            (New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04'))
        (Get-DhcpAnswerState '10.0.1.14' $script:AnswerScope $read $null).Row.Name | Should -BeExactly 'ORD-04'
        (Get-DhcpAnswerState '10.0.1.1' $script:AnswerScope $read $null).State | Should -BeExactly 'Outside'
    }

    It 'Says the lease of an address that has a reservation too' {
        $lease = New-TestLeaseRow '10.0.1.18' 'imp-01' '00-17-c8-3a-5e-14' 'ActiveReservation' $null
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($lease) @((New-TestReservationRow '10.0.1.18' -InUse $true))
        $answer = Get-DhcpAnswerState '10.0.1.18' $script:AnswerScope $read $null
        $answer.State | Should -BeExactly 'ActiveReservation'
        [object]::ReferenceEquals($answer.Row, $lease) | Should -BeTrue
    }

    It 'Believes the scope''s read over an older answer for the address, a lease or none' {
        $old = New-TestLeaseRow '10.0.1.14' 'ancien' '00-15-5d-0a-12-99' 'Expired' $script:Now.AddDays(-2)
        $find = New-TestFind '10.0.1.14' -Lease $old -Server 'dhcp-02.demo.local'
        $new = New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04'
        $said = Get-TestAnswer '10.0.1.14' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($new)) $find
        $said.State | Should -BeExactly 'Active'
        $said.Title | Should -BeExactly '10.0.1.14 : ORD-04'
        $said.Server | Should -BeExactly 'dhcp-01.demo.local'
        $said = Get-TestAnswer '10.0.1.14' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $find
        $said.State | Should -BeExactly 'Free'
    }

    It 'Says the address''s own answer while the scope is not read, or could not be' {
        $failed = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'le serveur ne répond pas'
        $lease = New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04' 'Active' $script:Now.AddHours(14)
        foreach ($read in $null, $failed) {
            $said = Get-TestAnswer '10.0.1.14' $read (New-TestFind '10.0.1.14' -Lease $lease)
            $said.State | Should -BeExactly 'Active'
            $said.Detail | Should -BeExactly 'Actif · 00-15-5D-0A-12-04 · expire dans 14 h · Postes, sur DHCP-01'
            $said.Tone | Should -BeExactly ''
        }
        (Get-TestAnswer '10.0.1.150' -Find (New-TestFind '10.0.1.150')).State | Should -BeExactly 'Free' -Because 'the server has nothing for it'
        (Get-TestAnswer '10.0.1.5' -Find (New-TestFind '10.0.1.5')).State | Should -BeExactly 'Outside'
        $said = Get-TestAnswer '10.0.1.14' $failed (New-TestFind '10.0.1.14' -Problem 'accès refusé' -Server 'dhcp-02.demo.local')
        $said.State | Should -BeExactly 'Failed'
        $said.Detail | Should -BeExactly 'accès refusé' -Because 'the address''s own answer says why it could not be asked'
        $said.Server | Should -BeExactly 'dhcp-02.demo.local'
    }

    It 'Takes no answer meant for another address' {
        $find = New-TestFind '110.0.1.14' -Lease (New-TestLeaseRow '10.0.1.99' 'autre' '00-15-5d-0a-12-63')
        (Get-TestAnswer '10.0.1.14' -Find $find).State | Should -BeExactly 'Reading'
        $said = Get-TestAnswer '10.0.1.14' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'le serveur ne répond pas') $find
        $said.State | Should -BeExactly 'Failed'
        $said.Detail | Should -BeExactly 'le serveur ne répond pas'
    }

    It 'Names the server that answered, which may be the failover partner' {
        $row = New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04'
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @($row)
        Add-Member -InputObject $read -NotePropertyName From -NotePropertyValue 'dhcp-02.demo.local'
        $said = Get-TestAnswer '10.0.1.14' $read
        $said.Server | Should -BeExactly 'dhcp-02.demo.local'
        $said.Detail | Should -BeLike '* · Postes, sur DHCP-02'
        $read.Problem = 'le serveur ne répond pas'
        (Get-TestAnswer '10.0.1.14' $read).Server | Should -BeExactly 'dhcp-02.demo.local'
        $said = Get-TestAnswer '10.0.1.14' -Find (New-TestFind '10.0.1.14' -Lease $row -Server 'dhcp-02.demo.local')
        $said.Server | Should -BeExactly 'dhcp-02.demo.local'
        $said.Detail | Should -BeLike '* · Postes, sur DHCP-02'
    }

    It 'Adds the other scopes that hold the address when this one has no lease nor reservation for it (<State>)' -ForEach @(
        @{ State = 'Free'; Address = '10.0.1.150'; Active = $true }
        @{ State = 'Outside'; Address = '10.0.1.5'; Active = $true }
        @{ State = 'Off'; Address = '10.0.1.150'; Active = $false }
    ) {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 25 $Active
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0'
        $alone = (Get-TestAnswer $Address $read -Scope $scope).Detail
        $alone | Should -Not -BeLike '*À voir aussi*'
        $one = Get-TestAnswer $Address $read -Scope $scope -Others 'Postes, sur DHCP-03'
        $one.State | Should -BeExactly $State
        $one.Detail | Should -BeExactly "$alone · À voir aussi : Postes, sur DHCP-03"
        (Get-TestAnswer $Address $read -Scope $scope -Others 'Postes, sur DHCP-03', 'Ateliers, sur DHCP-NORD').Detail |
            Should -BeExactly "$alone · À voir aussi : Postes, sur DHCP-03 et Ateliers, sur DHCP-NORD"
        (Use-TestEnglish { Get-TestAnswer $Address $read -Scope $scope -Others 'Postes, on DHCP-03' }).Detail | Should -BeLike '* · Check also: Postes, on DHCP-03'
    }

    It 'Says no other scope when there is an answer, or none yet (<State>)' -ForEach @(
        @{ State = 'Active' }
        @{ State = 'Declined' }
        @{ State = 'Reserved' }
        @{ State = 'Reading' }
        @{ State = 'Failed' }
    ) {
        $read = switch ($State) {
            'Reading' { $null }
            'Failed' { New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'le serveur ne répond pas' }
            'Reserved' { New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @() @((New-TestReservationRow '10.0.1.14')) }
            default { New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.14' 'ord-04' '00-15-5d-0a-12-04' $State)) }
        }
        $said = Get-TestAnswer '10.0.1.14' $read -Others 'Postes, sur DHCP-03'
        $said.State | Should -BeExactly $State
        $said.Detail | Should -Not -BeLike '*DHCP-03*'
    }

    It 'Takes the braces of a name or a reason from the network as they are' {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Salle {1}'
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.14' 'pc{0}' '{2}' 'Active' $script:Now.AddHours(14)))
        $said = Get-TestAnswer '10.0.1.14' $read -Scope $scope
        $said.Title | Should -BeExactly '10.0.1.14 : PC{0}'
        $said.Detail | Should -BeExactly 'Actif · {2} · expire dans 14 h · Salle {1}, sur DHCP-01'
        $said = Get-TestAnswer '10.0.1.20' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @() @((New-TestReservationRow '10.0.1.20' 'imp{0}'))) -Scope $scope
        $said.Title | Should -BeExactly '10.0.1.20 : réservée pour imp{0}'
        $said = Get-TestAnswer '10.0.1.150' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') -Scope $scope -Others '{0}, sur DHCP-03'
        $said.Detail | Should -BeExactly 'Dans la plage de Salle {1} (10.0.1.10 – 10.0.1.209) · À voir aussi : {0}, sur DHCP-03'
        (Get-TestAnswer '10.0.1.14' (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'erreur {0} {')).Detail | Should -BeExactly 'erreur {0} {'
    }

    It 'Says an address excluded from the range, in French and in English, and the other scopes as for a free one' {
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0'
        $said = Get-TestAnswer '10.0.1.105' $read -Exclusions @((New-TestExclusion))
        $said.State | Should -BeExactly 'Excluded'
        $said.Row | Should -BeNullOrEmpty
        $said.Title | Should -BeExactly '10.0.1.105 : aucun bail'
        $said.Detail | Should -BeExactly 'Exclue de la plage de Postes'
        $said.Tone | Should -BeExactly ''
        (Get-TestAnswer '10.0.1.105' $read -Others 'Postes, sur DHCP-03' -Exclusions @((New-TestExclusion))).Detail |
            Should -BeExactly 'Exclue de la plage de Postes · À voir aussi : Postes, sur DHCP-03'
        $saidEn = Use-TestEnglish { Get-TestAnswer '10.0.1.105' $read -Others 'Postes, on DHCP-03' -Exclusions @((New-TestExclusion)) }
        $saidEn.Title | Should -BeExactly '10.0.1.105: no lease'
        $saidEn.Detail | Should -BeExactly 'Excluded from the range of Postes · Check also: Postes, on DHCP-03'
    }

    It 'Takes an exclusion as numbers, its first and last addresses in it: <Address> is <State>' -ForEach @(
        @{ Address = '10.0.1.19'; State = 'Free' }
        @{ Address = '10.0.1.20'; State = 'Excluded' }
        @{ Address = '10.0.1.100'; State = 'Excluded' }
        @{ Address = '10.0.1.101'; State = 'Free' }
        @{ Address = '10.0.1.149'; State = 'Free' }
        @{ Address = '10.0.1.150'; State = 'Excluded' }
    ) {
        # The second of two: 10.0.1.20 to 100, which as texts would not hold 10.0.1.100, then one address.
        $exclusions = @((New-TestExclusion '10.0.1.20' '10.0.1.100'), (New-TestExclusion '10.0.1.150' '10.0.1.150'))
        (Get-DhcpAnswerState $Address $script:AnswerScope (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null -Exclusions $exclusions).State | Should -BeExactly $State
    }

    It 'Says what else an excluded address is first (<State>)' -ForEach @(
        @{ State = 'Active'; Address = '10.0.1.105' }
        @{ State = 'Reserved'; Address = '10.0.1.106' }
        @{ State = 'Network'; Address = '10.0.1.0' }
        @{ State = 'Broadcast'; Address = '10.0.1.255' }
        @{ State = 'Outside'; Address = '10.0.1.5' }
        @{ State = 'Off'; Address = '10.0.1.105' }
        @{ State = 'Reading'; Address = '10.0.1.105' }
        @{ State = 'Failed'; Address = '10.0.1.105' }
    ) {
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 25 ($State -ne 'Off')
        $read = switch ($State) {
            'Reading' { $null }
            'Failed' { New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' -Problem 'le serveur ne répond pas' }
            'Off' { New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' }
            default { New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.105' 'ord-05' '00-15-5d-0a-12-05')) @((New-TestReservationRow '10.0.1.106')) }
        }
        $all = @((New-TestExclusion '10.0.1.0' '10.0.1.255'))
        (Get-DhcpAnswerState $Address $scope $read $null -Exclusions $all).State | Should -BeExactly $State
    }

    It 'Says an address asked on its own is excluded, when the scope is not read' {
        $find = New-TestFind '10.0.1.105'
        (Get-TestAnswer '10.0.1.105' -Find $find -Exclusions @((New-TestExclusion))).State | Should -BeExactly 'Excluded'
        (Get-TestAnswer '10.0.1.105' -Find $find).State | Should -BeExactly 'Free'
    }

    It 'Works the card''s state out again once the exclusions are in: ReadVersion, which what brings them raises, is enough' {
        Reset-DhcpPage
        $page = $script:DhcpPage
        $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' 'dhcp-02.demo.local'
        $page.Groups = @(New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @($scope))
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0')
        $page.Answer = '10.0.1.105'
        $page.AnswerScope = Get-DhcpScopeKey $scope
        Mock Add-DhcpQueueItem {}
        Mock Start-BackgroundRead {}
        function New-TestExclusionRead([string]$Server, [object[]]$Exclusions = @(), [string]$Problem = '') {
            [pscustomobject]@{ Server = $Server; ScopeId = '10.0.1.0'; Exclusions = $Exclusions; Problem = $Problem; ReadAt = [datetime]::Now }
        }
        (Get-DhcpAnswer).State.State | Should -BeExactly 'Free'
        Set-DhcpExclusionCache (New-TestExclusionRead 'dhcp-01.demo.local' @((New-TestExclusion)))
        (Get-DhcpAnswer).State.State | Should -BeExactly 'Free' -Because 'the state is kept until ReadVersion changes'
        $page.ReadVersion++
        (Get-DhcpAnswer).State.State | Should -BeExactly 'Excluded'
        # Forgotten, as before they're read again.
        Clear-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.1.0'
        $page.ReadVersion++
        (Get-DhcpAnswer).State.State | Should -BeExactly 'Free'
        # Those that couldn't be read say nothing.
        Set-DhcpExclusionCache (New-TestExclusionRead 'dhcp-01.demo.local' @((New-TestExclusion)) 'accès refusé')
        $page.ReadVersion++
        (Get-DhcpAnswer).State.State | Should -BeExactly 'Free'
        # Kept under the failover partner, as the scope's rows may be.
        Clear-DhcpExclusionCache 'dhcp-01.demo.local' '10.0.1.0'
        Set-DhcpExclusionCache (New-TestExclusionRead 'dhcp-02.demo.local' @((New-TestExclusion)))
        $page.ReadVersion++
        (Get-DhcpAnswer).State.State | Should -BeExactly 'Excluded'
        # And none is asked for.
        Should -Invoke Add-DhcpQueueItem -Times 0 -Exactly
        Should -Invoke Start-BackgroundRead -Times 0 -Exactly
        Reset-DhcpPage
    }
}

Describe 'The page built offscreen' {
    BeforeAll {
        $script:PageHost = [System.Windows.Controls.ContentControl]::new()
        Initialize-DhcpPage $script:PageHost
        $script:Root = $script:DhcpPage.Root
        # Before the first Reset-DhcpPage, which stops it.
        $script:ClockStarted = $script:DhcpPage.ClockTimer.IsEnabled
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Has the controls the window, the keys and the UI tests name' -ForEach @(
        'dhcp_main', 'dhcp_message', 'dhcp_message_text', 'dhcp_message_refresh', 'dhcp_query', 'dhcp_query_clear', 'dhcp_find_note', 'dhcp_find_filter', 'dhcp_find_filter_text', 'dhcp_rail', 'dhcp_rail_footer', 'dhcp_refresh',
        'dhcp_title', 'dhcp_refresh_scope', 'dhcp_subtitle', 'dhcp_options', 'dhcp_selection', 'dhcp_usage', 'dhcp_usage_text', 'dhcp_usage_free', 'dhcp_usage_bar', 'dhcp_usage_fill', 'dhcp_usage_rest',
        'dhcp_mode_leases', 'dhcp_mode_reservations', 'dhcp_mode_addresses', 'dhcp_filter_box', 'dhcp_map', 'dhcp_map_text', 'dhcp_map_free', 'dhcp_map_cells', 'dhcp_map_labels', 'dhcp_map_legend', 'dhcp_map_scroll',
        'dhcp_map_menu_open', 'dhcp_map_menu_group_copy', 'dhcp_map_menu_copy_ip', 'dhcp_map_menu_copy_mac', 'dhcp_map_menu_copy_name', 'dhcp_open', 'dhcp_copy', 'dhcp_export', 'dhcp_columns', 'dhcpr_columns', 'dhcp_column_filters', 'dhcpr_column_filters',
        'dhcp_filter', 'dhcp_grid', 'dhcpr_grid', 'dhcp_empty', 'dhcp_empty_text', 'dhcp_count', 'dhcp_time', 'dhcpr_time',
        'dhcp_menu_open', 'dhcp_menu_copy_ip', 'dhcp_menu_copy_mac', 'dhcp_menu_copy_name', 'dhcp_menu_copy_rows',
        'dhcpr_menu_open', 'dhcpr_menu_copy_ip', 'dhcpr_menu_copy_mac', 'dhcpr_menu_copy_name', 'dhcpr_menu_copy_rows'
    ) { $script:Root.FindName($_) | Should -Not -BeNullOrEmpty -Because "$_ is named in the page" }

    It 'Starts a clock of one minute with the page, whose tick says the times again' {
        $script:ClockStarted | Should -BeTrue
        $timer = $script:DhcpPage.ClockTimer
        $timer.Interval | Should -Be ([timespan]::FromMinutes(1))
        Mock Update-DhcpClock {}
        # A shorter minute, ticked on the dispatcher as the window does.
        $frame = [System.Windows.Threading.DispatcherFrame]::new()
        $stop = [System.Windows.Threading.DispatcherTimer]::new()
        $stop.Interval = [timespan]::FromMilliseconds(400)
        $stop.Add_Tick({ $stop.Stop(); $frame.Continue = $false }.GetNewClosure())
        try {
            $timer.Interval = [timespan]::FromMilliseconds(50)
            $timer.Start()
            $stop.Start()
            [System.Windows.Threading.Dispatcher]::PushFrame($frame)
        }
        finally { $timer.Stop(); $timer.Interval = [timespan]::FromMinutes(1) }
        Should -Invoke Update-DhcpClock
    }

    It 'Puts the page in its host, as the other pages do' {
        $script:PageHost.Content | Should -Be $script:Root
    }

    It 'Has the leases'' columns, Serveur and Étendue and the hidden ones apart' {
        $headers = @($script:Root.FindName('dhcp_grid').Columns | ForEach-Object { [string]$_.Header })
        $headers | Should -Be 'État', 'Nom', 'Adresse IP', 'Adresse MAC', 'Expire', "Nom d'hôte", 'Description', 'Serveur', 'Étendue'
        $keys = $script:DhcpPage.Leases.Columns.ByKey.Keys
        @($keys) | Should -Be 'StateText', 'Name', 'AddressKey', 'MacKey', 'Expires', 'HostName', 'Description', 'Server', 'ScopeName'
        $shown = @($script:DhcpPage.Leases.Columns.Shown.Keys | Where-Object { $script:DhcpPage.Leases.Columns.Shown[$_] } | Sort-Object)
        $shown | Should -Be 'AddressKey', 'Expires', 'MacKey', 'Name', 'StateText' -Because 'the rest is on request'
    }

    It 'Has the reservations'' columns' {
        $headers = @($script:Root.FindName('dhcpr_grid').Columns | ForEach-Object { [string]$_.Header })
        $headers | Should -Be 'État', 'Nom', 'Adresse IP', 'Adresse MAC', 'Description', 'Serveur', 'Étendue'
        $shown = @($script:DhcpPage.Reservations.Columns.Shown.Keys | Where-Object { $script:DhcpPage.Reservations.Columns.Shown[$_] } | Sort-Object)
        $shown | Should -Be 'AddressKey', 'Description', 'MacKey', 'Name', 'StateText'
    }

    It 'Sorts the addresses by their key, not as text' {
        $column = $script:Root.FindName('dhcp_grid').Columns | Where-Object { [string]$_.Header -eq 'Adresse IP' }
        $column.SortMemberPath | Should -Be 'AddressKey'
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
        $script:Root.FindName('dhcp_selection').Text | Should -Be 'Clic droit sur une ligne : toutes les actions'
        $script:Root.FindName('dhcp_grid').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcpr_grid').Visibility | Should -Be 'Collapsed'
    }

    It 'Draws the header''s bar red from 90 %, and not at 89' {
        # The theme's brushes, which this test's application doesn't have: two of the test's own, to tell which one is drawn.
        $script:Root.Resources['R.Accent'] = [System.Windows.Media.Brushes]::Blue
        $script:Root.Resources['R.DangerText'] = [System.Windows.Media.Brushes]::Red
        try {
            foreach ($case in @{ Percent = 89; Color = [System.Windows.Media.Brushes]::Blue }, @{ Percent = 90; Color = [System.Windows.Media.Brushes]::Red }, @{ Percent = 40; Color = [System.Windows.Media.Brushes]::Blue }) {
                $scope = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' $case.Percent
                $script:DhcpPage.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($scope)))
                $script:DhcpPage.Selected = Get-DhcpScopeKey $scope
                $script:DhcpPage.ReadVersion++
                Update-DhcpGrid
                $script:Root.FindName('dhcp_usage_bar').Visibility | Should -Be 'Visible'
                $script:Root.FindName('dhcp_usage_fill').Width.Value | Should -Be ($case.Percent / 100)
                $script:Root.FindName('dhcp_usage_color').Background | Should -Be $case.Color -Because "$($case.Percent) %"
            }
        }
        finally {
            $script:Root.Resources.Remove('R.Accent')
            $script:Root.Resources.Remove('R.DangerText')
        }
    }

    It 'Shows no figure and no bar for a scope without statistics' {
        $scope = ConvertTo-DhcpScopeRow ([pscustomobject]@{
                ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); SubnetMask = [System.Net.IPAddress]::Parse('255.255.255.0'); Name = 'Postes'; State = 'Active'
                StartRange = [System.Net.IPAddress]::Parse('10.0.1.10'); EndRange = [System.Net.IPAddress]::Parse('10.0.1.209'); LeaseDuration = [timespan]::FromDays(8); Description = ''
            }) $null 'dhcp-01.demo.local' ''
        $script:DhcpPage.Groups = @((New-TestGroup @('dhcp-01.demo.local') @($scope)))
        $script:DhcpPage.Selected = Get-DhcpScopeKey $scope
        $script:DhcpPage.ReadVersion++
        Update-DhcpGrid
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
        foreach ($name in 'dhcp_usage', 'dhcp_usage_bar') { $script:Root.FindName($name).Visibility | Should -Be 'Collapsed' -Because $name }
    }

    It 'Says why DHCP cannot be read, instead of the page, and reads nothing' {
        $env:REPERE_FAKEAD_DHCP_NOMODULE = '1'
        $script:useFakeAD = $true
        Enter-DhcpPage
        $script:useFakeAD = $false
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

    It 'Show-DhcpSearch shows the tab and searches the address at once' {
        $script:PageShown = ''
        Show-DhcpSearch '10.0.1.11' 'dhcp-01.demo.local'
        $script:PageShown | Should -Be 'dhcp'
        $script:Root.FindName('dhcp_query').Text | Should -Be '10.0.1.11'
        $script:DhcpPage.Query | Should -Be '10.0.1.11'
        $script:Root.FindName('dhcp_filter').Text | Should -Be '' -Because 'its scope isn''t known yet'
        $script:DhcpPage.SearchTimer.Stop()
    }

    It 'Voir dans DHCP goes to the scope of the server that has the lease, and waits for that server' {
        # Two servers share the subnet, without failover: the lease is on the second, still to be read.
        $page = $script:DhcpPage
        Mock Update-DhcpWork {}
        $page.Saved = @('dhcp-a.demo.local', 'dhcp-b.demo.local')
        $page.Servers = @('dhcp-a.demo.local', 'dhcp-b.demo.local', 'dhcp-c.demo.local' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $one = New-DhcpServerRead 'dhcp-a.demo.local'
        $one.Scopes = @((New-TestScopeRow 'dhcp-a.demo.local' '10.0.1.0' 'Postes A'))
        $two = New-DhcpServerRead 'dhcp-b.demo.local'
        $two.Scopes = @((New-TestScopeRow 'dhcp-b.demo.local' '10.0.1.0' 'Postes B'))
        Set-DhcpServerCache $one
        Update-DhcpGroup
        Show-DhcpSearch '10.0.1.11' 'dhcp-b.demo.local'
        $script:Root.FindName('dhcp_filter').Text | Should -Be '' -Because 'the server that has the lease isn''t read yet'
        $page.Answer | Should -BeExactly '' -Because 'nor is it answered from another server''s scope meanwhile'
        Set-DhcpServerCache $two
        Update-DhcpGroup
        $page.Selected | Should -Be 'dhcp-b.demo.local|10.0.1.0'
        $script:Root.FindName('dhcp_filter').Text | Should -Be '' -Because 'the row is selected among the others'
        $page.Answer | Should -BeExactly '10.0.1.11'
        $page.AnswerScope | Should -BeExactly 'dhcp-b.demo.local|10.0.1.0'
        $page.SelectAddress | Should -BeExactly '10.0.1.11'
        # The other scope that holds it, clicked: it stays, though another server comes in, and the answer goes with it.
        Select-DhcpScope 'dhcp-a.demo.local|10.0.1.0'
        Update-DhcpGroup
        $page.Selected | Should -Be 'dhcp-a.demo.local|10.0.1.0'
        $page.AnswerScope | Should -BeExactly 'dhcp-a.demo.local|10.0.1.0'
        $script:Root.FindName('dhcp_filter').Text | Should -Be ''
        Show-DhcpSearch '10.0.1.11' 'dhcp-b.demo.local'
        $page.Selected | Should -Be 'dhcp-b.demo.local|10.0.1.0'
        $page.AnswerScope | Should -BeExactly 'dhcp-b.demo.local|10.0.1.0'
        $script:Root.FindName('dhcp_filter').Text | Should -Be ''
    }

    It 'Says of two servers that share a subnet to check the other too, and the answer follows the scope clicked' {
        $page = $script:DhcpPage
        Mock Update-DhcpWork {}
        $page.Servers = @('dhcp-a.demo.local', 'dhcp-b.demo.local' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $page.Added = @($page.Servers | ForEach-Object Name)
        $page.Groups = @(
            (New-TestGroup @('dhcp-a.demo.local') @((New-TestScopeRow 'dhcp-a.demo.local' '10.0.1.0' 'Postes A'), (New-TestScopeRow 'dhcp-a.demo.local' '10.0.2.0' 'Salles')))
            (New-TestGroup @('dhcp-b.demo.local') @((New-TestScopeRow 'dhcp-b.demo.local' '10.0.1.0' 'Postes B'))))
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-a.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.20' 'ord-20' '00-15-5d-0a-12-20')))
        Set-DhcpScopeCache (New-TestScopeRead 'dhcp-b.demo.local' '10.0.1.0' @((New-TestLeaseRow '10.0.1.12' 'ord-02' '00-15-5d-0a-12-02' -Server 'dhcp-b.demo.local'), (New-TestLeaseRow '10.0.1.11' 'ord-01' '00-15-5d-0a-12-01' -Server 'dhcp-b.demo.local')))
        $page.ReadVersion++
        $grid = $script:Root.FindName('dhcp_grid')
        $card = $script:Root.FindName('dhcp_answer')
        $title = $script:Root.FindName('dhcp_answer_title')
        $detail = $script:Root.FindName('dhcp_answer_detail')
        $script:Root.FindName('dhcp_query').Text = '10.0.1.11'
        Start-DhcpSearch
        $page.AnswerScope | Should -BeExactly 'dhcp-b.demo.local|10.0.1.0' -Because 'its rows, already read, have the lease'
        $title.Text | Should -BeExactly '10.0.1.11 : ORD-01'
        @($grid.SelectedItems | ForEach-Object IPAddress) | Should -Be '10.0.1.11'
        Select-DhcpScope 'dhcp-a.demo.local|10.0.1.0'
        $title.Text | Should -BeExactly '10.0.1.11 : aucun bail'
        $detail.Text | Should -BeExactly 'Dans la plage de Postes A (10.0.1.10 – 10.0.1.209) · À voir aussi : Postes B, sur DHCP-B'
        $grid.SelectedItems.Count | Should -Be 0
        foreach ($turn in 1, 2) {
            Select-DhcpScope 'dhcp-b.demo.local|10.0.1.0'
            $page.AnswerScope | Should -BeExactly 'dhcp-b.demo.local|10.0.1.0'
            $title.Text | Should -BeExactly '10.0.1.11 : ORD-01'
            $detail.Text | Should -BeLike '*· Postes B, sur DHCP-B'
            @($grid.SelectedItems | ForEach-Object IPAddress) | Should -Be '10.0.1.11' -Because "turn $turn"
            Select-DhcpScope 'dhcp-a.demo.local|10.0.1.0'
            $page.AnswerScope | Should -BeExactly 'dhcp-a.demo.local|10.0.1.0'
            $title.Text | Should -BeExactly '10.0.1.11 : aucun bail'
        }
        Select-DhcpScope 'dhcp-a.demo.local|10.0.2.0'
        $page.Answer | Should -BeExactly ''
        $card.Visibility | Should -Be 'Collapsed'
        # The search stays: back on a scope that holds the address, no card comes back by itself.
        Select-DhcpScope 'dhcp-b.demo.local|10.0.1.0'
        $card.Visibility | Should -Be 'Collapsed'
        $grid.SelectedItems.Count | Should -Be 0
    }

    It 'An address typed keeps the scope shown when it holds it, else shows the first that does; typed again after Voir dans DHCP, it fills no filter' {
        $page = $script:DhcpPage
        Mock Update-DhcpWork {}
        $page.Servers = @('dhcp-a.demo.local', 'dhcp-b.demo.local', 'dhcp-c.demo.local' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $page.Added = @($page.Servers | ForEach-Object Name)
        $page.Groups = @(
            (New-TestGroup @('dhcp-a.demo.local') @((New-TestScopeRow 'dhcp-a.demo.local' '10.0.1.0' 'Postes A'), (New-TestScopeRow 'dhcp-a.demo.local' '10.0.2.0' 'Salles')))
            (New-TestGroup @('dhcp-b.demo.local') @((New-TestScopeRow 'dhcp-b.demo.local' '10.0.1.0' 'Postes B'))))
        $search = { param($text) $script:Root.FindName('dhcp_query').Text = $text; Start-DhcpSearch }
        $page.Selected = 'dhcp-b.demo.local|10.0.1.0'
        $script:Root.FindName('dhcp_filter').Text = 'ord'
        & $search '10.0.1.11'
        $page.Selected | Should -Be 'dhcp-b.demo.local|10.0.1.0'
        $page.AnswerScope | Should -BeExactly 'dhcp-b.demo.local|10.0.1.0'
        $script:Root.FindName('dhcp_filter').Text | Should -Be '' -Because 'it could hide the address''s row, though the scope shown is the same'
        $script:Root.FindName('dhcp_filter').Text = 'ord'
        & $search '10.0.2.9'
        $page.Selected | Should -Be 'dhcp-a.demo.local|10.0.2.0'
        $script:Root.FindName('dhcp_filter').Text | Should -Be '' -Because 'the filter was for the scope before'
        & $search '10.0.1.11'
        $page.Selected | Should -Be 'dhcp-a.demo.local|10.0.1.0'
        # An address asked by Voir dans DHCP that no scope holds, then another search: it's forgotten.
        Show-DhcpSearch '10.0.9.9'
        & $search 'salles'
        $page.LeaseOf | Should -Be ''
        $page.Selected | Should -Be 'dhcp-a.demo.local|10.0.1.0' -Because 'a name shows no scope by itself'
    }
}

Describe 'The time a scope took to show: where it went' {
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
        $script:NordKey = Get-DhcpScopeKey $script:TimingNord
    }

    It 'Get-DhcpTimingServer: the line of the scope''s group, with when the last read it waited for came in' {
        $read = New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0' @(1, 2) @(3)
        $arrived = @{ "scope|$($script:PostesKey)" = 120; 'server|dhcp-01.demo.local' = 30; 'server|dhcp-03.demo.local' = 400; "scope|$($script:NordKey)" = 900 }
        $lines = @(Get-DhcpTimingServer $script:TimingGroups (Get-TestAll $script:TimingGroups) $read $script:PostesKey $arrived)
        $lines.Count | Should -Be 1
        $lines[0].Name | Should -Be 'DHCP-01 ⇄ DHCP-02'
        $lines[0].At | Should -Be 120 -Because 'the last of its own reads, not DHCP-03''s nor Nord''s'
        $lines[0].Scopes | Should -Be 1
        $lines[0].Leases | Should -Be 2
        $lines[0].Reservations | Should -Be 1
        $lines[0].Failed | Should -BeFalse
    }

    It 'Get-DhcpTimingServer: nothing read meanwhile is in memory, a scope that failed is unreadable, one removed has no line' {
        $read = New-TestScopeRead 'dhcp-nord.nord.demo.local' '10.1.1.0' -Problem 'hors service'
        $lines = @(Get-DhcpTimingServer $script:TimingGroups (Get-TestAll $script:TimingGroups) $read $script:NordKey @{})
        $lines[0].Name | Should -Be 'DHCP-NORD'
        $null -eq $lines[0].At | Should -BeTrue
        $lines[0].Failed | Should -BeTrue
        @(Get-DhcpTimingServer $script:TimingGroups @(Get-TestAll $script:TimingGroups | Where-Object { $_ -notlike 'dhcp-nord.*' }) $read $script:NordKey @{}).Count | Should -Be 0
    }

    It 'Get-DhcpTimingTable: the other pages'' table, with DHCP, Étendues and the rows of the grid shown' {
        $timing = @{
            Grid = 85
            Servers = @(
                [pscustomobject]@{ Name = 'DHCP-01 ⇄ DHCP-02'; At = 120; Scopes = 4; Leases = 12; Reservations = 1; Failed = $false }
                [pscustomobject]@{ Name = 'DHCP-03'; At = $null; Scopes = 0; Leases = 0; Reservations = 0; Failed = $true }
                [pscustomobject]@{ Name = 'DHCP-NORD'; At = $null; Scopes = 2; Leases = 3; Reservations = 0; Failed = $false }
            )
        }
        $table = Get-DhcpTimingTable $timing 'Leases'
        $table.Columns | Should -Be 'DHCP', 'Étendues', 'Baux'
        $table.Domains[0].Cells | Should -Be '120 ms', '4', '12'
        $table.Domains[1].Cells | Should -Be 'illisible', '0', '0'
        $table.Domains[2].Cells | Should -Be 'en mémoire', '2', '3'
        $table.Grid | Should -Be '85 ms'
        $table.Lines | Should -Be @(
            'DHCP-01 ⇄ DHCP-02 : DHCP 120 ms, étendues : 4, baux : 12'
            'DHCP-03 : DHCP illisible, étendues : 0, baux : 0'
            'DHCP-NORD : DHCP en mémoire, étendues : 2, baux : 3'
            'Grille : 85 ms'
        )
        $reservations = Get-DhcpTimingTable $timing 'Reservations'
        $reservations.Columns[2] | Should -Be 'Réservations'
        $reservations.Domains[0].Cells[2] | Should -Be '1'
        $reservations.Lines[-1] | Should -Be 'Grille : 85 ms'
        $reservations.Lines[0] | Should -Be 'DHCP-01 ⇄ DHCP-02 : DHCP 120 ms, étendues : 4, réservations : 1'
    }

    It 'New-SearchTimingTip draws it, the grid''s time last' {
        $table = Get-DhcpTimingTable @{ Grid = 85; Servers = @([pscustomobject]@{ Name = 'DHCP-03'; At = 10; Scopes = 1; Leases = 1; Reservations = 0; Failed = $false }) } 'Leases'
        $grid = (New-SearchTimingTip $table).Content
        $texts = @($grid.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] } | ForEach-Object Text)
        $texts[-2..-1] | Should -Be 'Grille', '85 ms'
        $grid.RowDefinitions.Count | Should -Be 4 -Because 'the header, the line, the rule and the grid'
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
        function Get-RailLabel { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { $_.Children[0].FindName('server_label').Text }) }
        function Get-RailShown {
            # What a search leaves in sight: each server by its label, then its scopes by name.
            foreach ($block in $script:Root.FindName('dhcp_rail').Children) {
                if ($block.Visibility -ne 'Visible') { continue }
                $block.Children[0].FindName('server_label').Text
                foreach ($child in $block.Children) { if ($child -is [System.Windows.Controls.Button] -and $child.Visibility -eq 'Visible') { '  ' + $child.FindName('scope_name').Text } }
            }
        }
        function Set-TestSearch([string]$Text) {
            $script:Root.FindName('dhcp_query').Text = $Text
            Start-DhcpSearch
        }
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
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^10\.0\.1\.0/24 · 10\.0\.1\.\d+ – 10\.0\.1\.\d+ · bail : 8 jours · DHCP-01 ⇄ DHCP-02 · Ordinateurs du siège$'
        $script:Root.FindName('dhcp_main').Visibility | Should -Be 'Visible'
    }

    It 'Says in the rail the server it cannot read, in its place' {
        Enter-DhcpPage
        Wait-DhcpPage
        $refused = @($script:DhcpPage.Groups | Where-Object { $_.Label -eq 'DHCP-03' })[0]
        $refused.Problem | Should -Be 'accès refusé (Utilisateurs DHCP)'
        $block = $script:Root.FindName('dhcp_rail').Children[1]
        @('server_label', 'server_sub' | ForEach-Object { $block.Children[0].FindName($_).Text }) | Should -Be 'DHCP-03', 'accès refusé (Utilisateurs DHCP)'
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
        $script:Root.FindName('dhcp_count').Text | Should -Match '^\d+ baux · Wi-Fi invités · lu (à l''instant|il y a \d+ min) sur '
        (Get-DhcpScopeRead $scope).Problem = 'ne répond pas'
        $script:DhcpPage.ReadVersion++
        Update-DhcpGrid
        $script:Root.FindName('dhcp_count').Text | Should -BeExactly 'Wi-Fi invités'
    }

    It 'Reads the scope chosen once, and shows its leases, how full it is and the counts' {
        Enter-DhcpPage
        Wait-DhcpPage
        @(Get-RowName).Count | Should -Be 17
        $script:Root.FindName('dhcp_mode_leases').Content | Should -Be 'Baux (17)'
        $script:Root.FindName('dhcp_mode_reservations').Content | Should -Be 'Réservations (1)'
        foreach ($name in 'dhcp_usage', 'dhcp_usage_bar') { $script:Root.FindName($name).Visibility | Should -Be 'Visible' -Because $name }
        $script:Root.FindName('dhcp_usage_text').Text | Should -BeExactly '16 sur 190 utilisées'
        $script:Root.FindName('dhcp_usage_free').Text | Should -BeExactly '174 libres'
        $subtitle = $script:Root.FindName('dhcp_subtitle')
        $subtitle.ToolTip | Should -BeExactly $subtitle.Text -Because 'trimmed in a narrow window'
        # The scope is read from the first of the pair to have answered with its scopes, which isn't always DHCP-01: on a busy
        # machine DHCP-02's list may come first. The count says the one the rows came from, and the read says it too.
        $read = Get-DhcpScopeRead (Get-DhcpSelectedScope)
        $from = if ($read.PSObject.Properties['From']) { $read.From } else { $read.Server }
        $from | Should -BeIn 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        Update-DhcpCount $script:DhcpPage.Leases $read.ReadAt.AddMinutes(5)
        $script:Root.FindName('dhcp_count').Text | Should -BeExactly "17 baux · Postes · lu il y a 5 min sur $(Get-DhcpShortName $from)"
        @($script:DhcpPage.Leases.Rows | Where-Object { $_.Name -eq 'ORD-01' })[0].IPAddress | Should -Be '10.0.1.11'
    }

    It 'Asks AD nothing about the rows: not for a scope, Baux, Réservations, a search nor Actualiser' {
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'ad-calls.log'
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpMode 'Reservations'
        Set-DhcpMode 'Leases'
        Set-TestSearch '10.0.2.23'
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows | ForEach-Object IPAddress) | Should -Contain '10.0.2.23'
        Invoke-DhcpRefresh
        Wait-DhcpPage
        $calls = @(if (Test-Path $env:REPERE_FAKEAD_LOG) { Get-Content $env:REPERE_FAKEAD_LOG | ConvertFrom-Json | Where-Object Command -EQ 'Get-ADComputer' })
        $calls.Count | Should -Be 0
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

    It 'Shows the scope that is off without figures nor bar, and says so' {
        Enter-DhcpPage
        Wait-DhcpPage
        $off = @($script:DhcpPage.Groups | ForEach-Object { $_.Scopes } | Where-Object { -not $_.Active })[0]
        Select-DhcpScope (Get-DhcpScopeKey $off)
        Wait-DhcpPage
        foreach ($name in 'dhcp_usage', 'dhcp_usage_bar') { $script:Root.FindName($name).Visibility | Should -Be 'Collapsed' -Because $name }
        # In the rail, « inactive » takes the percent's place and there is no bar.
        $button = @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { $_.Children } | Where-Object { $_ -is [System.Windows.Controls.Button] -and $_.CommandParameter -eq (Get-DhcpScopeKey $off) })[0]
        $button.FindName('scope_count').Text | Should -BeExactly 'inactive'
        $button.FindName('scope_track').Visibility | Should -Be 'Collapsed'
        $script:Root.FindName('dhcp_empty').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Étendue inactive : elle ne donne pas d''adresses.'
    }

    It 'A full address shows the scope that holds it, whole: its lease is answered above it and selected, and the filter still narrows it' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_filter').Text = 'ord'
        Set-TestSearch '10.0.5.17'
        Wait-DhcpPage
        $script:DhcpPage.Selected | Should -Be 'dhcp-01.demo.local|10.0.4.0'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Wi-Fi invités'
        $script:Root.FindName('dhcp_subtitle').Text | Should -Match '^10\.0\.4\.0/22 · ' -Because 'the subnet goes to 10.0.7.255'
        Get-RailShown | Should -Be 'DHCP-01 ⇄ DHCP-02', '  Wi-Fi invités'
        # The whole scope: the search is the rail's, and the filter was for the scope before.
        $script:Root.FindName('dhcp_filter').Text | Should -Be ''
        @($script:DhcpPage.Leases.View).Count | Should -BeGreaterThan 900
        $script:Root.FindName('dhcp_answer').Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_answer_title').Text | Should -BeLike '10.0.5.17 : *'
        @($script:Root.FindName('dhcp_grid').SelectedItems | ForEach-Object IPAddress) | Should -Be '10.0.5.17'
        $grid = $script:Root.FindName('dhcp_grid')
        @($grid.Columns | Where-Object { [string]$_.Header -in 'Serveur', 'Étendue' } | ForEach-Object Visibility) | Should -Be 'Collapsed', 'Collapsed'
        # The server that couldn't be read may have the subnet too: it's named, as its block is hidden.
        $note = $script:Root.FindName('dhcp_find_note')
        $note.Visibility | Should -Be 'Visible'
        $note.Text | Should -BeExactly 'DHCP-03 n''a pas pu être lu.'
        $script:Root.FindName('dhcp_filter').Text = '10.0.5.17'
        @($script:DhcpPage.Leases.View | ForEach-Object IPAddress) | Should -Be '10.0.5.17'
    }

    It 'A scope''s name, its prefix or a server narrows the rail, and leaves the scope shown' {
        Enter-DhcpPage
        Wait-DhcpPage
        $all = @(Get-RailShown)
        $all.Count | Should -Be 9 -Because 'three servers and six scopes'
        Set-TestSearch 'postes'
        Get-RailShown | Should -Be 'DHCP-01 ⇄ DHCP-02', '  Postes', 'DHCP-NORD', '  Nord – Postes'
        Set-TestSearch '10.0.8'
        Get-RailShown | Should -Be 'DHCP-01 ⇄ DHCP-02', '  Imprimantes'
        Set-TestSearch 'dhcp-nord'
        Get-RailShown | Should -Be 'DHCP-NORD', '  Nord – Postes', '  Nord – Wi-Fi'
        Set-TestSearch 'dhcp-03'
        Get-RailShown | Should -Be 'DHCP-03'
        $script:Root.FindName('dhcp_find_note').Visibility | Should -Be 'Collapsed' -Because 'its block, in sight, says why it couldn''t be read'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 17
        Clear-DhcpSearch
        Get-RailShown | Should -Be $all
        $script:Root.FindName('dhcp_find_note').Visibility | Should -Be 'Collapsed'
    }

    It 'Voir dans DHCP, asked before the servers are read, ends on the computer''s lease, and again after another scope was chosen' {
        Enter-DhcpPage
        Set-DhcpMode 'Reservations'
        Show-DhcpSearch '10.0.1.11' 'dhcp-02.demo.local'
        Wait-DhcpPage
        foreach ($again in $false, $true) {
            if ($again) {
                Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
                Wait-DhcpPage
                $script:Root.FindName('dhcp_answer').Visibility | Should -Be 'Collapsed' -Because 'that scope doesn''t hold the address'
                Show-DhcpSearch '10.0.1.11' 'dhcp-02.demo.local'
                Wait-DhcpPage
            }
            $script:DhcpPage.Mode | Should -Be 'Leases'
            $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
            $script:Root.FindName('dhcp_filter').Text | Should -Be ''
            @($script:DhcpPage.Leases.View).Count | Should -Be 17
            @($script:Root.FindName('dhcp_grid').SelectedItems | ForEach-Object Name) | Should -Be 'ORD-01'
            $script:Root.FindName('dhcp_answer_title').Text | Should -BeExactly '10.0.1.11 : ORD-01'
        }
    }

    It 'Times the scope shown as the other pages time a search: « · en N ms », with where the time went in its tooltip' {
        $ms = '[\d\u202F\u00A0 ]+ ms'
        $time = $script:Root.FindName('dhcp_time')
        $help = { param($Target) @([System.Windows.Automation.AutomationProperties]::GetHelpText($Target) -split "`n") }
        Enter-DhcpPage
        Wait-DhcpPage
        $time.Text | Should -Match "^· en $ms$"
        $time.ToolTip | Should -BeOfType [System.Windows.Controls.ToolTip]
        $lines = & $help $time
        $lines[0] | Should -Match "^DHCP-01 ⇄ DHCP-02 : DHCP $ms, étendues : 1, baux : 17$" -Because 'the scope chosen, read after its servers'
        $lines[-1] | Should -Match "^Grille : $ms$"
        $lines.Count | Should -Be 2 -Because 'its group, then the grid'
        # A search that shows no other scope times nothing.
        $before = $script:DhcpPage.Timing
        Set-TestSearch 'nord'
        [object]::ReferenceEquals($before, $script:DhcpPage.Timing) | Should -BeTrue
        # An address: its scope's read is timed. Back to the first scope: it was read already.
        Set-TestSearch '10.0.12.5'
        Wait-DhcpPage
        $time.Text | Should -Match "^· en $ms$"
        (& $help $time)[0] | Should -Match "^DHCP-01 ⇄ DHCP-02 : DHCP $ms, étendues : 1, baux : \d+$"
        Set-TestSearch '10.0.1.11'
        (& $help $time)[0] | Should -Be 'DHCP-01 ⇄ DHCP-02 : DHCP en mémoire, étendues : 1, baux : 17'
        # Réservations: the same scope's time, under its grid, with its rows.
        Set-DhcpMode 'Reservations'
        $reservationsTime = $script:Root.FindName('dhcpr_time')
        $reservationsTime.Text | Should -Match "^· en $ms$"
        $time.Text | Should -Be ''
        (& $help $reservationsTime)[0] | Should -Be 'DHCP-01 ⇄ DHCP-02 : DHCP en mémoire, étendues : 1, réservations : 1'
        # Actualiser times it all again, from the servers' reads.
        $before = $script:DhcpPage.Timing
        Invoke-DhcpRefresh
        $reservationsTime.Text | Should -Be ''
        [object]::ReferenceEquals($before, $script:DhcpPage.Timing) | Should -BeFalse
        Wait-DhcpPage
        $reservationsTime.Text | Should -Match "^· en $ms$"
        (& $help $reservationsTime)[0] | Should -Match "^DHCP-01 ⇄ DHCP-02 : DHCP $ms, étendues : 1, réservations : 1$" -Because 'everything was read again'
    }

    It 'The filter finds a lease by its MAC, however it''s typed, and by its full address, that one only' {
        Enter-DhcpPage
        Wait-DhcpPage
        $filter = $script:Root.FindName('dhcp_filter')
        foreach ($text in '5D:0A:12:01', '0015.5d0a.1201', '00-15-5d-0a-12-01', '10.0.1.11') {
            $filter.Text = $text
            @(Get-RowName) | Should -Be 'ORD-01' -Because "'$text' is ORD-01's"
        }
        $filter.Text = '10.0.1.1'
        @(Get-RowName).Count | Should -Be 0 -Because 'no lease has that address, though 10.0.1.11 and others hold its text'
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Rien ne correspond au filtre.'
        $filter.Text = '10.0.1.18'
        Set-DhcpMode 'Reservations'
        @(Get-RowName 'dhcpr') | Should -Match '^ord-08' -Because 'both grids have the filter'
    }

    It 'An address searched before the servers are read waits for them, says so, and reads no other scope meanwhile' {
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'waiting.log'
        Enter-DhcpPage
        $script:DhcpPage.ListReading | Should -BeTrue
        Set-TestSearch '10.0.2.23'
        $note = $script:Root.FindName('dhcp_find_note')
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Lecture des serveurs…' -Because 'the list is still to come'
        $note.Text | Should -BeExactly 'Lecture des serveurs…'
        # The list in, the servers not yet: not « Aucune étendue… », which isn't known.
        $env:REPERE_FAKEAD_DHCP_DELAY = '1'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while ($watch.Elapsed.TotalSeconds -lt 30 -and $script:DhcpPage.ListReading) { Start-Sleep -Milliseconds 50; Complete-BackgroundRead }
        $script:DhcpPage.ListReading | Should -BeFalse
        Get-DhcpServerCache 'dhcp-01.demo.local' | Should -BeNullOrEmpty
        $note.Text | Should -BeExactly 'Lecture des serveurs…'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Nord – Postes'
        $note.Text | Should -BeExactly 'DHCP-03 n''a pas pu être lu.'
        @($script:DhcpPage.Groups | ForEach-Object { $_.Scopes } | Where-Object { Get-DhcpScopeRead $_ } | ForEach-Object Name) | Should -Be 'Nord – Postes' -Because 'the pair''s first scope isn''t chosen, and read for nothing, while the address''s may still come'
        @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG | Where-Object { $_ -like '* -IPAddress *' }) | Should -Be 'Get-DhcpServerv4Lease -ComputerName dhcp-nord.nord.demo.local -IPAddress 10.0.2.23' -Because 'the address is asked on its own, once'
        $script:Root.FindName('dhcp_answer_title').Text | Should -BeLike '10.0.2.23 : *'
    }

    It 'Says why the grid is empty when no server checked could be read' {
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-01,dhcp-02,dhcp-03,dhcp-nord'
        Enter-DhcpPage
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Lecture des serveurs…' -Because 'nothing is said to be checked before the list is in'
        Wait-DhcpPage
        $script:DhcpPage.Selected | Should -BeNullOrEmpty
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Aucune étendue lisible : la raison est à gauche.'
    }

    It 'A computer''s name finds nothing in the rail, which says so, reads nothing and leaves the scope shown' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'search-calls.log'
        Set-TestSearch 'ord-01'
        Wait-DhcpPage
        Test-Path $env:REPERE_FAKEAD_DHCP_LOG | Should -BeFalse -Because 'no server is asked anything'
        @(Get-RailShown).Count | Should -Be 0 -Because 'ORD-01 is a lease of the scope shown, which the filter finds'
        $note = $script:Root.FindName('dhcp_find_note')
        $note.Visibility | Should -Be 'Visible'
        $note.Text | Should -BeExactly 'Aucune étendue ni aucun serveur ajouté ne contient « ord-01 ». DHCP-03 n''a pas pu être lu.'
        $button = $script:Root.FindName('dhcp_find_filter')
        $button.Visibility | Should -Be 'Visible'
        $script:Root.FindName('dhcp_find_filter_text').Text | Should -BeExactly 'Filtrer Postes sur « ord-01 »'
        [System.Windows.Automation.AutomationProperties]::GetName($button) | Should -BeExactly 'Filtrer Postes sur « ord-01 »'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
        @(Get-RowName).Count | Should -Be 17
        Clear-DhcpSearch
        $script:DhcpPage.Query | Should -Be ''
        $note.Visibility | Should -Be 'Collapsed'
        $button.Visibility | Should -Be 'Collapsed'
        @(Get-RailShown).Count | Should -Be 9
    }

    It 'Takes the button that filters the scope shown away as soon as one of its conditions stops holding' {
        $button = $script:Root.FindName('dhcp_find_filter')
        $label = $script:Root.FindName('dhcp_find_filter_text')
        Enter-DhcpPage
        Set-TestSearch 'ord-01'
        $button.Visibility | Should -Be 'Collapsed' -Because 'the servers are still being read'
        Wait-DhcpPage
        $button.Visibility | Should -Be 'Visible' -Because 'the reads that came in draw it'
        Set-TestSearch 'imprimantes'
        $button.Visibility | Should -Be 'Collapsed' -Because 'the rail finds it'
        Set-TestSearch '192.168.250.7'
        $button.Visibility | Should -Be 'Collapsed' -Because 'a full address'
        Set-TestSearch 'ord-01'
        $button.Visibility | Should -Be 'Visible'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        $button.Visibility | Should -Be 'Collapsed' -Because 'the scope chosen isn''t read yet'
        Wait-DhcpPage
        $label.Text | Should -BeExactly 'Filtrer Wi-Fi invités sur « ord-01 »'
        $button.Visibility | Should -Be 'Visible'
        Select-DhcpScope 'dhcp-nord.nord.demo.local|10.0.22.0'
        Wait-DhcpPage
        $button.Visibility | Should -Be 'Collapsed' -Because 'a scope that is off has no row'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
        $button.Visibility | Should -Be 'Visible'
        # The rows of the grid shown are the ones the filter looks in.
        (Get-DhcpScopeRead (Get-DhcpSelectedScope)).Reservations = @()
        $script:DhcpPage.ReadVersion++
        Set-DhcpMode 'Reservations'
        $button.Visibility | Should -Be 'Collapsed' -Because 'no reservation to filter'
        Set-DhcpMode 'Leases'
        $button.Visibility | Should -Be 'Visible'
        Clear-DhcpCache 'dhcp-nord.nord.demo.local'
        Update-DhcpView
        $button.Visibility | Should -Be 'Collapsed' -Because 'a server is still to be read'
    }

    It 'A click on that button gives the filter the whole text, ends the search as Échap does, takes the keys there and reads nothing' {
        $button = $script:Root.FindName('dhcp_find_filter')
        $filter = $script:Root.FindName('dhcp_filter')
        Enter-DhcpPage
        Wait-DhcpPage
        Switch-DhcpFold 'dhcp-nord.nord.demo.local'
        $rail = @(Get-RailShown)
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
        # The page is in no window, so no control has the keyboard: Focus() then only marks the one asked for as its focus
        # scope's, when none is marked.
        $focusScope = [System.Windows.Input.FocusManager]::GetFocusScope($filter)
        $long = 'poste-{0}_' + 'z' * 60
        foreach ($typed in '  ord-01  ', $long) {
            Set-TestSearch $typed
            $button.Visibility | Should -Be 'Visible'
            [System.Windows.Input.FocusManager]::SetFocusedElement($focusScope, $null)
            $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
            $filter.Text | Should -BeExactly $typed.Trim()
            [object]::ReferenceEquals([System.Windows.Input.FocusManager]::GetFocusedElement($focusScope), $filter) | Should -BeTrue -Because 'the keys go to the filter box'
            $script:Root.FindName('dhcp_query').Text | Should -Be ''
            $script:DhcpPage.Query | Should -Be ''
            $button.Visibility | Should -Be 'Collapsed'
            $script:Root.FindName('dhcp_find_note').Visibility | Should -Be 'Collapsed'
            Get-RailShown | Should -Be $rail -Because 'the rail is back, with the server folded before the search'
            if ($typed -ne $long) { @(Get-RowName) | Should -Be 'ORD-01' }
        }
        [System.Windows.Input.FocusManager]::SetFocusedElement($focusScope, $null)
        Wait-DhcpPage
        Test-Path $env:REPERE_FAKEAD_DHCP_LOG | Should -BeFalse -Because 'no server is asked anything'
    }

    It 'Wraps that button within the rail at its narrowest, whatever the scope is called' {
        Enter-DhcpPage
        Wait-DhcpPage
        $scope = Get-DhcpSelectedScope
        $scope.Name = ConvertTo-DhcpShownName ("{0} _a`r`n{" + 'W' * 300)
        $script:DhcpPage.ReadVersion++
        Update-DhcpView
        Set-TestSearch ('@' * 60)
        $button = $script:Root.FindName('dhcp_find_filter')
        $label = $script:Root.FindName('dhcp_find_filter_text')
        $button.Visibility | Should -Be 'Visible'
        [System.Windows.Automation.AutomationProperties]::GetName($button) | Should -BeExactly $label.Text
        $column = $script:Root.FindName('dhcp_rail_column')
        $getRight = { param($control) $control.TransformToAncestor($script:Root).Transform([System.Windows.Point]::new($control.ActualWidth, 0)).X }
        try {
            $column.Width = [System.Windows.GridLength]::new($script:DhcpRailSize.Least)
            # The widest padding a button has (Aérée), which the theme gives and these tests don't load.
            $script:Root.Resources['R.ButtonPadding'] = [System.Windows.Thickness]::new(12, 9, 12, 9)
            $size = [System.Windows.Size]::new(1122 - 32, 700)
            $script:Root.Measure($size)
            $script:Root.Arrange([System.Windows.Rect]::new($size))
            $script:Root.UpdateLayout()
            $column.ActualWidth | Should -Be $script:DhcpRailSize.Least
            & $getRight $button | Should -BeLessOrEqual ((& $getRight $script:Root.FindName('dhcp_rail')) + 1)
            & $getRight $label | Should -BeLessOrEqual (& $getRight $button)
            $label.ActualHeight | Should -BeGreaterThan 40 -Because 'the text wraps on several lines'
            $button.ActualHeight | Should -BeGreaterThan $label.ActualHeight -Because 'it grows with its text'
        }
        finally {
            $script:Root.Resources.Remove('R.ButtonPadding')
            $column.Width = [System.Windows.GridLength]::new($script:DhcpRailSize.Default)
        }
    }

    It 'Says first in the subtitle, which a narrow window trims at its end, the state of the failover when it isn''t Normal' -ForEach @(
        @{ State = 'Normal'; Said = '' }
        @{ State = 'CommunicationInterrupted'; Said = 'basculement : communication interrompue · ' }
        @{ State = 'PartnerDown'; Said = 'basculement : partenaire arrêté · ' }
        @{ State = 'PotentialConflict'; Said = 'basculement : conflit possible · ' }
        @{ State = 'RecoverWait'; Said = 'basculement : RecoverWait · ' }
    ) {
        $env:REPERE_FAKEAD_DHCP_FAILOVER = $State
        Enter-DhcpPage
        Wait-DhcpPage
        $subtitle = $script:Root.FindName('dhcp_subtitle')
        $subtitle.Text | Should -Match "^${Said}10\.0\.1\.0/24 · .+ · bail : 8 jours · DHCP-01 ⇄ DHCP-02 · Ordinateurs du siège$"
        $subtitle.ToolTip | Should -BeExactly $subtitle.Text
        # A scope of a server without failover says nothing of it.
        Select-DhcpScope 'dhcp-nord.nord.demo.local|10.0.2.0'
        Wait-DhcpPage
        $subtitle.Text | Should -Match '^10\.0\.2\.0/24 · .+ · DHCP-NORD · Ordinateurs de Nord$'
    }

    It 'Clicking a scope during a search shows it without the filter, and keeps the search' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-TestSearch 'wi-fi'
        $script:Root.FindName('dhcp_filter').Text = 'xyz'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        Wait-DhcpPage
        $script:DhcpPage.Selected | Should -Be 'dhcp-01.demo.local|10.0.4.0'
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Wi-Fi invités'
        $script:Root.FindName('dhcp_filter').Text | Should -Be ''
        $script:Root.FindName('dhcp_query').Text | Should -Be 'wi-fi'
        Get-RailShown | Should -Be 'DHCP-01 ⇄ DHCP-02', '  Wi-Fi invités', 'DHCP-NORD', '  Nord – Wi-Fi'
    }

    It 'After Actualiser, a scope chosen since an address was searched is still the one shown' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-TestSearch '10.0.12.5'
        Wait-DhcpPage
        Clear-DhcpSearch
        Set-TestSearch '10.0.1.11'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
        Wait-DhcpPage
        Invoke-DhcpRefresh
        Wait-DhcpPage
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Imprimantes'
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
        $script:Root.FindName('dhcp_servers').Visibility | Should -Be 'Visible' -Because 'every server is added: they can be removed'
        Remove-TestServer 'DHCP-01 ⇄ DHCP-02'
        Get-RailScope | Should -Not -Contain 'Wi-Fi invités'
        Get-RailScope | Should -Contain 'Nord – Postes'
        Get-RailLabel | Should -Be 'DHCP-03', 'DHCP-NORD'
        Get-DhcpServerChoice | Should -Be 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local'
        $script:DhcpPage.Selected | Should -Be 'dhcp-nord.nord.demo.local|10.0.2.0' -Because 'the scope chosen went with its group'
        # The list offers it back, after those still in the rail, the pair as one entry: it was read.
        @(Get-DhcpPickGroup | ForEach-Object Label) | Should -Be 'DHCP-03', 'DHCP-NORD', 'DHCP-01 ⇄ DHCP-02'
        @(Get-DhcpPickGroup | ForEach-Object Added) | Should -Be $true, $true, $false
        Wait-DhcpPage
        Set-TestSearch '10.0.1.11'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_find_note').Text | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 10.0.1.11. DHCP-03 n''a pas pu être lu.'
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
        Remove-TestServer 'DHCP-03'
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

    It 'After F5, the first server back does not get the keys of a scope still to come: Espace would fold it' {
        Enter-DhcpPage
        Wait-DhcpPage
        $panel = $script:Root.FindName('dhcp_rail')
        $here = [System.Windows.Automation.AutomationProperties]::GetAutomationId($script:DhcpPage.RailItems['dhcp-01.demo.local|10.0.4.0'])
        $gone = @{ Id = 'dhcp_scope_gone'; Block = 0 }
        Find-DhcpRailElement $panel $gone -Same | Should -BeNullOrEmpty
        [System.Windows.Automation.AutomationProperties]::GetAutomationId((Find-DhcpRailElement $panel @{ Id = $here; Block = 2 } -Same)) | Should -BeExactly $here
        [System.Windows.Automation.AutomationProperties]::GetAutomationId((Find-DhcpRailElement $panel $gone)) | Should -BeLike 'dhcp_server_*'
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
        Remove-TestServer 'DHCP-01 ⇄ DHCP-02'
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
        Remove-TestServer 'DHCP-01 ⇄ DHCP-02'
        Wait-DhcpPage
        Set-DhcpPick @(Get-DhcpPickGroup | Where-Object { -not $_.Added })
        Get-DhcpServerChoice | Should -Be 'dhcp-03.demo.local', 'dhcp-nord.nord.demo.local', 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        Get-RailScope | Should -Contain 'Wi-Fi invités'
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0 -Because 'it is in the cache'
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
        @(Get-DhcpPickGroup | Where-Object { -not $_.Added } | ForEach-Object Label) | Should -Be 'DHCP-NORD'
    }

    It 'With none added, reads no server: the rail has only Ajouter ou retirer des serveurs…, which offers each of them' {
        $null = Save-DhcpServerChoice @()
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
        Enter-DhcpPage
        Wait-DhcpPage
        $calls = if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw } else { '' }
        $calls | Should -Not -Match 'Get-DhcpServerv4' -Because 'only AD''s list was read'
        @(Get-RailLabel).Count | Should -Be 0
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Aucun serveur ajouté : ajoutez-en un à gauche.'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Be 'Aucun serveur ajouté'
        $script:Root.FindName('dhcp_servers').Visibility | Should -Be 'Visible'
        # A pair never read is two entries: nothing says yet that they're one.
        @(Get-DhcpPickGroup | ForEach-Object Label) | Should -Be 'DHCP-01', 'DHCP-02', 'DHCP-03', 'DHCP-NORD'
    }

    It 'Ajouter ou retirer des serveurs…: what''s ticked stays so while the filter hides it, and Appliquer adds it' {
        $null = Save-DhcpServerChoice @()
        Enter-DhcpPage
        Wait-DhcpPage
        $pick = New-DhcpPick @(Get-DhcpPickGroup)
        $box = $pick.Content.FindName('dhcp_servers_filter')
        $box.Tag | Should -BeExactly 'Filtrer les serveurs' -Because 'Text.Bare shows the Tag as the placeholder'
        $box.Text = 'nord'
        @($pick.List.Items | ForEach-Object Name) | Should -Be 'DHCP-NORD' -Because 'typing filters'
        $box.Text = ''
        @($pick.List.Items).Count | Should -Be 4
        @($pick.List.Items | ForEach-Object Details) | Should -Be 'demo.local', 'demo.local', 'demo.local', 'nord.demo.local'
        $null = $pick.List.SelectedItems.Add($pick.List.Items[0])
        Set-DhcpPickFilter $pick 'NORD'
        @($pick.List.Items | ForEach-Object Name) | Should -Be 'DHCP-NORD'
        @($pick.Picked | ForEach-Object Name) | Should -Be 'DHCP-01' -Because 'hidden by the filter, it''s still ticked'
        $null = $pick.List.SelectedItems.Add($pick.List.Items[0])
        Set-DhcpPickFilter $pick 'dhcp-02.demo'
        @($pick.List.Items | ForEach-Object Name) | Should -Be 'DHCP-02' -Because 'a server''s DNS name is searched too'
        Set-DhcpPickFilter $pick ''
        @($pick.List.SelectedItems | ForEach-Object Name | Sort-Object) | Should -Be 'DHCP-01', 'DHCP-NORD' -Because 'they show ticked again'
        $null = $pick.List.SelectedItems.Remove($pick.List.Items[0])
        @($pick.Picked | ForEach-Object Name) | Should -Be 'DHCP-NORD'
        Save-DhcpPick $pick
        Wait-DhcpPage
        Get-DhcpServerChoice | Should -Be 'dhcp-nord.nord.demo.local'
        Get-RailLabel | Should -Be 'DHCP-NORD'
        Get-RailScope | Should -Contain 'Nord – Postes'
    }

    It 'Ajouter ou retirer des serveurs…: those in the rail come first, ticked; one unticked goes, one ticked comes, and the others stay as they are' {
        # One kept that AD no longer lists: it isn't in the list, so nothing there removes it.
        $kept = @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local', 'dhcp-parti.demo.local')
        $null = Save-DhcpServerChoice $kept
        Enter-DhcpPage
        Wait-DhcpPage
        $pick = New-DhcpPick @(Get-DhcpPickGroup)
        @($pick.List.Items | ForEach-Object Name) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03', 'DHCP-NORD'
        @($pick.Picked | ForEach-Object Name) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03'
        Mock Set-DhcpChoice {}
        Save-DhcpPick $pick
        Should -Invoke Set-DhcpChoice -Times 0 -Exactly
        # Filtered, those hidden stay ticked: they aren't removed for it.
        Set-DhcpPickFilter $pick 'nord'
        $null = $pick.List.SelectedItems.Add($pick.List.Items[0])
        Set-DhcpPickFilter $pick ''
        $null = $pick.List.SelectedItems.Remove($pick.List.Items[0])
        $script:chosen = $null
        Mock Set-DhcpChoice { $script:chosen = $Saved }
        Save-DhcpPick $pick
        Should -Invoke Set-DhcpChoice -Times 1 -Exactly
        $script:chosen | Should -Be 'dhcp-03.demo.local', 'dhcp-parti.demo.local', 'dhcp-nord.nord.demo.local'
    }

    It 'Every server can be unticked, and a pair known since the list opened goes whole' {
        $null = Save-DhcpServerChoice @('dhcp-01.demo.local', 'dhcp-02.demo.local')
        Enter-DhcpPage
        Wait-DhcpPage
        # The entry as it was before the pair was read.
        Set-DhcpPick @() @([pscustomobject]@{ Label = 'DHCP-02'; Servers = @('dhcp-02.demo.local'); Added = $true })
        @(Get-DhcpServerChoice).Count | Should -Be 0
        @(Get-RailLabel).Count | Should -Be 0
    }

    It 'Folds a server''s scopes by its header, for the next time too, and still reads it' {
        Enter-DhcpPage
        Wait-DhcpPage
        $block = $script:Root.FindName('dhcp_rail').Children[0]
        $fold = $block.Children[0].FindName('server_fold')
        $chosen = $script:DhcpPage.Selected
        $click = { $fold.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)) }
        $fold.IsChecked | Should -BeTrue
        & $click
        $fold.IsChecked | Should -BeFalse
        $block.Children[0].FindName('server_chevron').RenderTransform.Angle | Should -Be -90
        @(Get-RailShown) | Should -Be 'DHCP-01 ⇄ DHCP-02', 'DHCP-03', 'DHCP-NORD', '  Nord – Postes', '  Nord – Wi-Fi'
        $script:DhcpPage.Selected | Should -Be $chosen -Because 'the scope shown on the right stays'
        [object]::ReferenceEquals($script:Root.FindName('dhcp_rail').Children[0], $block) | Should -BeTrue -Because 'nothing is built again'
        @((Get-Content -LiteralPath $script:AppearancePath -Raw | ConvertFrom-Json).FoldedDhcpServers) | Should -Be 'dhcp-01.demo.local', 'dhcp-02.demo.local'
        # It stays so through Actualiser, which reads it again.
        $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive 'folded-calls.log'
        Invoke-DhcpRefresh
        Wait-DhcpPage
        Get-Content $env:REPERE_FAKEAD_DHCP_LOG -Raw | Should -Match 'dhcp-01'
        @(Get-RailShown) | Should -Not -Contain '  Wi-Fi invités'
        # A search opens it, a fold made meanwhile is the search's, and its end brings the others back.
        Set-TestSearch 'invités'
        @(Get-RailShown) | Should -Be 'DHCP-01 ⇄ DHCP-02', '  Wi-Fi invités'
        $group = @($script:DhcpPage.Groups)[0].Id
        Switch-DhcpFold $group
        @(Get-RailShown) | Should -Be 'DHCP-01 ⇄ DHCP-02'
        Set-TestSearch 'wi-fi'
        @(Get-RailShown) | Should -Contain '  Wi-Fi invités' -Because 'another search opens it again'
        Clear-DhcpSearch
        @(Get-RailShown) | Should -Not -Contain '  Wi-Fi invités'
        Switch-DhcpFold $group
        @(Get-RailShown) | Should -Contain '  Wi-Fi invités'
        @($script:Appearance.FoldedDhcpServers).Count | Should -Be 0
    }

    It 'With a server folded, starts on the first scope of another; with all of them folded, on the first of all' {
        $script:Appearance.FoldedDhcpServers = @('dhcp-02.demo.local')
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpPage.Selected | Should -Be 'dhcp-nord.nord.demo.local|10.0.2.0'
        $script:Appearance.FoldedDhcpServers = @('dhcp-02.demo.local', 'dhcp-nord.nord.demo.local')
        Get-DhcpDefaultScope | Should -Be 'dhcp-01.demo.local|10.0.1.0'
        # One removed then added again comes back unfolded.
        Remove-TestServer 'DHCP-NORD'
        $script:Appearance.FoldedDhcpServers | Should -Be 'dhcp-02.demo.local'
    }

    It 'A server with no scope has nothing to fold: its header does nothing' {
        Enter-DhcpPage
        Wait-DhcpPage
        $header = $script:Root.FindName('dhcp_rail').Children[1].Children[0]
        $header.FindName('server_chevron').Visibility | Should -Be 'Hidden'
        $fold = $header.FindName('server_fold')
        $fold.IsChecked = $false
        Switch-DhcpFold $fold.CommandParameter
        $fold.IsChecked | Should -BeTrue
        @($script:Appearance.FoldedDhcpServers).Count | Should -Be 0
    }

    It 'A server added brings its failover partner once the pair is known: one entry, read and removed together' {
        $null = Save-DhcpServerChoice @('dhcp-02.demo.local')
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpPage.Added | Should -Contain 'dhcp-01.demo.local'
        Get-RailLabel | Should -Be 'DHCP-01 ⇄ DHCP-02'
        Get-DhcpServerChoice | Should -Be 'dhcp-02.demo.local' -Because 'the partner is read with it, not saved'
        @(Get-DhcpPickGroup | Where-Object { -not $_.Added } | ForEach-Object Label) | Should -Be 'DHCP-03', 'DHCP-NORD'
        Remove-TestServer 'DHCP-01 ⇄ DHCP-02'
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
        $script:Root.FindName('dhcp_servers').Visibility | Should -Be 'Collapsed'
        Get-RailScope | Should -Contain 'Wi-Fi invités'
    }

    It 'Ouvrir l''ordinateur looks up the computer of the row selected, that one only, and opens it' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'ad-open.log'
        $grid = $script:Root.FindName('dhcp_grid')
        $rows = $script:DhcpPage.Leases.Rows
        $grid.SelectedItem = @($rows | Where-Object { $_.Name -eq 'ORD-01' })[0]
        foreach ($name in 'dhcp_open', 'dhcp_menu_open') { $script:Root.FindName($name).IsEnabled | Should -BeTrue -Because $name }
        Open-DhcpComputer
        # Asked again before AD has answered (a double-click, then the button): one lookup, one window.
        Open-DhcpComputer
        $script:Opened.Count | Should -Be 0 -Because 'the window stays usable while AD is asked'
        Wait-DhcpPage
        $script:Opened.Count | Should -Be 1
        $script:Opened[0].DistinguishedName | Should -BeExactly 'CN=ORD-01,OU=Postes,DC=demo,DC=local'
        $calls = @(Get-Content $env:REPERE_FAKEAD_LOG | ConvertFrom-Json | Where-Object Command -EQ 'Get-ADComputer')
        $calls.Count | Should -Be 1
        $calls[0].Filter | Should -BeExactly 'Name -eq ''ord-01'' -or SamAccountName -eq ''ord-01$'''
        # Without a name, or with several rows or none: nothing to look up.
        $grid.SelectedItem = @($rows | Where-Object { -not $_.LookupName })[0]
        $script:Root.FindName('dhcp_open').IsEnabled | Should -BeFalse
        Open-DhcpComputer
        $grid.SelectedItems.Clear()
        $script:Root.FindName('dhcp_selection').Text | Should -Be 'Clic droit sur une ligne : toutes les actions'
        foreach ($row in $rows[0..1]) { $null = $grid.SelectedItems.Add($row) }
        $script:Root.FindName('dhcp_open').IsEnabled | Should -BeFalse
        Open-DhcpComputer
        Wait-DhcpPage
        $script:Opened.Count | Should -Be 1
    }

    It 'Ouvrir l''ordinateur says so when AD has no computer of that name, and why when AD can''t be asked' {
        Enter-DhcpPage
        Wait-DhcpPage
        $grid = $script:Root.FindName('dhcp_grid')
        $row = @($script:DhcpPage.Leases.Rows | Where-Object { $_.Name -eq 'ORD-01' })[0]
        $row.Name = 'LAPTOP-3F9K2'
        $row.LookupName = 'laptop-3f9k2.demo.local'
        $grid.SelectedItem = $row
        Open-DhcpComputer
        Wait-DhcpPage
        $script:Notices[-1] | Should -BeExactly '✖ LAPTOP-3F9K2 : aucun ordinateur de ce nom dans l''AD'
        $row.Name = 'ORD-01'
        $row.LookupName = 'ord-01.demo.local'
        $env:REPERE_FAKEAD_UNREACHABLE = 'demo.local'
        try {
            Open-DhcpComputer
            Wait-DhcpPage
        }
        finally { Remove-Item Env:\REPERE_FAKEAD_UNREACHABLE -ErrorAction Ignore }
        $script:Notices[-1] | Should -Match '^Ouvrir l''ordinateur \| ✖ ORD-01 : .+'
        $script:Notices[-1] | Should -Not -Match 'aucun ordinateur' -Because 'AD didn''t say it has none'
        $script:Opened.Count | Should -Be 0
        Open-DhcpComputer
        Wait-DhcpPage
        $script:Opened.Count | Should -Be 1
    }

    It 'Copies the address, the MAC and the name of the rows selected, one a line, and says so' {
        # Not the real clipboard: another program may hold it, or copy in between (3 runs in 60 failed for it).
        Mock Set-ClipboardText { $script:Copied = $Text; $true }
        Enter-DhcpPage
        Wait-DhcpPage
        $grid = $script:Root.FindName('dhcp_grid')
        $rows = @($script:DhcpPage.Leases.Rows | Select-Object -First 2)
        $grid.SelectedItem = $rows[0]
        Copy-DhcpText 'IPAddress'
        $script:Copied | Should -Be $rows[0].IPAddress
        $script:Notices[-1] | Should -Be "✔ $($rows[0].IPAddress)"
        $grid.SelectedItems.Add($rows[1])
        Copy-DhcpText 'MAC'
        @($script:Copied -split [Environment]::NewLine) | Should -Be $rows[0].MAC, $rows[1].MAC
        $script:Notices[-1] | Should -Be '✔ 2 adresses MAC copiées'
        $script:Root.FindName('dhcp_selection').Text | Should -Be '2 lignes sélectionnées'
        Copy-PageRow $script:DhcpPage.Leases
        @($script:Copied -split [Environment]::NewLine).Count | Should -Be 2
    }

    It 'Copies a name Excel would take for a formula behind an apostrophe, as Exporter writes it' {
        # Not the real clipboard: another program may hold it, or copy in between (3 runs in 60 failed for it).
        Mock Set-ClipboardText { $script:Copied = $Text; $true }
        Enter-DhcpPage
        Wait-DhcpPage
        $grid = $script:Root.FindName('dhcp_grid')
        $row = @($script:DhcpPage.Leases.Rows | Where-Object { $_.Name } | Select-Object -First 1)[0]
        $row.Name = '=HYPERLINK("http://exemple.test","ORD-01")'
        $grid.SelectedItem = $row
        Copy-DhcpText 'Name'
        $script:Copied | Should -BeExactly '''=HYPERLINK("http://exemple.test","ORD-01")'
        Copy-DhcpText 'IPAddress'
        $script:Copied | Should -BeExactly $row.IPAddress
        # A value with a line break is one line: its second line would be a cell of its own, and a formula.
        $row.MAC = "AB`r`n=cmd|' /C calc'!A0"
        Copy-DhcpText 'MAC'
        @($script:Copied -split [Environment]::NewLine) | Should -BeExactly "AB =cmd|' /C calc'!A0"
        $row.MAC = "`r`n=1+1"
        Copy-DhcpText 'MAC'
        @($script:Copied -split [Environment]::NewLine) | Should -BeExactly ' =1+1' -Because 'a leading space: Excel takes it as text'
    }

    It 'Copies many rows as it would each of them, in their order, without the ones that have none' {
        $names = 'ORD-01', '', $null, '=1+1', "a`r`n=2+2", "`tb`t`tc  `n d", '-3', '@x', "`r`n+4", '  e  ', "'f", 'ORD-01', 'é à', '+', "g`n"
        $rows = @(foreach ($i in 1..40) { foreach ($name in $names) { [pscustomobject]@{ IPAddress = "10.0.1.$i"; Name = $name; MAC = '' } } })
        Mock Get-DhcpPageSelection { , $script:CopyRows }
        Mock Set-ClipboardText { $script:Copied = $Text; $true }
        $script:CopyRows = $rows
        Copy-DhcpText 'Name'
        $expected = foreach ($row in $rows) { if ("$($row.Name)") { (Protect-SpreadsheetText @("$($row.Name)" -replace '\s*[\r\n\t]+\s*', ' '))[0] } }
        $script:Copied | Should -BeExactly (@($expected) -join [Environment]::NewLine)
        $script:Notices[-1] | Should -BeLike "*✔ $(40 * 13) noms copiés*"
        # One row: the notice says it as it is. None with a MAC: nothing is copied.
        $script:CopyRows = @($rows[3])
        Copy-DhcpText 'Name'
        $script:Copied | Should -BeExactly "'=1+1"
        $script:Notices[-1] | Should -BeLike '*✔ =1+1*'
        Copy-DhcpText 'MAC'
        Should -Invoke Set-ClipboardText -Times 2 -Exactly
    }

    It 'Says « Copie impossible » when another program holds the clipboard: an address, a row' {
        function Show-ActionNotice([string]$Title, [string]$Text) { $script:Notices.Add("$Title : $Text") }
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.FindName('dhcp_grid').SelectedItem = @($script:DhcpPage.Leases.Rows)[0]
        $script:Notices.Clear()
        Mock Set-ClipboardText { $false }
        Copy-DhcpText 'IPAddress'
        Copy-PageRow $script:DhcpPage.Leases
        $script:Notices | Should -BeExactly (@('Copie impossible : ✖ le presse-papiers est occupé par un autre programme') * 2)
    }

    It 'Says how many rows are selected as their count is said, thousands apart, in French and in English' {
        $script:CopyRows = [object[]]::new(65000)
        $script:CopyRows[0] = [pscustomobject]@{ IPAddress = '10.0.1.11' }
        Mock Get-DhcpPageSelection { , $script:CopyRows }
        Update-DhcpAction
        $text = $script:Root.FindName('dhcp_selection').Text
        $text | Should -BeExactly (Format-DhcpCount 65000 '' '{0} lignes sélectionnées')
        $text | Should -Match '^65\s000 lignes sélectionnées$'
        [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', (Read-TextTable (Join-Path $script:RepereSource 'Language.en.psd1')))
        try {
            Update-DhcpAction
            $script:Root.FindName('dhcp_selection').Text | Should -BeExactly '65,000 rows selected'
        }
        finally { [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null) }
    }

    It 'Exports what is shown, named after the scope, with the address as shown' {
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
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Match '^Lu (à l''instant|il y a \d+ min)$'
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
        $script:Root.FindName('dhcp_count').Text | Should -Match '^\d+ baux · Imprimantes · lu (à l''instant|il y a \d+ min) sur DHCP-02$'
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

    It 'Says AD''s entries without a FQDN in a note under the rail and in Ajouter ou retirer des serveurs…, and never asks them' {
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
        # Ajouter ou retirer des serveurs… says them under its list, where a server that's missing is looked for.
        Remove-TestServer 'DHCP-03'
        $pick = New-DhcpPick @(Get-DhcpPickGroup) $script:DhcpPage.NoFqdn
        $pick.Content.FindName('dhcp_servers_nofqdn').Visibility | Should -Be 'Visible'
        $pick.Content.FindName('dhcp_servers_nofqdn_note').Text | Should -BeExactly $note.Text
        (New-DhcpPick @(Get-DhcpPickGroup)).Content.FindName('dhcp_servers_nofqdn').Visibility | Should -Be 'Collapsed'
        $script:DhcpPage.NoFqdn = @()
        Update-DhcpView
        $panel.Visibility | Should -Be 'Collapsed'
    }

    It 'Fits in the narrowest window in the three modes: the buttons and the figures end within the page, none cut at its right edge' {
        $env:REPERE_FAKEAD_DHCP_LEASES = '65000'
        Enter-DhcpPage
        Wait-DhcpPage
        # Get-MainMinWidth's, without the Domaine list, less the page's margins, which come from the theme, not loaded here.
        $width = 1122 - 32
        $getRight = { param($control) $control.TransformToAncestor($script:Root).Transform([System.Windows.Point]::new($control.ActualWidth, 0)).X }
        # Postes, then a large site's scope, whose figures and counts are the longest.
        foreach ($key in $script:DhcpPage.Selected, 'dhcp-nord.nord.demo.local|172.21.0.0') {
            Select-DhcpScope $key
            Wait-DhcpPage
            $script:Root.Measure([System.Windows.Size]::new($width, 700))
            $script:Root.Arrange([System.Windows.Rect]::new(0, 0, $width, 700))
            $script:Root.UpdateLayout()
            $edge = & $getRight $script:Root.FindName('dhcp_empty').Parent
            foreach ($id in 'dhcp_filter', 'dhcp_column_filters', 'dhcp_refresh_scope', 'dhcp_open', 'dhcp_copy', 'dhcp_usage') {
                $control = $script:Root.FindName($id)
                $control.ActualWidth | Should -BeGreaterThan 30 -Because "$id shows, $key"
                & $getRight $control | Should -BeLessOrEqual ($edge + 1) -Because "$id ends where the grid does, or before, $key"
            }
            $script:Root.FindName('dhcp_title').ActualWidth | Should -BeGreaterOrEqual 120 -Because "the scope's name keeps its room, $key"
            $script:Root.FindName('dhcp_filter').ActualWidth | Should -BeGreaterThan 150 -Because "its placeholder shows whole, $key"
        }
        # Réservations has the filter box too; Adresses has the map in place of it, its line and its button.
        foreach ($case in @(
                @{ Mode = 'Reservations'; Scope = 'dhcp-01.demo.local|10.0.1.0'; Shown = 'dhcp_filter', 'dhcpr_column_filters', 'dhcpr_columns' }
                @{ Mode = 'Addresses'; Scope = 'dhcp-01.demo.local|10.0.1.0'; Shown = 'dhcp_map_free', 'dhcp_map_cells', 'dhcp_map_legend' }
                @{ Mode = 'Addresses'; Scope = 'dhcp-01.demo.local|10.0.4.0'; Shown = 'dhcp_map_free', 'dhcp_map_cells', 'dhcp_map_legend' })) {
            Set-DhcpMode $case.Mode
            Select-DhcpScope $case.Scope
            Wait-DhcpPage
            $script:Root.Measure([System.Windows.Size]::new($width, 700))
            $script:Root.Arrange([System.Windows.Rect]::new(0, 0, $width, 700))
            $script:Root.UpdateLayout()
            $edge = & $getRight $script:Root.FindName('dhcp_empty').Parent
            foreach ($id in @($case.Shown) + 'dhcp_mode_addresses', 'dhcp_refresh_scope', 'dhcp_open', 'dhcp_copy', 'dhcp_usage') {
                $control = $script:Root.FindName($id)
                $control.ActualWidth | Should -BeGreaterThan 30 -Because "$id shows, $($case.Mode)"
                & $getRight $control | Should -BeLessOrEqual ($edge + 1) -Because "$id ends where the grid does, or before, $($case.Mode)"
            }
            if ($case.Mode -eq 'Reservations') { $script:Root.FindName('dhcp_filter').ActualWidth | Should -BeGreaterThan 150 }
            else {
                # Every column of squares in sight, none narrower than what can be clicked.
                $last = $script:Root.FindName('dhcp_map_cells').ItemContainerGenerator.ContainerFromIndex(31)
                $last.ActualWidth | Should -BeGreaterThan 14 -Because $case.Scope
                & $getRight $last | Should -BeLessOrEqual ($edge + 1) -Because $case.Scope
            }
        }
        Set-DhcpMode 'Leases'
        Select-DhcpScope 'dhcp-nord.nord.demo.local|172.21.0.0'
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 65000
        $script:Root.FindName('dhcp_usage_text').Text -replace '\s', '' | Should -Match 'sur65534utilisées$'
        # With the card of an address whose names are as long as a device may give: the line is trimmed, what's under it
        # wraps, and nothing is pushed past the page's edge. Also with the rail as wide as it goes.
        Set-TestSearch '172.21.0.2'
        Wait-DhcpPage
        $scope = Get-DhcpSelectedScope
        @($script:DhcpPage.Leases.Rows | Where-Object IPAddress -EQ '172.21.0.2')[0].Name = 'PORTABLE-' + 'TRES-LONG-' * 25
        $name = $scope.Name
        $rail = $script:Root.FindName('dhcp_rail_column')
        try {
            $scope.Name = 'Grand site, bâtiment principal, ' * 8
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            foreach ($railWidth in 300, 600) {
                $rail.Width = [System.Windows.GridLength]::new($railWidth)
                $script:Root.Measure([System.Windows.Size]::new($width, 700))
                $script:Root.Arrange([System.Windows.Rect]::new(0, 0, $width, 700))
                $script:Root.UpdateLayout()
                $edge = & $getRight $script:Root.FindName('dhcp_empty').Parent
                foreach ($id in 'dhcp_answer', 'dhcp_answer_title', 'dhcp_answer_detail', 'dhcp_answer_close', 'dhcp_filter', 'dhcp_refresh_scope', 'dhcp_open', 'dhcp_copy') {
                    $control = $script:Root.FindName($id)
                    $control.ActualWidth | Should -BeGreaterThan 20 -Because "$id shows, rail $railWidth"
                    & $getRight $control | Should -BeLessOrEqual ($edge + 1) -Because "$id ends where the grid does, or before, rail $railWidth"
                }
                $title = $script:Root.FindName('dhcp_answer_title')
                $title.TextTrimming | Should -Be 'CharacterEllipsis'
                $title.ToolTip | Should -BeExactly $title.Text
                $title.ActualHeight | Should -BeLessThan 30 -Because 'one line'
                $script:Root.FindName('dhcp_answer_detail').ActualHeight | Should -BeGreaterThan 30 -Because 'it wraps'
            }
        }
        finally {
            $scope.Name = $name
            $rail.Width = [System.Windows.GridLength]::new($script:DhcpRailSize.Default)
        }
    }

    It 'Draws each scope of the rail on two lines, at most 48 px high at the default text size' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:Root.Measure([System.Windows.Size]::new(1122 - 32, 700))
        $script:Root.Arrange([System.Windows.Rect]::new(0, 0, 1122 - 32, 700))
        $script:Root.UpdateLayout()
        $buttons = @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { $_.Children } | Where-Object { $_ -is [System.Windows.Controls.Button] })
        $buttons.Count | Should -BeGreaterThan 3
        @($buttons | Where-Object { $_.FindName('scope_count').Text -eq 'inactive' }).Count | Should -BeGreaterThan 0 -Because 'a scope that is off is measured too'
        foreach ($button in $buttons) {
            $name = $button.FindName('scope_name').Text
            $button.ActualHeight | Should -BeGreaterThan 30 -Because "$name is laid out"
            $button.ActualHeight | Should -BeLessOrEqual 48 -Because $name
        }
    }
    It 'Says every button by its text, and every column''s cells by the text they show, to a screen reader' {
        $name = { param($element) [System.Windows.Automation.AutomationProperties]::GetName($element) }
        & $name $script:Root.FindName('dhcp_servers') | Should -BeExactly 'Ajouter ou retirer des serveurs…'
        & $name $script:Root.FindName('dhcp_refresh') | Should -BeExactly 'Tout actualiser'
        & $name $script:Root.FindName('dhcp_refresh_scope') | Should -BeExactly 'Actualiser'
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
        # Ajouter ou retirer des serveurs… has its own.
        $pick = New-DhcpPick @() $entries
        $dialogMore = $pick.Content.FindName('dhcp_servers_nofqdn_more')
        $dialogMore.Content | Should -Be 'Tout afficher'
        & $click $dialogMore
        $pick.Content.FindName('dhcp_servers_nofqdn_note').Text | Should -BeLike '*10.0.9.12'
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
        foreach ($group in @(Get-DhcpAddedGroup $script:DhcpPage.Groups $script:DhcpPage.Added)) { Remove-TestServer $group.Label }
        $script:Root.FindName('dhcp_empty_text').Text | Should -Be 'Aucun serveur ajouté : ajoutez-en un à gauche.'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -Be 'Aucun serveur ajouté'
        $script:Root.FindName('dhcp_main').Visibility | Should -Be 'Visible'
    }

    It 'Asks nothing new while the tab is not shown, and reads what it lacks once it shows again' {
        Enter-DhcpPage
        Wait-DhcpPage
        $script:DhcpPage.Shown = $false
        Set-TestSearch '10.0.12.5'
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0
        $script:DhcpPage.Shown = $true
        Enter-DhcpPage
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -BeGreaterThan 0
        Wait-DhcpPage
    }

    It 'Reads each server one at a time: never two reads of a server at once, a scope chosen and Actualiser included' {
        Enter-DhcpPage
        Wait-DhcpPage
        $keys = 'dhcp-01.demo.local|10.0.4.0', 'dhcp-01.demo.local|10.0.8.0', 'dhcp-nord.nord.demo.local|10.0.2.0', 'dhcp-nord.nord.demo.local|10.0.22.0'
        foreach ($key in $keys) { Select-DhcpScope $key; Wait-DhcpPage }
        Invoke-DhcpRefresh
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
            # A scope chosen and Actualiser again midway, while the first one's reads are under way.
            if (-not $refreshed -and @($reads | Where-Object { $_.Context.Kind -eq 'Scope' }).Count) { $refreshed = $true; Select-DhcpScope 'dhcp-01.demo.local|10.0.12.0'; Invoke-DhcpRefresh }
            if ($refreshed -and -not $script:DhcpPage.ListReading -and $script:DhcpPage.Servers.Count -and -not @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count -and -not $script:BackgroundReadList.Count) { break }
        }
        $refreshed | Should -BeTrue -Because 'Actualiser had scopes to read'
        $seen | Should -BeGreaterThan 1 -Because 'the servers are read side by side'
        $worst | Should -Be 1 -Because 'never two reads of one server under way at once'
        Wait-DhcpPage
        $read = @($script:DhcpPage.Groups | ForEach-Object { $_.Scopes } | Where-Object { Get-DhcpScopeRead $_ } | ForEach-Object { Get-DhcpScopeKey $_ })
        foreach ($key in $keys + 'dhcp-01.demo.local|10.0.12.0') { $read | Should -Contain $key }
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

    It 'A search of servers that all failed names them, and the grid says no scope could be read' {
        Enter-DhcpPage
        Wait-DhcpPage
        $env:REPERE_FAKEAD_DHCP_DENIED = 'dhcp-01,dhcp-02,dhcp-03,dhcp-nord'
        Invoke-DhcpRefresh
        Wait-DhcpPage
        Set-TestSearch 'zzz-introuvable'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_find_note').Text | Should -BeExactly 'Aucune étendue ni aucun serveur ajouté ne contient « zzz-introuvable ». DHCP-01, DHCP-02, DHCP-03 et DHCP-NORD n''ont pas pu être lus.'
        $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Aucune étendue lisible : la raison est à gauche.'
        $script:Root.FindName('dhcp_count').Text | Should -BeExactly '' -Because 'no time is said: nothing was read'
        $script:Root.FindName('dhcp_rail_footer').Text | Should -BeExactly '' -Because 'a read that failed gave nothing to say « Lu il y a » of'
    }

    It 'A whole address outside every scope says no scope holds it, and leaves the scope shown' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-TestSearch '192.168.250.7'
        Wait-DhcpPage
        $script:Root.FindName('dhcp_find_note').Text | Should -BeExactly 'Aucune étendue des serveurs ajoutés ne contient 192.168.250.7. DHCP-03 n''a pas pu être lu.'
        @(Get-RailShown).Count | Should -Be 0
        $script:Root.FindName('dhcp_title').Text | Should -Be 'Postes'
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
        $script:Root.FindName('dhcp_count').Text | Should -Not -Match '· lu '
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
        $time.Text | Should -Match '^· en [\d\u202F\u00A0 ]+ ms$'
        $reservationsTime.Text | Should -Be ''
        $reservationsTime.ToolTip | Should -BeNullOrEmpty
        & $mark
        Set-DhcpMode 'Reservations'
        $time.Text | Should -Be '' -Because 'Réservations'
        & $mark
        Set-TestSearch '10.0.1.11'
        Wait-DhcpPage
        $time.Text | Should -Be '' -Because 'an address, whose scope is another one'
        & $mark
        Invoke-DhcpRefresh
        $time.Text | Should -Be '' -Because 'Actualiser'
        $reservationsTime.ToolTip | Should -BeNullOrEmpty
        Wait-DhcpPage
    }

    It 'Filters a long list after a pause: 3,000 rows or more wait for the filter''s timer' {
        $env:REPERE_FAKEAD_DHCP_LEASES = '3000'
        Enter-DhcpPage
        Wait-DhcpPage
        Select-DhcpScope 'dhcp-nord.nord.demo.local|172.21.0.0'
        Wait-DhcpPage
        $all = @($script:DhcpPage.Leases.Rows).Count
        $all | Should -Be 3000
        $script:Root.FindName('dhcp_filter').Text = 'poste-0001'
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
        $kept | Should -Contain 'POSTE-00010'
        @($kept | Where-Object { $_ -notmatch 'poste-0001' }).Count | Should -Be 0
        $kept.Count | Should -BeLessThan 11
        $script:Root.FindName('dhcp_count').Text | Should -Match '^\d+ baux sur 3\D?000 · Grand site · lu '
        $script:Root.FindName('dhcp_filter').Text = ''
        $script:DhcpPage.FilterTimer.Stop()
    }

    It 'Filters fewer than 3,000 rows at each key' {
        $env:REPERE_FAKEAD_DHCP_LEASES = '2999'
        Enter-DhcpPage
        Wait-DhcpPage
        Select-DhcpScope 'dhcp-nord.nord.demo.local|172.21.0.0'
        Wait-DhcpPage
        @($script:DhcpPage.Leases.Rows).Count | Should -Be 2999
        $script:Root.FindName('dhcp_filter').Text = 'poste-0001'
        $script:DhcpPage.FilterTimer.IsEnabled | Should -BeFalse
        $kept = @($script:DhcpPage.Leases.View | ForEach-Object Name)
        $kept | Should -Contain 'POSTE-00010'
        $kept.Count | Should -BeLessThan 11
        $script:Root.FindName('dhcp_filter').Text = ''
        @($script:DhcpPage.Leases.View).Count | Should -Be 2999
    }

    It 'Exports the reservations: named after the scope, with their own columns' {
        Enter-DhcpPage
        Wait-DhcpPage
        Set-DhcpMode 'Reservations'
        $rows = Invoke-TestExport
        $script:DhcpPage.Reservations.Export.FileName | Should -Match '^Repere_dhcp_reservations_Postes_\{0:yyyy-MM-dd\}\.csv$'
        $script:DhcpPage.Reservations.Export.Title | Should -Be 'Exporter les réservations : Postes'
        $rows.Count | Should -Be 1
        @($rows[0].PSObject.Properties.Name) | Should -Be 'État', 'Nom', 'Adresse IP', 'Adresse MAC', 'Description'
        $rows[0].'Adresse IP' | Should -Be '10.0.1.18'
        $rows[0].Nom | Should -Match '^ORD-08'
        $script:Root.FindName('dhcpr_time').Text | Should -Be '· 1 ligne exportée'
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

    Context 'F5 reads the scope shown' {
        BeforeAll {
            function Start-TestLog { $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log" }
            function Get-TestCall([string]$ScopeId) {
                @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG -ErrorAction Ignore | Where-Object { $_ -match "-ScopeId $([regex]::Escape($ScopeId))`$" })
            }
            function Get-TestShownRead { Get-DhcpScopeRead (Get-DhcpSelectedScope) }
            function Get-TestPercent { $script:DhcpPage.RailItems['dhcp-01.demo.local|10.0.1.0'].FindName('scope_count').Text }
            function Set-TestStaleFigure {
                # Postes as it would be if its figures had changed on the servers since they were read.
                $stale = [pscustomobject]@{ InUse = 199; Free = 1; Reserved = 0; Percent = 99 }
                foreach ($name in 'dhcp-01.demo.local', 'dhcp-02.demo.local') { Set-DhcpScopeFigure $name '10.0.1.0' $stale }
                Update-DhcpGroup
                Update-DhcpView
            }
            function Get-TestInUse([string]$Server) { @((Get-DhcpServerCache $Server).Scopes | Where-Object ScopeId -EQ '10.0.1.0')[0].InUse }
        }

        It 'Reads that scope and nothing else: three calls to one server, the old rows staying meanwhile' {
            Enter-DhcpPage
            Wait-DhcpPage
            $page = $script:DhcpPage
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Wait-DhcpPage
            $other = Get-TestShownRead
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            Wait-DhcpPage
            $before = Get-TestShownRead
            $rows = @($page.Leases.Rows)
            $button = $script:Root.FindName('dhcp_refresh_scope')
            $button.IsEnabled | Should -BeTrue
            Start-TestLog
            $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $button.IsEnabled | Should -BeFalse
            Test-DhcpSameRow $rows $page.Leases.Rows | Should -BeTrue -Because 'the old rows stay while it reads'
            $page.Timing.Done | Should -BeFalse -Because 'the timing doesn''t end on the old read'
            $script:Root.FindName('dhcp_rail_footer').Text | Should -BeExactly 'Lecture de DHCP-01…'
            Wait-DhcpPage
            @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG) | Should -Be @(
                'Get-DhcpServerv4ScopeStatistics -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0'
                'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -AllLeases -ScopeId 10.0.1.0'
                'Get-DhcpServerv4Reservation -ComputerName dhcp-01.demo.local -ScopeId 10.0.1.0')
            (Get-TestShownRead).ReadAt | Should -BeGreaterThan $before.ReadAt
            Test-DhcpSameRow $rows $page.Leases.Rows | Should -BeFalse
            [object]::ReferenceEquals((Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.4.0'), $other) | Should -BeTrue -Because 'no other scope is read again'
            $button.IsEnabled | Should -BeTrue
            $page.Refreshing.Count | Should -Be 0
            $page.Timing.Done | Should -BeTrue
        }

        It 'Brings the figures up to date: in the header, the rail and both partners'' reads' {
            Enter-DhcpPage
            Wait-DhcpPage
            $percent = Get-TestPercent
            Set-TestStaleFigure
            $script:Root.FindName('dhcp_usage_text').Text | Should -BeExactly '199 sur 200 utilisées'
            Get-TestPercent | Should -Match '^99'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            $script:Root.FindName('dhcp_usage_text').Text | Should -BeExactly '16 sur 190 utilisées'
            Get-TestPercent | Should -BeExactly $percent
            Get-TestInUse 'dhcp-01.demo.local' | Should -Be 16
            Get-TestInUse 'dhcp-02.demo.local' | Should -Be 16
        }

        It 'Twice in a row is one read' {
            Enter-DhcpPage
            Wait-DhcpPage
            Start-TestLog
            Invoke-DhcpScopeRefresh
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG).Count | Should -Be 3
            $script:DhcpPage.Refreshing.Count | Should -Be 0
        }

        It 'Followed by Ctrl+F5, has its answer dropped: the scope ends read once, and nothing is left being read again' {
            Enter-DhcpPage
            Wait-DhcpPage
            $page = $script:DhcpPage
            Start-TestLog
            Invoke-DhcpScopeRefresh
            Invoke-DhcpRefresh
            $page.Refreshing.Count | Should -Be 0
            Wait-DhcpPage
            @(Get-TestCall '10.0.1.0' | Where-Object { $_ -like 'Get-DhcpServerv4Lease *' }).Count | Should -BeIn 1, 2 -Because 'F5''s, if it wasn''t stopped before that call, then the one after Tout actualiser'
            (Get-TestShownRead).Figures | Should -BeNullOrEmpty -Because 'F5''s answer, which has figures, is dropped'
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
            $page.Refreshing.Count | Should -Be 0
            $script:Root.FindName('dhcp_refresh_scope').IsEnabled | Should -BeTrue
        }

        It 'Leaves a scope chosen before the answer on show, and keeps the answer' {
            Enter-DhcpPage
            Wait-DhcpPage
            $before = Get-TestShownRead
            Invoke-DhcpScopeRefresh
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            $script:DhcpPage.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.8.0'
            $script:Root.FindName('dhcp_title').Text | Should -BeExactly 'Imprimantes'
            $after = Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0'
            $after.ReadAt | Should -BeGreaterThan $before.ReadAt
            $after.Figures.InUse | Should -Be 16
            $script:DhcpPage.Refreshing.Count | Should -Be 0
        }

        It 'Asks the partner when the first server doesn''t answer, figures included' {
            Enter-DhcpPage
            Wait-DhcpPage
            Set-TestStaleFigure
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            $read = Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0'
            $read.Problem | Should -BeExactly ''
            $read.From | Should -BeExactly 'dhcp-02.demo.local'
            Get-TestInUse 'dhcp-01.demo.local' | Should -Be 16
            Get-TestInUse 'dhcp-02.demo.local' | Should -Be 16
            $script:Root.FindName('dhcp_usage_text').Text | Should -BeExactly '16 sur 190 utilisées'
            $script:DhcpPage.Refreshing.Count | Should -Be 0
        }

        It 'Says why when both servers fail, and the rail keeps its percent' {
            Enter-DhcpPage
            Wait-DhcpPage
            $percent = Get-TestPercent
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            $script:DhcpPage.Leases.Rows.Count | Should -Be 0
            $script:Root.FindName('dhcp_empty_text').Text | Should -Match '^Étendue illisible : '
            Get-TestPercent | Should -BeExactly $percent
            $script:Root.FindName('dhcp_usage_text').Text | Should -BeExactly '16 sur 190 utilisées'
            $script:DhcpPage.Refreshing.Count | Should -Be 0
            $script:Root.FindName('dhcp_refresh_scope').IsEnabled | Should -BeTrue
        }

        It 'Keeps the rows selected and the scroll, and selects no lease that is gone' {
            $env:REPERE_FAKEAD_DHCP_LEASES = '200'
            Enter-DhcpPage
            Wait-DhcpPage
            Select-DhcpScope 'dhcp-nord.nord.demo.local|172.21.0.0'
            Wait-DhcpPage
            $size = [System.Windows.Size]::new(1400, 700)
            $script:Root.Measure($size)
            $script:Root.Arrange([System.Windows.Rect]::new($size))
            $script:Root.UpdateLayout()
            $grid = $script:Root.FindName('dhcp_grid')
            $chosen = '172.21.0.2', '172.21.0.41', '172.21.0.42'
            $old = @($script:DhcpPage.Leases.Rows | Where-Object IPAddress -In $chosen)
            foreach ($row in $old) { $null = $grid.SelectedItems.Add($row) }
            Set-DhcpGridScroll $grid 40
            $script:Root.UpdateLayout()
            Get-DhcpGridScroll $grid | Should -Be 40
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            $script:Root.UpdateLayout()
            @($grid.SelectedItems | ForEach-Object { $_.IPAddress } | Sort-Object) | Should -Be $chosen
            @($grid.SelectedItems | Where-Object { $_ -in $old }).Count | Should -Be 0 -Because 'they are the new read''s rows'
            Get-DhcpGridScroll $grid | Should -Be 40
            $script:Root.FindName('dhcp_selection').Text | Should -BeExactly '3 lignes sélectionnées'
            # The server now has fewer leases: the last one selected is gone, and its figures say so.
            $null = $grid.SelectedItems.Add(@($script:DhcpPage.Leases.Rows | Where-Object IPAddress -EQ '172.21.0.200')[0])
            $env:REPERE_FAKEAD_DHCP_LEASES = '150'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            $script:DhcpPage.Leases.Rows.Count | Should -Be 150
            @($grid.SelectedItems | ForEach-Object { $_.IPAddress } | Sort-Object) | Should -Be $chosen
            $script:Root.FindName('dhcp_usage_text').Text -replace '\s', '' | Should -BeExactly '150sur65534utilisées'
        }

        It 'Gives the keys, when the grid had them, to the first row selected again as the grid shows them' {
            Enter-DhcpPage
            Wait-DhcpPage
            $grid = $script:Root.FindName('dhcp_grid')
            $rows = @($script:DhcpPage.Leases.Rows)
            $grid.SelectedItem = $rows[3]
            $null = $grid.SelectedItems.Add($rows[1])
            $script:Focused = $null
            Mock Test-DhcpGridKeys { $true }
            Mock Set-GridFocus { $script:Focused = $Item }
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            Should -Invoke Set-GridFocus -Times 1 -Exactly
            $script:Focused.IPAddress | Should -BeExactly $rows[1].IPAddress
            [object]::ReferenceEquals($script:Focused, $rows[1]) | Should -BeFalse
        }

        It 'Selects by address in the same scope only: another server''s scope can have the same one' {
            $page = $script:DhcpPage
            $grid = $script:Root.FindName('dhcp_grid')
            $page.Selected = 'dhcp-01.demo.local|10.0.1.0'
            Set-DhcpRow @(New-TestLeaseRow '10.0.1.11' 'ord-01' '00-15-5d-0a-12-01')
            $grid.SelectedItem = $page.Leases.Rows[0]
            Set-DhcpRow @(New-TestLeaseRow '10.0.1.11' 'ord-01' '00-15-5d-0a-12-01')
            $grid.SelectedItems.Count | Should -Be 1
            $page.Selected = 'dhcp-nord.nord.demo.local|10.0.1.0'
            Set-DhcpRow @(New-TestLeaseRow '10.0.1.11' 'autre' '00-15-5d-0a-12-99')
            $grid.SelectedItems.Count | Should -Be 0
        }

        It 'Reads a scope still being read once more, with its figures' {
            Enter-DhcpPage
            Wait-DhcpPage
            Mock Invoke-DhcpRefresh {}
            Start-TestLog
            Select-DhcpScope 'dhcp-01.demo.local|10.0.12.0'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            @(Get-TestCall '10.0.12.0').Count | Should -Be 5 -Because 'the read under way, then F5''s with the statistics'
            (Get-TestShownRead).Figures | Should -Not -BeNullOrEmpty
            $script:DhcpPage.Refreshing.Count | Should -Be 0
            Should -Invoke Invoke-DhcpRefresh -Times 0 -Exactly
        }

        It 'Reads a scope its failover partner gave once more from the partner alone, not from the server that just failed' {
            Enter-DhcpPage
            Wait-DhcpPage
            Start-TestLog
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.12.0'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            $calls = @(Get-TestCall '10.0.12.0')
            @($calls | Where-Object { $_ -match 'dhcp-01' }).Count | Should -Be 1 -Because 'it failed the read under way'
            @($calls | Where-Object { $_ -match 'dhcp-02' }).Count | Should -Be 5 -Because 'the read under way, then F5''s with the statistics'
            $read = Get-TestShownRead
            $read.Problem | Should -BeNullOrEmpty
            $read.From | Should -BeExactly 'dhcp-02.demo.local'
            $read.Figures | Should -Not -BeNullOrEmpty
            $script:DhcpPage.Refreshing.Count | Should -Be 0
        }

        It 'Asks nothing more of a scope whose read under way fails, and can be pressed again' {
            Enter-DhcpPage
            Wait-DhcpPage
            Start-TestLog
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.12.0'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            @(Get-TestCall '10.0.12.0').Count | Should -Be 2 -Because 'each server of the pair is asked once'
            (Get-TestShownRead).Problem | Should -Not -BeNullOrEmpty
            $script:DhcpPage.Refreshing.Count | Should -Be 0
            $script:Root.FindName('dhcp_refresh_scope').IsEnabled | Should -BeTrue
            Remove-Item Env:\REPERE_FAKEAD_DHCP_UNREACHABLE
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            (Get-TestShownRead).Problem | Should -BeNullOrEmpty
        }

        It 'Keeps a row selected among 60,000 without holding the window' {
            # The rows compared by their own hash codes, all the same, took 12 seconds; by reference, milliseconds.
            $page = $script:DhcpPage
            $page.Selected = 'dhcp-nord.nord.demo.local|172.21.0.0'
            $leases = @(foreach ($i in 1..60000) {
                    [pscustomobject]@{
                        IPAddress = "172.21.$($i -shr 8).$($i -band 255)"; ScopeId = '172.21.0.0'; ClientId = '02-21-00-00-00-01'; HostName = 'poste-1'
                        AddressState = 'Active'; LeaseExpiryTime = $script:Now.AddDays(3); Description = $null
                    }
                })
            $make = { [object[]]@(ConvertTo-DhcpLeaseRowList $leases 'dhcp-nord.nord.demo.local' 'Grand site' $script:Now) }
            Set-DhcpRow (& $make)
            $grid = $script:Root.FindName('dhcp_grid')
            $grid.SelectedItem = $page.Leases.Rows[5]
            $new = & $make
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            Set-DhcpRow $new
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 4
            [object]::ReferenceEquals($grid.SelectedItem, $new[5]) | Should -BeTrue
            # Ctrl+A: over a minute when the rows shared one hash code.
            $watch.Restart()
            $grid.SelectAll()
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 4
            $grid.SelectedItems.Count | Should -Be 60000
            $grid.UnselectAll()
        }

        It 'Asks a scope''s read that still waits for the figures too: one read' {
            Enter-DhcpPage
            Wait-DhcpPage
            Start-TestLog
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.12.0'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            @(Get-TestCall '10.0.12.0').Count | Should -Be 3
            (Get-TestShownRead).Figures | Should -Not -BeNullOrEmpty
            $script:DhcpPage.Refreshing.Count | Should -Be 0
        }

        It 'Reads a scope that is off' {
            Enter-DhcpPage
            Wait-DhcpPage
            Select-DhcpScope 'dhcp-nord.nord.demo.local|10.0.22.0'
            Wait-DhcpPage
            Mock Invoke-DhcpRefresh {}
            Start-TestLog
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            @(Get-TestCall '10.0.22.0').Count | Should -Be 3
            Should -Invoke Invoke-DhcpRefresh -Times 0 -Exactly
        }

        It 'Reads everything when no scope is shown' {
            Mock Invoke-DhcpRefresh {}
            Invoke-DhcpScopeRefresh
            Should -Invoke Invoke-DhcpRefresh -Times 1 -Exactly
            Set-DhcpServerListCache ([pscustomobject]@{ Servers = @(); Problem = 'accès refusé à l''AD'; ReadAt = [datetime]::Now })
            Enter-DhcpPage
            Invoke-DhcpScopeRefresh
            Should -Invoke Invoke-DhcpRefresh -Times 2 -Exactly
            Reset-DhcpPage
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = $script:AllServers -join ','
            Enter-DhcpPage
            Wait-DhcpPage
            Invoke-DhcpScopeRefresh
            Should -Invoke Invoke-DhcpRefresh -Times 3 -Exactly
            $script:DhcpPage.Refreshing.Count | Should -Be 0
        }

        It 'Forgets a read that waited for a server removed meanwhile' {
            Enter-DhcpPage
            Wait-DhcpPage
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            Invoke-DhcpScopeRefresh
            $script:DhcpPage.Refreshing.Count | Should -Be 1
            Start-TestLog
            Remove-TestServer 'DHCP-01 ⇄ DHCP-02'
            Wait-DhcpPage
            $script:DhcpPage.Refreshing.Count | Should -Be 0
            @(Get-TestCall '10.0.1.0').Count | Should -Be 0 -Because 'nothing is asked of a server removed'
        }

        It 'Forgets a read whose answer couldn''t be handled' {
            Enter-DhcpPage
            Wait-DhcpPage
            Mock Set-DhcpScopeCache { throw 'boom' }
            Invoke-DhcpScopeRefresh
            $item = $script:DhcpPage.Queue.Servers['dhcp-01.demo.local'].Running
            { Complete-DhcpRead $item (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null $false } | Should -Throw 'boom'
            $script:DhcpPage.Refreshing.Count | Should -Be 0
        }
    }

    Context 'One address asked on its own' {
        BeforeAll {
            function Start-TestLog { $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log" }
            function Get-TestLog { @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG -ErrorAction Ignore) }
            function Get-TestAddressRead {
                # The addresses asked on their own, in order: « server address ».
                @(Get-TestLog | Where-Object { $_ -like 'Get-DhcpServerv4Lease * -IPAddress *' } | ForEach-Object { $words = $_ -split ' '; "$($words[2]) $($words[4])" })
            }
            function Set-TestAnswer([string]$Address, [string]$ScopeKey = 'dhcp-01.demo.local|10.0.8.0') {
                # As an address searched will be: what's answered is set, then what's still to read is asked for.
                $script:DhcpPage.Answer = $Address
                $script:DhcpPage.AnswerScope = $ScopeKey
                Update-DhcpWork
            }
            function Get-TestFindWaiting { @($script:DhcpPage.Queue.Servers.Values | ForEach-Object { $_.Pending } | Where-Object { $_.Kind -eq 'Find' }) }
            function Get-TestRunning([string]$Server = 'dhcp-01.demo.local') { $script:DhcpPage.Queue.Servers[$Server].Running }
            function Assert-TestQueueDone {
                $script:DhcpPage.Queue.Wanted.Count | Should -Be 0 -Because 'a key left wanted is never asked again'
                @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0 -Because 'no server is left busy'
            }
        }
        BeforeEach {
            # The tab opened: the four servers read, and the first scope (Postes, on the pair) chosen and read.
            Enter-DhcpPage
            Wait-DhcpPage
            Start-TestLog
        }

        It 'Asks the address before the scope''s leases and reservations' {
            $script:DhcpPage.Answer = '10.0.8.20'
            $script:DhcpPage.AnswerScope = 'dhcp-01.demo.local|10.0.8.0'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            Get-TestLog | Should -Be @(
                'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.8.20'
                'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -AllLeases -ScopeId 10.0.8.0'
                'Get-DhcpServerv4Reservation -ComputerName dhcp-01.demo.local -ScopeId 10.0.8.0')
            Assert-TestQueueDone
        }

        It 'Keeps the answer for a scope that isn''t read, outside the scopes'' cache, and asks it once' {
            $page = $script:DhcpPage
            $version = $page.ReadVersion
            Mock Update-DhcpView {}
            Set-TestAnswer '10.0.8.20'
            Wait-DhcpPage
            Should -Invoke Update-DhcpView -Times 1 -Exactly
            $page.Find.Key | Should -BeExactly 'find|dhcp-01.demo.local|10.0.8.0|10.0.8.20'
            $page.Find.Server | Should -BeExactly 'dhcp-01.demo.local'
            $page.Find.Problem | Should -BeExactly ''
            $page.Find.Lease | Should -BeNullOrEmpty
            $page.Find.Reservation.MAC | Should -BeExactly '00-17-C8-3A-5E-14'
            $page.Find.ReadAt | Should -BeOfType ([datetime])
            $page.ReadVersion | Should -BeGreaterThan $version
            Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.8.0' | Should -BeNullOrEmpty
            Update-DhcpWork
            Wait-DhcpPage
            Get-TestLog | Should -Be 'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.8.20'
            Assert-TestQueueDone
        }

        It 'Asks no address of a scope that is read, failed or not, nor of one it doesn''t know' {
            Set-TestAnswer '10.0.1.14' 'dhcp-01.demo.local|10.0.1.0'
            Assert-TestQueueDone
            Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.8.0' -Problem 'le serveur ne répond pas')
            Set-TestAnswer '10.0.8.20'
            Assert-TestQueueDone
            Set-TestAnswer '10.9.9.9' 'dhcp-01.demo.local|10.9.9.0'
            Assert-TestQueueDone
            Wait-DhcpPage
            Get-TestLog | Should -BeNullOrEmpty
        }

        It 'Asks no address while a server reads that very scope: its answer will do' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Set-TestAnswer '10.0.8.20'
            Get-TestFindWaiting | Should -BeNullOrEmpty
            Wait-DhcpPage
            Get-TestAddressRead | Should -BeNullOrEmpty
            $script:DhcpPage.Find | Should -BeNullOrEmpty
            Assert-TestQueueDone
        }

        It 'Counts the partner reading that scope, but not a read from before the last Tout actualiser, whose answer is dropped' {
            $page = $script:DhcpPage
            Mock Start-DhcpItemRead {}
            $item = @{ Key = 'scope|dhcp-01.demo.local|10.0.8.0'; Kind = 'Scope'; Target = 'dhcp-02.demo.local'; Why = 'Select'; Epoch = $page.Epoch }
            (Get-DhcpQueueSlot $page.Queue 'dhcp-02.demo.local').Running = $item
            Set-TestAnswer '10.0.8.20'
            $page.Queue.Wanted.Count | Should -Be 0
            $item.Epoch = $page.Epoch - 1
            Set-TestAnswer '10.0.8.20'
            (Get-TestRunning).Key | Should -BeExactly 'find|dhcp-01.demo.local|10.0.8.0|10.0.8.20'
        }

        It 'Asks the failover partner when the server doesn''t answer' {
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
            Set-TestAnswer '10.0.8.20'
            Wait-DhcpPage
            Get-TestAddressRead | Should -Be 'dhcp-01.demo.local 10.0.8.20', 'dhcp-02.demo.local 10.0.8.20'
            $find = $script:DhcpPage.Find
            $find.Server | Should -BeExactly 'dhcp-02.demo.local'
            $find.Problem | Should -BeExactly ''
            $find.Reservation.Server | Should -BeExactly 'dhcp-02.demo.local'
            Assert-TestQueueDone
        }

        It 'Does not ask a server that did not answer for the scope''s rows too: they are the partner''s to give, after the address' {
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
            Set-TestSearch '10.0.8.11'
            Wait-DhcpPage
            # The gateway and DNS last, as its row is selected: of the partner too, not of the one that didn't answer.
            Get-TestLog | Should -Be @(
                'Get-DhcpServerv4Lease -ComputerName dhcp-01.demo.local -IPAddress 10.0.8.11'
                'Get-DhcpServerv4Lease -ComputerName dhcp-02.demo.local -IPAddress 10.0.8.11'
                'Get-DhcpServerv4Lease -ComputerName dhcp-02.demo.local -AllLeases -ScopeId 10.0.8.0'
                'Get-DhcpServerv4Reservation -ComputerName dhcp-02.demo.local -ScopeId 10.0.8.0'
                'Get-DhcpServerv4OptionValue -ComputerName dhcp-02.demo.local -ScopeId 10.0.8.0'
                'Get-DhcpServerv4OptionValue -ComputerName dhcp-02.demo.local')
            $read = Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.8.0'
            $read.Problem | Should -BeExactly ''
            $read.From | Should -BeExactly 'dhcp-02.demo.local'
            Assert-TestQueueDone
        }

        It 'Asks a server alone that did not answer once, and says so of the scope too' {
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-nord'
            Set-TestSearch '10.0.22.5'
            Wait-DhcpPage
            Get-TestLog | Should -Be 'Get-DhcpServerv4Lease -ComputerName dhcp-nord.nord.demo.local -IPAddress 10.0.22.5'
            (Get-DhcpScopeCache 'dhcp-nord.nord.demo.local' '10.0.22.0').Problem | Should -BeExactly 'le serveur ne répond pas'
            $script:DhcpPage.Find.Problem | Should -BeExactly 'le serveur ne répond pas'
            Assert-TestQueueDone
        }

        It 'Gives both reasons when the two servers fail, and doesn''t ask again' {
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
            $env:REPERE_FAKEAD_DHCP_STOPPED = 'dhcp-02'
            try {
                Set-TestAnswer '10.0.8.20'
                Wait-DhcpPage
                $find = $script:DhcpPage.Find
                $find.Problem | Should -BeExactly 'DHCP-01 : le serveur ne répond pas ; DHCP-02 : le service Serveur DHCP n''est pas démarré'
                $find.Lease | Should -BeNullOrEmpty
                $find.Reservation | Should -BeNullOrEmpty
                Update-DhcpWork
                Wait-DhcpPage
                @(Get-TestAddressRead).Count | Should -Be 2
                Assert-TestQueueDone
            }
            finally { Remove-Item Env:\REPERE_FAKEAD_DHCP_STOPPED -ErrorAction Ignore }
        }

        It 'Says why a read of the address couldn''t start, after trying the partner' {
            $script:Tried = [System.Collections.Generic.List[string]]::new()
            Mock Start-BackgroundRead { $script:Tried.Add("$($Arguments[0]) $($Arguments[1])"); throw 'pas de pool' } -ParameterFilter { $Command -eq 'Find-DhcpLease' }
            Set-TestAnswer '10.0.8.20'
            $script:Tried | Should -Be 'dhcp-01.demo.local 10.0.8.20', 'dhcp-02.demo.local 10.0.8.20'
            $script:DhcpPage.Find.Problem | Should -BeExactly 'pas de pool'
            $script:DhcpPage.Find.Server | Should -BeExactly 'dhcp-02.demo.local'
            Assert-TestQueueDone
        }

        It 'Gives the address the reads'' 30 seconds, and says a read that ran out of them' {
            Mock Start-BackgroundRead {} -ParameterFilter { $Command -eq 'Find-DhcpLease' }
            Set-TestAnswer '10.0.2.14' 'dhcp-nord.nord.demo.local|10.0.2.0'
            Should -Invoke Start-BackgroundRead -Times 1 -Exactly -ParameterFilter { $Command -eq 'Find-DhcpLease' -and $Timeout -eq 30 }
            Complete-DhcpRead (Get-TestRunning 'dhcp-nord.nord.demo.local') $null 'arrêtée' $true
            $script:DhcpPage.Find.Problem | Should -BeExactly 'pas de réponse en 30 secondes'
            Assert-TestQueueDone
        }

        It 'Frees the server when handling the answer throws' {
            Mock Start-BackgroundRead {} -ParameterFilter { $Command -eq 'Find-DhcpLease' }
            Set-TestAnswer '10.0.8.20'
            Mock Resolve-DhcpFailover { throw 'boom' }
            { Complete-DhcpRead (Get-TestRunning) $null 'x' $false } | Should -Throw 'boom'
            Assert-TestQueueDone
        }

        It 'Drops the answer of an address that is no longer the one asked' {
            $page = $script:DhcpPage
            Mock Start-BackgroundRead {} -ParameterFilter { $Command -eq 'Find-DhcpLease' }
            Set-TestAnswer '10.0.8.11'
            $first = Get-TestRunning
            Set-TestAnswer '10.0.8.20'
            Complete-DhcpRead $first ([pscustomobject]@{ Server = 'dhcp-01.demo.local'; Address = '10.0.8.11'; Lease = $null; Reservation = $null; Problem = ''; ReadAt = [datetime]::Now }) $null $false
            $page.Find | Should -BeNullOrEmpty
            (Get-TestRunning).Address | Should -BeExactly '10.0.8.20' -Because 'the next one starts'
            Complete-DhcpRead (Get-TestRunning) $null 'x' $false
            Complete-DhcpRead (Get-TestRunning 'dhcp-02.demo.local') $null 'x' $false
            $page.Find.Key | Should -BeLike '*|10.0.8.20'
            Assert-TestQueueDone
        }

        It 'Makes one read of the addresses typed while another is under way: the last one''s' {
            Set-TestAnswer '10.0.8.11'
            foreach ($address in '10.0.8.12', '10.0.8.13', '10.0.8.20') { Set-TestAnswer $address }
            @(Get-TestFindWaiting | ForEach-Object { $_.Address }) | Should -Be '10.0.8.20'
            $script:DhcpPage.Queue.Wanted.Count | Should -Be 2 -Because 'the one under way and the last one'
            Wait-DhcpPage
            Get-TestAddressRead | Should -Be 'dhcp-01.demo.local 10.0.8.11', 'dhcp-01.demo.local 10.0.8.20'
            $script:DhcpPage.Find.Key | Should -BeLike '*|10.0.8.20'
            Assert-TestQueueDone
        }

        It 'Makes one read of three addresses typed while the server reads a scope' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            foreach ($address in '10.0.8.11', '10.0.8.12', '10.0.8.20') { Set-TestAnswer $address }
            Wait-DhcpPage
            Get-TestAddressRead | Should -Be 'dhcp-01.demo.local 10.0.8.20'
            Assert-TestQueueDone
        }

        It 'Takes out of the line an address that waits when the next one asked is in a scope already read' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Set-TestAnswer '10.0.8.20'
            Set-TestAnswer '10.0.1.14' 'dhcp-01.demo.local|10.0.1.0'
            Get-TestFindWaiting | Should -BeNullOrEmpty
            Wait-DhcpPage
            Get-TestAddressRead | Should -BeNullOrEmpty
            Assert-TestQueueDone
        }

        It 'Takes the address out of the line when it isn''t asked anymore, or once its scope''s rows are in' {
            $page = $script:DhcpPage
            Mock Start-DhcpItemRead {}
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Set-TestAnswer '10.0.8.20'
            @(Get-TestFindWaiting).Count | Should -Be 1
            Set-TestAnswer '' ''
            Get-TestFindWaiting | Should -BeNullOrEmpty
            $page.Queue.Wanted.Count | Should -Be 1 -Because 'only the scope under way is still wanted'
            Set-TestAnswer '10.0.8.20'
            @(Get-TestFindWaiting).Count | Should -Be 1
            Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.8.0')
            Update-DhcpWork
            Get-TestFindWaiting | Should -BeNullOrEmpty
            $page.Queue.Wanted.Count | Should -Be 1
        }

        It 'Forgets the answer when nothing is asked anymore' {
            Set-TestAnswer '10.0.8.20'
            Wait-DhcpPage
            $script:DhcpPage.Find | Should -Not -BeNullOrEmpty
            Set-TestAnswer '' ''
            $script:DhcpPage.Find | Should -BeNullOrEmpty
            Assert-TestQueueDone
        }

        It 'Forgets the answer when another address is asked, even one of a scope already read' {
            Set-TestAnswer '10.0.8.20'
            Wait-DhcpPage
            $script:DhcpPage.Find | Should -Not -BeNullOrEmpty
            Set-TestAnswer '10.0.1.14' 'dhcp-01.demo.local|10.0.1.0'
            $script:DhcpPage.Find | Should -BeNullOrEmpty
            Assert-TestQueueDone
        }

        It 'Forgets the answer at Tout actualiser and asks again' {
            Set-TestAnswer '10.0.8.20'
            Wait-DhcpPage
            Invoke-DhcpRefresh
            $script:DhcpPage.Find | Should -BeNullOrEmpty
            Wait-DhcpPage
            # Asked again of whichever partner listed the scope first.
            $reads = @(Get-TestAddressRead)
            $reads.Count | Should -Be 2
            $reads[1] | Should -Match '^dhcp-0[12]\.demo\.local 10\.0\.8\.20$'
            $script:DhcpPage.Find.Reservation.IPAddress | Should -BeExactly '10.0.8.20'
            Assert-TestQueueDone
        }

        It 'Drops the answer of an address asked before Tout actualiser, and asks it again' {
            $page = $script:DhcpPage
            $script:Hold = $true
            $script:RealBackgroundRead = ${function:Start-BackgroundRead}
            Mock Start-BackgroundRead { & $script:RealBackgroundRead @PesterBoundParameters }
            Mock Start-BackgroundRead {} -ParameterFilter { $Command -eq 'Find-DhcpLease' -and $script:Hold }
            Set-TestAnswer '10.0.8.20'
            $old = Get-TestRunning
            Invoke-DhcpRefresh
            $script:Hold = $false
            Complete-DhcpRead $old ([pscustomobject]@{ Server = 'dhcp-01.demo.local'; Address = '10.0.8.20'; Lease = $null; Reservation = $null; Problem = 'vieille réponse'; ReadAt = [datetime]::Now }) $null $false
            $page.Find | Should -BeNullOrEmpty
            Wait-DhcpPage
            # The one asked before was held by the test: this is the second ask, of whichever partner listed the scope first.
            $reads = @(Get-TestAddressRead)
            $reads.Count | Should -Be 1
            $reads[0] | Should -Match '^dhcp-0[12]\.demo\.local 10\.0\.8\.20$'
            $page.Find.Problem | Should -BeExactly ''
            Assert-TestQueueDone
        }

        It 'Asks nothing of a server removed while the address waited' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Set-TestAnswer '10.0.8.20'
            @(Get-TestFindWaiting).Count | Should -Be 1
            Remove-TestServer 'DHCP-01 ⇄ DHCP-02'
            Wait-DhcpPage
            Get-TestAddressRead | Should -BeNullOrEmpty
            $script:DhcpPage.Find | Should -BeNullOrEmpty
            Assert-TestQueueDone
        }

        It 'Frees the queue when the server is removed while it is asked the address' {
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01'
            Set-TestAnswer '10.0.8.20'
            Remove-TestServer 'DHCP-01 ⇄ DHCP-02'
            Wait-DhcpPage
            @(Get-TestAddressRead).Count | Should -Be 1 -Because 'the partner was removed with it'
            Assert-TestQueueDone
        }

        It 'Keeps the answer when another scope''s read comes in' {
            Set-TestAnswer '10.0.8.20'
            Wait-DhcpPage
            # Read, not chosen: a scope chosen that doesn't hold the address ends its answer.
            Request-DhcpScope @($script:DhcpPage.Groups.Scopes | Where-Object ScopeId -EQ '10.0.4.0')[0] 'Plan'
            Invoke-DhcpQueue
            Wait-DhcpPage
            (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.4.0').Problem | Should -BeExactly ''
            $script:DhcpPage.Find.Reservation.IPAddress | Should -BeExactly '10.0.8.20'
            Assert-TestQueueDone
        }

        It 'Keeps an address asked of the partner wanted, so that it isn''t asked twice' {
            Mock Start-BackgroundRead {} -ParameterFilter { $Command -eq 'Find-DhcpLease' }
            Set-TestAnswer '10.0.8.20'
            Complete-DhcpRead (Get-TestRunning) $null 'x' $false
            (Get-TestRunning 'dhcp-02.demo.local').Address | Should -BeExactly '10.0.8.20'
            Update-DhcpWork
            $script:DhcpPage.Queue.Wanted.Count | Should -Be 1
            @(Get-TestFindWaiting).Count | Should -Be 0
            (Get-TestRunning) | Should -BeNullOrEmpty
            Complete-DhcpRead (Get-TestRunning 'dhcp-02.demo.local') $null 'x' $false
            Assert-TestQueueDone
        }

        It 'Forgets the answer when the scope''s read comes in, and keeps it when that read fails' {
            $page = $script:DhcpPage
            Set-TestAnswer '10.0.8.20'
            Wait-DhcpPage
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.8.0').Problem | Should -Not -BeNullOrEmpty
            $page.Find.Reservation.IPAddress | Should -BeExactly '10.0.8.20'
            Remove-Item Env:\REPERE_FAKEAD_DHCP_UNREACHABLE
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.8.0').Problem | Should -BeExactly ''
            $page.Find | Should -BeNullOrEmpty
            Assert-TestQueueDone
        }
    }

    Context 'The card of an address, and its row' {
        BeforeAll {
            function Get-TestCard {
                if ($script:Root.FindName('dhcp_answer').Visibility -ne 'Visible') { return }
                [pscustomobject]@{ Title = $script:Root.FindName('dhcp_answer_title').Text; Detail = $script:Root.FindName('dhcp_answer_detail').Text }
            }
            function Get-TestSelected([string]$Prefix = 'dhcp') { @($script:Root.FindName("$($Prefix)_grid").SelectedItems | ForEach-Object { $_.IPAddress }) }
            function Search-TestAddress([string]$Address) {
                Set-TestSearch $Address
                Wait-DhcpPage
            }
            function Show-TestWindow([double]$Height) {
                # The page in a window off the screen that never takes the focus: a grid only scrolls to a row once it's in
                # one. The page alone goes there, out of its host.
                $script:Root.Parent.Content = $null
                $window = [System.Windows.Window]@{ Width = 1400; Height = $Height; Left = -3000; Top = 0; ShowActivated = $false; ShowInTaskbar = $false }
                $window.Content = $script:Root
                $window.Show()
                $window.UpdateLayout()
                $window.Dispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
                $window
            }
            function Close-TestWindow($Window) {
                $Window.Content = $null
                $Window.UpdateLayout()
                $Window.Close()
                # WPF lays an element taken out of a window out again only once it has a parent: the tests that follow size the page.
                $null = [System.Windows.Controls.Border]@{ Child = $script:Root }
            }
            function Close-TestCard { $script:Root.FindName('dhcp_answer_close').RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent)) }
            function Get-TestFindWanted { @($script:DhcpPage.Queue.Wanted | Where-Object { $_ -like 'find|*' }) }
        }
        BeforeEach {
            Enter-DhcpPage
            Wait-DhcpPage
        }

        It 'Says <Address> above its scope: <Title>' -ForEach @(
            @{ Address = '10.0.1.14'; Title = '10.0.1.14 : ORD-04'; Detail = '^Actif · 00-15-5D-0A-12-04 · expire dans 14 h · Postes, sur DHCP-0[12]$'; Scope = 'Postes'; Row = $true; Warn = $false }
            @{ Address = '10.0.1.61'; Title = '10.0.1.61 : appareil sans nom'; Detail = '^Actif · 3C-52-82-77-E1-61 · expire .+ · Postes, sur DHCP-0[12]$'; Scope = 'Postes'; Row = $true; Warn = $false }
            @{ Address = '10.0.1.18'; Title = '10.0.1.18 : ORD-08'; Detail = '^Réservé · 00-15-5D-0A-12-08 · n''expire pas · Postes, sur DHCP-0[12]$'; Scope = 'Postes'; Row = $true; Warn = $false }
            @{ Address = '10.0.1.19'; Title = '10.0.1.19 : dernier bail, ORD-09'; Detail = '^Expiré · 00-15-5D-0A-12-09 · expiré il y a 3 mois · Postes, sur DHCP-0[12]$'; Scope = 'Postes'; Row = $true; Warn = $false }
            @{ Address = '10.0.1.70'; Title = '10.0.1.70 : appareil sans nom'; Detail = '^Offert · 00-0C-29-6E-41-70 · Postes, sur DHCP-0[12]$'; Scope = 'Postes'; Row = $true; Warn = $false }
            @{ Address = '10.0.1.71'; Title = '10.0.1.71 : adresse refusée'; Detail = '^Adresse refusée par un client : conflit d''adresse \? · Postes, sur DHCP-0[12]$'; Scope = 'Postes'; Row = $true; Warn = $true }
            @{ Address = '10.0.8.20'; Title = '10.0.8.20 : réservée pour IMP-ARCHIVE'; Detail = '^Aucun bail en ce moment · 00-17-C8-3A-5E-14 · Imprimantes, sur DHCP-0[12]$'; Scope = 'Imprimantes'; Row = $false; Warn = $false }
            @{ Address = '10.0.1.150'; Title = '10.0.1.150 : aucun bail'; Detail = '^Dans la plage de Postes \(10\.0\.1\.10 – 10\.0\.1\.209\)$'; Scope = 'Postes'; Row = $false; Warn = $false }
            @{ Address = '10.0.1.5'; Title = '10.0.1.5 : aucun bail'; Detail = '^Hors de la plage de Postes \(10\.0\.1\.10 – 10\.0\.1\.209\) : une adresse fixe, si un appareil l''utilise$'; Scope = 'Postes'; Row = $false; Warn = $false }
            @{ Address = '10.0.22.5'; Title = '10.0.22.5 : aucun bail'; Detail = '^Nord – Wi-Fi est inactive$'; Scope = 'Nord – Wi-Fi'; Row = $false; Warn = $false }
        ) {
            $script:Root.Resources['R.Accent'] = [System.Windows.Media.Brushes]::Blue
            $script:Root.Resources['R.WarnBorder'] = [System.Windows.Media.Brushes]::Red
            try {
                Search-TestAddress $Address
                $script:Root.FindName('dhcp_title').Text | Should -BeExactly $Scope
                $card = Get-TestCard
                $card.Title | Should -BeExactly $Title
                $card.Detail | Should -Match $Detail
                $script:Root.FindName('dhcp_answer_title').ToolTip | Should -BeExactly $Title
                $border = if ($Warn) { [System.Windows.Media.Brushes]::Red } else { [System.Windows.Media.Brushes]::Blue }
                $script:Root.FindName('dhcp_answer').BorderBrush | Should -Be $border
                # Its row, where it has one, selected among the others, which all stay.
                if ($Row) { Get-TestSelected | Should -Be $Address } else { @(Get-TestSelected).Count | Should -Be 0 }
                $script:DhcpPage.SelectAddress | Should -BeExactly $(if ($Row) { '' } else { $Address }) -Because 'the other view may have it'
                $script:Root.FindName('dhcp_filter').Text | Should -BeExactly ''
                @($script:DhcpPage.Leases.View).Count | Should -Be @((Get-DhcpScopeRead (Get-DhcpSelectedScope)).Leases).Count
            }
            finally {
                $script:Root.Resources.Remove('R.Accent')
                $script:Root.Resources.Remove('R.WarnBorder')
            }
        }

        It 'Says an address excluded once the scope''s exclusions are in, without reading them itself' {
            $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
            Search-TestAddress '10.0.1.105'
            (Get-TestCard).Detail | Should -BeExactly 'Dans la plage de Postes (10.0.1.10 – 10.0.1.209)'
            $scope = Get-DhcpSelectedScope
            $range = [pscustomobject]@{ Start = (ConvertTo-DhcpAddressNumber '10.0.1.100'); End = (ConvertTo-DhcpAddressNumber '10.0.1.109') }
            Set-DhcpExclusionCache ([pscustomobject]@{ Server = $scope.Server; ScopeId = $scope.ScopeId; Exclusions = @($range); Problem = ''; ReadAt = [datetime]::Now })
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            (Get-TestCard).Title | Should -BeExactly '10.0.1.105 : aucun bail'
            (Get-TestCard).Detail | Should -BeExactly 'Exclue de la plage de Postes'
            if (Test-Path $env:REPERE_FAKEAD_DHCP_LOG) { @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG) -match 'ExclusionRange' | Should -BeNullOrEmpty }
        }

        It 'Selects the row alone, with the 16 others still there, and scrolls it into view' {
            $grid = $script:Root.FindName('dhcp_grid')
            # Too low for the 17 rows: the last one is out of sight until it's brought into view.
            $window = Show-TestWindow 430
            try {
                Get-DhcpGridScroll $grid | Should -Be 0
                $grid.SelectAll()
                Search-TestAddress '10.0.1.71'
                $window.UpdateLayout()
                Get-TestSelected | Should -Be '10.0.1.71'
                @($script:DhcpPage.Leases.View).Count | Should -Be 17
                Get-DhcpGridScroll $grid | Should -BeGreaterThan 0
            }
            finally { Close-TestWindow $window }
        }

        It 'Checks an address of a scope read a while ago with the server: a lease made since is answered, and its row read' {
            $page = $script:DhcpPage
            $read = Get-DhcpScopeRead (Get-DhcpSelectedScope)
            $read.Leases = @($read.Leases | Where-Object IPAddress -NE '10.0.1.14')
            $read.ReadAt = [datetime]::Now.AddHours(-3)
            $page.ReadVersion++
            Update-DhcpView
            $script:said = [System.Collections.Generic.List[string]]::new()
            Mock Send-DhcpAnswerEvent { if ($Element.Name -eq 'dhcp_answer_title') { $script:said.Add($Element.Text) } }
            Set-TestSearch '10.0.1.14'
            (Get-TestCard).Detail | Should -BeExactly 'Lecture…'
            Wait-DhcpPage
            (Get-TestCard).Title | Should -BeExactly '10.0.1.14 : ORD-04'
            $script:said | Should -Be '10.0.1.14 : ORD-04' -Because 'what the old rows said is never told'
            Get-TestSelected | Should -Be '10.0.1.14'
            @($page.Leases.Rows).Count | Should -Be 17
            $page.Queue.Wanted.Count | Should -Be 0
        }

        It 'Reads no more than the address, and the gateway and DNS once for the scope, when the rows on show still say the same' {
            $page = $script:DhcpPage
            $read = Get-DhcpScopeRead (Get-DhcpSelectedScope)
            $read.ReadAt = [datetime]::Now.AddHours(-3)
            $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"
            Search-TestAddress '10.0.1.14'
            $log = @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG)
            $log[0] | Should -BeLike 'Get-DhcpServerv4Lease * -IPAddress 10.0.1.14'
            @($log | Select-Object -Skip 1 | ForEach-Object { ($_ -split ' ')[0] }) | Should -Be 'Get-DhcpServerv4OptionValue', 'Get-DhcpServerv4OptionValue' -Because 'its row is selected'
            (Get-TestCard).Detail | Should -Not -BeLike '* lu *' -Because 'the server has just said it'
            Get-TestSelected | Should -Be '10.0.1.14'
            # Within the minute, what was read is recent enough.
            $read.ReadAt = [datetime]::Now.AddSeconds(-30)
            Search-TestAddress '10.0.1.15'
            @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG).Count | Should -Be $log.Count
            $page.Queue.Wanted.Count | Should -Be 0
        }

        It 'Says what was read a while ago, and when, if the server no longer answers' {
            $read = Get-DhcpScopeRead (Get-DhcpSelectedScope)
            $read.ReadAt = [datetime]::Now.AddHours(-3)
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            Search-TestAddress '10.0.1.14'
            (Get-TestCard).Title | Should -BeExactly '10.0.1.14 : ORD-04'
            (Get-TestCard).Detail | Should -BeLike '* · lu il y a 3 h'
            @($script:DhcpPage.Leases.Rows).Count | Should -Be 17 -Because 'the rows stay'
            $script:DhcpPage.Queue.Wanted.Count | Should -Be 0
        }

        It 'Answers again on Entrée once its card was closed' {
            Mock Set-GridFocus {}
            Search-TestAddress '10.0.1.14'
            Close-TestCard
            Get-TestCard | Should -BeNullOrEmpty
            Open-DhcpFound
            (Get-TestCard).Title | Should -BeExactly '10.0.1.14 : ORD-04'
            Should -Invoke Set-GridFocus -Times 1 -Exactly -ParameterFilter { $Item.IPAddress -eq '10.0.1.14' }
            Wait-DhcpPage
        }

        It 'Tells a screen reader of a reservation once, though its name comes with the scope''s rows' {
            Mock Send-DhcpAnswerEvent {}
            Search-TestAddress '10.0.8.20'
            (Get-TestCard).Title | Should -BeExactly '10.0.8.20 : réservée pour IMP-ARCHIVE'
            Should -Invoke Send-DhcpAnswerEvent -Times 1 -Exactly -ParameterFilter { $Element.Name -eq 'dhcp_answer_title' }
        }

        It 'Shows no card for an address no scope holds' {
            Search-TestAddress '10.9.9.9'
            Get-TestCard | Should -BeNullOrEmpty
            $script:DhcpPage.Answer | Should -BeExactly ''
            @(Get-TestSelected).Count | Should -Be 0
        }

        It 'Selects the reservation''s row in Réservations; an address without one, in Baux once that shows' {
            Set-DhcpMode 'Reservations'
            Search-TestAddress '10.0.1.18'
            Get-TestSelected 'dhcpr' | Should -Be '10.0.1.18'
            $script:DhcpPage.Mode | Should -Be 'Reservations'
            Search-TestAddress '10.0.1.14'
            (Get-TestCard).Title | Should -BeExactly '10.0.1.14 : ORD-04'
            @(Get-TestSelected 'dhcpr' | Where-Object { $_ -eq '10.0.1.14' }).Count | Should -Be 0
            Set-DhcpMode 'Leases'
            Get-TestSelected | Should -Be '10.0.1.14' -Because 'it had no row in the view shown then'
            Set-DhcpMode 'Reservations'
            @(Get-TestSelected 'dhcpr').Count | Should -Be 0 -Because 'a row chosen before would be another device''s than the card''s'
        }

        It 'Selects nothing when a column filter hides the row, and still answers' {
            $page = $script:DhcpPage
            $state = $page.Leases.ColumnFilter
            $rule = New-ColumnFilterRule $state.Specs['Name'] 'Contains'
            $rule.Text = 'ORD-01'
            $state.Active['Name'] = $rule
            $state.List = @($state.Active.Values)
            try {
                Update-PageFilter $page.Leases
                Search-TestAddress '10.0.1.14'
                (Get-TestCard).Title | Should -BeExactly '10.0.1.14 : ORD-04'
                @(Get-TestSelected).Count | Should -Be 0
                $page.SelectTried | Should -Be 'dhcp' -Because 'it is looked for once in each view'
            }
            finally {
                Clear-ColumnFilter $state
                Update-PageFilter $page.Leases
            }
        }

        It 'Closes the card with <Way>' -ForEach @(
            @{ Way = 'another text searched'; Do = { Set-TestSearch 'salles' } }
            @{ Way = 'the search emptied'; Do = { Clear-DhcpSearch } }
            @{ Way = 'Échap'; Do = { Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::None }; Invoke-DhcpKey ([pscustomobject]@{ Key = [System.Windows.Input.Key]::Escape; Handled = $false }) } }
            @{ Way = 'its ×'; Do = { Close-TestCard } }
            @{ Way = 'a scope chosen that does not hold the address'; Do = { Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0' } }
            @{ Way = 'its server removed'; Do = { Remove-TestServer 'DHCP-01 ⇄ DHCP-02' } }
            @{ Way = 'everything read again without its scope'; Do = { $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'; Invoke-DhcpRefresh; Wait-DhcpPage } }
        ) {
            Search-TestAddress '10.0.1.14'
            Get-TestCard | Should -Not -BeNullOrEmpty
            & $Do
            Get-TestCard | Should -BeNullOrEmpty
            $script:DhcpPage.Answer | Should -BeExactly ''
            $script:DhcpPage.AnswerScope | Should -BeExactly ''
            Wait-DhcpPage
            Get-TestCard | Should -BeNullOrEmpty -Because 'nothing brings it back'
            $script:DhcpPage.Queue.Wanted.Count | Should -Be 0
        }

        It 'Takes the address out of the line when its card is closed, or another text searched, before its turn' {
            Mock Start-DhcpItemRead {}
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Set-TestSearch '10.0.8.20'
            @(Get-TestFindWanted).Count | Should -Be 1
            Close-TestCard
            @(Get-TestFindWanted).Count | Should -Be 0
            Set-TestSearch ''
            Set-TestSearch '10.0.8.20'
            @(Get-TestFindWanted).Count | Should -Be 1
            Set-TestSearch 'salles'
            @(Get-TestFindWanted).Count | Should -Be 0 -Because 'a new text ends the answer before'
        }

        It 'Closes the card of a server removed while other servers are still to be read' {
            Search-TestAddress '10.0.1.14'
            $pair = @(Get-DhcpPickGroup | Where-Object { $_.Label -eq 'DHCP-01 ⇄ DHCP-02' })
            Mock Test-DhcpReadPending { $true }
            Set-DhcpPick @() $pair
            Get-TestCard | Should -BeNullOrEmpty
            $script:DhcpPage.Answer | Should -BeExactly ''
        }

        It 'Keeps the card through F5, Ctrl+F5, the other view and the filter' {
            Search-TestAddress '10.0.1.14'
            $title = '10.0.1.14 : ORD-04'
            Invoke-DhcpScopeRefresh
            (Get-TestCard).Title | Should -BeExactly $title -Because 'the old rows stay while F5 reads'
            Wait-DhcpPage
            (Get-TestCard).Title | Should -BeExactly $title
            Invoke-DhcpRefresh
            (Get-TestCard).Title | Should -BeExactly '10.0.1.14'
            (Get-TestCard).Detail | Should -BeExactly 'Lecture…'
            Wait-DhcpPage
            (Get-TestCard).Title | Should -BeExactly $title
            Set-DhcpMode 'Reservations'
            (Get-TestCard).Title | Should -BeExactly $title
            Set-DhcpMode 'Leases'
            $script:Root.FindName('dhcp_filter').Text = 'ord-01'
            (Get-TestCard).Title | Should -BeExactly $title
            Select-DhcpScope $script:DhcpPage.Selected
            (Get-TestCard).Title | Should -BeExactly $title -Because 'its own scope, clicked'
        }

        It 'Leaves the user''s own selection alone after F5, a redraw and the clock' {
            Search-TestAddress '10.0.1.14'
            $grid = $script:Root.FindName('dhcp_grid')
            $grid.SelectedItem = @($script:DhcpPage.Leases.Rows | Where-Object IPAddress -EQ '10.0.1.20')[0]
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            Get-TestSelected | Should -Be '10.0.1.20'
            Update-DhcpView
            Update-DhcpClock ([datetime]::Now.AddHours(1))
            Get-TestSelected | Should -Be '10.0.1.20'
            $grid.UnselectAll()
            Update-DhcpView
            @(Get-TestSelected).Count | Should -Be 0
        }

        It 'Tells a screen reader of each answer once: not « Lecture… », nor the clock''s times' {
            Mock Send-DhcpAnswerEvent {}
            $title = $script:Root.FindName('dhcp_answer_title')
            [System.Windows.Automation.AutomationProperties]::GetLiveSetting($title) | Should -Be 'Polite'
            # An address of a scope still to be read: asked on its own, then in the scope's rows, the same answer twice.
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            Set-TestSearch '10.0.4.10'
            (Get-TestCard).Detail | Should -BeExactly 'Lecture…'
            Should -Invoke Send-DhcpAnswerEvent -Times 0 -Exactly
            Wait-DhcpPage
            Should -Invoke Send-DhcpAnswerEvent -Times 1 -Exactly -ParameterFilter { $Element.Name -eq 'dhcp_answer_title' }
            Search-TestAddress '10.0.1.14'
            Should -Invoke Send-DhcpAnswerEvent -Times 2 -Exactly -ParameterFilter { $Element.Name -eq 'dhcp_answer_title' }
            $card = Get-TestCard
            [System.Windows.Automation.AutomationProperties]::GetName($title) | Should -BeExactly "$($card.Title) · $($card.Detail)"
            Update-DhcpClock ([datetime]::Now.AddHours(1))
            (Get-TestCard).Detail | Should -BeLike '*expire dans 13 h*' -Because 'the clock words it again'
            [System.Windows.Automation.AutomationProperties]::GetName($title) | Should -BeLike '*expire dans 13 h*'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            Invoke-DhcpRefresh
            Wait-DhcpPage
            Should -Invoke Send-DhcpAnswerEvent -Times 2 -Exactly -ParameterFilter { $Element.Name -eq 'dhcp_answer_title' } -Because 'the same answer, read again'
            Close-TestCard
            Set-TestSearch ''
            Search-TestAddress '10.0.1.14'
            Should -Invoke Send-DhcpAnswerEvent -Times 3 -Exactly -ParameterFilter { $Element.Name -eq 'dhcp_answer_title' } -Because 'searched anew'
        }

        It 'Words the answer again on every call of the clock, a long list''s too' {
            Search-TestAddress '10.0.1.14'
            Mock Update-DhcpAnswer {}
            $script:DhcpPage.ClockTurn = 1
            foreach ($turn in 1..3) { Update-DhcpClock }
            Should -Invoke Update-DhcpAnswer -Times 3 -Exactly
        }

        It 'Looks the lease up again only when what it is made from changes' {
            Search-TestAddress '10.0.1.14'
            Mock Get-DhcpAnswerState { [pscustomobject]@{ State = 'Reading'; Row = $null; Problem = ''; Server = ''; ReadAt = $null } }
            Update-DhcpView
            Update-DhcpClock
            Should -Invoke Get-DhcpAnswerState -Times 0 -Exactly
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            Update-DhcpView
            Should -Invoke Get-DhcpAnswerState -Times 1 -Exactly
            $script:DhcpPage.Find = [pscustomobject]@{ Key = 'find|x'; Server = ''; Lease = $null; Reservation = $null; Problem = ''; ReadAt = [datetime]::Now }
            Update-DhcpView
            Should -Invoke Get-DhcpAnswerState -Times 2 -Exactly
        }

        It 'Sets a name a device gave as text, braces and markup included' {
            Search-TestAddress '10.0.1.14'
            @($script:DhcpPage.Leases.Rows | Where-Object IPAddress -EQ '10.0.1.14')[0].Name = '<Button Content="{0}"/>_x'
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            (Get-TestCard).Title | Should -BeExactly '10.0.1.14 : <Button Content="{0}"/>_x'
        }

        It 'Gives the keys to the row on Entrée, so that ↓ goes on from it' {
            $grid = $script:Root.FindName('dhcp_grid')
            $script:Focused = $null
            # The keys themselves are not moved: the tests have no window that takes them.
            Mock Set-GridFocus { $script:Focused = $Item }
            Mock Set-ResultFocus {}
            Set-TestSearch '10.0.1.14'
            # Another row chosen since: Entrée is asked for the address's.
            $grid.SelectedItem = @($script:DhcpPage.Leases.Rows)[0]
            Open-DhcpFound
            Get-TestSelected | Should -Be '10.0.1.14'
            Should -Invoke Set-GridFocus -Times 1 -Exactly
            $script:Focused.IPAddress | Should -BeExactly '10.0.1.14' -Because 'a grid''s arrows start from the cell with the keys'
            Should -Invoke Set-ResultFocus -Times 0 -Exactly -Because 'it would unselect the row'
        }

        It 'Leaves the keys in the search box: selecting the row moves them only within a grid that has them' {
            $script:Focused = $null
            Mock Set-GridFocus { $script:Focused = $Item }
            Search-TestAddress '10.0.1.14'
            Get-TestSelected | Should -Be '10.0.1.14'
            Should -Invoke Set-GridFocus -Times 0 -Exactly
            $script:Root.FindName('dhcp_grid').CurrentCell.Item.IPAddress | Should -BeExactly '10.0.1.14'
            Mock Test-DhcpGridKeys { $true }
            Search-TestAddress '10.0.1.20'
            $script:Focused.IPAddress | Should -BeExactly '10.0.1.20' -Because 'the grid that has the keys goes on from the row'
        }

        It 'Leaves the keys in the box on Entrée while the scope is not read' {
            Mock Set-GridFocus {}
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Wait-DhcpPage
            Set-TestSearch '10.0.8.20'
            Open-DhcpFound
            Should -Invoke Set-GridFocus -Times 0 -Exactly
            Wait-DhcpPage
            Should -Invoke Set-GridFocus -Times 0 -Exactly -Because 'the rows that come later take no keys'
        }

        It 'Selects the row of an address in a long list whose filter was <When>' -ForEach @(
            @{ When = 'still to be applied'; Apply = $false }
            @{ When = 'applied'; Apply = $true }
        ) {
            $env:REPERE_FAKEAD_DHCP_LEASES = '3000'
            Invoke-DhcpRefresh
            Wait-DhcpPage
            Select-DhcpScope 'dhcp-nord.nord.demo.local|172.21.0.0'
            Wait-DhcpPage
            $page = $script:DhcpPage
            $address = @($page.Leases.Rows)[1200].IPAddress
            $script:Root.FindName('dhcp_filter').Text = 'poste-0001'
            $page.FilterTimer.IsEnabled | Should -BeTrue
            if ($Apply) {
                $page.FilterTimer.Stop()
                Update-PageFilter $page.Leases
                @($page.Leases.View).Count | Should -BeLessThan 11
            }
            Set-TestSearch $address
            $script:Root.FindName('dhcp_filter').Text | Should -BeExactly ''
            $page.FilterTimer.IsEnabled | Should -BeFalse -Because 'applied at once'
            @($page.Leases.View).Count | Should -Be 3000
            Get-TestSelected | Should -Be $address
        }

        It 'Answers before the scope''s rows are in, then selects the row once they are' {
            $env:REPERE_FAKEAD_DHCP_LEASES = '1500'
            Invoke-DhcpRefresh
            Wait-DhcpPage
            $env:REPERE_FAKEAD_DHCP_DELAY = '1'
            Set-TestSearch '172.21.0.2'
            (Get-TestCard).Detail | Should -BeExactly 'Lecture…'
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            while ($watch.Elapsed.TotalSeconds -lt 30 -and (Get-TestCard).Detail -eq 'Lecture…') { Start-Sleep -Milliseconds 50; Complete-BackgroundRead }
            (Get-TestCard).Title | Should -BeLike '172.21.0.2 : *'
            Get-DhcpScopeRead (Get-DhcpSelectedScope) | Should -BeNullOrEmpty -Because 'the address is asked before the scope''s rows'
            @($script:DhcpPage.Leases.Rows).Count | Should -Be 0
            $script:DhcpPage.SelectAddress | Should -BeExactly '172.21.0.2' -Because 'its row is still to come'
            Wait-DhcpPage
            Get-TestSelected | Should -Be '172.21.0.2'
            $script:DhcpPage.SelectAddress | Should -BeExactly ''
        }

        It 'Draws the card again without looking through the scope''s leases when nothing changed' {
            $env:REPERE_FAKEAD_DHCP_LEASES = '1500'
            Invoke-DhcpRefresh
            Wait-DhcpPage
            Search-TestAddress '172.21.4.200'
            @($script:DhcpPage.Leases.Rows).Count | Should -Be 1500
            Get-TestSelected | Should -Be '172.21.4.200'
            Mock Get-DhcpAnswerState {}
            Update-DhcpAnswer
            Should -Invoke Get-DhcpAnswerState -Times 0 -Exactly
        }
    }

    Context 'Passerelle et DNS' {
        BeforeAll {
            function Start-TestLog { $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log" }
            function Get-TestOptionCall { @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG -ErrorAction Ignore | Where-Object { $_ -like 'Get-DhcpServerv4OptionValue *' }) }
            function Get-TestOptionShown { $script:Root.FindName('dhcp_options').Text }
            function Select-TestRow([string]$Grid = 'dhcp') { $script:Root.FindName("${Grid}_grid").SelectedIndex = 0 }
        }
        BeforeEach {
            Start-TestLog
            Enter-DhcpPage
            Wait-DhcpPage
        }

        It 'Asks nothing until a lease is selected, then says them, with no row moved' {
            Get-TestOptionShown | Should -BeExactly ''
            $line = $script:Root.FindName('dhcp_options')
            $line.Visibility | Should -Be 'Visible' -Because 'its room is kept'
            Get-TestOptionCall | Should -BeNullOrEmpty
            Select-TestRow
            Get-TestOptionShown | Should -BeExactly 'Passerelle et DNS : lecture…'
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeExactly 'Passerelle : 10.0.1.1 · DNS : 10.0.0.10, 10.0.0.11'
            $line.ToolTip | Should -BeExactly $line.Text
            @(Get-TestOptionCall).Count | Should -Be 2
        }

        It 'Asks once for all the rows of a scope, leases, reservations and squares' {
            Select-TestRow
            Wait-DhcpPage
            Start-TestLog
            $script:Root.FindName('dhcp_grid').SelectedIndex = 1
            Set-DhcpMode 'Reservations'
            Select-TestRow 'dhcpr'
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeLike 'Passerelle : 10.0.1.1 *'
            Get-TestOptionCall | Should -BeNullOrEmpty
        }

        It 'A reservation selected asks for them too' {
            Set-DhcpMode 'Reservations'
            Get-TestOptionCall | Should -BeNullOrEmpty
            Select-TestRow 'dhcpr'
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeLike 'Passerelle : 10.0.1.1 *'
        }

        It 'Another scope asks nothing until one of its rows is selected, and the first one keeps its line' {
            Select-TestRow
            Wait-DhcpPage
            Start-TestLog
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeExactly ''
            Get-TestOptionCall | Should -BeNullOrEmpty
            Select-TestRow
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeExactly 'Passerelle : 10.0.4.1 · DNS : 9.9.9.9, 149.112.112.112'
            Start-TestLog
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeLike 'Passerelle : 10.0.1.1 *'
            Get-TestOptionCall | Should -BeNullOrEmpty
        }

        It 'F5 and Tout actualiser read them again once asked for, not before' {
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            Get-TestOptionCall | Should -BeNullOrEmpty
            Select-TestRow
            Wait-DhcpPage
            foreach ($refresh in 'Invoke-DhcpScopeRefresh', 'Invoke-DhcpRefresh') {
                Start-TestLog
                & $refresh
                Wait-DhcpPage
                @(Get-TestOptionCall).Count | Should -Be 2 -Because $refresh
                Get-TestOptionShown | Should -BeLike 'Passerelle : 10.0.1.1 *' -Because $refresh
            }
        }

        It 'Asks the failover partner when the server doesn''t answer' {
            # As if the rows came from the server they're kept under, whichever of the two answered first.
            $read = Get-DhcpScopeRead (Get-DhcpSelectedScope)
            $read.PSObject.Properties.Remove('From')
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = $read.Server
            Select-TestRow
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeExactly 'Passerelle : 10.0.1.1 · DNS : 10.0.0.10, 10.0.0.11'
            @(Get-TestOptionCall)[0] | Should -BeLike "*$($read.Server)*"
            @(Get-TestOptionCall)[-1] | Should -Not -BeLike "*$($read.Server)*"
        }

        It 'Says why they couldn''t be read, and F5 asks again' {
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            Select-TestRow
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeExactly 'Passerelle et DNS non lus : le serveur ne répond pas'
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = $null
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            Get-TestOptionShown | Should -BeLike 'Passerelle : 10.0.1.1 *'
        }

        It 'Tells a screen reader what was read, or why it wasn''t, once and not « lecture… »' {
            $script:said = [System.Collections.Generic.List[string]]::new()
            Mock Send-DhcpAnswerEvent { if ($Element.Name -eq 'dhcp_options') { $script:said.Add($Element.Text) } }
            Select-TestRow
            Get-TestOptionShown | Should -BeExactly 'Passerelle et DNS : lecture…'
            $script:said.Count | Should -Be 0
            Wait-DhcpPage
            $script:said | Should -Be 'Passerelle : 10.0.1.1 · DNS : 10.0.0.10, 10.0.0.11'
            Update-DhcpView
            $script:said.Count | Should -Be 1 -Because 'the page drawn again says nothing new'
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = $null
            Wait-DhcpPage
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            Select-TestRow
            Wait-DhcpPage
            $script:said[-1] | Should -BeExactly 'Passerelle et DNS non lus : le serveur ne répond pas'
        }

        It 'Says « aucune » and « aucun » for what is set nowhere' {
            Get-DhcpOptionText ([pscustomobject]@{ Gateway = @(); Dns = @(); Problem = '' }) | Should -BeExactly 'Passerelle : aucune · DNS : aucun'
        }
    }

    Context 'The Adresses view' {
        BeforeAll {
            function Start-TestLog { $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log" }
            function Get-TestLog { @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG -ErrorAction Ignore) }
            function Get-TestExclusionCall { @(Get-TestLog | Where-Object { $_ -like 'Get-DhcpServerv4ExclusionRange *' }) }
            function Show-TestAddress {
                # Adresses chosen, as by its button, and what it reads in.
                $script:Root.FindName('dhcp_mode_addresses').IsChecked = $true
                Wait-DhcpPage
            }
            function Get-TestSquare([string]$Address) { Get-DhcpMapItem (ConvertTo-DhcpAddressNumber $Address) }
            function Select-TestSquare([string]$Address) { $script:Root.FindName('dhcp_map_cells').SelectedItem = Get-TestSquare $Address }
            function Get-TestSquares { @($script:Root.FindName('dhcp_map_cells').Items) }
            function Get-TestAbove { $script:Root.FindName('dhcp_map_text').Text }
            function Show-TestGrandSite([int]$Leases) {
                # The scope that has its /24s, 172.21.0.0/16, with that many leases.
                $env:REPERE_FAKEAD_DHCP_LEASES = "$Leases"
                Invoke-DhcpRefresh
                Wait-DhcpPage
                Show-TestAddress
                Select-DhcpScope 'dhcp-nord.nord.demo.local|172.21.0.0'
                Wait-DhcpPage
            }
            function Set-TestMask([string]$Mask) {
                # The scope shown given another subnet, as a server with such a scope would.
                (Get-DhcpSelectedScope).Mask = $Mask
                $script:DhcpPage.ReadVersion++
                Update-DhcpView
            }
            function Get-TestTiles { @($script:Root.FindName('dhcp_map_blocks').Items) }
            function Set-TestLayout([double]$Width = 1090, [double]$Height = 700) {
                # By the Border a window's test left the page in, when it did: WPF leaves what the page lays out again by itself
                # (the squares, once their size is known) to a parent that was never laid out, and it isn't done.
                $top = if ($script:Root.Parent -is [System.Windows.Controls.Border]) { $script:Root.Parent } else { $script:Root }
                $top.Measure([System.Windows.Size]::new($Width, $Height))
                $top.Arrange([System.Windows.Rect]::new(0, 0, $Width, $Height))
                $top.UpdateLayout()
            }
            function Get-TestCell { $script:Root.FindName('dhcp_map').Resources['Dhcp.CellSize'] }
            function Test-TestSquareLayout([string]$Because) {
                # Every cell is a square, all of one size, 32 a row within the list, and each /24's label is beside its first row.
                $cell = Get-TestCell
                $list = $script:Root.FindName('dhcp_map_cells')
                $boxes = @(foreach ($i in 0..($list.Items.Count - 1)) { $list.ItemContainerGenerator.ContainerFromIndex($i) })
                @($boxes | ForEach-Object { "$($_.ActualWidth) x $($_.ActualHeight)" } | Sort-Object -Unique) | Should -Be "$cell x $cell" -Because $Because
                $spot = { param($element) $at = $element.TranslatePoint([System.Windows.Point]::new(0, 0), $list); "$([Math]::Round($at.X, 2)) $([Math]::Round($at.Y, 2))" }
                & $spot $boxes[31] | Should -Be "$(31 * $cell) 0" -Because $Because
                & $spot $boxes[32] | Should -Be "0 $cell" -Because $Because
                32 * $cell | Should -BeLessOrEqual $list.ActualWidth -Because $Because
                $labels = $script:Root.FindName('dhcp_map_labels')
                foreach ($i in 0..($labels.Items.Count - 1)) {
                    [Math]::Round($labels.ItemContainerGenerator.ContainerFromIndex($i).TranslatePoint([System.Windows.Point]::new(0, 0), $list).Y, 2) | Should -Be (8 * $i * $cell) -Because "label $i, $Because"
                }
            }
            function Send-TestKey([string]$Key, [string]$List = 'tiles') {
                $e = [pscustomobject]@{ Key = [System.Windows.Input.Key]$Key; Handled = $false }
                if ($List -eq 'tiles') { Invoke-DhcpMapTileKey $e } elseif ($List -eq 'squares') { Invoke-DhcpMapKey $e } else { Invoke-DhcpKey $e }
                $e.Handled
            }
            function Open-TestTile([string]$Address) {
                # A tile opened as by a click on it, which the press chooses first.
                $list = $script:Root.FindName('dhcp_map_blocks')
                $list.SelectedItem = @(Get-TestTiles | Where-Object Label -EQ ($Address -replace '\.\d+$', '.x'))[0]
                $script:Root.UpdateLayout()
                $container = $list.ItemContainerGenerator.ContainerFromItem($list.SelectedItem)
                $up = [System.Windows.Input.MouseButtonEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0, [System.Windows.Input.MouseButton]::Left)
                $up.RoutedEvent = [System.Windows.UIElement]::PreviewMouseUpEvent
                $container.RaiseEvent($up)
            }
            function Get-TestBlockShown { if (Test-DhcpMapOpen) { (Get-TestSquares)[0].Address } else { 'tiles' } }
            function Get-TestContainer([int]$Index) { $script:Root.FindName('dhcp_map_blocks').ItemContainerGenerator.ContainerFromIndex($Index) }
            function Get-TestSquareContainer([int]$Index) { $script:Root.FindName('dhcp_map_cells').ItemContainerGenerator.ContainerFromIndex($Index) }
            function Get-TestDrawn {
                # Each square as it's drawn: what it is, what its container says, and how it looks.
                Set-TestLayout
                $list = $script:Root.FindName('dhcp_map_cells')
                for ($i = 0; $i -lt $list.Items.Count; $i++) {
                    $item = $list.Items[$i]
                    $container = Get-TestSquareContainer $i
                    $square = Get-TestElement $container 'Square'
                    $mark = Get-TestElement $container 'Mark'
                    @($item.Number, $item.Address, $item.State, $item.Spoken, $(if ($item.Row) { $item.Row.Name }), $container.ToolTip, [System.Windows.Automation.AutomationProperties]::GetName($container), $container.IsSelected,
                        $container.ActualWidth, $square.Background, $square.BorderBrush, $square.BorderThickness, $mark.Visibility, $mark.Data, $mark.Stroke, $mark.StrokeThickness) -join '|'
                }
            }
            function Reset-TestMap {
                # The map drawn anew, with new squares and the same one chosen.
                $at = $script:DhcpPage.MapAt
                $script:DhcpPage.Map = $null
                $script:Root.FindName('dhcp_map_cells').ItemsSource = $null
                $script:DhcpPage.MapAt = $at
                Update-DhcpMap
            }
            function Set-TestLeases([scriptblock]$Change) {
                # The scope shown read again, its leases copied and passed through $Change.
                $before = Get-DhcpScopeRead (Get-DhcpSelectedScope)
                $read = New-TestScopeRead $before.Server $before.ScopeId @($before.Leases | ForEach-Object { $_.PSObject.Copy() } | ForEach-Object $Change) $before.Reservations
                Set-DhcpScopeCache $read
                $script:DhcpPage.ReadVersion++
                Update-DhcpView
            }
            function Set-TestBrush([string]$Shade) {
                # The theme's colors a square is drawn with, each its own.
                $i = 0
                foreach ($name in 'Accent', 'SuccessText', 'WarnText', 'Surface', 'Control', 'ControlPressed', 'Faint', 'BorderStrong') {
                    $i++
                    $script:Root.Resources["R.$name"] = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString("#$Shade$($i)0"))
                }
            }
            function Get-TestElement($Element, [string]$Name) {
                # An element of a template, by its name, in the tree of $Element.
                if ($Element -is [System.Windows.FrameworkElement] -and $Element.Name -eq $Name) { return $Element }
                for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Element); $i++) {
                    $found = Get-TestElement ([System.Windows.Media.VisualTreeHelper]::GetChild($Element, $i)) $Name
                    if ($found) { return $found }
                }
            }
        }
        BeforeEach {
            Enter-DhcpPage
            Wait-DhcpPage
        }

        It 'Shows the map in place of the grids, without what has no use there, and Baux brings them back' {
            Show-TestAddress
            foreach ($name in 'dhcp_grid', 'dhcpr_grid', 'dhcp_export', 'dhcp_columns', 'dhcp_column_filters', 'dhcpr_columns', 'dhcpr_column_filters', 'dhcp_filter_box') {
                $script:Root.FindName($name).Visibility | Should -Be 'Collapsed' -Because $name
            }
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Visible'
            $script:Root.FindName('dhcp_empty').Visibility | Should -Be 'Collapsed'
            $script:Root.FindName('dhcp_count').Text | Should -Match '^Postes · lu (à l''instant|il y a \d+ min) sur DHCP-0[12]$'
            $script:Root.FindName('dhcp_mode_leases').IsChecked | Should -BeFalse
            $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Collapsed'
            foreach ($name in 'dhcp_grid', 'dhcp_export', 'dhcp_columns', 'dhcp_filter_box') { $script:Root.FindName($name).Visibility | Should -Be 'Visible' -Because $name }
            $script:Root.FindName('dhcp_count').Text | Should -Match '^17 baux · Postes · '
        }

        It 'Reads the exclusions only in Adresses, once, after the scope''s own read' {
            Clear-DhcpCache
            Start-TestLog
            Invoke-DhcpRefresh
            Wait-DhcpPage
            Get-TestExclusionCall | Should -BeNullOrEmpty -Because 'the leases don''t need them'
            Show-TestAddress
            $calls = @(Get-TestExclusionCall)
            $calls.Count | Should -Be 1
            $calls[0] | Should -Match '^Get-DhcpServerv4ExclusionRange -ComputerName dhcp-0[12]\.demo\.local -ScopeId 10\.0\.1\.0$'
            $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
            Show-TestAddress
            @(Get-TestExclusionCall).Count | Should -Be 1 -Because 'they are kept'
            Start-TestLog
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            $log = @(Get-TestLog)
            $lease = [array]::FindIndex([string[]]$log, [Predicate[string]] { $args[0] -like 'Get-DhcpServerv4Lease *10.0.8.0' })
            $excluded = [array]::FindIndex([string[]]$log, [Predicate[string]] { $args[0] -like 'Get-DhcpServerv4ExclusionRange *10.0.8.0' })
            $lease | Should -BeGreaterThan -1
            $excluded | Should -BeGreaterThan $lease
        }

        It 'Reads them again after F5 and after Tout actualiser, once each' {
            Show-TestAddress
            Start-TestLog
            Invoke-DhcpScopeRefresh
            Test-DhcpMapDrawn | Should -BeTrue -Because 'the map drawn stays while it reads'
            Wait-DhcpPage
            @(Get-TestExclusionCall).Count | Should -Be 1
            Start-TestLog
            Invoke-DhcpRefresh
            Wait-DhcpPage
            @(Get-TestExclusionCall).Count | Should -Be 1
            (Get-TestSquares).Count | Should -Be 256
        }

        It 'Asks the failover partner when the scope''s server doesn''t answer for them' {
            $scope = Get-DhcpSelectedScope
            # Its rows from its own server: when the partner's list came in first, they were read from the partner, and so
            # would the exclusions be.
            $read = Get-DhcpScopeRead $scope
            $read.PSObject.Properties.Remove('From')
            $read.Server = $scope.Server
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = $scope.Server
            Start-TestLog
            Show-TestAddress
            @(Get-TestExclusionCall) | Should -Be @(
                "Get-DhcpServerv4ExclusionRange -ComputerName $($scope.Server) -ScopeId 10.0.1.0"
                "Get-DhcpServerv4ExclusionRange -ComputerName $($scope.Partner) -ScopeId 10.0.1.0")
            (Get-DhcpScopeExclusion $scope).Problem | Should -BeNullOrEmpty
            (Get-TestSquare '10.0.1.105').State | Should -Be 'Excluded'
        }

        It 'Keeps a read of them that failed, says so above the map, and asks no more' {
            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01,dhcp-02'
            $scope = Get-DhcpSelectedScope
            $read = Get-DhcpScopeRead $scope
            Start-TestLog
            Show-TestAddress
            $asked = @(Get-TestExclusionCall).Count
            $asked | Should -BeGreaterThan 0
            (Get-DhcpScopeExclusion $scope).Problem | Should -BeExactly 'le serveur ne répond pas'
            Get-TestAbove | Should -BeExactly 'Exclusions non lues : le serveur ne répond pas. Une adresse libre ici peut être exclue.'
            (Get-TestSquare '10.0.1.105').State | Should -Be 'Free'
            Select-TestSquare '10.0.1.105'
            Get-TestAbove | Should -Match '^10\.0\.1\.105 : aucun bail · peut être exclue \(exclusions non lues\) · Dans la plage de Postes '
            Select-TestSquare '10.0.1.14'
            Get-TestAbove | Should -Not -Match 'exclu' -Because 'an address with a lease isn''t a free one'
            [object]::ReferenceEquals((Get-DhcpScopeRead $scope), $read) | Should -BeTrue -Because 'the scope''s own read stays'
            $script:DhcpPage.Refreshing.Count | Should -Be 0
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            Update-DhcpWork
            $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
            Show-TestAddress
            @(Get-TestExclusionCall).Count | Should -Be $asked
        }

        It 'Keeps as failed a read of them that can''t start, once the partner''s couldn''t either' {
            (Get-DhcpScopeRead (Get-DhcpSelectedScope)).PSObject.Properties.Remove('From')
            Mock Start-BackgroundRead { throw 'pas de place' } -ParameterFilter { $Command -eq 'Read-DhcpExclusion' }
            Show-TestAddress
            (Get-DhcpScopeExclusion (Get-DhcpSelectedScope)).Problem | Should -Not -BeNullOrEmpty
            Should -Invoke Start-BackgroundRead -Times 2 -Exactly -ParameterFilter { $Command -eq 'Read-DhcpExclusion' }
            @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0 -Because 'the server is free again'
            Get-TestAbove | Should -Match '^Exclusions non lues : '
        }

        It 'Draws a square an address, 256 for Postes, each in the state Get-DhcpAddressState gives it' {
            Show-TestAddress
            $scope = Get-DhcpSelectedScope
            $map = Get-DhcpAddressMap $scope (Get-DhcpScopeRead $scope) (Get-DhcpScopeExclusion $scope).Exclusions
            $squares = @(Get-TestSquares)
            $squares.Count | Should -Be 256
            $wrong = @($squares | Where-Object { $_.State -ne (Get-DhcpAddressState $map $_.Number) -or $_.Address -ne (ConvertFrom-DhcpAddressNumber $_.Number) })
            $wrong | Should -BeNullOrEmpty
            $states = @{ '10.0.1.0' = 'Outside'; '10.0.1.9' = 'Outside'; '10.0.1.10' = 'Free'; '10.0.1.14' = 'Active'; '10.0.1.18' = 'ActiveReservation'; '10.0.1.19' = 'Expired'
                         '10.0.1.70' = 'Offered'; '10.0.1.71' = 'Declined'; '10.0.1.100' = 'Excluded'; '10.0.1.109' = 'Excluded'; '10.0.1.110' = 'Free'; '10.0.1.209' = 'Free'; '10.0.1.210' = 'Outside' }
            foreach ($address in $states.Keys) { (Get-TestSquare $address).State | Should -Be $states[$address] -Because $address }
            @($script:Root.FindName('dhcp_map_labels').Items | ForEach-Object { "$($_.Text) $($_.Height)" }) | Should -Be "10.0.1.x $(8 * (Get-TestCell))"
        }

        It 'Says each square to a screen reader in a few words: <Spoken>' -ForEach @(
            @{ Address = '10.0.1.14'; Spoken = '10.0.1.14, ORD-04, Actif' }
            @{ Address = '10.0.1.61'; Spoken = '10.0.1.61, Actif' }
            @{ Address = '10.0.1.19'; Spoken = '10.0.1.19, ORD-09, Expiré' }
            @{ Address = '10.0.1.13'; Spoken = '10.0.1.13, Libre' }
            @{ Address = '10.0.1.105'; Spoken = '10.0.1.105, Exclue' }
            @{ Address = '10.0.1.5'; Spoken = '10.0.1.5, Hors de la plage' }
        ) {
            Show-TestAddress
            (Get-TestSquare $Address).Spoken | Should -BeExactly $Spoken
        }

        It 'Says a reservation nobody uses as one, not as a free address' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            Show-TestAddress
            $square = Get-TestSquare '10.0.8.20'
            $square.State | Should -Be 'Reserved'
            $square.Spoken | Should -BeExactly '10.0.8.20, IMP-ARCHIVE, Réservation libre'
        }

        It 'Has in its legend the states the map has, in the table''s order' {
            Show-TestAddress
            @($script:Root.FindName('dhcp_map_legend').Items | ForEach-Object { $_.Text }) |
                Should -Be 'Bail', 'Expiré', 'Réservation utilisée', 'Refusée ou offerte', 'Exclue', 'Libre', 'Hors de la plage'
        }

        It 'Says above the map the longest free stretch, then the square chosen as the card would' {
            Show-TestAddress
            Get-TestAbove | Should -BeExactly 'Plus longue plage libre : 10.0.1.110 – 10.0.1.209 (100)'
            $button = $script:Root.FindName('dhcp_map_free')
            $button.Content | Should -BeExactly 'Première adresse libre'
            $button.IsEnabled | Should -BeTrue
            Select-TestSquare '10.0.1.14'
            $script:DhcpPage.MapAt | Should -Be (ConvertTo-DhcpAddressNumber '10.0.1.14')
            Get-TestAbove | Should -Match '^10\.0\.1\.14 : ORD-04 · Actif · 00-15-5D-0A-12-04 · expire dans 14 h · Postes, sur DHCP-0[12]$'
            $button.Content | Should -BeExactly 'Adresse libre suivante'
            Select-TestSquare '10.0.1.150'
            Get-TestAbove | Should -BeExactly '10.0.1.150 : aucun bail · Dans la plage de Postes (10.0.1.10 – 10.0.1.209)'
            Select-TestSquare '10.0.1.255'
            Get-TestAbove | Should -Match '^10\.0\.1\.255 : .*diffusion'
        }

        It 'Works the map out once for a scope and what was read of it, never for a choice or the clock' {
            Show-TestAddress
            $items = $script:DhcpPage.Map.Items
            Mock Get-DhcpAddressMap { throw 'worked out again' }
            Select-TestSquare '10.0.1.14'
            Update-DhcpClock ([datetime]::Now.AddMinutes(5))
            Update-DhcpGrid
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            [object]::ReferenceEquals($script:DhcpPage.Map.Items, $items) | Should -BeTrue -Because 'nothing of this scope was read again'
            Should -Invoke Get-DhcpAddressMap -Times 0 -Exactly
        }

        It 'Keeps the square chosen after F5, and forgets it with another scope' {
            Show-TestAddress
            Select-TestSquare '10.0.1.14'
            $read = $script:DhcpPage.Map.Read
            $items = $script:DhcpPage.Map.Items
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            [object]::ReferenceEquals($script:DhcpPage.Map.Read, $read) | Should -BeFalse -Because 'read again'
            [object]::ReferenceEquals($script:DhcpPage.Map.Items, $items) | Should -BeTrue -Because 'the same squares, brought up to date'
            $lease = $script:DhcpPage.Map.Read.Leases | Where-Object IPAddress -EQ '10.0.1.14'
            [object]::ReferenceEquals($script:Root.FindName('dhcp_map_cells').SelectedItem.Row, $lease) | Should -BeTrue -Because 'its lease is the new read''s'
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.14'
            Get-TestAbove | Should -Match '^10\.0\.1\.14 : ORD-04 '
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            $script:DhcpPage.MapAt | Should -BeNullOrEmpty
            $script:Root.FindName('dhcp_map_cells').SelectedItem | Should -BeNullOrEmpty
            Get-TestAbove | Should -Match '^Plus longue plage libre : 10\.0\.8\.'
        }

        Context 'Squares changed in place' {
            BeforeEach {
                Set-TestBrush '1020'
                Show-TestAddress
                Set-TestLayout
            }
            AfterEach { foreach ($key in @($script:Root.Resources.Keys | Where-Object { $_ -like 'R.*' })) { $script:Root.Resources.Remove($key) } }

            It 'After F5, in <Case>, the squares and the choice stay, and all of it is as if drawn anew' -ForEach @(
                @{ Case = 'sight'; Before = {}; After = {} }
                @{ Case = 'another theme since'; Before = {}; After = { Set-TestBrush 'A0B0' } }
                @{ Case = 'a window made narrower since'; Before = {}; After = { Set-TestLayout 800; Set-TestLayout } }
                @{ Case = 'a map hidden by Baux'; Before = { Set-DhcpMode 'Leases' }; After = { Set-DhcpMode 'Addresses' } }
            ) {
                $came = (Get-TestSquares)[17].Row
                Set-TestLeases { if ($_.IPAddress -ne '10.0.1.17') { $_ } }
                (Get-TestSquares)[17].State | Should -BeExactly 'Free'
                Select-TestSquare '10.0.1.14'
                $containers = @(foreach ($i in 0..255) { Get-TestSquareContainer $i })
                . $Before
                # A lease that ends, one renamed, one gone and one that wasn't there.
                Set-TestLeases {
                    if ($_.IPAddress -eq '10.0.1.14') { $_.State = 'Expired'; $_.StateText = 'Expiré'; $_; $came }
                    elseif ($_.IPAddress -eq '10.0.1.15') { $_.Name = 'NEUF'; $_ }
                    elseif ($_.IPAddress -ne '10.0.1.16') { $_ }
                }
                . $After
                $drawn = Get-TestDrawn
                $same = @(foreach ($i in 0..255) { if ([object]::ReferenceEquals((Get-TestSquareContainer $i), $containers[$i])) { $i } }).Count
                $same | Should -Be 256
                $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.14'
                Get-TestAbove | Should -Match '^10\.0\.1\.14 : dernier bail, ORD-04 · Expiré '
                @(foreach ($i in 14, 15, 16, 17) { (Get-TestSquareContainer $i).ToolTip }) | Should -Be @((Get-TestSquares)[14, 15, 16, 17].Spoken)
                (Get-TestSquares)[15].Spoken | Should -BeLike '10.0.1.15, NEUF, *'
                (Get-TestSquares)[16].Spoken | Should -BeExactly '10.0.1.16, Libre'
                [object]::ReferenceEquals((Get-TestSquares)[17].Row, $came) | Should -BeTrue
                Reset-TestMap
                [object]::ReferenceEquals((Get-TestSquareContainer 14), $containers[14]) | Should -BeFalse -Because 'drawn anew, to compare'
                Compare-Object $drawn (Get-TestDrawn) | Should -BeNullOrEmpty
            }

            It 'Changes squares that aren''t laid out yet' {
                Reset-TestMap
                $items = $script:DhcpPage.Map.Items
                [System.Windows.Media.VisualTreeHelper]::GetChildrenCount((Get-TestSquareContainer 14)) | Should -Be 0 -Because 'its template isn''t there yet'
                Set-TestLeases { if ($_.IPAddress -eq '10.0.1.14') { $_.Name = 'NEUF' }; $_ }
                [object]::ReferenceEquals($script:DhcpPage.Map.Items, $items) | Should -BeTrue
                $drawn = Get-TestDrawn
                $drawn[14] | Should -BeLike '*|10.0.1.14, NEUF, Actif|NEUF|10.0.1.14, NEUF, Actif|10.0.1.14, NEUF, Actif|*'
                Reset-TestMap
                Compare-Object $drawn (Get-TestDrawn) | Should -BeNullOrEmpty
            }

            It 'Another scope as large takes them with nothing chosen, from the top, and no address of it is taken for a choice' {
                Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
                Wait-DhcpPage
                Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
                Wait-DhcpPage
                Set-TestLayout 1090 300
                Select-TestSquare '10.0.1.200'
                $scroll = $script:Root.FindName('dhcp_map_scroll')
                $scroll.ScrollToVerticalOffset(30)
                $script:Root.UpdateLayout()
                $scroll.VerticalOffset | Should -Be 30
                $containers = @(foreach ($i in 0..255) { Get-TestSquareContainer $i })
                $said = [System.Collections.Generic.List[string]]::new()
                $note = { $said.Add("$($script:DhcpPage.MapAt)") }.GetNewClosure()
                $list = $script:Root.FindName('dhcp_map_cells')
                $script:DhcpPage.MapAnswered = $false
                $list.Add_SelectionChanged($note)
                try { Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0' }
                finally { $list.Remove_SelectionChanged($note) }
                $said | Should -Be @('') -Because 'the choice ends once, and none is made'
                $script:DhcpPage.MapAnswered | Should -BeFalse
                $script:DhcpPage.MapAt | Should -BeNullOrEmpty
                $list.SelectedIndex | Should -Be -1
                $script:Root.UpdateLayout()
                $scroll.VerticalOffset | Should -Be 0
                [object]::ReferenceEquals((Get-TestSquareContainer 200), $containers[200]) | Should -BeTrue
                Get-TestAbove | Should -Match '^Plus longue plage libre : 10\.0\.8\.'
                $drawn = Get-TestDrawn
                $drawn[200] | Should -BeLike '*|10.0.8.200|*'
                Reset-TestMap
                Compare-Object $drawn (Get-TestDrawn) | Should -BeNullOrEmpty
            }

            It 'Another scope takes new squares once these have had the keys, which Tab would bring back to the last one' {
                Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
                Wait-DhcpPage
                Set-TestLayout
                $container = Get-TestSquareContainer 200
                # As WPF says it, which the tests can't have it do.
                $given = [System.Windows.Input.KeyboardFocusChangedEventArgs]::new([System.Windows.Input.Keyboard]::PrimaryDevice, 0, $null, $container)
                $given.RoutedEvent = [System.Windows.Input.Keyboard]::GotKeyboardFocusEvent
                $container.RaiseEvent($given)
                $script:DhcpPage.MapFocused | Should -BeTrue
                Set-TestLeases { if ($_.IPAddress -eq '10.0.8.20') { $_.Name = 'NEUF' }; $_ }
                [object]::ReferenceEquals((Get-TestSquareContainer 200), $container) | Should -BeTrue -Because 'the same scope read again leaves the keys there'
                Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
                Set-TestLayout
                (Get-TestSquares).Count | Should -Be 256
                [object]::ReferenceEquals((Get-TestSquareContainer 200), $container) | Should -BeFalse
                $script:DhcpPage.MapFocused | Should -BeFalse
            }
        }

        It 'Keeps a square chosen whose lease went away, and says what it is now' {
            Show-TestAddress
            Select-TestSquare '10.0.1.14'
            $scope = Get-DhcpSelectedScope
            $old = Get-DhcpScopeRead $scope
            $read = New-TestScopeRead $old.Server $old.ScopeId @($old.Leases | Where-Object IPAddress -NE '10.0.1.14') $old.Reservations
            Set-DhcpScopeCache $read
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.14'
            $script:Root.FindName('dhcp_map_cells').SelectedItem.State | Should -Be 'Free'
            Get-TestAbove | Should -Match '^10\.0\.1\.14 : aucun bail'
        }

        It 'Draws the 1,024 addresses of a /22, four /24 of them, laid out in under 2 s' {
            Show-TestAddress
            Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
            Wait-DhcpPage
            (Get-TestSquares).Count | Should -Be 1024
            @($script:Root.FindName('dhcp_map_labels').Items | ForEach-Object { "$($_.Text) $($_.Height)" }) | Should -Be @(4..7 | ForEach-Object { "10.0.$_.x $(8 * (Get-TestCell))" })
            # Drawn anew, as on the first time: the squares taken away, then given back and laid out. A wide limit, for a slow
            # machine.
            $list = $script:Root.FindName('dhcp_map_cells')
            $script:DhcpPage.Map = $null
            $list.ItemsSource = $null
            Set-TestLayout 1200 800
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            Update-DhcpMap
            Set-TestLayout 1200 800
            $watch.Elapsed.TotalSeconds | Should -BeLessThan 2
            $list.ItemContainerGenerator.ContainerFromIndex(1023) | Should -Not -BeNullOrEmpty
            Test-TestSquareLayout 'a /22'
        }

        It 'Keeps every cell square in any window, larger in a wider one up to 32 px, and a very large scope on its /24s' {
            Show-TestGrandSite 1500
            $rail = $script:Root.FindName('dhcp_rail_column')
            try {
                foreach ($scope in 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.4.0', 'dhcp-nord.nord.demo.local|172.21.0.0') {
                    Select-DhcpScope $scope
                    Wait-DhcpPage
                    $large = $scope -like '*172.21.0.0'
                    if ($large) {
                        # 1,920 px less the page's margins: its tiles first, as in any window, and squares only in one opened.
                        Set-TestLayout 1888
                        Get-TestBlockShown | Should -BeExactly 'tiles'
                        @(Get-TestTiles).Count | Should -Be 256
                        @(Get-TestSquares).Count | Should -Be 0
                        Open-TestTile '172.21.5.0'
                    }
                    $sizes = foreach ($width in 1090, 1888, 1500, 1090) {
                        Set-TestLayout $width
                        Test-TestSquareLayout "$scope at $width px"
                        Get-TestCell
                    }
                    $sizes[1] | Should -Be 32 -Because "$scope at 1920 px"
                    $sizes[0] | Should -BeLessThan $sizes[1] -Because $scope
                    $sizes[3] | Should -Be $sizes[0] -Because "$scope, the window narrow again"
                    if ($large) {
                        Close-DhcpMapBlock
                        Get-TestBlockShown | Should -BeExactly 'tiles'
                    }
                }
                # The rail at its widest, which leaves the map the least.
                Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
                Wait-DhcpPage
                $rail.Width = [System.Windows.GridLength]::new($script:DhcpRailSize.Most)
                Set-TestLayout
                Test-TestSquareLayout 'the rail at its widest'
            }
            finally { $rail.Width = [System.Windows.GridLength]::new($script:DhcpRailSize.Default) }
        }

        It 'Opens the squares of a tile clicked, with the keys on the first one and none chosen' {
            Show-TestGrandSite 1500
            Set-TestLayout
            Mock Set-DhcpMapFocus {}
            Open-TestTile '172.21.5.0'
            Get-TestBlockShown | Should -BeExactly '172.21.5.0'
            (Get-TestSquares).Count | Should -Be 256
            $script:DhcpPage.MapAt | Should -BeNullOrEmpty
            $script:Root.FindName('dhcp_map_cells').SelectedItem | Should -BeNullOrEmpty
            Should -Invoke Set-DhcpMapFocus -Times 1
            $script:Root.FindName('dhcp_map_back').Visibility | Should -Be 'Visible'
            foreach ($name in 'dhcp_map_scroll', 'dhcp_map_legend') { $script:Root.FindName($name).Visibility | Should -Be 'Visible' -Because $name }
            $script:Root.FindName('dhcp_map_blocks_scroll').Visibility | Should -Be 'Collapsed'
            @($script:Root.FindName('dhcp_map_labels').Items | ForEach-Object Text) | Should -Be '172.21.5.x'
            Get-TestAbove | Should -Match '^(Plus longue plage libre : |Aucune adresse libre)'
            $script:Root.FindName('dhcp_map_free').Content | Should -BeExactly 'Première adresse libre'
        }

        It 'Opens a tile with <Key> as a click does' -ForEach @(@{ Key = 'Enter' }, @{ Key = 'Space' }) {
            Show-TestGrandSite 1500
            $script:Root.FindName('dhcp_map_blocks').SelectedIndex = 7
            Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::None }
            Send-TestKey $Key | Should -BeTrue
            Get-TestBlockShown | Should -BeExactly '172.21.7.0'
            $script:DhcpPage.MapAt | Should -BeNullOrEmpty
        }

        It 'Opens no computer for the second click of a double-click on a tile, which lands on a square' {
            Show-TestGrandSite 1500
            Set-TestLayout
            Open-TestTile '172.21.0.0'
            Mock Open-DhcpComputer {}
            $square = $script:Root.FindName('dhcp_map_cells')
            $script:Root.UpdateLayout()
            $double = {
                $e = [System.Windows.Input.MouseButtonEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0, [System.Windows.Input.MouseButton]::Left)
                $e.RoutedEvent = [System.Windows.Controls.Control]::MouseDoubleClickEvent
                $e.Source = $square.ItemContainerGenerator.ContainerFromIndex(3)
                $square.ItemContainerGenerator.ContainerFromIndex(3).RaiseEvent($e)
                $square.RaiseEvent($e)
            }
            & $double
            Should -Invoke Open-DhcpComputer -Times 0 -Exactly
            # The next press of its own, then: a double-click on a square opens its computer.
            $script:DhcpPage.MapTileClicked = $false
            & $double
            Should -Invoke Open-DhcpComputer -Times 1
        }

        It 'Goes from tile to tile with the arrows, Home and End, and stays in the list at its edges' {
            Show-TestGrandSite 1500
            Set-TestLayout
            $script:Root.FindName('dhcp_map_blocks').Resources['Dhcp.TileColumns'] = 8
            Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::None }
            foreach ($case in @(
                    @('Right', -1, 0), @('Left', -1, 255), @('Down', -1, 0), @('Up', -1, 255), @('End', -1, 255), @('Home', -1, 0)
                    @('Right', 0, 1), @('Left', 0, 0), @('Up', 7, 7), @('Down', 7, 15), @('Down', 255, 255), @('Right', 255, 255), @('Up', 250, 242)
                    @('Right', 7, 8), @('Left', 8, 7), @('Home', 100, 0), @('End', 100, 255))) {
                $script:Root.FindName('dhcp_map_blocks').SelectedIndex = $case[1]
                Send-TestKey $case[0] | Should -BeTrue -Because "$($case[0]) from $($case[1])"
                $script:Root.FindName('dhcp_map_blocks').SelectedIndex | Should -Be $case[2] -Because "$($case[0]) from $($case[1])"
            }
            Send-TestKey 'Tab' | Should -BeFalse -Because 'Tab leaves the tiles'
            Send-TestKey 'C' | Should -BeFalse
            Get-TestBlockShown | Should -BeExactly 'tiles'
        }

        It 'Offers no action in the tiles: no copy, no computer, no Ctrl+C' {
            Show-TestGrandSite 1500
            Mock Set-ClipboardText { $true }
            $script:Root.FindName('dhcp_map_blocks').SelectedIndex = 3
            foreach ($name in 'dhcp_open', 'dhcp_copy', 'dhcp_map_menu_open', 'dhcp_map_menu_copy_ip') { $script:Root.FindName($name).IsEnabled | Should -BeFalse -Because $name }
            Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::Control }
            Send-TestKey 'C' | Should -BeFalse
            Copy-DhcpText 'IPAddress'
            Open-DhcpComputer
            Should -Invoke Set-ClipboardText -Times 0 -Exactly
            $script:Opened.Count | Should -Be 0
        }

        It 'Goes back to the tiles by « Toutes les /24 », the tile that was open chosen, in sight and with the keys, no square chosen' {
            Show-TestGrandSite 1500
            # A list only scrolls to an item once it's in a window: one off the screen that never takes the focus, which the page
            # leaves its host for (a Border once a test has had it in a window).
            $parent = $script:Root.Parent
            if ($parent -is [System.Windows.Controls.Border]) { $parent.Child = $null } else { $parent.Content = $null }
            $window = [System.Windows.Window]@{ Width = 1122; Height = 740; Left = -3000; Top = 0; ShowActivated = $false; ShowInTaskbar = $false }
            try {
                $window.Content = $script:Root
                $window.Show()
                $window.UpdateLayout()
                Open-TestTile '172.21.200.0'
                Select-TestSquare '172.21.200.7'
                Mock Set-DhcpMapFocus {}
                $button = $script:Root.FindName('dhcp_map_back')
                $button.Content | Should -BeExactly 'Toutes les /24'
                $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                Get-TestBlockShown | Should -BeExactly 'tiles'
                $script:DhcpPage.MapAt | Should -BeNullOrEmpty
                $script:DhcpPage.MapBlock | Should -BeNullOrEmpty
                $script:Root.FindName('dhcp_map_blocks').SelectedItem.Label | Should -BeExactly '172.21.200.x'
                Should -Invoke Set-DhcpMapFocus -Times 1
                $button.Visibility | Should -Be 'Collapsed'
                $window.UpdateLayout()
                $scroll = $script:Root.FindName('dhcp_map_blocks_scroll')
                $tile = Get-TestContainer 200
                $top = $tile.TranslatePoint([System.Windows.Point]::new(0, 0), $scroll).Y
                $top | Should -BeGreaterOrEqual -1 -Because 'it is in sight'
                ($top + $tile.ActualHeight) | Should -BeLessOrEqual ($scroll.ActualHeight + 1)
            }
            finally {
                $window.Content = $null
                $window.UpdateLayout()
                $window.Close()
                # WPF lays an element taken out of a window out again only once it has a parent: the tests that follow size the page.
                $null = [System.Windows.Controls.Border]@{ Child = $script:Root }
            }
        }

        It 'Goes back with Échap from an open /24 that has the keys, before anything else' {
            Show-TestGrandSite 1500
            Set-TestSearch '172.21.0.9'
            Wait-DhcpPage
            Get-TestBlockShown | Should -BeExactly '172.21.0.0'
            Mock Test-DhcpMapWithin { $true }
            Send-TestKey 'Escape' 'page' | Should -BeTrue
            Get-TestBlockShown | Should -BeExactly 'tiles'
            $script:DhcpPage.Query | Should -BeExactly '172.21.0.9' -Because 'the search stays'
            # From the tiles, Échap does what it did: the search ends.
            Send-TestKey 'Escape' 'page' | Should -BeTrue
            $script:DhcpPage.Query | Should -BeExactly ''
        }

        It 'Leaves Échap to end the search when the keys are elsewhere than in an open /24' {
            Show-TestGrandSite 1500
            Set-TestSearch '172.21.0.9'
            Wait-DhcpPage
            Mock Test-DhcpMapWithin { $false }
            Send-TestKey 'Escape' 'page' | Should -BeTrue
            $script:DhcpPage.Query | Should -BeExactly ''
            Get-TestBlockShown | Should -BeExactly '172.21.0.0' -Because 'the block stays open'
        }

        It 'Goes from square to square of an open /24, and no further than its edges' {
            Show-TestGrandSite 1500
            Set-TestLayout
            Open-TestTile '172.21.3.0'
            Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::None }
            foreach ($case in @(@('Home', '172.21.3.0'), @('Left', '172.21.3.0'), @('Up', '172.21.3.0'), @('End', '172.21.3.255'), @('Right', '172.21.3.255'), @('PageUp', '172.21.3.0'))) {
                Send-TestKey $case[0] 'squares' | Should -BeTrue -Because $case[0]
                $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly $case[1] -Because $case[0]
            }
        }

        It 'Keeps the model while a /24 is opened and closed, and the tiles with it' {
            Show-TestGrandSite 65534
            $model = $script:DhcpPage.Map.Model
            $tiles = $script:DhcpPage.Map.Tiles
            Mock Get-DhcpAddressMap { throw 'worked out again' }
            Mock Get-DhcpMapBlock { throw 'worked out again' }
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.40.0')
            [object]::ReferenceEquals($script:DhcpPage.Map.Model, $model) | Should -BeTrue
            Close-DhcpMapBlock
            [object]::ReferenceEquals($script:DhcpPage.Map.Model, $model) | Should -BeTrue
            [object]::ReferenceEquals($script:DhcpPage.Map.Tiles, $tiles) | Should -BeTrue
            [object]::ReferenceEquals($script:Root.FindName('dhcp_map_blocks').ItemsSource, $tiles) | Should -BeTrue
        }

        It 'Opens the /24 of the first free address from the tiles, and chooses it' {
            Show-TestGrandSite 1500
            $button = $script:Root.FindName('dhcp_map_free')
            $button.Content | Should -BeExactly 'Première adresse libre'
            Mock Send-DhcpAnswerEvent {}
            $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Get-TestBlockShown | Should -BeExactly '172.21.5.0'
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '172.21.5.221'
            $button.Content | Should -BeExactly 'Adresse libre suivante'
            Should -Invoke Send-DhcpAnswerEvent -Times 1 -ParameterFilter { $Element.Name -eq 'dhcp_map_text' }
        }

        It 'Goes from free address to free address across /24s, and round to the start of the range' {
            Show-TestGrandSite 1500
            $click = { $script:Root.FindName('dhcp_map_free').RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)); $script:Root.FindName('dhcp_map_cells').SelectedItem.Address }
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.5.0')
            Select-TestSquare '172.21.5.255'
            & $click | Should -BeExactly '172.21.6.0'
            Get-TestBlockShown | Should -BeExactly '172.21.6.0'
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.255.0')
            Select-TestSquare '172.21.255.254'
            & $click | Should -BeExactly '172.21.5.221' -Because 'round to the start of the range'
            Get-TestBlockShown | Should -BeExactly '172.21.5.0'
        }

        It 'Goes to the first free address from the start of an open /24 on, with no square chosen' {
            Show-TestGrandSite 1500
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.100.0')
            Select-DhcpMapFree
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '172.21.100.0'
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.3.0')
            Select-DhcpMapFree
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '172.21.5.221' -Because '172.21.3.x is full'
        }

        It 'Has its free button off when no address is free, in the tiles and in an open /24' {
            Show-TestGrandSite 65534
            $button = $script:Root.FindName('dhcp_map_free')
            $button.IsEnabled | Should -BeFalse
            Get-TestAbove | Should -BeExactly 'Aucune adresse libre'
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.9.0')
            $button.IsEnabled | Should -BeFalse
        }

        It 'Opens the /24 of an address searched and chooses its square, once, whichever /24 was open' {
            Show-TestGrandSite 1500
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.200.0')
            Set-TestSearch '172.21.0.9'
            Wait-DhcpPage
            Get-TestBlockShown | Should -BeExactly '172.21.0.0'
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '172.21.0.9'
            Close-DhcpMapBlock
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            Get-TestBlockShown | Should -BeExactly 'tiles' -Because 'the address was already shown'
        }

        It 'Opens the /24 of the address answered with Entrée in the search box, and gives it the keys' {
            Show-TestGrandSite 1500
            Set-TestSearch '172.21.2.30'
            Wait-DhcpPage
            Close-DhcpMapBlock
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.200.0')
            Mock Set-DhcpMapFocus {}
            Open-DhcpFound
            Get-TestBlockShown | Should -BeExactly '172.21.2.0'
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '172.21.2.30'
            Should -Invoke Set-DhcpMapFocus -Times 1
        }

        It 'Stays in the open /24 after F5, on the same square, with the keys on it' {
            Show-TestGrandSite 1500
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.5.0')
            Select-TestSquare '172.21.5.221'
            $read = $script:DhcpPage.Map.Read
            Mock Test-DhcpMapKeys { $true }
            Mock Set-DhcpMapFocus {}
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            [object]::ReferenceEquals($script:DhcpPage.Map.Read, $read) | Should -BeFalse -Because 'read again'
            Get-TestBlockShown | Should -BeExactly '172.21.5.0'
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '172.21.5.221'
            Should -Invoke Set-DhcpMapFocus
        }

        It 'Keeps the tile chosen after F5, with the keys on it, and works out new tiles when <Case>' -ForEach @(
            @{ Case = 'a /24 has another count'; Leases = 1501; New = $true }
            @{ Case = 'none has, to keep those drawn'; Leases = 1500; New = $false }
        ) {
            Show-TestGrandSite 1500
            Set-TestLayout
            $script:Root.FindName('dhcp_map_blocks').SelectedIndex = 42
            $tiles = $script:DhcpPage.Map.Tiles
            Mock Test-DhcpMapKeys { $true }
            Mock Set-DhcpMapFocus {}
            $read = $script:DhcpPage.Map.Read
            $taken = @($tiles | ForEach-Object Taken)
            $env:REPERE_FAKEAD_DHCP_LEASES = "$Leases"
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            [object]::ReferenceEquals($script:DhcpPage.Map.Read, $read) | Should -BeFalse -Because 'read again'
            [object]::ReferenceEquals($script:DhcpPage.Map.Tiles, $tiles) | Should -Be (-not $New)
            # The last lease is in the sixth /24.
            $taken[5] += $Leases - 1500
            @(Get-TestTiles | ForEach-Object Taken) | Should -Be $taken
            @(Get-DhcpMapTile $script:DhcpPage.Map.Model | ForEach-Object { $_ } | ForEach-Object Taken) | Should -Be $taken
            (Get-TestContainer 5).ToolTip | Should -BeExactly (Get-TestTiles)[5].Spoken
            Get-TestBlockShown | Should -BeExactly 'tiles'
            $script:Root.FindName('dhcp_map_blocks').SelectedItem.Label | Should -BeExactly '172.21.42.x'
            $script:DhcpPage.MapTile | Should -Be (ConvertTo-DhcpAddressNumber '172.21.42.0')
            Should -Invoke Set-DhcpMapFocus
        }

        It 'Opens a /24 and goes back from what it had while F5 is still reading' {
            Show-TestGrandSite 1500
            $env:REPERE_FAKEAD_DHCP_DELAY = '1'
            Invoke-DhcpScopeRefresh
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.5.0')
            Get-TestBlockShown | Should -BeExactly '172.21.5.0'
            Close-DhcpMapBlock
            Get-TestBlockShown | Should -BeExactly 'tiles'
            Wait-DhcpPage
            Get-TestBlockShown | Should -BeExactly 'tiles'
            (Get-TestTiles).Count | Should -Be 256
        }

        It 'Shows the tiles with nothing chosen when the scope is chosen again after another' {
            Show-TestGrandSite 1500
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.5.0')
            Select-TestSquare '172.21.5.221'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            Wait-DhcpPage
            (Get-TestSquares).Count | Should -Be 256
            Select-DhcpScope 'dhcp-nord.nord.demo.local|172.21.0.0'
            Wait-DhcpPage
            Get-TestBlockShown | Should -BeExactly 'tiles'
            $script:Root.FindName('dhcp_map_blocks').SelectedItem | Should -BeNullOrEmpty
            foreach ($value in $script:DhcpPage.MapAt, $script:DhcpPage.MapBlock, $script:DhcpPage.MapTile) { $value | Should -BeNullOrEmpty }
        }

        It 'Goes back to the tiles when a read leaves the open /24 out of the scope' {
            Show-TestGrandSite 1500
            Open-DhcpMapBlock (ConvertTo-DhcpAddressNumber '172.21.200.0')
            Select-TestSquare '172.21.200.7'
            Set-TestMask '255.255.128.0'
            Get-TestBlockShown | Should -BeExactly 'tiles'
            (Get-TestTiles).Count | Should -Be 128
            $script:DhcpPage.MapBlock | Should -BeNullOrEmpty
            $script:DhcpPage.MapAt | Should -BeNullOrEmpty
            $script:Root.FindName('dhcp_map_back').Visibility | Should -Be 'Collapsed'
        }

        It 'Says why a scope with more than 1,024 /24s has no map' {
            Show-TestAddress
            Set-TestMask '255.240.0.0'
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Collapsed'
            $script:Root.FindName('dhcp_empty').Visibility | Should -Be 'Visible'
            $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Étendue trop grande pour la carte.'
        }

        It 'Draws the /24s of Grand site as tiles, with <Leases> leases, in place of the squares and their legend' -ForEach @(
            @{ Leases = 1500; Complete = 5; Partial = '172.21.5.x, 221 adresses prises sur 256'; Empty = 250 }
            @{ Leases = 65534; Complete = 256; Partial = '172.21.5.x, 256 adresses prises sur 256'; Empty = 0 }
        ) {
            Show-TestGrandSite $Leases
            $tiles = @(Get-TestTiles)
            $tiles.Count | Should -Be 256
            $tiles[0].Label | Should -BeExactly '172.21.0.x'
            $tiles[0].Spoken | Should -BeExactly '172.21.0.x, 255 adresses prises sur 255'
            $tiles[5].Spoken | Should -BeExactly $Partial
            @($tiles | Where-Object Complete).Count | Should -Be $(if ($Leases -eq 1500) { 5 } else { 256 })
            @($tiles | Where-Object { $_.Taken -eq 0 }).Count | Should -Be $Empty
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Visible'
            $script:Root.FindName('dhcp_map_blocks_scroll').Visibility | Should -Be 'Visible'
            foreach ($name in 'dhcp_map_scroll', 'dhcp_map_legend', 'dhcp_map_back', 'dhcp_empty') { $script:Root.FindName($name).Visibility | Should -Be 'Collapsed' -Because $name }
            $script:Root.FindName('dhcp_map_free').Visibility | Should -Be 'Visible'
            @($script:Root.FindName('dhcp_map_cells').Items).Count | Should -Be 0
            Get-TestAbove | Should -Match '^(Plus longue plage libre : |Aucune adresse libre)'
        }

        It 'Draws 8 tiles for a /21, none for a /22, whose squares it draws' {
            Show-TestAddress
            Set-TestMask '255.255.252.0'
            (Get-TestSquares).Count | Should -Be 1024
            $script:Root.FindName('dhcp_map_blocks_scroll').Visibility | Should -Be 'Collapsed'
            @(Get-TestTiles).Count | Should -Be 0
            Set-TestMask '255.255.248.0'
            @(Get-TestTiles | ForEach-Object Label) | Should -Be @(0..7 | ForEach-Object { "10.0.$_.x" })
            $script:Root.FindName('dhcp_map_blocks_scroll').Visibility | Should -Be 'Visible'
            @(Get-TestSquares).Count | Should -Be 0
        }

        It 'Draws under each label a bar of its addresses, red from 90 %, « complet » when none is free, nothing for one outside the range' {
            # The theme's brushes, which these tests don't load.
            foreach ($key in 'R.Accent', 'R.DangerText', 'R.Faint') { $script:Root.Resources[$key] = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Colors]::Black) }
            Show-TestAddress
            Set-TestMask '255.255.248.0'
            $scope = Get-DhcpSelectedScope
            $scope.StartRange = '10.0.1.0'
            $scope.EndRange = '10.0.3.255'
            $old = Get-DhcpScopeRead $scope
            # 10.0.1.x full, 10.0.2.x 90 % taken, 10.0.3.x 89 %; 10.0.0.x and the last four /24 outside the range.
            $rows = foreach ($n in 0..255) { New-TestLeaseRow "10.0.1.$n" "H1-$n" "aa-$n" }
            $rows += foreach ($n in 0..230) { New-TestLeaseRow "10.0.2.$n" "H2-$n" "bb-$n" }
            $rows += foreach ($n in 0..227) { New-TestLeaseRow "10.0.3.$n" "H3-$n" "cc-$n" }
            Set-DhcpScopeCache (New-TestScopeRead $old.Server $old.ScopeId @($rows))
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            Set-TestLayout
            $tiles = @(Get-TestTiles)
            $tiles.Count | Should -Be 8
            $said = foreach ($i in 0..7) {
                $container = Get-TestContainer $i
                $track = Get-TestElement $container 'Track'
                $complete = Get-TestElement $container 'Complete'
                $bar = Get-TestElement $container 'Bar'
                $color = if ($track.Visibility -eq 'Visible') { if ([object]::ReferenceEquals($bar.Background, $script:Root.FindResource('R.DangerText'))) { 'red' } else { 'blue' } } else { '-' }
                '{0} {1} {2} {3}' -f $tiles[$i].Label, $track.Visibility, $complete.Visibility, $color
            }
            $said | Should -Be @(
                '10.0.0.x Collapsed Collapsed -'
                '10.0.1.x Collapsed Visible -'
                '10.0.2.x Visible Collapsed red'
                '10.0.3.x Visible Collapsed blue'
                '10.0.4.x Collapsed Collapsed -'
                '10.0.5.x Collapsed Collapsed -'
                '10.0.6.x Collapsed Collapsed -'
                '10.0.7.x Collapsed Collapsed -')
            (Get-TestElement (Get-TestContainer 2) 'Bar').ActualWidth / ((Get-TestElement (Get-TestContainer 2) 'Track').ActualWidth - 2) | Should -BeGreaterThan 0.89 -Because 'the bar fills 231 of 256 within the track''s edge'
            [object]::ReferenceEquals((Get-TestElement (Get-TestContainer 0) 'Label').Foreground, $script:Root.FindResource('R.Faint')) | Should -BeTrue
            $tiles[0].Spoken | Should -BeExactly '10.0.0.x, Aucune adresse libre'
            foreach ($key in 'R.Accent', 'R.DangerText', 'R.Faint') { $script:Root.Resources.Remove($key) }
        }

        It 'Names the tiles'' list, each tile and the tooltip to a screen reader' {
            Show-TestGrandSite 1500
            Set-TestLayout
            $name = { param($element) [System.Windows.Automation.AutomationProperties]::GetName($element) }
            & $name $script:Root.FindName('dhcp_map_blocks') | Should -BeExactly 'Toutes les /24'
            $tile = Get-TestContainer 5
            & $name $tile | Should -BeExactly '172.21.5.x, 221 adresses prises sur 256'
            $tile.ToolTip | Should -BeExactly '172.21.5.x, 221 adresses prises sur 256'
        }

        It 'Keeps each label whole at 1,122 px, 8 tiles a row, or 4 for one as long as 192.168.100.x' -ForEach @(
            @{ Columns = 8; Scope = 'dhcp-nord.nord.demo.local|172.21.0.0'; Longest = '172.21.255.x'; Rail = 0.0 }
            @{ Columns = 4; Scope = 'dhcp-nord.nord.demo.local|172.21.0.0'; Longest = '192.168.255.x'; Rail = 600.0 }
        ) {
            Show-TestGrandSite 1500
            $scope = Get-DhcpSelectedScope
            if ($Columns -eq 4) {
                # The same subnet under a longer address, and the rail at its widest, which leaves the other side the least.
                $scope.ScopeId = '192.168.0.0'
                $scope.StartRange = '192.168.0.1'
                $scope.EndRange = '192.168.255.254'
                # New groups, as a read makes: the rows of those shown never change.
                $script:DhcpPage.Groups = @($script:DhcpPage.Groups | ForEach-Object { $_.PSObject.Copy() })
                Set-DhcpScopeCache (New-TestScopeRead $scope.Server '192.168.0.0')
                $script:DhcpPage.Selected = Get-DhcpScopeKey $scope
                $script:DhcpPage.ReadVersion++
                Update-DhcpWork
                Update-DhcpView
                Wait-DhcpPage
            }
            $column = $script:Root.FindName('dhcp_rail_column')
            try {
                if ($Rail) { $column.Width = [System.Windows.GridLength]::new($Rail) }
                Set-TestLayout
                Set-TestLayout
                $list = $script:Root.FindName('dhcp_map_blocks')
                $list.Resources['Dhcp.TileColumns'] | Should -Be $Columns
                @(Get-TestTiles | ForEach-Object Label) | Should -Contain $Longest
                foreach ($i in 0, 5, 100, 255) {
                    $text = Get-TestElement (Get-TestContainer $i) 'Label'
                    $probe = [System.Windows.Controls.TextBlock]@{ Text = $text.Text; FontFamily = 'Consolas'; FontSize = 12 }
                    $probe.Measure([System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
                    $text.ActualWidth | Should -BeGreaterOrEqual $probe.DesiredSize.Width -Because "$($text.Text) is whole"
                }
                # And every tile as wide as an eighth, or a quarter, of the list, so none is cut at its edge.
                (Get-TestContainer 7).TranslatePoint([System.Windows.Point]::new((Get-TestContainer 7).ActualWidth, 0), $list).X | Should -BeLessOrEqual ($list.ActualWidth + 1)
            }
            finally { $column.Width = [System.Windows.GridLength]::new($script:DhcpRailSize.Default) }
        }

        It 'Says why a scope that is off has no map' {
            Show-TestAddress
            Select-DhcpScope 'dhcp-nord.nord.demo.local|10.0.22.0'
            Wait-DhcpPage
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Collapsed'
            $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Étendue inactive : elle ne donne pas d''adresses.'
        }

        It 'Goes from square to square with the keys, and stays in the map at its edges' {
            Show-TestAddress
            $press = {
                param([string]$Key, [string]$From)
                if ($From) { Select-TestSquare $From } else { $script:Root.FindName('dhcp_map_cells').SelectedItem = $null }
                $e = [pscustomobject]@{ Key = [System.Windows.Input.Key]$Key; Handled = $false }
                Invoke-DhcpMapKey $e
                $e.Handled | Should -BeTrue -Because "$Key from $From"
                $script:Root.FindName('dhcp_map_cells').SelectedItem.Address
            }
            foreach ($case in @(
                    @('Right', '10.0.1.14', '10.0.1.15'), @('Left', '10.0.1.14', '10.0.1.13'), @('Down', '10.0.1.14', '10.0.1.46'), @('Up', '10.0.1.46', '10.0.1.14')
                    @('Left', '10.0.1.0', '10.0.1.0'), @('Up', '10.0.1.14', '10.0.1.14'), @('Right', '10.0.1.255', '10.0.1.255'), @('Down', '10.0.1.240', '10.0.1.240')
                    @('PageDown', '10.0.1.14', '10.0.1.255'), @('PageUp', '10.0.1.14', '10.0.1.0'), @('Home', '10.0.1.14', '10.0.1.0'), @('End', '10.0.1.14', '10.0.1.255')
                    @('Right', '', '10.0.1.0'), @('Down', '', '10.0.1.0'), @('Up', '', '10.0.1.255'), @('End', '', '10.0.1.255'))) {
                & $press $case[0] $case[1] | Should -BeExactly $case[2] -Because "$($case[0]) from $($case[1])"
            }
            $e = [pscustomobject]@{ Key = [System.Windows.Input.Key]::Tab; Handled = $false }
            Invoke-DhcpMapKey $e
            $e.Handled | Should -BeFalse -Because 'Tab leaves the map'
        }

        It 'Goes to the first free address, then to the next, and round to the start again' {
            Show-TestAddress
            $button = $script:Root.FindName('dhcp_map_free')
            $click = { $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)); $script:Root.FindName('dhcp_map_cells').SelectedItem.Address }
            & $click | Should -BeExactly '10.0.1.10'
            & $click | Should -BeExactly '10.0.1.13'
            & $click | Should -BeExactly '10.0.1.23'
            Select-TestSquare '10.0.1.99'
            & $click | Should -BeExactly '10.0.1.110' -Because 'the excluded ones aren''t free'
            Select-TestSquare '10.0.1.209'
            & $click | Should -BeExactly '10.0.1.10'
        }

        It 'Copies the address of a free square with Ctrl+C and from its menu, and offers nothing else there' {
            Show-TestAddress
            Mock Set-ClipboardText { $true }
            Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::Control }
            Select-TestSquare '10.0.1.150'
            $e = [pscustomobject]@{ Key = [System.Windows.Input.Key]::C; Handled = $false }
            Invoke-DhcpMapKey $e
            $e.Handled | Should -BeTrue
            Should -Invoke Set-ClipboardText -Times 1 -Exactly -ParameterFilter { $Text -eq '10.0.1.150' }
            $script:Notices | Should -Contain '✔ 10.0.1.150'
            $script:Root.FindName('dhcp_map_menu_copy_ip').RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.MenuItem]::ClickEvent))
            Should -Invoke Set-ClipboardText -Times 2 -Exactly
            foreach ($name in 'dhcp_map_menu_open', 'dhcp_map_menu_copy_mac', 'dhcp_map_menu_copy_name', 'dhcp_open') {
                $script:Root.FindName($name).IsEnabled | Should -BeFalse -Because $name
            }
            foreach ($name in 'dhcp_map_menu_copy_ip', 'dhcp_copy') { $script:Root.FindName($name).IsEnabled | Should -BeTrue -Because $name }
            Open-DhcpComputer
            Copy-DhcpText 'MAC'
            Should -Invoke Set-ClipboardText -Times 2 -Exactly -Because 'a free address has no MAC'
            $script:Opened.Count | Should -Be 0
        }

        It 'Offers no action with no square chosen' {
            Show-TestAddress
            foreach ($name in 'dhcp_open', 'dhcp_copy', 'dhcp_map_menu_open', 'dhcp_map_menu_copy_ip') { $script:Root.FindName($name).IsEnabled | Should -BeFalse -Because $name }
        }

        It 'Opens the computer of the square chosen, with Entrée as with the button' {
            Show-TestAddress
            Select-TestSquare '10.0.1.11'
            $script:Root.FindName('dhcp_open').IsEnabled | Should -BeTrue
            Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::None }
            $e = [pscustomobject]@{ Key = [System.Windows.Input.Key]::Enter; Handled = $false }
            Invoke-DhcpMapKey $e
            $e.Handled | Should -BeTrue
            Wait-DhcpPage
            $script:Opened.Count | Should -Be 1
            $script:Opened[0].DistinguishedName | Should -BeExactly 'CN=ORD-01,OU=Postes,DC=demo,DC=local'
        }

        It 'Chooses the square of an address searched, and selects its row once Baux shows' {
            Show-TestAddress
            Set-TestSearch '10.0.1.14'
            Wait-DhcpPage
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.14'
            Select-TestSquare '10.0.1.150'
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.150' -Because 'the user''s choice stays'
            Open-DhcpFound
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.14' -Because 'Entrée goes back to it'
            $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
            @($script:Root.FindName('dhcp_grid').SelectedItems | ForEach-Object { $_.IPAddress }) | Should -Be '10.0.1.14'
        }

        It 'Chooses the square of an address searched in Baux once Adresses shows, and only once' {
            Set-TestSearch '10.0.1.14'
            Wait-DhcpPage
            @($script:Root.FindName('dhcp_grid').SelectedItems | ForEach-Object { $_.IPAddress }) | Should -Be '10.0.1.14'
            Show-TestAddress
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.14'
            Select-TestSquare '10.0.1.150'
            Invoke-DhcpScopeRefresh
            Wait-DhcpPage
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.150' -Because 'the user''s choice stays'
            # The rows looked in again, as when the address's own answer says otherwise than they do.
            $script:DhcpPage.SelectTried = @()
            Update-DhcpView
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.150'
            # Back in Baux, the row the user leaves chosen isn't taken over either.
            $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
            $script:Root.FindName('dhcp_mode_addresses').IsChecked = $true
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.150'
        }

        It 'Keeps what the user chooses with <By> while an address searched still waits for its read' -ForEach @(
            @{ By = 'a click'; Choose = { Select-TestSquare '10.0.1.150' }; At = '10.0.1.150' }
            @{ By = 'the keys'; Choose = { Send-TestKey 'End' 'squares' }; At = '10.0.1.255' }
            @{ By = 'the free address button'; Choose = { Select-DhcpMapFree }; At = '10.0.1.10' }
        ) {
            Mock Set-DhcpMapFocus {}
            Show-TestAddress
            Invoke-DhcpScopeRefresh
            Set-TestSearch '10.0.1.20'
            & $Choose
            Wait-DhcpPage
            $script:DhcpPage.Refreshing.Count | Should -Be 0
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly $At
        }

        It 'Reads the exclusions from the failover partner when that one gave the rows, and the other only if it fails' {
            # Tout actualiser can list the partner first: the rows are then its own, with no server that failed before.
            $scope = Get-DhcpSelectedScope
            $read = (Get-DhcpScopeRead $scope).PSObject.Copy()
            $read.PSObject.Properties.Remove('From')
            $read.Server = 'dhcp-02.demo.local'
            (Get-DhcpCacheEntry $scope.Server).Scopes.Remove($scope.ScopeId)
            Set-DhcpScopeCache $read
            Start-TestLog
            Show-TestAddress
            Get-TestExclusionCall | Should -BeExactly 'Get-DhcpServerv4ExclusionRange -ComputerName dhcp-02.demo.local -ScopeId 10.0.1.0'
            (Get-TestSquare '10.0.1.105').State | Should -Be 'Excluded'

            $env:REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-02'
            Clear-DhcpExclusionCache $scope.Server $scope.ScopeId
            Start-TestLog
            Request-DhcpExclusion $scope
            Invoke-DhcpQueue
            Wait-DhcpPage
            (Get-DhcpScopeExclusion $scope).Problem | Should -BeNullOrEmpty
            Get-TestExclusionCall | Select-Object -Last 1 | Should -BeLike '* -ComputerName dhcp-01.demo.local *'
        }

        It 'Asks a busy server for the exclusions of the scope shown only, and for none once Adresses is left' {
            $ids = '10.0.1.0', '10.0.8.0', '10.0.12.0'
            foreach ($id in $ids) { Select-DhcpScope "dhcp-01.demo.local|$id"; Wait-DhcpPage }
            $queue = $script:DhcpPage.Queue
            $held = @(foreach ($name in 'dhcp-01.demo.local', 'dhcp-02.demo.local') { Get-DhcpQueueSlot $queue $name })
            $waiting = { @($held | ForEach-Object { $_.Pending } | Where-Object Kind -EQ 'Exclusion' | ForEach-Object Key) }
            Start-TestLog
            foreach ($slot in $held) { $slot.Running = @{ Key = 'busy'; Kind = 'Scope' } }
            try {
                $script:Root.FindName('dhcp_mode_addresses').IsChecked = $true
                foreach ($id in $ids) {
                    Select-DhcpScope "dhcp-01.demo.local|$id"
                    & $waiting | Should -BeExactly "exclusion|dhcp-01.demo.local|$id"
                }
                $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
                & $waiting | Should -BeNullOrEmpty
                @($queue.Wanted | Where-Object { $_ -like 'exclusion|*' }) | Should -BeNullOrEmpty -Because 'it can be asked again'
                $script:Root.FindName('dhcp_mode_addresses').IsChecked = $true
                & $waiting | Should -BeExactly 'exclusion|dhcp-01.demo.local|10.0.12.0'
            }
            finally { foreach ($slot in $held) { $slot.Running = $null } }
            Invoke-DhcpQueue
            Wait-DhcpPage
            Get-TestExclusionCall | Should -BeLike '* -ScopeId 10.0.12.0'
            Test-DhcpMapDrawn | Should -BeTrue
        }

        It 'Does no work for the hidden rows, whose times are up to date once Baux is back' {
            Show-TestAddress
            Mock Update-DhcpExpiry {}
            Mock Update-PageFilter {}
            Update-DhcpClock ([datetime]::Now.AddMinutes(5))
            Set-DhcpMode 'Reservations'
            Set-DhcpMode 'Addresses'
            Should -Invoke Update-DhcpExpiry -Times 0 -Exactly
            Should -Invoke Update-PageFilter -Times 1 -Exactly -Because 'Réservations showed'
            $script:Root.FindName('dhcp_mode_leases').IsChecked = $true
            Should -Invoke Update-DhcpExpiry -Times 1
            Should -Invoke Update-PageFilter -Times 2 -Exactly
        }

        It 'Leaves the keys on Adresses while there is no map, and gives them back with it unless the user has gone elsewhere' {
            Mock Set-DhcpMapFocus {}
            Mock Set-DhcpMapWaitFocus {}
            # Once the keys wait on Adresses, no square has them, whatever a test before this one left focused.
            Mock Test-DhcpMapKeys { $false }
            Show-TestAddress
            Select-TestSquare '10.0.1.14'
            foreach ($stayed in $true, $false) {
                Mock Test-DhcpMapWithin { $true }
                Mock Test-DhcpMapWaitKeys { $stayed }
                Invoke-DhcpRefresh
                $script:DhcpPage.MapKeys | Should -BeTrue
                Mock Test-DhcpMapWithin { $false }
                Wait-DhcpPage
                $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.1.14'
                $script:DhcpPage.MapKeys | Should -BeFalse
            }
            Should -Invoke Set-DhcpMapWaitFocus -Times 2
            Should -Invoke Set-DhcpMapFocus -Times 1 -Exactly
        }

        It 'Chooses the square of an address searched in another scope, once that one is drawn' {
            Show-TestAddress
            Set-TestSearch '10.0.8.20'
            Wait-DhcpPage
            $script:DhcpPage.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.8.0'
            $script:Root.FindName('dhcp_map_cells').SelectedItem.Address | Should -BeExactly '10.0.8.20'
            Get-TestAbove | Should -Match '^10\.0\.8\.20 : réservée pour IMP-ARCHIVE · '
        }

        It 'Names the list, its squares and the buttons to a screen reader, and tells it the address the button found' {
            Show-TestAddress
            $script:Root.Measure([System.Windows.Size]::new(1090, 700))
            $script:Root.Arrange([System.Windows.Rect]::new(0, 0, 1090, 700))
            $script:Root.UpdateLayout()
            $name = { param($element) [System.Windows.Automation.AutomationProperties]::GetName($element) }
            $list = $script:Root.FindName('dhcp_map_cells')
            & $name $list | Should -BeExactly 'Adresses'
            $square = $list.ItemContainerGenerator.ContainerFromIndex(14)
            & $name $square | Should -BeExactly '10.0.1.14, ORD-04, Actif'
            $square.ToolTip | Should -BeExactly '10.0.1.14, ORD-04, Actif'
            [System.Windows.Automation.Peers.ButtonAutomationPeer]::new($script:Root.FindName('dhcp_map_free')).GetName() | Should -BeExactly 'Première adresse libre'
            foreach ($id in 'dhcp_columns', 'dhcpr_columns') { & $name $script:Root.FindName($id) | Should -BeExactly 'Colonnes' -Because $id }
            [System.Windows.Automation.AutomationProperties]::GetLiveSetting($script:Root.FindName('dhcp_map_text')) | Should -Be 'Polite'
            Mock Send-DhcpAnswerEvent {}
            Select-TestSquare '10.0.1.14'
            Should -Invoke Send-DhcpAnswerEvent -Times 0 -Exactly -Because 'the list says the square itself'
            $script:Root.FindName('dhcp_map_free').RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Should -Invoke Send-DhcpAnswerEvent -Times 1 -Exactly -ParameterFilter { $Element.Name -eq 'dhcp_map_text' }
        }

        It 'Has the leases'' page, time and figures, and gives the keys to the map rather than to a hidden grid' {
            Show-TestAddress
            (Get-DhcpPageActive).Prefix | Should -BeExactly 'dhcp'
            $script:Root.FindName('dhcp_time').Text | Should -Not -BeNullOrEmpty
            $script:Root.FindName('dhcpr_time').Text | Should -BeNullOrEmpty
            $table = { param($mode) Get-DhcpTimingTable $script:DhcpPage.Timing $mode | ConvertTo-Json -Depth 4 }
            & $table 'Addresses' | Should -BeExactly (& $table 'Leases')
            Mock Set-DhcpMapResultFocus {}
            Mock Set-ResultFocus {}
            Set-DhcpResultFocus
            Should -Invoke Set-DhcpMapResultFocus -Times 1 -Exactly
            Should -Invoke Set-ResultFocus -Times 0 -Exactly
        }

        It 'Goes to Baux for Voir dans DHCP, and for the button that filters the scope shown' {
            Show-TestAddress
            Show-DhcpSearch '10.0.1.14'
            Wait-DhcpPage
            $script:DhcpPage.Mode | Should -BeExactly 'Leases'
            $script:Root.FindName('dhcp_mode_leases').IsChecked | Should -BeTrue
            @($script:Root.FindName('dhcp_grid').SelectedItems | ForEach-Object { $_.IPAddress }) | Should -Be '10.0.1.14'
            Show-TestAddress
            Set-TestSearch 'ord-04'
            Open-DhcpFindFilter
            $script:DhcpPage.Mode | Should -BeExactly 'Leases'
            $script:Root.FindName('dhcp_filter').Text | Should -BeExactly 'ord-04'
        }

        It 'Leaves the filter it hides alone at Échap' {
            $script:Root.FindName('dhcp_filter').Text = 'ord'
            Show-TestAddress
            $e = [pscustomobject]@{ Key = 'Escape'; Handled = $false }
            Invoke-DhcpKey $e
            $e.Handled | Should -BeFalse
            $script:Root.FindName('dhcp_filter').Text | Should -BeExactly 'ord'
        }

        It 'Says why a scope that can''t be read has no map' {
            Show-TestAddress
            $scope = Get-DhcpSelectedScope
            $old = Get-DhcpScopeRead $scope
            Set-DhcpScopeCache (New-TestScopeRead $old.Server $old.ScopeId -Problem 'ne répond pas')
            $script:DhcpPage.ReadVersion++
            Update-DhcpView
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Collapsed'
            $script:Root.FindName('dhcp_empty_text').Text | Should -Match 'ne répond pas'
            foreach ($name in 'dhcp_open', 'dhcp_copy') { $script:Root.FindName($name).IsEnabled | Should -BeFalse -Because $name }
        }

        It 'Keeps the line above the map to two lines and its button in sight, whatever the device calls itself' {
            $scope = Get-DhcpSelectedScope
            $row = @((Get-DhcpScopeRead $scope).Leases | Where-Object IPAddress -EQ '10.0.1.14')[0]
            $row.Name = '{0}-PORTABLE-{1}-' * 20
            Show-TestAddress
            Select-TestSquare '10.0.1.14'
            $script:Root.Measure([System.Windows.Size]::new(1090, 700))
            $script:Root.Arrange([System.Windows.Rect]::new(0, 0, 1090, 700))
            $script:Root.UpdateLayout()
            $text = $script:Root.FindName('dhcp_map_text')
            $text.Text | Should -BeLike '10.0.1.14 : {0}-PORTABLE-{1}-*'
            $text.ToolTip | Should -BeExactly $text.Text
            $text.ActualHeight | Should -BeLessThan 45
            $button = $script:Root.FindName('dhcp_map_free')
            $button.ActualWidth | Should -BeGreaterThan 100
            $right = { param($element) $element.TransformToAncestor($script:Root).Transform([System.Windows.Point]::new($element.ActualWidth, 0)).X }
            & $right $button | Should -BeLessOrEqual ((& $right $script:Root.FindName('dhcp_empty').Parent) + 1)
        }

        It 'Says it''s reading the scope until the exclusions are in' {
            $env:REPERE_FAKEAD_DHCP_DELAY = '1'
            $script:Root.FindName('dhcp_mode_addresses').IsChecked = $true
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Collapsed'
            $script:Root.FindName('dhcp_empty_text').Text | Should -BeExactly 'Lecture de l''étendue…'
            Wait-DhcpPage
            $script:Root.FindName('dhcp_map').Visibility | Should -Be 'Visible'
        }
    }

    Context 'Times follow the clock' {
        BeforeAll {
            $script:Amber = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Colors]::Orange)
            function Show-TestGrid([double]$Height = 700) {
                # The page laid out offscreen, so that the grid has rows and cells.
                $size = [System.Windows.Size]::new(1400, $Height)
                $script:Root.Measure($size)
                $script:Root.Arrange([System.Windows.Rect]::new($size))
                $script:Root.UpdateLayout()
            }
            function Get-TestLease([string]$Address) { @($script:DhcpPage.Leases.Rows | Where-Object IPAddress -EQ $Address)[0] }
            function Get-TestExpireCell([string]$Address) {
                # What the grid has in the Expire cell of a lease in sight, and the TextBlock drawn in it.
                $column = @($script:Root.FindName('dhcp_grid').Columns | Where-Object SortMemberPath -EQ 'Expires')[0]
                $column.GetCellContent((Get-TestLease $Address))
            }
            function Get-TestExpireText([string]$Address) { [System.Windows.Media.VisualTreeHelper]::GetChild((Get-TestExpireCell $Address), 0) }
        }
        BeforeEach { $script:Root.Resources['R.WarnText'] = $script:Amber }
        AfterEach {
            $script:Root.Resources.Remove('R.WarnText')
            $script:win.WindowState = 'Normal'
        }

        It 'Draws the cells in sight again, text, color and spoken name; the selection and the scroll stay, and nothing is read' {
            Enter-DhcpPage
            Wait-DhcpPage
            Show-TestGrid 500
            $grid = $script:Root.FindName('dhcp_grid')
            $row = Get-TestLease '10.0.1.14'
            $other = Get-TestLease '10.0.1.20'
            $null = $grid.SelectedItems.Add($row)
            $null = $grid.SelectedItems.Add($other)
            # The scope's gateway and DNS, asked for as a row is selected, are in before the clock turns.
            Wait-DhcpPage
            Set-DhcpGridScroll $grid 1
            $script:Root.UpdateLayout()
            Get-DhcpGridScroll $grid | Should -Be 1
            $drawn = Get-TestExpireText '10.0.1.14'
            $drawn.Text | Should -BeExactly 'dans 14 h'
            $drawn.Foreground.Color | Should -Not -Be $script:Amber.Color
            $env:REPERE_FAKEAD_DHCP_LOG = Join-Path $TestDrive "$([guid]::NewGuid()).log"

            Update-DhcpClock $row.Expires.AddMinutes(5)
            $script:Root.UpdateLayout()

            $drawn = Get-TestExpireText '10.0.1.14'
            $drawn.Text | Should -BeExactly 'il y a 5 min'
            $drawn.Foreground.Color | Should -Be $script:Amber.Color
            (Get-TestExpireCell '10.0.1.14').Parent.GetValue([System.Windows.Automation.AutomationProperties]::NameProperty) | Should -BeExactly 'il y a 5 min'
            $row.Late | Should -BeTrue
            $row.StateText | Should -BeExactly 'Actif' -Because 'only a read changes what the server said'
            @($grid.SelectedItems).Count | Should -Be 2
            foreach ($each in $row, $other) { $grid.SelectedItems.Contains($each) | Should -BeTrue }
            Get-DhcpGridScroll $grid | Should -Be 1
            @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0
            $script:BackgroundReadList.Count | Should -Be 0
            @(Get-Content -LiteralPath $env:REPERE_FAKEAD_DHCP_LOG -ErrorAction Ignore).Count | Should -Be 0
        }

        It 'Leaves a cell whose text is being selected as it is, and draws the others' {
            Enter-DhcpPage
            Wait-DhcpPage
            Show-TestGrid
            $row = Get-TestLease '10.0.1.14'
            # Its own end is days away, counted in calendar days: at some hours its text would stay the same.
            (Get-TestLease '10.0.1.15').Expires = $row.Expires
            $selected = Get-TestExpireText '10.0.1.14'
            $next = Get-TestExpireText '10.0.1.15'
            # As Initialize-GridText's box has it while it lies over the text.
            $state = $script:GridTexts['dhcp_grid']
            $state.Block = $selected
            try {
                Update-DhcpClock $row.Expires.AddMinutes(5)
                $script:Root.UpdateLayout()
                [object]::ReferenceEquals((Get-TestExpireText '10.0.1.14'), $selected) | Should -BeTrue
                [object]::ReferenceEquals((Get-TestExpireText '10.0.1.15'), $next) | Should -BeFalse
                $selected.Text | Should -BeExactly 'dans 14 h'
            }
            finally { $state.Block = $null }
            # Drawn once it's left, though its text is the same as at the call before.
            $next = Get-TestExpireText '10.0.1.15'
            Update-DhcpClock $row.Expires.AddMinutes(5)
            $script:Root.UpdateLayout()
            (Get-TestExpireText '10.0.1.14').Text | Should -BeExactly 'il y a 5 min'
            [object]::ReferenceEquals((Get-TestExpireText '10.0.1.15'), $next) | Should -BeTrue -Because 'nothing of it changed'
            $script:DhcpPage.ClockLeft | Should -BeNullOrEmpty
        }

        It 'Draws the cell of a lease that is past now, in its color, even when its text stays' {
            Enter-DhcpPage
            Wait-DhcpPage
            Show-TestGrid
            $row = Get-TestLease '10.0.1.14'
            $later = $row.Expires.AddMinutes(5)
            Update-DhcpClock $later
            # As if it had been drawn before its end, with the same text.
            $row.Late = $false
            Update-DhcpExpiryCell @($row)
            $script:Root.UpdateLayout()
            (Get-TestExpireText '10.0.1.14').Foreground.Color | Should -Not -Be $script:Amber.Color
            Update-DhcpClock $later
            $script:Root.UpdateLayout()
            $drawn = Get-TestExpireText '10.0.1.14'
            $drawn.Text | Should -BeExactly 'il y a 5 min'
            $drawn.Foreground.Color | Should -Be $script:Amber.Color
        }

        It 'Shows the texts of now in a column hidden while they changed' {
            Enter-DhcpPage
            Wait-DhcpPage
            Show-TestGrid
            $row = Get-TestLease '10.0.1.14'
            $column = @($script:Root.FindName('dhcp_grid').Columns | Where-Object SortMemberPath -EQ 'Expires')[0]
            $column.Visibility = 'Collapsed'
            try {
                $script:Root.UpdateLayout()
                Update-DhcpClock $row.Expires.AddMinutes(5)
                $script:Root.UpdateLayout()
            }
            finally { $column.Visibility = 'Visible' }
            $script:Root.UpdateLayout()
            foreach ($address in '10.0.1.14', '10.0.1.15') { (Get-TestExpireText $address).Text | Should -BeExactly (Get-TestLease $address).ExpiresText }
        }

        It 'Says how long ago the scope and the servers were read, the date and the time in the tooltips' {
            Enter-DhcpPage
            Wait-DhcpPage
            $at = [datetime]'2026-12-10 14:32'
            (Get-DhcpScopeRead (Get-DhcpSelectedScope)).ReadAt = $at
            foreach ($name in $script:AllServers) { $read = Get-DhcpServerCache $name; if ($read) { $read.ReadAt = $at } }
            $culture = [System.Globalization.CultureInfo]::GetCultureInfo('fr-CA')
            $tip = "Lu le $($at.ToString('d', $culture)) à $($at.ToString('t', $culture))"
            $count = $script:Root.FindName('dhcp_count')
            $footer = $script:Root.FindName('dhcp_rail_footer')
            foreach ($case in @(
                    @{ After = [timespan]::FromSeconds(20); Said = 'à l''instant' }
                    @{ After = [timespan]::FromMinutes(5); Said = 'il y a 5 min' }
                    @{ After = [timespan]::FromHours(25); Said = 'hier' })) {
                Update-DhcpClock ($at + $case.After)
                $count.Text | Should -Match "^17 baux · Postes · lu $($case.Said) sur DHCP-0[12]`$"
                $footer.Text | Should -BeExactly "Lu $($case.Said)"
                $count.ToolTip | Should -BeExactly $tip
                $footer.ToolTip | Should -BeExactly $tip
            }
            Invoke-DhcpRefresh
            $count.ToolTip | Should -BeNullOrEmpty -Because 'no time is said while it reads'
            $footer.ToolTip | Should -BeNullOrEmpty
            Wait-DhcpPage
        }

        It 'Filters again on Expire when the texts now keep other rows, and only then, giving the keys back' {
            Enter-DhcpPage
            Wait-DhcpPage
            $page = $script:DhcpPage
            $state = $page.Leases.ColumnFilter
            $rule = New-ColumnFilterRule $state.Specs['Expires'] 'Contains'
            $rule.Text = 'il y a'
            $state.Active['Expires'] = $rule
            $state.List = @($state.Active.Values)
            try {
                Update-PageFilter $page.Leases
                @($page.Leases.View).Count | Should -Be 2 -Because 'the expired lease and the declined one'
                $dated = @($page.Leases.Rows | Where-Object { $null -ne $_.Expires }).Count
                Mock Test-DhcpGridKeys { $true }
                Mock Set-GridFocus {}
                Update-DhcpClock ([datetime]::Now.AddDays(400))
                @($page.Leases.View).Count | Should -Be $dated
                $script:Root.FindName('dhcp_count').Text | Should -Match "^$dated baux sur 17 · Postes · "
                Should -Invoke Set-GridFocus -Times 1 -Exactly
                # Other texts, the same rows: the grid is left as it is.
                Update-DhcpClock ([datetime]::Now.AddDays(800))
                (Get-TestLease '10.0.1.14').ExpiresText | Should -BeExactly 'il y a 2 ans'
                Should -Invoke Set-GridFocus -Times 1 -Exactly
            }
            finally {
                Clear-ColumnFilter $state
                Update-PageFilter $page.Leases
            }
        }

        It 'Does nothing while the tab is not shown or the window is minimized' {
            Enter-DhcpPage
            Wait-DhcpPage
            $row = Get-TestLease '10.0.1.14'
            $text = $row.ExpiresText
            $count = $script:Root.FindName('dhcp_count').Text
            $later = $row.Expires.AddDays(10)
            $script:DhcpPage.Shown = $false
            Update-DhcpClock $later
            $script:DhcpPage.Shown = $true
            $script:win.WindowState = 'Minimized'
            Update-DhcpClock $later
            $row.ExpiresText | Should -BeExactly $text
            $script:Root.FindName('dhcp_count').Text | Should -BeExactly $count
        }

        It 'Says the times as of now when the tab is chosen again' {
            Enter-DhcpPage
            Wait-DhcpPage
            Show-TestGrid
            $row = Get-TestLease '10.0.1.14'
            $row.ExpiresText = 'périmé'
            Enter-DhcpPage
            $script:Root.UpdateLayout()
            $row.ExpiresText | Should -Match '^dans 1[34] h$'
            (Get-TestExpireText '10.0.1.14').Text | Should -BeExactly $row.ExpiresText
        }

        It 'Says when the leases of a scope kept in memory end as of now, when it is shown again; those just read are left' {
            Enter-DhcpPage
            Wait-DhcpPage
            $postes = $script:DhcpPage.Selected
            $row = Get-TestLease '10.0.1.14'
            $read = Get-DhcpScopeRead (Get-DhcpSelectedScope)
            foreach ($case in @{ Ago = 0; Said = '^périmé$' }, @{ Ago = 5; Said = '^dans 1[34] h$' }) {
                Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
                Wait-DhcpPage
                $row.ExpiresText = 'périmé'
                $read.ReadAt = [datetime]::Now.AddMinutes(-$case.Ago)
                Select-DhcpScope $postes
                Wait-DhcpPage
                [object]::ReferenceEquals((Get-TestLease '10.0.1.14'), $row) | Should -BeTrue -Because 'the scope isn''t read again'
                $row.ExpiresText | Should -Match $case.Said
            }
        }

        It 'Says when the leases left in their grid end as of now, back from Réservations' {
            Enter-DhcpPage
            Wait-DhcpPage
            $postes = $script:DhcpPage.Selected
            $row = Get-TestLease '10.0.1.14'
            Set-DhcpMode 'Reservations'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.8.0'
            Wait-DhcpPage
            Select-DhcpScope $postes
            Wait-DhcpPage
            $row.ExpiresText = 'périmé'
            Set-DhcpMode 'Leases'
            [object]::ReferenceEquals((Get-TestLease '10.0.1.14'), $row) | Should -BeTrue -Because 'the grid still has it'
            $row.ExpiresText | Should -Match '^dans 1[34] h$'
        }

        It 'Works out a long list on the first call after the window was minimized' {
            Enter-DhcpPage
            Wait-DhcpPage
            $script:DhcpPage.ClockTurn = 1
            $script:win.WindowState = 'Minimized'
            Update-DhcpClock
            $script:DhcpPage.ClockTurn | Should -Be 0
        }

        It 'Works out more than 10,000 leases on one call in five, the first after the grid is given rows' {
            Enter-DhcpPage
            Wait-DhcpPage
            $page = $script:DhcpPage
            $row = $page.Leases.Rows[0]
            $read = (Get-DhcpScopeRead (Get-DhcpSelectedScope)).PSObject.Copy()
            $read.Leases = @($row) * 10001
            Set-DhcpScopeCache $read
            $page.ReadVersion++
            Mock Update-DhcpExpiry {}
            Mock Update-DhcpExpiryCell {}
            $page.ClockTurn = 0
            foreach ($call in 1..11) { Update-DhcpClock }
            Should -Invoke Update-DhcpExpiry -Times 3 -Exactly
            Set-DhcpRow @($row)
            Update-DhcpClock
            Should -Invoke Update-DhcpExpiry -Times 4 -Exactly
            $read.Leases = @($row) * 10000
            $page.ReadVersion++
            foreach ($call in 1..3) { Update-DhcpClock }
            Should -Invoke Update-DhcpExpiry -Times 7 -Exactly
        }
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

Describe 'Actualiser and the queue, as the page keeps them' {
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
        foreach ($name in 'a', 'b', 'c') { $null = Add-DhcpQueueItem $page.Queue @{ Key = "scope|$name"; Kind = 'Scope'; Target = "dhcp-$name.demo.local"; Why = 'Plan'; Epoch = $page.Epoch } }
        $script:Started = [System.Collections.Generic.List[string]]::new()
        Mock Start-DhcpItemRead { $script:Started.Add($Item.Key); if ($Item.Key -ne 'scope|c') { throw 'start' } }
        Mock Complete-DhcpRead { Complete-DhcpQueueItem $script:DhcpPage.Queue $Item; if ($Item.Key -eq 'scope|a') { throw 'complete' } }
        Invoke-DhcpQueue
        @($script:Started) | Should -Be 'scope|a', 'scope|b', 'scope|c' -Because 'the failure of the first leaves the others started'
        foreach ($name in 'a', 'b') { $page.Queue.Servers["dhcp-$name.demo.local"].Running | Should -BeNullOrEmpty -Because "dhcp-$name is not left running" }
        $page.Queue.Servers['dhcp-c.demo.local'].Running.Key | Should -Be 'scope|c'
    }

    It 'A second Actualiser keeps the scopes the first had queued or started, not those the choice asked for' {
        $page = $script:DhcpPage
        Mock Start-DhcpLoad {}
        $scopes = foreach ($id in '10.0.1.0', '10.0.2.0', '10.0.3.0', '10.0.4.0') { New-TestScopeRow 'dhcp-01.demo.local' $id "Étendue $id" }
        Request-DhcpScope $scopes[0] 'Plan'
        Request-DhcpScope $scopes[1] 'Plan'
        Request-DhcpScope $scopes[2] 'Select'
        Request-DhcpScope $scopes[3] 'Select'
        $null = Get-DhcpQueueStart $page.Queue
        $page.Queue.Servers['dhcp-01.demo.local'].Running.Key | Should -Be 'scope|dhcp-01.demo.local|10.0.1.0' -Because 'the first of the line runs, the others wait'
        $page.Plan['dhcp-01.demo.local|10.0.9.0'] = $true
        Invoke-DhcpRefresh
        @($page.Plan.Keys | Sort-Object) | Should -Be 'dhcp-01.demo.local|10.0.1.0', 'dhcp-01.demo.local|10.0.2.0', 'dhcp-01.demo.local|10.0.9.0'
    }

    It 'Actualiser stops the reads under way: their servers are free at once, and nothing is said of it' {
        Enter-DhcpPage
        Wait-DhcpPage
        $page = $script:DhcpPage
        $script:Notices.Clear()
        # The server holds its answer 20 s; the ones asked after Tout actualiser come at once.
        $env:REPERE_FAKEAD_DHCP_DELAY = '20'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        $old = $page.Queue.Servers['dhcp-01.demo.local'].Running
        for ($i = 0; $i -lt 100 -and @($script:BackgroundReadList | Where-Object { -not $_.Clock.Started }).Count; $i++) { Start-Sleep -Milliseconds 50 }
        Start-Sleep -Milliseconds 300
        Remove-Item Env:\REPERE_FAKEAD_DHCP_DELAY
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Invoke-DhcpRefresh
        [object]::ReferenceEquals($page.Queue.Servers['dhcp-01.demo.local'].Running, $old) | Should -BeTrue -Because 'its server isn''t asked again before it has stopped'
        # And once more, while it stops.
        Invoke-DhcpRefresh
        Wait-DhcpPage
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 15 -Because 'the read under way would have taken 20 s'
        $script:Notices.Count | Should -Be 0
        $page.Selected | Should -Be 'dhcp-01.demo.local|10.0.4.0'
        (Get-DhcpScopeRead (Get-DhcpSelectedScope)).Problem | Should -BeExactly ''
        # dhcp-03 refuses its scopes: the fake servers' own.
        foreach ($name in $script:AllServers -ne 'dhcp-03.demo.local') { (Get-DhcpServerCache $name).Problem | Should -BeExactly '' -Because $name }
        $page.Queue.Wanted.Count | Should -Be 0
        $script:BackgroundStopping.Count | Should -Be 0
    }

    Context 'A server that would come first in the rail and doesn''t answer' {
        BeforeEach {
            # Four servers added, none read yet; what would be asked of them is only queued.
            $page = $script:DhcpPage
            $page.Servers = @($script:AllServers | ForEach-Object { [pscustomobject]@{ Name = $_ } })
            Mock Start-DhcpItemRead {}
            function Add-TestRead([string]$Name, [string[]]$Ids = @(), [string]$Problem = '') {
                # A server that answered, as Complete-DhcpRead has it.
                $read = New-DhcpServerRead $Name $Problem
                $read.Scopes = @($Ids | ForEach-Object { New-TestScopeRow $Name $_ "Étendue $_" })
                $item = (Get-DhcpQueueSlot $script:DhcpPage.Queue $Name).Running
                Complete-DhcpRead $(if ($item) { $item } else { @{ Key = "server|$Name"; Kind = 'Server'; Target = $Name; Why = 'Server'; Epoch = $script:DhcpPage.Epoch } }) $read $null $false
            }
            Update-DhcpGroup
            Update-DhcpWork
        }

        It 'Holds back the first scope for a second, not until it has failed' {
            $page.ScopeTimer.IsEnabled | Should -BeFalse -Because 'there is nothing to show yet'
            Add-TestRead 'dhcp-03.demo.local' '10.0.3.0'
            $page.Selected | Should -BeNullOrEmpty
            $page.ScopeTimer.IsEnabled | Should -BeTrue
            $page.ScopeTimer.Interval | Should -Be ([timespan]::FromSeconds(1))
            Select-DhcpScopeLate
            $page.Selected | Should -BeExactly 'dhcp-03.demo.local|10.0.3.0'
            $page.ScopeTimer.IsEnabled | Should -BeFalse
            $page.Queue.Servers['dhcp-03.demo.local'].Running.Key | Should -BeExactly 'scope|dhcp-03.demo.local|10.0.3.0' -Because 'it is read'
            $script:Root.FindName('dhcp_title').Text | Should -BeExactly 'Étendue 10.0.3.0'
            # The first servers answer at last: the scope shown stays.
            Add-TestRead 'dhcp-01.demo.local' '10.0.1.0'
            $page.Selected | Should -BeExactly 'dhcp-03.demo.local|10.0.3.0'
            $page.ScopeTimer.IsEnabled | Should -BeFalse
            Add-TestRead 'dhcp-02.demo.local' -Problem 'le serveur ne répond pas'
            Add-TestRead 'dhcp-nord.nord.demo.local' '10.0.9.0'
            $page.Selected | Should -BeExactly 'dhcp-03.demo.local|10.0.3.0'
        }

        It 'Changes nothing when it answers within the second: the first scope of the first server' {
            Add-TestRead 'dhcp-03.demo.local' '10.0.3.0'
            Add-TestRead 'dhcp-02.demo.local' '10.0.2.0'
            $page.Selected | Should -BeNullOrEmpty
            Add-TestRead 'dhcp-01.demo.local' '10.0.1.0'
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
            Select-DhcpScopeLate
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
        }

        It 'Counts one second, not one from each answer' {
            Add-TestRead 'dhcp-nord.nord.demo.local' '10.0.9.0'
            $page.ScopeTimer.Interval = [timespan]::FromMilliseconds(300)
            Start-Sleep -Milliseconds 350
            # A second start would count anew: the tick, due by now, wouldn't come at the next pump.
            Add-TestRead 'dhcp-03.demo.local' '10.0.3.0'
            try { [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle) }
            finally { $page.ScopeTimer.Interval = [timespan]::FromSeconds(1) }
            $page.Selected | Should -BeExactly 'dhcp-03.demo.local|10.0.3.0'
        }

        It 'Leaves alone a scope chosen meanwhile, and an address searched whose scope may still come' {
            Add-TestRead 'dhcp-nord.nord.demo.local' '10.0.9.0', '10.0.10.0'
            Select-DhcpScope 'dhcp-nord.nord.demo.local|10.0.10.0'
            Select-DhcpScopeLate
            $page.Selected | Should -BeExactly 'dhcp-nord.nord.demo.local|10.0.10.0'
            $page.Selected = $null
            $page.Query = '10.0.1.20'
            $page.ScopeTimer.Start()
            Select-DhcpScopeLate
            $page.Selected | Should -BeNullOrEmpty
            $page.ScopeTimer.IsEnabled | Should -BeFalse
            Add-TestRead 'dhcp-01.demo.local' '10.0.1.0'
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0' -Because 'it holds the address'
            $page.Answer | Should -BeExactly '10.0.1.20'
        }

        It 'After Actualiser, keeps the scope that was chosen while its server hasn''t answered' {
            Mock Start-DhcpLoad {}
            Add-TestRead 'dhcp-03.demo.local' '10.0.3.0'
            $page.ScopeTimer.IsEnabled | Should -BeTrue
            Invoke-DhcpRefresh
            $page.ScopeTimer.IsEnabled | Should -BeFalse -Because 'the wait starts anew with the servers'' answers'
            $page.Servers = @($script:AllServers | ForEach-Object { [pscustomobject]@{ Name = $_ } })
            $page.Selected = 'dhcp-01.demo.local|10.0.1.0'
            Add-TestRead 'dhcp-03.demo.local' '10.0.3.0'
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
            $page.ScopeTimer.IsEnabled | Should -BeFalse
            Select-DhcpScopeLate
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
        }

        It 'With only folded servers read, shows the first of them after the second too' {
            $script:Appearance.FoldedDhcpServers = @('dhcp-02.demo.local', 'dhcp-03.demo.local')
            Add-TestRead 'dhcp-03.demo.local' '10.0.3.0'
            Add-TestRead 'dhcp-02.demo.local' '10.0.2.0'
            $page.Selected | Should -BeNullOrEmpty
            Select-DhcpScopeLate
            $page.Selected | Should -BeExactly 'dhcp-02.demo.local|10.0.2.0'
        }

        It 'Has nothing to show once the server that answered is removed' {
            Add-TestRead 'dhcp-03.demo.local' '10.0.3.0'
            Remove-TestServer 'DHCP-03'
            Select-DhcpScopeLate
            $page.Selected | Should -BeNullOrEmpty
        }
    }

    It 'Scopes gone through while their server is busy: only the last is read, and one gone past is read when it''s chosen again' {
        $page = $script:DhcpPage
        $page.Servers = @($script:AllServers | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        foreach ($name in $script:AllServers) { Set-DhcpServerCache (New-DhcpServerRead $name) }
        $ids = @(1..8 | ForEach-Object { "10.0.$_.0" })
        (Get-DhcpServerCache 'dhcp-01.demo.local').Scopes = @($ids | ForEach-Object { New-TestScopeRow 'dhcp-01.demo.local' $_ "Étendue $_" })
        Mock Start-DhcpItemRead {}
        Update-DhcpGroup
        # The first scope, chosen when the groups came in, then one Tout actualiser is still to read.
        $page.Plan['dhcp-01.demo.local|10.0.8.0'] = $true
        Update-DhcpWork
        $slot = $page.Queue.Servers['dhcp-01.demo.local']
        foreach ($id in $ids[1..5]) { Select-DhcpScope "dhcp-01.demo.local|$id" }
        $slot.Running.ScopeId | Should -Be '10.0.1.0'
        @($slot.Pending | ForEach-Object ScopeId) | Should -Be '10.0.6.0', '10.0.8.0' -Because 'the four gone past are dropped, not Tout actualiser''s'
        # Back to one gone past.
        Select-DhcpScope 'dhcp-01.demo.local|10.0.3.0'
        @($slot.Pending | ForEach-Object ScopeId) | Should -Be '10.0.3.0', '10.0.8.0'
        Complete-DhcpRead $slot.Running (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null $false
        $slot.Running.ScopeId | Should -Be '10.0.3.0'
        # And to one already read: only the plan's waits, and the one under way ends in the cache.
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
        @($slot.Pending | ForEach-Object ScopeId) | Should -Be '10.0.8.0'
        Complete-DhcpRead $slot.Running (New-TestScopeRead 'dhcp-01.demo.local' '10.0.3.0') $null $false
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.3.0' | Should -Not -BeNullOrEmpty
        Complete-DhcpRead $slot.Running (New-TestScopeRead 'dhcp-01.demo.local' '10.0.8.0') $null $false
        $page.Queue.Wanted.Count | Should -Be 0
    }

    It 'Scopes gone past are still read when F5 asked for them, or once their first server has failed' {
        $page = $script:DhcpPage
        $page.Servers = @($script:AllServers | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        foreach ($name in $script:AllServers) { Set-DhcpServerCache (New-DhcpServerRead $name) }
        $rows = @('10.0.1.0', '10.0.2.0', '10.0.3.0' | ForEach-Object { New-TestScopeRow 'dhcp-01.demo.local' $_ "Étendue $_" 'dhcp-02.demo.local' })
        (Get-DhcpServerCache 'dhcp-01.demo.local').Scopes = $rows
        Mock Start-DhcpItemRead {}
        # dhcp-02 is busy with something else.
        $null = Add-DhcpQueueItem $page.Queue @{ Key = 'server|dhcp-02.demo.local'; Kind = 'Server'; Target = 'dhcp-02.demo.local'; Why = 'Server'; Epoch = $page.Epoch }
        Update-DhcpGroup
        Update-DhcpWork
        $first = $page.Queue.Servers['dhcp-01.demo.local'].Running
        $first.ScopeId | Should -Be '10.0.1.0'
        # The second waits for dhcp-01, and F5 is pressed on it; the first fails, and goes to the partner's line.
        Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
        Invoke-DhcpScopeRefresh
        Select-DhcpScope 'dhcp-01.demo.local|10.0.3.0'
        @($page.Queue.Servers['dhcp-01.demo.local'].Pending | ForEach-Object ScopeId) | Should -Be '10.0.3.0', '10.0.2.0'
        $page.Refreshing.Count | Should -Be 1
        Complete-DhcpRead $first $null 'le serveur ne répond pas' $false
        Select-DhcpScope 'dhcp-01.demo.local|10.0.3.0'
        @($page.Queue.Servers['dhcp-02.demo.local'].Pending | ForEach-Object ScopeId) | Should -Be '10.0.1.0'
        $page.Queue.Wanted.Contains('scope|dhcp-01.demo.local|10.0.1.0') | Should -BeTrue
    }

    Context 'Servers that answer together' {
        BeforeEach {
            $page = $script:DhcpPage
            $page.Servers = @($script:AllServers | ForEach-Object { [pscustomobject]@{ Name = $_ } })
            function Get-TestGiven($Given) { if ($Given -is [string]) { throw $Given }; $Given }
            function Start-TestEnded($Item, $Given) {
                # The read of an item, running on its server as the queue has it, that ends at once with $Given (a text: its failure).
                $Item += @{ Epoch = $script:DhcpPage.Epoch }
                $null = $script:DhcpPage.Queue.Wanted.Add($Item.Key)
                (Get-DhcpQueueSlot $script:DhcpPage.Queue $Item.Target).Running = $Item
                Start-BackgroundRead -Command 'Get-TestGiven' -Arguments $Given -Pool (Get-DhcpReadPool) -Context $Item -OnDone { param($context, $result, $problem, $timedOut) Complete-DhcpRead $context $result $problem $timedOut }
                $Item
            }
            function Start-TestServer([string]$Name, [string[]]$Ids = @()) {
                $read = New-DhcpServerRead $Name
                $read.Scopes = @($Ids | ForEach-Object { New-TestScopeRow $Name $_ "Étendue $_" })
                Start-TestEnded @{ Key = "server|$Name"; Kind = 'Server'; Target = $Name; Why = 'Server' } $read
            }
            function Wait-TestEnded {
                # Started once the runspaces have opened, then ended, none of them handled yet.
                for ($i = 0; $i -lt 400 -and "$($script:DhcpReadPool.RunspacePoolStateInfo.State)" -ne 'Opened'; $i++) { Start-Sleep -Milliseconds 20 }
                foreach ($read in @($script:BackgroundReadList | Where-Object { -not $_.Handle })) { $read.Handle = $read.Shell.BeginInvoke() }
                for ($i = 0; $i -lt 400 -and @($script:BackgroundReadList | Where-Object { -not $_.Handle.IsCompleted }).Count; $i++) { Start-Sleep -Milliseconds 20 }
            }
            $script:Drawn = 0
            Mock Update-DhcpView { $script:Drawn++ }
            Mock Start-DhcpItemRead {}
        }
        AfterEach { $script:BackgroundReadTimer.Stop() }

        It 'Change the rail once, after the last of them, their servers free at once' {
            $null = Start-TestServer 'dhcp-01.demo.local' '10.0.1.0'
            $null = Start-TestServer 'dhcp-02.demo.local' '10.0.2.0'
            $null = Start-TestServer 'dhcp-03.demo.local' '10.0.3.0'
            $null = Add-DhcpQueueItem $page.Queue @{ Key = 'scope|waits'; Kind = 'Scope'; Target = 'dhcp-02.demo.local'; Why = 'Plan'; Epoch = $page.Epoch }
            Wait-TestEnded
            $page.ReadVersion = 0
            Complete-BackgroundRead
            $script:Drawn | Should -Be 1
            $page.ReadVersion | Should -Be 4 -Because 'three answers, and the groups made once'
            @($page.Groups | Where-Object { @($_.Scopes).Count }).Count | Should -Be 3
            $page.Queue.Servers['dhcp-02.demo.local'].Running.Key | Should -Be 'scope|waits'
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
            Complete-BackgroundRead
            $script:Drawn | Should -Be 1
        }

        It 'Count as still read until the rail has them: a redraw made before then must not give the keys to another server' {
            $page.Servers = @($page.Servers | Where-Object Name -In 'dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local')
            $script:Seen = @()
            Mock Update-DhcpView { $script:Seen += "$(Test-DhcpReadPending) $(@($page.Groups | Where-Object { @($_.Scopes).Count }).Count)" }
            foreach ($i in 2..3) { $null = Start-TestServer "dhcp-0$i.demo.local" "10.0.$i.0" }
            Wait-TestEnded
            Complete-BackgroundRead
            # The last server, and leases read again by Tout actualiser, in one tick.
            $null = Start-TestServer 'dhcp-01.demo.local' '10.0.1.0'
            $null = Start-TestEnded @{ Key = 'scope|dhcp-03.demo.local|10.0.3.0'; Kind = 'Scope'; Target = 'dhcp-03.demo.local'; Why = 'Plan'; Server = 'dhcp-03.demo.local'; ScopeId = '10.0.3.0'; ScopeName = 'x'; Partner = '' } (New-DhcpScopeRead 'dhcp-03.demo.local' '10.0.3.0' '')
            Wait-TestEnded
            $page.ViewAt = 0
            Complete-BackgroundRead
            $script:Seen | Should -Be @('True 2', 'True 2', 'False 3')
        }

        It 'Change it when a tick has no time for them all, and again for the rest' {
            foreach ($i in 1..3) { $null = Start-TestServer "dhcp-0$i.demo.local" "10.0.$i.0" }
            Wait-TestEnded
            foreach ($read in $script:BackgroundReadList) { $read.OnDone = { param($context, $result) Complete-DhcpRead $context $result $null $false; Start-Sleep -Milliseconds 15 } }
            foreach ($seen in 1..3) {
                # No time left after its first read.
                Complete-BackgroundRead -Most 5
                $script:Drawn | Should -Be $seen
                @($page.Groups | Where-Object { @($_.Scopes).Count }).Count | Should -Be $seen
            }
        }

        It 'Change it whatever becomes of the other one: <Case>' -ForEach @(
            foreach ($case in 'stopped', 'before Tout actualiser', 'its answer can''t be handled', 'given to the partner', 'a scope left', 'failed', 'out of time', 'none') {
                foreach ($last in $true, $false) { @{ Case = "$case, $(if ($last) { 'after it' } else { 'before it' })"; What = $case; Last = $last } }
            }
        ) {
            $other = {
                switch ($What) {
                    'none' { }
                    'failed' { $null = Start-TestEnded @{ Key = 'server|dhcp-02.demo.local'; Kind = 'Server'; Target = 'dhcp-02.demo.local'; Why = 'Server' } 'hors service' }
                    { $_ -in 'given to the partner', 'a scope left' } {
                        $item = Start-TestEnded @{ Key = 'scope|dhcp-02.demo.local|10.0.2.0'; Kind = 'Scope'; Target = 'dhcp-02.demo.local'; Why = 'Select'; Server = 'dhcp-02.demo.local'; ScopeId = '10.0.2.0'; ScopeName = 'x'; Partner = 'dhcp-03.demo.local' } 'hors service'
                        if ($_ -eq 'a scope left') { $item.Left = $true; $item.ReadStopped = $true }
                    }
                    default {
                        $item = Start-TestServer 'dhcp-02.demo.local' '10.0.2.0'
                        if ($_ -eq 'before Tout actualiser') { $item.Epoch-- }
                    }
                }
            }
            if (-not $Last) { . $other }
            $null = Start-TestServer 'dhcp-01.demo.local' '10.0.1.0'
            if ($Last) { . $other }
            if ($What -eq 'its answer can''t be handled') {
                $script:RealServerCache = ${function:Set-DhcpServerCache}
                Mock Set-DhcpServerCache { & $script:RealServerCache @PesterBoundParameters }
                Mock Set-DhcpServerCache { throw 'boom' } -ParameterFilter { $Read.Server -eq 'dhcp-02.demo.local' }
            }
            Wait-TestEnded
            $second = $script:BackgroundReadList | Where-Object { $_.Context.Target -eq 'dhcp-02.demo.local' }
            if ($What -in 'stopped', 'out of time') {
                # Never started, and stopped before it was; or past its limit: neither gives an answer.
                $second.Handle = $null
                $second.Stopped = $What -eq 'stopped'
                if ($What -eq 'out of time') {
                    $second.Shell = [powershell]::Create().AddScript('Start-Sleep -Seconds 30')
                    $second.Handle = $second.Shell.BeginInvoke()
                    $second.Timeout = 1
                    $second.Clock.Started = [datetime]::UtcNow.AddMinutes(-1)
                }
            }
            Complete-BackgroundRead
            @($page.Groups | Where-Object { 'dhcp-01.demo.local' -in $_.Servers }).Scopes.ScopeId | Should -Be '10.0.1.0'
            $page.Selected | Should -BeExactly 'dhcp-01.demo.local|10.0.1.0'
            $page.Queue.Servers['dhcp-01.demo.local'].Running.Key | Should -BeExactly 'scope|dhcp-01.demo.local|10.0.1.0'
            $script:Drawn | Should -BeGreaterThan 0
            $script:BackgroundTurnEnd.Count | Should -Be 0
            foreach ($read in @($script:BackgroundStopping)) { $null = $read.Handle.AsyncWaitHandle.WaitOne(10000) }
            Complete-BackgroundRead
        }
    }

    Context 'A scope left for another of its server while it''s read' {
        BeforeEach {
            # dhcp-01 has five scopes, dhcp-02 is its partner for the third; the first is chosen, and its read under way.
            $page = $script:DhcpPage
            $page.Servers = @($script:AllServers | ForEach-Object { [pscustomobject]@{ Name = $_ } })
            foreach ($name in $script:AllServers) { Set-DhcpServerCache (New-DhcpServerRead $name) }
            (Get-DhcpServerCache 'dhcp-01.demo.local').Scopes = @(1..5 | ForEach-Object { New-TestScopeRow 'dhcp-01.demo.local' "10.0.$_.0" "Étendue $_" 'dhcp-02.demo.local' })
            Mock Start-DhcpItemRead {}
            $script:StopAsked = [System.Collections.Generic.List[string]]::new()
            Mock Stop-BackgroundRead { $script:StopAsked.Add($Context.Key) }
            Update-DhcpGroup
            Update-DhcpWork
            $slot = $page.Queue.Servers['dhcp-01.demo.local']
            $first = $slot.Running
            $first.ScopeId | Should -Be '10.0.1.0'
            $first.Why | Should -Be 'Select'
            function Complete-TestStop($Item) {
                # Its read has stopped, as Complete-BackgroundRead tells it.
                $Item.ReadStopped = $true
                Complete-DhcpRead $Item $null 'Le pipeline a été arrêté.' $false
            }
        }

        It 'Is asked to stop, once, and its server is asked for the next only when it has' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.3.0'
            @($script:StopAsked) | Should -Be 'scope|dhcp-01.demo.local|10.0.1.0'
            [object]::ReferenceEquals($slot.Running, $first) | Should -BeTrue -Because 'one read at a time for a server'
            Complete-TestStop $first
            $slot.Running.ScopeId | Should -Be '10.0.3.0'
            Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0' | Should -BeNullOrEmpty -Because 'nothing was learnt of it: no failure is said either'
            (Get-DhcpQueueSlot $page.Queue 'dhcp-02.demo.local').Running | Should -BeNullOrEmpty -Because 'nor is its partner asked'
            $page.Queue.Wanted.Count | Should -Be 1
            # Chosen again, it's read.
            Complete-DhcpRead $slot.Running (New-TestScopeRead 'dhcp-01.demo.local' '10.0.3.0') $null $false
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            $slot.Running.ScopeId | Should -Be '10.0.1.0'
        }

        It 'Is read again when it was chosen again before its read had stopped' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            $slot.Pending.Count | Should -Be 0
            Complete-TestStop $first
            $slot.Running.ScopeId | Should -Be '10.0.1.0'
            [object]::ReferenceEquals($slot.Running, $first) | Should -BeFalse
            # Its new read is stopped too if it's left again.
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            $script:StopAsked.Count | Should -Be 2
            Complete-TestStop $slot.Running
            Complete-DhcpRead $slot.Running (New-TestScopeRead 'dhcp-01.demo.local' '10.0.2.0') $null $false
            $page.Queue.Wanted.Count | Should -Be 0
        }

        It 'Is read again with its figures when F5 was pressed on it before its read had stopped<Then>' -ForEach @(
            @{ Then = ''; Left = $false }, @{ Then = ', after the one shown by then'; Left = $true }
        ) {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            Invoke-DhcpScopeRefresh
            if ($Left) { Select-DhcpScope 'dhcp-01.demo.local|10.0.3.0' }
            $page.Refreshing.Count | Should -Be 1
            Complete-TestStop $first
            if ($Left) {
                $slot.Running.ScopeId | Should -Be '10.0.3.0'
                Complete-DhcpRead $slot.Running (New-TestScopeRead 'dhcp-01.demo.local' '10.0.3.0') $null $false
            }
            $slot.Running.ScopeId | Should -Be '10.0.1.0'
            $slot.Running.Figures | Should -BeTrue
            $page.Refreshing.Count | Should -Be 1
            Complete-DhcpRead $slot.Running (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null $false
            $page.Refreshing.Count | Should -Be 0
            $page.Queue.Wanted.Count | Should -Be 0 -Because 'one read was enough'
        }

        It 'Is kept when its read came in all the same: the call couldn''t be stopped' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            $script:StopAsked.Count | Should -Be 1
            Complete-DhcpRead $first (New-TestScopeRead 'dhcp-01.demo.local' '10.0.1.0') $null $false
            (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0').Problem | Should -BeExactly ''
            $slot.Running.ScopeId | Should -Be '10.0.2.0'
        }

        It 'Has a failure of its own said, whatever its words, its partner asked first' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            # The very words of a stop, which isn't one: the context doesn't say so.
            Complete-DhcpRead $first $null ([System.Management.Automation.PipelineStoppedException]::new().Message) $false
            $slot.Running.ScopeId | Should -Be '10.0.2.0'
            $partner = $page.Queue.Servers['dhcp-02.demo.local'].Running
            $partner.ScopeId | Should -Be '10.0.1.0'
            $partner['Left'] | Should -BeNullOrEmpty
            Complete-DhcpRead $partner $null 'hors service' $false
            (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0').Problem | Should -Match 'hors service'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.1.0'
            $page.Queue.Wanted.Contains($first.Key) | Should -BeFalse -Because 'it was read, and failed'
        }

        It 'Says so when it runs out of time, as any read' {
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            Set-DhcpServerCache (New-DhcpServerRead 'dhcp-02.demo.local' 'hors service')
            Complete-DhcpRead $first $null 'x' $true
            (Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.1.0').Problem | Should -Match 'pas de réponse en'
        }

        It 'Goes on when it isn''t only the choice that asked for it, or nothing waits for its server: <Case>' -ForEach @(
            @{ Case = 'Tout actualiser''s' }, @{ Case = 'F5''s' }, @{ Case = 'F5 pressed on it' }, @{ Case = 'its failover partner''s turn' }
            @{ Case = 'the other scope already read' }, @{ Case = 'the other scope on another server' }, @{ Case = 'from before Tout actualiser' }
        ) {
            $to = 'dhcp-01.demo.local|10.0.2.0'
            switch ($Case) {
                'Tout actualiser''s' { $first.Why = 'Plan' }
                'F5''s' { $first.Why = 'Refresh' }
                'F5 pressed on it' { Invoke-DhcpScopeRefresh }
                'its failover partner''s turn' { $first.FirstServer = 'dhcp-02.demo.local' }
                'the other scope already read' { Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.2.0') }
                'the other scope on another server' {
                    (Get-DhcpServerCache 'dhcp-nord.nord.demo.local').Scopes = @(New-TestScopeRow 'dhcp-nord.nord.demo.local' '10.0.9.0' 'Nord')
                    Update-DhcpGroup
                    $to = 'dhcp-nord.nord.demo.local|10.0.9.0'
                }
                'from before Tout actualiser' { $first.Epoch = $page.Epoch - 1 }
            }
            Select-DhcpScope $to
            $page.Selected | Should -BeExactly $to
            $script:StopAsked.Count | Should -Be 0
            $first['Left'] | Should -BeNullOrEmpty
        }

        It 'Leaves the rail''s foot saying nothing is read any more, when the one shown by then needs no read' {
            Set-DhcpScopeCache (New-TestScopeRead 'dhcp-01.demo.local' '10.0.3.0')
            Select-DhcpScope 'dhcp-01.demo.local|10.0.2.0'
            Select-DhcpScope 'dhcp-01.demo.local|10.0.3.0'
            $slot.Pending.Count | Should -Be 0
            $script:Root.FindName('dhcp_rail_footer').Text | Should -BeExactly 'Lecture de DHCP-01…'
            Complete-TestStop $first
            $script:Root.FindName('dhcp_rail_footer').Text | Should -Not -Match 'Lecture'
        }
    }

    It 'A scope left while its server holds the answer: the next comes at once, and nothing is said of the first' {
        Enter-DhcpPage
        Wait-DhcpPage
        $page = $script:DhcpPage
        $script:Notices.Clear()
        $env:REPERE_FAKEAD_DHCP_DELAY = '20'
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        for ($i = 0; $i -lt 100 -and @($script:BackgroundReadList | Where-Object { -not $_.Clock.Started }).Count; $i++) { Start-Sleep -Milliseconds 50 }
        Start-Sleep -Milliseconds 300
        Remove-Item Env:\REPERE_FAKEAD_DHCP_DELAY
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Select-DhcpScope 'dhcp-01.demo.local|10.0.12.0'
        Wait-DhcpPage
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 15 -Because 'the read under way would have taken 20 s'
        (Get-DhcpScopeRead (Get-DhcpSelectedScope)).Problem | Should -BeExactly ''
        Get-DhcpScopeCache 'dhcp-01.demo.local' '10.0.4.0' | Should -BeNullOrEmpty
        $script:Notices.Count | Should -Be 0
        $page.Queue.Wanted.Count | Should -Be 0
        Select-DhcpScope 'dhcp-01.demo.local|10.0.4.0'
        Wait-DhcpPage
        (Get-DhcpScopeRead (Get-DhcpSelectedScope)).Problem | Should -BeExactly ''
    }

    It 'What the scope shown or the address answered waits for is handled first, not the servers nor Tout actualiser''s scopes' {
        $script:Asked = @{}
        Mock Start-BackgroundRead { $script:Asked[$Context.Key] = [bool]$First }
        foreach ($item in @(
                @{ Key = 'server'; Kind = 'Server'; Why = 'Server' }, @{ Key = 'plan'; Kind = 'Scope'; Why = 'Plan' }, @{ Key = 'shown'; Kind = 'Scope'; Why = 'Select' }
                @{ Key = 'F5'; Kind = 'Scope'; Why = 'Refresh' }, @{ Key = 'answer'; Kind = 'Find'; Why = 'Answer' }, @{ Key = 'map'; Kind = 'Exclusion'; Why = 'Map' })) {
            Start-DhcpItemRead ($item + @{ Target = 'dhcp-01.demo.local'; ScopeId = '10.0.1.0'; ScopeName = 'Postes'; Address = '10.0.1.20' })
        }
        @($script:Asked.Keys | Where-Object { $script:Asked[$_] } | Sort-Object) | Should -Be 'answer', 'F5', 'map', 'shown'
        @($script:Asked.Keys | Where-Object { -not $script:Asked[$_] } | Sort-Object) | Should -Be 'plan', 'server'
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
        foreach ($i in 1..400) { $null = Add-DhcpQueueItem $page.Queue @{ Key = "scope|big|$i"; Kind = 'Scope'; Target = 'dhcp-big.demo.local'; Why = 'Plan'; Epoch = $page.Epoch } }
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

    It 'Says an error thrown while a read that can''t start is handled, and frees its server' {
        $null = Add-DhcpQueueItem $script:DhcpPage.Queue @{ Key = 'scope|a'; Kind = 'Scope'; Target = 'dhcp-01.demo.local'; Why = 'Plan' }
        Mock Start-DhcpItemRead { throw 'pas de runspace' }
        Mock Complete-DhcpRead { throw 'réponse perdue' }
        Mock Write-Host { }
        Invoke-DhcpQueue
        $script:Notices | Should -Contain '✖ Le résultat n''a pas pu être affiché : réponse perdue'
        @(Get-DhcpQueueBusy $script:DhcpPage.Queue).Count | Should -Be 0
    }

    It 'Invoke-DhcpQueue is free again after a start throws out of it' {
        $page = $script:DhcpPage
        $null = Add-DhcpQueueItem $page.Queue @{ Key = 'scope|x|1'; Kind = 'Scope'; Target = 'dhcp-x.demo.local'; Why = 'Plan'; Epoch = $page.Epoch }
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

    It 'Invoke-DhcpKey: F5 reads the scope shown, Ctrl+F5 everything, Ctrl+F the search box; other keys are left alone' {
        Mock Invoke-DhcpRefresh {}
        Mock Invoke-DhcpScopeRefresh {}
        Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::None }
        $f5 = [pscustomobject]@{ Key = 'F5'; Handled = $false }
        Invoke-DhcpKey $f5
        $f5.Handled | Should -BeTrue
        Should -Invoke Invoke-DhcpScopeRefresh -Times 1 -Exactly
        Should -Invoke Invoke-DhcpRefresh -Times 0 -Exactly
        $both = [System.Windows.Input.ModifierKeys]::Control -bor [System.Windows.Input.ModifierKeys]::Shift
        foreach ($modifier in [System.Windows.Input.ModifierKeys]::Shift, [System.Windows.Input.ModifierKeys]::Alt, $both) {
            Mock Get-DhcpKeyModifier { $modifier }.GetNewClosure()
            $other = [pscustomobject]@{ Key = 'F5'; Handled = $false }
            Invoke-DhcpKey $other
            $other.Handled | Should -BeFalse -Because "$modifier+F5 is no key of the page"
        }
        Should -Invoke Invoke-DhcpScopeRefresh -Times 1 -Exactly
        Should -Invoke Invoke-DhcpRefresh -Times 0 -Exactly
        Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::Control }
        $all = [pscustomobject]@{ Key = 'F5'; Handled = $false }
        Invoke-DhcpKey $all
        $all.Handled | Should -BeTrue
        Should -Invoke Invoke-DhcpRefresh -Times 1 -Exactly
        Should -Invoke Invoke-DhcpScopeRefresh -Times 1 -Exactly
        Mock Get-DhcpKeyModifier { [System.Windows.Input.ModifierKeys]::None }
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

    It 'Invoke-DhcpKey: Échap in the filter box clears it first, and leaves the search' {
        $page = $script:DhcpPage
        # The box with the keys: a window that isn't shown has none to give.
        $box = [pscustomobject]@{ Text = 'xyz'; IsKeyboardFocusWithin = $true }
        $box | Add-Member -MemberType ScriptMethod -Name Clear -Value { $this.Text = '' }
        $real = $page.Root
        $page.Query = 'postes'
        $page.Root = [pscustomobject]@{}
        $page.Root | Add-Member -MemberType ScriptMethod -Name FindName -Value { param($name) if ($name -eq 'dhcp_filter') { $box } else { $real.FindName($name) } }.GetNewClosure()
        try {
            $escape = [pscustomobject]@{ Key = 'Escape'; Handled = $false }
            Invoke-DhcpKey $escape
        }
        finally { $page.Root = $real }
        $escape.Handled | Should -BeTrue
        $box.Text | Should -Be ''
        $page.Query | Should -Be 'postes'
    }
}

Describe 'The rail for the keyboard, a screen reader and a large site' {
    BeforeAll {
        $script:KeyHost = [System.Windows.Controls.ContentControl]::new()
        if (-not $script:DhcpPage.Root) { Initialize-DhcpPage $script:KeyHost }
        $script:Root = $script:DhcpPage.Root
        function Get-RailButton { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { foreach ($child in $_.Children) { if ($child -is [System.Windows.Controls.Button]) { $child } } }) }
        function Get-RailServer { @($script:Root.FindName('dhcp_rail').Children | ForEach-Object { $_.Children[0].FindName('server_fold') }) }
        function Get-Speech($Element) { [System.Windows.Automation.AutomationProperties]::GetName($Element) }
        function Set-TestRail([object[]]$Groups, [string]$Query = '') {
            $page = $script:DhcpPage
            $page.Servers = @($Groups | ForEach-Object { $_.Servers } | ForEach-Object { [pscustomobject]@{ Name = $_ } })
            $page.Groups = $Groups
            $page.Query = $Query
            $page.ReadVersion++
        }
    }
    BeforeEach { Reset-DhcpPage }
    AfterEach { Reset-DhcpPage }

    It 'Is one Tab stop for the whole rail, the arrows going from a server or a scope to the next' {
        $rail = $script:Root.FindName('dhcp_rail')
        [System.Windows.Input.KeyboardNavigation]::GetTabNavigation($rail) | Should -Be 'Once'
        [System.Windows.Input.KeyboardNavigation]::GetDirectionalNavigation($rail) | Should -Be 'Contained'
    }

    It 'Finds again, in a rail built anew, the scope or the server that had the keys' {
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
        # The block gone (its server removed): the keys go to the first of the block that took its place, its server.
        $script:DhcpPage.Servers = @($script:DhcpPage.Servers) + [pscustomobject]@{ Name = 'dhcp-nord.nord.demo.local' }
        $script:DhcpPage.Added = @('dhcp-03.demo.local')
        Update-DhcpRail
        $found = Find-DhcpRailElement $rail $focus
        [System.Windows.Automation.AutomationProperties]::GetAutomationId($found) | Should -Be 'dhcp_server_DHCP_03'
        Find-DhcpRailElement $rail $null | Should -BeNullOrEmpty
        # A block past the rail's end now: the first of the last one.
        $found = Find-DhcpRailElement $rail @{ Id = 'dhcp_scope_parti'; Block = 1 }
        [System.Windows.Automation.AutomationProperties]::GetAutomationId($found) | Should -Be 'dhcp_server_DHCP_03'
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

    It 'The arrows go over what a search leaves in sight only' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $c = New-TestScopeRow 'dhcp-02.demo.local' '10.0.5.0' 'Salles'
        $d = New-TestScopeRow 'dhcp-03.demo.local' '10.0.6.0' 'Wi-Fi interne'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a, $b)), (New-TestGroup @('dhcp-02.demo.local') @($c)), (New-TestGroup @('dhcp-03.demo.local') @($d))) 'wi-fi'
        Update-DhcpRail
        $rail = $script:Root.FindName('dhcp_rail')
        $names = @($rail.Children | ForEach-Object { Get-DhcpBlockElement $_ } | ForEach-Object { Get-Speech $_ })
        $names | Should -Be 'DHCP-01', 'Wi-Fi invités, 10.0.4.0/24, remplie à 25 %', 'DHCP-03', 'Wi-Fi interne, 10.0.6.0/24, remplie à 25 %'
        Get-Speech (Get-DhcpRailNext $rail $script:DhcpPage.RailItems[(Get-DhcpScopeKey $b)] 1) | Should -Be 'DHCP-03' -Because 'DHCP-02 is hidden'
        # Nor over the scopes of a server folded.
        $script:DhcpPage.SearchFolded = @('dhcp-01.demo.local')
        Update-DhcpRail
        @($rail.Children | ForEach-Object { Get-DhcpBlockElement $_ } | ForEach-Object { Get-Speech $_ }) | Should -Be 'DHCP-01', 'DHCP-03', 'Wi-Fi interne, 10.0.6.0/24, remplie à 25 %'
    }

    It 'Entrée in the search box shows the first scope found, unless the one shown is among them, and gives its rows the keys' {
        Mock Set-DhcpResultFocus {}
        Mock Update-DhcpWork {}
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $b = New-TestScopeRow 'dhcp-01.demo.local' '10.0.4.0' 'Wi-Fi invités'
        $c = New-TestScopeRow 'dhcp-01.demo.local' '10.0.5.0' 'Wi-Fi interne'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a, $b, $c)))
        $page = $script:DhcpPage
        $page.Selected = Get-DhcpScopeKey $a
        $search = { param($text) $script:Root.FindName('dhcp_query').Text = $text; Start-DhcpSearch; Open-DhcpFound }
        & $search 'wi-fi'
        $page.Selected | Should -Be (Get-DhcpScopeKey $b)
        $page.Query | Should -Be 'wi-fi' -Because 'the others found stay in sight'
        Should -Invoke Set-DhcpResultFocus -Times 1 -Exactly
        Select-DhcpScope (Get-DhcpScopeKey $c)
        Open-DhcpFound
        $page.Selected | Should -Be (Get-DhcpScopeKey $c) -Because 'it was found too'
        Should -Invoke Set-DhcpResultFocus -Times 2 -Exactly
        & $search 'zzz'
        $page.Selected | Should -Be (Get-DhcpScopeKey $c)
        Should -Invoke Set-DhcpResultFocus -Times 2 -Exactly -Because 'with nothing found, the keys stay in the box'
        & $search ''
        Should -Invoke Set-DhcpResultFocus -Times 3 -Exactly
        $page.SearchTimer.Stop()
    }

    It 'Gives each scope a name a screen reader can use: prefix, how full, and whether it is chosen' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes' '' 40
        $off = New-TestScopeRow 'dhcp-01.demo.local' '10.0.9.0' 'Vieux' '' 0 $false
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a, $off)))
        $script:DhcpPage.Selected = Get-DhcpScopeKey $a
        Update-DhcpRail
        $buttons = @(Get-RailButton)
        Get-Speech $buttons[0] | Should -Be 'Postes, 10.0.1.0/24, remplie à 40 %, choisie'
        Get-Speech $buttons[1] | Should -Be 'Vieux, 10.0.9.0/24, inactive'
        # A search changes nothing of what they say.
        $script:DhcpPage.Query = 'postes'
        Update-DhcpRail
        Get-Speech $buttons[0] | Should -Be 'Postes, 10.0.1.0/24, remplie à 40 %, choisie'
    }

    It 'Says a server by its name, and as help what is under it: its domain, « basculement », what went wrong' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        $pair = New-TestGroup @('dhcp-01.demo.local', 'dhcp-02.demo.local') @($a) -Failed @('DHCP-02 : accès refusé')
        $refused = New-TestGroup @('dhcp-03.demo.local') @() 'accès refusé'
        Set-TestRail @($pair, $refused)
        Update-DhcpRail
        $servers = @(Get-RailServer)
        Get-Speech $servers[0] | Should -Be 'DHCP-01 ⇄ DHCP-02'
        [System.Windows.Automation.AutomationProperties]::GetHelpText($servers[0]) | Should -Be 'basculement, DHCP-02 : accès refusé'
        Get-Speech $servers[1] | Should -Be 'DHCP-03'
        [System.Windows.Automation.AutomationProperties]::GetHelpText($servers[1]) | Should -Be 'accès refusé'
        # And whose a scope is, as two servers can each have a « Wi-Fi ».
        [System.Windows.Automation.AutomationProperties]::GetHelpText(@(Get-RailButton)[0]) | Should -Be 'DHCP-01 ⇄ DHCP-02'
    }

    It 'Draws the bars'' track in the control''s color with an outline, which the high-contrast themes keep apart from the fill' {
        $a = New-TestScopeRow 'dhcp-01.demo.local' '10.0.1.0' 'Postes'
        Set-TestRail @((New-TestGroup @('dhcp-01.demo.local') @($a)))
        Update-DhcpRail
        $track = (@(Get-RailButton)[0].FindName('scope_bar')).Parent.Parent
        $track.BorderThickness.Left | Should -Be 1
        $outer = $script:Root.FindName('dhcp_usage_bar')
        $outer.BorderThickness.Left | Should -Be 1
        # The brushes are theme resources, which this test's application doesn't have: the XAML says which.
        $outline = 'Background="\{DynamicResource R\.Control\}" BorderBrush="\{DynamicResource R\.Border\}" BorderThickness="1"'
        $script:DhcpScopeItemXaml | Should -Match "VerticalAlignment=`"Center`" ClipToBounds=`"True`" $outline"
        $script:DhcpPageXamlTemplate | Should -Match "Margin=`"0,8,0,0`" ClipToBounds=`"True`" $outline"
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

    Context 'Its edge dragged, with more scopes than it shows' {
        BeforeAll {
            $script:Rail = $script:Root.FindName('dhcp_rail')
            $script:Scroll = $script:Root.FindName('dhcp_rail_scroll')
            function Send-TestDrag($e) { $script:Root.FindName('dhcp_splitter').RaiseEvent($e); $script:Root.UpdateLayout() }
            function Start-TestDrag { Send-TestDrag ([System.Windows.Controls.Primitives.DragStartedEventArgs]::new(0, 0)) }
            function Move-TestDrag([double]$By) { Send-TestDrag ([System.Windows.Controls.Primitives.DragDeltaEventArgs]::new($By, 0)) }
            function Stop-TestDrag([bool]$Canceled) { Send-TestDrag ([System.Windows.Controls.Primitives.DragCompletedEventArgs]::new(0, 0, $Canceled)) }
            function Get-TestBlockWidth { @($script:Rail.Children | ForEach-Object { [Math]::Round($_.ActualWidth, 1) }) }
            function Get-TestHeld { @($script:Rail.Children | Where-Object { -not [double]::IsNaN($_.Width) }).Count }
        }
        BeforeEach {
            Reset-DhcpPage
            Set-TestSite @(foreach ($n in 1..5) {
                    New-TestGroup @("dhcp-0$n.demo.local") @(foreach ($i in 1..15) { New-TestScopeRow "dhcp-0$n.demo.local" "10.$n.$i.0" "Étendue $n-$i" })
                })
            $script:Scroll.ScrollToVerticalOffset(0)
            Update-DhcpRail
            $script:Root.UpdateLayout()
            $script:Wide = @(Get-TestBlockWidth)[0]
        }
        AfterEach {
            Stop-TestDrag $false
            $script:Scroll.ScrollToVerticalOffset(0)
            Reset-DhcpPage
            Update-DhcpRail
        }

        It 'Moves what is in sight with it, and the rest once it''s let go or the drag is cancelled: <Canceled>' -ForEach @{ Canceled = $false }, @{ Canceled = $true } {
            Start-TestDrag
            Move-TestDrag 50
            $script:RailColumn.ActualWidth | Should -Be 350
            $during = @(Get-TestBlockWidth)
            $during[0] | Should -Be ($script:Wide + 50)
            $during[-1] | Should -Be $script:Wide -Because 'it is far below'
            Stop-TestDrag $Canceled
            Get-TestHeld | Should -Be 0
            @(Get-TestBlockWidth | Select-Object -Unique) | Should -Be ($script:Wide + $script:RailColumn.ActualWidth - 300)
        }

        It 'Lets them all follow as soon as <What> during the drag' -ForEach @(
            @{ What = 'a server''s answer adds a block'; Change = { $page.Groups = @($page.Groups) + (New-TestGroup @('dhcp-06.demo.local') @((New-TestScopeRow 'dhcp-06.demo.local' '10.6.1.0' 'Étendue 6-1'))); $page.Added = @($page.Added) + 'dhcp-06.demo.local'; Update-DhcpRail } }
            @{ What = 'a search shows the last ones'; Change = { $page.Query = 'dhcp-05'; Update-DhcpRail } }
            @{ What = 'the rail is scrolled'; Change = { $script:Scroll.ScrollToEnd() } }
        ) {
            $page = $script:DhcpPage
            Start-TestDrag
            Get-TestHeld | Should -BeGreaterThan 0
            Move-TestDrag 50
            . $Change
            $script:Root.UpdateLayout()
            Get-TestHeld | Should -Be 0
            Move-TestDrag 60
            @($script:Rail.Children | Where-Object Visibility -EQ 'Visible' | ForEach-Object { [Math]::Round($_.ActualWidth, 1) } | Select-Object -Unique).Count | Should -Be 1
            Stop-TestDrag $false
            @($script:Rail.Children | Where-Object Visibility -EQ 'Visible' | ForEach-Object { [Math]::Round($_.ActualWidth, 1) } | Select-Object -Unique) | Should -Be ($script:Wide + $script:RailColumn.ActualWidth - 300)
        }

        It 'Tout actualiser during the drag gives back blocks that follow it' {
            Mock Start-DhcpLoad { $script:DhcpPage.ListReading = $true; Update-DhcpRail }
            Start-TestDrag
            $held = $script:Rail.Children[4]
            [double]::IsNaN($held.Width) | Should -BeFalse
            Invoke-DhcpRefresh
            $script:Rail.Children.Count | Should -Be 0
            $script:DhcpPage.RailSpare.Blocks.Count | Should -Be 5
            [double]::IsNaN($held.Width) | Should -BeTrue
        }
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

    It 'Names each server of a list as if the whole list were gone over for it, whichever list is asked about' {
        # The rule as it's said, one server at a time.
        function Get-TestName([string]$Name, [object[]]$Servers) {
            $short = Get-DhcpShortName $Name
            if ($short -eq $Name) { return $short }
            if (@($Servers | Where-Object { $_ -and $_.Name -and $_.Name -ne $Name -and (Get-DhcpShortName $_.Name) -eq $short }).Count) { $Name } else { $short }
        }
        $random = [System.Random]::new(12)
        $labels = 'dhcp-01', 'DHCP-01', 'dhcp-02', 'srv', 'Été', 'ÉTÉ', '10'
        $domains = '.demo.local', '.nord.demo.local', '.DEMO.local', ''
        $lists = foreach ($i in 1..40) {
            $list = [object[]]@(foreach ($j in 1..$random.Next(1, 9)) { [pscustomobject]@{ Name = $labels[$random.Next($labels.Count)] + $domains[$random.Next($domains.Count)] } })
            if ($i % 5 -eq 0) { $list += $null, [pscustomobject]@{ Name = '' }, [pscustomobject]@{ Name = '10.0.0.5' }, [pscustomobject]@{ Name = $null } }
            , $list
        }
        $names = @(foreach ($label in $labels) { foreach ($domain in $domains) { "$label$domain" } }) + '10.0.0.5', '10.0.0.6', '', 'other.demo.local'
        # Each list in turn for each name, so that one's labels are never taken for another's.
        $wrong = foreach ($name in $names) {
            foreach ($list in $lists) {
                $said = Get-DhcpDistinctName $name $list
                if ($said -cne (Get-TestName $name $list)) { "$name among $($list.Name -join ', '): $said" }
            }
        }
        @($wrong | Select-Object -First 3) | Should -BeNullOrEmpty
        # A server added to AD's list is a new list.
        $before = [object[]]@([pscustomobject]@{ Name = 'dhcp-01.demo.local' })
        Get-DhcpDistinctName 'dhcp-01.demo.local' $before | Should -BeExactly 'DHCP-01'
        Get-DhcpDistinctName 'dhcp-01.demo.local' ($before + [pscustomobject]@{ Name = 'dhcp-01.nord.demo.local' }) | Should -BeExactly 'dhcp-01.demo.local'
        Get-DhcpDistinctName 'dhcp-01.demo.local' $before | Should -BeExactly 'DHCP-01'
    }

    It 'A list of servers is gone over once, whatever the number of servers named' {
        $list = [object[]]@(foreach ($i in 1..50) { [pscustomobject]@{ Name = "dhcp-$i.demo.local" } })
        Mock Get-DhcpShortName { ($Name -split '\.')[0].ToUpperInvariant() }
        foreach ($server in $list) { $null = Get-DhcpDistinctName $server.Name $list }
        Should -Invoke Get-DhcpShortName -Times 100 -Exactly -Because 'each one named, and each one of the list once'
    }

    It 'A search doesn''t name as unread a server down whose failover partner answered: the pair''s scopes are known' {
        $page = $script:DhcpPage
        $page.Servers = @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-03.demo.local' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $page.Saved = @($page.Servers.Name)
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-01.demo.local' 'le serveur ne répond pas')
        $two = New-DhcpServerRead 'dhcp-02.demo.local'
        $two.Failover = @([pscustomobject]@{ Name = 'pair'; Partner = 'dhcp-01.demo.local'; ScopeIds = @(); Mode = 'LoadBalance'; State = 'Normal' })
        Set-DhcpServerCache $two
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-03.demo.local' 'accès refusé (Utilisateurs DHCP)')
        $page.Query = 'zzz'
        $note = { Update-DhcpRail; $page.Root.FindName('dhcp_find_note').Text }
        Update-DhcpGroup
        & $note | Should -BeExactly 'Aucune étendue ni aucun serveur ajouté ne contient « zzz ». DHCP-03 n''a pas pu être lu.' -Because 'DHCP-03 has no partner that answered'
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-02.demo.local' 'le serveur ne répond pas')
        Update-DhcpGroup
        & $note | Should -BeExactly 'Aucune étendue ni aucun serveur ajouté ne contient « zzz ». DHCP-01, DHCP-02 et DHCP-03 n''ont pas pu être lus.' -Because 'of a pair whose two servers failed, nothing is known'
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
        $page.Query = 'zzz'
        Update-DhcpRail
        $page.Root.FindName('dhcp_find_note').Text | Should -BeLike '*. dhcp-01.demo.local et dhcp-01.nord.demo.local n''ont pas pu être lus.'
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
            [Math]::Round($Element.TranslatePoint([System.Windows.Point]::new(0, 0), $script:Scroll).Y, 3)
        }
        function Get-TestHeader([int]$Index) { $script:Rail.Children[$Index].Children[0] }
        function Get-TestScope([int]$Block, [int]$Index) { @($script:Rail.Children[$Block].Children | Where-Object { $_ -is [System.Windows.Controls.Button] })[$Index] }
        function Get-TestBlockTop([int]$Index) { [Math]::Round([System.Windows.Media.VisualTreeHelper]::GetOffset($script:Rail.Children[$Index]).Y, 3) }
    }
    BeforeEach {
        Reset-DhcpPage
        # Three servers of 15 scopes: far more than the rail shows.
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

    It 'Has its scroll bar right of the scopes, in the card, which are as wide with it as without' {
        $bar = $script:Scroll.Template.FindName('PART_VerticalScrollBar', $script:Scroll)
        $bar.Visibility | Should -Be 'Visible'
        $left = { param($element) $element.TranslatePoint([System.Windows.Point]::new(0, 0), $script:Scroll).X }
        & $left $bar | Should -BeGreaterOrEqual ((& $left $script:Rail) + $script:Rail.ActualWidth)
        $card = $script:Scroll.Parent.Parent
        ($bar.TranslatePoint([System.Windows.Point]::new($bar.ActualWidth, 0), $card)).X | Should -BeLessOrEqual $card.ActualWidth
        $width = $script:Rail.ActualWidth
        foreach ($i in 1, 2) { $script:Rail.Children[$i].Visibility = 'Collapsed' }
        foreach ($scope in @($script:Rail.Children[0].Children | Where-Object { $_ -is [System.Windows.Controls.Button] })[3..14]) { $scope.Visibility = 'Collapsed' }
        Update-TestLayout
        $bar.Visibility | Should -Be 'Collapsed'
        $script:Rail.ActualWidth | Should -Be $width
        $script:DhcpPage.RailKey = ''
        Update-DhcpRail
    }

    It 'Keeps a scroll bar''s thumb long enough to take, however many scopes there are' {
        $bar = $script:Scroll.Template.FindName('PART_VerticalScrollBar', $script:Scroll)
        $track = $bar.Template.FindName('PART_Track', $bar)
        $script:Rail.MinHeight = 60000
        try {
            Update-TestLayout
            $track.Thumb.ActualHeight | Should -BeGreaterOrEqual 28
        }
        finally { $script:Rail.MinHeight = 0 }
    }

    It 'Leaves every header in its place while nothing is scrolled' {
        $script:DhcpPage.RailPinned | Should -BeNullOrEmpty
        foreach ($i in 0..2) {
            Get-TestTop (Get-TestHeader $i) | Should -Be (Get-TestBlockTop $i)
        }
    }

    It 'Holds the header of the server scrolled at the top, over its scopes, and no other' {
        Set-TestScroll 300
        Get-TestTop (Get-TestHeader 0) | Should -Be 0
        Get-TestTop (Get-TestHeader 1) | Should -Be ([Math]::Round((Get-TestBlockTop 1) - 300, 3))
        [System.Windows.Controls.Panel]::GetZIndex((Get-TestHeader 0)) | Should -Be 1
        # The card's own background (no theme is loaded here): the scopes don't show through.
        $script:Root.Resources['R.Surface'] = [System.Windows.Media.Brushes]::Beige
        try { (Get-TestHeader 0).Background | Should -Be ([System.Windows.Media.Brushes]::Beige) } finally { $script:Root.Resources.Remove('R.Surface') }
        (Get-TestHeader 0).ActualWidth | Should -Be ((Get-TestScope 0 0).ActualWidth + 12) -Because 'the scopes are set in from it'
        # The next server: its own, and the first one's back where it was.
        $offset = [Math]::Round((Get-TestBlockTop 1) + 200)
        Set-TestScroll $offset
        Get-TestTop (Get-TestHeader 1) | Should -Be 0
        Get-TestTop (Get-TestHeader 0) | Should -Be ([Math]::Round((Get-TestBlockTop 0) - $offset, 3))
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

    It 'A search starts the rail at the first scope found, and its end brings back the scope chosen' {
        $page = $script:DhcpPage
        Mock Update-DhcpWork {}
        $page.Selected = 'dhcp-03.demo.local|10.3.10.0'
        Set-TestScroll $script:Scroll.ScrollableHeight
        $script:Root.FindName('dhcp_query').Text = 'Étendue 2-1'
        Start-DhcpSearch
        Update-TestLayout
        $script:Scroll.VerticalOffset | Should -Be 0
        @($script:Rail.Children | ForEach-Object Visibility) | Should -Be 'Collapsed', 'Visible', 'Collapsed'
        # 2-1, then 2-10 to 2-15.
        @(Get-DhcpFoundScope).Count | Should -Be 7
        $page.RailPinned | Should -BeNullOrEmpty -Because 'the servers hidden above aren''t scrolled past'
        Get-TestTop (Get-TestScope 1 0) | Should -BeGreaterOrEqual (Get-TestHeader 1).ActualHeight
        Get-TestTop (Get-TestScope 1 0) | Should -BeLessThan $script:Scroll.ViewportHeight
        Clear-DhcpSearch
        Update-TestLayout
        $chosen = Get-TestScope 2 9
        $chosen.CommandParameter | Should -Be $page.Selected
        Get-TestTop $chosen | Should -BeGreaterOrEqual (Get-TestHeader 2).ActualHeight
        [Math]::Round((Get-TestTop $chosen) + $chosen.ActualHeight, 3) | Should -BeLessOrEqual ([Math]::Round($script:Scroll.ViewportHeight, 3))
        $page.SearchTimer.Stop()
    }

    It 'Goes up and down in the rail''s order, whatever is held at the top' {
        Set-TestScroll 300
        $first = @(Get-DhcpBlockElement $script:Rail.Children[0])
        $second = @(Get-DhcpBlockElement $script:Rail.Children[1])
        foreach ($i in 1..15) {
            [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $first[$i] -1), $first[$i - 1]) | Should -BeTrue
            [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $first[$i - 1] 1), $first[$i]) | Should -BeTrue
        }
        # From a server to the next, by its header; none past the ends, nor from elsewhere.
        [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $first[15] 1), $second[0]) | Should -BeTrue
        [object]::ReferenceEquals((Get-DhcpRailNext $script:Rail $second[0] -1), $first[15]) | Should -BeTrue
        Get-DhcpRailNext $script:Rail $first[0] -1 | Should -BeNullOrEmpty
        Get-DhcpRailNext $script:Rail (Get-TestScope 2 14) 1 | Should -BeNullOrEmpty
        Get-DhcpRailNext $script:Rail $script:Root.FindName('dhcp_query') 1 | Should -BeNullOrEmpty
    }

    It 'Folded while it is held at the top, a server stays in sight, and the next comes up under it' {
        Set-TestScroll ([Math]::Round((Get-TestBlockTop 1) + 300))
        [object]::ReferenceEquals($script:DhcpPage.RailPinned, (Get-TestHeader 1)) | Should -BeTrue
        Switch-DhcpFold 'dhcp-02.demo.local'
        Update-TestLayout
        Get-TestTop (Get-TestHeader 1) | Should -Be 0
        Get-TestTop (Get-TestHeader 2) | Should -BeLessThan 100
        Switch-DhcpFold 'dhcp-02.demo.local'
        Update-TestLayout
        Get-TestTop (Get-TestHeader 1) | Should -Be 0
    }

    It 'Leaves a server with no scope to scroll away' {
        $script:DhcpPage.Groups = @(New-TestGroup @('dhcp-01.demo.local') @() 'injoignable') + @($script:DhcpPage.Groups[1, 2])
        Update-DhcpRail
        Update-TestLayout
        Set-TestScroll 15
        $script:DhcpPage.RailPinned | Should -BeNullOrEmpty
        Get-TestTop (Get-TestHeader 0) | Should -Be ([Math]::Round((Get-TestBlockTop 0) - 15, 3))
    }
}

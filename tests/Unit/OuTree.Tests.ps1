# The OU trees' OUs (OuTree.ps1), without their windows: a domain's OUs read in the background within a time limit, kept
# for the session and read again, so a tree knows when they changed; a read stopped when its tree no longer wants it;
# and the filter box, which narrows the tree as the typing pauses. The trees themselves are tested by Test-RepereUI.ps1's
# Actions, Settings, MoveRootsLong and Unreachable sessions.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $script:win = [pscustomobject]@{ Cursor = $null }

    # Search runspaces with the fake AD, as Repère opens them.
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $state.ImportPSModule((Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'))
    $script:rowBuilderScript = $script:LanguageScript
    $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 4, $state, $Host)
    $script:searchPool.Open()

    function Wait-Read {
        # The reads under way, until they end, then their OnDone, as the window's timer runs it.
        for ($i = 0; $i -lt 200 -and @($script:BackgroundReadList | Where-Object { -not ($_.Handle -and $_.Handle.IsCompleted) }).Count; $i++) {
            Start-Sleep -Milliseconds 50
            Complete-BackgroundRead
        }
        Complete-BackgroundRead
    }

    function Clear-Stopped {
        # The reads stopped, waited for and disposed of.
        foreach ($read in @($script:BackgroundStopping)) { $null = $read.Handle.AsyncWaitHandle.WaitOne(10000) }
        Complete-BackgroundRead
    }

    function New-Tree {
        # A tree's state, and what its OnDone was told, in order.
        @{ OuLoad = $null; OuKey = $null; Told = [System.Collections.Generic.List[object]]::new() }
    }

    # What a tree's OnDone does here: keeps what it's told.
    $script:TellTree = {
        param($tree, $domain, $problem, $changed)
        $tree.Told.Add([pscustomobject]@{ Domain = $domain; Problem = $problem; Changed = $changed })
    }

    function Wait-Dispatcher([int]$Milliseconds) {
        # The window's thread runs its timers for that long, as it does while a window shows.
        $frame = [System.Windows.Threading.DispatcherFrame]::new()
        $stop = [System.Windows.Threading.DispatcherTimer]::new()
        $stop.Interval = [timespan]::FromMilliseconds($Milliseconds)
        $stop.Tag = $frame
        $stop.Add_Tick({ param($timer) $timer.Stop(); $timer.Tag.Continue = $false })
        $stop.Start()
        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
    }
}

AfterAll {
    Clear-Stopped
    $script:searchPool.Dispose()
    $script:searchPool = $null
}

Describe 'Start-OuLoad: a domain''s OUs, read for a tree' {
    BeforeEach {
        $script:ouCache = @{}
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'fakead.log'
        Clear-FakeADLog
    }
    AfterEach {
        $env:REPERE_FAKEAD_LOG = $null
        $env:REPERE_FAKEAD_SLOW = $null
        $env:REPERE_FAKEAD_UNREACHABLE = $null
        $env:REPERE_FAKEAD_NO_COMMON_OU = $null
        Clear-Stopped
    }

    It 'Reads the domain and its OUs, keeps them for the session, and tells the tree they changed from none' {
        $tree = New-Tree
        Start-OuLoad $tree 'demo.local' $script:TellTree
        $tree.OuLoad | Should -Not -BeNullOrEmpty
        Wait-Read
        $tree.Told | Should -HaveCount 1
        "$($tree.Told[0].Domain) $($tree.Told[0].Problem) $($tree.Told[0].Changed)" | Should -BeExactly 'demo.local  True'
        $tree.OuLoad | Should -BeNullOrEmpty
        $info = $script:ouCache['demo.local']
        "$($info.DomainDN) | $($info.Computers)" | Should -BeExactly 'DC=demo,DC=local | CN=Computers,DC=demo,DC=local'
        @($info.OUs.DistinguishedName) | Should -Contain 'OU=Communs-Kiosques,OU=Kiosques,DC=demo,DC=local'
        $info.Key | Should -BeExactly (Get-OuListKey $info)
        (@(Read-FakeADLog | ForEach-Object { "$($_.Command) on $($_.Server)" }) -join ' | ') | Should -BeExactly 'Get-ADDomain on demo.local | Get-ADOrganizationalUnit on demo.local'
    }

    It 'Read again, says whether the OUs differ from those the tree shows: an OU made or deleted since' {
        $tree = New-Tree
        Start-OuLoad $tree 'demo.local' $script:TellTree
        Wait-Read
        # The tree built from them (Update-OuTree, Update-MoveRootTree).
        $tree.OuKey = $script:ouCache['demo.local'].Key
        Start-OuLoad $tree 'demo.local' $script:TellTree
        Wait-Read
        $tree.Told[1].Changed | Should -BeFalse
        # The Communs OUs deleted: the tree is built again; and made again, built again once more.
        $env:REPERE_FAKEAD_NO_COMMON_OU = '1'
        Start-OuLoad $tree 'demo.local' $script:TellTree
        Wait-Read
        $tree.Told[2].Changed | Should -BeTrue
        @($script:ouCache['demo.local'].OUs.Name) | Should -Not -Contain 'Communs'
        $tree.OuKey = $script:ouCache['demo.local'].Key
        $env:REPERE_FAKEAD_NO_COMMON_OU = $null
        Start-OuLoad $tree 'demo.local' $script:TellTree
        Wait-Read
        $tree.Told[3].Changed | Should -BeTrue
        @($script:ouCache['demo.local'].OUs.Name) | Should -Contain 'Communs'
    }

    It 'Says a domain that can''t be reached, in French, and keeps the OUs read before' {
        $tree = New-Tree
        Start-OuLoad $tree 'nord.demo.local' $script:TellTree
        Wait-Read
        $before = $script:ouCache['nord.demo.local']
        $env:REPERE_FAKEAD_UNREACHABLE = 'nord.demo.local'
        Start-OuLoad $tree 'nord.demo.local' $script:TellTree
        Wait-Read
        $tree.Told[1].Problem | Should -BeLike 'Le serveur ne répond pas*'
        $tree.Told[1].Changed | Should -BeFalse
        [object]::ReferenceEquals($script:ouCache['nord.demo.local'], $before) | Should -BeTrue
    }

    It 'Stops waiting for a DC that doesn''t answer, and says so' {
        # Each call to nord.demo.local takes 3 s here: past the 1 s given.
        $env:REPERE_FAKEAD_SLOW = 'nord.demo.local=3000'
        $tree = New-Tree
        Start-OuLoad $tree 'nord.demo.local' $script:TellTree -Timeout 1
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        for ($i = 0; $i -lt 100 -and -not $tree.Told.Count; $i++) { Start-Sleep -Milliseconds 50; Complete-BackgroundRead }
        $watch.ElapsedMilliseconds | Should -BeLessThan 2500
        $tree.Told | Should -HaveCount 1
        $tree.Told[0].Problem | Should -BeExactly 'pas de réponse du contrôleur de domaine après 1 secondes'
        $tree.OuLoad | Should -BeNullOrEmpty
        $script:ouCache.ContainsKey('nord.demo.local') | Should -BeFalse
    }

    It 'Waits a minute by default: a read''s 30 seconds, and as long again for a large domain''s OUs' {
        $script:OuReadTimeout | Should -Be (2 * $script:ReadTimeout)
        $tree = New-Tree
        Start-OuLoad $tree 'demo.local' $script:TellTree
        $script:BackgroundReadList[$script:BackgroundReadList.Count - 1].Timeout | Should -Be 60
        Wait-Read
    }

    It 'Stopped (the tree closed), tells the tree nothing and frees its runspace; a new read replaces the one under way' {
        $env:REPERE_FAKEAD_SLOW = 'nord.demo.local=3000'
        $tree = New-Tree
        Start-OuLoad $tree 'nord.demo.local' $script:TellTree
        $read = $script:BackgroundReadList[$script:BackgroundReadList.Count - 1]
        for ($i = 0; $i -lt 100 -and -not $read.Clock.Started; $i++) { Start-Sleep -Milliseconds 20 }
        Stop-OuLoad $tree
        $tree.OuLoad | Should -BeNullOrEmpty
        # Stopped in its wait, not 3 s later.
        $read.Handle.AsyncWaitHandle.WaitOne(1500) | Should -BeTrue
        Wait-Read
        $tree.Told | Should -HaveCount 0
        $script:ouCache.ContainsKey('nord.demo.local') | Should -BeFalse
        # Another domain chosen during a read: only its OUs are told.
        Start-OuLoad $tree 'nord.demo.local' $script:TellTree
        Start-OuLoad $tree 'demo.local' $script:TellTree
        Wait-Read
        Clear-Stopped
        @($tree.Told.Domain) | Should -Be @('demo.local')
    }
}

Describe 'Register-OuFilter: the tree narrowed as the typing pauses' {
    BeforeEach {
        $script:FilterBox = [System.Windows.Controls.TextBox]::new()
        $script:FilterRuns = [System.Collections.Generic.List[string]]::new()
        Register-OuFilter $script:FilterBox { $script:FilterRuns.Add($script:FilterBox.Text) }
    }

    It 'Narrows it at the first key, then once for the keys typed right after' {
        $script:FilterBox.Text = 'c'
        $script:FilterRuns -join ',' | Should -BeExactly 'c'
        foreach ($text in 'co', 'com', 'comm') { $script:FilterBox.Text = $text }
        $script:FilterRuns -join ',' | Should -BeExactly 'c'
        Wait-Dispatcher 600
        $script:FilterRuns -join ',' | Should -BeExactly 'c,comm'
        # The pause over, the next key narrows it at once again.
        $script:FilterBox.Text = 'comm-'
        $script:FilterRuns -join ',' | Should -BeExactly 'c,comm,comm-'
        Wait-Dispatcher 400
        $script:FilterRuns -join ',' | Should -BeExactly 'c,comm,comm-'
    }

    It 'Sync-OuFilter applies the text still waiting at once (before the OU chosen is used), and nothing when none is' {
        $script:FilterBox.Text = 'S'
        $script:FilterBox.Text = 'Se'
        Sync-OuFilter $script:FilterBox
        $script:FilterRuns -join ',' | Should -BeExactly 'S,Se'
        Wait-Dispatcher 400
        Sync-OuFilter $script:FilterBox
        $script:FilterRuns -join ',' | Should -BeExactly 'S,Se'
    }
}

Describe 'Get-OuOpened: the OUs opened, kept when a tree is built again' {
    It 'Gives the OUs the user opened, not those a filter opened or closed' {
        $items = @{}
        foreach ($dn in 'OU=Postes,DC=demo,DC=local', 'OU=Communs,OU=Postes,DC=demo,DC=local', 'OU=Kiosques,DC=demo,DC=local') {
            $item = [System.Windows.Controls.TreeViewItem]::new()
            [System.Windows.Automation.AutomationProperties]::SetName($item, (($dn -split ',')[0] -replace '^OU=', ''))
            $items[$dn] = $item
        }
        $null = $items['OU=Postes,DC=demo,DC=local'].Items.Add($items['OU=Communs,OU=Postes,DC=demo,DC=local'])
        $tree = @($items['OU=Postes,DC=demo,DC=local'], $items['OU=Kiosques,DC=demo,DC=local'])
        $items['OU=Kiosques,DC=demo,DC=local'].IsExpanded = $true
        @(Get-OuOpened $items) | Should -Be @('OU=Kiosques,DC=demo,DC=local')
        # Communs found: Postes opened, Kiosques closed, by the filter.
        Set-OuFilter $tree 'Communs' | Should -BeTrue
        "$($items['OU=Postes,DC=demo,DC=local'].IsExpanded) $($items['OU=Kiosques,DC=demo,DC=local'].IsExpanded)" | Should -BeExactly 'True False'
        @(Get-OuOpened $items) | Should -Be @('OU=Kiosques,DC=demo,DC=local')
        $null = Set-OuFilter $tree ''
        @(Get-OuOpened $items) | Should -Be @('OU=Kiosques,DC=demo,DC=local')
    }
}

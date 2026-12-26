# The time limits on what waits for a DC, without the window: a background read stopped once its DC hasn't answered in
# time (Start-BackgroundRead), a domain's search stopped while AD hasn't sent anything (Test-SearchTimedOut,
# Stop-SilentSearch, the search scripts' clock), and the users' changes run in the background (Start-ADWrite), which
# say « may have been made » rather than « failed » when their DC stops answering.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    # What the main script gives (not loaded here): the window's pointer, the toast and the reports, kept, not shown.
    $script:win = [pscustomobject]@{ Cursor = $null }
    $script:Shown = [System.Collections.Generic.List[string]]::new()
    function Show-ActionNotice { $script:Shown.Add("Notice: $($args -join ' ')") }
    function Hide-ActionNotice {}
    function Show-ActionReport { param([string[]]$Lines, [string]$Title, $Owner, [string]$Many, [string[]]$Outcome) $script:Shown.Add("Report: $Title | $($Lines -join ' | ')") }
    function Show-Dialog { param([string]$Title, [string]$Message, $Owner, [string]$Icon, [string]$Tone) $script:Shown.Add("Dialog: $Title | $Message") }
    # The password's dialog builds XAML from the window's styles: what it's given is kept instead.
    function Show-NewPassword { param($Row, [string]$Password, [bool]$MustChange, [string[]]$Problems, $Owner, [switch]$Unsure, [int]$Timeout) $script:Shown.Add("Password: $Password | Unsure=$([bool]$Unsure) | $($Problems -join ' ; ')") }

    function Start-TestPool {
        # A search runspace with the fake AD, as Repère opens them; the row builder is the language's (Tr).
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $state.ImportPSModule((Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'))
        $script:rowBuilderScript = $script:LanguageScript
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 4, $state, $Host)
        $script:searchPool.Open()
    }

    function Wait-Read {
        # The reads under way, until they end, then their OnDone, as the window's timer runs it.
        for ($i = 0; $i -lt 200 -and @($script:BackgroundReadList | Where-Object { -not $_.Handle.IsCompleted }).Count; $i++) { Start-Sleep -Milliseconds 50 }
        Complete-BackgroundRead
    }

    function Wait-ReadStarted {
        # Until every read has started on its runspace, so its time limit counts.
        for ($i = 0; $i -lt 200 -and @($script:BackgroundReadList | Where-Object { -not $_.Clock.Started }).Count; $i++) { Start-Sleep -Milliseconds 20 }
    }

    function Wait-ReadTimedOut($Read, [scriptblock]$Until = { $true }) {
        # Until $Read is past its time limit, as Complete-BackgroundRead judges it (Test-ReadTimedOut), and $Until holds
        # (a step done first): 15 s at most. Rather than a sleep a little longer than the limit, which a slow runner can
        # outlast before the step it waits for is done.
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while (-not ((Test-ReadTimedOut $Read) -and (& $Until))) {
            if ($watch.Elapsed.TotalSeconds -ge 15) { throw "The read wasn't past its limit of $($Read.Timeout) s, or what it waits for wasn't done, after 15 s." }
            Start-Sleep -Milliseconds 50
        }
    }

    function Get-LastRead {
        $script:BackgroundReadList[$script:BackgroundReadList.Count - 1]
    }

    function Clear-Stopped {
        # The reads stopped at their limit, waited for and disposed of.
        foreach ($read in @($script:BackgroundStopping)) { $null = $read.Handle.AsyncWaitHandle.WaitOne(10000) }
        Complete-BackgroundRead
    }

    function New-UserRow([string]$Domain, [string]$Filter) {
        # A row of the Utilisateurs page for a user of the fake AD, locked and enabled as the page shows it.
        $user = Get-ADUser -Server $Domain -LDAPFilter $Filter | Select-Object -First 1
        [pscustomobject]@{
            Login = [string]$user.SamAccountName; Name = [string]$user.Name; Domain = $Domain; DistinguishedName = [string]$user.DistinguishedName
            IsLocked = $true; IsEnabled = $true; IsExpired = $false; State = 'Verrouillé'; PasswordNeverExpires = $false
            Password = ''; PasswordTone = ''; PasswordTip = ''; PasswordSort = [int64]0; PasswordState = ''
        }
    }
}

Describe 'Start-BackgroundRead: a time limit for a DC that stops answering' {
    BeforeAll {
        $script:rowBuilderScript = ''
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2)
        $script:searchPool.Open()
        function Wait-SlowRead { Start-Sleep -Seconds 30 }
        function Get-QuickRead { 'lu' }
    }

    AfterAll {
        Clear-Stopped
        $script:searchPool.Dispose()
        $script:searchPool = $null
    }

    It 'Stops a read past its limit, without waiting for it, and tells its OnDone why' {
        $done = @{ Count = 0 }
        Start-BackgroundRead -Command 'Wait-SlowRead' -Timeout 1 -OnDone {
            param($context, $read, $problem, $timedOut)
            $done.Count++; $done.Read = $read; $done.Problem = $problem; $done.TimedOut = $timedOut
        }.GetNewClosure()
        $read = $script:BackgroundReadList[$script:BackgroundReadList.Count - 1]
        Wait-ReadStarted
        Complete-BackgroundRead
        $done.Count | Should -Be 0
        Wait-ReadTimedOut $read
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Complete-BackgroundRead
        $watch.ElapsedMilliseconds | Should -BeLessThan 10000 -Because 'the read sleeps 30 s: it is stopped, not waited for'
        $done.Count | Should -Be 1
        $done.TimedOut | Should -BeTrue
        $done.Read | Should -BeNullOrEmpty
        $done.Problem | Should -BeExactly 'pas de réponse du contrôleur de domaine après 1 secondes'
        $script:BackgroundReadList.Contains($read) | Should -BeFalse
        # Disposed of once it has ended (a sleep stops at once: by the same tick), the timer going on until then.
        ($script:BackgroundStopping.Contains($read) -or $read.Handle.IsCompleted) | Should -BeTrue
        $read.Handle.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
        Complete-BackgroundRead
        $script:BackgroundStopping.Count | Should -Be 0
        $done.Count | Should -Be 1
    }

    It 'Gives a read that ends in time its result, $TimedOut $false' {
        $done = @{}
        Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { param($context, $read, $problem, $timedOut) $done.Read = $read; $done.TimedOut = $timedOut }.GetNewClosure()
        Wait-Read
        $done.Read | Should -BeExactly 'lu'
        $done.TimedOut | Should -BeFalse
    }

    It 'Says an OnDone that fails in the toast, not only in the hidden console, and still runs the next' {
        $script:Shown.Clear()
        $done = @{}
        Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { throw 'Owner est une fenêtre fermée' }
        Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { param($context, $read) $done.Read = $read }.GetNewClosure()
        Wait-Read
        $done.Read | Should -BeExactly 'lu'
        $script:Shown | Should -HaveCount 1
        $script:Shown[0] | Should -BeExactly "Notice: Erreur ✖ Le résultat n'a pas pu être affiché : Owner est une fenêtre fermée Owner est une fenêtre fermée"
    }

    It 'Never throws from what says an OnDone failed, even without the toast' {
        function Show-ActionNotice { throw 'pas de fenêtre' }
        { Show-BackgroundError ([System.Management.Automation.ErrorRecord]::new([exception]::new('raté'), 'Test', 'NotSpecified', $null)) } | Should -Not -Throw
    }

    It "Reads another computer's LAPS while one reads, not the same one twice, the pointer on the window that asked" {
        # PC-A's slow read doesn't make Mot de passe LAPS… do nothing in PC-B's Propriétés.
        $first = [pscustomobject]@{ Cursor = $null }
        $second = [pscustomobject]@{ Cursor = $null }
        $done = [System.Collections.Generic.List[string]]::new()
        $pcA = @{ DistinguishedName = 'CN=ORD-01,OU=Postes,DC=demo,DC=local' }
        $pcB = @{ DistinguishedName = 'CN=ORD-02,OU=Postes,DC=demo,DC=local' }
        $reads = $script:BackgroundReadList.Count
        foreach ($ask in @(@{ Computer = $pcA; Owner = $first; Name = 'A' }, @{ Computer = $pcA; Owner = $first; Name = 'A again' }, @{ Computer = $pcB; Owner = $second; Name = 'B' })) {
            Start-WindowRead -Kind 'Laps' -Target (Get-WindowReadTarget @($ask.Computer)) -Owner $ask.Owner -Command 'Get-QuickRead' -Context $ask.Name -OnDone {
                param($context) $done.Add($context)
            }.GetNewClosure()
        }
        $script:BackgroundReadList.Count - $reads | Should -Be 2
        $first.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        $second.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        $script:win.Cursor | Should -BeNullOrEmpty
        Wait-Read
        @($done | Sort-Object) | Should -Be @('A', 'B')
        $first.Cursor | Should -BeNullOrEmpty
        $second.Cursor | Should -BeNullOrEmpty
        $script:WindowReadList.Count | Should -Be 0
    }

    It 'Knows a read of the same computers whatever their order, and the main window without an owner' {
        $pcA = @{ DistinguishedName = 'CN=ORD-01,OU=Postes,DC=demo,DC=local' }
        $pcB = @{ DistinguishedName = 'cn=ORD-02,OU=Postes,DC=demo,DC=local' }
        Get-WindowReadTarget @($pcB, $pcA) | Should -BeExactly (Get-WindowReadTarget @($pcA, $pcB))
        $reads = $script:BackgroundReadList.Count
        Start-WindowRead -Kind 'BitLocker' -Target (Get-WindowReadTarget @($pcA, $pcB)) -Command 'Get-QuickRead' -OnDone {}
        Start-WindowRead -Kind 'BitLocker' -Target (Get-WindowReadTarget @($pcB, $pcA)) -Command 'Get-QuickRead' -OnDone {}
        $script:BackgroundReadList.Count - $reads | Should -Be 1
        $script:win.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        Wait-Read
        $script:win.Cursor | Should -BeNullOrEmpty
    }

    Context 'Several reads that ended together' {
        BeforeAll {
            function Start-TestRead([string]$Name, [switch]$First, [int]$Takes = 0) {
                # A read that ends at once, whose OnDone says its name and takes that many milliseconds.
                Start-BackgroundRead -Command 'Get-QuickRead' -First:$First -Context @{ Name = $Name; Takes = $Takes } -OnDone {
                    param($context)
                    $script:Turns.Add($context.Name)
                    if ($context.Takes) { Start-Sleep -Milliseconds $context.Takes }
                }
            }
            function Wait-Ended { for ($i = 0; $i -lt 400 -and @($script:BackgroundReadList | Where-Object { -not $_.Handle.IsCompleted }).Count; $i++) { Start-Sleep -Milliseconds 20 } }
        }
        BeforeEach { $script:Turns = [System.Collections.Generic.List[string]]::new() }
        AfterEach { $script:BackgroundReadTimer.Stop() }

        It 'Handles the one the user waits for first, the others in the order they were started' {
            foreach ($name in 'A', 'B') { Start-TestRead $name }
            Start-TestRead 'shown' -First
            Start-TestRead 'C'
            Start-TestRead 'answer' -First
            Wait-Ended
            Complete-BackgroundRead
            @($script:Turns) | Should -Be 'shown', 'answer', 'A', 'B', 'C'
        }

        It 'Leaves to the next tick those past the time a tick may take, at least one each time, none lost, in order' {
            foreach ($name in 'A', 'B', 'C', 'D') { Start-TestRead $name -Takes 20 }
            Wait-Ended
            Complete-BackgroundRead -Most 10
            @($script:Turns) | Should -Be 'A'
            Complete-BackgroundRead -Most 10
            @($script:Turns) | Should -Be 'A', 'B'
            $script:BackgroundReadTimer.IsEnabled | Should -BeTrue -Because 'two are left'
            Complete-BackgroundRead -Most 60000
            @($script:Turns) | Should -Be 'A', 'B', 'C', 'D'
            $script:BackgroundReadList.Count | Should -Be 0
            $script:BackgroundReadTimer.IsEnabled | Should -BeFalse
            # Without a time, as before: all of them.
            foreach ($name in 'E', 'F') { Start-TestRead $name -Takes 20 }
            Wait-Ended
            Complete-BackgroundRead
            @($script:Turns | Select-Object -Last 2) | Should -Be 'E', 'F'
        }

        It 'Never keeps the others waiting for reads that go on ending first' {
            foreach ($name in 'A', 'B', 'C') { Start-TestRead $name }
            foreach ($i in 1..3) {
                foreach ($each in 1, 2) { Start-TestRead "first $i-$each" -First -Takes 5 }
                Wait-Ended
                Complete-BackgroundRead -Most 1
            }
            @($script:Turns | Where-Object { $_ -notlike 'first*' }) | Should -Be 'A', 'B', 'C' -Because 'one of them at each tick'
            Complete-BackgroundRead
            $script:Turns.Count | Should -Be 9
        }

        It 'Does once, after them, what several ask to be done together, even when one of them fails' {
            $again = { $script:Turns.Add('together'); if ($script:TurnFails) { throw 'raté' } }
            $script:TurnTogether = $again
            $script:TurnFails = $false
            Add-BackgroundTurnEnd 'test' $again | Should -BeFalse -Because 'no tick is under way: the caller does it'
            $ask = { param($context) $script:Turns.Add($context.Name); $script:TurnKept = Add-BackgroundTurnEnd 'test' $script:TurnTogether; if ($context['Fails']) { throw 'raté' } }
            foreach ($one in @{ Name = 'A' }, @{ Name = 'B' }, @{ Name = 'C'; Fails = $true }) { Start-BackgroundRead -Command 'Get-QuickRead' -Context $one -OnDone $ask }
            Start-TestRead 'D'
            Wait-Ended
            $script:Shown.Clear()
            Complete-BackgroundRead
            @($script:Turns) | Should -Be 'A', 'B', 'C', 'D', 'together'
            $script:TurnKept | Should -BeTrue
            $script:Shown.Count | Should -Be 1 -Because 'C''s failure is said'
            Complete-BackgroundRead
            $script:Turns.Count | Should -Be 5 -Because 'it''s done once'
            # What fails is said, and what the next tick asks for is still done.
            foreach ($fails in $true, $false) {
                $script:TurnFails = $fails
                Start-BackgroundRead -Command 'Get-QuickRead' -Context @{ Name = 'E' } -OnDone $ask
                Wait-Ended
                { Complete-BackgroundRead } | Should -Not -Throw
            }
            @($script:Turns | Select-Object -Last 4) | Should -Be 'E', 'together', 'E', 'together'
            $script:Shown.Count | Should -Be 2
            $script:BackgroundReadTimer.IsEnabled | Should -BeFalse
        }

        It 'Does it while a window another of them opened stays open' {
            # ShowDialog's loop, as a dispatcher frame.
            $script:TurnFrame = [System.Windows.Threading.DispatcherFrame]::new()
            $script:TurnSeen = $null
            Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { $null = Add-BackgroundTurnEnd 'test' { $script:Turns.Add('together'); $script:TurnFrame.Continue = $false } }
            Start-BackgroundRead -Command 'Get-QuickRead' -OnDone {
                $limit = [System.Windows.Threading.DispatcherTimer]@{ Interval = [timespan]::FromSeconds(5) }
                $limit.Add_Tick({ $script:TurnFrame.Continue = $false })
                $limit.Start()
                [System.Windows.Threading.Dispatcher]::PushFrame($script:TurnFrame)
                $limit.Stop()
                $script:TurnSeen = $script:Turns.Count
            }
            Wait-Ended
            Complete-BackgroundRead
            $script:TurnSeen | Should -Be 1 -Because 'it didn''t wait for the window to close'
            $script:Turns.Count | Should -Be 1
            $script:BackgroundTurns | Should -Be 0
        }

        It 'Lets the window answer between two of the timer''s ticks' {
            $script:TurnFrame = [System.Windows.Threading.DispatcherFrame]::new()
            # Something asked of the window while A is handled is answered before B is.
            Start-BackgroundRead -Command 'Get-QuickRead' -OnDone {
                $script:Turns.Add('A')
                Start-Sleep -Milliseconds ($script:BackgroundTurnLimit + 20)
                $null = [System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Input, [action]{ $script:Turns.Add('click') })
            }
            Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { $script:Turns.Add('B'); $script:TurnFrame.Continue = $false }
            Wait-Ended
            $limit = [System.Windows.Threading.DispatcherTimer]@{ Interval = [timespan]::FromSeconds(10) }
            $limit.Add_Tick({ $script:TurnFrame.Continue = $false })
            $limit.Start()
            [System.Windows.Threading.Dispatcher]::PushFrame($script:TurnFrame)
            $limit.Stop()
            @($script:Turns) | Should -Be 'A', 'click', 'B'
        }
    }

    It 'Never starts a read waiting for the runspaces that an OnDone stopped earlier in the same tick' {
        # Both wait for runspaces still to open; the first, stopped, stops the second from its OnDone, in the tick
        # that finds them open.
        $opened = $script:searchPool
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2)
        try {
            $script:StopTest = @{ First = @{ Id = 1 }; Second = @{ Id = 2 }; Done = @{} }
            Start-BackgroundRead -Command 'Get-QuickRead' -Context $script:StopTest.First -OnDone {
                param($context, $read, $problem)
                Stop-BackgroundRead $script:StopTest.Second
            }
            Start-BackgroundRead -Command 'Get-QuickRead' -Context $script:StopTest.Second -OnDone {
                param($context, $read, $problem)
                $script:StopTest.Done.Read = $read; $script:StopTest.Done.Problem = $problem
            }
            $second = $script:BackgroundReadList[$script:BackgroundReadList.Count - 1]
            Stop-BackgroundRead $script:StopTest.First
            $script:searchPool.Open()
            Complete-BackgroundRead
            $second.Stopped | Should -BeTrue
            $second.Handle | Should -BeNullOrEmpty
            Complete-BackgroundRead
            $script:BackgroundReadList.Contains($second) | Should -BeFalse
            $script:StopTest.Done.Read | Should -BeNullOrEmpty
            $script:StopTest.Done.Problem | Should -BeExactly ([System.Management.Automation.PipelineStoppedException]::new().Message)
            $script:StopTest.Second.ReadStopped | Should -BeTrue
        }
        finally {
            # A read the test left, when it failed: not for the next test's ticks to collect.
            foreach ($read in @($script:BackgroundReadList | Where-Object { [object]::ReferenceEquals($_.Context, $script:StopTest.First) -or [object]::ReferenceEquals($_.Context, $script:StopTest.Second) })) {
                $null = $script:BackgroundReadList.Remove($read)
                $read.Shell.Dispose()
            }
            $script:BackgroundReadTimer.Stop()
            $script:searchPool.Dispose()
            $script:searchPool = $opened
        }
    }

    It 'Runs SCCM''s reads on runspaces of their own: two that wait don''t keep a search waiting' {
        # The search runspaces are two, as with a single domain.
        $script:PoolTest = @{ Slow = @{ Id = 'slow' }; Done = @{} }
        try {
            foreach ($i in 1, 2) { Start-BackgroundRead -Command 'Wait-SlowRead' -Timeout 0 -Sccm -Context $script:PoolTest.Slow -OnDone {} }
            # Both running, as the timer starts them once SCCM's runspaces have opened.
            $slow = @($script:BackgroundReadList | Where-Object { [object]::ReferenceEquals($_.Context, $script:PoolTest.Slow) })
            for ($i = 0; $i -lt 200 -and @($slow | Where-Object { -not $_.Clock.Started }).Count; $i++) { Complete-BackgroundRead; Start-Sleep -Milliseconds 50 }
            @($slow | Where-Object { $_.Clock.Started }).Count | Should -Be 2
            Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { param($context, $read) $script:PoolTest.Done.Read = $read }
            $quick = $script:BackgroundReadList[$script:BackgroundReadList.Count - 1]
            [object]::ReferenceEquals($quick.Pool, $script:searchPool) | Should -BeTrue
            @($script:BackgroundReadList | Where-Object { [object]::ReferenceEquals($_.Pool, $script:SccmReadPool) }).Count | Should -Be 2
            $quick.Handle.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
            Complete-BackgroundRead
            $script:PoolTest.Done.Read | Should -BeExactly 'lu'
        }
        finally {
            Stop-BackgroundRead $script:PoolTest.Slow
            foreach ($read in @($script:BackgroundReadList | Where-Object { $_.Handle })) { $null = $read.Handle.AsyncWaitHandle.WaitOne(10000) }
            Complete-BackgroundRead
            $script:BackgroundReadTimer.Stop()
            if ($script:SccmReadPool) { $script:SccmReadPool.Dispose(); $script:SccmReadPool = $null }
        }
    }

    It 'Ends a read started from a window its OnDone opened, while that window is open' {
        # ShowDialog's loop, as a dispatcher frame; the window's thread ticks the timer.
        $state = @{ Frame = [System.Windows.Threading.DispatcherFrame]::new(); Inner = [System.Windows.Threading.DispatcherFrame]::new(); Read = $null; InTime = $null }
        $later = {
            # Gives up on a frame after 5 seconds: « not in time ».
            param($frame)
            $timer = [System.Windows.Threading.DispatcherTimer]::new()
            $timer.Interval = [timespan]::FromSeconds(5)
            $timer.Tag = $frame
            $timer.Add_Tick({ param($timer) $timer.Stop(); $timer.Tag.Continue = $false })
            $timer.Start()
            $timer
        }
        $script:NestedRead = $state
        $script:NestedLimit = $later
        Start-BackgroundRead -Command 'Get-QuickRead' -OnDone {
            $limit = & $script:NestedLimit $script:NestedRead.Inner
            Start-BackgroundRead -Command 'Get-QuickRead' -OnDone {
                param($context, $read)
                $script:NestedRead.Read = $read
                $script:NestedRead.Inner.Continue = $false
            }
            [System.Windows.Threading.Dispatcher]::PushFrame($script:NestedRead.Inner)
            $limit.Stop()
            $script:NestedRead.InTime = $null -ne $script:NestedRead.Read
            $script:NestedRead.Frame.Continue = $false
        }
        $limit = & $later $state.Frame
        $limit.Interval = [timespan]::FromSeconds(10)
        [System.Windows.Threading.Dispatcher]::PushFrame($state.Frame)
        $limit.Stop()
        $script:BackgroundReadTimer.Stop()
        $state.InTime | Should -BeTrue
        $state.Read | Should -BeExactly 'lu'
    }

    It 'Tells the OnDone of a read asked to stop that can''t be, at its limit, once' {
        # As a cmdlet that calls a server and only looks up when it answers.
        function Wait-DeafRead { [System.Threading.Thread]::Sleep(4000) }
        $done = @{ Count = 0 }
        $context = @{ Id = 'deaf' }
        Start-BackgroundRead -Command 'Wait-DeafRead' -Timeout 1 -Context $context -OnDone { param($context, $read, $problem, $timedOut) $done.Count++; $done.TimedOut = $timedOut }.GetNewClosure()
        $read = Get-LastRead
        Wait-ReadStarted
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Stop-BackgroundRead $context
        $watch.ElapsedMilliseconds | Should -BeLessThan 500 -Because 'nothing waits for it'
        Complete-BackgroundRead
        $done.Count | Should -Be 0 -Because 'it goes on until its limit'
        Wait-ReadTimedOut $read
        Complete-BackgroundRead
        $done.Count | Should -Be 1
        $done.TimedOut | Should -BeTrue
        Clear-Stopped
        $done.Count | Should -Be 1
        $script:BackgroundStopping.Count | Should -Be 0
    }

    It 'Says in the context of a read that it was stopped: not of one that failed, came in or ran out of time' {
        function Stop-ByItself { throw 'raté' }
        $script:StopSaid = @{}
        $say = { param($context, $read, $problem, $timedOut) $script:StopSaid[$context.Name] = @{ Stopped = [bool]$context['ReadStopped']; Problem = $problem; TimedOut = $timedOut } }
        $slow, $late, $failed, $ended = foreach ($name in 'slow', 'late', 'failed', 'ended') { @{ Name = $name } }
        Start-BackgroundRead -Command 'Wait-SlowRead' -Context $slow -OnDone $say
        Wait-ReadStarted
        Start-BackgroundRead -Command 'Wait-SlowRead' -Timeout 1 -Context $late -OnDone $say
        Wait-ReadTimedOut (Get-LastRead)
        Complete-BackgroundRead
        Clear-Stopped
        # These two have ended by the time they're asked to stop: nothing to stop.
        Start-BackgroundRead -Command 'Stop-ByItself' -Context $failed -OnDone $say
        Start-BackgroundRead -Command 'Get-QuickRead' -Context $ended -OnDone $say
        for ($i = 0; $i -lt 200 -and @($script:BackgroundReadList | Where-Object { $_.Context.Name -ne 'slow' -and -not $_.Handle.IsCompleted }).Count; $i++) { Start-Sleep -Milliseconds 20 }
        foreach ($context in $slow, $failed, $ended) { Stop-BackgroundRead $context }
        Wait-Read
        $script:StopSaid.Count | Should -Be 4
        @($script:StopSaid.Keys | Where-Object { $script:StopSaid[$_].Stopped }) | Should -Be 'slow'
        $script:StopSaid.slow.Problem | Should -Not -BeNullOrEmpty
        $script:StopSaid.failed.Problem | Should -BeExactly 'raté'
        $script:StopSaid.late.TimedOut | Should -BeTrue
        $script:StopSaid.ended.Problem | Should -BeNullOrEmpty
    }

    It 'Sends a function as it is now: its text is kept while it''s the same one, and made again once it''s another' {
        function Get-QuickRead { 'lu' }
        $text = Get-BackgroundText 'Get-QuickRead'
        $text | Should -BeExactly "function Get-QuickRead {$([Environment]::NewLine)$((Get-Item function:Get-QuickRead).Definition)$([Environment]::NewLine)}"
        [object]::ReferenceEquals((Get-BackgroundText 'Get-QuickRead'), $text) | Should -BeTrue -Because 'the same function isn''t gone over again'
        $done = [System.Collections.Generic.List[string]]::new()
        Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { param($context, $read) $done.Add($read) }.GetNewClosure()
        Wait-Read
        function Get-QuickRead { 'relu' }
        Start-BackgroundRead -Command 'Get-QuickRead' -OnDone { param($context, $read) $done.Add($read) }.GetNewClosure()
        Wait-Read
        @($done) | Should -Be 'lu', 'relu'
    }

    It 'Doesn''t start a read of a function that doesn''t exist' {
        $reads = $script:BackgroundReadList.Count
        { Start-BackgroundRead -Command 'Get-NoSuchRead' -OnDone {} } | Should -Throw
        $script:BackgroundReadList.Count | Should -Be $reads
    }

    It 'Counts from when the read starts on its runspace, and never with a limit of 0' {
        $handle = [pscustomobject]@{ IsCompleted = $false }
        $now = [datetime]::UtcNow
        Test-ReadTimedOut @{ Timeout = 120; Handle = $handle; Clock = @{ Started = $now.AddSeconds(-121) } } $now | Should -BeTrue
        Test-ReadTimedOut @{ Timeout = 120; Handle = $handle; Clock = @{ Started = $now.AddSeconds(-119) } } $now | Should -BeFalse
        # Waiting for a free runspace, or not started yet: not counted.
        Test-ReadTimedOut @{ Timeout = 120; Handle = $handle; Clock = @{ Started = $null } } $now | Should -BeFalse
        Test-ReadTimedOut @{ Timeout = 120; Handle = $null; Clock = @{ Started = $now.AddHours(-1) } } $now | Should -BeFalse
        Test-ReadTimedOut @{ Timeout = 0; Handle = $handle; Clock = @{ Started = $now.AddHours(-1) } } $now | Should -BeFalse
        Test-ReadTimedOut @{ Timeout = 120; Handle = [pscustomobject]@{ IsCompleted = $true }; Clock = @{ Started = $now.AddHours(-1) } } $now | Should -BeFalse
    }
}

Describe 'The search runspaces: enough for searches, reads and changes, whatever the number of domains (P1)' {
    BeforeAll {
        # The main script's sizing, from its source: it runs only with the window.
        $ast = Get-RepereScriptAst $script:RepereMainScript
        $script:PoolCount = $ast.Find({
            param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Left.VariablePath.UserPath -eq 'searchThreadCount'
        }, $true)
        $script:PoolCall = $ast.Find({
            param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($node.Member)" -eq 'CreateRunspacePool'
        }, $true)
    }

    It 'Opens <Opened> and allows up to <Most> for <Domains> domain(s)' -ForEach @(
        # A forest of one domain no longer runs a search, a Propriétés read and a change one after the other.
        @{ Domains = 1; Opened = 2; Most = 8 }
        @{ Domains = 3; Opened = 3; Most = 8 }
        @{ Domains = 6; Opened = 4; Most = 8 }
    ) {
        $domainList = @(1..$Domains | ForEach-Object { "d$_.local" })
        $searchThreadCount = & ([scriptblock]::Create($script:PoolCount.Right.Extent.Text))
        $searchThreadCount | Should -Be $Opened
        $script:PoolCall.Arguments[0].Extent.Text | Should -BeExactly '$searchThreadCount'
        & ([scriptblock]::Create($script:PoolCall.Arguments[1].Extent.Text)) | Should -Be $Most
    }
}

Describe "A domain's search: stopped while AD hasn't answered in time" {
    BeforeAll {
        $script:search = @{ Current = $null; Stopping = [System.Collections.Generic.List[object]]::new(); Dialogs = 0 }
        function New-TestJob($Started, [bool]$Answered, [bool]$Completed = $false) {
            @{ Domain = 'demo.local'; Handle = [pscustomobject]@{ IsCompleted = $Completed }; Cancelled = $false; TimedOut = $false
               Clock = @{ Started = $Started; Answered = $Answered } }
        }
    }

    It 'Times out a search that started <Seconds> s ago, AD answered: <Answered> -> <Expected>' -ForEach @(
        @{ Seconds = 21; Answered = $false; Expected = $true }
        @{ Seconds = 19; Answered = $false; Expected = $false }
        # Tout afficher on a big domain: AD answers at once, then takes its time.
        @{ Seconds = 600; Answered = $true; Expected = $false }
    ) {
        $now = [datetime]::UtcNow
        Test-SearchTimedOut (New-TestJob $now.AddSeconds(-$Seconds) $Answered) $now 20 | Should -Be $Expected
    }

    It 'Leaves a search waiting for a runspace, one ended, cancelled or already stopped' {
        $now = [datetime]::UtcNow
        Test-SearchTimedOut (New-TestJob $null $false) $now 60 | Should -BeFalse
        Test-SearchTimedOut (New-TestJob $now.AddHours(-1) $false $true) $now 60 | Should -BeFalse
        $cancelled = New-TestJob $now.AddHours(-1) $false
        $cancelled.Cancelled = $true
        Test-SearchTimedOut $cancelled $now 60 | Should -BeFalse
        $stopped = New-TestJob $now.AddHours(-1) $false
        $stopped.TimedOut = $true
        Test-SearchTimedOut $stopped $now 60 | Should -BeFalse
        # A job made without a clock (an older caller) has no limit.
        Test-SearchTimedOut @{ Handle = [pscustomobject]@{ IsCompleted = $false } } $now 60 | Should -BeFalse
    }

    It "Marks the clock from the users' search script: started, then answered by AD" {
        $clock = New-SearchClock
        $answer = & ([scriptblock]::Create($script:UserSearchScript)) -Domain 'demo.local' -LdapFilter '(anr=Marc Durand)' -LockedOnly $false -RowBuilder '' -Today (Get-Date).Date -Limit 10 -Clock $clock
        $answer.Error | Should -BeNullOrEmpty
        $clock.Started | Should -Not -BeNullOrEmpty
        $clock.Answered | Should -BeTrue
    }

    It 'Counts a query that found nothing as an answer, and a DC that is down as none' {
        $clock = New-SearchClock
        $null = & ([scriptblock]::Create($script:GroupSearchScript)) -Domain 'demo.local' -LdapFilter '(&(objectCategory=group)(name=zzz-aucun*))' -RowBuilder '' -Limit 10 -Clock $clock
        $clock.Answered | Should -BeTrue
        $env:REPERE_FAKEAD_UNREACHABLE = 'demo.local'
        try {
            $clock = New-SearchClock
            $answer = & ([scriptblock]::Create($script:GroupSearchScript)) -Domain 'demo.local' -LdapFilter '(objectCategory=group)' -RowBuilder '' -Limit 10 -Clock $clock
            $answer.Error | Should -BeLike 'Unable to contact the server*'
            $clock.Answered | Should -BeFalse
        }
        finally { $env:REPERE_FAKEAD_UNREACHABLE = $null }
    }

    It 'Stops a silent domain as Annuler does, not waiting for it, and leaves the others' {
        $pool = [runspacefactory]::CreateRunspacePool(1, 2)
        $pool.Open()
        try {
            $jobs = foreach ($seconds in 30, 0) {
                $shell = [powershell]::Create()
                $shell.RunspacePool = $pool
                $clock = New-SearchClock
                $null = $shell.AddScript('param($Clock, $Seconds) $Clock.Started = [datetime]::UtcNow.AddMinutes(-5); if (-not $Seconds) { $Clock.Answered = $true }; Start-Sleep -Seconds 3').AddParameters(@{ Clock = $clock; Seconds = $seconds })
                @{ Domain = "d$seconds"; Shell = $shell; Handle = $shell.BeginInvoke(); Cancelled = $false; TimedOut = $false; Clock = $clock }
            }
            for ($i = 0; $i -lt 100 -and @($jobs | Where-Object { -not $_.Clock.Started }).Count; $i++) { Start-Sleep -Milliseconds 20 }
            Stop-SilentSearch $jobs
            $jobs[0].TimedOut | Should -BeTrue
            $jobs[1].TimedOut | Should -BeFalse
            $script:search.Stopping.Contains($jobs[0]) | Should -BeTrue
            $script:search.Stopping.Contains($jobs[1]) | Should -BeFalse
            $jobs[0].Handle.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
        }
        finally {
            foreach ($job in $jobs) { $null = $job.Handle.AsyncWaitHandle.WaitOne(10000); $job.Shell.Dispose() }
            $script:search.Stopping.Clear()
            $pool.Dispose()
        }
    }

    It 'Says the domains that did not answer in time apart from those that failed, in the count and its tooltip' {
        $root = [System.Windows.Markup.XamlReader]::Parse(@'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Button x:Name="user_show_all"/><Button x:Name="user_export"/><TextBlock x:Name="user_count"/><Border x:Name="user_empty"/>
</StackPanel>
'@)
        $rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new([object[]]@([pscustomobject]@{ Name = 'Bertrand' }))
        $page = @{ Root = $root; Prefix = 'user'; Rows = $rows; View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($rows); Truncated = $null
                   Errors = [ordered]@{ 'demo.local' = 'Access is denied'; 'nord.demo.local' = (Get-SearchTimeoutText) }; TimedOut = @('nord.demo.local') }
        Update-PageCount $page
        $count = $root.FindName('user_count')
        $count.Text | Should -BeExactly '1 utilisateur (erreur : demo.local) (sans réponse : nord.demo.local)'
        $count.ToolTip | Should -BeLike '*nord.demo.local : pas de réponse après 20 secondes (contrôleur de domaine injoignable ?)*'
    }
}

Describe "A user's changes in the background, on the DC its Propriétés reads from" {
    BeforeAll {
        Start-TestPool
        $script:Marc = New-UserRow 'demo.local' '(anr=Marc Durand)'
        $script:Nadia = New-UserRow 'nord.demo.local' '(anr=Nadia Moreau)'
    }

    AfterAll {
        Clear-Stopped
        $script:searchPool.Dispose()
        $script:searchPool = $null
    }

    BeforeEach {
        $script:Shown.Clear()
        $script:DomainCache.Clear()
        $script:ReadTimeout = 30; $script:WriteTimeoutFirst = 45
        foreach ($row in $script:Marc, $script:Nadia) { $row.IsLocked = $true; $row.State = 'Verrouillé' }
    }

    AfterEach {
        $env:REPERE_FAKEAD_SLOW = $null
        $env:REPERE_FAKEAD_UNREACHABLE = $null
        $script:ReadTimeout = 30; $script:WriteTimeoutFirst = 45
        $script:WriteTimeoutEach = 5
        Clear-Stopped
    }

    It 'Returns at once while a slow DC answers, ignores the same click meanwhile, then updates the row and reports' {
        # The DC takes 3 s: a call that waited for it would take as long; 2 s leaves a slow runner room for the rest.
        $env:REPERE_FAKEAD_SLOW = 'demo.local=3000'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Start-UserAccountWrite 'Unlock' @($script:Marc)
        $watch.ElapsedMilliseconds | Should -BeLessThan 2000
        $script:win.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        $script:Shown | Should -HaveCount 1
        $script:Shown[0] | Should -BeLike 'Notice: Déverrouiller mdurand : en cours…*'
        $reads = $script:BackgroundReadList.Count
        Start-UserAccountWrite 'Unlock' @($script:Marc)
        $script:BackgroundReadList.Count | Should -Be $reads
        $script:Shown[-1] | Should -BeExactly "Report: Déverrouiller | ✖ mdurand : une modification est déjà en cours, celle-ci n'est pas faite"
        $script:Marc.IsLocked | Should -BeTrue
        Wait-Read
        $script:Marc.IsLocked | Should -BeFalse
        $script:Marc.State | Should -BeExactly 'Actif'
        $script:Shown[-1] | Should -BeExactly 'Report: Déverrouiller | ✔ mdurand'
        $script:win.Cursor | Should -BeNullOrEmpty
        Test-ADWriteBusy (Get-UserWriteKey 'Unlock' $script:Marc) | Should -BeFalse
        # The PDC it looked up on its runspace is the window's now, for the next changes and Propriétés.
        $script:DomainCache['demo.local'].Pdc | Should -BeExactly 'dc1.demo.local'
    }

    It "Falls back to another DC when the PDC doesn't answer, and keeps that for the window" {
        $env:REPERE_FAKEAD_UNREACHABLE = 'dc1.demo.local'
        Start-UserAccountWrite 'Disable' @($script:Marc)
        Wait-Read
        $script:Shown[-1] | Should -BeExactly 'Report: Désactiver | ✔ mdurand'
        $script:Marc.IsEnabled | Should -BeFalse
        $script:DomainCache['demo.local'].Fallback | Should -BeExactly 'dc2.demo.local'
        Get-UserServer 'demo.local' | Should -BeExactly 'dc2.demo.local'
        $null = Enable-ADAccount -Server demo.local -Identity $script:Marc.DistinguishedName
        $script:Marc.IsEnabled = $true
    }

    It 'Says a change its DC did not confirm in time may have been made, and what was done before it' {
        # Nadia's domain answers; Marc's DC takes longer than the limit (2 s, for both accounts here).
        $script:WriteTimeoutFirst = 2
        $script:WriteTimeoutEach = 0
        $env:REPERE_FAKEAD_SLOW = 'demo.local=20000'
        Start-UserAccountWrite 'Unlock' @($script:Nadia, $script:Marc)
        Wait-ReadStarted
        # Past the limit, Nadia's unlock done (step 0).
        $read = Get-LastRead
        Wait-ReadTimedOut $read { $read.Context.Progress.ContainsKey(0) }.GetNewClosure()
        Complete-BackgroundRead
        $report = $script:Shown[-1]
        $report | Should -BeLike 'Report: Déverrouiller | ✔ nmoreau | ⚠ mdurand : pas de réponse du contrôleur de domaine après 2 secondes*'
        $report | Should -BeLike '*la modification a peut-être été faite, vérifiez'
        $script:Nadia.IsLocked | Should -BeFalse
        # Not said to be unlocked: it may not be.
        $script:Marc.IsLocked | Should -BeTrue
        Test-ADWriteBusy (Get-UserWriteKey 'Unlock' $script:Marc) | Should -BeFalse
        $script:win.Cursor | Should -BeNullOrEmpty
    }

    It 'Shows the new password once it is set, the row following, and refuses a second reset meanwhile' {
        $env:REPERE_FAKEAD_SLOW = 'demo.local=500'
        Set-UserPassword $script:Marc 'Tigre-Bleu-42' $true $true $null $null
        Set-UserPassword $script:Marc 'Autre-Mot-7' $true $false $null $null
        $script:Shown[-1] | Should -BeExactly 'Dialog: Nouveau mot de passe | ✖ mdurand : mot de passe non réinitialisé (une réinitialisation est déjà en cours)'
        Wait-Read
        $script:Shown[-1] | Should -BeExactly 'Password: Tigre-Bleu-42 | Unsure=False | '
        $script:Marc.Password | Should -BeExactly 'À changer à la connexion'
        $script:Marc.IsLocked | Should -BeFalse
    }

    It 'Shows the password all the same, saying it may be set, when the DC did not say in time' {
        $script:WriteTimeoutFirst = 1
        $env:REPERE_FAKEAD_SLOW = 'demo.local=20000'
        $script:Marc.Password = 'Expire dans 40 jours'
        Set-UserPassword $script:Marc 'Tigre-Bleu-42' $true $false $null $null
        Wait-ReadStarted
        Wait-ReadTimedOut (Get-LastRead)
        Complete-BackgroundRead
        $script:Shown[-1] | Should -BeExactly 'Password: Tigre-Bleu-42 | Unsure=True | '
        $script:Marc.Password | Should -BeExactly 'Expire dans 40 jours'
    }

    It "Looks the PDC up on a read's runspace the first time, keeps it, and gives the read its own result" {
        function Get-TestServer([string]$Server) { "lu sur $Server" }
        $done = @{}
        # The DC takes 3 s: a call that waited for it would take as long; 2 s leaves a slow runner room for the rest.
        $env:REPERE_FAKEAD_SLOW = 'demo.local=3000'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Start-UserServerRead -Command 'Get-TestServer' -Arguments @($null) -Domain 'demo.local' -At 0 -Context @{ State = 'fenêtre' } -OnDone {
            param($context, $read) $done.Read = $read; $done.Context = $context
        }.GetNewClosure()
        $watch.ElapsedMilliseconds | Should -BeLessThan 2000
        # Found by its State, as Stop-BackgroundRead looks for it.
        $script:BackgroundReadList[$script:BackgroundReadList.Count - 1].Context.State | Should -BeExactly 'fenêtre'
        Wait-Read
        $done.Read | Should -BeExactly 'lu sur dc1.demo.local'
        $done.Context.State | Should -BeExactly 'fenêtre'
        $script:DomainCache['demo.local'].Pdc | Should -BeExactly 'dc1.demo.local'
        Get-KnownUserServer 'demo.local' | Should -BeExactly 'dc1.demo.local'
    }

    It "Makes a computer's Propriétés change in the background, once, then reads the window again" {
        function Update-ComputerDetail { $script:Shown.Add('Relu') }
        $computer = Get-ADComputer -Server demo.local -Filter "Name -eq 'ORD-02'"
        $state = @{ Row = [pscustomobject]@{ Name = 'ORD-02'; Domain = 'demo.local'; DistinguishedName = [string]$computer.DistinguishedName }; Window = [pscustomobject]@{ Cursor = $null }; NoticeAfterRead = $null }
        $env:REPERE_FAKEAD_SLOW = 'demo.local=500'
        Invoke-ComputerDetailChange $state 'Emplacement physique' 'Set-ADComputer' @{ Identity = [string]$computer.DistinguishedName; Location = 'Salle 2' } 'Emplacement physique enregistré.'
        $reads = $script:BackgroundReadList.Count
        Invoke-ComputerDetailChange $state 'Emplacement physique' 'Set-ADComputer' @{ Identity = [string]$computer.DistinguishedName; Location = 'Salle 3' } 'Emplacement physique enregistré.'
        $script:BackgroundReadList.Count | Should -Be $reads
        $state.Window.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        Wait-Read
        $state.NoticeAfterRead | Should -BeExactly 'Emplacement physique enregistré.'
        $script:Shown[-1] | Should -BeExactly 'Relu'
        $state.Window.Cursor | Should -BeNullOrEmpty
        (Get-ADComputer -Server demo.local -Identity $computer.DistinguishedName -Properties Location).Location | Should -BeExactly 'Salle 2'
    }

    It "Adds members to a group in the background, saying which may have been added when its DC stops answering" {
        $group = Get-ADGroup -Server demo.local -Filter "Name -eq 'GG-VPN'"
        $row = [pscustomobject]@{ Name = 'GG-VPN'; Domain = 'demo.local'; DistinguishedName = [string]$group.DistinguishedName }
        $done = @{}
        $script:WriteTimeoutFirst = 1
        $env:REPERE_FAKEAD_SLOW = 'demo.local=20000'
        Start-GroupMemberWrite $true $row @([pscustomobject]@{ Name = 'Marc Durand'; DistinguishedName = $script:Marc.DistinguishedName; Details = '' }) $null 'page' {
            param($context, $result) $done.Context = $context; $done.Result = $result
        }.GetNewClosure()
        Wait-ReadStarted
        Wait-ReadTimedOut (Get-LastRead)
        Complete-BackgroundRead
        $done.Context | Should -BeExactly 'page'
        @($done.Result.Added).Count | Should -Be 0
        @($done.Result.Failed) | Should -HaveCount 1
        $done.Result.Failed[0] | Should -BeLike '⚠ Marc Durand : pas de réponse du contrôleur de domaine après 1 secondes*vérifiez'
    }
}

Describe 'The pickers stop a search that a newer one or their closing makes useless' {
    BeforeAll { Start-TestPool }

    AfterAll {
        Clear-Stopped
        $script:searchPool.Dispose()
        $script:searchPool = $null
    }

    AfterEach {
        $env:REPERE_FAKEAD_SLOW = $null
        Clear-Stopped
    }

    It '<Find>' -ForEach @(
        @{ Find = 'Find-UserManagerChoice'; Prefix = 'manager'; Tag = @{ Domains = @('demo.local'); Self = '' } }
        @{ Find = 'Find-UserGroupChoice'; Prefix = 'group'; Tag = @{ Domain = 'demo.local'; Already = @() } }
        @{ Find = 'Find-GroupMemberChoice'; Prefix = 'member'; Tag = @{ Domain = 'demo.local'; Already = @(); Group = '' } }
        @{ Find = 'Find-CompareUserChoice'; Prefix = 'compare_user'; Tag = @{ Except = '' } }
    ) {
        $content = [System.Windows.Markup.XamlReader]::Parse(@"
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <TextBox x:Name="${Prefix}_query"/><ListBox x:Name="${Prefix}_results" SelectionMode="Multiple"/><TextBlock x:Name="${Prefix}_hint"/><TextBlock x:Name="${Prefix}_note"/><CheckBox x:Name="group_other_domains"/>
</StackPanel>
"@)
        $content.Tag = $Tag + @{ Timer = [System.Windows.Threading.DispatcherTimer]::new() }
        Register-PickerClose $content
        $env:REPERE_FAKEAD_SLOW = 'demo.local=5000;nord.demo.local=5000'
        $content.FindName("${Prefix}_query").Text = 'ber'
        # The same text twice (Entrée, then the pause): the first is stopped, and doesn't say it failed.
        & $Find $content
        $first = Get-LastRead
        Wait-ReadStarted
        & $Find $content
        $second = Get-LastRead
        $first.Handle.AsyncWaitHandle.WaitOne(4000) | Should -BeTrue -Because 'it is stopped, not waited for'
        Complete-BackgroundRead
        $content.FindName("${Prefix}_hint").Text | Should -BeExactly 'Recherche…'
        $script:BackgroundReadList.Contains($second) | Should -BeTrue

        Wait-ReadStarted
        $content.Tag.Timer.Start()
        $content.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.FrameworkElement]::UnloadedEvent, $content))
        $content.Tag.Timer.IsEnabled | Should -BeFalse
        $second.Handle.AsyncWaitHandle.WaitOne(4000) | Should -BeTrue
    }
}

Describe 'Whether a group is privileged, read in the background before the confirmation' {
    BeforeAll {
        Start-TestPool
        # What the confirmation is asked to show, and what's written once it's confirmed.
        function Show-Dialog {
            param([string]$Title, [string]$Heading, [string[]]$Names, [string]$Icon, [string]$Tone, $Owner, [string]$Message, [string]$OkText,
                  [switch]$CancelIsDefault, [hashtable]$State, [scriptblock]$OnOk)
            $script:Asked.Add(@{ Heading = $Heading; Message = $Message; Owner = $Owner })
        }
        function Start-GroupMemberWrite([bool]$Add, $Row, $Members, $Window, $Context, $OnDone) { $script:Written.Add("$($Row.Name): $($Members.Name -join ',')") }
        function Test-OwnAccount { $script:Own }

        function Start-TestAdd([string]$GroupDN, $Owner) {
            # What OK does in Ajouter des membres, with one account ticked.
            $dialog = @{ Row = [pscustomobject]@{ Name = 'Le groupe'; Domain = 'demo.local'; DistinguishedName = $GroupDN }; Owner = $Owner; Context = $null; OnDone = {}
                         Members = @([pscustomobject]@{ Name = 'Marc Durand'; DistinguishedName = 'CN=Marc Durand,OU=Utilisateurs,DC=demo,DC=local' }) }
            $dialog.Content = [pscustomobject]@{ Items = $dialog.Members }
            $dialog.Content | Add-Member -MemberType ScriptMethod -Name FindName -Value { [pscustomobject]@{ SelectedItems = $this.Items } }
            & $script:PickerOk $dialog
        }
        # The -OnOk of Show-GroupMemberPicker, without its window.
        $picker = (Get-RepereScriptAst (Join-Path $script:RepereSource 'GroupDetails.ps1')).Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Show-GroupMemberPicker' }, $true)
        $show = $picker.Find({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Show-Dialog' }, $true)
        $script:PickerOk = $show.CommandElements[-1].ScriptBlock.GetScriptBlock()
        $script:Admins = 'CN=Admins du domaine,CN=Users,DC=demo,DC=local'
        $script:Sales = 'CN=GG-Ventes,OU=Groupes,DC=demo,DC=local'
    }

    AfterAll {
        Clear-Stopped
        $script:searchPool.Dispose()
        $script:searchPool = $null
    }

    BeforeEach {
        $script:Asked = [System.Collections.Generic.List[object]]::new()
        $script:Written = [System.Collections.Generic.List[string]]::new()
        $script:Own = $true
    }

    AfterEach {
        $env:REPERE_FAKEAD_SLOW = $null
        $env:REPERE_FAKEAD_UNREACHABLE = $null
        $script:ReadTimeout = 30
        Clear-Stopped
    }

    It 'Ajouter des membres leaves the window free, reads once for a double click, then asks for a privileged group and not for another' {
        $env:REPERE_FAKEAD_SLOW = 'demo.local=1500'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Start-TestAdd $script:Admins
        Start-TestAdd $script:Admins
        $watch.ElapsedMilliseconds | Should -BeLessThan 1400
        $script:BackgroundReadList.Count | Should -Be 1
        Wait-Read
        $script:Asked | Should -HaveCount 1
        $script:Asked[0].Message | Should -BeLike "Le groupe est un groupe privilégié de l'AD*"
        $script:Written | Should -BeNullOrEmpty

        $env:REPERE_FAKEAD_SLOW = $null
        Start-TestAdd $script:Sales
        Wait-Read
        $script:Asked | Should -HaveCount 1
        $script:Written | Should -Be @('Le groupe: Marc Durand')
    }

    It "Ajouter des membres still asks when the group can't be read, or not in time" {
        $env:REPERE_FAKEAD_UNREACHABLE = 'demo.local'
        Start-TestAdd $script:Sales
        Wait-Read
        $script:Asked[0].Message | Should -BeLike "Repère n'a pas pu vérifier si Le groupe est un groupe privilégié de l'AD (*"

        $env:REPERE_FAKEAD_UNREACHABLE = $null
        $env:REPERE_FAKEAD_SLOW = 'demo.local=20000'
        $script:ReadTimeout = 1
        Start-TestAdd $script:Sales
        Wait-ReadStarted
        Wait-ReadTimedOut (Get-LastRead)
        Complete-BackgroundRead
        $script:Asked[1].Message | Should -BeLike '*(pas de réponse du contrôleur de domaine après 1 secondes).'
        $script:Written | Should -BeNullOrEmpty
    }

    It 'Ajouter des membres asks over the main window when the one it was opened from has closed meanwhile' {
        $owner = [pscustomobject]@{ Cursor = $null; IsVisible = $true }
        Start-TestAdd $script:Admins $owner
        $owner.IsVisible = $false
        Wait-Read
        $script:Asked | Should -HaveCount 1
        $script:Asked[0].Owner | Should -BeNullOrEmpty
    }

    It 'Retirer du groupe… reads only for the own account, says what could not be checked, and nothing once Propriétés has closed' {
        $group = [pscustomobject]@{ Name = 'Admins du domaine'; DistinguishedName = $script:Admins }
        $state = @{ Row = [pscustomobject]@{ Name = 'Marc'; Login = 'mdurand'; Domain = 'demo.local'; DistinguishedName = 'CN=Marc Durand,OU=Utilisateurs,DC=demo,DC=local' }
                    Window = [pscustomobject]@{ Cursor = $null }; Picks = @([pscustomobject]@{ IsChecked = $true; Tag = $group }) }
        Remove-UserGroup $state
        $script:Asked | Should -BeNullOrEmpty
        Wait-Read
        $script:Asked[0].Message | Should -BeLike '*Groupe privilégié : Admins du domaine.*'

        $env:REPERE_FAKEAD_UNREACHABLE = 'demo.local'
        Remove-UserGroup $state
        Wait-Read
        $script:Asked[1].Heading | Should -BeExactly 'Retirer Marc de Admins du domaine ?'
        $script:Asked[1].Message | Should -BeLike "*Vous retirez votre propre compte (mdurand).*Repère n'a pas pu vérifier si c'est un groupe privilégié : Admins du domaine."

        Remove-UserGroup $state
        $state.Closed = $true
        Wait-Read
        $script:Asked | Should -HaveCount 2

        $script:Own = $false
        $state.Closed = $false
        Remove-UserGroup $state
        $script:BackgroundReadList.Count | Should -Be 0
        $script:Asked[2].Message | Should -Not -BeLike '*propre compte*'
    }
}

Describe "What a change learnt of the DCs, kept for the window's (Merge-DomainCache)" {
    BeforeEach { $script:DomainCache.Clear() }
    AfterEach { $script:DomainCache.Clear() }

    It 'Keeps an entry the runspace replaced, and leaves one it did not' {
        $kept = @{ Pdc = 'dc1.nord.demo.local'; Policy = 'nord'; PdcDown = $null; PdcProblem = $null; Fallback = $null }
        $script:DomainCache['nord.demo.local'] = $kept
        $sent = $script:DomainCache.Clone()
        $learnt = $sent.Clone()
        $learnt['demo.local'] = @{ Pdc = 'dc1.demo.local'; Policy = $null; PdcDown = $null; PdcProblem = $null; Fallback = $null }
        Merge-DomainCache $sent $learnt
        $script:DomainCache['demo.local'].Pdc | Should -BeExactly 'dc1.demo.local'
        [object]::ReferenceEquals($script:DomainCache['nord.demo.local'], $kept) | Should -BeTrue
    }

    It 'Keeps a PDC the window found down later over what the runspace found, and the policy read meanwhile' {
        $now = [datetime]::UtcNow
        $script:DomainCache['demo.local'] = @{ Pdc = 'dc1.demo.local'; Policy = $null; PdcDown = $null; PdcProblem = $null; Fallback = $null }
        $sent = $script:DomainCache.Clone()
        $learnt = $sent.Clone()
        $learnt['demo.local'] = @{ Pdc = 'dc1.demo.local'; Policy = $null; PdcDown = $now.AddSeconds(-10); PdcProblem = 'down'; Fallback = 'dc2.demo.local' }
        $script:DomainCache['demo.local'] = @{ Pdc = 'dc1.demo.local'; Policy = $null; PdcDown = $now; PdcProblem = 'down'; Fallback = 'dc3.demo.local' }
        Merge-DomainCache $sent $learnt
        $script:DomainCache['demo.local'].Fallback | Should -BeExactly 'dc3.demo.local'
        # Found down by the runspace only, the policy a Propriétés read added meanwhile kept with it.
        $script:DomainCache['demo.local'] = @{ Pdc = 'dc1.demo.local'; Policy = 'politique'; PdcDown = $null; PdcProblem = $null; Fallback = $null }
        Merge-DomainCache $sent $learnt
        $script:DomainCache['demo.local'].Fallback | Should -BeExactly 'dc2.demo.local'
        $script:DomainCache['demo.local'].Policy | Should -BeExactly 'politique'
    }
}

Describe 'A report line for a change that may have been made' {
    It 'Is neither done nor failed: <Case>' -ForEach @(
        @{ Case = 'done'; Answer = @{ Problem = $null; Unsure = $false }; Expected = '✔ mdurand' }
        @{ Case = 'failed'; Answer = @{ Problem = 'Access is denied'; Unsure = $false }; Expected = '✖ mdurand : Access is denied' }
        @{ Case = 'unsure'; Answer = @{ Problem = $null; Unsure = $true }; Expected = '⚠ mdurand : pas de réponse du contrôleur de domaine après 120 secondes : la modification a peut-être été faite, vérifiez' }
    ) {
        Get-WriteLine 'mdurand' $Answer 120 | Should -BeExactly $Expected
    }

    It 'Reads each step from the progress, unsure only when the DC stopped answering before it' {
        $progress = @{ 0 = @{ Problem = $null }; 1 = @{ Problem = 'refusé' } }
        $late = @{ Progress = $progress; TimedOut = $true; Problem = 'pas de réponse'; Timeout = 130 }
        (Get-WriteAnswer $late 0).Unsure | Should -BeFalse
        (Get-WriteAnswer $late 1).Problem | Should -BeExactly 'refusé'
        (Get-WriteAnswer $late 2).Unsure | Should -BeTrue
        $broken = @{ Progress = @{}; TimedOut = $false; Problem = 'runspace cassé'; Timeout = 120 }
        (Get-WriteAnswer $broken 0).Problem | Should -BeExactly 'runspace cassé'
        (Get-WriteAnswer $broken 0).Unsure | Should -BeFalse
    }

    It 'Gives a change of more objects more time: 45 s, then 5 s each' {
        Get-WriteTimeout 1 | Should -Be 45
        Get-WriteTimeout 5 | Should -Be 65
    }

    It 'Gives a read of more computers more time: 30 s, then 2 s each' {
        Get-ReadTimeout | Should -Be 30
        Get-ReadTimeout 1 | Should -Be 30
        Get-ReadTimeout 200 | Should -Be 428
    }

    It 'Keeps a BitLocker key perhaps deleted listed, and drops those deleted' {
        $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        . ([scriptblock]::Create($actions.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-ParentDN' }, $true).Extent.Text))
        function Update-BitLockerBody {}
        $keys = @(
            [pscustomobject]@{ ComputerName = 'ORD-01'; KeyId = 'AAAA-1'; Domain = 'demo.local'; DistinguishedName = 'CN=k1' }
            [pscustomobject]@{ ComputerName = 'ORD-02'; KeyId = 'BBBB-2'; Domain = 'demo.local'; DistinguishedName = 'CN=k2' }
        )
        $rows = [System.Collections.Generic.List[object]]::new([object[]]$keys)
        $state = @{ Rows = $rows; Removing = $true; Window = [pscustomobject]@{ IsVisible = $false } }
        $script:Shown.Clear()
        Complete-BitLockerRemoval $state $keys @{ Progress = @{ 0 = @{ Problem = $null } }; TimedOut = $true; Problem = 'pas de réponse du contrôleur de domaine après 130 secondes'; Timeout = 130 }
        $state.Removing | Should -BeFalse
        @($rows | ForEach-Object ComputerName) | Should -Be @('ORD-02')
        $script:Shown[-1] | Should -BeExactly 'Report: Supprimer des clés BitLocker | ✔ ORD-01 : clé AAAA | ⚠ ORD-02 : clé BBBB peut-être supprimée (pas de réponse du contrôleur de domaine après 130 secondes), vérifiez'
    }
}

Describe 'Errors that do not stop a background read (Complete-BackgroundRead)' {
    BeforeAll { Start-TestPool }
    AfterAll {
        $script:searchPool.Dispose()
        $script:searchPool = $null
    }

    It 'Are written to the console, the read giving its result and no problem' {
        function Get-TestPart { Write-Error 'part {0} not read'; 'lu' }
        Mock Write-Host { $script:Written = "$Object" }
        $done = @{}
        Start-BackgroundRead -Command 'Get-TestPart' -OnDone { param($context, $read, $problem) $done.Read = $read; $done.Problem = $problem }.GetNewClosure()
        Wait-Read
        $done.Read | Should -BeExactly 'lu'
        $done.Problem | Should -BeNullOrEmpty
        $script:Written | Should -BeExactly 'Lecture en arrière-plan : part {0} not read'
    }
}

Describe 'Closing Repère while a change is under way in AD' {
    BeforeAll {
        # The main script's own Closing handlers, on a window that's never shown: closing it raises them all the same.
        $main = Get-RepereScriptAst $script:RepereMainScript
        $script:ClosingHandlers = @($main.FindAll({
            param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($node.Expression)" -eq '$win' -and "$($node.Member)" -eq 'Add_Closing' }, $true) |
            ForEach-Object { $_.Arguments[0].ScriptBlock.GetScriptBlock() })
        # What the last handler does, noted.
        $script:Stopped = [System.Collections.Generic.List[string]]::new()
        foreach ($name in 'Save-WindowSetting', 'Clear-SecretClipboard', 'Exit-WinRMLease', 'Stop-DhcpBackgroundRead') {
            Set-Item "function:$name" ([scriptblock]::Create("`$script:Stopped.Add('$name')"))
        }
        # In place of the dialog: what it was given, then the answer.
        function Show-Dialog {
            param([string]$Title, [string]$Heading, [string]$Message, [string]$Icon, [string]$Tone, [string]$OkText, [switch]$CancelIsDefault, $Owner, [hashtable]$State, [scriptblock]$OnOk)
            $script:Asked.Add(@{ Heading = $Heading; CancelIsDefault = [bool]$CancelIsDefault; Stopped = $script:Stopped.Count })
            if ($script:WhileAsked) { & $script:WhileAsked }
            if ($script:Leave) { & $OnOk $State }
        }
        $script:MainWindow = $script:win
    }

    BeforeEach {
        $script:Asked = [System.Collections.Generic.List[object]]::new()
        $script:WhileAsked = $null
        $script:Leave = $false
        $script:Stopped.Clear()
        $script:Settings = @{ Exiting = $false; Window = $null }
        $script:win = [System.Windows.Window]::new()
        foreach ($handler in $script:ClosingHandlers) { $script:win.Add_Closing($handler) }
        $script:Gone = @{ Closed = $false }
        $gone = $script:Gone
        $script:win.Add_Closed({ $gone.Closed = $true }.GetNewClosure())
        $script:ADWrites.Clear()
    }

    AfterEach { $script:ADWrites.Clear() }
    AfterAll { $script:win = $script:MainWindow }

    It 'Asks nothing without one' {
        $script:win.Close()
        $script:Asked | Should -HaveCount 0
        $script:Stopped | Should -Contain 'Exit-WinRMLease'
        $script:Gone.Closed | Should -BeTrue
    }

    It 'Asks before anything is stopped, staying by default; staying stops nothing, and the next close asks again' {
        $null = $script:ADWrites.Add('Enabled|demo.local|CN=X')
        $script:win.Close()
        $script:Asked | Should -HaveCount 1
        $script:Asked[0].Heading | Should -BeExactly 'Quitter Repère maintenant ?'
        $script:Asked[0].CancelIsDefault | Should -BeTrue
        $script:Stopped | Should -HaveCount 0
        $script:Settings.Exiting | Should -BeFalse
        $script:Gone.Closed | Should -BeFalse
        $script:win.Close()
        $script:Asked | Should -HaveCount 2
    }

    It 'Closes when told to quit all the same' {
        $null = $script:ADWrites.Add('Enabled|demo.local|CN=X')
        $script:Leave = $true
        $script:win.Close()
        $script:Asked[0].Stopped | Should -Be 0
        $script:Stopped | Should -Contain 'Exit-WinRMLease'
        $script:Gone.Closed | Should -BeTrue
    }

    It 'Refuses a second close while it asks, even once the change is over' {
        $null = $script:ADWrites.Add('Enabled|demo.local|CN=X')
        $script:Second = $null
        $script:WhileAsked = { $script:ADWrites.Clear(); $script:Second = Confirm-RepereExit }
        $script:win.Close()
        $script:Second | Should -BeFalse
        $script:Asked | Should -HaveCount 1
        $script:Gone.Closed | Should -BeFalse
    }
}

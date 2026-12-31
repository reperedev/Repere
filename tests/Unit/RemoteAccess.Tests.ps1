# What Forcer les stratégies and PowerShell à distance run on a computer without WinRM (RemoteAccess.ps1): the commands
# that turn WinRM on and put it back, and the scheduled tasks that run them, on the fake AD's computers. ord-01 has
# WinRM; ord-04 doesn't, but answers on DCOM; ord-06 answers neither.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    # The fake commands themselves, for the tasks a mock leaves to them: Pester's mock answers to their names.
    $script:FakeStartTask = Get-Command Start-ScheduledTask -Module FakeAD
    $script:FakeTaskInfo = Get-Command Get-ScheduledTaskInfo -Module FakeAD
    $env:REPERE_FAKEAD_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-remote-tests-$PID.log"
    # The technician, after whom the firewall rule and the task that puts WinRM back are named.
    $script:User = $env:USERNAME
    $env:USERNAME = 'technicien'
    $script:Rule = 'Repere-WinRM-technicien'

    function Wait-Closed([scriptblock]$Test) {
        # Closed on another thread.
        [System.Threading.SpinWait]::SpinUntil([System.Func[bool]]$Test, 5000)
    }

    function Get-TaskCall {
        # The scheduled task commands the fake AD received, as « Command TaskName », a gpupdate or WinRM-on task's
        # random end left out.
        @(Read-FakeADLog | Where-Object { $_.Command -like '*ScheduledTask' -or $_.Command -eq 'Remove-CimInstance' } | ForEach-Object { "$($_.Command) $($_.TaskName -replace '-[0-9a-f]{8}$', '')" })
    }
}

AfterAll {
    Clear-FakeADLog
    $env:REPERE_FAKEAD_LOG = $null
    $env:USERNAME = $script:User
}

Describe 'Get-WinRMEnableArgument and Get-WinRMRestoreArgument' {
    It 'Only does what WinRM lacks, and puts back only that: <Case>' -ForEach @(
        @{ Case = 'off, as on a client nobody set up'; State = @{ StartMode = 'Manual'; Running = $false; Listener = $false }
           Enable = '/c net.exe start WinRM && cscript.exe //nologo %windir%\System32\winrm.vbs create winrm/config/Listener?Address=*+Transport=HTTP && netsh.exe advfirewall firewall add rule name=Repere-WinRM-technicien dir=in action=allow protocol=TCP localport=5985 profile=any remoteip=10.0.0.5'
           Restore = '/c netsh.exe advfirewall firewall delete rule name=Repere-WinRM-technicien & (netsh.exe advfirewall firewall show rule name=all | findstr.exe /i /l Repere-WinRM >nul || (net.exe start WinRM & cscript.exe //nologo %windir%\System32\winrm.vbs delete winrm/config/Listener?Address=*+Transport=HTTP & net.exe stop WinRM /y)) & (netsh.exe advfirewall firewall show rule name=Repere-WinRM-technicien >nul || schtasks.exe /Delete /TN \Repere-WinRM-technicien /F)' }
        @{ Case = 'disabled'; State = @{ StartMode = 'Disabled'; Running = $false; Listener = $false }
           Enable = '/c sc.exe config WinRM start= demand && net.exe start WinRM && cscript.exe //nologo %windir%\System32\winrm.vbs create winrm/config/Listener?Address=*+Transport=HTTP && netsh.exe advfirewall firewall add rule name=Repere-WinRM-technicien dir=in action=allow protocol=TCP localport=5985 profile=any remoteip=10.0.0.5'
           Restore = '/c netsh.exe advfirewall firewall delete rule name=Repere-WinRM-technicien & (netsh.exe advfirewall firewall show rule name=all | findstr.exe /i /l Repere-WinRM >nul || (net.exe start WinRM & cscript.exe //nologo %windir%\System32\winrm.vbs delete winrm/config/Listener?Address=*+Transport=HTTP & net.exe stop WinRM /y & sc.exe config WinRM start= disabled)) & (netsh.exe advfirewall firewall show rule name=Repere-WinRM-technicien >nul || schtasks.exe /Delete /TN \Repere-WinRM-technicien /F)' }
        @{ Case = 'running with its listener, only the firewall closed'; State = @{ StartMode = 'Auto'; Running = $true; Listener = $true }
           Enable = '/c netsh.exe advfirewall firewall add rule name=Repere-WinRM-technicien dir=in action=allow protocol=TCP localport=5985 profile=any remoteip=10.0.0.5'
           Restore = '/c netsh.exe advfirewall firewall delete rule name=Repere-WinRM-technicien & (netsh.exe advfirewall firewall show rule name=Repere-WinRM-technicien >nul || schtasks.exe /Delete /TN \Repere-WinRM-technicien /F)' }
    ) {
        $winrm = [pscustomobject]$State
        Get-WinRMEnableArgument $winrm @('10.0.0.5') | Should -BeExactly $Enable
        Get-WinRMRestoreArgument $winrm | Should -BeExactly $Restore
        # What the restore puts back is what another technician's Repère reads back from it.
        $back = Get-WinRMRestoreState $Restore
        "$($back.StartMode -eq 'Disabled') $($back.Running) $($back.Listener)" | Should -Be "$($State.StartMode -eq 'Disabled') $($State.Running) $($State.Listener)"
    }

    It 'Names the rule and the task after the technician, with only what a command line takes unquoted: <User>' -ForEach @(
        @{ User = 'jdupont'; Name = 'Repere-WinRM-jdupont' }
        @{ User = 'jean.dupont-2_a'; Name = 'Repere-WinRM-jean.dupont-2_a' }
        @{ User = 'Hélène "x" & calc'; Name = 'Repere-WinRM-H_l_ne__x____calc' }
    ) {
        Get-WinRMRuleName $User | Should -BeExactly $Name
    }

    It 'Lets in only addresses, written back by .NET: no zone, nothing else reaches the command line' {
        $winrm = [pscustomobject]@{ StartMode = 'Auto'; Running = $true; Listener = $true }
        Get-WinRMEnableArgument $winrm @('10.0.0.5', 'fe80::1%12', '10.0.0.5', '10.0.0.6 & calc', 'fd00:10::5') |
            Should -BeLike '* remoteip=10.0.0.5,fe80::1,fd00:10::5'
    }

    It 'Refuses to let in no address at all' {
        { Get-WinRMEnableArgument $null @('nope') } | Should -Throw '*aucune adresse IP*'
    }
}

Describe 'Get-WinRMState' {
    It "Reads ord-04's WinRM: started by hand, stopped, no listener" {
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        $state = Get-WinRMState $session
        "$($state.StartMode) $($state.Running) $($state.Listener)" | Should -Be 'Manual False False'
    }
}

Describe 'Invoke-PolicyUpdateTask' {
    BeforeEach { Clear-FakeADLog }

    It 'Runs gpupdate for the computer as SYSTEM through a task, then deletes it' {
        Invoke-PolicyUpdateTask 'ord-01.demo.local' | Should -Be 0
        Get-TaskCall | Should -Be 'Register-ScheduledTask Repere-gpupdate', 'Start-ScheduledTask Repere-gpupdate', 'Remove-CimInstance Repere-gpupdate'
        $register = @(Read-FakeADLog | Where-Object Command -eq 'Register-ScheduledTask')[0]
        "$($register.Execute) $($register.Arguments) as $($register.UserId)" | Should -Be 'gpupdate.exe /target:computer /force /wait:120 as S-1-5-18'
    }

    It 'Says why a computer that answers neither WinRM nor DCOM was not reached' {
        { Invoke-PolicyUpdateTask 'ord-06.demo.local' } | Should -Throw 'WinRM : *| DCOM : The RPC server is unavailable.'
        Get-TaskCall | Should -BeNullOrEmpty
    }

    It 'Deletes the task even when it never ends' {
        Mock Get-ScheduledTaskInfo { [pscustomobject]@{ LastTaskResult = [uint32]0x41301 } }
        Mock Start-Sleep {}
        $session = New-RemoteCimSession 'ord-01.demo.local'
        { Invoke-RemoteTask -CimSession $session -Name 'Repere-test' -Execute 'cmd.exe' -Argument '/c rem' -TimeoutSeconds 0 } | Should -Throw "*n'a pas fini*"
        Get-TaskCall | Should -Contain 'Remove-CimInstance Repere-test'
        # Stopped first: deleting it may leave it running.
        $calls = @(Get-TaskCall)
        [array]::IndexOf($calls, 'Stop-ScheduledTask Repere-test') | Should -BeGreaterThan 0
        [array]::IndexOf($calls, 'Stop-ScheduledTask Repere-test') | Should -BeLessThan ([array]::IndexOf($calls, 'Remove-CimInstance Repere-test'))
    }

    It 'Deletes the task over DCOM too, without the -Confirm a DCOM session refuses (#316)' {
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        Invoke-RemoteTask -CimSession $session -Name 'Repere-test' -Execute 'cmd.exe' -Argument '/c rem' | Should -Be 0
        Get-TaskCall | Should -Be 'Register-ScheduledTask Repere-test', 'Start-ScheduledTask Repere-test', 'Remove-CimInstance Repere-test'
        Get-ScheduledTask -CimSession $session -TaskName 'Repere-test' -ErrorAction Ignore | Should -BeNullOrEmpty
    }

    It 'Refuses -Confirm over DCOM as PowerShell 7.6 and later do, so the test above means something' {
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        $null = Register-ScheduledTask -CimSession $session -TaskName 'Repere-test' -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c rem') -Force
        { Unregister-ScheduledTask -CimSession $session -TaskName 'Repere-test' -Confirm:$false -ErrorAction Ignore } | Should -Throw 'The CancellationTokenSource has been disposed.'
        Get-ScheduledTask -CimSession $session -TaskName 'Repere-test' | Remove-CimInstance -CimSession $session
    }
}

Describe 'The tasks'' dates, whatever the technician''s culture' {
    # In a custom date format, ':' is the culture's time separator and the calendar is the culture's: fi-FI writes
    # 14.30.00, th-TH the Buddhist year 2569. The Task Scheduler reads neither.
    BeforeEach {
        $script:Culture = [cultureinfo]::CurrentCulture
        Clear-FakeADLog
    }
    AfterEach { [cultureinfo]::CurrentCulture = $script:Culture }

    It 'Has a gpupdate task end in 30 minutes, as an XML date, in <Culture>' -ForEach @(
        @{ Culture = 'fi-FI' }
        @{ Culture = 'th-TH' }
    ) {
        # Registering is as far as it needs to go: the trigger is kept, and the task never started.
        Mock Get-Date { [datetime]::new(2026, 11, 11, 14, 0, 0, [System.DateTimeKind]::Utc) }
        Mock Register-ScheduledTask { $script:Trigger = $Trigger; throw 'registered' }
        [cultureinfo]::CurrentCulture = $Culture
        $session = New-RemoteCimSession 'ord-01.demo.local'
        { Invoke-RemoteTask -CimSession $session -Name 'Repere-test' -Execute 'cmd.exe' -Argument '/c rem' } | Should -Throw 'registered'
        $script:Trigger.EndBoundary | Should -BeExactly '2026-11-11T14:30:00Z'
    }

    It 'Reads back when the computer puts WinRM back on its own, in <Culture>' -ForEach @(
        @{ Culture = 'fi-FI' }
        @{ Culture = 'th-TH' }
    ) {
        [cultureinfo]::CurrentCulture = $Culture
        $until = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
        try {
            # Turned on already: the time comes from the task's trigger, as the computer gives it.
            $again = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.6') 1
            [math]::Abs(($again - $until).TotalSeconds) | Should -BeLessThan 1
        }
        finally { Restore-TemporaryWinRM 'ord-04.demo.local' }
    }
}

Describe 'Enable-TemporaryWinRM and Restore-TemporaryWinRM' {
    BeforeEach { Clear-FakeADLog }

    It 'Registers the task that puts WinRM back first, turns WinRM on, then puts it back with that task' {
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
        $until = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
        $until | Should -BeGreaterThan (Get-Date).AddHours(3.9)
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
        Get-TaskCall | Should -Be "Register-ScheduledTask $script:Rule", 'Register-ScheduledTask Repere-WinRM-on', 'Start-ScheduledTask Repere-WinRM-on', 'Remove-CimInstance Repere-WinRM-on'
        $restore = @(Read-FakeADLog | Where-Object { $_.TaskName -eq $script:Rule })[0]
        "$($restore.UserId) $($restore.Triggers -join ',')" | Should -Be 'S-1-5-18 Once,Boot'

        Restore-TemporaryWinRM 'ord-04.demo.local'
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
        (Get-TaskCall)[-1] | Should -Be "Start-ScheduledTask $script:Rule"
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        Get-ScheduledTask -CimSession $session -TaskName $script:Rule -ErrorAction Ignore | Should -BeNullOrEmpty
        Test-WinRMRule $session $script:Rule | Should -BeFalse
    }

    It 'Two technicians on a computer: the first one done leaves the other''s session, the last one puts WinRM back' {
        try {
            $env:USERNAME = 'alice'
            $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
            $env:USERNAME = 'bob'
            Clear-FakeADLog
            $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.6') 4
            # WinRM is on, by Alice: Bob's task puts back what hers found.
            $register = @(Read-FakeADLog | Where-Object Command -eq 'Register-ScheduledTask')
            $register[0].TaskName | Should -Be 'Repere-WinRM-bob'
            $register[0].Arguments | Should -BeLike '/c netsh.exe advfirewall firewall delete rule name=Repere-WinRM-bob & *net.exe stop WinRM /y*'
            $register[1].Arguments | Should -BeLike '/c netsh.exe advfirewall firewall add rule name=Repere-WinRM-bob * remoteip=10.0.0.6'

            $env:USERNAME = 'alice'
            Restore-TemporaryWinRM 'ord-04.demo.local'
            Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
            $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
            Test-WinRMRule $session 'Repere-WinRM-alice' | Should -BeFalse
            Test-WinRMRule $session 'Repere-WinRM-bob' | Should -BeTrue

            $env:USERNAME = 'bob'
            Restore-TemporaryWinRM 'ord-04.demo.local'
            Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
            @(Get-ScheduledTask -CimSession $session -TaskName 'Repere-WinRM*' -ErrorAction Ignore) | Should -BeNullOrEmpty
        }
        finally {
            foreach ($user in 'alice', 'bob') { $env:USERNAME = $user; Restore-TemporaryWinRM 'ord-04.demo.local' }
            $env:USERNAME = 'technicien'
        }
    }

    It 'Leaves WinRM on while an older Repère''s rule is left, and puts back what its task found' {
        # As an older Repère left it: its rule and its task, both plain Repere-WinRM, which put everything back, run as
        # SYSTEM as this one's.
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        $old = '/c netsh.exe advfirewall firewall delete rule name=Repere-WinRM & net.exe start WinRM & cscript.exe //nologo %windir%\System32\winrm.vbs delete winrm/config/Listener?Address=*+Transport=HTTP & net.exe stop WinRM /y & schtasks.exe /Delete /TN \Repere-WinRM /F'
        $null = Register-ScheduledTask -CimSession $session -TaskName 'Repere-WinRM' -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument $old) -Force `
            -Principal (New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest)
        $null = Register-ScheduledTask -CimSession $session -TaskName 'Repere-old-on' -Force -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c net.exe start WinRM && netsh.exe advfirewall firewall add rule name=Repere-WinRM dir=in')
        Start-ScheduledTask -CimSession $session -TaskName 'Repere-old-on'
        Get-ScheduledTask -CimSession $session -TaskName 'Repere-old-on' | Remove-CimInstance -CimSession $session
        try {
            Clear-FakeADLog
            $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.6') 4
            @(Read-FakeADLog | Where-Object Command -eq 'Register-ScheduledTask')[0].Arguments | Should -BeLike '*net.exe start WinRM & *winrm.vbs delete * & net.exe stop WinRM /y*'
            Restore-TemporaryWinRM 'ord-04.demo.local'
            Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
        }
        finally {
            Start-ScheduledTask -CimSession $session -TaskName 'Repere-WinRM'
        }
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
    }

    It 'Says so when its rule is still there, and keeps the task, which tries again on its own' {
        $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
        # netsh failed: the rule stays, and so does the task (its schtasks /Delete runs only once the rule is gone).
        $script:KeepRule = $true
        Mock Start-ScheduledTask { & $script:FakeStartTask @PesterBoundParameters }
        Mock Start-ScheduledTask { (Get-ScheduledTask -CimSession $CimSession -TaskName $TaskName).LastRunTime = Get-Date } -ParameterFilter { $script:KeepRule -and $TaskName -eq $script:Rule }
        Mock Start-Sleep {}
        { Restore-TemporaryWinRM 'ord-04.demo.local' } | Should -Throw "la règle de pare-feu $script:Rule n'a pas pu être supprimée"
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        Get-ScheduledTask -CimSession $session -TaskName $script:Rule -ErrorAction Ignore | Should -Not -BeNullOrEmpty
        $script:KeepRule = $false
        Restore-TemporaryWinRM 'ord-04.demo.local'
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
    }

    It 'Turned on already by Repère: only lets these addresses in, and keeps the task that puts it back' {
        $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
        Clear-FakeADLog
        $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.6') 1
        Get-TaskCall | Should -Be 'Register-ScheduledTask Repere-WinRM-on', 'Start-ScheduledTask Repere-WinRM-on', 'Remove-CimInstance Repere-WinRM-on'
        @(Read-FakeADLog | Where-Object Command -eq 'Register-ScheduledTask')[0].Arguments | Should -BeLike '/c netsh.exe advfirewall firewall add rule * remoteip=10.0.0.6'
        Restore-TemporaryWinRM 'ord-04.demo.local'
    }

    It 'Turned on again: moves the time of the task that puts it back later, never earlier, and nothing else of it' {
        $first = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 2
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        try {
            $before = (Get-ScheduledTask -CimSession $session -TaskName $script:Rule).PSObject.Copy()
            Clear-FakeADLog
            $later = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
            ($later - $first).TotalHours | Should -BeGreaterThan 1.9
            # Before the task that turns WinRM on, so the old time can't strike meanwhile.
            (Get-TaskCall)[0] | Should -Be "Set-ScheduledTask $script:Rule"
            $task = Get-ScheduledTask -CimSession $session -TaskName $script:Rule
            $task.Triggers.Kind | Should -Be @('Once', 'Boot')
            [math]::Abs((([datetimeoffset]$task.Triggers[0].StartBoundary).LocalDateTime - $later).TotalSeconds) | Should -BeLessThan 2
            $task.Actions[0].Arguments | Should -BeExactly $before.Actions[0].Arguments
            $task.Principal.UserId | Should -BeExactly 'S-1-5-18'

            Clear-FakeADLog
            [math]::Abs(((Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 1) - $later).TotalSeconds) | Should -BeLessThan 2
            Get-TaskCall | Should -Not -Contain "Set-ScheduledTask $script:Rule"

            # It can't be moved: WinRM is turned on all the same, until the time the task has.
            Mock Set-ScheduledTask { throw 'Access is denied' }
            [math]::Abs(((Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 8) - $later).TotalSeconds) | Should -BeLessThan 2
        }
        finally { Restore-TemporaryWinRM 'ord-04.demo.local' }
    }

    It 'Puts back what it changed when turning WinRM on fails' {
        Mock Get-ScheduledTaskInfo { & $script:FakeTaskInfo @PesterBoundParameters }
        Mock Get-ScheduledTaskInfo { [pscustomobject]@{ LastTaskResult = [uint32]5 } } -ParameterFilter { $TaskName -like 'Repere-WinRM-on-*' }
        { Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4 } | Should -Throw "*WinRM n'a pas pu être activé (code 5)*"
        (Get-TaskCall)[-1] | Should -Be "Start-ScheduledTask $script:Rule"
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
    }

    It 'Puts back what it may have changed when turning WinRM on gives no exit code, and says so' {
        # Its task didn't end in time: it got nowhere here, so WinRM's port stays closed.
        Mock Invoke-RemoteTask { throw "la tâche planifiée n'a pas fini après 60 secondes" } -ParameterFilter { $Name -like 'Repere-WinRM-on-*' }
        Mock Start-Sleep {}
        { Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4 } | Should -Throw "la tâche planifiée n'a pas fini après 60 secondes. WinRM a peut-être été activé en partie : il a été remis comme avant."
        (Get-TaskCall)[-1] | Should -Be "Start-ScheduledTask $script:Rule"
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        Get-ScheduledTask -CimSession $session -TaskName $script:Rule -ErrorAction Ignore | Should -BeNullOrEmpty
    }

    It 'Stops the task that turns WinRM on when the connection is lost while it runs, then puts back what it may have changed' {
        # Its task never ran here: WinRM's port stays closed.
        Mock Start-ScheduledTask { & $script:FakeStartTask @PesterBoundParameters }
        Mock Get-ScheduledTaskInfo { & $script:FakeTaskInfo @PesterBoundParameters }
        Mock Start-ScheduledTask { } -ParameterFilter { $TaskName -like 'Repere-WinRM-on-*' }
        Mock Get-ScheduledTaskInfo { throw 'The RPC server is unavailable.' } -ParameterFilter { $TaskName -like 'Repere-WinRM-on-*' }
        Mock Start-Sleep {}
        { Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4 } | Should -Throw 'The RPC server is unavailable. WinRM a peut-être été activé en partie : il a été remis comme avant.'
        Get-TaskCall | Should -Be "Register-ScheduledTask $script:Rule", 'Register-ScheduledTask Repere-WinRM-on', 'Stop-ScheduledTask Repere-WinRM-on', 'Remove-CimInstance Repere-WinRM-on', "Start-ScheduledTask $script:Rule"
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
    }

    It 'Says when the computer puts WinRM back when it cannot be reached to do it now' {
        Mock Invoke-RemoteTask { throw 'The RPC server is unavailable.' } -ParameterFilter { $Name -like 'Repere-WinRM-on-*' }
        Mock Restore-TemporaryWinRM { throw 'The RPC server is unavailable.' }
        Mock Start-Sleep {}
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        try {
            { Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4 } | Should -Throw "The RPC server is unavailable. WinRM a peut-être été activé : l'ordinateur le remettra comme avant vers *, ou à son prochain démarrage."
            # Its task stays, and does it at its time.
            Get-ScheduledTask -CimSession $session -TaskName $script:Rule -ErrorAction Ignore | Should -Not -BeNullOrEmpty
        }
        finally { Start-ScheduledTask -CimSession $session -TaskName $script:Rule }
    }

    It 'Leaves it to the task there before when turning WinRM on gives no exit code' {
        # Left by an earlier try (what turned WinRM on then may still use it): it isn't run now, and the computer runs it
        # at its time.
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        $later = New-ScheduledTaskTrigger -Once -At (Get-Date).AddHours(2)
        $null = Register-ScheduledTask -CimSession $session -TaskName $script:Rule -TaskPath '\' -Force -Trigger $later, (New-ScheduledTaskTrigger -AtStartup) `
            -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument (Get-WinRMRestoreArgument (Get-WinRMState $session) $script:Rule)) `
            -Principal (New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest)
        Mock Invoke-RemoteTask { throw "la tâche planifiée n'a pas fini après 60 secondes" } -ParameterFilter { $Name -like 'Repere-WinRM-on-*' }
        Mock Start-Sleep {}
        Clear-FakeADLog
        try {
            $at = ([datetimeoffset]$later.StartBoundary).LocalDateTime.ToString('HH:mm')
            { Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 1 } | Should -Throw "la tâche planifiée n'a pas fini après 60 secondes. WinRM a peut-être été activé : l'ordinateur le remettra comme avant vers $at, ou à son prochain démarrage."
            Get-TaskCall | Should -BeNullOrEmpty
        }
        finally { Start-ScheduledTask -CimSession $session -TaskName $script:Rule }
    }

    It 'Goes on when turning WinRM on gives no exit code but WinRM is on (a step after it failed, #316)' {
        $env:REPERE_FAKEAD_WINRM_ON_ERROR = '1'
        try {
            $until = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
            $until | Should -BeGreaterThan (Get-Date).AddHours(3.9)
            Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
            Get-TaskCall | Should -Not -Contain "Start-ScheduledTask $script:Rule"
        }
        finally {
            $env:REPERE_FAKEAD_WINRM_ON_ERROR = $null
            Restore-TemporaryWinRM 'ord-04.demo.local'
        }
    }

    It 'Turns WinRM on after a try that failed and left its task' {
        $script:FailWinRM = $true
        Mock Get-ScheduledTaskInfo { & $script:FakeTaskInfo @PesterBoundParameters }
        Mock Start-ScheduledTask { & $script:FakeStartTask @PesterBoundParameters }
        Mock Get-ScheduledTaskInfo { [pscustomobject]@{ LastTaskResult = [uint32]5 } } -ParameterFilter { $script:FailWinRM -and $TaskName -like 'Repere-WinRM-on-*' }
        Mock Start-ScheduledTask { } -ParameterFilter { $script:FailWinRM -and $TaskName -eq $script:Rule }
        Mock Get-WinRMState { [pscustomobject]@{ StartMode = 'Manual'; Running = $false; Listener = $false } }
        { Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4 } | Should -Throw
        $script:FailWinRM = $false
        Clear-FakeADLog
        $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
        @(Read-FakeADLog | Where-Object Command -eq 'Register-ScheduledTask')[0].Arguments | Should -BeLike '/c net.exe start WinRM && * && netsh.exe advfirewall firewall add rule *'
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
        Restore-TemporaryWinRM 'ord-04.demo.local'
    }

    It 'Returns once WinRM itself answers, not as soon as its port does' {
        # The port opens with the firewall rule; WinRM answers this account two tries later.
        $script:WSManTries = 0
        Mock Test-WSMan { $script:WSManTries++; if ($script:WSManTries -lt 3) { throw 'The WS-Management service cannot process the request.' } }
        Mock Start-Sleep {}
        try {
            $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
            $script:WSManTries | Should -Be 3
            Should -Invoke Test-WSMan -Times 3 -Exactly -ParameterFilter { $ComputerName -eq 'ord-04.demo.local' -and $Authentication -eq 'Default' }
        }
        finally { Restore-TemporaryWinRM 'ord-04.demo.local' }
    }

    It 'Gives up waiting for WinRM after 20 tries, and leaves it on for what needs it to say why' {
        Mock Test-WSMan { throw 'Access is denied.' }
        Mock Start-Sleep {}
        try {
            $until = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
            $until | Should -BeGreaterThan (Get-Date).AddHours(3.9)
            Should -Invoke Test-WSMan -Times 20 -Exactly
            Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
        }
        finally { Restore-TemporaryWinRM 'ord-04.demo.local' }
    }

    It 'Has nothing to put back once the task ran on its own' {
        { Restore-TemporaryWinRM 'ord-04.demo.local' } | Should -Not -Throw
        Get-TaskCall | Should -BeNullOrEmpty
    }

    It 'Only starts the task with -NoWait (Repère closing), and leaves it to end on its own' {
        $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
        Clear-FakeADLog
        Mock Get-ScheduledTaskInfo { throw 'waited for' }
        Restore-TemporaryWinRM 'ord-04.demo.local' -NoWait
        Get-TaskCall | Should -Be "Start-ScheduledTask $script:Rule"
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
    }
}

Describe 'PowerShell à distance and Caractéristiques while WinRM is being put back (ComputerActions.ps1 Start-RemotePowerShell, Start-SpecsCheck, Update-WinRMLease)' {
    BeforeAll {
        # ComputerActions.ps1 loads only with the window: the functions alone, from its source. The background actions,
        # the bar, the reports, the terminal and Caractéristiques' toast stand in, noting what they were given.
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        foreach ($name in 'Start-RemotePowerShell', 'Start-SpecsCheck', 'Close-SpecsCheckSession', 'Update-WinRMLease', 'Test-WinRMHolderDone') {
            $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
        $script:Started = [System.Collections.Generic.List[object]]::new()
        $script:Said = [System.Collections.Generic.List[string]]::new()
        function Start-BackgroundAction { param([string]$Script, [hashtable]$Parameters, [int]$TimeoutSeconds, [scriptblock]$OnDone, $State) $script:Started.Add(@{ Script = $Script; OnDone = $OnDone; State = $State }) }
        function Show-ActionNotice { param($Title, $Text, $Details, [switch]$Persist) $script:Said.Add("NOTICE: $Text") }
        function Show-ActionReport { param([string[]]$Lines, [string]$Title) $script:Said.Add("REPORT: $($Lines -join ' ')") }
        function Get-RemoteFailureReason($Failure) { "$Failure" }
        function Open-RemoteTerminal($Computer) { $script:Said.Add("TERMINAL: $($Computer.ComputerName)") }
        function Show-OpenSpecsWindow($Computer) { $false }
        function Enter-BusyWindow($Window) { }
        function Show-SpecsCheckNotice([string]$HostName, [string]$Text) { $script:Said.Add("CHECK: $Text") }
        function Exit-SpecsCheck([string]$HostName) { $null = $script:SpecsChecks.Remove($HostName) }
        function Get-SpecsCheckWarning { $null }
        function Open-SpecsWindow($Computer, [string]$Protocol, [hashtable]$Connection) { $script:Said.Add("WINDOW: $($Computer.ComputerName)"); $script:Given = $Connection }
        function Read-SccmSetting { $null }
        function Request-TemporaryWinRM($Computer) { $script:Said.Add("OFFER: $($Computer.ComputerName)") }
        function Get-ReadyAnswer {
            # Its session says whether it was closed: a stream stands for it.
            [pscustomobject]@{ State = 'Ready'; Protocol = 'WinRM'; Connection = @{ Session = [System.IO.MemoryStream]::new(); Protocol = 'WinRM'; System = $null } }
        }
        $script:winrmTimer = [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name Start -Value { } -PassThru | Add-Member -MemberType ScriptMethod -Name Stop -Value { } -PassThru
        $script:winrmCheckScript = 'check'
        $script:winrmRestoreScript = 'restore'
        $script:specsCheckScript = 'specs'
        $script:fakeADModule = ''
        $script:win = $null
        $script:Computer = [pscustomobject]@{ ComputerName = 'ORD-04'; HostName = 'ord-04.demo.local' }
        function Add-TestLease {
            # Turned on by Repère, its last terminal closed.
            $script:WinRMLeases[$script:Computer.HostName] = @{ Computer = $script:Computer; Holders = [System.Collections.Generic.List[object]]::new(); Until = (Get-Date).AddHours(4); Title = 'PowerShell à distance' }
        }
    }
    BeforeEach {
        $script:Started.Clear()
        $script:Said.Clear()
        $script:WinRMLeases = @{}
        $script:WinRMRestoring = @{}
        $script:SpecsChecks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    }

    It 'Asks again for a terminal asked for while WinRM is being put back, once that is done' {
        Add-TestLease
        Update-WinRMLease
        $script:Started | Should -HaveCount 1
        $restore = $script:Started[0]
        $restore.Script | Should -Be 'restore'
        # Asked for meanwhile: neither opened on a WinRM about to go, nor turned on again under the restore.
        Start-RemotePowerShell $script:Computer
        $script:Started | Should -HaveCount 1
        $script:Said | Should -Be "NOTICE: ORD-04 : WinRM est en train d'être remis comme avant. PowerShell à distance reprend ensuite."
        # Put back: asked again, as for any computer (its check first, which offers to turn WinRM on).
        & $restore.OnDone $null $null $restore.State
        $script:Said[-1] | Should -Be 'REPORT: ✔ ORD-04 : WinRM remis comme avant'
        $script:Started | Should -HaveCount 2
        $script:Started[1].Script | Should -Be 'check'
        $script:WinRMRestoring.Count | Should -Be 0
    }

    It 'Checks WinRM again under a terminal left open: opens another when it answers, offers to turn it on when the computer put it back meanwhile' {
        # The first terminal is still open, so Repère still counts WinRM as on there.
        Add-TestLease
        $script:WinRMLeases[$script:Computer.HostName].Holders.Add([pscustomobject]@{ Closed = $false })
        Start-RemotePowerShell $script:Computer
        $script:Said | Should -BeNullOrEmpty
        $script:Started | Should -HaveCount 1
        $script:Started[0].Script | Should -Be 'check'
        & $script:Started[0].OnDone 'WinRM' $null $script:Started[0].State
        $script:Said | Should -Be 'TERMINAL: ORD-04'

        # The computer restarted, or its time ran out.
        Start-RemotePowerShell $script:Computer
        & $script:Started[1].OnDone 'DCOM' $null $script:Started[1].State
        $script:Said[-1] | Should -Be 'OFFER: ORD-04'
    }

    It 'Opens no terminal when WinRM begins being put back while it is checked, and asks again once that is done' {
        Add-TestLease
        $holder = [pscustomobject]@{ Closed = $false }
        $script:WinRMLeases[$script:Computer.HostName].Holders.Add($holder)
        Start-RemotePowerShell $script:Computer
        $holder.Closed = $true
        Update-WinRMLease
        & $script:Started[0].OnDone 'WinRM' $null $script:Started[0].State
        $script:Said | Should -Be "NOTICE: ORD-04 : WinRM est en train d'être remis comme avant. PowerShell à distance reprend ensuite."
        & $script:Started[1].OnDone $null $null $script:Started[1].State
        $script:Started[2].Script | Should -Be 'check'
    }

    It 'Asks again even when putting WinRM back failed, and asks nothing when no terminal was asked for' {
        Add-TestLease
        Update-WinRMLease
        & $script:Started[0].OnDone $null $null $script:Started[0].State
        $script:Started | Should -HaveCount 1
        $script:WinRMRestoring.Count | Should -Be 0

        Add-TestLease
        Update-WinRMLease
        Start-RemotePowerShell $script:Computer
        & $script:Started[1].OnDone $null 'pas de réponse après 90 secondes' $script:Started[1].State
        $script:Said[-1] | Should -BeLike 'REPORT: ✖ ORD-04 : WinRM pas encore remis comme avant (pas de réponse après 90 secondes)*'
        $script:Started[2].Script | Should -Be 'check'
    }

    It 'Checks Caractéristiques again, asked for while WinRM is being put back, once that is done' {
        # Its window, which held Repère's WinRM, just closed.
        Add-TestLease
        Update-WinRMLease
        $restore = $script:Started[0]
        # Reopened meanwhile: neither read over a WinRM about to go, nor checked under the restore.
        Start-SpecsCheck $script:Computer
        $script:Started | Should -HaveCount 1
        $script:Said | Should -Be "NOTICE: ORD-04 : WinRM est en train d'être remis comme avant. Caractéristiques reprend ensuite."
        $script:SpecsChecks.Count | Should -Be 0
        # Put back: checked again, as for any computer (which offers to turn WinRM on when it's off).
        & $restore.OnDone $null $null $restore.State
        $script:Said[-2] | Should -Be 'REPORT: ✔ ORD-04 : WinRM remis comme avant'
        $script:Said[-1] | Should -Be 'CHECK: Connexion à ORD-04…'
        $script:Started | Should -HaveCount 2
        $script:Started[1].Script | Should -Be 'specs'
        $script:WinRMRestoring.Count | Should -Be 0
    }

    It 'Checks Caractéristiques again, rather than open its window, when WinRM begins being put back while it is checked' {
        $ready = Get-ReadyAnswer
        Start-SpecsCheck $script:Computer
        & $script:Started[0].OnDone @($ready) $null $script:Started[0].State
        $script:Said[-1] | Should -Be 'WINDOW: ORD-04'
        $script:Started.Clear()
        $script:Said.Clear()
        # Its window, which held Repère's WinRM, closed, and reopened before the timer's tick: the check starts.
        Add-TestLease
        Start-SpecsCheck $script:Computer
        $check = $script:Started[0]
        $check.Script | Should -Be 'specs'
        # The tick, meanwhile, starts putting WinRM back; the check then says it can be read.
        Update-WinRMLease
        $restore = $script:Started[1]
        $restore.Script | Should -Be 'restore'
        & $check.OnDone @($ready) $null $check.State
        $script:Said | Should -Not -Contain 'WINDOW: ORD-04'
        Wait-Closed { -not $ready.Connection.Session.CanRead } | Should -BeTrue
        $script:Said[-1] | Should -Be "NOTICE: ORD-04 : WinRM est en train d'être remis comme avant. Caractéristiques reprend ensuite."
        $script:SpecsChecks.Count | Should -Be 0
        # Put back: checked again, as for any computer.
        & $restore.OnDone $null $null $restore.State
        $script:Started | Should -HaveCount 3
        $script:Started[2].Script | Should -Be 'specs'
        $script:WinRMRestoring.Count | Should -Be 0
    }

    It 'Gives the window the check''s session, still open' {
        $ready = Get-ReadyAnswer
        Start-SpecsCheck $script:Computer
        & $script:Started[0].OnDone @($ready) $null $script:Started[0].State
        [object]::ReferenceEquals($script:Given, $ready.Connection) | Should -BeTrue
        $ready.Connection.Session.CanRead | Should -BeTrue
    }

    It 'Closes the check''s session when the check failed after all' {
        $ready = Get-ReadyAnswer
        Mock Get-SpecsCheckWarning { @{ Notice = 'failed' } }
        Start-SpecsCheck $script:Computer
        & $script:Started[0].OnDone @($ready) 'Boom' $script:Started[0].State
        $script:Said | Should -Not -Contain 'WINDOW: ORD-04'
        Wait-Closed { -not $ready.Connection.Session.CanRead } | Should -BeTrue
    }

    It 'Takes an answer without a session, none at all, or a fake AD session' {
        Start-SpecsCheck $script:Computer
        & $script:Started[0].OnDone @([pscustomobject]@{ State = 'NoWinRM' }) $null $script:Started[0].State
        $script:Said[-1] | Should -Be 'OFFER: ORD-04'
        { Close-SpecsCheckSession $null } | Should -Not -Throw
        { Close-SpecsCheckSession @([pscustomobject]@{ State = 'NoWinRM' }) } | Should -Not -Throw
        { Close-SpecsCheckSession @([pscustomobject]@{ State = 'Ready'; Connection = @{ Session = [pscustomobject]@{ FakeHost = 'ord-01' } } }) } | Should -Not -Throw
    }

    It 'Asks again for both a terminal and Caractéristiques asked for meanwhile' {
        Add-TestLease
        Update-WinRMLease
        Start-RemotePowerShell $script:Computer
        Start-SpecsCheck $script:Computer
        $script:Started | Should -HaveCount 1
        & $script:Started[0].OnDone $null $null $script:Started[0].State
        @($script:Started | Select-Object -Skip 1 | ForEach-Object { $_.Script }) | Should -Be 'check', 'specs'
    }
}

Describe 'The check before Caractéristiques, in its own runspace (ComputerActions.ps1 $specsCheckScript)' {
    BeforeAll {
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        $assignment = $source.Find({
            param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Left.VariablePath.UserPath -eq 'specsCheckScript' }, $true)
        $script:CheckScript = $assignment.Right.Find({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }, $true).ScriptBlock.GetScriptBlock().ToString()
        $script:FakeModulePath = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'
        function Invoke-InRunspace([string]$Script, [hashtable]$Parameters) {
            # As Start-BackgroundAction does.
            $shell = [powershell]::Create([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2())
            try { $shell.AddScript($Script).AddParameters($Parameters).Invoke() }
            finally { $shell.Dispose() }
        }
        function Invoke-StubbedCheck([string]$HostName, [string]$Closed, [string]$Stub = '') {
            # The CIM commands and the ports stand in, noting each session opened and closed. $Closed: what fails.
            $commands = @'
param($HostName, $FakeModule, $Closed, $Log)
function Test-ComputerPort($HostName, $Ports) { if ($Closed -notlike "*port$($Ports[0])*") { $Ports[0] } }
function New-CimSessionOption($Protocol) { $Protocol }
function New-CimSession($ComputerName, $OperationTimeoutSec, $SessionOption, $ErrorAction) { $kind = if ($SessionOption) { 'DCOM' } else { 'WinRM' }; $Log.Add("open $kind"); $kind }
function Get-CimInstance($CimSession, $ClassName, $OperationTimeoutSec, $ErrorAction) { if ($Closed -like "*read$CimSession*") { throw "no $CimSession" }; "system $CimSession" }
function Remove-CimSession($CimSession, $ErrorAction) { $Log.Add("close $CimSession") }
'@
            $script:Log = [System.Collections.Generic.List[string]]::new()
            $text = "$commands`n$Stub`n& {`n$($script:CheckScript)`n} `$HostName ''"
            Invoke-InRunspace $text @{ HostName = $HostName; FakeModule = ''; Closed = $Closed; Log = $script:Log }
        }
    }

    It 'Gives a session of the fake AD that another runspace reads' {
        $answer = Invoke-InRunspace $script:CheckScript @{ HostName = 'ord-01.demo.local'; FakeModule = $script:FakeModulePath }
        $answer.State | Should -Be 'Ready'
        $answer.Connection.Protocol | Should -Be $answer.Protocol
        $answer.Connection.System.Caption | Should -Not -BeNullOrEmpty
        $read = 'param($Module, $Session) Import-Module $Module; Get-CimInstance -CimSession $Session -ClassName Win32_OperatingSystem -ErrorAction Stop'
        (Invoke-InRunspace $read @{ Module = $script:FakeModulePath; Session = $answer.Connection.Session }).Caption | Should -Be $answer.Connection.System.Caption
    }

    It 'Gives a session of Windows that outlives its runspace (this computer only)' {
        $session = (Invoke-InRunspace '@{ Session = New-CimSession -ErrorAction Stop }' @{}).Session
        $read = 'param($Session) (Get-CimInstance -CimSession $Session -ClassName Win32_OperatingSystem -ErrorAction Stop).Caption'
        Invoke-InRunspace $read @{ Session = $session } | Should -Not -BeNullOrEmpty
        . ([scriptblock]::Create((Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')).Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Close-SpecsCheckSession' }, $true).Extent.Text))
        Close-SpecsCheckSession @([pscustomobject]@{ State = 'Ready'; Connection = @{ Session = $session } })
        Wait-Closed { try { $null = $session.TestConnection([ref]$null, [ref]$null); $false } catch { $_.Exception.GetBaseException() -is [System.ObjectDisposedException] } } | Should -BeTrue
    }

    It '<Case>: <State>, <Expected>' -ForEach @(
        @{ Case = 'WinRM reads'; Closed = ''; State = 'Ready'; Protocol = 'WinRM'; Expected = 'open WinRM' }
        @{ Case = 'WinRM refuses, DCOM reads'; Closed = 'readWinRM'; State = 'Ready'; Protocol = 'DCOM'; Expected = 'open WinRM, close WinRM, open DCOM' }
        @{ Case = 'WinRM closed, DCOM reads'; Closed = 'port5985'; State = 'NoWinRM'; Protocol = ''; Expected = 'open DCOM, close DCOM' }
        @{ Case = 'both refuse'; Closed = 'readWinRM readDCOM'; State = 'Failed'; Protocol = ''; Expected = 'open WinRM, close WinRM, open DCOM, close DCOM' }
    ) {
        $answer = Invoke-StubbedCheck '127.0.0.1' $Closed
        $answer.State | Should -Be $State
        $script:Log -join ', ' | Should -Be $Expected
        if (-not $Protocol) { $answer.PSObject.Properties['Connection'] | Should -BeNullOrEmpty; return }
        $answer.Protocol | Should -Be $Protocol
        $answer.Connection.Protocol | Should -Be $Protocol
        $answer.Connection.Session | Should -Be $Protocol
        $answer.Connection.System | Should -Be "system $Protocol"
    }

    It 'Closes its session when it is stopped while it reads' {
        $log = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
        $stubs = @'
param($HostName, $Log)
function Test-ComputerPort($HostName, $Ports) { $Ports[0] }
function New-CimSession { 'session' }
function Get-CimInstance { $null = $Log.Add('read'); Start-Sleep -Seconds 30 }
function Remove-CimSession { $null = $Log.Add('close') }
'@
        $shell = [powershell]::Create([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2())
        try {
            $null = $shell.AddScript("$stubs`n& {`n$($script:CheckScript)`n} `$HostName ''").AddParameters(@{ HostName = '127.0.0.1'; Log = $log })
            $null = $shell.BeginInvoke()
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            while (-not $log.Count -and $watch.Elapsed.TotalSeconds -lt 10) { Start-Sleep -Milliseconds 20 }
            $shell.Stop()
            $log -join ', ' | Should -Be 'read, close'
        }
        finally { $shell.Dispose() }
    }

    It 'Knows a name of the hosts file or of this network (<HostName>), without Windows'' DNS module' -ForEach @(
        @{ HostName = 'localhost' }
        @{ HostName = $env:COMPUTERNAME }
    ) {
        (Invoke-StubbedCheck $HostName '').State | Should -Be 'Ready'
    }

    It 'Says NoDns for a name nobody knows, and asks no port' {
        # .invalid is never registered (RFC 2606).
        (Invoke-StubbedCheck 'repere.invalid' '').State | Should -Be 'NoDns'
        $script:Log.Count | Should -Be 0
        (Invoke-InRunspace $script:CheckScript @{ HostName = 'nobody.demo.local'; FakeModule = $script:FakeModulePath }).State | Should -Be 'NoDns'
    }

    It 'Asks a Resolve-DnsName already loaded first' {
        (Invoke-StubbedCheck 'repere.invalid' '' 'function Resolve-DnsName { }').State | Should -Be 'Ready'
        (Invoke-StubbedCheck 'localhost' '' 'function Resolve-DnsName { throw "unknown" }').State | Should -Be 'NoDns'
    }
}

Describe 'Repère closing puts WinRM back where only its windows used it (ComputerActions.ps1 Exit-WinRMLease)' {
    BeforeAll {
        # ComputerActions.ps1 loads only with the window: the functions and the background script alone, from its source.
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        foreach ($name in 'Get-WinRMExitHost', 'Exit-WinRMLease') {
            $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
        $assignment = $source.Find({
            param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Left.VariablePath.UserPath -eq 'winrmExitScript' }, $true)
        $script:ExitScript = $assignment.Right.Find({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }, $true).ScriptBlock.GetScriptBlock().ToString()
        $script:winrmTimer = [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name Start -Value { } -PassThru | Add-Member -MemberType ScriptMethod -Name Stop -Value { } -PassThru
        $script:fakeADModule = Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'
        function New-TestLease([object[]]$Holders) {
            $lease = @{ Holders = [System.Collections.Generic.List[object]]::new(); Until = (Get-Date).AddHours(4); Title = 'Caractéristiques' }
            foreach ($holder in $Holders) { $lease.Holders.Add($holder) }
            $lease
        }
    }
    BeforeEach {
        $script:WinRMLeases = @{}
        $script:WinRMRestoring = @{}
        $script:winrmExitScript = $script:ExitScript
    }

    It 'Puts it back where only a window used it, a terminal had exited, or putting it back was under way; not under an open terminal' {
        # A terminal that exited, which the timer hadn't let go yet.
        $exited = [System.Diagnostics.Process]::Start([System.Diagnostics.ProcessStartInfo]@{ FileName = 'cmd.exe'; Arguments = '/c exit'; CreateNoWindow = $true; UseShellExecute = $false })
        $exited.WaitForExit()
        $script:WinRMLeases['ord-04.demo.local'] = New-TestLease @([pscustomobject]@{ Closed = $false })
        $script:WinRMLeases['ord-05.demo.local'] = New-TestLease @((Get-Process -Id $PID), [pscustomobject]@{ Closed = $false })
        $script:WinRMLeases['ord-07.demo.local'] = New-TestLease @($exited)
        $script:WinRMRestoring['ord-08.demo.local'] = @{ Terminal = $null; Specs = $null }
        @(Get-WinRMExitHost | Sort-Object) | Should -Be 'ord-04.demo.local', 'ord-07.demo.local', 'ord-08.demo.local'
    }

    It 'Starts the task that puts it back on the computer, which ends on its own' {
        $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
        Clear-FakeADLog
        $script:WinRMLeases['ord-04.demo.local'] = New-TestLease @([pscustomobject]@{ Closed = $false })
        Exit-WinRMLease -Seconds 60
        Get-TaskCall | Should -Be "Start-ScheduledTask $script:Rule"
        Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
    }

    It 'Waits no more than its few seconds for a computer that does not answer' {
        # Each one slower than the time given, and over soon after, on its own.
        $script:winrmExitScript = 'Start-Sleep -Seconds 4'
        $script:WinRMLeases['ord-04.demo.local'] = New-TestLease @()
        $script:WinRMLeases['ord-05.demo.local'] = New-TestLease @()
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Exit-WinRMLease -Seconds 1
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 3
    }

    It 'Starts nothing when Repère turned WinRM on nowhere, or only under an open terminal' {
        # What would run notes itself in the process.
        [System.AppDomain]::CurrentDomain.SetData('Repere.ExitTest', $null)
        $script:winrmExitScript = "[System.AppDomain]::CurrentDomain.SetData('Repere.ExitTest', 'started')"
        Exit-WinRMLease -Seconds 5
        $script:WinRMLeases['ord-05.demo.local'] = New-TestLease @(Get-Process -Id $PID)
        Exit-WinRMLease -Seconds 5
        [System.AppDomain]::CurrentDomain.GetData('Repere.ExitTest') | Should -BeNullOrEmpty
    }

    It 'Is wired in the main window''s Closing' {
        $main = Get-RepereScriptAst $script:RepereMainScript
        $closing = $main.FindAll({
            param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($node.Expression)" -eq '$win' -and "$($node.Member)" -eq 'Add_Closing' }, $true)
        @($closing | Where-Object { $_.Arguments[0].Extent.Text -match '\bExit-WinRMLease\b' }) | Should -HaveCount 1
    }
}

Describe 'Get-SpecsCheckWhy: why the computer wasn''t read, over SCCM''s inventory' {
    BeforeAll {
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-SpecsCheckWhy' }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }

    It 'Says <Why> when <Case>' -ForEach @(
        @{ Case = 'it is off'; Answer = @{ State = 'Offline'; Ping = $false }; Failure = ''; Why = 'ne répond pas' }
        @{ Case = 'it is not in the DNS'; Answer = @{ State = 'NoDns' }; Failure = ''; Why = "n'est pas dans le DNS" }
        @{ Case = 'the check ran out of time'; Answer = $null; Failure = 'pas de réponse après 30 secondes (ordinateur éteint ou injoignable ?)'; Why = "n'a pas répondu à temps" }
        @{ Case = 'the check failed otherwise'; Answer = $null; Failure = 'Boom'; Why = 'ne peut pas être lu' }
        @{ Case = 'the check failed, access denied'; Answer = $null; Failure = 'Accès refusé. (0x80070005)'; Why = 'ne peut pas être lu : accès refusé' }
        @{ Case = 'access is denied'; Answer = @{ State = 'Failed'; Causes = @([System.UnauthorizedAccessException]::new('Access is denied.')) }; Failure = ''; Why = 'ne peut pas être lu : accès refusé' }
        @{ Case = 'access is denied, by the text alone'; Answer = @{ State = 'Failed'; WinRMError = $null; DcomError = 'Access is denied.' }; Failure = ''; Why = 'ne peut pas être lu : accès refusé' }
        @{ Case = 'it fails otherwise'; Answer = @{ State = 'Failed'; Causes = @([System.Exception]::new('Other')) }; Failure = ''; Why = 'ne peut pas être lu' }
        @{ Case = 'another computer answered to the name'; Answer = @{ State = 'Failed'; Causes = @([System.Runtime.InteropServices.COMException]::new('Der Zielprinzipalname ist falsch.', 0x80090322)) }; Failure = ''; Why = 'ne peut pas être lu : son adresse dans le DNS est sans doute périmée' }
    ) {
        $given = if ($Answer) { [pscustomobject]$Answer }
        Get-SpecsCheckWhy $given $Failure | Should -BeExactly $Why
    }
}

Describe 'Get-SpecsReadWhy: why the window''s reading didn''t reach the computer, and whether it answered' {
    It 'Says <Why> when <Case>' -ForEach @(
        @{ Case = 'it is not in the DNS'; Message = "Impossible de joindre ord-03.demo.local : nom 'ord-03.demo.local' introuvable dans le DNS."; Why = "n'est pas dans le DNS"; Reached = $false }
        @{ Case = 'it is off'; Message = "Impossible de joindre ord-06.demo.local : l'ordinateur semble hors ligne (pas de réponse au ping). WinRM : le port 5985 ne répond pas | DCOM : The RPC server is unavailable."; Why = 'ne répond pas'; Reached = $false }
        @{ Case = 'access is denied, ping blocked'; Message = "Impossible de joindre ord-06.demo.local : l'ordinateur semble hors ligne (pas de réponse au ping). WinRM : Access is denied. | DCOM : Access is denied."; Why = 'ne peut pas être lu : accès refusé'; Reached = $true }
        @{ Case = 'access is denied, in French'; Message = "Impossible de joindre ord-06.demo.local : l'ordinateur répond au ping : vérifiez WinRM, le pare-feu et vos droits d'administrateur. WinRM : Accès refusé. | DCOM : Accès refusé."; Why = 'ne peut pas être lu : accès refusé'; Reached = $true }
        @{ Case = 'it answers ping only'; Message = "Impossible de joindre ord-08.demo.local : l'ordinateur répond au ping : vérifiez WinRM, le pare-feu et vos droits d'administrateur. WinRM : le port 5985 ne répond pas | DCOM : The RPC server is unavailable."; Why = 'ne peut pas être lu'; Reached = $true }
    ) {
        $said = Get-SpecsReadWhy $Message
        $said.Why | Should -BeExactly $Why
        $said.Reached | Should -Be $Reached
    }

    It 'Says access denied by the error''s codes, whatever the language of its message (B27): <Case>' -ForEach @(
        @{ Case = 'ping blocked'; Message = "Impossible de joindre ord-06.demo.local : l'ordinateur semble hors ligne (pas de réponse au ping). WinRM : Zugriff verweigert | DCOM : Zugriff verweigert" }
        @{ Case = 'ping answered'; Message = "Impossible de joindre ord-06.demo.local : l'ordinateur répond au ping : vérifiez WinRM, le pare-feu et vos droits d'administrateur. DCOM : Zugriff verweigert" }
    ) {
        (Get-SpecsReadWhy $Message @()).Why | Should -Not -BeExactly 'ne peut pas être lu : accès refusé'
        $said = Get-SpecsReadWhy $Message @('AccessDenied')
        $said.Why | Should -BeExactly 'ne peut pas être lu : accès refusé'
        $said.Reached | Should -BeTrue
    }

    It 'Takes no other code for access denied, and still reads the text when the codes say nothing of it' {
        $offline = "Impossible de joindre ord-06.demo.local : l'ordinateur semble hors ligne (pas de réponse au ping). WinRM : le port 5985 ne répond pas | DCOM : The RPC server is unavailable."
        (Get-SpecsReadWhy $offline @('RpcUnavailable')).Why | Should -BeExactly 'ne répond pas'
        (Get-SpecsReadWhy "Impossible de joindre ord-06.demo.local : DCOM : Access is denied." @('RpcUnavailable')).Why | Should -BeExactly 'ne peut pas être lu : accès refusé'
    }
}

Describe 'Get-SpecsCheckWarning: what Caractéristiques says when a computer can''t be read' {
    BeforeAll {
        # ComputerActions.ps1 loads only with the window: the function alone, from its source.
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-SpecsCheckWarning' }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }

    It 'Says in a toast that <Case>' -ForEach @(
        @{ Case = 'it is off'; Answer = @{ State = 'Offline'; Ping = $false }; Notice = '✖ ORD-06 : hors ligne (pas de réponse au ping, ni à WinRM ni à DCOM)'; Short = '✖ ORD-06 : hors ligne' }
        @{ Case = 'it is not in the DNS'; Answer = @{ State = 'NoDns' }; Notice = "✖ ORD-06 : introuvable (son nom n'est pas dans le DNS)"; Short = $null }
    ) {
        $warning = Get-SpecsCheckWarning 'ORD-06' ([pscustomobject]$Answer) ''
        $warning.Notice | Should -BeExactly $Notice
        $warning['Short'] | Should -BeExactly $Short
        $warning['Heading'] | Should -BeNullOrEmpty
    }

    It '<Case>' -ForEach @(
        @{ Case = 'access denied over DCOM, WinRM closed'; Answer = @{ State = 'Failed'; WinRMError = $null; DcomError = 'Access is denied.' }
           Heading = 'Impossible de lire ORD-06'; Message = "Accès refusé : il faut être administrateur de l'ordinateur."; Icon = 'lock'
           Details = "WinRM : le port 5985 ne répond pas`nDCOM : Access is denied." }
        @{ Case = 'WinRM and DCOM both fail'; Answer = @{ State = 'Failed'; WinRMError = 'WinRM cannot complete the operation.'; DcomError = 'The RPC server is unavailable.' }
           Heading = 'Impossible de lire ORD-06'; Message = 'La connexion a échoué, par WinRM comme par DCOM.'; Icon = 'info'
           Details = "WinRM : WinRM cannot complete the operation.`nDCOM : The RPC server is unavailable." }
        @{ Case = 'WinRM closed, DCOM fails'; Answer = @{ State = 'Failed'; WinRMError = $null; DcomError = 'The RPC server is unavailable.' }
           Heading = 'Impossible de lire ORD-06'; Message = 'WinRM est fermé, et la connexion par DCOM a échoué.'; Icon = 'info'
           Details = "WinRM : le port 5985 ne répond pas`nDCOM : The RPC server is unavailable." }
    ) {
        $warning = Get-SpecsCheckWarning 'ORD-06' ([pscustomobject]$Answer) ''
        $warning.Heading | Should -BeExactly $Heading
        $warning.Message | Should -BeExactly $Message
        $warning.Icon | Should -BeExactly $Icon
        if ($Details) { $warning['Details'] | Should -BeExactly $Details } else { $warning['Details'] | Should -BeNullOrEmpty }
    }

    It 'Says in a toast that it timed out after 30 s, and shows any other error as Windows'' message' {
        $timedOut = Get-SpecsCheckWarning 'ORD-06' $null 'pas de réponse après 30 secondes (ordinateur éteint ou injoignable ?)'
        $timedOut.Notice | Should -BeExactly '✖ ORD-06 : pas de réponse après 30 secondes (ordinateur éteint ou injoignable ?)'
        $other = Get-SpecsCheckWarning 'ORD-06' $null 'Boom'
        $other.Message | Should -BeExactly "La vérification n'a pas abouti."
        $other.Details | Should -BeExactly 'Boom'
    }

    It 'Says nothing when the computer can be read, only needs WinRM turned on, or answers ping only (<Case>)' -ForEach @(
        @{ Case = 'Ready'; Answer = @{ State = 'Ready' } }
        @{ Case = 'NoWinRM'; Answer = @{ State = 'NoWinRM' } }
        @{ Case = 'ping only'; Answer = @{ State = 'Offline'; Ping = $true } }
    ) {
        Get-SpecsCheckWarning 'ORD-06' ([pscustomobject]$Answer) '' | Should -BeNullOrEmpty
    }
}

Describe 'Request-TemporaryWinRM: Lire depuis SCCM, beside Activer WinRM and Lire par DCOM, for Caractéristiques with a site' {
    BeforeAll {
        # ComputerActions.ps1 loads only with the window: the function alone, from its source. The dialog and the window
        # stand in, noting what they were given.
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Request-TemporaryWinRM' }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
        function Show-Dialog {
            param([string]$Title, [string]$Message, [string]$Heading, [string]$Icon, [string]$Tone, [string]$OkText, [scriptblock]$OnOk,
                  [string]$AltText, [scriptblock]$OnAlt, [string]$OtherText, [scriptblock]$OnOther, [hashtable]$State)
            $script:Dialog = [hashtable]::new($PSBoundParameters)
        }
        function Open-SpecsWindow($Computer, $SccmRead, [string]$Why, [string]$Failure, [switch]$FromSccm) {
            $script:Opened = @{ Computer = $Computer.ComputerName; Why = $Why; Failure = $Failure; FromSccm = [bool]$FromSccm }
        }
        $script:Computer = [pscustomobject]@{ ComputerName = 'ORD-04'; HostName = 'ord-04.demo.local' }
        $script:Message = "Repère peut l'activer pour cette lecture. Il est remis comme avant à la fermeture de la fenêtre."
    }
    BeforeEach {
        $script:Dialog = $script:Opened = $null
        $script:WinRMLeases = @{}
    }

    It 'Forgets that Repère had turned WinRM on there: closing the terminal left open must not put it back while it is turned on again' {
        $script:WinRMLeases['ord-04.demo.local'] = @{ Holders = @('a terminal left open') }
        $script:WinRMLeases['ord-05.demo.local'] = @{ Holders = @('another computer''s') }
        Request-TemporaryWinRM $script:Computer 'PowerShell à distance' $script:Message 'terminal' 4 'Terminal'
        $script:WinRMLeases.Keys | Should -Be 'ord-05.demo.local'
    }

    It 'Offers it with its line, and opens the window on SCCM''s inventory, saying why after the name' {
        Request-TemporaryWinRM $script:Computer 'Caractéristiques' $script:Message 'cpu' 4 'Specs' 'Lire par DCOM' -SccmWhy "n'a pas été lu : WinRM n'y est pas activé"
        $script:Dialog.OkText | Should -BeExactly 'Activer WinRM'
        $script:Dialog.AltText | Should -BeExactly 'Lire par DCOM'
        $script:Dialog.OtherText | Should -BeExactly 'Lire depuis SCCM'
        $script:Dialog.Message | Should -BeExactly "$($script:Message) Lire depuis SCCM montre son dernier inventaire, sans contacter l'ordinateur."
        & $script:Dialog.OnOther $script:Dialog.State
        $script:Opened.Computer | Should -BeExactly 'ORD-04'
        $script:Opened.FromSccm | Should -BeTrue
        $script:Opened.Why | Should -BeExactly "n'a pas été lu : WinRM n'y est pas activé"
        # When SCCM has nothing either, the window's failure says it as the prompt did.
        $script:Opened.Failure | Should -BeExactly "WinRM n'est pas activé sur ORD-04"
    }

    It 'Says it under the heading given (a computer that answers ping only)' {
        Request-TemporaryWinRM $script:Computer 'Caractéristiques' 'Ni WinRM ni DCOM…' 'cpu' 4 'Specs' 'Lire par DCOM' -Heading 'ORD-04 répond au ping, mais pas à Repère' -SccmWhy 'répond au ping, mais pas à Repère'
        & $script:Dialog.OnOther $script:Dialog.State
        $script:Opened.Why | Should -BeExactly 'répond au ping, mais pas à Repère'
        $script:Opened.Failure | Should -BeExactly 'ORD-04 répond au ping, mais pas à Repère'
    }

    It 'Isn''t offered without a site, nor for PowerShell à distance' {
        Request-TemporaryWinRM $script:Computer 'Caractéristiques' $script:Message 'cpu' 4 'Specs' 'Lire par DCOM'
        $script:Dialog.ContainsKey('OtherText') | Should -BeFalse
        $script:Dialog.ContainsKey('OnOther') | Should -BeFalse
        $script:Dialog.Message | Should -BeExactly $script:Message
        Request-TemporaryWinRM $script:Computer 'PowerShell à distance' 'Repère peut l''activer pour cette session.' 'terminal' 4 'Terminal'
        $script:Dialog.ContainsKey('OtherText') | Should -BeFalse
    }
}

Describe 'Test-RemoteUnreachable: the failures said in a toast rather than a report' {
    BeforeAll {
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-RemoteUnreachable' }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }

    It '<Failure> → <Expected>' -ForEach @(
        @{ Failure = "WinRM : WinRM ne peut pas terminer l'opération. | DCOM : Le serveur RPC n'est pas disponible."; Expected = $true }
        @{ Failure = 'The RPC server is unavailable. (Exception from HRESULT: 0x800706BA)'; Expected = $true }
        @{ Failure = 'pas de réponse après 300 secondes (ordinateur éteint ou injoignable ?)'; Expected = $true }
        @{ Failure = "Accès refusé. | DCOM : Le serveur RPC n'est pas disponible."; Expected = $false }
        @{ Failure = 'WinRM cannot process the request: Kerberos authentication failed.'; Expected = $false }
        @{ Failure = 'Boom'; Expected = $false }
    ) {
        Test-RemoteUnreachable $Failure | Should -Be $Expected
    }
}

Describe 'Get-RemoteFailureReason: « injoignable » only when Windows says the computer was not reached' {
    BeforeAll {
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-RemoteFailureReason' }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }

    It '<Failure>' -ForEach @(
        @{ Failure = 'WinRM : WinRM cannot complete the operation. | DCOM : The RPC server is unavailable.'; Expected = 'ordinateur injoignable (WinRM : WinRM cannot complete the operation. | DCOM : The RPC server is unavailable.)' }
        @{ Failure = "DCOM : Le serveur RPC n'est pas disponible."; Expected = "ordinateur injoignable (DCOM : Le serveur RPC n'est pas disponible.)" }
        @{ Failure = 'The client cannot connect to the destination specified in the request. (0x80338012)'; Expected = 'ordinateur injoignable (The client cannot connect to the destination specified in the request. (0x80338012))' }
        @{ Failure = 'The WS-Management service cannot process the request.'; Expected = 'ordinateur injoignable (The WS-Management service cannot process the request.)' }
        @{ Failure = 'DCOM : Access is denied.'; Expected = "accès refusé (il faut être administrateur de l'ordinateur)" }
        # Repère's own messages, about a computer it reached.
        @{ Failure = "WinRM n'a pas pu être activé (code 1)"; Expected = "WinRM n'a pas pu être activé (code 1)" }
        @{ Failure = "la tâche Repere-WinRM-technicien n'a pas fini après 30 secondes"; Expected = "la tâche Repere-WinRM-technicien n'a pas fini après 30 secondes" }
        @{ Failure = "la règle de pare-feu Repere-WinRM-technicien n'a pas pu être supprimée"; Expected = "la règle de pare-feu Repere-WinRM-technicien n'a pas pu être supprimée" }
        @{ Failure = 'WinRM a été activé mais ne répond pas : un autre pare-feu bloque sans doute le port 5985.'; Expected = 'WinRM a été activé mais ne répond pas : un autre pare-feu bloque sans doute le port 5985.' }
    ) {
        Get-RemoteFailureReason $Failure | Should -BeExactly $Expected
    }
}

Describe 'Get-ErrorKind: an error known by its codes, whatever Windows'' language' {
    BeforeAll {
        # Windows' errors in German: neither the French nor the English text Repère used to match.
        function New-CimError([string]$Message, [int64]$Code) {
            # A CimException as CIM gives one, its code in its error data.
            $data = CimCmdlets\New-CimInstance -ClassName MSFT_WmiError -Namespace root/cimv2 -ClientOnly -Property @{
                error_Code = [uint32]$Code; Message = $Message; MessageID = 'HRESULT 0x{0:x8}' -f $Code; CIMStatusCode = [uint32]1
            }
            [Microsoft.Management.Infrastructure.CimException]::new($data)
        }
        function New-RemotingError([string]$Message, [int]$Code) {
            $failure = [System.Management.Automation.Remoting.PSRemotingTransportException]::new($Message)
            $failure.ErrorCode = $Code
            $failure
        }
    }

    It '<Case>: <Expected>' -ForEach @(
        @{ Case = 'UnauthorizedAccessException'; Failure = { [System.UnauthorizedAccessException]::new('Zugriff verweigert') }; Expected = 'AccessDenied' }
        @{ Case = 'Win32 code 5'; Failure = { [System.ComponentModel.Win32Exception]::new(5, 'Zugriff verweigert') }; Expected = 'AccessDenied' }
        @{ Case = 'HRESULT 0x80070005'; Failure = { [System.Runtime.InteropServices.COMException]::new('Zugriff verweigert', 0x80070005) }; Expected = 'AccessDenied' }
        @{ Case = 'WinRM''s access denied'; Failure = { New-RemotingError 'Verbindung mit dem Remoteserver fehlgeschlagen: Zugriff verweigert' 5 }; Expected = 'AccessDenied' }
        @{ Case = 'HRESULT 0x800706BA'; Failure = { [System.Runtime.InteropServices.COMException]::new('Der RPC-Server ist nicht verfügbar.', 0x800706BA) }; Expected = 'RpcUnavailable' }
        @{ Case = 'Win32 code 1722'; Failure = { [System.ComponentModel.Win32Exception]::new(1722, 'Der RPC-Server ist nicht verfügbar.') }; Expected = 'RpcUnavailable' }
        @{ Case = 'CIM over DCOM'; Failure = { New-CimError 'Der RPC-Server ist nicht verfügbar.' 0x800706BAL }; Expected = 'RpcUnavailable' }
        @{ Case = 'CIM over WinRM'; Failure = { New-CimError 'Der Client kann keine Verbindung mit dem in der Anforderung angegebenen Ziel herstellen.' 0x80338012L }; Expected = 'WinRMUnreachable' }
        @{ Case = 'PowerShell''s remoting'; Failure = { New-RemotingError 'Der Client kann keine Verbindung herstellen.' 0x80338012 }; Expected = 'WinRMUnreachable' }
        @{ Case = 'WMI''s invalid namespace'; Failure = { [System.Runtime.InteropServices.COMException]::new('Ungültiger Namespace', 0x8004100E) }; Expected = 'InvalidNamespace' }
        @{ Case = 'SEC_E_WRONG_PRINCIPAL, as an HRESULT'; Failure = { [System.Runtime.InteropServices.COMException]::new('Der Zielprinzipalname ist falsch.', 0x80090322) }; Expected = 'WrongPrincipal' }
        @{ Case = 'SEC_E_WRONG_PRINCIPAL, in WinRM''s message only'; Failure = { New-CimError 'Der Client kann die Anforderung nicht verarbeiten. Der folgende Fehler mit dem Fehlercode 0x80090322 ist aufgetreten.' 0x803381E3L }; Expected = 'WrongPrincipal' }
        @{ Case = 'the FullyQualifiedErrorId of a CIM error'; Failure = { [System.Management.Automation.ErrorRecord]::new([System.Exception]::new('Der RPC-Server ist nicht verfügbar.'), 'HRESULT 0x800706ba,Microsoft.Management.Infrastructure.CimCmdlets.NewCimSessionCommand', 'ConnectionError', $null) }; Expected = 'RpcUnavailable' }
        @{ Case = 'wrapped in another exception'; Failure = { [System.Exception]::new('Fehler', [System.UnauthorizedAccessException]::new('Zugriff verweigert')) }; Expected = 'AccessDenied' }
    ) {
        Get-ErrorKind (& $Failure) | Should -Be $Expected
    }

    It 'Knows a CimException''s access denied by its StatusCode, which a CIM error made from its error instance has alone (B27)' {
        $data = CimCmdlets\New-CimInstance -ClassName MSFT_WmiError -Namespace root/cimv2 -ClientOnly -Property @{ Message = 'Zugriff verweigert'; CIMStatusCode = [uint32]2 }
        $failure = [Microsoft.Management.Infrastructure.CimException]::new($data)
        "$($failure.NativeErrorCode)" | Should -Not -Be 'AccessDenied'
        Get-ErrorKind $failure | Should -Be 'AccessDenied'
        # Another status (1: failed) is no access denied.
        Get-ErrorKind (New-CimError 'Fehler' 0) | Should -BeNullOrEmpty
    }

    It 'Knows nothing of a text, nor of an error without a code it knows, whatever its words' {
        Get-ErrorKind 'Access is denied' | Should -BeNullOrEmpty
        Get-ErrorKind ([System.Exception]::new('Accès refusé')) | Should -BeNullOrEmpty
        Get-ErrorKind ([System.ComponentModel.Win32Exception]::new(2, 'Das System kann die angegebene Datei nicht finden.')) | Should -BeNullOrEmpty
        Get-ErrorKind $null | Should -BeNullOrEmpty
    }

    It 'Finds the codes of an error thrown on another runspace, through what PowerShell wraps it in' {
        $shell = [powershell]::Create()
        $null = $shell.AddScript({ $ErrorActionPreference = 'Stop'; throw [System.Runtime.InteropServices.COMException]::new('Der RPC-Server ist nicht verfügbar.', 0x800706BA) })
        try { $null = $shell.Invoke(); $kinds = 'no error' }
        catch { $kinds = @(Get-ErrorKind $_) }
        finally { $shell.Dispose() }
        $kinds | Should -Be 'RpcUnavailable'
    }

    It 'Finds every cause Repère joined into one message' {
        $failure = [System.Exception]::new('WinRM : Zugriff verweigert | DCOM : Der RPC-Server ist nicht verfügbar.', [System.ComponentModel.Win32Exception]::new(1722))
        $failure.Data['Repere.Causes'] = @([System.UnauthorizedAccessException]::new('Zugriff verweigert'), $null)
        @(Get-ErrorKind $failure) | Sort-Object | Should -Be 'AccessDenied', 'RpcUnavailable'
    }

    It 'Keeps the kinds with the message as Add-ErrorKind gives it, and the text as it is' {
        $failure = Add-ErrorKind 'Der RPC-Server ist nicht verfügbar.' ([System.ComponentModel.Win32Exception]::new(1722))
        "$failure" | Should -BeExactly 'Der RPC-Server ist nicht verfügbar.'
        Get-ErrorKind $failure | Should -Be 'RpcUnavailable'
        $plain = Add-ErrorKind 'Boom' ([System.Exception]::new('Boom'))
        $plain | Should -BeOfType [string]
        $plain.PSObject.Properties['ErrorKind'] | Should -BeNullOrEmpty
    }

    It 'Gets them from the fake computers'' errors, as from a real one''s: <Case>' -ForEach @(
        @{ Case = 'neither WinRM nor DCOM answers'; Expected = 'RpcUnavailable' }
    ) {
        try { $null = New-RemoteCimSession 'ord-06.demo.local'; $caught = $null }
        catch { $caught = $_ }
        $caught.Exception.Message | Should -BeLike 'WinRM : WinRM cannot complete the operation.* | DCOM : The RPC server is unavailable.'
        Get-ErrorKind $caught | Should -Be $Expected
    }

    Context 'In what the remote actions say' {
        BeforeAll {
            $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
            foreach ($name in 'Test-RemoteUnreachable', 'Get-RemoteFailureReason', 'Get-SpecsCheckWarning') {
                $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
                . ([scriptblock]::Create($definition.Extent.Text))
            }
            $script:Rpc = Add-ErrorKind 'DCOM : Der RPC-Server ist nicht verfügbar.' ([System.ComponentModel.Win32Exception]::new(1722))
            $script:Denied = Add-ErrorKind 'DCOM : Zugriff verweigert' ([System.UnauthorizedAccessException]::new('Zugriff verweigert'))
            $script:WinRM = Add-ErrorKind 'Der Client kann keine Verbindung herstellen.' (New-RemotingError 'Der Client kann keine Verbindung herstellen.' 0x80338012)
            $both = [System.Exception]::new('WinRM : Zugriff verweigert | DCOM : Der RPC-Server ist nicht verfügbar.', [System.ComponentModel.Win32Exception]::new(1722))
            $both.Data['Repere.Causes'] = @([System.UnauthorizedAccessException]::new('Zugriff verweigert'))
            $script:Both = Add-ErrorKind $both.Message $both
            $script:Wrong = Add-ErrorKind 'Der Zielprinzipalname ist falsch.' ([System.Runtime.InteropServices.COMException]::new('Der Zielprinzipalname ist falsch.', 0x80090322))
            $wrongAndRpc = [System.Exception]::new('WinRM : Der Zielprinzipalname ist falsch. | DCOM : Der RPC-Server ist nicht verfügbar.', [System.ComponentModel.Win32Exception]::new(1722))
            $wrongAndRpc.Data['Repere.Causes'] = @([System.Runtime.InteropServices.COMException]::new('Der Zielprinzipalname ist falsch.', 0x80090322))
            $script:WrongAndRpc = Add-ErrorKind $wrongAndRpc.Message $wrongAndRpc
            $script:Namespace = Add-ErrorKind 'Ungültiger Namespace' ([System.Runtime.InteropServices.COMException]::new('Ungültiger Namespace', 0x8004100E))
        }

        It 'Says in a toast a computer that does not answer RPC, and only that' {
            Test-RemoteUnreachable $Rpc | Should -BeTrue
            Test-RemoteUnreachable $Denied | Should -BeFalse
            Test-RemoteUnreachable $WinRM | Should -BeFalse
            Test-RemoteUnreachable $Both | Should -BeFalse
            Test-RemoteUnreachable $Namespace | Should -BeFalse
            Test-RemoteUnreachable $script:Wrong | Should -BeFalse
            Test-RemoteUnreachable $script:WrongAndRpc | Should -BeFalse
        }

        It 'Says why in French: <Case>' -ForEach @(
            @{ Case = 'RPC'; Name = 'Rpc'; Expected = 'ordinateur injoignable (DCOM : Der RPC-Server ist nicht verfügbar.)' }
            @{ Case = 'access denied'; Name = 'Denied'; Expected = "accès refusé (il faut être administrateur de l'ordinateur)" }
            @{ Case = 'WinRM'; Name = 'WinRM'; Expected = 'ordinateur injoignable (Der Client kann keine Verbindung herstellen.)' }
            @{ Case = 'access denied over WinRM, RPC over DCOM'; Name = 'Both'; Expected = "accès refusé (il faut être administrateur de l'ordinateur)" }
            @{ Case = 'another code'; Name = 'Namespace'; Expected = 'Ungültiger Namespace' }
            @{ Case = 'another computer answered to the name'; Name = 'Wrong'; Expected = 'un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée (Der Zielprinzipalname ist falsch.)' }
            @{ Case = 'another computer answered over WinRM, RPC over DCOM'; Name = 'WrongAndRpc'; Expected = 'un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée (WinRM : Der Zielprinzipalname ist falsch. | DCOM : Der RPC-Server ist nicht verfügbar.)' }
        ) {
            Get-RemoteFailureReason (Get-Variable -Scope Script -Name $Name -ValueOnly) | Should -BeExactly $Expected
        }

        It 'Says Caractéristiques'' access denied by the errors'' codes: <Case>' -ForEach @(
            @{ Case = 'denied over DCOM'; Dcom = { [System.ComponentModel.Win32Exception]::new(5, 'Zugriff verweigert') }; Message = "Accès refusé : il faut être administrateur de l'ordinateur."; Icon = 'lock' }
            @{ Case = 'RPC over DCOM'; Dcom = { [System.ComponentModel.Win32Exception]::new(1722, 'Der RPC-Server ist nicht verfügbar.') }; Message = 'WinRM est fermé, et la connexion par DCOM a échoué.'; Icon = 'info' }
            @{ Case = 'the wrong principal over DCOM (a stale DNS record)'; Dcom = { [System.Runtime.InteropServices.COMException]::new('Der Zielprinzipalname ist falsch.', 0x80090322) }; Message = 'Un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée.'; Icon = 'info' }
        ) {
            $cause = & $Dcom
            $answer = [pscustomobject]@{ State = 'Failed'; WinRMError = $null; DcomError = $cause.Message; Causes = @($null, $cause) }
            $warning = Get-SpecsCheckWarning 'ORD-06' $answer ''
            $warning.Message | Should -BeExactly $Message
            $warning.Icon | Should -BeExactly $Icon
            $warning.Details | Should -BeExactly "WinRM : le port 5985 ne répond pas`nDCOM : $($cause.Message)"
        }
    }
}
Describe 'Get-SessionQueryProblem: why quser listed no session, by the codes in its text' {
    It '<Case>' -ForEach @(
        @{ Case = 'access denied, in German'; Text = "Fehler 0x00000005 beim Aufzählen der Sitzungsnamen`nFehler [5]:Zugriff verweigert"; Problem = $true; Message = "Accès refusé : il faut être administrateur de l'ordinateur." }
        @{ Case = 'RPC, in German'; Text = "Fehler 0x000006BA beim Aufzählen der Sitzungsnamen`nFehler [1722]:Der Server ist nicht verfügbar."; Problem = $true; Message = "L'ordinateur ne répond pas : il est éteint ou injoignable, ou il refuse les requêtes de sessions à distance (AllowRemoteRPC à 0, ou pare-feu)." }
        @{ Case = 'RPC, in French'; Text = "Erreur 0x000006BA lors de l'énumération des noms de sessions`nErreur [1722]:Le serveur RPC n'est pas disponible."; Problem = $true; Message = "L'ordinateur ne répond pas : il est éteint ou injoignable, ou il refuse les requêtes de sessions à distance (AllowRemoteRPC à 0, ou pare-feu)." }
        # quser gives no code when nobody is logged on: its text, in English or French.
        @{ Case = 'nobody, in English'; Text = 'No User exists for *'; Problem = $false; Message = "Personne n'a de session ouverte sur cet ordinateur." }
        @{ Case = 'nobody, in French'; Text = 'Aucun utilisateur pour *'; Problem = $false; Message = "Personne n'a de session ouverte sur cet ordinateur." }
        @{ Case = 'anything else'; Text = 'Etwas ist schiefgelaufen'; Problem = $true; Message = 'Les sessions ouvertes sur cet ordinateur n''ont pas pu être lues.' }
    ) {
        $reason = Get-SessionQueryProblem $Text
        $reason.Problem | Should -Be $Problem
        $reason.Message | Should -BeExactly $Message
    }
}
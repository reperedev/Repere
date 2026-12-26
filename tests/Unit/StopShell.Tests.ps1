# Stop-Shell (StopShell.ps1), on real runspaces: it doesn't wait, and the error that ends the process with BeginStop
# stays in its task. The moment that error needs is too short to hit, so it's made: the running command's token is
# disposed first, as PowerShell does when the command ends.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')

    function Start-TestShell([string]$Script) {
        $shell = [powershell]::Create([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2())
        $null = $shell.AddScript($Script)
        @{ Shell = $shell; Handle = $shell.BeginInvoke() }
    }
    function Get-HiddenMember($Object, [string]$Name) {
        $flags = [System.Reflection.BindingFlags]'Instance, NonPublic, Public'
        for ($type = $Object.GetType(); $type; $type = $type.BaseType) {
            $member = @($type.GetField($Name, $flags); $type.GetProperty($Name, $flags)) | Where-Object { $_ } | Select-Object -First 1
            if ($member) { return , $member.GetValue($Object) }
        }
        throw "PowerShell has no $Name any more: this test needs another way to make the error."
    }
}

Describe 'Stop-Shell' {
    It 'Stops a script without waiting for it' {
        # Its end takes 1 s.
        $run = Start-TestShell 'try { Start-Sleep -Seconds 60 } finally { [System.Threading.Thread]::Sleep(1000) }'
        Start-Sleep -Milliseconds 500
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        Stop-Shell $run.Shell
        $watch.ElapsedMilliseconds | Should -BeLessThan 700
        $run.Handle.IsCompleted | Should -BeFalse
        $run.Handle.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
        "$($run.Shell.InvocationStateInfo.State)" | Should -BeExactly 'Stopped'
        $run.Shell.Dispose()
    }

    It 'Leaves the process alive when the command ends as it is stopped, and the script still ends' {
        # In a process of its own: with BeginStop, it would take the tests with it.
        $file = Join-Path $TestDrive 'Stop.ps1'
        $body = @(
            "function Get-HiddenMember {${function:Get-HiddenMember}}"
            "function Start-TestShell {${function:Start-TestShell}}"
            "function Stop-Shell {${function:Stop-Shell}}"
            {
                $run = Start-TestShell 'Start-Sleep -Milliseconds 1500; while ($true) { $null = 1 | Write-Output }'
                Start-Sleep -Milliseconds 700
                $pipeline = Get-HiddenMember (Get-HiddenMember $run.Shell '_worker') 'CurrentlyRunningPipeline'
                $commands = Get-HiddenMember (Get-HiddenMember $pipeline 'Stopper') '_stack'
                (Get-HiddenMember $commands.Peek() '_pipelineStopTokenSource').Dispose()
                Stop-Shell $run.Shell
                "ended: $($run.Handle.AsyncWaitHandle.WaitOne(10000))"
                Start-Sleep -Milliseconds 300
                'alive'
            }.ToString()
        ) -join "`n"
        Set-Content -LiteralPath $file -Value $body -Encoding utf8BOM
        $pwsh = (Get-Process -Id $PID).Path
        @(& $pwsh -NoProfile -File $file 2>&1) -join ', ' | Should -BeExactly 'ended: True, alive'
        $LASTEXITCODE | Should -Be 0
    }
}

# Forcer les stratégies and PowerShell à distance on a computer where WinRM doesn't answer, without PsExec: what has to
# run there goes through a scheduled task, created over CIM (WinRM, else DCOM), run as SYSTEM, then deleted. It needs
# being an administrator of the computer. PowerShell à distance turns WinRM on for the technician's session only: the
# service, its HTTP listener, and a firewall rule that lets only this computer's addresses in. Before changing anything,
# it registers on the computer a task that puts back what it changed (Repere-WinRM-<user>, as the rule). Repère runs it
# when nothing there uses WinRM any more; the task also runs on its own after a few hours or when the computer starts,
# should Repère not be there to. It deletes the technician's rule, and puts the service and its listener back only once
# no other Repère rule is left (another technician's session), then deletes itself.

$script:RemoteAccessScript = {
    function New-RemoteCimSession([string]$HostName, [int]$TimeoutSeconds = 15, [switch]$DcomOnly) {
        # WinRM first, then DCOM, which domain computers usually answer without any setup.
        $common = @{ ComputerName = $HostName; OperationTimeoutSec = $TimeoutSeconds; ErrorAction = 'Stop' }
        $wsmanError = $null
        if (-not $DcomOnly) {
            try { return New-CimSession @common }
            catch { $wsmanError = $_ }
        }
        try { New-CimSession @common -SessionOption (New-CimSessionOption -Protocol Dcom) }
        catch {
            # The errors are kept with the message, for their codes (Get-ErrorKind).
            $message = if ($wsmanError) { (Tr 'WinRM : {0} | DCOM : {1}') -f $wsmanError.Exception.Message.Trim(), $_.Exception.Message.Trim() }
                       else { (Tr 'DCOM : {0}') -f $_.Exception.Message.Trim() }
            $failure = [System.Exception]::new($message, $_.Exception)
            $failure.Data['Repere.Causes'] = @($wsmanError, $_)
            throw $failure
        }
    }

    function Test-RemotePort([string]$HostName, [int]$Port, [int]$TimeoutMilliseconds = 2000) {
        # The fake AD answers for its computers.
        if (Get-Command Test-ComputerPort -ErrorAction Ignore) { return [bool](Test-ComputerPort $HostName $Port $TimeoutMilliseconds) }
        $client = [System.Net.Sockets.TcpClient]::new()
        try { $client.ConnectAsync($HostName, $Port).Wait($TimeoutMilliseconds) }
        catch { $false }
        finally { $client.Dispose() }
    }

    function Get-RemoteTaskDescription([string]$What) {
        # Who asked, for whoever finds the task on the computer.
        (Tr 'Repère : {0}, par {1} depuis {2}') -f $What, "$env:USERDOMAIN\$env:USERNAME", $env:COMPUTERNAME
    }

    function New-RemoteTaskSetting([timespan]$TimeLimit) {
        # On battery too: tasks are set not to by default.
        New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit $TimeLimit
    }

    function Invoke-RemoteTask {
        # As SYSTEM, through a task registered for it; returns the command's exit code. Should Repère not get to delete
        # the task, it expires in 30 minutes and Windows deletes it then.
        param($CimSession, [string]$Name, [string]$Execute, [string]$Argument, [string]$Description, [int]$TimeoutSeconds = 150)
        $task = @{ CimSession = $CimSession; TaskName = $Name; TaskPath = '\' }
        $now = Get-Date
        # In the past, by more than the 5 minutes a domain's clocks can differ, so it never starts on its own.
        $trigger = New-ScheduledTaskTrigger -Once -At $now.AddMinutes(-10)
        # InvariantCulture and quoted separators: the Task Scheduler reads it as an XML date, whatever the technician's
        # culture (fi-FI writes 14.30.00, th-TH the year 2569).
        $trigger.EndBoundary = $now.AddMinutes(30).ToUniversalTime().ToString("yyyy-MM-dd'T'HH':'mm':'ss'Z'", [System.Globalization.CultureInfo]::InvariantCulture)
        $settings = New-RemoteTaskSetting (New-TimeSpan -Minutes 5)
        $settings.DeleteExpiredTaskAfter = 'PT0S'
        $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
        $action = New-ScheduledTaskAction -Execute $Execute -Argument $Argument
        $null = Register-ScheduledTask @task -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description $Description -Force -ErrorAction Stop
        $ended = $false
        try {
            Start-ScheduledTask @task -ErrorAction Stop
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            while ($true) {
                Start-Sleep -Milliseconds 500
                $info = Get-ScheduledTaskInfo @task -ErrorAction Stop
                # 0x41301: still running; 0x41303: not started yet.
                if ($info.LastTaskResult -notin 0x41301, 0x41303 -and (Get-ScheduledTask @task -ErrorAction Stop).State -ne 'Running') {
                    $ended = $true
                    return [long]$info.LastTaskResult
                }
                if ($watch.Elapsed.TotalSeconds -ge $TimeoutSeconds) { throw (Tr "la tâche planifiée n'a pas fini après {0} secondes") -f $TimeoutSeconds }
            }
        }
        finally {
            # Stopped first: deleting it may leave it running, and the caller may then put back what it does.
            if (-not $ended) { try { Stop-ScheduledTask @task -ErrorAction Ignore } catch { $null } }
            # Not Unregister-ScheduledTask: it asks for a confirmation unless given -Confirm:$false, which a DCOM
            # session refuses; PowerShell 7.6 and later report that as « The CancellationTokenSource has been disposed
            # », whatever -ErrorAction says (#316). Get-ScheduledTask's name is a pattern (WQL's LIKE, where _ stands
            # for any character): only the task of that very name.
            Get-ScheduledTask @task -ErrorAction Ignore | Where-Object { $_.TaskName -eq $Name -and $_.TaskPath -eq '\' } |
                Remove-CimInstance -CimSession $CimSession -ErrorAction Ignore
        }
    }

    function Invoke-PolicyUpdateTask([string]$HostName) {
        # The exit code is 0 when the policies were applied. /target:computer: otherwise SYSTEM's own user policies
        # would be updated too, for nothing.
        $session = New-RemoteCimSession $HostName
        try {
            Invoke-RemoteTask -CimSession $session -Name "Repere-gpupdate-$([guid]::NewGuid().ToString('N').Substring(0, 8))" -Execute 'gpupdate.exe' `
                -Argument '/target:computer /force /wait:120' -Description (Get-RemoteTaskDescription 'gpupdate')
        }
        finally { Remove-CimSession $session -ErrorAction Ignore }
    }

    function Get-WinRMState($CimSession) {
        # As it is before PowerShell à distance changes it. The listener may be its own or a GPO's.
        $service = Get-CimInstance -CimSession $CimSession -ClassName Win32_Service -Filter "Name = 'WinRM'" -ErrorAction Stop | Select-Object -First 1
        if (-not $service) { throw (Tr "le service WinRM n'existe pas sur cet ordinateur") }
        $hklm = [uint32]2147483650
        $registry = @{ CimSession = $CimSession; Namespace = 'root\cimv2'; ClassName = 'StdRegProv'; ErrorAction = 'Stop' }
        $listeners = Invoke-CimMethod @registry -MethodName EnumKey -Arguments @{ hDefKey = $hklm; sSubKeyName = 'SOFTWARE\Microsoft\Windows\CurrentVersion\WSMAN\Listener' }
        $policy = Invoke-CimMethod @registry -MethodName GetDWORDValue -Arguments @{ hDefKey = $hklm; sSubKeyName = 'SOFTWARE\Policies\Microsoft\Windows\WinRM\Service'; sValueName = 'AllowAutoConfig' }
        $ownListener = $listeners.ReturnValue -eq 0 -and [bool]@($listeners.sNames | Where-Object { $_ -like '*+HTTP' }).Count
        $policyListener = $policy.ReturnValue -eq 0 -and $policy.uValue -eq 1
        [pscustomobject]@{ StartMode = [string]$service.StartMode; Running = $service.State -eq 'Running'; Listener = $ownListener -or $policyListener }
    }

    function Get-WinRMRuleName([string]$User = $env:USERNAME) {
        # One per technician: each one's restore deletes only their own rule. It reaches netsh's and schtasks' command
        # lines unquoted, so anything but ASCII letters, digits, '.', '_' and '-' is replaced.
        'Repere-WinRM-' + ($User -replace '[^A-Za-z0-9._-]', '_')
    }

    function Get-WinRMEnableArgument($State, [string[]]$Addresses, [string]$RuleName = (Get-WinRMRuleName)) {
        # cmd.exe's arguments. Each step only if the one before it worked (&&), so the exit code is the first failure's.
        # Each address is parsed and written back by .NET: nothing else can reach the command line.
        $ips = @(foreach ($text in $Addresses) {
            $ip = $null
            if ([System.Net.IPAddress]::TryParse("$text", [ref]$ip)) { [System.Net.IPAddress]::new($ip.GetAddressBytes()).ToString() }
        }) | Select-Object -Unique
        if (-not @($ips).Count) { throw (Tr 'aucune adresse IP de cet ordinateur à laisser passer') }
        $steps = @(
            if ($State -and $State.StartMode -eq 'Disabled') { 'sc.exe config WinRM start= demand' }
            if ($State -and -not $State.Running) { 'net.exe start WinRM' }
            if ($State -and -not $State.Listener) { 'cscript.exe //nologo %windir%\System32\winrm.vbs create winrm/config/Listener?Address=*+Transport=HTTP' }
            "netsh.exe advfirewall firewall add rule name=$RuleName dir=in action=allow protocol=TCP localport=5985 profile=any remoteip=$($ips -join ',')"
        )
        '/c ' + ($steps -join ' && ')
    }

    function Get-WinRMRestoreArgument($State, [string]$RuleName = (Get-WinRMRuleName)) {
        # cmd.exe's arguments, every step whatever the others do (&). The service and its listener only once findstr
        # finds no Repère rule left: another technician's session may still need them. The listener can only be deleted
        # while the service runs, which it may not as the computer starts. The task deletes itself only once its rule is
        # gone: otherwise it stays, and runs again later.
        $service = @(
            if (-not $State.Listener) { 'net.exe start WinRM', 'cscript.exe //nologo %windir%\System32\winrm.vbs delete winrm/config/Listener?Address=*+Transport=HTTP' }
            if (-not $State.Running) { 'net.exe stop WinRM /y' }
            if ($State.StartMode -eq 'Disabled') { 'sc.exe config WinRM start= disabled' }
        )
        $steps = @(
            "netsh.exe advfirewall firewall delete rule name=$RuleName"
            if ($service) { "(netsh.exe advfirewall firewall show rule name=all | findstr.exe /i /l Repere-WinRM >nul || ($($service -join ' & ')))" }
            "(netsh.exe advfirewall firewall show rule name=$RuleName >nul || schtasks.exe /Delete /TN \$RuleName /F)"
        )
        '/c ' + ($steps -join ' & ')
    }

    function Get-WinRMRestoreState([string]$Argument) {
        # Read back from what a restore task (this version's or an older one's) puts back. Only Disabled matters of the
        # start mode.
        [pscustomobject]@{
            StartMode = if ($Argument -match 'start= disabled') { 'Disabled' } else { 'Manual' }
            Running   = $Argument -notmatch 'net\.exe stop WinRM'
            Listener  = $Argument -notmatch 'winrm\.vbs delete'
        }
    }

    function Test-WinRMRule($CimSession, [string]$Name) {
        # netsh's name is the rule's DisplayName.
        [bool]@(Get-CimInstance -CimSession $CimSession -Namespace 'root\StandardCimv2' -ClassName MSFT_NetFirewallRule -Filter "DisplayName = '$Name'" -ErrorAction Stop).Count
    }

    function Test-WinRMRestoreTask($Task) {
        # Anyone may create a task by such a name in the root folder, and what a standard user's says WinRM was isn't to
        # be believed. Repère's run as a service account (SYSTEM), which only an administrator can register.
        $action = @($Task.Actions)[0]
        $Task.TaskPath -eq '\' -and $Task.Principal -and "$($Task.Principal.LogonType)" -in 'ServiceAccount', '5' -and $action -and
            "$($action.Execute)" -eq 'cmd.exe' -and "$($action.Arguments)".StartsWith("/c netsh.exe advfirewall firewall delete rule name=$($Task.TaskName) ")
    }

    function Get-WinRMRestoreTask($CimSession, [string]$Name) {
        # A standard user's task by that name is left out, and Repère registers its own over it. Get-ScheduledTask's
        # name is a pattern: that very name.
        Get-ScheduledTask -CimSession $CimSession -TaskName $Name -TaskPath '\' -ErrorAction Ignore |
            Where-Object { $_.TaskName -eq $Name -and (Test-WinRMRestoreTask $_) } | Select-Object -First 1
    }

    function Enable-TemporaryWinRM([string]$HostName, [string[]]$Addresses, [int]$Hours = 4) {
        # On until Restore-TemporaryWinRM, or $Hours, or the computer's next start. Returns when the computer puts it
        # back on its own (local time).
        $session = New-RemoteCimSession $HostName -DcomOnly
        $name = Get-WinRMRuleName
        # No exit code: the task didn't end in time, or the connection was lost, or a step after it failed (#316). What
        # it changed isn't known.
        $unknown = $null
        try {
            $restore = @{ CimSession = $session; TaskName = $name; TaskPath = '\' }
            $existing = Get-WinRMRestoreTask $session $name
            $state = Get-WinRMState $session
            if ($existing) {
                # Turned on by this technician already, or tried and failed: its task puts back what it found, and only
                # what's missing is done now. Its time is only ever moved later, before the rest, so it can't strike
                # meanwhile; what it runs, and as whom, isn't touched. Not moved: it keeps the time it had.
                $until = $existing.Triggers | ForEach-Object { $_.StartBoundary } | Where-Object { $_ } | ForEach-Object { ([datetimeoffset]$_).LocalDateTime } | Select-Object -First 1
                $extended = (Get-Date).AddHours($Hours)
                if ($until -and $extended -gt $until) {
                    try {
                        $null = Set-ScheduledTask @restore -Trigger (New-ScheduledTaskTrigger -Once -At $extended), (New-ScheduledTaskTrigger -AtStartup) -ErrorAction Stop
                        $until = $extended
                    }
                    catch { Write-Verbose "Restore task's time not moved: $_" }
                }
            }
            else {
                # Turned on by other technicians: what to put back once the last of them is done is what their tasks
                # found. Repère only turns things on, so whatever one of them found off was off. Only Repère's own tasks
                # are read: one planted under such a name would have this SYSTEM task turn WinRM off.
                $found = @($state) + @(Get-ScheduledTask -CimSession $session -TaskName 'Repere-WinRM*' -TaskPath '\' -ErrorAction Ignore |
                    Where-Object { Test-WinRMRestoreTask $_ } | ForEach-Object { Get-WinRMRestoreState @($_.Actions)[0].Arguments })
                $before = [pscustomobject]@{
                    StartMode = if ($found.StartMode -contains 'Disabled') { 'Disabled' } else { $state.StartMode }
                    Running   = $found.Running -notcontains $false
                    Listener  = $found.Listener -notcontains $false
                }
                # Registered first, so that it can put back what the next step changes even when that step fails
                # halfway.
                $until = (Get-Date).AddHours($Hours)
                $later = New-ScheduledTaskTrigger -Once -At $until
                $boot = New-ScheduledTaskTrigger -AtStartup
                $settings = New-RemoteTaskSetting (New-TimeSpan -Minutes 10)
                # A computer asleep at that time does it when it wakes up.
                $settings.StartWhenAvailable = $true
                $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
                $action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument (Get-WinRMRestoreArgument $before $name)
                $null = Register-ScheduledTask @restore -Action $action -Trigger $later, $boot -Settings $settings -Principal $principal `
                    -Description (Get-RemoteTaskDescription (Tr 'remet WinRM comme avant PowerShell à distance')) -Force -ErrorAction Stop
            }
            try {
                $code = Invoke-RemoteTask -CimSession $session -Name "Repere-WinRM-on-$([guid]::NewGuid().ToString('N').Substring(0, 8))" -Execute 'cmd.exe' `
                    -Argument (Get-WinRMEnableArgument $state $Addresses $name) -Description (Get-RemoteTaskDescription (Tr 'active WinRM pour PowerShell à distance')) -TimeoutSeconds 60
            }
            catch { $unknown = $_ }
            if (-not $unknown -and $code -ne 0) {
                if (-not $existing) { Start-ScheduledTask @restore -ErrorAction Ignore }
                throw (Tr "WinRM n'a pas pu être activé (code {0})") -f $code
            }
        }
        finally { Remove-CimSession $session -ErrorAction Ignore }
        # The listener may take a moment to accept connections.
        $open = $false
        for ($i = 0; $i -lt 15 -and -not $open; $i++) {
            $open = Test-RemotePort $HostName 5985 1000
            if (-not $open) { Start-Sleep -Milliseconds 500 }
        }
        if (-not $open -and $unknown) {
            # WinRM's port then says whether it was turned on. Closed, what it may have changed is put back now, unless
            # its task was there before: what turned WinRM on then may still use it.
            $why = $unknown.Exception.Message.Trim().TrimEnd('.')
            $restored = $false
            if (-not $existing) {
                try { Restore-TemporaryWinRM $HostName; $restored = $true }
                catch { $restored = $false }
            }
            $message = if ($restored) { (Tr '{0}. WinRM a peut-être été activé en partie : il a été remis comme avant.') -f $why }
                       elseif ($until) { (Tr "{0}. WinRM a peut-être été activé : l'ordinateur le remettra comme avant vers {1}, ou à son prochain démarrage.") -f $why, $until.ToString('HH:mm') }
                       else { (Tr "{0}. WinRM a peut-être été activé : l'ordinateur le remettra comme avant de lui-même, au plus tard à son prochain démarrage.") -f $why }
            throw [System.Exception]::new($message, $unknown.Exception)
        }
        if (-not $open) {
            if ($existing) { throw (Tr 'WinRM a été activé mais ne répond pas : un autre pare-feu bloque sans doute le port 5985.') }
            Restore-TemporaryWinRM $HostName
            throw (Tr 'WinRM a été activé mais ne répond pas : un autre pare-feu bloque sans doute le port 5985. Il a été remis comme avant.')
        }
        # The port only says the firewall lets a connection through: Enter-PSSession needs WinRM itself to answer this
        # account. After 20 tries it opens all the same, and says what Windows says.
        for ($i = 0; $i -lt 20 -and -not (Test-RemoteWinRM $HostName); $i++) { Start-Sleep -Seconds 1 }
        $until
    }

    function Test-RemoteWinRM([string]$HostName) {
        # With the technician's account, as Enter-PSSession and New-CimSession reach it.
        try {
            $null = Test-WSMan -ComputerName $HostName -Authentication Default -ErrorAction Stop
            $true
        }
        catch { $false }
    }

    function Restore-TemporaryWinRM([string]$HostName, [switch]$NoWait) {
        # The task's exit code says nothing (its steps run whatever the others do), so its rule is checked after: still
        # there, the task stayed, and the computer tries again later. -NoWait (Repère closing): left to end on its own.
        $session = New-RemoteCimSession $HostName -DcomOnly
        try {
            $name = Get-WinRMRuleName
            $restore = @{ CimSession = $session; TaskName = $name; TaskPath = '\' }
            if (-not (Get-WinRMRestoreTask $session $name)) { return }
            if ($NoWait) {
                Start-ScheduledTask @restore -ErrorAction Stop
                return
            }
            # A task that keeps its rule doesn't delete itself: it ended once it no longer runs and has run since.
            $lastRun = (Get-ScheduledTaskInfo @restore -ErrorAction Stop).LastRunTime
            Start-ScheduledTask @restore -ErrorAction Stop
            $ended = $false
            for ($i = 0; $i -lt 60 -and -not $ended; $i++) {
                Start-Sleep -Milliseconds 500
                $task = Get-ScheduledTask @restore -ErrorAction Ignore
                $ended = -not $task -or ($task.State -ne 'Running' -and (Get-ScheduledTaskInfo @restore -ErrorAction Ignore).LastRunTime -ne $lastRun)
            }
            if (-not $ended) { throw (Tr "la tâche {0} n'a pas fini après {1} secondes") -f $name, 30 }
            if (Test-WinRMRule $session $name) { throw (Tr "la règle de pare-feu {0} n'a pas pu être supprimée") -f $name }
        }
        finally { Remove-CimSession $session -ErrorAction Ignore }
    }

    function Get-LocalAddress {
        # The computer sees the connection come from one of them (a VPN's included).
        @(Get-NetIPAddress -AddressState Preferred -ErrorAction Stop | ForEach-Object { $_.IPAddress } |
            Where-Object { -not [System.Net.IPAddress]::IsLoopback([System.Net.IPAddress]::Parse($_)) } | Select-Object -Unique)
    }
}.ToString()
. ([scriptblock]::Create($script:RemoteAccessScript))

# For a background runspace, which has none of the script's functions.
$script:RemoteAccessScript = $script:LanguageScript + [Environment]::NewLine + $script:RemoteAccessScript

# What Repère starts locally and runs on a remote computer, with names and answers an attacker may control: a host
# name from AD reaches a remote tool's command line only when it's a host name, and only Repère's own SYSTEM task puts
# WinRM back. Nothing is started: the fake AD is on ($useFakeAD), so Start-RemoteTool only shows the command it would
# run, and Start-Process is mocked to throw should it be reached at all.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $env:REPERE_FAKEAD_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-review-remote-$PID.log"
    $script:SavedUser = $env:USERNAME
    $env:USERNAME = 'technicien'

    # How Windows splits a command line into arguments (what mstsc, mmc, eventvwr and explorer receive). Parsing only.
    if (-not ('Review.ArgV' -as [type])) {
        Add-Type -Namespace Review -Name ArgV -MemberDefinition @'
[DllImport("shell32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
static extern IntPtr CommandLineToArgvW(string lpCmdLine, out int pNumArgs);
[DllImport("kernel32.dll")]
static extern IntPtr LocalFree(IntPtr hMem);
public static string[] Split(string commandLine) {
    int count;
    IntPtr argv = CommandLineToArgvW("x.exe " + commandLine, out count);
    try {
        var result = new string[count - 1];
        for (int i = 1; i < count; i++) { result[i - 1] = Marshal.PtrToStringUni(Marshal.ReadIntPtr(argv, i * IntPtr.Size)); }
        return result;
    }
    finally { LocalFree(argv); }
}
'@
    }

    # ComputerActions.ps1 loads only with the window: Start-RemoteTool and the menu's actions ($actions.X = {…}) from
    # its source, and stand-ins for the main script's dialogs, which record what they were asked to show.
    $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
    $definition = $source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-RemoteTool' }, $true)
    . ([scriptblock]::Create($definition.Extent.Text))
    $script:Actions = @{}
    foreach ($assignment in $source.FindAll({
        param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
        $node.Left -is [System.Management.Automation.Language.MemberExpressionAst] -and
        "$($node.Left.Expression)" -eq '$actions' }, $true)) {
        $block = $assignment.Right.Find({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }, $true)
        $script:Actions["$($assignment.Left.Member)"] = $block.ScriptBlock.GetScriptBlock()
    }

    $script:useFakeAD = $true
    $script:fakeADModule = ''
    $script:win = $null
    $script:windowIcon = $null
    $script:Shown = [System.Collections.Generic.List[string]]::new()
    function Show-Dialog { param($Title, $Heading, $Message, $Icon, $Tone, $Details, $DetailsLabel, $OkText, $AltText, $State, $OnOk, $OnAlt) $script:Shown.Add("$Message") }
    function Show-ActionReport { param([string[]]$Lines, [string]$Title) $script:Shown.Add("REPORT: $($Lines -join ' ')") }
    function Show-ActionNotice { param($Title, $Text, $Details, [switch]$Persist) $script:Shown.Add("NOTICE: $Text") }
    function Show-UnreachableNotice { param($Title, $Name, $Reason, $Details, [switch]$Persist) $script:Shown.Add("NOTICE: $Reason") }
    function Get-SelectedComputer { , @($script:Selected) }

    function Get-LaunchedArgument([string]$FilePath) {
        # The arguments of each command the fake AD's dialog showed for this tool, as Windows splits them.
        foreach ($message in $script:Shown) {
            $command = ($message -split "`n`n")[-1]
            if ($command.StartsWith("$FilePath ")) { , [Review.ArgV]::Split($command.Substring($FilePath.Length + 1)) }
        }
    }

    # A computer as Get-ADComputer returns it, its row as the search makes it (New-ResultRow): HostName is its
    # dNSHostName, which whoever has write access to the object sets (the creator of a computer added through
    # ms-DS-MachineAccountQuota, a join account, a delegated OU admin).
    function New-HostileRow([string]$DnsHostName) {
        $computer = [pscustomobject]@{
            Name = 'ORD-66'; DNSHostName = $DnsHostName; DistinguishedName = 'CN=ORD-66,OU=Postes,DC=demo,DC=local'; Enabled = $true
            LastLogonDate = (Get-Date).AddDays(-1); OperatingSystem = 'Windows 11 Professionnel'; OperatingSystemVersion = '10.0 (26100)'; Description = 'Poste de test'
        }
        New-ResultRow $computer 'demo.local' (Get-Date) @('ComputerName')
    }
}

AfterAll {
    if (Test-Path -LiteralPath $env:REPERE_FAKEAD_LOG) { Remove-Item -LiteralPath $env:REPERE_FAKEAD_LOG }
    $env:REPERE_FAKEAD_LOG = $null
    $env:USERNAME = $script:SavedUser
    # The fake AD's store, made again for the next test file.
    Import-RepereFakeAD
}

Describe 'the DNS name from AD reaches the remote tools'' command lines unchecked (ComputerActions.ps1 Start-RemoteTool, ShadowSession.ps1)' {
    BeforeEach {
        $script:Shown.Clear()
        # Belt and braces: nothing in these tests may start a process.
        Mock Start-Process { throw "Start-Process reached: $FilePath $ArgumentList" }
    }

    It 'Gives <Action> (<FilePath>) the host name as one argument, or refuses it, when dNSHostName holds a space and a UNC path' -ForEach @(
        @{ Action = 'Rdp'; FilePath = 'mstsc.exe' }
        @{ Action = 'CompMgmt'; FilePath = 'compmgmt.msc' }
        @{ Action = 'Services'; FilePath = 'services.msc' }
        @{ Action = 'Events'; FilePath = 'eventvwr.exe' }
        @{ Action = 'CShare'; FilePath = 'explorer.exe' }
    ) {
        $script:Selected = New-HostileRow 'ord-66.demo.local \\10.6.6.6\partage\piege.rdp'
        & $script:Actions[$Action]
        foreach ($argv in @(Get-LaunchedArgument $FilePath)) {
            # mstsc reads a second argument as a connection file, fetched over SMB from the attacker's address (NTLM).
            $argv.Count | Should -Be 1 -Because "$FilePath was given: $(($argv | ForEach-Object { "<$_>" }) -join ' ')"
        }
        Should -Invoke Start-Process -Times 0
    }

    It 'Gives <Action> one argument for an ordinary DNS name, as now (control)' -ForEach @(
        @{ Action = 'Rdp'; FilePath = 'mstsc.exe' }
        @{ Action = 'Events'; FilePath = 'eventvwr.exe' }
    ) {
        $script:Selected = New-HostileRow 'ord-66.demo.local'
        & $script:Actions[$Action]
        $argv = @(Get-LaunchedArgument $FilePath)
        $argv | Should -HaveCount 1
        $argv[0] | Should -HaveCount 1
    }

    It 'Gives mstsc /shadow only its own arguments when dNSHostName holds a space and a UNC path (Prendre la main)' {
        # The background quser and the session dialog stand in: one active session, id 2, to control.
        function Start-BackgroundAction { param([string]$Script, [hashtable]$Parameters, [int]$TimeoutSeconds, [scriptblock]$OnDone, $State)
            & $OnDone @([pscustomobject]@{ Text = " USERNAME  SESSIONNAME  ID  STATE   IDLE TIME  LOGON TIME`n>accueil   console       2  Active  none       11/29/2026 8:00 AM"; TimedOut = $false }) $null $State }
        Mock Show-ShadowDialog { @{ Id = 2; Control = $true } }
        Start-ShadowSession (New-HostileRow 'ord-66.demo.local \\10.6.6.6\partage\piege.rdp') ''
        foreach ($argv in @(Get-LaunchedArgument 'mstsc.exe')) {
            $argv | Where-Object { $_ -notmatch '^/(v:|shadow:\d+$|control$)' } | Should -BeNullOrEmpty -Because "mstsc was given: $(($argv | ForEach-Object { "<$_>" }) -join ' ')"
        }
        Should -Invoke Start-Process -Times 0
    }
}

Describe 'a task by the technician''s name, planted by anyone, stands in for the SYSTEM task that puts WinRM back (RemoteAccess.ps1 Enable-TemporaryWinRM)' {
    BeforeEach { Clear-FakeADLog }

    It 'Still registers its own restore task as SYSTEM when a standard user created Repere-WinRM-technicien first' {
        # A standard user of ord-04 creates, in the Task Scheduler's root folder (which Users may write to), a task of
        # their own, running as themselves, by the name Repère gives its restore task.
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        $null = Register-ScheduledTask -CimSession $session -TaskName 'Repere-WinRM-technicien' -TaskPath '\' -Force `
            -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c rem') -Trigger (New-ScheduledTaskTrigger -Once -At (Get-Date).AddYears(5)) `
            -Principal (New-ScheduledTaskPrincipal -UserId 'DEMO\eleve' -LogonType Interactive -RunLevel Limited)
        Clear-FakeADLog
        try {
            $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
            Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeTrue
            @(Read-FakeADLog | Where-Object Command -eq 'Set-ScheduledTask') | Should -BeNullOrEmpty -Because 'the user''s task is replaced, never given a new time'
            $restore = @(Read-FakeADLog | Where-Object { $_.Command -eq 'Register-ScheduledTask' -and $_.TaskName -eq 'Repere-WinRM-technicien' })
            $restore | Should -HaveCount 1 -Because 'WinRM was turned on, and only a SYSTEM task of Repère''s puts it back'
            "$($restore[0].UserId) $($restore[0].Arguments)" | Should -BeLike 'S-1-5-18 /c netsh.exe advfirewall firewall delete rule name=Repere-WinRM-technicien *'
            # And closing the terminal then puts WinRM back, instead of running the user's task and leaving the rule.
            { Restore-TemporaryWinRM 'ord-04.demo.local' } | Should -Not -Throw
            Test-RemotePort 'ord-04.demo.local' 5985 | Should -BeFalse
        }
        finally { Import-RepereFakeAD }
    }

    It 'Does not take what WinRM was before from a task a standard user planted under another Repère name' {
        # WinRM runs on ord-04, with its listener; only the firewall keeps it closed. A standard user creates
        # Repere-WinRM-eleve, run as themselves, whose command reads as WinRM found disabled, stopped and without its
        # listener: believed, Repère's SYSTEM task would stop WinRM, delete its listener and disable it.
        $running = [pscustomobject]@{ StartMode = 'Auto'; Running = $true; Listener = $true }
        Mock Get-WinRMState { $running }
        $session = New-RemoteCimSession 'ord-04.demo.local' -DcomOnly
        $planted = '/c netsh.exe advfirewall firewall delete rule name=Repere-WinRM-eleve & net.exe stop WinRM /y & cscript.exe //nologo %windir%\System32\winrm.vbs delete winrm/config/Listener?Address=*+Transport=HTTP & sc.exe config WinRM start= disabled'
        $null = Register-ScheduledTask -CimSession $session -TaskName 'Repere-WinRM-eleve' -TaskPath '\' -Force `
            -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument $planted) -Trigger (New-ScheduledTaskTrigger -Once -At (Get-Date).AddYears(5)) `
            -Principal (New-ScheduledTaskPrincipal -UserId 'DEMO\eleve' -LogonType Interactive -RunLevel Limited)
        Clear-FakeADLog
        try {
            $null = Enable-TemporaryWinRM 'ord-04.demo.local' @('10.0.0.5') 4
            $restore = @(Read-FakeADLog | Where-Object { $_.Command -eq 'Register-ScheduledTask' -and $_.TaskName -eq 'Repere-WinRM-technicien' })
            $restore | Should -HaveCount 1
            $restore[0].Arguments | Should -BeExactly (Get-WinRMRestoreArgument $running 'Repere-WinRM-technicien') -Because 'only the rule is Repère''s doing'
        }
        finally { Import-RepereFakeAD }
    }
}

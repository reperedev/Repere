# Reads that would freeze the window on a slow DC run on the search runspaces ($searchPool), and their result comes back
# on the window's thread. A runspace has none of the script's functions or variables: Start-BackgroundRead sends the
# ones a read needs.

# The reads under way, and the timer that collects those that ended. (Not $BackgroundTimer: the main script has one, and
# variable names ignore case.)
$script:BackgroundReadList = [System.Collections.Generic.List[object]]::new()
$script:BackgroundReadTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:BackgroundReadTimer.Interval = [timespan]::FromMilliseconds(40)
# How long, in milliseconds, one tick handles the reads that ended before it leaves the rest to the next: twenty DHCP
# servers that answer together would hold the window for a second.
$script:BackgroundTurnLimit = 50
# An OnDone can open a window that waits (ShowDialog), and WPF's timer doesn't tick again until its Tick handler
# returns: what that window started would only end once it's closed. Started again first, it goes on ticking.
$script:BackgroundReadTimer.Add_Tick({
    $script:BackgroundReadTimer.Stop()
    $script:BackgroundReadTimer.Start()
    Complete-BackgroundRead -Most $script:BackgroundTurnLimit
})

# Seconds a read may wait for its DC, from when it starts on a runspace. A DC that's down makes Windows give up on the
# connection after about 21 seconds, and the first read of a domain may then try another DC (Get-UserServer): 30 leave
# room for that.
$script:ReadTimeout = 30
# More for each computer after the first (Get-ReadTimeout).
$script:ReadTimeoutEach = 2

function Get-ReadTimeout([int]$Count = 1) {
    # Several computers are read one after the other on one runspace: the first gets a read's full time, for a DC found
    # down and the one asked in its place, and each other one a little more.
    $script:ReadTimeout + $script:ReadTimeoutEach * [Math]::Max(0, $Count - 1)
}
# Reads stopped at their time limit. A call stuck on a DC may only return on its own, so it isn't waited for: disposed
# once it ends.
$script:BackgroundStopping = [System.Collections.Generic.List[object]]::new()

# What's to do once the reads a tick collects are handled, by name (Add-BackgroundTurnEnd), and how many calls of
# Complete-BackgroundRead are under way: one inside another when an OnDone opened a window that waits.
$script:BackgroundTurnEnd = [ordered]@{}
$script:BackgroundTurns = 0

function Get-ReadTimeoutProblem([int]$Seconds) {
    (Tr 'pas de réponse du contrôleur de domaine après {0} secondes') -f $Seconds
}

function Test-ReadTimedOut($Read, [datetime]$Now = [datetime]::UtcNow) {
    # Counted from when it started on its runspace. A Timeout of 0 never runs out.
    $started = $Read.Clock.Started
    [bool]($Read.Timeout -gt 0 -and $Read.Handle -and -not $Read.Handle.IsCompleted -and $started -and ($Now - [datetime]$started).TotalSeconds -ge $Read.Timeout)
}

function Get-SccmReadPool {
    # Runspaces of SCCM's own: one read can wait minutes for SCCM, and would hold up searches on theirs. Two: SCCM
    # answers one at a time anyway (Sccm.ps1's gate), and the second lets one stuck after its time limit end on its own.
    # Without the AD module, which takes time to load, except the fake one.
    $pool = $script:SccmReadPool
    if ($pool -and "$($pool.RunspacePoolStateInfo.State)" -notin 'Closing', 'Closed', 'Broken') { return $pool }
    if ($pool) { try { $pool.Dispose() } catch { Write-Verbose "Runspaces de SCCM : $_" } }
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    if (Get-Variable useFakeAD -Scope Script -ValueOnly -ErrorAction Ignore) { $state.ImportPSModule($script:searchModule) }
    $script:SccmReadPool = [runspacefactory]::CreateRunspacePool(1, 2, $state, $Host)
    $null = $script:SccmReadPool.BeginOpen($null, $null)
    $script:SccmReadPool
}
$script:SccmReadPool = $null

# The functions' texts sent to the runspaces, by their names (Get-BackgroundText).
$script:BackgroundTexts = @{}

function Get-BackgroundText([string]$Name) {
    # What defines a function on a runspace: its text, kept as long as the function is the same one, which its script block
    # tells (the tests define some again). Looked up and made again for each read, the forty of a DHCP read took 5 ms of the
    # window's thread.
    $block = $ExecutionContext.InvokeCommand.GetCommand($Name, 'Function').ScriptBlock
    $kept = $script:BackgroundTexts[$Name]
    if (-not $kept -or -not [object]::ReferenceEquals($kept.Block, $block)) {
        $kept = @{ Block = $block; Text = "function $Name {$([Environment]::NewLine)$block$([Environment]::NewLine)}" }
        $script:BackgroundTexts[$Name] = $kept
    }
    $kept.Text
}

function Start-BackgroundRead {
    # Runs $Command with $Arguments on a search runspace (-Sccm: Get-SccmReadPool's; -Pool: that pool), with $Functions
    # defined there and $Variables as its script-scope variables; then, on the window's thread, & $OnDone $Context
    # $Result $Problem $TimedOut. $Problem: the error's message, or $null. $Timeout: the most seconds it may run, 0 for
    # no limit. -First: the user waits for this one, so once ended it's handled before the others that ended too.
    param(
        [Parameter(Mandatory)] [string]$Command,
        [object[]]$Arguments = @(),
        [string[]]$Functions = @(),
        [hashtable]$Variables = @{},
        [Parameter(Mandatory)] [scriptblock]$OnDone,
        $Context,
        [int]$Timeout = $script:ReadTimeout,
        [switch]$Sccm,
        $Pool,
        [switch]$First
    )
    # On every one: a read says why a part of it couldn't be read.
    $Functions = @($Functions) + 'ConvertTo-FrenchError'
    $Variables = @{ FrenchErrors = $script:FrenchErrors } + $Variables
    # Functions are defined in the runspace's global scope and kept between reads, so only the ones that changed are
    # parsed again: parsing a DHCP read's 56 KB each time took 31 ms.
    $definitions = [ordered]@{ ' row builder' = [string]$script:rowBuilderScript }
    foreach ($name in @($Command) + $Functions) {
        if (-not $definitions.Contains($name)) { $definitions[$name] = Get-BackgroundText $name }
    }
    $clock = [hashtable]::Synchronized(@{ Started = $null })
    $script = @'
param($Variables, $Arguments, $RepereDefinitions, $RepereCommand, $Clock)
$Clock.Started = [datetime]::UtcNow
if (-not (Get-Variable RepereDefined -Scope Global -ErrorAction Ignore)) { $global:RepereDefined = @{} }
foreach ($name in $RepereDefinitions.Keys) {
    if (-not [string]::Equals($global:RepereDefined[$name], $RepereDefinitions[$name], [System.StringComparison]::Ordinal)) {
        . ([scriptblock]::Create($RepereDefinitions[$name]))
        $global:RepereDefined[$name] = $RepereDefinitions[$name]
    }
}
foreach ($name in $Variables.Keys) { Set-Variable -Scope Script -Name $name -Value $Variables[$name] }
& $RepereCommand @Arguments
'@
    if (-not $Pool) { $Pool = if ($Sccm) { Get-SccmReadPool } else { $script:searchPool } }
    $shell = [powershell]::Create()
    $shell.RunspacePool = $Pool
    $null = $shell.AddScript($script).AddArgument($Variables).AddArgument($Arguments).AddArgument($definitions).AddArgument($Command).AddArgument($clock)
    # Asked while the runspaces are still opening: started by the timer once they have.
    $handle = if ("$($Pool.RunspacePoolStateInfo.State)" -notin 'BeforeOpen', 'Opening') { $shell.BeginInvoke() }
    $script:BackgroundReadList.Add(@{ Shell = $shell; Handle = $handle; OnDone = $OnDone; Context = $Context; Timeout = $Timeout; Clock = $clock; Stopped = $false; Pool = $Pool; First = [bool]$First })
    $script:BackgroundReadTimer.Start()
}

function Show-BackgroundError($ErrorRecord) {
    # In the toast too, as the console is hidden: the result would otherwise just never show. Never throws: the timer
    # goes on with the other reads.
    Write-Host ((Tr 'Lecture en arrière-plan : {0}') -f $ErrorRecord)
    try {
        $message = $ErrorRecord.Exception.Message
        Show-ActionNotice (Tr 'Erreur') ('✖ ' + ((Tr 'Le résultat n''a pas pu être affiché : {0}') -f $message)) $message
    }
    catch { Write-Host ((Tr 'Erreur : {0}') -f $_) }
}

function Set-ReadStopped($Read) {
    # A read that ended because it was stopped, before its OnDone runs: its context says so (ReadStopped), when it's a
    # hashtable. Its problem alone doesn't tell: it's the stop's message, in Windows' language. A read that failed by itself,
    # or came in before the stop did, isn't marked.
    if ($Read.Context -is [hashtable]) { $Read.Context['ReadStopped'] = $true }
}

function Add-BackgroundTurnEnd([string]$Name, [scriptblock]$Do) {
    # For an OnDone whose work is worth doing once for all the reads that ended together: & $Do is run when the tick has
    # handled them, once however many asked for it under that $Name, and whatever becomes of the others (stopped, failed, an
    # OnDone that throws or shows nothing). Returns $false, and keeps nothing, when no tick is under way: the caller then
    # does it itself. Kept until it's run: the timer goes on ticking for it (Complete-BackgroundRead).
    if (-not $script:BackgroundTurns) { return $false }
    $script:BackgroundTurnEnd[$Name] = $Do
    $script:BackgroundReadTimer.Start()
    $true
}

function Complete-BackgroundRead {
    # $Most: how many milliseconds the reads that ended may take in one go, 0 for no limit; the rest wait for the next
    # tick, the window answering in between.
    param([int]$Most = 0)
    $script:BackgroundTurns++
    try { Complete-BackgroundTurn $Most }
    finally { $script:BackgroundTurns-- }
    # One tick inside another does it too: the window that waits may stay open.
    foreach ($name in @($script:BackgroundTurnEnd.Keys)) {
        $do = $script:BackgroundTurnEnd[$name]
        if (-not $do) { continue }
        $script:BackgroundTurnEnd.Remove($name)
        try { & $do }
        catch { Show-BackgroundError $_ }
    }
    # Going on while a read stopped hasn't ended, so it's disposed of.
    if (-not $script:BackgroundReadList.Count -and -not $script:BackgroundStopping.Count -and -not $script:BackgroundTurnEnd.Count) { $script:BackgroundReadTimer.Stop() }
}

function Complete-BackgroundTurn([int]$Most) {
    # Reads out of time: stopped without waiting for them, and their OnDone told at once.
    foreach ($read in @($script:BackgroundReadList | Where-Object { Test-ReadTimedOut $_ })) {
        if (-not $script:BackgroundReadList.Remove($read)) { continue }
        $null = $read.Shell.BeginStop($null, $null)
        $script:BackgroundStopping.Add($read)
        try { & $read.OnDone $read.Context $null (Get-ReadTimeoutProblem $read.Timeout) $true }
        catch { Show-BackgroundError $_ }
    }
    foreach ($read in @($script:BackgroundStopping | Where-Object { $_.Handle.IsCompleted })) {
        if ($script:BackgroundStopping.Remove($read)) { $read.Shell.Dispose() }
    }
    # Stopped before they started (Stop-BackgroundRead): their OnDone is told, as a stopped read's would be.
    foreach ($read in @($script:BackgroundReadList | Where-Object { -not $_.Handle -and $_.Stopped })) {
        if (-not $script:BackgroundReadList.Remove($read)) { continue }
        $read.Shell.Dispose()
        Set-ReadStopped $read
        try { & $read.OnDone $read.Context $null ([System.Management.Automation.PipelineStoppedException]::new().Message) $false }
        catch { Show-BackgroundError $_ }
    }
    # Those that waited for their runspaces. Not one an OnDone above stopped: the next tick drops it.
    foreach ($read in @($script:BackgroundReadList | Where-Object { -not $_.Handle -and -not $_.Stopped })) {
        if ("$($read.Pool.RunspacePoolStateInfo.State)" -in 'BeforeOpen', 'Opening') { continue }
        try { $read.Handle = $read.Shell.BeginInvoke() }
        catch {
            $why = $_.Exception.Message
            $null = $script:BackgroundReadList.Remove($read)
            $read.Shell.Dispose()
            try { & $read.OnDone $read.Context $null $why $false }
            catch { Show-BackgroundError $_ }
        }
    }
    # Those the user waits for first (-First), then the others, each in the order they were started. Past $Most, at
    # least one of each kind is still handled at every tick: reads that go on ending never keep another waiting.
    $ended = @($script:BackgroundReadList | Where-Object { $_.Handle -and $_.Handle.IsCompleted })
    $turn = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($first in $true, $false) {
        $any = $false
        foreach ($read in $ended) {
            if ($read.First -ne $first) { continue }
            if ($any -and $Most -gt 0 -and $turn.ElapsedMilliseconds -ge $Most) { break }
            # Already collected by a tick that ran while an OnDone's window was open (ShowDialog lets the timer run).
            if (-not $script:BackgroundReadList.Remove($read)) { continue }
            $any = $true
            $result, $problem = $null, $null
            try {
                $result = @($read.Shell.EndInvoke($read.Handle)) | Select-Object -Last 1
                # A hashtable comes back inside a PSObject.
                if ($result -is [psobject] -and $result.PSObject.BaseObject -is [hashtable]) { $result = $result.PSObject.BaseObject }
            }
            catch {
                $why = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_.Exception }
                $problem = $why.Message
                if ($why -is [System.Management.Automation.PipelineStoppedException]) { Set-ReadStopped $read }
            }
            finally {
                # Errors that didn't stop it: in the console only, its result says nothing of them.
                foreach ($record in @($read.Shell.Streams.Error)) { Write-Host ((Tr 'Lecture en arrière-plan : {0}') -f $record) }
                $read.Shell.Dispose()
            }
            try { & $read.OnDone $read.Context $result $problem $false }
            catch { Show-BackgroundError $_ }
        }
    }
}

function Stop-BackgroundRead($Context) {
    # The reads under way for $Context, or with it as their context's State: stopped, so a slow DC doesn't keep a
    # runspace busy for nothing. Their OnDone still runs, with the stop as their problem (and ReadStopped in their
    # context). One not started yet is only marked: started, it would hold what it waits on (SCCM's turn).
    $mine = {
        param($read)
        [object]::ReferenceEquals($read.Context, $Context) -or ($read.Context -is [hashtable] -and [object]::ReferenceEquals($read.Context['State'], $Context))
    }
    foreach ($read in @($script:BackgroundReadList | Where-Object { -not ($_.Handle -and $_.Handle.IsCompleted) -and (& $mine $_) })) {
        if ($read.Handle) { $null = $read.Shell.BeginStop($null, $null) } else { $read.Stopped = $true }
    }
}

# A copied password or recovery key: kept out of Windows' clipboard history and its sync, and cleared after a minute, or
# when Repère closes, while it's still what the clipboard holds. Another program often holds the clipboard (rdpclip,
# clipboard managers): the clear is then tried again every RetryDelay, up to Retries times, and when Repère closes.
$script:SecretClipboard = @{
    Text = $null; Timer = [System.Windows.Threading.DispatcherTimer]::new()
    Delay = [timespan]::FromMinutes(1); RetryDelay = [timespan]::FromSeconds(2); Retries = 5; Failed = 0
}
$script:SecretClipboard.Timer.Interval = $script:SecretClipboard.Delay
$script:SecretClipboard.Timer.Add_Tick({ Clear-SecretClipboard })

function Set-ClipboardData([System.Windows.DataObject]$Data) {
    # $false when another program still holds the clipboard after WPF's own retries (ten, 100 ms apart).
    try {
        [System.Windows.Clipboard]::SetDataObject($Data, $true)
        $true
    }
    catch {
        Write-Verbose "Presse-papiers occupé : $_"
        $false
    }
}

function Set-ClipboardText([string]$Text) {
    # Text that isn't a secret. $false when the clipboard is held.
    $data = [System.Windows.DataObject]::new()
    $data.SetText($Text)
    Set-ClipboardData $data
}

function Set-SecretClipboard([string]$Text) {
    # $false when the clipboard is held. Never copied any other way then: without these formats, the secret would stay
    # in the clipboard history and could go to the user's other devices.
    $data = [System.Windows.DataObject]::new()
    $data.SetText($Text)
    foreach ($format in 'ExcludeClipboardContentFromMonitorProcessing', 'CanIncludeInClipboardHistory', 'CanUploadToCloudClipboard') {
        $data.SetData($format, [System.IO.MemoryStream]::new([byte[]](0, 0, 0, 0)))
    }
    if (-not (Set-ClipboardData $data)) { return $false }
    # A new minute, even while the last secret was being tried again: it's no longer in the clipboard.
    $script:SecretClipboard.Text = $Text
    $script:SecretClipboard.Failed = 0
    $script:SecretClipboard.Timer.Stop()
    $script:SecretClipboard.Timer.Interval = $script:SecretClipboard.Delay
    $script:SecretClipboard.Timer.Start()
    $true
}

function Register-SecretCopy([System.Windows.Controls.TextBox]$Box, [System.Windows.Controls.Button]$Button) {
    # A box that shows a secret: every way to copy from it goes through Set-SecretClipboard. WPF's own copy never runs:
    # the command is handled before it, and its data object, which a drag or a cut also makes, is refused. $Button
    # always copies all of the secret, whatever is selected.
    $Box.Resources['Repere.SecretCopy'] = $Button
    if ($Button) {
        $Button.CommandParameter = $Box
        $Button.Add_Click({ param($button) $null = Copy-SecretText $button.CommandParameter -All })
    }
    [System.Windows.Input.CommandManager]::AddPreviewCanExecuteHandler($Box, [System.Windows.Input.CanExecuteRoutedEventHandler]{
        param($box, $e)
        # Even with nothing selected, as it then copies all.
        if ($e.Command -eq [System.Windows.Input.ApplicationCommands]::Copy) { $e.CanExecute = $true; $e.Handled = $true }
    })
    [System.Windows.Input.CommandManager]::AddPreviewExecutedHandler($Box, [System.Windows.Input.ExecutedRoutedEventHandler]{
        param($box, $e)
        if ($e.Command -eq [System.Windows.Input.ApplicationCommands]::Copy) { $e.Handled = $true; $null = Copy-SecretText $box }
    })
    [System.Windows.DataObject]::AddCopyingHandler($Box, [System.Windows.DataObjectCopyingEventHandler]{ param($box, $e) $e.CancelCommand() })
}

function Copy-SecretText([System.Windows.Controls.TextBox]$Box, [switch]$All) {
    # Copies the selection, or all of it (always, with -All). The Copier button shows what the copy did, from the
    # keyboard too.
    $text = if ($Box.SelectionLength -and -not $All) { $Box.SelectedText } else { $Box.Text }
    $copied = Set-SecretClipboard $text
    $button = $Box.Resources['Repere.SecretCopy']
    if ($button) { Show-CopyFeedback $button $copied }
    $copied
}

function Remove-ClipboardSecret([string]$Text) {
    # A copy made since is left alone. Throws when another program holds the clipboard, after WPF's own retries.
    if ([System.Windows.Clipboard]::GetText() -ceq $Text) { [System.Windows.Clipboard]::Clear() }
}

function Clear-SecretClipboard([switch]$Closing) {
    # Text is forgotten only once the clipboard was read: forgotten before, a clipboard held at that moment would keep
    # the secret for good. When closing, there's no later try, so three in a row.
    $secret = $script:SecretClipboard
    $secret.Timer.Stop()
    if (-not $secret.Text) { return }
    $tries = if ($Closing) { 3 } else { 1 }
    for ($try = 1; $try -le $tries; $try++) {
        try {
            Remove-ClipboardSecret $secret.Text
            $secret.Text = $null
            $secret.Failed = 0
            $secret.Timer.Interval = $secret.Delay
            return
        }
        catch { Write-Verbose "Presse-papiers non effacé : $_" }
    }
    if ($Closing) { return }
    $secret.Failed++
    if ($secret.Failed -gt $secret.Retries) { return }
    $secret.Timer.Interval = $secret.RetryDelay
    $secret.Timer.Start()
}

$script:WindowReadList = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
# The windows waiting on something in the background, and on how many things. By reference: a window that closed may
# still be waited on.
$script:BusyWindows = [System.Collections.Generic.Dictionary[object, int]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)

function Enter-BusyWindow($Window) {
    if (-not $Window) { return }
    $count = 0
    $null = $script:BusyWindows.TryGetValue($Window, [ref]$count)
    $script:BusyWindows[$Window] = $count + 1
    $Window.Cursor = [System.Windows.Input.Cursors]::AppStarting
}

function Exit-BusyWindow($Window) {
    # Its usual pointer back once it waits on nothing.
    if (-not $Window) { return }
    $count = 0
    if (-not $script:BusyWindows.TryGetValue($Window, [ref]$count)) { return }
    if ($count -gt 1) { $script:BusyWindows[$Window] = $count - 1; return }
    $null = $script:BusyWindows.Remove($Window)
    $Window.Cursor = $null
}

function Get-WindowReadTarget($Objects) {
    # The objects' DNs, in any order.
    @($Objects | ForEach-Object { [string]$_.DistinguishedName } | Sort-Object -Unique) -join ';'
}

function Start-WindowRead {
    # A read whose result opens a window. $Owner (the main window without) stays usable, its pointer saying something
    # runs. The same kind asked again for the same $Target while it runs is ignored: one window, not two. $Timeout and
    # $OnDone: as Start-BackgroundRead's.
    param(
        [Parameter(Mandatory)] [string]$Kind,
        [Parameter(Mandatory)] [string]$Command,
        [object[]]$Arguments = @(),
        [string[]]$Functions = @(),
        [hashtable]$Variables = @{},
        [Parameter(Mandatory)] [scriptblock]$OnDone,
        $Context,
        [int]$Timeout = $script:ReadTimeout,
        [string]$Target,
        $Owner
    )
    $key = if ($Target) { "$Kind|$Target" } else { $Kind }
    $window = if ($Owner) { $Owner } else { $script:win }
    if (-not $script:WindowReadList.Add($key)) { return }
    Enter-BusyWindow $window
    try {
        Start-BackgroundRead -Command $Command -Arguments $Arguments -Functions $Functions -Variables $Variables -Timeout $Timeout `
            -Context @{ Key = $key; Window = $window; OnDone = $OnDone; Context = $Context } -OnDone {
            param($read, $result, $problem, $timedOut)
            $null = $script:WindowReadList.Remove($read.Key)
            Exit-BusyWindow $read.Window
            & $read.OnDone $read.Context $result $problem $timedOut
        }
    }
    catch {
        $null = $script:WindowReadList.Remove($key)
        Exit-BusyWindow $window
        throw
    }
}

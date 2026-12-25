# Reads that would freeze the window on a slow DC (a Propriétés window's, its member search, the dialogs' searches, the
# LAPS passwords and BitLocker keys) run
# on the search runspaces ($searchPool, which load the AD module), and their result comes back on the window's thread.
# A runspace has none of the script's functions or variables: Start-BackgroundRead sends the ones a read needs, and
# the row builder's helpers (Get-OUPath…). SCCM's reads run on runspaces of their own (Get-SccmReadPool). Dot-sourced
# by the main script, before the pages.

# The reads under way: each its PowerShell, the handle of its result, and what to do with it; and the timer that
# collects those that ended, made as the script loads like the window's other timers. (Not $BackgroundTimer: the main
# script has one, and variable names ignore case.)
$script:BackgroundReadList = [System.Collections.Generic.List[object]]::new()
$script:BackgroundReadTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:BackgroundReadTimer.Interval = [timespan]::FromMilliseconds(40)
# How long, in milliseconds, one tick goes on handling the reads that ended before it leaves the rest to the next
# (Complete-BackgroundRead): twenty DHCP servers that answer together would hold the window for a second.
$script:BackgroundTurnLimit = 50
# An OnDone can open a window that waits (ShowDialog), from which a read or a change starts: WPF's timer doesn't tick
# again until its Tick handler returns, so what the window started would only end once it's closed. Started again
# first, it goes on ticking meanwhile.
$script:BackgroundReadTimer.Add_Tick({
    $script:BackgroundReadTimer.Stop()
    $script:BackgroundReadTimer.Start()
    Complete-BackgroundRead -Most $script:BackgroundTurnLimit
})

# How long a read may wait for its DC, in seconds, counted from when it starts on a runspace (one waiting for a free
# runspace isn't counted). A read is a few queries on one object, which a DC that answers gives in a second or two. A
# DC that's down makes Windows give up on the connection after about 21 seconds (TCP's retries), and the first read of
# a domain may then try another DC (Get-UserServer): 30 seconds leave room for that, and a read still waiting after it
# has a DC that stopped answering, not a slow one. A read that waits on something else as well (SCCM, with its own
# limit) asks for more time.
$script:ReadTimeout = 30
# The seconds a read of several computers gets for each one after its first (Get-ReadTimeout).
$script:ReadTimeoutEach = 2

function Get-ReadTimeout([int]$Count = 1) {
    # How long a read of $Count computers may wait, in seconds (Mot de passe LAPS…, Clés BitLocker…, the guard read of
    # Désactiver, Supprimer and Déplacer): they're read one after the other on one runspace. The first gets a read's 30
    # seconds, for a DC found down and the one asked in its place; each other one 2 seconds more, as it goes to a DC
    # that answers, in well under a second. 200 computers then get under 7 minutes, never stopped for being many.
    $script:ReadTimeout + $script:ReadTimeoutEach * [Math]::Max(0, $Count - 1)
}
# The reads stopped at their time limit: each one's PowerShell and the handle of its result, disposed once it ends. A
# call stuck on a DC may only return on its own, so it isn't waited for.
$script:BackgroundStopping = [System.Collections.Generic.List[object]]::new()

# What's to do once the reads a tick collects are handled, by name (Add-BackgroundTurnEnd), and how many calls of
# Complete-BackgroundRead are under way: one inside another when an OnDone opened a window that waits.
$script:BackgroundTurnEnd = [ordered]@{}
$script:BackgroundTurns = 0

function Get-ReadTimeoutProblem([int]$Seconds) {
    # What a read's OnDone is told when its DC didn't answer in time.
    (Tr 'pas de réponse du contrôleur de domaine après {0} secondes') -f $Seconds
}

function Test-ReadTimedOut($Read, [datetime]$Now = [datetime]::UtcNow) {
    # Whether a read under way has run out of time: started on its runspace ($Read.Clock.Started, set there) at least
    # $Read.Timeout seconds ago, and not ended. A Timeout of 0 never runs out.
    $started = $Read.Clock.Started
    [bool]($Read.Timeout -gt 0 -and $Read.Handle -and -not $Read.Handle.IsCompleted -and $started -and ($Now - [datetime]$started).TotalSeconds -ge $Read.Timeout)
}

function Get-SccmReadPool {
    # The runspaces SCCM's reads run on (Start-BackgroundRead -Sccm), opened at the first: one can wait minutes for
    # SCCM, and on the search runspaces it would hold one that searches and reads wait for. Two: SCCM
    # answers one at a time anyway (Sccm.ps1's gate), and a second lets one stuck after its time limit end on its own
    # while the next goes on. Without the AD module, which no read of SCCM uses and which would take its time to load
    # first; with the fake AD, its module, as the search runspaces have it. One that broke is disposed of for a new one.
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
    # Runs $Command with $Arguments on a search runspace (with -Sccm, one of SCCM's reads, Get-SccmReadPool's; with -Pool,
    # on that runspace pool, as the DHCP reads do with Get-DhcpReadPool's, which loads what they ask the servers with), with
    # $Functions defined there and $Variables as its script-scope variables; then, on the window's thread, & $OnDone
    # $Context $Result $Problem $TimedOut ($Problem: the error's message, or $null). $Timeout: the most seconds it may
    # run ($script:ReadTimeout by default, 0 for no limit). Past it, the read is stopped, and $OnDone gets no result,
    # Get-ReadTimeoutProblem as its problem and $TimedOut $true. -First: the user waits for this one (the rows of what's
    # shown), so once it has ended it's handled before the others that ended too.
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
    # ConvertTo-FrenchError (Errors.ps1) on every one: a read says why a part of it couldn't be read.
    $Functions = @($Functions) + 'ConvertTo-FrenchError'
    $Variables = @{ FrenchErrors = $script:FrenchErrors } + $Variables
    # Each function's text, by its name, and the row builder's: a runspace defines one only when it hasn't it as it is now
    # (its Defined, kept between reads: a script runs in the runspace's global scope). Parsed at every read, a DHCP read's
    # 56 KB of functions took 31 ms; the script itself is the same for every read, which PowerShell parses once.
    $definitions = [ordered]@{ ' row builder' = [string]$script:rowBuilderScript }
    foreach ($name in @($Command) + $Functions) {
        if (-not $definitions.Contains($name)) { $definitions[$name] = Get-BackgroundText $name }
    }
    # When it starts on its runspace, for its time limit (Test-ReadTimedOut).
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
    # Asked while the runspaces are still opening (right after launch): started by the timer once they have.
    $handle = if ("$($Pool.RunspacePoolStateInfo.State)" -notin 'BeforeOpen', 'Opening') { $shell.BeginInvoke() }
    $script:BackgroundReadList.Add(@{ Shell = $shell; Handle = $handle; OnDone = $OnDone; Context = $Context; Timeout = $Timeout; Clock = $clock; Stopped = $false; Pool = $Pool; First = [bool]$First })
    $script:BackgroundReadTimer.Start()
}

function Show-BackgroundError($ErrorRecord) {
    # An OnDone that failed: in the console, and in the toast too, as Repère's console is hidden (Repère.cmd): the
    # result would otherwise just never show. Never throws: the timer goes on with the other reads.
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
    # What the timer does at each tick. $Most: how many milliseconds the reads that ended may take in one go (0: all of them
    # are handled); the rest wait for the next tick, the window answering in between.
    param([int]$Most = 0)
    $script:BackgroundTurns++
    try { Complete-BackgroundTurn $Most }
    finally { $script:BackgroundTurns-- }
    # What the reads handled left to do together. One tick inside another does it too: the window that waits may stay open.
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
    # Complete-BackgroundRead's reads: those past their limit, those stopped, those to start, then those that ended.
    # The reads that ran out of time: stopped without waiting for them, and their OnDone told why at once. An OnDone
    # that fails is said (Show-BackgroundError), and the others still run.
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
    # Those stopped while they waited for the runspaces (Stop-BackgroundRead): never started, and their OnDone told,
    # as a stopped read's would be.
    foreach ($read in @($script:BackgroundReadList | Where-Object { -not $_.Handle -and $_.Stopped })) {
        if (-not $script:BackgroundReadList.Remove($read)) { continue }
        $read.Shell.Dispose()
        Set-ReadStopped $read
        try { & $read.OnDone $read.Context $null ([System.Management.Automation.PipelineStoppedException]::new().Message) $false }
        catch { Show-BackgroundError $_ }
    }
    # Those that waited for their runspaces, which have opened or never will: the error then goes to their OnDone. Not
    # one an OnDone above stopped: the next tick drops it.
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
    # The reads that ended: their result (the last object written), or their error, to their OnDone. Those the user waits for
    # first (-First), then the others, each in the order they were started. Past $Most, the rest is for the next tick, but
    # at least one of each kind is handled at every tick: reads that go on ending, first or not, never keep another waiting.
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
            finally { $read.Shell.Dispose() }
            try { & $read.OnDone $read.Context $result $problem $false }
            catch { Show-BackgroundError $_ }
        }
    }
}

function Stop-BackgroundRead($Context) {
    # The reads under way for $Context (a Propriétés window that closed), or with it as their context's State (its
    # members' search): stopped, so a slow DC doesn't keep a runspace busy for nothing. Their OnDone still runs, with
    # the stop as their problem (and ReadStopped in their context, Set-ReadStopped), once the timer collects them. One still waiting for the runspaces to open is marked,
    # and never started: it would hold what it waits on (SCCM's turn) for nothing.
    $mine = {
        param($read)
        [object]::ReferenceEquals($read.Context, $Context) -or ($read.Context -is [hashtable] -and [object]::ReferenceEquals($read.Context['State'], $Context))
    }
    foreach ($read in @($script:BackgroundReadList | Where-Object { -not ($_.Handle -and $_.Handle.IsCompleted) -and (& $mine $_) })) {
        if ($read.Handle) { $null = $read.Shell.BeginStop($null, $null) } else { $read.Stopped = $true }
    }
}

# A password or a recovery key copied: kept out of Windows' clipboard history and its sync to other devices, and cleared
# after a minute, or when Repère closes, while it's still what the clipboard holds. A clipboard another program holds
# then (rdpclip and clipboard managers often do) is tried again every RetryDelay, up to Retries times, and again when
# Repère closes: Text stays set until a try succeeds.
$script:SecretClipboard = @{
    Text = $null; Timer = [System.Windows.Threading.DispatcherTimer]::new()
    Delay = [timespan]::FromMinutes(1); RetryDelay = [timespan]::FromSeconds(2); Retries = 5; Failed = 0
}
$script:SecretClipboard.Timer.Interval = $script:SecretClipboard.Delay
$script:SecretClipboard.Timer.Add_Tick({ Clear-SecretClipboard })

function Set-ClipboardData([System.Windows.DataObject]$Data) {
    # $true once it's in the clipboard; $false when another program still holds the clipboard after WPF's own retries
    # (ten, 100 ms apart): the copy button then says so (Show-CopyFeedback) rather than the window freezing longer.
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
    # Text that isn't a secret (a value of Propriétés): $true once copied, $false when the clipboard is held.
    $data = [System.Windows.DataObject]::new()
    $data.SetText($Text)
    Set-ClipboardData $data
}

function Set-SecretClipboard([string]$Text) {
    # $true once copied. Never copied any other way when the clipboard is held ($false): without these formats, the
    # password or key would stay in the clipboard history and could go to the user's other devices.
    $data = [System.Windows.DataObject]::new()
    $data.SetText($Text)
    foreach ($format in 'ExcludeClipboardContentFromMonitorProcessing', 'CanIncludeInClipboardHistory', 'CanUploadToCloudClipboard') {
        $data.SetData($format, [System.IO.MemoryStream]::new([byte[]](0, 0, 0, 0)))
    }
    if (-not (Set-ClipboardData $data)) { return $false }
    # A new minute for the new secret, even while the last one was being tried again: it's no longer in the clipboard.
    $script:SecretClipboard.Text = $Text
    $script:SecretClipboard.Failed = 0
    $script:SecretClipboard.Timer.Stop()
    $script:SecretClipboard.Timer.Interval = $script:SecretClipboard.Delay
    $script:SecretClipboard.Timer.Start()
    $true
}

function Register-SecretCopy([System.Windows.Controls.TextBox]$Box, [System.Windows.Controls.Button]$Button) {
    # A box that shows a secret for the user to copy: a password shown in plain text (its eye, Mot de passe
    # réinitialisé). Ctrl+C, Ctrl+Insert and its menu's Copier (all ApplicationCommands.Copy) copy through
    # Set-SecretClipboard (Copy-SecretText): what's selected, or all of it. $Button, when there's one, always copies all
    # of it: a selection left over shouldn't make it copy part of the secret. WPF's own copy, which would leave the
    # secret in the clipboard history, never runs: the command is handled before it, and its data object, which a drag
    # of the selection or a cut also makes, is refused.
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
    # Register-SecretCopy's box to the clipboard, as a secret: its selection, or all of it (always, with -All). Its
    # Copier button shows what the copy did, from the keyboard too: « Copie impossible » when another program holds
    # the clipboard, and nothing copied any other way.
    $text = if ($Box.SelectionLength -and -not $All) { $Box.SelectedText } else { $Box.Text }
    $copied = Set-SecretClipboard $text
    $button = $Box.Resources['Repere.SecretCopy']
    if ($button) { Show-CopyFeedback $button $copied }
    $copied
}

function Remove-ClipboardSecret([string]$Text) {
    # The clipboard emptied when it still holds $Text; a copy made since is left alone. Throws when another program
    # holds the clipboard, after WPF's own retries (ten, 100 ms apart, for each of the read and the clear).
    if ([System.Windows.Clipboard]::GetText() -ceq $Text) { [System.Windows.Clipboard]::Clear() }
}

function Clear-SecretClipboard([switch]$Closing) {
    # The timer's tick, a minute after the copy, and Repère's closing (-Closing). Text is forgotten only once the
    # clipboard was read, and cleared if it still held the secret: forgotten before, a clipboard held at that moment
    # left the secret in it for good. A tick that fails comes back RetryDelay later, Retries times, then waits for the
    # closing, which tries three times in a row before giving up: each try already waits up to two seconds in WPF.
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

# The reads a window waits on (Mot de passe LAPS…, Clés BitLocker…), by kind and what they read (Start-WindowRead).
$script:WindowReadList = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
# The windows waiting on something in the background, and how many things each (Enter-BusyWindow): their pointer says
# so meanwhile, the window still usable. By reference: a Propriétés window that closed may still be waited on.
$script:BusyWindows = [System.Collections.Generic.Dictionary[object, int]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)

function Enter-BusyWindow($Window) {
    # One more thing $Window waits on: its pointer says something runs in the background (AppStarting).
    if (-not $Window) { return }
    $count = 0
    $null = $script:BusyWindows.TryGetValue($Window, [ref]$count)
    $script:BusyWindows[$Window] = $count + 1
    $Window.Cursor = [System.Windows.Input.Cursors]::AppStarting
}

function Exit-BusyWindow($Window) {
    # One thing less: its usual pointer back once it waits on nothing.
    if (-not $Window) { return }
    $count = 0
    if (-not $script:BusyWindows.TryGetValue($Window, [ref]$count)) { return }
    if ($count -gt 1) { $script:BusyWindows[$Window] = $count - 1; return }
    $null = $script:BusyWindows.Remove($Window)
    $Window.Cursor = $null
}

function Get-WindowReadTarget($Objects) {
    # What a read is of, for Start-WindowRead's -Target: the objects' DNs, in any order.
    @($Objects | ForEach-Object { [string]$_.DistinguishedName } | Sort-Object -Unique) -join ';'
}

function Start-WindowRead {
    # A read whose result opens a window: Start-BackgroundRead, the window usable meanwhile, its pointer saying
    # something runs in the background: $Owner's, the window it was asked from, or the main one's without. The same
    # kind asked again for the same $Target (Get-WindowReadTarget) while it runs is ignored: one window, not two.
    # Another target goes on: a slow read of one computer doesn't hold up another's. $Timeout: as
    # Start-BackgroundRead's; $OnDone is told $TimedOut too.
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
        # Not started: the next click can try again.
        $null = $script:WindowReadList.Remove($key)
        Exit-BusyWindow $window
        throw
    }
}

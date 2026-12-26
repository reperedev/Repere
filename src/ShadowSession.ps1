# Prendre la main…: joins the session of the person at the computer (mstsc /shadow), instead of opening a new one as
# Bureau à distance does. Utilisateurs connectés… lists the same sessions (quser), for each selected computer, without
# joining any. On the domain, it needs a GPO, AllowRemoteRPC = 1, a firewall rule and administrator rights: see
# docs/en/administration.md, Take control.

# quser's output and errors together. One that hasn't answered within $TimeoutSeconds (0: no limit) is stopped: waiting
# on RPC, it would otherwise run on long after Repère has said the computer doesn't answer.
$script:SessionQueryScript = {
    param([string]$HostName, [string]$FakeModule, [int]$TimeoutSeconds)
    if ($FakeModule) {
        Import-Module $FakeModule
        return [pscustomobject]@{ Text = (quser "/server:$HostName" 2>&1 | Out-String); TimedOut = $false }
    }
    # By its full path, as Get-WindowsProgram gives it.
    $start = [System.Diagnostics.ProcessStartInfo]::new([System.IO.Path]::Combine([Environment]::SystemDirectory, 'quser.exe'))
    $start.ArgumentList.Add("/server:$HostName")
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardError = $true
    $start.RedirectStandardOutput = $true
    $encoding = [System.Text.Encoding]::GetEncoding([System.Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
    $start.StandardErrorEncoding = $encoding
    $start.StandardOutputEncoding = $encoding
    $process = [System.Diagnostics.Process]::Start($start)
    try {
        $errors = $process.StandardError.ReadToEndAsync()
        $output = $process.StandardOutput.ReadToEndAsync()
        if ($TimeoutSeconds -gt 0 -and -not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { Write-Verbose "quser already ended: $_" }
            return [pscustomobject]@{ Text = ''; TimedOut = $true }
        }
        $process.WaitForExit()
        [pscustomobject]@{ Text = "$($output.Result)$($errors.Result)"; TimedOut = $false }
    }
    finally { $process.Dispose() }
}.ToString()

function ConvertFrom-QuserOutput([string[]]$Lines) {
    # The state is in Windows' language (Active, Actif, Aktiv, Disc, Déco). The header and the error lines don't match:
    # their third column isn't a number. A logon name can hold single spaces (« Jean Dupont »), so it's read up to the
    # first gap of two; one that fills its column (20 characters) leaves a single space, and is then taken as one word.
    $columns = '(?:(?<session>\S+)\s+)?(?<id>\d+)\s+(?<state>\S+)\s+(?<idle>\S+)\s+(?<logon>\S.*?)\s*$'
    foreach ($line in $Lines) {
        if ($line -notmatch "^\s?>?(?<user>\S+(?: \S+)*)\s{2,}$columns" -and $line -notmatch "^\s?>?(?<user>\S+)\s+$columns") { continue }
        # The next -match replaces $Matches.
        $parts = $Matches.Clone()
        [pscustomobject]@{
            UserName    = $parts.user
            # By key: a disconnected session has no name, nor its group in $Matches.
            SessionName = "$($parts['session'])"
            Id          = [int]$parts.id
            # A session with a name has a screen to join: in any language, a disconnected one has none.
            Active      = [bool]"$($parts['session'])"
            State       = $parts.state
            StateText   = if ($parts['session']) { Tr 'Active' } else { Tr 'Déconnectée' }
            Idle        = if ($parts.idle -in 'none', 'aucun', '.') { '' } else { $parts.idle }
            LogonTime   = $parts.logon
        }
    }
}

function Get-SessionQueryProblem([string]$Text) {
    # quser gives the same exit code for everything: its errors are known by the codes its text holds in every language,
    # else by the text. Nobody logged on (Problem is $false) has no code: by its text alone, in English or French.
    switch -Regex ($Text) {
        '0x00000005|\[5\]' { return @{ Problem = $true; Message = Tr "Accès refusé : il faut être administrateur de l'ordinateur." } }
        '0x000006BA|\[1722\]' {
            return @{ Problem = $true; Message = Tr "L'ordinateur ne répond pas : il est éteint ou injoignable, ou il refuse les requêtes de sessions à distance (AllowRemoteRPC à 0, ou pare-feu)." }
        }
        'No User exists|Aucun utilisateur' { return @{ Problem = $false; Message = Tr "Personne n'a de session ouverte sur cet ordinateur." } }
        # Its accents matched by any letter: this pattern isn't shown.
        'Access is denied|Acc.s refus.' { return @{ Problem = $true; Message = Tr "Accès refusé : il faut être administrateur de l'ordinateur." } }
        'RPC' {
            return @{ Problem = $true; Message = Tr "L'ordinateur ne répond pas : il est éteint ou injoignable, ou il refuse les requêtes de sessions à distance (AllowRemoteRPC à 0, ou pare-feu)." }
        }
        default { return @{ Problem = $true; Message = Tr 'Les sessions ouvertes sur cet ordinateur n''ont pas pu être lues.' } }
    }
}

function Select-ShadowSession($Sessions) {
    # $null selects none.
    $Sessions | Where-Object Active | Select-Object -First 1
}

$script:ShadowDialogXaml = @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Padding="18" Background="{DynamicResource R.Bg}" TextElement.Foreground="{DynamicResource R.Text}">
  <StackPanel Width="630">
    <TextBlock x:Name="shadow_question" FontSize="15" FontWeight="{DynamicResource R.FontWeightStrong}" TextWrapping="Wrap"/>
    <TextBlock Style="{StaticResource Txt.Muted}" Margin="0,6,0,0" TextWrapping="Wrap"
               Text="Vous voyez l'écran en même temps que la personne, qui doit d'abord accepter."/>
    <Border Style="{StaticResource Card}" Margin="0,14,0,0">
      <DataGrid x:Name="shadow_grid" AutoGenerateColumns="False" IsReadOnly="True" CanUserSortColumns="False" CanUserResizeColumns="True"
                CanUserAddRows="False" CanUserDeleteRows="False" SelectionMode="Single" SelectionUnit="FullRow" HeadersVisibility="Column"
                GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="{DynamicResource R.Border}" Background="Transparent" RowBackground="Transparent"
                Foreground="{DynamicResource R.Text}" BorderThickness="0" RowHeight="34" Margin="1" MaxHeight="240"
                RowStyle="{StaticResource Grid.Row}" CellStyle="{StaticResource Grid.Cell}" ColumnHeaderStyle="{StaticResource Grid.Header}">
        <DataGrid.Columns>
          <DataGridTextColumn Header="Utilisateur" Binding="{Binding UserName}" Width="*" ElementStyle="{StaticResource Grid.Text.Strong}"/>
          <DataGridTextColumn Header="Session" Binding="{Binding SessionName}" Width="100" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="ID" Binding="{Binding Id}" Width="44" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="État" Binding="{Binding StateText}" Width="104" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="Inactivité" Binding="{Binding Idle}" Width="84" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="Ouverte le" Binding="{Binding LogonTime}" Width="130" ElementStyle="{StaticResource Grid.Text}"/>
        </DataGrid.Columns>
      </DataGrid>
    </Border>
    <TextBlock x:Name="shadow_problem" Margin="0,10,0,0" TextWrapping="Wrap" Foreground="{DynamicResource R.WarnText}" Visibility="Collapsed"/>
    <CheckBox x:Name="shadow_control" Margin="0,14,0,0" IsChecked="True" Content="Contrôler la souris et le clavier (sinon, voir seulement)"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
      <Button x:Name="shadow_ok" AutomationProperties.Name="Prendre la main" Style="{StaticResource Btn.Primary}" MinWidth="110" IsDefault="True">
        <StackPanel Orientation="Horizontal">{{icon:screenshare}}<TextBlock Text="Prendre la main" Margin="8,0,0,0"/></StackPanel>
      </Button>
      <Button x:Name="dialog_cancel" MinWidth="90" Margin="8,0,0,0" IsCancel="True" Content="Annuler"/>
    </StackPanel>
  </StackPanel>
</Border>
'@

function Update-ShadowDialog($State) {
    $session = $State.Grid.SelectedItem
    $problem = if (-not $session) { Tr 'Choisissez une session.' }
               elseif (-not $session.Active) { (Tr "La session de {0} est déconnectée : il n'y a pas d'écran à voir. Elle peut être rejointe une fois que la personne se reconnecte.") -f $session.UserName }
    $State.Problem.Text = $problem
    $State.Problem.Visibility = ConvertTo-Visibility ([bool]$problem)
    $State.Ok.IsEnabled = -not $problem
}

function Show-ShadowDialog($Computer, $Sessions, $Owner, $Icon) {
    # Returns the Id of the session to join and whether to Control it, or $null for Annuler.
    $root = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:ShadowDialogXaml))
    $dialog = [System.Windows.Window]::new()
    $dialog.Title = Tr 'Prendre la main'
    $dialog.Icon = $Icon
    $dialog.Owner = $Owner
    $dialog.SizeToContent = 'WidthAndHeight'
    $dialog.ResizeMode = 'NoResize'
    $dialog.ShowInTaskbar = $false
    $dialog.WindowStartupLocation = 'CenterOwner'
    $dialog.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
    $dialog.Content = $root
    Set-WindowChrome $dialog

    $state = @{ Grid = $root.FindName('shadow_grid'); Problem = $root.FindName('shadow_problem'); Ok = $root.FindName('shadow_ok'); Control = $root.FindName('shadow_control') }
    $dialog.Tag = $state
    $root.FindName('shadow_question').Text = if (@($Sessions).Count -eq 1) { (Tr 'Une session est ouverte sur {0} :') -f $Computer.ComputerName }
                                             else { (Tr '{0} sessions sont ouvertes sur {1} :') -f @($Sessions).Count, $Computer.ComputerName }
    $state.Grid.ItemsSource = @($Sessions)
    $state.Grid.SelectedItem = Select-ShadowSession $Sessions
    Update-ShadowDialog $state

    $state.Grid.Add_SelectionChanged({ param($grid) Update-ShadowDialog ([System.Windows.Window]::GetWindow($grid).Tag) })
    $state.Ok.Add_Click({ param($button) [System.Windows.Window]::GetWindow($button).DialogResult = $true })
    $dialog.Add_ContentRendered({ param($window) $null = $window.Tag.Grid.Focus() })

    $script:search.Dialogs++
    try { $confirmed = $dialog.ShowDialog() }
    finally { $script:search.Dialogs-- }
    $session = $state.Grid.SelectedItem
    if (-not $confirmed -or -not $session -or -not $session.Active) { return $null }
    @{ Id = $session.Id; Control = [bool]$state.Control.IsChecked }
}

function Start-ShadowSession($Computer, [string]$FakeModule) {
    # The whole is given a little more than quser, to hear its timeout.
    $parameters = @{ HostName = $Computer.HostName; FakeModule = $FakeModule; TimeoutSeconds = (Get-SessionQueryTimeout) }
    Start-BackgroundAction $script:SessionQueryScript $parameters ((Get-SessionQueryTimeout) + 5) {
        param($output, $failure, $computer)
        $name = $computer.ComputerName
        $title = Tr 'Prendre la main'
        $answer = @($output)[-1]
        if (-not $failure -and $answer -and $answer.TimedOut) { $failure = (Tr 'pas de réponse après {0} secondes (ordinateur éteint ou injoignable ?)') -f (Get-SessionQueryTimeout) }
        # An RPC error stays a dialog below: the computer may be on and only refuse to list its sessions
        # (AllowRemoteRPC).
        if ($failure -and (Test-RemoteUnreachable $failure)) {
            Show-UnreachableNotice $title $name $failure
            return
        }
        if ($failure) {
            Show-ActionReport @((Tr '✖ {0} : {1}') -f $name, $failure) -Title $title
            return
        }
        $text = "$($answer.Text)".Trim()
        $sessions = @(ConvertFrom-QuserOutput ($text -split '\r?\n'))
        if (-not $sessions.Count) {
            $reason = Get-SessionQueryProblem $text
            if ($reason.Problem) { Show-Dialog -Title $title -Message ((Tr '✖ {0} : {1}') -f $name, $reason.Message) -Details $text }
            else { Show-Dialog -Title $title -Message ((Tr '{0} : {1}') -f $name, $reason.Message) }
            return
        }
        $choice = Show-ShadowDialog $computer $sessions $win $windowIcon
        if (-not $choice) { return }
        $arguments = "/v:$($computer.HostName) /shadow:$($choice.Id)"
        if ($choice.Control) { $arguments += ' /control' }
        Start-RemoteTool $title 'mstsc.exe' $arguments $computer
    } $Computer
}

# Utilisateurs connectés…: quser on up to 32 computers at a time. Each answer is queued in $Answers as it comes, by the
# computer's Id, so one that is switched off holds up nobody. Each has $Timeout seconds of its own. One script watches
# them all: a runspace per computer cost 2 s for 16. $Control.Stop: the window was closed.
$script:ConnectedUserScript = {
    param($Computers, [string]$Query, [string]$FakeModule, [int]$Timeout, $Answers, $Control, [string]$StopShell,
          [string]$Program = [System.IO.Path]::Combine([Environment]::SystemDirectory, 'quser.exe'))
    $encoding = [System.Text.Encoding]::GetEncoding([System.Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
    $waiting = [System.Collections.Generic.Queue[object]]::new([object[]]@($Computers))
    $running = [System.Collections.Generic.List[object]]::new()
    $answer = { param($Id, $Text, $TimedOut, $Failure) $Answers.Enqueue([pscustomobject]@{ Id = $Id; Text = "$Text".Trim(); TimedOut = $TimedOut; Failure = "$Failure" }) }
    $stop = {
        param($Job)
        if ($Job.Shell) {
            # The fake AD's quser isn't a process to stop: left to end on its own.
            & ([scriptblock]::Create($StopShell)) $Job.Shell
            return
        }
        try { $Job.Process.Kill() } catch { Write-Verbose "quser already ended: $_" }
        $Job.Process.Dispose()
    }
    try {
        while (($waiting.Count -or $running.Count) -and -not $Control.Stop) {
            # A few at a time: the first answers aren't kept waiting while the others start.
            for ($i = 0; $i -lt 4 -and $waiting.Count -and $running.Count -lt 32; $i++) {
                $computer = $waiting.Dequeue()
                $job = @{ Id = $computer.Id; Shell = $null; Process = $null; Watch = [System.Diagnostics.Stopwatch]::StartNew() }
                try {
                    if ($FakeModule) {
                        $job.Shell = [powershell]::Create()
                        $null = $job.Shell.AddScript($Query).AddArgument($computer.HostName).AddArgument($FakeModule).AddArgument(0)
                        $job.Handle = $job.Shell.BeginInvoke()
                    }
                    else {
                        $start = [System.Diagnostics.ProcessStartInfo]::new($Program)
                        $start.ArgumentList.Add("/server:$($computer.HostName)")
                        $start.UseShellExecute = $false
                        $start.CreateNoWindow = $true
                        $start.RedirectStandardError = $true
                        $start.RedirectStandardOutput = $true
                        $start.StandardErrorEncoding = $encoding
                        $start.StandardOutputEncoding = $encoding
                        $job.Process = [System.Diagnostics.Process]::Start($start)
                        $job.Errors = $job.Process.StandardError.ReadToEndAsync()
                        $job.Output = $job.Process.StandardOutput.ReadToEndAsync()
                    }
                    $running.Add($job)
                }
                catch { & $answer $computer.Id '' $false $_.Exception.Message }
            }
            foreach ($job in @($running)) {
                $ended = if ($job.Shell) { $job.Handle.IsCompleted } else { $job.Process.HasExited }
                if (-not $ended -and $job.Watch.Elapsed.TotalSeconds -lt $Timeout) { continue }
                $null = $running.Remove($job)
                if (-not $ended) {
                    & $stop $job
                    & $answer $job.Id '' $true
                    continue
                }
                $failure = ''
                $text = try {
                    if ($job.Shell) { @($job.Shell.EndInvoke($job.Handle))[0].Text } else { "$($job.Output.Result)$($job.Errors.Result)" }
                }
                catch { $failure = $_.Exception.Message }
                if ($job.Shell) { $job.Shell.Dispose() } else { $job.Process.Dispose() }
                & $answer $job.Id $text $false $failure
            }
            if ($running.Count) { Start-Sleep -Milliseconds 30 }
        }
    }
    finally { foreach ($job in $running) { & $stop $job } }
}.ToString()

function Get-SessionQueryTimeout {
    [int]((Get-TestHook SESSION_TIMEOUT) ?? 25)
}

function Format-SessionIdle([string]$Idle) {
    # 12 (minutes), 1:05 (hours and minutes), 2+03:10 (days). Otherwise as quser says it.
    switch -Regex ($Idle) {
        '^(\d+)$' { return '{0} min' -f [int]$Matches[1] }
        '^(\d+):(\d+)$' { return '{0} h {1} min' -f [int]$Matches[1], [int]$Matches[2] }
        '^(\d+)\+(\d+):\d+$' { return (Tr '{0} j {1} h') -f [int]$Matches[1], [int]$Matches[2] }
        default { return $Idle }
    }
}

function Format-SessionAbout($Session) {
    # « active, console, inactive depuis 12 min, ouverte le … ».
    $state = if ($Session.Active) { Tr 'active' } elseif (-not $Session.SessionName) { Tr 'déconnectée' } else { $Session.State }
    @(
        $state
        if ($Session.SessionName) { $Session.SessionName }
        if ($Session.Idle) { (Tr 'inactive depuis {0}') -f (Format-SessionIdle $Session.Idle) }
        (Tr 'ouverte le {0}') -f $Session.LogonTime
    ) -join ', '
}

function Format-ConnectedUser([string]$Name, [string]$Text, [int]$TimedOutAfter) {
    # « ✔ ORD-01 : accueil (active, console, …) · jebertrand (déconnectée, …) », « ORD-08 : Personne n'a de session… »
    # (no mark), or « ✖ ORD-06 : Accès refusé… ». $TimedOutAfter: the seconds it was given, when it didn't answer.
    if ($TimedOutAfter) { return (Tr '✖ {0} : {1}') -f $Name, ((Tr 'pas de réponse après {0} secondes (ordinateur éteint ou injoignable ?)') -f $TimedOutAfter) }
    $sessions = @(ConvertFrom-QuserOutput ($Text -split '\r?\n'))
    if (-not $sessions.Count) {
        $reason = Get-SessionQueryProblem $Text
        if ($reason.Problem) { return (Tr '✖ {0} : {1}') -f $Name, $reason.Message }
        return (Tr '{0} : {1}') -f $Name, $reason.Message
    }
    $users = foreach ($session in $sessions) { '{0} ({1})' -f $session.UserName, (Format-SessionAbout $session) }
    (Tr '✔ {0} : {1}') -f $Name, ($users -join ' · ')
}

# The columns of Utilisateurs connectés…: the widths of all but the last are shared by the header and every computer's
# table, so they line up. The last one takes the rest, where a long logon time wraps instead of being cut.
$script:SessionColumnsXaml = '<Grid.ColumnDefinitions><ColumnDefinition Width="Auto" SharedSizeGroup="SessionUser"/><ColumnDefinition Width="Auto" SharedSizeGroup="SessionState"/>' +
    '<ColumnDefinition Width="Auto" SharedSizeGroup="SessionName"/><ColumnDefinition Width="Auto" SharedSizeGroup="SessionIdle"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>'

function New-SessionList {
    # The header stays in place above the computers, which scroll. Its parts: Content, Header, Rows and Copy.
    $x = { param($value) ConvertTo-XamlValue $value }
    $column = 0
    $headers = foreach ($name in (Tr 'Utilisateur'), (Tr 'État'), (Tr 'Session'), (Tr 'Inactivité'), (Tr 'Ouverte le')) {
        "<TextBlock Grid.Column=`"$column`" Style=`"{StaticResource Txt.Label}`" Margin=`"0,0,14,0`" Text=`"$(& $x $name)`"/>"
        $column++
    }
    # The dialog's own text and buttons need about 260: on a small screen, the list is what gets shorter.
    $height = [Math]::Max(160, [Math]::Min(460, [System.Windows.SystemParameters]::WorkArea.Height / $script:UiScale.ScaleY - 300))
    $content = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @"
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
<Border Style="{StaticResource Card}" ClipToBounds="True" Grid.IsSharedSizeScope="True">
  <DockPanel>
    <Border x:Name="session_header" DockPanel.Dock="Top" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,0,0,1" Padding="38,8,12,8">
      <Grid>$script:SessionColumnsXaml$($headers -join '')</Grid>
    </Border>
    <ScrollViewer MaxHeight="$($height.ToString([cultureinfo]::InvariantCulture))" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="session_rows" Margin="0,-1,0,0"/></ScrollViewer>
  </DockPanel>
</Border>
<Button x:Name="report_copy" Style="{StaticResource Btn.Ghost}" Padding="8,2" MinHeight="0" FontSize="12" Margin="0,8,0,0" HorizontalAlignment="Left"
        ToolTip="Copier toutes les lignes" AutomationProperties.Name="Copier toutes les lignes">
  <StackPanel Orientation="Horizontal">{{icon:copy:14}}<TextBlock Text="Copier" Margin="6,0,0,0"/></StackPanel>
</Button>
</StackPanel>
"@))
    $copy = $content.FindName('report_copy')
    $copy.Add_Click({ param($button) Show-CopyFeedback $button (Set-ClipboardText $button.CommandParameter) })
    @{ Content = $content; Header = $content.FindName('session_header'); Rows = $content.FindName('session_rows'); Copy = $copy }
}

function New-SessionRow($Entry, [int]$Index) {
    # A computer: its name, then its sessions as a table, or why it has none.
    $x = { param($value) ConvertTo-XamlValue $value }
    $icon, $color = switch ($Entry.Kind) {
        'Sessions' { 'checkcircle', 'R.SuccessText' }
        'Failed' { 'xcircle', 'R.DangerText' }
        'Waiting' { 'history', 'R.Muted' }
        default { 'info', 'R.Muted' }
    }
    $sessions = @($Entry.Sessions)
    $detail = if (-not $sessions.Count) { $Entry.Detail } elseif ($sessions.Count -eq 1) { Tr '1 session' } else { (Tr '{0} sessions') -f $sessions.Count }
    $shadow = if (@($sessions | Where-Object Active).Count) {
        "<TextBlock DockPanel.Dock=`"Right`" Margin=`"14,0,0,0`"><Hyperlink x:Name=`"shadow`" AutomationProperties.AutomationId=`"session_shadow_$Index`"><Run Text=`"$(& $x (Tr 'Prendre la main…'))`"/></Hyperlink></TextBlock>"
    }
    $table = if ($sessions.Count) {
        $row = 0
        $cells = foreach ($session in $sessions) {
            # Someone at the screen stands out from a session left behind.
            $style = if ($session.Active) { '' } else { ' Style="{StaticResource Txt.Muted}"' }
            $dot = if ($session.Active) { 'Fill="{DynamicResource R.SuccessText}"' } else { 'Stroke="{DynamicResource R.Muted}"' }
            "<TextBlock Grid.Row=`"$row`" Margin=`"0,3,14,3`" MaxWidth=`"170`" TextWrapping=`"Wrap`"><Hyperlink x:Name=`"user$row`" AutomationProperties.AutomationId=`"session_user_$($Index)_$($session.Id)`" ToolTip=`"$(& $x (Tr 'Propriétés…'))`"><Run Text=`"$(& $x $session.UserName)`"/></Hyperlink></TextBlock>"
            "<StackPanel Grid.Row=`"$row`" Grid.Column=`"1`" Orientation=`"Horizontal`" VerticalAlignment=`"Top`" Margin=`"0,3,14,3`"><Ellipse Width=`"7`" Height=`"7`" Margin=`"0,1,6,0`" VerticalAlignment=`"Center`" $dot/><TextBlock$style Text=`"$(& $x $session.StateText)`"/></StackPanel>"
            $column = 2
            foreach ($text in $session.SessionName, (Format-SessionIdle $session.Idle), $session.LogonTime) {
                "<TextBlock$style Grid.Row=`"$row`" Grid.Column=`"$column`" Margin=`"0,3,$(if ($column -lt 4) { 14 } else { 0 }),3`" TextWrapping=`"Wrap`" Text=`"$(& $x $text)`"/>"
                $column++
            }
            $row++
        }
        "<Grid Margin=`"26,5,0,0`">$script:SessionColumnsXaml<Grid.RowDefinitions>$('<RowDefinition Height="Auto"/>' * $sessions.Count)</Grid.RowDefinitions>$($cells -join '')</Grid>"
    }
    $element = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @"
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,1,0,0" Padding="12,9">
  <StackPanel>
    <DockPanel>
      <Border VerticalAlignment="Top" Margin="0,1,10,0" TextElement.Foreground="{DynamicResource $color}">{{icon:$($icon):16}}</Border>
      $shadow
      <TextBlock Text="$(& $x $Entry.Computer.ComputerName)" FontWeight="{DynamicResource R.FontWeightStrong}" Margin="0,0,10,0"/>
      <TextBlock Text="$(& $x $detail)" Style="{StaticResource Txt.Muted}" TextWrapping="Wrap"/>
    </DockPanel>
    $table
  </StackPanel>
</Border>
"@))
    # A screen reader would say the row's type.
    [System.Windows.Automation.AutomationProperties]::SetName($element, $Entry.Line)
    for ($i = 0; $i -lt $sessions.Count; $i++) {
        $link = $element.FindName("user$i")
        $link.Tag = @{ Login = $sessions[$i].UserName; Domain = $Entry.Computer.Domain }
        $link.Add_Click({ param($link) Register-SessionLink $link })
    }
    if ($shadow) {
        $link = $element.FindName('shadow')
        $link.Tag = $Entry.Computer
        $link.Add_Click({ param($link) Register-SessionLink $link })
    }
    $element
}

function Register-SessionLink($Link) {
    # Followed once the click has returned: what it opens is a modal window, and a click through UI Automation would
    # wait with it.
    $script:SessionLinkClicked = $Link
    $null = $Link.Dispatcher.BeginInvoke([Action]{ Invoke-SessionLink })
}

function Invoke-SessionLink {
    $link = $script:SessionLinkClicked
    $script:SessionLinkClicked = $null
    if (-not $link) { return }
    $report = [System.Windows.Window]::GetWindow($link.Parent)
    if ($link.Tag -is [hashtable]) {
        Open-SessionUser $link.Tag.Login $link.Tag.Domain $report
        return
    }
    $report.Close()
    Start-ShadowSession $link.Tag $script:fakeADModule
}
$script:SessionLinkClicked = $null

function Open-SessionUser([string]$Login, [string]$Domain, $Owner) {
    # In the computer's domain first, then the forest's others. A local account of the computer is in none.
    if ($Owner.Cursor -eq [System.Windows.Input.Cursors]::Wait) { return }
    $Owner.Cursor = [System.Windows.Input.Cursors]::Wait
    $filter = "(&(objectCategory=person)(objectClass=user)(sAMAccountName=$(Get-LdapText $Login)))"
    $domains = @(@($Domain) + @($script:domainList | Where-Object { $_ -ne $Domain }) | Where-Object { $_ })
    try {
        Start-UserRowRead $filter $domains -Context @{ Owner = $Owner; Login = $Login } -OnDone {
            param($context, $row, $problem)
            $report = $context.Owner
            $report.ClearValue([System.Windows.FrameworkElement]::CursorProperty)
            if (-not $report.IsVisible) { return }
            if ($row) {
                Show-UserDetail $row $report $script:windowIcon
                return
            }
            $message = if ($problem) { (Tr '✖ {0} : propriétés non lues ({1})') -f $context.Login, $problem }
                       else { (Tr "{0} n'est un compte d'aucun domaine de la forêt : sans doute un compte local de l'ordinateur.") -f $context.Login }
            Show-Dialog -Title (Tr 'Utilisateurs connectés') -Icon 'info' -Owner $report -Message $message
        }
    }
    catch {
        $Owner.ClearValue([System.Windows.FrameworkElement]::CursorProperty)
        Show-Dialog -Title (Tr 'Utilisateurs connectés') -Icon 'info' -Owner $Owner -Message ((Tr '✖ {0} : propriétés non lues ({1})') -f $Login, $_.Exception.Message)
    }
}

function Get-ConnectedUserEntry($Computer, $Answer) {
    # A computer's part of the report. $Answer: ConnectedUserScript's, $null while it's waited for. Line: the same as a
    # sentence, for screen readers.
    if (-not $Answer) {
        $detail = Tr 'en attente de sa réponse…'
        return @{ Computer = $Computer; Kind = 'Waiting'; Sessions = @(); Detail = $detail; Line = (Tr '{0} : {1}') -f $Computer.ComputerName, $detail; Round = 0; Row = $null }
    }
    $timedOut = if ($Answer.TimedOut) { Get-SessionQueryTimeout } else { 0 }
    $line = if ($Answer.Failure) { (Tr '✖ {0} : {1}') -f $Computer.ComputerName, $Answer.Failure } else { Format-ConnectedUser $Computer.ComputerName $Answer.Text $timedOut }
    $reason = if (-not $timedOut) { Get-SessionQueryProblem $Answer.Text }
    @{
        Computer = $Computer
        Kind     = if ($line.StartsWith('✔')) { 'Sessions' } elseif ($line.StartsWith('✖')) { 'Failed' } else { 'Nobody' }
        Sessions = @(if (-not $timedOut) { ConvertFrom-QuserOutput ($Answer.Text -split '\r?\n') })
        Detail   = if ($timedOut) { (Tr 'pas de réponse après {0} secondes (ordinateur éteint ou injoignable ?)') -f $timedOut } elseif ($Answer.Failure) { $Answer.Failure } else { $reason.Message }
        Line     = $line
        Round    = 0
        Row      = $null
    }
}

function Get-ConnectedUserOrder($Entries) {
    # The entries' indexes as shown: those with sessions, those nobody is logged on, those waited for, then the failures.
    # A computer with sessions that answers later (Round) goes after the ones already shown: a link never moves under
    # the mouse.
    $rank = @{ Sessions = 0; Nobody = 1; Waiting = 2; Failed = 3 }
    @(0..($Entries.Count - 1) | Sort-Object { $rank[$Entries[$_].Kind] }, { if ($Entries[$_].Kind -eq 'Sessions') { $Entries[$_].Round } else { 0 } }, { $_ })
}

function Update-ConnectedUserList($View) {
    # Draws what changed only, so that the scroll position and the focus stay.
    $order = @(Get-ConnectedUserOrder $View.Entries)
    $rows = $View.List.Rows.Children
    for ($place = 0; $place -lt $order.Count; $place++) {
        $entry = $View.Entries[$order[$place]]
        if (-not $entry.Row) { $entry.Row = New-SessionRow $entry $order[$place] }
        if ($place -lt $rows.Count -and [object]::ReferenceEquals($rows[$place], $entry.Row)) { continue }
        $rows.Remove($entry.Row)
        $rows.Insert($place, $entry.Row)
    }
    $withSessions = @($View.Entries | Where-Object Kind -eq 'Sessions').Count
    $waiting = @($View.Entries | Where-Object Kind -eq 'Waiting').Count
    $View.List.Header.Visibility = ConvertTo-Visibility ([bool]$withSessions)
    $count = $View.Entries.Count
    $View.Message = if ($count -eq 1) { '' }
                    elseif ($waiting) { (Tr 'Réponses reçues : {0} sur {1}…') -f ($count - $waiting), $count }
                    else { (Tr 'Sessions ouvertes sur {0} des {1} ordinateurs.') -f $withSessions, $count }
    $lines = @($order | ForEach-Object { $View.Entries[$_].Line })
    $View.List.Copy.CommandParameter = $lines -join "`r`n"
    $View.MessageName = @(@($View.Heading, $View.Message, (Format-ComputerList $lines)) -ne '') -join "`n"
    $window = [System.Windows.Window]::GetWindow($View.List.Content)
    if (-not $window) { return }
    $block = [System.Windows.LogicalTreeHelper]::FindLogicalNode($window, 'dialog_message')
    if ($View.Message) { $block.Text = $View.Message }
    [System.Windows.Automation.AutomationProperties]::SetName($block, $View.MessageName)
}

function Update-ConnectedUserView($View) {
    # The answers that came since the last time. The window opens once they're all there, or after 1.5 s with those that are.
    if ($View.Closed) { return }
    $changed = $false
    $answer = $null
    if ($View.Opened) { $View.Round++ }
    while ($View.Answers.TryDequeue([ref]$answer)) {
        $before = $View.Entries[$answer.Id]
        if ($before.Row) { $View.List.Rows.Children.Remove($before.Row) }
        $entry = Get-ConnectedUserEntry $before.Computer $answer
        $entry.Round = $View.Round
        $View.Entries[$answer.Id] = $entry
        $changed = $true
    }
    $waiting = @($View.Entries | Where-Object Kind -eq 'Waiting').Count
    if (-not $waiting) { $View.Timer.Stop() }
    if ($View.Opened) {
        if ($changed -and $View.List) { Update-ConnectedUserList $View }
        return
    }
    if ($waiting -and $View.Watch.Elapsed.TotalSeconds -lt 1.5) { return }
    $View.Opened = $true
    # Not from the timer's own tick, which the window would hold: the next answers couldn't come.
    $script:ConnectedUserViews.Enqueue($View)
    $null = $View.Timer.Dispatcher.BeginInvoke([Action]{ Open-ConnectedUserView $script:ConnectedUserViews.Dequeue() })
}
$script:ConnectedUserViews = [System.Collections.Generic.Queue[object]]::new()

function Open-ConnectedUserView($View) {
    $View.List = New-SessionList
    Update-ConnectedUserList $View
    try {
        Show-Dialog -Title (Tr 'Utilisateurs connectés') -Heading $View.Heading -Message $View.Message -Icon 'user' -Content $View.List.Content -Width 740 -MessageName $View.MessageName
    }
    finally {
        # The computers still waited for are given up.
        $View.Closed = $true
        $View.Control.Stop = $true
        $View.Timer.Stop()
    }
}

function Show-ConnectedUser($Computers, [string]$FakeModule) {
    $Computers = @($Computers)
    $inputs = for ($i = 0; $i -lt $Computers.Count; $i++) { [pscustomobject]@{ Id = $i; HostName = $Computers[$i].HostName } }
    $view = @{
        Entries = @($Computers | ForEach-Object { Get-ConnectedUserEntry $_ $null })
        Heading = if ($Computers.Count -eq 1) { (Tr 'Qui est connecté à {0} ?') -f $Computers[0].ComputerName } else { (Tr 'Qui est connecté à ces {0} ordinateurs ?') -f $Computers.Count }
        Message = ''; MessageName = ''; List = $null; Round = 0; Opened = $false; Closed = $false
        Answers = [System.Collections.Concurrent.ConcurrentQueue[object]]::new()
        Control = [hashtable]::Synchronized(@{ Stop = $false })
        Watch   = [System.Diagnostics.Stopwatch]::StartNew()
        Timer   = [System.Windows.Threading.DispatcherTimer]::new()
    }
    $view.Timer.Interval = [timespan]::FromMilliseconds(100)
    $view.Timer.Tag = $view
    $view.Timer.Add_Tick({ param($timer) Update-ConnectedUserView $timer.Tag })
    # Each computer has its own time: the whole lasts at most that, per 32, and a little more.
    $timeout = ((Get-SessionQueryTimeout) + 10) * [math]::Ceiling($Computers.Count / 32)
    $parameters = @{ Computers = @($inputs); Query = $script:SessionQueryScript; FakeModule = $FakeModule; Timeout = (Get-SessionQueryTimeout); Answers = $view.Answers; Control = $view.Control
                     StopShell = ${function:Stop-Shell}.ToString() }
    Start-BackgroundAction $script:ConnectedUserScript $parameters $timeout {
        param($output, $failure, $view)
        if ($view.Closed) { return }
        # Those the script never answered for, as it failed: none is left waiting.
        Update-ConnectedUserView $view
        for ($i = 0; $i -lt $view.Entries.Count; $i++) {
            if ($view.Entries[$i].Kind -eq 'Waiting') { $view.Answers.Enqueue([pscustomobject]@{ Id = $i; Text = ''; TimedOut = $false; Failure = "$failure" }) }
        }
        if ($view.Answers.Count) { Update-ConnectedUserView $view }
    } $view
    $view.Timer.Start()
}

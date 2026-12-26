# The bar at the bottom of the window and what's kept in it: a check of Caractéristiques' toast, the kept toasts of
# other actions (gpupdate under way, Paramètres unreadable) that one covers, which come back once none runs, and the
# copies that are over once their action went on. Without the window: Show-ActionNotice stands in, with the main
# script's bookkeeping (Set-NoticeState), and the toast is a plain object.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    # The main script and ComputerActions.ps1 load only with the window: their functions alone, from their source.
    $sources = @(
        @{ Path = $script:RepereMainScript; Names = 'Set-NoticeState', 'Remove-ReplacedNotice', 'Hide-ActionNotice', 'Show-KeptNoticeSince', 'Close-ActionNotice', 'Restore-ReplacedNotice' }
        @{ Path = (Join-Path $script:RepereSource 'ComputerActions.ps1'); Names = 'Show-SpecsCheckNotice', 'Exit-SpecsCheck', 'Show-RunningSpecsCheckNotice', 'Show-KeptNotice', 'Complete-WinRMEnable' }
    )
    foreach ($source in $sources) {
        $ast = Get-RepereScriptAst $source.Path
        foreach ($name in $source.Names) {
            $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
    }

    function Show-ActionNotice([string]$Title, [string]$Text, [string]$Details, [switch]$Persist, [string]$Owner, [switch]$Check, [switch]$Quiet) {
        # The main script's, without WPF: its bookkeeping, then what the bar shows, kept in Shown.
        Set-NoticeState $Title $Text $Details $Owner ([bool]$Check) ([bool]$Persist)
        $script:toastText.Text = $Text
        $script:toast.Visibility = 'Visible'
        $script:noticePersists = [bool]$Persist
        $script:Shown.Add([pscustomobject]@{ Text = $Text; Quiet = [bool]$Quiet })
    }

    function Reset-Notice {
        # A restore the last test left waiting, run before its state goes.
        Invoke-Idle
        $script:noticePersists = $false
        $script:noticeShown, $script:noticeIsCheck, $script:noticeIsRestored, $script:noticeCount = $null, $false, $false, 0
        $script:noticeReplaced = [System.Collections.Generic.List[object]]::new()
        $script:SpecsChecks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $script:WinRMEnabling = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $script:SpecsCheckNotices = @{}
        $script:SpecsCheckNoticeShown = @{ HostName = ''; Text = '' }
        $script:toast = [pscustomobject]@{ Visibility = 'Collapsed' }
        $script:toastText = [pscustomobject]@{ Text = '' }
        $script:win = [pscustomobject]@{ Dispatcher = [System.Windows.Threading.Dispatcher]::CurrentDispatcher; Cursor = $null }
        $script:win | Add-Member ScriptMethod ClearValue { param($property) $this.Cursor = $null }
        $script:Shown = [System.Collections.Generic.List[object]]::new()
        $script:noticeTimer = [pscustomobject]@{} | Add-Member ScriptMethod Stop {} -PassThru
    }

    function Invoke-Idle {
        # What waits for the window's thread to be free (Hide-ActionNotice's restore), run.
        $frame = [System.Windows.Threading.DispatcherFrame]::new()
        $null = [System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ApplicationIdle, [Action]{ $frame.Continue = $false }.GetNewClosure())
        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
    }

    function Invoke-Fade {
        # A notice's few seconds over: the main script's tick hides it, then ComputerActions.ps1's brings back what's kept.
        $script:toast.Visibility = 'Collapsed'
        $null = Show-KeptNotice
    }

    function Start-Check([string]$HostName) {
        $null = $script:SpecsChecks.Add($HostName)
        Show-SpecsCheckNotice $HostName "Connexion à $HostName…"
    }

    function Get-LastShown { $script:Shown[$script:Shown.Count - 1] }

    function Get-Bar { if ($script:toast.Visibility -eq 'Visible') { $script:toastText.Text } else { '' } }
}

Describe 'What the bar keeps, and gives back' {
    BeforeEach { Reset-Notice }
    # A restore the last test left waiting, run while its functions are still here: the next file's tests would run it.
    AfterAll { Invoke-Idle }

    It 'Is wired in the window: × closes through Close-ActionNotice, and ComputerActions.ps1''s tick comes after the one that hides' {
        # The tick that brings back what's kept must run after the one that hides the notice: registered later, from
        # ComputerActions.ps1, dot-sourced after the main script's.
        $main = Get-Content $script:RepereMainScript -Raw
        $main | Should -Match ([regex]::Escape("`$root.FindName('toast_close').Add_Click({ Close-ActionNotice })"))
        $main.IndexOf('$noticeTimer.Add_Tick(') | Should -BeLessThan $main.IndexOf('. "$PSScriptRoot\ComputerActions.ps1"')
        $main.IndexOf('$noticeTimer.Add_Tick(') | Should -BeGreaterThan -1
        $actions = Get-Content (Join-Path $script:RepereSource 'ComputerActions.ps1') -Raw
        $actions | Should -Match ([regex]::Escape('$script:noticeTimer.Add_Tick({ $null = Show-KeptNotice })'))
        $actions | Should -Not -Match 'toast_close'
    }

    It 'Doesn''t bring back a gpupdate under way once it''s over, though a check covered it' {
        Show-ActionNotice 'Forcer les stratégies' 'ORD-01 : en cours…' -Persist
        Start-Check 'ORD-02'
        # gpupdate's outcome, in place of its « en cours… », without Hide-ActionNotice.
        Show-ActionNotice 'Forcer les stratégies' '✔ ORD-01 : mise à jour lancée'
        Invoke-Fade
        Get-Bar | Should -BeExactly 'Connexion à ORD-02…'
        Exit-SpecsCheck 'ORD-02'
        Invoke-Idle
        Get-Bar | Should -BeExactly ''
        @($script:Shown | Where-Object Text -eq 'ORD-01 : en cours…').Count | Should -Be 1
    }

    It 'Brings back the toast a check covered once it ends, after its outcome fades' {
        Show-ActionNotice 'Paramètres' '✖ parametres.json illisible' -Persist
        Start-Check 'ORD-09'
        Exit-SpecsCheck 'ORD-09'
        Show-ActionNotice 'Caractéristiques' '✖ ORD-09 : hors ligne'
        # The outcome shown right after: not covered at once by what was kept.
        Invoke-Idle
        Get-Bar | Should -BeExactly '✖ ORD-09 : hors ligne'
        Invoke-Fade
        Get-Bar | Should -BeExactly '✖ parametres.json illisible'
        (Get-LastShown).Quiet | Should -BeTrue
    }

    It 'Brings it back at once when the check ends on a window, with no outcome in the bar' {
        Show-ActionNotice 'Paramètres' '✖ parametres.json illisible' -Persist
        Start-Check 'ORD-01'
        Exit-SpecsCheck 'ORD-01'
        Invoke-Idle
        Get-Bar | Should -BeExactly '✖ parametres.json illisible'
    }

    It 'Keeps every toast checks covered, and drops the one whose action ended meanwhile' {
        Show-ActionNotice 'Paramètres' '✖ parametres.json illisible' -Persist
        Start-Check 'ORD-01'
        Show-ActionNotice 'Caractéristiques' 'ORD-04 : activation de WinRM…' -Persist -Owner 'WinRM'
        Start-Check 'ORD-02'
        Hide-ActionNotice -Owner 'WinRM'
        Get-Bar | Should -BeExactly 'Connexion à ORD-02…'
        Exit-SpecsCheck 'ORD-02'
        Get-Bar | Should -BeExactly 'Connexion à ORD-01…'
        (Get-LastShown).Quiet | Should -BeTrue
        Exit-SpecsCheck 'ORD-01'
        Invoke-Idle
        Get-Bar | Should -BeExactly '✖ parametres.json illisible'
        $script:noticeReplaced.Count | Should -Be 0
    }

    It 'Leaves a check''s toast up when another action''s is over, and another''s kept toast when it isn''t that one' {
        Start-Check 'ORD-01'
        Hide-ActionNotice -Owner 'Déverrouiller'
        Get-Bar | Should -BeExactly 'Connexion à ORD-01…'
        Exit-SpecsCheck 'ORD-01'
        Show-ActionNotice 'Forcer les stratégies' '✖ ORD-01 : gpupdate a échoué (code 1)' -Persist
        Hide-ActionNotice -Owner 'WinRM'
        Get-Bar | Should -BeExactly '✖ ORD-01 : gpupdate a échoué (code 1)'
    }

    It 'Brings back a kept toast another action''s kept toast covered, once that one is over' {
        Show-ActionNotice 'Paramètres' '✖ parametres.json illisible' -Persist
        Show-ActionNotice 'Caractéristiques' 'ORD-04 : activation de WinRM…' -Persist -Owner 'WinRM'
        Hide-ActionNotice -Owner 'WinRM'
        Invoke-Idle
        Get-Bar | Should -BeExactly '✖ parametres.json illisible'
        (Get-LastShown).Quiet | Should -BeTrue
        # gpupdate under way over it, then its outcome, which fades.
        Show-ActionNotice 'Forcer les stratégies' 'ORD-01 : en cours…' -Persist
        Show-ActionNotice 'Forcer les stratégies' '✔ ORD-01 : mise à jour lancée'
        Invoke-Fade
        Get-Bar | Should -BeExactly '✖ parametres.json illisible'
        @($script:Shown | Where-Object Text -eq 'ORD-01 : en cours…').Count | Should -Be 1
    }

    It 'Leaves another write''s « en cours… » up, of the same action, once one is over; and hides nothing without an owner' {
        Show-ActionNotice 'Déverrouiller' 'mroy : en cours…' -Persist -Owner 'Déverrouiller mroy'
        Show-ActionNotice 'Déverrouiller' 'jdoe : en cours…' -Persist -Owner 'Déverrouiller jdoe'
        Hide-ActionNotice -Owner 'Déverrouiller mroy'
        Hide-ActionNotice
        Invoke-Idle
        Get-Bar | Should -BeExactly 'jdoe : en cours…'
        Hide-ActionNotice -Owner 'Déverrouiller jdoe'
        Get-Bar | Should -BeExactly ''
    }

    It 'Closed (×), a passing notice gives back what''s kept; a kept one goes with what''s under it' {
        Show-ActionNotice 'Paramètres' '✖ parametres.json illisible' -Persist
        Start-Check 'ORD-01'
        Show-ActionNotice 'Caractéristiques' '✖ ORD-02 : hors ligne'
        Close-ActionNotice
        Get-Bar | Should -BeExactly 'Connexion à ORD-01…'
        (Get-LastShown).Quiet | Should -BeTrue
        Close-ActionNotice
        Get-Bar | Should -BeExactly ''
        $script:noticeReplaced.Count | Should -Be 0
        $script:SpecsCheckNotices.Count | Should -Be 0
        Exit-SpecsCheck 'ORD-01'
        Invoke-Idle
        Get-Bar | Should -BeExactly ''
    }

    It 'Puts a running check''s toast back once another action''s kept toast is over, quietly' {
        Start-Check 'ORD-01'
        Show-ActionNotice 'Déverrouiller' 'mroy : en cours…' -Persist -Owner 'Déverrouiller mroy'
        Hide-ActionNotice -Owner 'Déverrouiller mroy'
        Get-Bar | Should -BeExactly ''
        Invoke-Idle
        Get-Bar | Should -BeExactly 'Connexion à ORD-01…'
        (Get-LastShown).Quiet | Should -BeTrue
    }

    It 'Leaves the pointer busy while something else the window waits on still runs (B15)' {
        # A LAPS read under way (Start-WindowRead), then a check and WinRM being turned on, each counted as they start.
        Enter-BusyWindow $script:win
        Start-Check 'ORD-01'
        Enter-BusyWindow $script:win
        $null = $script:WinRMEnabling.Add('ORD-02')
        Enter-BusyWindow $script:win
        Exit-SpecsCheck 'ORD-01'
        $script:win.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        Complete-WinRMEnable @{ HostName = 'ORD-02' }
        $script:win.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        # Ended twice, or a computer not being turned on: counted once.
        Exit-SpecsCheck 'ORD-01'
        Complete-WinRMEnable @{ HostName = 'ORD-02' }
        $script:win.Cursor | Should -Be ([System.Windows.Input.Cursors]::AppStarting)
        # The LAPS read ends: the pointer goes.
        Exit-BusyWindow $script:win
        $script:win.Cursor | Should -BeNullOrEmpty
    }
}

Describe 'New-ReportList: the report of a change to many objects' {
    BeforeAll {
        $main = Get-RepereScriptAst $script:RepereMainScript
        foreach ($name in 'New-ReportList', 'Split-ReportLine') {
            $definition = $main.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }

        function Get-ReportPanel($Element) {
            # The panel holding the rows laid out.
            for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Element); $i++) {
                $child = [System.Windows.Media.VisualTreeHelper]::GetChild($Element, $i)
                if ($child -is [System.Windows.Controls.VirtualizingStackPanel]) { return $child }
                $found = Get-ReportPanel $child
                if ($found) { return $found }
            }
        }
    }

    It 'Has every line, lays out only those in view, and copies them all' {
        $lines = @(1..600 | ForEach-Object { "✖ ORD-$_ : protégé contre la suppression accidentelle" })
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $content = New-ReportList $lines
        $content.Measure([System.Windows.Size]::new(560, [double]::PositiveInfinity))
        $content.Arrange([System.Windows.Rect]::new(0, 0, 560, $content.DesiredSize.Height))
        # About 0.2 s; a row's XAML parsed for each line would take several.
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 3
        $list = $content.FindName('report_lines')
        $list.Items | Should -HaveCount 600
        $list.Items[599].Child.Children[1].Text | Should -BeExactly 'ORD-600'
        $content.DesiredSize.Height | Should -BeLessThan 420
        (Get-ReportPanel $list).Children.Count | Should -BeLessThan 60

        Mock Set-ClipboardText { $script:Copied = $Text; $true }
        Mock Show-CopyFeedback { $script:Feedback = $Copied }
        $button = $content.FindName('report_copy')
        $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        $script:Copied | Should -BeExactly ($lines -join "`r`n")
        $script:Feedback | Should -BeTrue
    }

    It 'Splits « <Line> » into its name and what is said of it' -ForEach @(
        @{ Line = '✖ ORD-07 : protégé'; Name = 'ORD-07'; Detail = 'protégé' }
        @{ Line = '✖ jean dupont : refusé : accès (5)'; Name = 'jean dupont'; Detail = 'refusé : accès (5)' }
        @{ Line = '✖ jean dupont: refused'; Name = 'jean dupont'; Detail = 'refused' }
        @{ Line = '⚠ jbertrand (GG-VPN) : à vérifier'; Name = 'jbertrand (GG-VPN)'; Detail = 'à vérifier' }
        @{ Line = '✔ ORD-09 (avec 2 objets enfants)'; Name = 'ORD-09'; Detail = '(avec 2 objets enfants)' }
        @{ Line = '✔ jean dupont'; Name = 'jean dupont'; Detail = '' }
        @{ Line = 'ORD-08 : Personne'; Name = 'ORD-08'; Detail = 'Personne' }
        @{ Line = '✖ {x} {{icon:key}} : <a>'; Name = '{x} {{icon:key}}'; Detail = '<a>' }
    ) {
        Set-StrictMode -Version Latest
        $row = (New-ReportList @($Line)).FindName('report_lines').Items[0]
        $row.Child.Children[1].Text | Should -BeExactly $Name
        $row.Child.Children[2].Text | Should -BeExactly $Detail
        $row.Child.Children[2].TextWrapping | Should -Be 'Wrap'
        # What a screen reader says, rather than the row's type.
        [System.Windows.Automation.AutomationProperties]::GetName($row) | Should -BeExactly $Line
    }
}

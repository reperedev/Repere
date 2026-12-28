# quser's output as sessions (ShadowSession.ps1's ConvertFrom-QuserOutput), from a French or an English Windows, and
# what the report says of each (Format-SessionAbout). Format-ConnectedUser, which puts them in a report line, is tested
# by Helpers.Tests.ps1; Prendre la main… and Utilisateurs connectés… by Test-RepereUI.ps1's Shadow session.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')

    $script:French = @(
        ' UTILISATEUR           SESSION            ID  ÉTAT    TEMPS INACT TEMPS SESSION'
        '>accueil               console             1  Actif           12  17/11/2026 07:58'
        ' jebertrand                                3  Déco          1:05  16/11/2026 16:20'
    )
    $script:English = @(
        ' USERNAME              SESSIONNAME        ID  STATE   IDLE TIME  LOGON TIME'
        ' kiosque               rdp-tcp#0           2  Active      none   11/15/2026 6:55 AM'
        ' jdoe                                      4  Disc        2+03:10  11/14/2026 5:12 PM'
    )
}

Describe 'ConvertFrom-QuserOutput' {
    It 'Reads the sessions of a French Windows, without its header' {
        $sessions = @(ConvertFrom-QuserOutput $script:French)
        $sessions | Should -HaveCount 2
        $sessions[0].UserName | Should -BeExactly 'accueil'
        $sessions[0].SessionName | Should -BeExactly 'console'
        $sessions[0].Id | Should -Be 1
        $sessions[0].Active | Should -BeTrue
        $sessions[0].Idle | Should -BeExactly '12'
        $sessions[0].LogonTime | Should -BeExactly '17/11/2026 07:58'
    }

    It 'Reads a disconnected session, which has no session name' {
        $session = @(ConvertFrom-QuserOutput $script:French)[1]
        $session.UserName | Should -BeExactly 'jebertrand'
        $session.SessionName | Should -BeExactly ''
        $session.Id | Should -Be 3
        $session.Active | Should -BeFalse
        $session.State | Should -BeExactly 'Déco'
    }

    It 'Reads an English Windows the same, « none » as no idle time' {
        $sessions = @(ConvertFrom-QuserOutput $script:English)
        $sessions | Should -HaveCount 2
        $sessions[0].Active | Should -BeTrue
        $sessions[0].SessionName | Should -BeExactly 'rdp-tcp#0'
        $sessions[0].Idle | Should -BeExactly ''
        $sessions[0].LogonTime | Should -BeExactly '11/15/2026 6:55 AM'
        $sessions[1].State | Should -BeExactly 'Disc'
        $sessions[1].Idle | Should -BeExactly '2+03:10'
    }

    It 'Takes « aucun » and « . » as no idle time too' {
        @(ConvertFrom-QuserOutput ' kiosque  console  2  Actif  aucun  17/11/2026 06:55')[0].Idle | Should -BeExactly ''
        @(ConvertFrom-QuserOutput ' kiosque  console  2  Actif  .  17/11/2026 06:55')[0].Idle | Should -BeExactly ''
    }

    It 'Tells active from disconnected by the session name, not by quser''s translated state' {
        $german = @(
            ' BENUTZERNAME          SITZUNGSNAME       ID  STATUS  LEERLAUF   ANMELDEZEIT'
            '>hmueller              console             1  Aktiv       keine  17.11.2026 07:58'
            ' kschmidt                                  3  Getr         1:05  16.11.2026 16:20'
        )
        $italian = @(
            ' NOME UTENTE           NOME SESSIONE      ID  STATO   TEMPO INATT. ORA ACCESSO'
            '>rossi                 console             1  Attivo     nessuno  17/11/2026 07:58'
        )
        $dutch = @(
            ' GEBRUIKERSNAAM        SESSIENAAM         ID  STATUS  INACTIEF   AANMELDTIJD'
            ' jjansen               rdp-tcp#2           2  Actief      geen   17-11-2026 07:58'
        )
        @(ConvertFrom-QuserOutput $german).Active | Should -Be $true, $false
        @(ConvertFrom-QuserOutput $german)[0].SessionName | Should -BeExactly 'console'
        @(ConvertFrom-QuserOutput $italian)[0].Active | Should -BeTrue
        @(ConvertFrom-QuserOutput $dutch)[0].Active | Should -BeTrue
        (Select-ShadowSession @(ConvertFrom-QuserOutput $german)).UserName | Should -BeExactly 'hmueller'
        Format-SessionAbout @(ConvertFrom-QuserOutput $german)[1] | Should -BeExactly 'déconnectée, inactive depuis 1 h 5 min, ouverte le 16.11.2026 16:20'
    }

    It 'Says the state in Repère''s language, whatever Windows''' {
        foreach ($output in $script:French, $script:English) {
            @(ConvertFrom-QuserOutput $output | ForEach-Object StateText) | Should -Be @('Active', 'Déconnectée')
        }
    }

    It 'Keeps a logon name with a space' {
        $sessions = @(ConvertFrom-QuserOutput @(
            ' Jean Dupont           console             1  Actif           12  17/11/2026 07:58'
            ' Marie Anne Roux                           3  Déco          1:05  16/11/2026 16:20'
            '>Ann Lee               rdp-tcp#1           4  Active      none   11/15/2026 6:55 AM'
        ))
        $sessions | Should -HaveCount 3
        $sessions[0].UserName | Should -BeExactly 'Jean Dupont'
        $sessions[0].SessionName | Should -BeExactly 'console'
        $sessions[1].UserName | Should -BeExactly 'Marie Anne Roux'
        $sessions[1].SessionName | Should -BeExactly ''
        $sessions[1].Active | Should -BeFalse
        $sessions[2].UserName | Should -BeExactly 'Ann Lee'
        $sessions[2].Id | Should -Be 4
    }

    It 'Finds no session in an error or in « nobody »' {
        @(ConvertFrom-QuserOutput @("Erreur 0x00000005 lors de l'énumération des noms de sessions", 'Erreur [5]:Accès refusé.')) | Should -HaveCount 0
        @(ConvertFrom-QuserOutput 'Aucun utilisateur pour *') | Should -HaveCount 0
        @(ConvertFrom-QuserOutput 'No User exists for *') | Should -HaveCount 0
        @(ConvertFrom-QuserOutput @()) | Should -HaveCount 0
    }
}

Describe 'Select-ShadowSession' {
    It 'Selects none when no session is active' {
        Set-StrictMode -Version Latest
        Select-ShadowSession @([pscustomobject]@{ UserName = 'lea'; Active = $false }) | Should -BeNullOrEmpty
        Select-ShadowSession @() | Should -BeNullOrEmpty
    }
}

Describe 'Format-SessionAbout: a session in a report line' {
    It 'Says an active session, its name, how long it has been idle and when it opened' {
        Format-SessionAbout @(ConvertFrom-QuserOutput $script:French)[0] |
            Should -BeExactly 'active, console, inactive depuis 12 min, ouverte le 17/11/2026 07:58'
    }

    It 'Says « déconnectée » for a disconnected session, in either language, without a name' {
        Format-SessionAbout @(ConvertFrom-QuserOutput $script:French)[1] |
            Should -BeExactly 'déconnectée, inactive depuis 1 h 5 min, ouverte le 16/11/2026 16:20'
        Format-SessionAbout @(ConvertFrom-QuserOutput $script:English)[1] |
            Should -BeExactly 'déconnectée, inactive depuis 2 j 3 h, ouverte le 11/14/2026 5:12 PM'
    }

    It 'Says nothing of the idle time when there is none' {
        Format-SessionAbout @(ConvertFrom-QuserOutput $script:English)[0] | Should -BeExactly 'active, rdp-tcp#0, ouverte le 11/15/2026 6:55 AM'
    }

    It 'Gives any other state as quser says it' {
        Format-SessionAbout ([pscustomobject]@{ Active = $false; State = 'Listen'; SessionName = 'rdp-tcp'; Idle = ''; LogonTime = '-' }) |
            Should -BeExactly 'Listen, rdp-tcp, ouverte le -'
    }
}

Describe 'Utilisateurs connectés…: the window''s list' {
    BeforeAll {
        # The styles the list's XAML names (StaticResource), as Initialize-Theme gives them to the application.
        $app = [System.Windows.Application]::Current
        if (-not $app) { $app = [System.Windows.Application]::new() }
        $script:SavedResources = $app.Resources
        $app.Resources = [System.Windows.Markup.XamlReader]::Parse($script:SharedResources)
        # The main script's, loaded only with the window.
        function ConvertTo-Visibility([bool]$Shown) { if ($Shown) { 'Visible' } else { 'Collapsed' } }
        function Format-ComputerList([string[]]$Lines) { $Lines -join "`n" }

        function New-TestAnswer([int]$Id, [string]$Text, [bool]$TimedOut, [string]$Failure) {
            [pscustomobject]@{ Id = $Id; Text = $Text; TimedOut = $TimedOut; Failure = $Failure }
        }
        function New-TestView([string[]]$Names) {
            @{
                Entries = @($Names | ForEach-Object { Get-ConnectedUserEntry ([pscustomobject]@{ ComputerName = $_; Domain = 'demo.local' }) $null })
                Heading = 'Qui ?'; Message = ''; MessageName = ''; List = New-SessionList; Round = 0; Opened = $true; Closed = $false
                Answers = [System.Collections.Concurrent.ConcurrentQueue[object]]::new()
                Timer   = [System.Windows.Threading.DispatcherTimer]::new()
            }
        }
        function Get-TestText($Element) {
            foreach ($child in [System.Windows.LogicalTreeHelper]::GetChildren($Element)) {
                if ($child -is [System.Windows.Controls.TextBlock]) { [System.Windows.Documents.TextRange]::new($child.ContentStart, $child.ContentEnd).Text }
                elseif ($child -is [System.Windows.DependencyObject]) { Get-TestText $child }
            }
        }
        function Get-TestShown($View) { @($View.List.Rows.Children | ForEach-Object { $row = $_; ($View.Entries | Where-Object { [object]::ReferenceEquals($_.Row, $row) }).Computer.ComputerName }) -join ' ' }
    }
    AfterAll { [System.Windows.Application]::Current.Resources = $script:SavedResources }

    It 'Puts each session on its row, under the computer''s name and their count' {
        $entry = Get-ConnectedUserEntry ([pscustomobject]@{ ComputerName = 'ORD-01'; Domain = 'demo.local' }) (New-TestAnswer 0 ($script:French -join "`n"))
        (Get-TestText (New-SessionRow $entry 0)) -join ' | ' | Should -BeExactly ('Prendre la main… | ORD-01 | 2 sessions | accueil | Active | console | 12 min | 17/11/2026 07:58 | ' +
            'jebertrand | Déconnectée |  | 1 h 5 min | 16/11/2026 16:20')
    }

    It 'Links each user to their Propriétés, from the computer''s domain, and never reads a name as markup' {
        $entry = Get-ConnectedUserEntry ([pscustomobject]@{ ComputerName = 'PC{{icon:key}}'; Domain = 'demo.local' }) (New-TestAnswer 0 ' {x:Null}<b>  console  3  Actif  12  17/11/2026 07:58')
        $row = New-SessionRow $entry 2
        $link = $row.FindName('user0')
        $link.Tag.Login | Should -BeExactly '{x:Null}<b>'
        $link.Tag.Domain | Should -BeExactly 'demo.local'
        $link.Inlines.FirstInline.Text | Should -BeExactly '{x:Null}<b>'
        [System.Windows.Automation.AutomationProperties]::GetAutomationId($link) | Should -BeExactly 'session_user_2_3'
        Get-TestText $row | Should -Contain 'PC{{icon:key}}'
    }

    It 'Offers Prendre la main… only where a session is active' {
        $entry = Get-ConnectedUserEntry ([pscustomobject]@{ ComputerName = 'ORD-01'; Domain = 'demo.local' }) (New-TestAnswer 0 $script:French[2])
        (New-SessionRow $entry 0).FindName('shadow') | Should -BeNullOrEmpty
    }

    It 'Adds the answers as they come: the computers with sessions first, the later ones after those already shown' {
        $view = New-TestView 'A', 'B', 'C', 'D'
        $view.Answers.Enqueue((New-TestAnswer 2 ($script:French -join "`n")))
        Update-ConnectedUserView $view
        Get-TestShown $view | Should -BeExactly 'C A B D'
        $view.Message | Should -BeExactly 'Réponses reçues : 1 sur 4…'
        $first = $view.List.Rows.Children[0]

        $view.Answers.Enqueue((New-TestAnswer 0 ($script:English -join "`n")))
        $view.Answers.Enqueue((New-TestAnswer 1 '' $true))
        $view.Answers.Enqueue((New-TestAnswer 3 'Aucun utilisateur pour *'))
        Update-ConnectedUserView $view
        Get-TestShown $view | Should -BeExactly 'C A D B'
        [object]::ReferenceEquals($view.List.Rows.Children[0], $first) | Should -BeTrue
        $view.Message | Should -BeExactly 'Sessions ouvertes sur 2 des 4 ordinateurs.'
        $view.MessageName | Should -BeLike "Qui ?`nSessions ouvertes sur 2*`n✔ C : accueil (*`n✔ A : kiosque (*`nD : Personne*`n✖ B : pas de réponse après *"
        $view.List.Copy.CommandParameter | Should -BeLike "✔ C : accueil (*`r`n✔ A : *`r`nD : *`r`n✖ B : *"
    }

    It 'Shows a single computer, without a count of answers' {
        $view = New-TestView 'A'
        Update-ConnectedUserList $view
        Get-TestShown $view | Should -BeExactly 'A'
        $view.Answers.Enqueue((New-TestAnswer 0 ($script:French -join "`n")))
        Update-ConnectedUserView $view
        $view.Message | Should -BeExactly ''
        $view.MessageName | Should -BeLike "Qui ?`n✔ A : accueil (*"
    }

    It 'Opens before a computer that doesn''t answer, shows its answer when it comes, and stops the query once closed' {
        # The query and the window stand in; the dispatcher runs the timer.
        $script:Query = $null
        $script:Seen = [System.Collections.Generic.List[string]]::new()
        function Start-BackgroundAction($Script, $Parameters, $TimeoutSeconds, $OnDone, $State, $Functions) { $script:Query = @{ Parameters = $Parameters; State = $State; Functions = $Functions } }
        function Wait-TestDispatcher([scriptblock]$Until) {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            while (-not (& $Until) -and $watch.Elapsed.TotalSeconds -lt 10) {
                [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
                Start-Sleep -Milliseconds 20
            }
        }
        function Show-Dialog($Title, $Heading, $Message, $Icon, $Content, $Width, $MessageName) {
            $script:Seen.Add($Message)
            $script:Query.Parameters.Answers.Enqueue((New-TestAnswer 1 'Aucun utilisateur pour *'))
            Wait-TestDispatcher { $script:Query.State.Message -notlike 'Réponses*' }
            $script:Seen.Add($script:Query.State.Message)
        }
        Show-ConnectedUser @('A', 'B' | ForEach-Object { [pscustomobject]@{ ComputerName = $_; HostName = $_; Domain = 'd' } }) ''
        $script:Query.Parameters.Answers.Enqueue((New-TestAnswer 0 ($script:French -join "`n")))
        Wait-TestDispatcher { $script:Query.State.Closed }
        $script:Seen | Should -Be 'Réponses reçues : 1 sur 2…', 'Sessions ouvertes sur 1 des 2 ordinateurs.'
        $script:Query.Functions | Should -Be 'Stop-Shell'
        $script:Query.Parameters.Control.Stop | Should -BeTrue
        $script:Query.State.Timer.IsEnabled | Should -BeFalse
    }

    It 'Gives the failure of a query that couldn''t start' {
        $entry = Get-ConnectedUserEntry ([pscustomobject]@{ ComputerName = 'A'; Domain = 'd' }) (New-TestAnswer 0 '' $false 'quser introuvable')
        $entry.Kind | Should -BeExactly 'Failed'
        $entry.Line | Should -BeExactly '✖ A : quser introuvable'
    }
}

Describe 'ConnectedUserScript: quser on several computers' {
    BeforeAll {
        # Stands for quser.exe: answers its argument, except for /server:slow, which takes about 5 s.
        $script:Program = Join-Path $TestDrive 'quser.cmd'
        Set-Content $script:Program "@echo off`r`nif `"%1`"==`"/server:slow`" ping -n 6 127.0.0.1 >nul`r`necho answer %1"
        function Start-TestQuery([string[]]$Names, [string]$Program = $script:Program) {
            $run = @{ Answers = [System.Collections.Concurrent.ConcurrentQueue[object]]::new(); Control = [hashtable]::Synchronized(@{ Stop = $false }); Shell = [powershell]::Create() }
            $computers = @(for ($i = 0; $i -lt $Names.Count; $i++) { [pscustomobject]@{ Id = $i; HostName = $Names[$i] } })
            $null = $run.Shell.AddScript($script:ConnectedUserScript).AddParameters(@{ Computers = $computers; Query = ''; FakeModule = ''; Timeout = 2; Answers = $run.Answers; Control = $run.Control; Program = $Program })
            $run.Handle = $run.Shell.BeginInvoke()
            $run
        }
        # ComputerActions.ps1 loads only with the window: this function alone, from its source.
        $source = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        . ([scriptblock]::Create($source.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-BackgroundAction' }, $true).Extent.Text))
        $script:backgroundActions = [System.Collections.Generic.List[object]]::new()
        $script:backgroundTimer = [System.Windows.Threading.DispatcherTimer]::new()
    }

    It 'Stops the fake AD''s query that <Case>, in the runspace Start-BackgroundAction gives it' -ForEach @(
        @{ Case = 'is out of time'; Timeout = 1; Close = $false; TimedOut = 1 }
        @{ Case = 'still runs once the window is closed'; Timeout = 60; Close = $true; TimedOut = 0 }
    ) {
        # The query stands in: the box it's given as its computer's name says when it starts, and when it's stopped.
        $box = [hashtable]::Synchronized(@{ Started = $false; Stopped = $false })
        $answers = [System.Collections.Concurrent.ConcurrentQueue[object]]::new()
        $control = [hashtable]::Synchronized(@{ Stop = $false })
        $query = 'param($Box) try { $Box.Started = $true; Start-Sleep -Seconds 60 } finally { $Box.Stopped = $true }'
        $parameters = @{ Computers = @([pscustomobject]@{ Id = 0; HostName = $box }); Query = $query; FakeModule = 'fake'; Timeout = $Timeout; Answers = $answers; Control = $control }
        Start-BackgroundAction $script:ConnectedUserScript $parameters 60 {} -Functions 'Stop-Shell'
        $script:backgroundTimer.Stop()
        $action = $script:backgroundActions[-1]
        for ($i = 0; $i -lt 100 -and -not $box.Started; $i++) { Start-Sleep -Milliseconds 50 }
        if ($Close) { $control.Stop = $true }
        $action.Handle.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue
        $null = $action.Shell.EndInvoke($action.Handle)
        $action.Shell.Streams.Error | Should -BeNullOrEmpty
        $action.Shell.Dispose()
        for ($i = 0; $i -lt 100 -and -not $box.Stopped; $i++) { Start-Sleep -Milliseconds 50 }
        $box.Stopped | Should -BeTrue
        @($answers | Where-Object TimedOut) | Should -HaveCount $TimedOut
    }

    It 'Queues each computer''s answer, and gives up only the one that doesn''t answer in time' {
        $run = Start-TestQuery 'slow', 'pc1', 'pc2'
        $run.Shell.EndInvoke($run.Handle)
        $answers = @($run.Answers)
        $answers | Should -HaveCount 3
        $answers[-1].Id | Should -Be 0
        $answers[-1].TimedOut | Should -BeTrue
        ($answers | Where-Object Id -eq 2).Text | Should -BeExactly 'answer /server:pc2'
        $run.Shell.Dispose()
    }

    It 'Stops once the window is closed' {
        $run = Start-TestQuery 'slow'
        $run.Control.Stop = $true
        $run.Handle.AsyncWaitHandle.WaitOne(1900) | Should -BeTrue
        $run.Answers.Count | Should -Be 0
        $run.Shell.Dispose()
    }

    It 'Says why a program couldn''t start' {
        $run = Start-TestQuery 'pc1' -Program (Join-Path $TestDrive 'absent.exe')
        $run.Shell.EndInvoke($run.Handle)
        @($run.Answers)[0].Failure | Should -Not -BeNullOrEmpty
        $run.Shell.Dispose()
    }
}

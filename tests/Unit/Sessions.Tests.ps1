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

Describe 'New-ConnectedUserList: the users as links, in a report of any length' {
    BeforeAll {
        $main = Get-RepereScriptAst $script:RepereMainScript
        foreach ($name in 'New-ReportList', 'Split-ReportLine') {
            $definition = $main.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
    }

    It 'Gives the 20th computer its links too' {
        $entries = @(1..20 | ForEach-Object {
            $session = [pscustomobject]@{ UserName = "user$_"; Id = 1; Active = $true; SessionName = 'console'; Idle = ''; State = 'Active'; StateText = 'Active'; LogonTime = '08:00' }
            @{ Computer = [pscustomobject]@{ ComputerName = "ORD-$_"; Domain = 'demo.local' }; Line = "✔ ORD-$_ : user$_"; Sessions = @($session) }
        })
        $details = @(Find-ReportDetail (New-ConnectedUserList $entries))
        $details | Should -HaveCount 20
        $links = @($details[19].Inlines | Where-Object { $_ -is [System.Windows.Documents.Hyperlink] })
        $links[0].Tag.Login | Should -BeExactly 'user20'
        $links | Should -HaveCount 2
    }
}

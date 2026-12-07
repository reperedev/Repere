# Redémarrer… without its window (RestartDialog.ps1): the delay and time as the message says them, the message with its
# placeholders filled, what the dialog accepts, the saved defaults, the command sent to shutdown.exe and its report. The
# dialog itself is tested by Test-RepereUI.ps1's Restart session.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $script:French = [System.Globalization.CultureInfo]::GetCultureInfo('fr-CA')

    function New-RestartState([string]$Amount, [string]$Unit = 'minutes', [string]$Message = 'Redémarrage dans {délai}.') {
        # What Get-RestartChoice reads of the dialog: its three controls.
        @{ Controls = @{
            restart_amount = [pscustomobject]@{ Text = $Amount }
            restart_unit = [pscustomobject]@{ SelectedItem = $script:RestartUnitTexts[$Unit] }
            restart_message = [pscustomobject]@{ Text = $Message }
        } }
    }
}

Describe 'Format-RestartDelay' {
    It 'Says <Amount> <Unit> as « <Expected> »' -TestCases @(
        @{ Amount = 5; Unit = 'minutes'; Expected = '5 minutes' }
        @{ Amount = 1; Unit = 'minutes'; Expected = '1 minute' }
        @{ Amount = 1; Unit = 'heures'; Expected = '1 heure' }
        @{ Amount = 2; Unit = 'heures'; Expected = '2 heures' }
        @{ Amount = 30; Unit = 'secondes'; Expected = '30 secondes' }
        @{ Amount = 1; Unit = 'jours'; Expected = '1 jour' }
        # French says 0 in the singular.
        @{ Amount = 0; Unit = 'secondes'; Expected = '0 seconde' }
    ) {
        Format-RestartDelay $Amount $Unit | Should -BeExactly $Expected
    }
}

Describe 'Format-RestartTime' {
    BeforeAll { $script:Now = [datetime]'2026-10-17 21:30' }

    It 'Gives only the time for today' {
        Format-RestartTime ([datetime]'2026-10-17 21:50') $script:Now | Should -BeExactly '21 h 50'
    }

    It 'Says « demain » for tomorrow' {
        Format-RestartTime ([datetime]'2026-10-18 08:00') $script:Now | Should -BeExactly 'demain à 08 h 00'
    }

    It 'Gives the date after that' {
        $when = [datetime]'2026-10-20 08:00'
        Format-RestartTime $when $script:Now | Should -BeExactly ('le {0} à 08 h 00' -f $when.ToString('d', $script:French))
    }
}

Describe 'Expand-RestartMessage: the message as Windows shows it' {
    BeforeAll { $script:Now = [datetime]'2026-10-17 21:30' }

    It 'Fills the French and the English placeholders, each wherever it is' {
        Expand-RestartMessage 'Dans {délai}, vers {heure} ({delay} / {time}).' 20 'minutes' $script:Now |
            Should -BeExactly 'Dans 20 minutes, vers 21 h 50 (20 minutes / 21 h 50).'
    }

    It 'Leaves a message without placeholders as it is' {
        Expand-RestartMessage 'Enregistrez votre travail.' 5 'minutes' $script:Now | Should -BeExactly 'Enregistrez votre travail.'
    }

    It 'Counts the time from now, in the unit chosen' {
        Expand-RestartMessage '{heure}' 2 'jours' $script:Now | Should -BeLike 'le *à 21 h 30'
        Expand-RestartMessage '{heure}' 3 'heures' $script:Now | Should -BeExactly 'demain à 00 h 30'
    }
}

Describe 'Get-RestartChoice: what the dialog accepts' {
    It 'Takes a whole number, and counts its seconds' {
        $choice = Get-RestartChoice (New-RestartState '15' 'minutes')
        $choice.Error | Should -BeNullOrEmpty
        $choice.Amount | Should -Be 15
        $choice.Unit | Should -BeExactly 'minutes'
        $choice.Seconds | Should -Be 900
    }

    It 'Refuses a delay that is not a whole number: « <Amount> »' -TestCases @(
        @{ Amount = '' }, @{ Amount = 'cinq' }, @{ Amount = '1.5' }, @{ Amount = '-3' }, @{ Amount = '12345678' }
    ) {
        $choice = Get-RestartChoice (New-RestartState $Amount)
        $choice.Error | Should -BeExactly 'Entrez un délai en nombre entier.'
        $choice.Seconds | Should -BeNullOrEmpty
    }

    It 'Refuses more than 7 days, with nothing to preview' {
        $choice = Get-RestartChoice (New-RestartState '8' 'jours')
        $choice.Error | Should -BeExactly 'Le délai est de 7 jours au plus.'
        $choice.Seconds | Should -BeNullOrEmpty
        (Get-RestartChoice (New-RestartState '7' 'jours')).Error | Should -BeNullOrEmpty
    }

    It "Refuses a message longer than Windows' 512 characters, once its placeholders are filled" {
        # 505 characters and {délai}: 505 + « 5 minutes » is past the limit, though the text typed isn't.
        $message = ('a' * 505) + '{délai}'
        $message.Length | Should -BeLessOrEqual 512
        (Get-RestartChoice (New-RestartState '5' 'minutes' $message)).Error | Should -BeExactly 'Le message dépasse 512 caractères, la limite de Windows.'
        (Get-RestartChoice (New-RestartState '5' 'minutes' ('a' * 512))).Error | Should -BeNullOrEmpty
    }

    It 'Warns, without refusing, of a restart at once' {
        $choice = Get-RestartChoice (New-RestartState '0' 'secondes')
        $choice.Error | Should -BeNullOrEmpty
        $choice.Warning | Should -BeLike 'Redémarrage immédiat*'
        $choice.Seconds | Should -Be 0
    }
}

Describe 'Read-RestartSetting: the saved defaults' {
    BeforeAll { $script:SavedRestartPath = $script:RestartSettingsPath }
    BeforeEach { $script:RestartSettingsPath = Join-Path $TestDrive 'redemarrage.json' }
    AfterAll { $script:RestartSettingsPath = $script:SavedRestartPath }

    It "Gives Repère's own without a file: 5 minutes and the default message" {
        $settings = Read-RestartSetting
        $settings.Amount | Should -Be 5
        $settings.Unit | Should -BeExactly 'minutes'
        $settings.Message | Should -BeExactly $script:RestartDefaultMessage
    }

    It 'Reads what was saved, the message as it was typed' {
        '{"Amount":2,"Unit":"heures","Message":"Mise à jour ce soir."}' | Set-Content $script:RestartSettingsPath -Encoding utf8
        $settings = Read-RestartSetting
        $settings.Amount | Should -Be 2
        $settings.Unit | Should -BeExactly 'heures'
        $settings.Message | Should -BeExactly 'Mise à jour ce soir.'
    }

    It 'Keeps its own for a value it does not know, and the rest of the file' {
        '{"Amount":-4,"Unit":"semaines","Message":""}' | Set-Content $script:RestartSettingsPath -Encoding utf8
        $settings = Read-RestartSetting
        $settings.Amount | Should -Be 5
        $settings.Unit | Should -BeExactly 'minutes'
        # An empty message is a choice: no message at all.
        $settings.Message | Should -BeExactly ''
    }
}

Describe 'Confirm-ComputerRestart: the command sent to shutdown.exe' {
    BeforeAll {
        function Start-Shutdown { param([string]$Title, [string]$Kind, $Computer, [string[]]$Arguments) $script:Started = @{ Kind = $Kind; Arguments = $Arguments } }
        $script:Computer = [pscustomobject]@{ ComputerName = 'ORD-05'; HostName = 'ORD-05.demo.local' }
    }

    BeforeEach { $script:Started = $null }

    It 'Restarts the computer by its DNS name, after the delay, with the message, closing the apps' {
        function Show-RestartDialog { @{ Seconds = 300; Message = 'Dans 5 minutes.' } }
        Confirm-ComputerRestart $script:Computer
        $script:Started.Kind | Should -BeExactly 'restart'
        $script:Started.Arguments | Should -Be '/r', '/f', '/m', '\\ORD-05.demo.local', '/t', '300', '/c', 'Dans 5 minutes.'
    }

    It 'Sends no /c without a message' {
        function Show-RestartDialog { @{ Seconds = 0; Message = '' } }
        Confirm-ComputerRestart $script:Computer
        $script:Started.Arguments | Should -Be '/r', '/f', '/m', '\\ORD-05.demo.local', '/t', '0'
    }

    It 'Sends nothing when the dialog is cancelled' {
        function Show-RestartDialog { $null }
        Confirm-ComputerRestart $script:Computer
        $script:Started | Should -BeNullOrEmpty
    }

    It 'Gives the dialog its warnings, and still restarts when it is confirmed: it warns, never refuses (S6)' {
        function Show-RestartDialog { param($Computer, $Owner, $Icon, [string[]]$Warnings) $script:Warned = $Warnings; @{ Seconds = 60; Message = '' } }
        Confirm-ComputerRestart $script:Computer $null $null @('⚠ ORD-05 est un serveur')
        $script:Warned | Should -Be '⚠ ORD-05 est un serveur'
        $script:Started.Arguments | Should -Be '/r', '/f', '/m', '\\ORD-05.demo.local', '/t', '60'
    }
}

Describe 'Get-RestartWarning: what Redémarrer… warns of (S6)' {
    It 'Says nothing of a workstation' {
        Get-RestartWarning 'ORD-05' @{ Skipped = @(); System = 'Windows 11 Pro' } '' | Should -BeNullOrEmpty
        Get-RestartWarning 'ORD-05' @{ Skipped = @(); System = '' } '' | Should -BeNullOrEmpty
    }

    It 'Warns of a domain controller, once, though it runs a server system' {
        $lines = @(Get-RestartWarning 'DC-01' @{ Skipped = @('DC-01 (contrôleur de domaine)'); System = 'Windows Server 2022 Standard' } '')
        $lines | Should -HaveCount 1
        $lines[0] | Should -BeLike '⚠ DC-01 est un contrôleur de domaine*'
    }

    It 'Warns of the computer Repère runs on' {
        $lines = @(Get-RestartWarning 'PC-001' @{ Skipped = @("PC-001 (l'ordinateur où Repère est ouvert)"); System = 'Windows 11 Pro' } '')
        $lines | Should -Be '⚠ PC-001 est l''ordinateur où Repère est ouvert : Repère se fermera avec lui.'
    }

    It 'Warns of a server that is not a domain controller, with its system' {
        Get-RestartWarning 'SRV-FICHIERS' @{ Skipped = @(); System = 'Windows Server 2019 Standard' } '' |
            Should -Be '⚠ SRV-FICHIERS est un serveur (Windows Server 2019 Standard) : son redémarrage coupe les services qu''il rend.'
    }

    It 'Says what AD could not tell, with its reason, whatever the computer is' {
        $line = Get-RestartWarning 'ORD-05' @{ Skipped = @('ORD-05 (contrôleur de domaine ou non, AD ne le dit pas : délai dépassé)'); System = '' } ''
        $line | Should -Be '⚠ ORD-05 : contrôleur de domaine ou non, AD ne le dit pas : délai dépassé'
    }

    It 'Says the read failed, and still lets the restart go' {
        Get-RestartWarning 'ORD-05' $null 'pas de réponse' | Should -Be '⚠ ORD-05 : Repère n''a pas pu vérifier si c''est un contrôleur de domaine ou un serveur (pas de réponse)'
    }

    It 'Takes the system the row has when AD could not be asked it, and still warns of a server' {
        $guard = @{ Skipped = @(); System = ''; SystemProblem = 'le serveur ne répond pas' }
        Get-RestartWarning 'SRV-FICHIERS' $guard '' 'Windows Server 2019 Standard' |
            Should -Be '⚠ SRV-FICHIERS est un serveur (Windows Server 2019 Standard) : son redémarrage coupe les services qu''il rend.'
        Get-RestartWarning 'ORD-05' $guard '' 'Windows 11 Pro' | Should -BeNullOrEmpty
    }

    It 'Says it could not tell a server, rather than nothing, when AD could not be asked the system and the row has none' {
        # The controllers were checked: only the server is left unknown.
        Get-RestartWarning 'SRV-FICHIERS' @{ Skipped = @(); System = ''; SystemProblem = 'le serveur ne répond pas' } '' '' |
            Should -Be '⚠ SRV-FICHIERS : Repère n''a pas pu vérifier si c''est un serveur (le serveur ne répond pas)'
        # A domain controller is said as one, whatever its system.
        @(Get-RestartWarning 'DC-01' @{ Skipped = @('DC-01 (contrôleur de domaine)'); System = ''; SystemProblem = 'le serveur ne répond pas' } '' '') |
            Should -HaveCount 1
    }

    It 'Says once that it could not tell, when neither the controllers nor the system could be read' {
        $guard = @{ Skipped = @('SRV-FICHIERS (contrôleur de domaine ou non, AD ne le dit pas : délai dépassé)'); System = ''; SystemProblem = 'le serveur ne répond pas' }
        Get-RestartWarning 'SRV-FICHIERS' $guard '' '' |
            Should -Be '⚠ SRV-FICHIERS : Repère n''a pas pu vérifier si c''est un contrôleur de domaine ou un serveur (le serveur ne répond pas)'
        # With the row's system, only the controllers are unknown.
        $lines = @(Get-RestartWarning 'SRV-FICHIERS' $guard '' 'Windows Server 2019 Standard')
        $lines | Should -Be '⚠ SRV-FICHIERS : contrôleur de domaine ou non, AD ne le dit pas : délai dépassé',
            '⚠ SRV-FICHIERS est un serveur (Windows Server 2019 Standard) : son redémarrage coupe les services qu''il rend.'
        # In English too: Get-ComputerGuard's words are the run's language.
        [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', (Read-TextTable (Join-Path $script:RepereSource 'Language.en.psd1')))
        try {
            $english = @{ Skipped = @('SRV-FICHIERS (AD can''t tell whether it''s a domain controller: timeout)'); System = ''; SystemProblem = 'no answer' }
            Get-RestartWarning 'SRV-FICHIERS' $english '' '' |
                Should -Be '⚠ SRV-FICHIERS: Repère couldn''t check whether it''s a domain controller or a server (no answer)'
        }
        finally { [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null) }
    }

    It 'Takes the system the row has when the read failed, and still warns of a server' {
        $lines = @(Get-RestartWarning 'SRV-FICHIERS' $null 'délai dépassé' 'Windows Server 2019 Standard')
        $lines | Should -Be '⚠ SRV-FICHIERS : Repère n''a pas pu vérifier si c''est un contrôleur de domaine ou un serveur (délai dépassé)',
            '⚠ SRV-FICHIERS est un serveur (Windows Server 2019 Standard) : son redémarrage coupe les services qu''il rend.'
        @(Get-RestartWarning 'ORD-05' $null 'délai dépassé' 'Windows 11 Pro') | Should -HaveCount 1
    }
}

Describe 'Invoke-ComputerRestart: what the computer is is read before the dialog (S6)' {
    BeforeAll {
        $script:Computer = [pscustomobject]@{ ComputerName = 'DC-01'; HostName = 'DC-01.demo.local'; DistinguishedName = 'CN=DC-01,OU=Domain Controllers,DC=demo,DC=local'; Domain = 'demo.local' }
        function Start-WindowRead { param($Kind, $Command, $Arguments, $Functions, $Variables, $OnDone, $Context, $Timeout, $Target, $Owner) $script:Read = @{ Kind = $Kind; Command = $Command; Arguments = $Arguments; Functions = $Functions; Target = $Target; Owner = $Owner }; & $OnDone $Context $script:Guard $script:Problem }
        function Confirm-ComputerRestart { param($Computer, $Owner, $Icon, [string[]]$Warnings) $script:Confirmed = $Warnings }
        # ComputerActions.ps1's: it loads only with the window.
        function ConvertTo-ReadComputer($Computers) { foreach ($computer in $Computers) { @{ ComputerName = $computer.ComputerName; DistinguishedName = $computer.DistinguishedName; Domain = $computer.Domain } } }
        $script:Self = @{}
    }

    It 'Reads the computer alone, with what Get-ComputerGuard needs, and hands the warnings to the dialog' {
        $script:Guard = @{ Skipped = @('DC-01 (contrôleur de domaine)'); System = 'Windows Server 2022 Standard' }
        $script:Problem = $null
        Invoke-ComputerRestart $script:Computer $null $null
        $script:Read.Command | Should -BeExactly 'Read-RestartGuard'
        # One at a time for this computer, not for every computer (B5).
        $script:Read.Target | Should -BeExactly $script:Computer.DistinguishedName
        @($script:Read.Arguments[0]) | Should -HaveCount 1
        $script:Read.Arguments[0][0].DistinguishedName | Should -BeExactly $script:Computer.DistinguishedName
        $script:Read.Functions | Should -Contain 'Get-ComputerGuard'
        $script:Confirmed | Should -BeLike '⚠ DC-01 est un contrôleur de domaine*'
    }

    It 'Goes on to the dialog, with a warning, when the read fails' {
        $script:Guard = $null
        $script:Problem = 'pas de réponse'
        Invoke-ComputerRestart $script:Computer $null $null
        $script:Confirmed | Should -BeLike '⚠ DC-01 : Repère n''a pas pu vérifier*(pas de réponse)'
    }

    It 'Warns of a server by the system its row has, without the version, when AD cannot be asked it' {
        $row = [pscustomobject]@{ ComputerName = 'SRV-01'; HostName = 'SRV-01.demo.local'; DistinguishedName = 'CN=SRV-01,OU=Serveurs,DC=demo,DC=local'; Domain = 'demo.local'; OSFull = 'Windows Server 2019 Standard 10.0 (17763)' }
        $script:Guard = @{ Skipped = @(); System = ''; SystemProblem = 'le serveur ne répond pas' }
        $script:Problem = $null
        Invoke-ComputerRestart $row $null $null
        $script:Confirmed | Should -Be '⚠ SRV-01 est un serveur (Windows Server 2019 Standard) : son redémarrage coupe les services qu''il rend.'
    }
}

Describe 'Read-RestartGuard, with the fake AD' {
    BeforeAll {
        Import-RepereFakeAD
        # ComputerActions.ps1 loads only with the window, and Test-SelfAccount is the main script's: the functions alone,
        # from their source (as ComputerGuard.Tests.ps1).
        $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
        $main = Get-RepereScriptAst $script:RepereMainScript
        foreach ($function in @(
            @{ Ast = $actions; Name = 'Get-DomainControllerDN' }, @{ Ast = $actions; Name = 'Get-SelfComputerDN' }, @{ Ast = $actions; Name = 'Get-ComputerGuard' },
            @{ Ast = $main; Name = 'Test-SelfAccount' }, @{ Ast = (Get-RepereScriptAst (Join-Path $script:RepereSource 'GroupsDialog.ps1')); Name = 'Get-DomainOfDN' })) {
            $definition = $function.Ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $function.Name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
        $script:Self = @{ Computer = @('PC-AILLEURS'); ComputerDN = ''; ComputerDomain = 'demo.local'; User = ''; UserDomain = '' }
    }

    It 'Tells a domain controller by Get-ComputerGuard''s words, and reads the system of any computer' {
        $row = @{ ComputerName = 'DC1'; Domain = 'demo.local'; DistinguishedName = 'CN=DC1,OU=Domain Controllers,DC=demo,DC=local' }
        (Read-RestartGuard @($row)).Skipped | Should -Be @('DC1 (contrôleur de domaine)')
        $workstation = Read-RestartGuard @(@{ ComputerName = 'ORD-02'; Domain = 'demo.local'; DistinguishedName = 'CN=ORD-02,OU=Postes,DC=demo,DC=local' })
        @($workstation.Skipped) | Should -HaveCount 0
        $workstation.System | Should -BeOfType [string]
        $workstation.SystemProblem | Should -BeExactly ''
    }

    It 'Says why the system could not be read, rather than an empty one alone' {
        $gone = Read-RestartGuard @(@{ ComputerName = 'ORD-PARTI'; Domain = 'demo.local'; DistinguishedName = 'CN=ORD-PARTI,OU=Postes,DC=demo,DC=local' })
        $gone.System | Should -BeExactly ''
        $gone.SystemProblem | Should -Not -BeNullOrEmpty
    }
}

Describe "Get-ShutdownReport: shutdown.exe's exit code in words" {
    It 'Says what code <Code> means' -TestCases @(
        @{ Kind = 'restart'; Code = 0; Expected = '✔ ORD-05 : redémarrage prévu, message affiché' }
        @{ Kind = 'abort'; Code = 0; Expected = '✔ ORD-05 : redémarrage annulé' }
        @{ Kind = 'abort'; Code = 1116; Expected = "✖ ORD-05 : aucun redémarrage n'était prévu" }
        @{ Kind = 'restart'; Code = 1190; Expected = '✖ ORD-05 : un redémarrage est déjà prévu (Annuler le redémarrage pour le remplacer)' }
        @{ Kind = 'restart'; Code = 5; Expected = "✖ ORD-05 : accès refusé (il faut être administrateur de l'ordinateur)" }
        @{ Kind = 'restart'; Code = 53; Expected = '✖ ORD-05 : chemin réseau introuvable (ordinateur éteint ou injoignable ?)' }
        @{ Kind = 'restart'; Code = -1; Expected = '✖ ORD-05 : pas de réponse après une minute (ordinateur éteint ou injoignable ?)' }
    ) {
        Get-ShutdownReport $Kind 'ORD-05' $Code '' | Should -BeExactly $Expected
    }

    It "Gives Windows' own message for any other code, or the code itself" {
        Get-ShutdownReport 'restart' 'ORD-05' 87 "  Paramètre incorrect.`r`n" | Should -BeExactly '✖ ORD-05 : Paramètre incorrect.'
        Get-ShutdownReport 'restart' 'ORD-05' 87 '' | Should -BeExactly '✖ ORD-05 : code 87'
    }
}

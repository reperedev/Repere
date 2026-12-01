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

Describe 'Invoke-ComputerRestart: the command sent to shutdown.exe' {
    BeforeAll {
        function Start-Shutdown { param([string]$Title, [string]$Kind, $Computer, [string[]]$Arguments) $script:Started = @{ Kind = $Kind; Arguments = $Arguments } }
        $script:Computer = [pscustomobject]@{ ComputerName = 'ORD-05'; HostName = 'ORD-05.demo.local' }
    }

    BeforeEach { $script:Started = $null }

    It 'Restarts the computer by its DNS name, after the delay, with the message, closing the apps' {
        function Show-RestartDialog { @{ Seconds = 300; Message = 'Dans 5 minutes.' } }
        Invoke-ComputerRestart $script:Computer
        $script:Started.Kind | Should -BeExactly 'restart'
        $script:Started.Arguments | Should -Be '/r', '/f', '/m', '\\ORD-05.demo.local', '/t', '300', '/c', 'Dans 5 minutes.'
    }

    It 'Sends no /c without a message' {
        function Show-RestartDialog { @{ Seconds = 0; Message = '' } }
        Invoke-ComputerRestart $script:Computer
        $script:Started.Arguments | Should -Be '/r', '/f', '/m', '\\ORD-05.demo.local', '/t', '0'
    }

    It 'Sends nothing when the dialog is cancelled' {
        function Show-RestartDialog { $null }
        Invoke-ComputerRestart $script:Computer
        $script:Started | Should -BeNullOrEmpty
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

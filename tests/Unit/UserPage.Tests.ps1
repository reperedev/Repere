# The Utilisateurs page without its window (UserPage.ps1): the Mot de passe column, from when AD says the password
# expires (Get-UserPasswordState), and Paramètres › Mots de passe as it's saved (Read-PasswordSetting,
# Save-PasswordSetting), the default password encrypted for the Windows account. The page itself is tested by
# Test-RepereUI.ps1's UserPage session, the settings' page by its SettingsSave session.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $script:Text = Get-UserPasswordText
    $script:Today = (Get-Date).Date

    function Get-TestState([datetime]$Expires, [switch]$NeverExpires) {
        # The column for a user whose password expires then.
        $user = [pscustomobject]@{ PasswordNeverExpires = [bool]$NeverExpires; 'msDS-UserPasswordExpiryTimeComputed' = $Expires.ToFileTime() }
        Get-UserPasswordState $user $script:Today $script:Text
    }
}

Describe 'Get-UserPasswordState: the Mot de passe column' {
    It "Says « N'expire jamais » for a password that never expires, sorted last" {
        foreach ($user in @(
            [pscustomobject]@{ PasswordNeverExpires = $true; 'msDS-UserPasswordExpiryTimeComputed' = (Get-Date).AddDays(3).ToFileTime() }
            [pscustomobject]@{ PasswordNeverExpires = $false; 'msDS-UserPasswordExpiryTimeComputed' = [int64]::MaxValue })) {
            $state = Get-UserPasswordState $user $script:Today $script:Text
            $state.Password | Should -BeExactly "N'expire jamais"
            $state.PasswordSort | Should -Be ([int64]::MaxValue)
            $state.PasswordTone | Should -BeExactly ''
            $state.PasswordState | Should -BeExactly "N'expire jamais"
        }
    }

    It 'Says « À changer à la connexion » when AD gives 0, sorted first' {
        $state = Get-UserPasswordState ([pscustomobject]@{ PasswordNeverExpires = $false; 'msDS-UserPasswordExpiryTimeComputed' = 0 }) $script:Today $script:Text
        $state.Password | Should -BeExactly 'À changer à la connexion'
        $state.PasswordTone | Should -BeExactly 'warn'
        $state.PasswordSort | Should -Be 0
    }

    It 'Says « Expiré » in red for a password already expired' {
        $state = Get-TestState (Get-Date).AddDays(-2)
        $state.Password | Should -BeExactly 'Expiré'
        $state.PasswordTone | Should -BeExactly 'danger'
        $state.PasswordTip | Should -BeLike 'Expiré le *'
        $state.PasswordState | Should -BeExactly 'Expiré'
    }

    It 'Says « <Expected> » <Days> days ahead, <Tone>' -TestCases @(
        @{ Days = 1; Expected = 'Expire demain'; Tone = 'warn'; Filter = 'Expire dans 14 jours ou moins' }
        @{ Days = 5; Expected = 'Expire dans 5 jours'; Tone = 'warn'; Filter = 'Expire dans 14 jours ou moins' }
        @{ Days = 7; Expected = 'Expire dans 7 jours'; Tone = 'warn'; Filter = 'Expire dans 14 jours ou moins' }
        @{ Days = 8; Expected = 'Expire dans 8 jours'; Tone = ''; Filter = 'Expire dans 14 jours ou moins' }
        @{ Days = 14; Expected = 'Expire dans 14 jours'; Tone = ''; Filter = 'Expire dans 14 jours ou moins' }
    ) {
        $state = Get-TestState ($script:Today.AddDays($Days) + [timespan]'12:00')
        $state.Password | Should -BeExactly $Expected
        $state.PasswordTone | Should -BeExactly $Tone
        $state.PasswordState | Should -BeExactly $Filter
        $state.PasswordTip | Should -BeLike 'Expire le *'
    }

    It "Says « Expire aujourd'hui » for later today" {
        $later = [datetime]::Now.AddMinutes(5)
        if ($later.Date -ne $script:Today) { Set-ItResult -Skipped -Because 'too close to midnight' }
        $state = Get-TestState $later
        $state.Password | Should -BeExactly "Expire aujourd'hui"
        $state.PasswordTone | Should -BeExactly 'warn'
    }

    It 'Gives the date past 14 days, and sorts by the expiration' {
        $date = $script:Today.AddDays(40) + [timespan]'09:00'
        $state = Get-TestState $date
        $state.Password | Should -BeExactly ('Expire le {0}' -f $date.ToString('d', $script:Text.Culture))
        $state.PasswordState | Should -BeExactly 'Expire dans plus de 14 jours'
        $state.PasswordSort | Should -Be $date.ToFileTime()
        (Get-TestState $script:Today.AddDays(20)).PasswordSort | Should -BeLessThan $state.PasswordSort
    }
}

Describe 'Paramètres › Mots de passe: as it is saved' {
    BeforeAll { $script:SavedPasswordPath = $script:PasswordSettingPath }
    BeforeEach { $script:PasswordSettingPath = Join-Path $TestDrive 'motdepasse.json' }
    AfterAll { $script:PasswordSettingPath = $script:SavedPasswordPath }

    It 'Gives a generated password, « must change it » on, without a file' {
        $setting = Read-PasswordSetting
        $setting.Mode | Should -BeExactly 'Generated'
        $setting.Default | Should -BeNullOrEmpty
        $setting.MustChange | Should -BeTrue
    }

    It 'Keeps the default password encrypted in the file, and reads it back' {
        Save-PasswordSetting @{ Mode = 'Default'; Default = 'Bienvenue-2026!'; MustChange = $false }
        $file = [System.IO.File]::ReadAllText($script:PasswordSettingPath)
        $file | Should -Not -BeLike '*Bienvenue-2026!*'
        ($file | ConvertFrom-Json).Default | Should -Not -BeNullOrEmpty
        $setting = Read-PasswordSetting
        $setting.Mode | Should -BeExactly 'Default'
        $setting.Default | Should -BeExactly 'Bienvenue-2026!'
        $setting.MustChange | Should -BeFalse
    }

    It 'Saves no password when there is none' {
        Save-PasswordSetting @{ Mode = 'Generated'; Default = $null; MustChange = $true }
        ([System.IO.File]::ReadAllText($script:PasswordSettingPath) | ConvertFrom-Json).Default | Should -BeNullOrEmpty
    }

    It 'Has no default password when it was encrypted elsewhere (another account or computer)' {
        '{"Mode":"Default","MustChange":true,"Default":"01000000d08c9ddf0115d1118c7a00c04fc297eb0100000000"}' | Set-Content $script:PasswordSettingPath -Encoding utf8
        $setting = Read-PasswordSetting 6> $null
        $setting.Mode | Should -BeExactly 'Default'
        $setting.Default | Should -BeNullOrEmpty
    }

    It 'Takes a mode it does not know as a generated password' {
        '{"Mode":"Autre","MustChange":false}' | Set-Content $script:PasswordSettingPath -Encoding utf8
        $setting = Read-PasswordSetting
        $setting.Mode | Should -BeExactly 'Generated'
        $setting.MustChange | Should -BeFalse
    }
}

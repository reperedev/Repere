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

Describe "État: an expired account says so, in the page's search and in Nouveau mot de passe…" {
    BeforeAll {
        function Find-TestRow([string]$Login) {
            # The row the page's own search script makes for this user of the fake AD.
            $answer = & ([scriptblock]::Create($script:UserSearchScript)) -Domain 'demo.local' -LdapFilter "(sAMAccountName=$Login)" -LockedOnly $false -RowBuilder '' -Today (Get-Date).Date -Limit 10
            $answer.Error | Should -BeNullOrEmpty
            @($answer.Rows)[0]
        }
    }
    BeforeEach { Import-RepereFakeAD }

    It 'Says <Expected> for an account <Case>' -ForEach @(
        @{ Case = 'enabled'; Enabled = $true; Locked = $false; Expired = $false; Expected = 'Actif' }
        @{ Case = 'locked'; Enabled = $true; Locked = $true; Expired = $false; Expected = 'Verrouillé' }
        @{ Case = 'expired'; Enabled = $true; Locked = $false; Expired = $true; Expected = 'Expiré' }
        @{ Case = 'expired and locked: the expiration first, which an unlock leaves'; Enabled = $true; Locked = $true; Expired = $true; Expected = 'Expiré' }
        @{ Case = 'disabled and expired: disabled first'; Enabled = $false; Locked = $false; Expired = $true; Expected = 'Désactivé' }
    ) {
        Get-UserState $Enabled $Locked $Expired | Should -BeExactly $Expected
    }

    It 'Counts an account expired from the start of the day after its last day, as AD keeps it' {
        $now = Get-Date
        Test-UserExpired $null $now | Should -BeFalse
        Test-UserExpired $now.AddMinutes(-1) $now | Should -BeTrue
        Test-UserExpired $now.AddDays(1) $now | Should -BeFalse
    }

    It 'Reads AccountExpirationDate in the search: an expired account is Expiré, IsExpired, its unexpired neighbour Actif' {
        Set-ADAccountExpiration -Server 'demo.local' -Identity (Get-ADUser -Server 'demo.local' -LDAPFilter '(sAMAccountName=lperrin)').DistinguishedName -DateTime (Get-Date).Date.AddDays(-2)
        $row = Find-TestRow 'lperrin'
        $row.State | Should -BeExactly 'Expiré'
        $row.IsExpired | Should -BeTrue
        $row.IsEnabled | Should -BeTrue
        $other = Find-TestRow 'jbertrand'
        $other.State | Should -BeExactly 'Actif'
        $other.IsExpired | Should -BeFalse
    }

    It 'Reads a user that has no AccountExpirationDate at all as not expired' {
        Mock Get-ADUser { [pscustomobject]@{ Name = 'Julie Bertrand'; DisplayName = 'Julie Bertrand'; SamAccountName = 'jbertrand'; Enabled = $true; LockedOut = $false
                                             PasswordNeverExpires = $false; 'msDS-UserPasswordExpiryTimeComputed' = (Get-Date).AddDays(40).ToFileTime(); LastLogonDate = $null
                                             Title = $null; Department = $null; Description = $null; mail = $null; UserPrincipalName = $null
                                             DistinguishedName = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local' } }
        $row = Find-TestRow 'jbertrand'
        Should -Invoke Get-ADUser -Times 1 -Exactly
        $row.State | Should -BeExactly 'Actif'
        $row.IsExpired | Should -BeFalse
    }

    It 'Warns, before Réinitialiser, that the new password alone won''t sign in to an account <Case>' -ForEach @(
        @{ Case = 'disabled'; Enabled = $false; Expired = $false; Expected = @("Ce compte est désactivé : il ne pourra pas ouvrir de session avant d'être activé (Activer).") }
        @{ Case = 'expired'; Enabled = $true; Expired = $true; Expected = @("Ce compte a expiré : il ne pourra pas ouvrir de session tant que son expiration n'est pas repoussée (Propriétés, Modifier l'expiration…).") }
        @{ Case = 'disabled and expired'; Enabled = $false; Expired = $true; Expected = @(
            "Ce compte est désactivé : il ne pourra pas ouvrir de session avant d'être activé (Activer)."
            "Ce compte a expiré : il ne pourra pas ouvrir de session tant que son expiration n'est pas repoussée (Propriétés, Modifier l'expiration…).") }
    ) {
        Get-ResetWarning ([pscustomobject]@{ IsEnabled = $Enabled; IsExpired = $Expired; RequiresSmartcard = $false }) | Should -Be $Expected
    }

    It 'Warns of nothing for an account enabled and not expired' {
        @(Get-ResetWarning ([pscustomobject]@{ IsEnabled = $true; IsExpired = $false; RequiresSmartcard = $false })).Count | Should -Be 0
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

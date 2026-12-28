# The Utilisateurs page without its window (UserPage.ps1): the Mot de passe column, from when AD says the password
# expires (Get-UserPasswordState), État (expired accounts), what Nouveau mot de passe… warns of (a smart card, a disabled
# or expired account), and Paramètres › Mots de passe as it's saved (Read-PasswordSetting,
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

    It 'Never says krbtgt is disabled, which it is for good: only what its reset does' {
        $krbtgt = [pscustomobject]@{ IsEnabled = $false; IsExpired = $false; RequiresSmartcard = $false; Login = 'krbtgt'; SID = 'S-1-5-21-1-2-3-502' }
        $warnings = @(Get-ResetWarning $krbtgt)
        $warnings.Count | Should -Be 1
        $warnings[0] | Should -BeLike 'Compte krbtgt : *'
    }
}

Describe 'Nouveau mot de passe…: the generated password shown at once, its eye hiding it' {
    BeforeAll {
        # The main script's (not loaded here), as it is there.
        function ConvertTo-Visibility([bool]$Visible) { if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed } }
    }
    BeforeEach {
        # « Généré »'s box and its eye, as Show-UserResetDialog has them.
        $script:Eye = @{ Box = [System.Windows.Controls.TextBlock]::new(); Show = [System.Windows.Controls.Button]::new(); Password = 'Pomme-Nuage-Lapin-Piano-47'
                         Hide = [System.Windows.Controls.Button]::new() }
        $script:Eye.Hide.Visibility = 'Collapsed'
        $script:Dots = [string]::new([char]0x25CF, 12)
    }

    It 'Shows the password, then dots with one click, then the password again' {
        Set-NewPasswordShown $script:Eye $true
        $script:Eye.Box.Text | Should -BeExactly 'Pomme-Nuage-Lapin-Piano-47'
        $script:Eye.Hide.Visibility | Should -Be 'Visible'
        Set-NewPasswordShown $script:Eye $false
        $script:Eye.Box.Text | Should -BeExactly $script:Dots
        $script:Eye.Show.Visibility | Should -Be 'Visible'
        Set-NewPasswordShown $script:Eye $true
        $script:Eye.Box.Text | Should -BeExactly 'Pomme-Nuage-Lapin-Piano-47'
    }

    It 'Keeps another one hidden when it was, and shows it when it was shown' {
        Set-NewPasswordShown $script:Eye $false
        Set-ResetGenerated $script:Eye 'Tigre-Sapin-Moto-Jade-12'
        $script:Eye.Password | Should -BeExactly 'Tigre-Sapin-Moto-Jade-12'
        $script:Eye.Box.Text | Should -BeExactly $script:Dots
        Set-NewPasswordShown $script:Eye $true
        Set-ResetGenerated $script:Eye 'Ours-Miel-Pont-Dune-34'
        $script:Eye.Box.Text | Should -BeExactly 'Ours-Miel-Pont-Dune-34'
    }
}

Describe 'Nouveau mot de passe…: an account that signs in only with a smart card (S3)' {
    BeforeAll {
        function Find-TestRow([string]$Login) {
            $answer = & ([scriptblock]::Create($script:UserSearchScript)) -Domain 'demo.local' -LdapFilter "(sAMAccountName=$Login)" -LockedOnly $false -RowBuilder '' -Today (Get-Date).Date -Limit 10
            $answer.Error | Should -BeNullOrEmpty
            @($answer.Rows)[0]
        }
        $script:Smartcard = "Ce compte doit ouvrir sa session avec une carte à puce. Un mot de passe connu donne quand même accès au réseau (partages, applications) à qui le connaît."
    }
    BeforeEach { Import-RepereFakeAD }

    It 'Asks AD for SmartcardLogonRequired, and makes it the row''s RequiresSmartcard' {
        Mock Get-ADUser { [pscustomobject]@{ Name = 'Hugo Tremblay'; DisplayName = 'Hugo Tremblay'; SamAccountName = 'htremblay'; Enabled = $true; LockedOut = $false
                                             PasswordNeverExpires = $false; 'msDS-UserPasswordExpiryTimeComputed' = (Get-Date).AddDays(40).ToFileTime(); LastLogonDate = $null
                                             Title = $null; Department = $null; Description = $null; mail = $null; UserPrincipalName = $null; AccountExpirationDate = $null
                                             SmartcardLogonRequired = $true; DistinguishedName = 'CN=Hugo Tremblay,OU=Utilisateurs,DC=demo,DC=local' } }
        (Find-TestRow 'htremblay').RequiresSmartcard | Should -BeTrue
        Should -Invoke Get-ADUser -Times 1 -Exactly -ParameterFilter { $Properties -contains 'SmartcardLogonRequired' }
    }

    It 'Reads an account without it (the fake AD has none) as not requiring one' {
        (Find-TestRow 'jbertrand').RequiresSmartcard | Should -BeFalse
    }

    It 'Says it first, before what else the account lacks' {
        $warnings = @(Get-ResetWarning ([pscustomobject]@{ IsEnabled = $false; IsExpired = $false; RequiresSmartcard = $true }))
        $warnings.Count | Should -Be 2
        $warnings[0] | Should -BeExactly $script:Smartcard
    }

    It 'Enables Réinitialiser only while its box is ticked' {
        $window = [System.Windows.Window]::new()
        $panel = [System.Windows.Controls.StackPanel]::new()
        $box = [System.Windows.Controls.CheckBox]::new()
        $ok = [System.Windows.Controls.Button]::new()
        $ok.Name = 'dialog_ok'
        $null = $panel.Children.Add($box)
        $null = $panel.Children.Add($ok)
        $window.Content = $panel
        try {
            Register-ResetSmartcard $box
            $box.Visibility | Should -Be 'Visible'
            # As the dialog shows it (Loaded): not ticked, so not enabled.
            Update-ResetOk $box
            $ok.IsEnabled | Should -BeFalse
            $box.IsChecked = $true
            $ok.IsEnabled | Should -BeTrue
            $box.IsChecked = $false
            $ok.IsEnabled | Should -BeFalse
        }
        finally { $window.Close() }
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

    It 'Keeps a default password encrypted elsewhere when a save gives none, until one is typed' {
        $elsewhere = '01000000d08c9ddf0115d1118c7a00c04fc297eb0100000000'
        "{""Mode"":""Default"",""MustChange"":true,""Default"":""$elsewhere""}" | Set-Content $script:PasswordSettingPath -Encoding utf8
        $setting = Read-PasswordSetting 6> $null
        $setting.Protected | Should -BeExactly $elsewhere
        # As Paramètres saves another number of words, its password box empty on this computer.
        Save-PasswordSetting @{ Mode = 'Default'; Default = ''; MustChange = $true; Words = 2; Protected = $setting.Protected }
        $file = [System.IO.File]::ReadAllText($script:PasswordSettingPath) | ConvertFrom-Json
        "$($file.Default) $($file.Words)" | Should -BeExactly "$elsewhere 2"
        Save-PasswordSetting @{ Mode = 'Default'; Default = 'Bienvenue-2026!'; MustChange = $true; Words = 2; Protected = $setting.Protected }
        $setting = Read-PasswordSetting
        $setting.Default | Should -BeExactly 'Bienvenue-2026!'
        $setting.Protected | Should -BeNullOrEmpty
    }

    It 'Takes a mode it does not know as a generated password' {
        '{"Mode":"Autre","MustChange":false}' | Set-Content $script:PasswordSettingPath -Encoding utf8
        $setting = Read-PasswordSetting
        $setting.Mode | Should -BeExactly 'Generated'
        $setting.MustChange | Should -BeFalse
    }

    It 'Gives 3 words without a file, or a file of an older Repère without them' {
        (Read-PasswordSetting).Words | Should -Be 3
        '{"Mode":"Generated","MustChange":true}' | Set-Content $script:PasswordSettingPath -Encoding utf8
        (Read-PasswordSetting).Words | Should -Be 3
    }

    It 'Saves the number of words chosen, and reads it back: <Words>' -ForEach @(@{ Words = 2 }, @{ Words = 6 }) {
        Save-PasswordSetting @{ Mode = 'Generated'; Default = $null; MustChange = $true; Words = $Words }
        ([System.IO.File]::ReadAllText($script:PasswordSettingPath) | ConvertFrom-Json).Words | Should -Be $Words
        (Read-PasswordSetting).Words | Should -Be $Words
    }

    It 'Takes a number of words not offered as 3: <Saved>' -ForEach @(@{ Saved = '1' }, @{ Saved = '7' }, @{ Saved = '"trois"' }, @{ Saved = 'null' }, @{ Saved = '3.5' }) {
        "{""Mode"":""Generated"",""MustChange"":true,""Words"":$Saved}" | Set-Content $script:PasswordSettingPath -Encoding utf8
        (Read-PasswordSetting).Words | Should -Be 3
    }
}

Describe 'Get-UserPrimaryAction: Déverrouiller is the accent button for one locked-out account' {
    It 'Is Déverrouiller for exactly one locked-out account' {
        Get-UserPrimaryAction @([pscustomobject]@{ IsLocked = $true }) | Should -BeExactly 'Unlock'
    }

    It 'Stays Propriétés… for an account that is not locked out, for several, and for none' {
        Get-UserPrimaryAction @([pscustomobject]@{ IsLocked = $false }) | Should -BeExactly 'Details'
        Get-UserPrimaryAction @([pscustomobject]@{ IsLocked = $true }, [pscustomobject]@{ IsLocked = $true }) | Should -BeExactly 'Details'
        Get-UserPrimaryAction @([pscustomobject]@{ IsLocked = $true }, [pscustomobject]@{ IsLocked = $false }) | Should -BeExactly 'Details'
        Get-UserPrimaryAction @() | Should -BeExactly 'Details'
    }
}

Describe 'Start-UserRowRead: a user opened from elsewhere' {
    BeforeAll {
        Import-RepereFakeAD
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $state.ImportPSModule((Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'))
        $script:rowBuilderScript = $script:LanguageScript + [Environment]::NewLine + [string](Get-RepereRowBuilder)
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2, $state, $Host)
        $script:searchPool.Open()
        # The window's dispatcher would hand the row over once the timer's tick is done: the test does it.
        $script:win = [pscustomobject]@{ Dispatcher = [pscustomobject]@{} }
        $script:win.Dispatcher | Add-Member ScriptMethod BeginInvoke { }

        function Read-TestRow([string]$Login, [string[]]$Domains) {
            $script:Given = $null
            Start-UserRowRead "(sAMAccountName=$Login)" $Domains -Context 'mine' -OnDone { param($context, $row, $problem) $script:Given = @{ Context = $context; Row = $row; Problem = $problem } }
            for ($i = 0; $i -lt 200 -and -not $script:UserRowReads.Count; $i++) { Start-Sleep -Milliseconds 50; Complete-BackgroundRead }
            Complete-UserRowRead
            $script:Given
        }
    }
    AfterAll {
        $script:searchPool.Dispose()
        $script:searchPool = $script:win = $null
    }

    It 'Gives the same row as the page''s search, from the domain that has it' {
        $given = Read-TestRow 'mdurand' 'nord.demo.local', 'demo.local'
        $given.Problem | Should -BeNullOrEmpty
        $given.Context | Should -BeExactly 'mine'
        $given.Row.Login | Should -BeExactly 'mdurand'
        $given.Row.Domain | Should -BeExactly 'demo.local'
        $shell = [powershell]::Create()
        $shell.RunspacePool = $script:searchPool
        try {
            $null = $shell.AddScript($script:UserPage.Script).AddParameters(@{ Domain = 'demo.local'; LdapFilter = '(sAMAccountName=mdurand)'; LockedOnly = $false; RowBuilder = $script:rowBuilderScript; Today = (Get-Date).Date })
            $answer = @($shell.Invoke())[0]
        }
        finally { $shell.Dispose() }
        $answer.Error | Should -BeNullOrEmpty
        $given.Row | ConvertTo-Json | Should -BeExactly (@($answer.Rows)[0] | ConvertTo-Json)
    }

    It 'Gives no row for a user nobody has, and why when a domain can''t be read' {
        $given = Read-TestRow 'inconnu' 'demo.local'
        $given.Row | Should -BeNullOrEmpty
        $given.Problem | Should -BeNullOrEmpty
        $given = Read-TestRow 'mdurand' 'absent.local'
        $given.Row | Should -BeNullOrEmpty
        $given.Problem | Should -Not -BeNullOrEmpty
    }
}

Describe 'Utilisateurs: a search that finds one account selects it' {
    It 'Is asked for by the page, Groupes and Ordinateurs not' {
        $script:UserPage['SelectSingle'] | Should -BeTrue
    }
}

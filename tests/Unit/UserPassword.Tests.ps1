# Nouveau mot de passe…, without its window: what Set-UserPasswordWrite (UserPage.ps1) sends to the fake AD and in what
# order, and what Complete-UserPassword makes of each outcome: the row, the problems shown with the password, or no
# password at all when it wasn't set. Running it in the background, and a DC that stops answering, are tested by
# Timeouts.Tests.ps1; the dialog itself by Test-RepereUI.ps1's UserPage session.
#   In the fake AD, Marc Durand is locked out, Nathalie Lévy's password can't be reset by the user (DenyWrite), the
#   service account's password never expires, and the domain wants at least 10 characters.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $env:REPERE_FAKEAD_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-password-tests-$PID.log"

    # What the main script and the window give (not loaded here): the dialogs and the rows they update, kept, not shown.
    $script:Shown = [System.Collections.Generic.List[string]]::new()
    function Show-Dialog { param([string]$Title, [string]$Message, $Owner, [string]$Icon, [string]$Tone) $script:Shown.Add("Dialog: $Title | $Message") }
    function Show-NewPassword { param($Row, [string]$Password, [bool]$MustChange, [string[]]$Problems, $Owner, [switch]$Unsure, [int]$Timeout) $script:Shown.Add("Password: $Password | Unsure=$([bool]$Unsure) | $($Problems -join ' ; ')") }
    function Sync-UserPageRow {}
    function Update-OpenUserDetail {}
    function Update-UserDetail {}

    function New-UserRow([string]$Login, [string]$Domain = 'demo.local') {
        # A row of the Utilisateurs page for a user of the fake AD, as the page shows it.
        $user = Get-ADUser -Server $Domain -LDAPFilter "(sAMAccountName=$Login)" -Properties LockedOut, PasswordNeverExpires | Select-Object -First 1
        [pscustomobject]@{
            Login = $Login; Name = [string]$user.Name; Domain = $Domain; DistinguishedName = [string]$user.DistinguishedName
            IsLocked = [bool]$user.LockedOut; IsEnabled = $true; IsExpired = $false; State = $(if ($user.LockedOut) { 'Verrouillé' } else { 'Actif' })
            PasswordNeverExpires = [bool]$user.PasswordNeverExpires
            Password = 'Expire dans 40 jours'; PasswordTone = ''; PasswordTip = ''; PasswordSort = [int64]40; PasswordState = 'Expire dans plus de 14 jours'
        }
    }

    function ConvertTo-TestSecure([string]$Text) {
        $secure = [securestring]::new()
        foreach ($char in $Text.ToCharArray()) { $secure.AppendChar($char) }
        $secure
    }

    function Invoke-TestWrite($Row, [string]$Typed, [bool]$MustChange, [bool]$Unlock, [bool]$Enable) {
        # Set-UserPasswordWrite as its runspace runs it, for the password $Typed: its progress, step by step.
        $script:WriteProgress = [hashtable]::Synchronized(@{})
        Set-UserPasswordWrite (ConvertTo-WriteUser $Row) (ConvertTo-TestSecure $Typed) $MustChange $Unlock $Enable
        $script:WriteProgress
    }

    function Get-Sent {
        # The changes the fake AD received, in their order.
        @(Read-FakeADLog | Where-Object Command -in 'Set-ADAccountPassword', 'Set-ADUser', 'Unlock-ADAccount', 'Enable-ADAccount')
    }

    function New-Outcome([hashtable]$Progress, [bool]$TimedOut, [string]$Problem) {
        # What Start-ADWrite gives Complete-UserPassword.
        @{ Result = $null; Problem = $Problem; TimedOut = $TimedOut; Progress = $Progress; Timeout = 45 }
    }

    function New-Write($Row, [bool]$MustChange, [bool]$Unlock, [bool]$Enable) {
        @{ Row = $Row; Password = 'Tigre-Bleu-42'; MustChange = $MustChange; Unlock = $Unlock; Enable = $Enable; Owner = $null; Detail = $null }
    }

    function New-DisabledRow {
        # Sophie Rey, disabled in the fake AD, as the page shows her.
        $row = New-UserRow 'srey'
        $row.IsEnabled = $false
        $row.State = 'Désactivé'
        $row
    }
}

AfterAll {
    Clear-FakeADLog
    $env:REPERE_FAKEAD_LOG = $null
    $script:WriteProgress = $null
}

Describe 'Set-UserPassword: a password left empty' {
    BeforeEach {
        Import-RepereFakeAD
        Clear-FakeADLog
        $script:Shown.Clear()
    }

    It 'Says nothing changed, and sends nothing' {
        $reads = $script:BackgroundReadList.Count
        Set-UserPassword (New-UserRow 'mdurand') '' $true $true $null $null
        $script:Shown | Should -Be @("Dialog: Nouveau mot de passe | ✖ mdurand : aucun mot de passe entré, rien n'a changé.")
        $script:BackgroundReadList.Count | Should -Be $reads
        Get-Sent | Should -HaveCount 0
    }
}

Describe 'Set-UserPasswordWrite: what goes to AD, and in what order' {
    BeforeEach {
        Import-RepereFakeAD
        Clear-FakeADLog
        $script:DomainCache.Clear()
    }

    It 'Sets the password, then « must change it », then unlocks, all on the PDC' {
        $row = New-UserRow 'mdurand'
        $progress = Invoke-TestWrite $row 'Tigre-Bleu-42' $true $true
        foreach ($step in 'Password', 'MustChange', 'Unlock') { $progress[$step].Problem | Should -BeNullOrEmpty -Because $step }
        $sent = Get-Sent
        $sent.Command | Should -Be 'Set-ADAccountPassword', 'Set-ADUser', 'Unlock-ADAccount'
        $sent.Server | Sort-Object -Unique | Should -Be 'dc1.demo.local'
        $sent[0].Reset | Should -BeTrue
        $sent[1].ChangePasswordAtLogon | Should -BeTrue
        $user = Get-ADUser -Server demo.local -Identity $row.DistinguishedName -Properties LockedOut, PasswordExpired
        $user.LockedOut | Should -BeFalse
        $user.PasswordExpired | Should -BeTrue
    }

    It 'Sends the password as a SecureString, which the log never holds' {
        $null = Invoke-TestWrite (New-UserRow 'mdurand') 'Tigre-Bleu-42' $false $false
        (Get-Sent)[0].Length | Should -Be 13
        [System.IO.File]::ReadAllText($env:REPERE_FAKEAD_LOG) | Should -Not -BeLike '*Tigre-Bleu-42*'
    }

    It 'Only sets the password when neither « must change it » nor the unlock is asked for' {
        $progress = Invoke-TestWrite (New-UserRow 'mdurand') 'Tigre-Bleu-42' $false $false
        $progress.Keys | Should -Be @('Password')
        (Get-Sent).Command | Should -Be @('Set-ADAccountPassword')
    }

    It 'Stops at a password the domain refuses: nothing else is sent' -TestCases @(
        @{ Case = 'too short for the policy'; Login = 'mdurand'; Password = 'Court-1'; Why = '*length, complexity, or history*' }
        @{ Case = 'an account the user may not reset'; Login = 'nlevy'; Password = 'Tigre-Bleu-42'; Why = 'Access is denied' }
    ) {
        $row = New-UserRow $Login
        $progress = Invoke-TestWrite $row $Password $true $true $true
        $progress.Password.Problem | Should -BeLike $Why
        $progress.Keys | Should -Be @('Password')
        (Get-Sent).Command | Should -Be @('Set-ADAccountPassword')
        if ($row.IsLocked) { (Get-ADUser -Server demo.local -Identity $row.DistinguishedName -Properties LockedOut).LockedOut | Should -BeTrue }
    }

    It 'Still unlocks when « must change it » is refused' {
        # The service account's password never expires: AD refuses « must change it » for it.
        $progress = Invoke-TestWrite (New-UserRow 'svc-sauvegarde') 'Tigre-Bleu-42' $true $true
        $progress.Password.Problem | Should -BeNullOrEmpty
        $progress.MustChange.Problem | Should -BeLike 'ChangePasswordAtLogon can not be set*'
        $progress.Unlock.Problem | Should -BeNullOrEmpty
    }

    It 'Says an unlock that failed, the password being set' {
        Mock Unlock-ADAccount { throw 'Insufficient access rights to perform the operation' }
        $progress = Invoke-TestWrite (New-UserRow 'mdurand') 'Tigre-Bleu-42' $false $true
        $progress.Password.Problem | Should -BeNullOrEmpty
        $progress.Unlock.Problem | Should -BeExactly 'Insufficient access rights to perform the operation'
    }

    It 'Enables a disabled account last, once the password is set, on the PDC' {
        $row = New-DisabledRow
        (Get-ADUser -Server demo.local -Identity $row.DistinguishedName).Enabled | Should -BeFalse
        $progress = Invoke-TestWrite $row 'Tigre-Bleu-42' $true $false $true
        foreach ($step in 'Password', 'MustChange', 'Enable') { $progress[$step].Problem | Should -BeNullOrEmpty -Because $step }
        $sent = Get-Sent
        $sent.Command | Should -Be 'Set-ADAccountPassword', 'Set-ADUser', 'Enable-ADAccount'
        $sent.Server | Sort-Object -Unique | Should -Be 'dc1.demo.local'
        $sent[2].Identity | Should -BeExactly $row.DistinguishedName
        (Get-ADUser -Server demo.local -Identity $row.DistinguishedName).Enabled | Should -BeTrue
    }

    It 'Enables nothing unless asked' {
        $row = New-DisabledRow
        $progress = Invoke-TestWrite $row 'Tigre-Bleu-42' $false $false $false
        $progress.Keys | Should -Be @('Password')
        (Get-ADUser -Server demo.local -Identity $row.DistinguishedName).Enabled | Should -BeFalse
    }

    It 'Says an enabling that failed, the password being set' {
        Mock Enable-ADAccount { throw 'Insufficient access rights to perform the operation' }
        $progress = Invoke-TestWrite (New-DisabledRow) 'Tigre-Bleu-42' $false $false $true
        $progress.Password.Problem | Should -BeNullOrEmpty
        $progress.Enable.Problem | Should -BeExactly 'Insufficient access rights to perform the operation'
    }

    It "Sets the password on another DC when the PDC doesn't answer" {
        $env:REPERE_FAKEAD_UNREACHABLE = 'dc1.demo.local'
        try { $progress = Invoke-TestWrite (New-UserRow 'mdurand') 'Tigre-Bleu-42' $true $true }
        finally { $env:REPERE_FAKEAD_UNREACHABLE = $null }
        foreach ($step in 'Password', 'MustChange', 'Unlock') { $progress[$step].Problem | Should -BeNullOrEmpty -Because $step }
        # The PDC tried once; then the rest where the password went.
        (Get-Sent).Server | Should -Be 'dc1.demo.local', 'dc2.demo.local', 'dc2.demo.local', 'dc2.demo.local'
    }
}

Describe 'Complete-UserPassword: what it shows, and the row' {
    BeforeAll { Import-RepereFakeAD }

    BeforeEach { $script:Shown.Clear() }

    It 'Shows no password when it was not set, and leaves the row as it was' {
        $row = New-UserRow 'mdurand'
        Complete-UserPassword (New-Write $row $true $true) (New-Outcome @{ Password = @{ Problem = 'Access is denied' } })
        $script:Shown | Should -Be @('Dialog: Nouveau mot de passe | ✖ mdurand : mot de passe non réinitialisé (Access is denied)')
        $row.Password | Should -BeExactly 'Expire dans 40 jours'
        $row.IsLocked | Should -BeTrue
    }

    It 'Shows the password, the row saying it must be changed and unlocked, when all went well' {
        $row = New-UserRow 'mdurand'
        Complete-UserPassword (New-Write $row $true $true) (New-Outcome @{ Password = @{ Problem = $null }; MustChange = @{ Problem = $null }; Unlock = @{ Problem = $null } })
        $script:Shown | Should -Be @('Password: Tigre-Bleu-42 | Unsure=False | ')
        $row.Password | Should -BeExactly 'À changer à la connexion'
        $row.PasswordTone | Should -BeExactly 'warn'
        $row.IsLocked | Should -BeFalse
        $row.State | Should -BeExactly 'Actif'
    }

    It 'Leaves an expired account « Expiré » once unlocked' {
        $row = New-UserRow 'mdurand'
        $row.IsExpired = $true
        $row.State = 'Expiré'
        Complete-UserPassword (New-Write $row $true $true) (New-Outcome @{ Password = @{ Problem = $null }; MustChange = @{ Problem = $null }; Unlock = @{ Problem = $null } })
        $row.IsLocked | Should -BeFalse
        $row.State | Should -BeExactly 'Expiré'
    }

    It 'Says « Réinitialisé » without « must change it », and when it expires next' -TestCases @(
        @{ NeverExpires = $false; State = 'Expire dans plus de 14 jours' }
        @{ NeverExpires = $true; State = "N'expire jamais" }
    ) {
        $row = New-UserRow 'mdurand'
        $row.PasswordNeverExpires = $NeverExpires
        Complete-UserPassword (New-Write $row $false $false) (New-Outcome @{ Password = @{ Problem = $null } })
        $row.Password | Should -BeExactly 'Réinitialisé'
        $row.PasswordState | Should -BeExactly $State
    }

    It 'Shows the password with what of the rest failed, the row saying only what was done' {
        $row = New-UserRow 'mdurand'
        Complete-UserPassword (New-Write $row $true $true) (New-Outcome @{ Password = @{ Problem = $null }; MustChange = @{ Problem = 'refusé' }; Unlock = @{ Problem = 'Accès refusé' } })
        $script:Shown | Should -Be @('Password: Tigre-Bleu-42 | Unsure=False | « doit le changer » non appliqué (refusé) ; compte non déverrouillé (Accès refusé)')
        $row.Password | Should -BeExactly 'Expire dans 40 jours'
        $row.IsLocked | Should -BeTrue
    }

    It 'Says the rest may not be done when the DC stopped answering after the password' {
        $row = New-UserRow 'mdurand'
        Complete-UserPassword (New-Write $row $true $true) (New-Outcome @{ Password = @{ Problem = $null } } $true 'délai dépassé')
        $script:Shown | Should -Be @('Password: Tigre-Bleu-42 | Unsure=False | « doit le changer » peut-être non appliqué (délai dépassé) ; compte peut-être non déverrouillé (délai dépassé)')
        $row.IsLocked | Should -BeTrue
    }

    It 'Shows the row « Actif » once the account is enabled' {
        $row = New-DisabledRow
        Complete-UserPassword (New-Write $row $true $false $true) (New-Outcome @{ Password = @{ Problem = $null }; MustChange = @{ Problem = $null }; Enable = @{ Problem = $null } })
        $script:Shown | Should -Be @('Password: Tigre-Bleu-42 | Unsure=False | ')
        $row.IsEnabled | Should -BeTrue
        $row.State | Should -BeExactly 'Actif'
    }

    It 'Leaves the row « Désactivé », saying why, when enabling failed or may not be done' -TestCases @(
        @{ Case = 'refused'; Progress = @{ Password = @{ Problem = $null }; Enable = @{ Problem = 'Accès refusé' } }; TimedOut = $false; Said = 'compte non réactivé (Accès refusé)' }
        @{ Case = 'no answer'; Progress = @{ Password = @{ Problem = $null } }; TimedOut = $true; Said = 'compte peut-être non réactivé (délai dépassé)' }
    ) {
        $row = New-DisabledRow
        Complete-UserPassword (New-Write $row $false $false $true) (New-Outcome $Progress $TimedOut $(if ($TimedOut) { 'délai dépassé' }))
        $script:Shown | Should -Be @("Password: Tigre-Bleu-42 | Unsure=False | $Said")
        $row.IsEnabled | Should -BeFalse
        $row.State | Should -BeExactly 'Désactivé'
    }
}

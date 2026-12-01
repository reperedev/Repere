# Where a real Active Directory answers differently from the fake AD (src\FakeAD\FakeAD.psm1), for the code that
# depends on it: each Describe mocks the real behaviour (documented by Microsoft, cited) and runs Repère's own code on
# it. A user's email is found although a real DC's anr leaves mail out, and a legacy LAPS password read through
# Get-LapsADPassword names its account.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD

    # --- ANR as a real DC evaluates it ([MS-ADTS] 3.1.1.3.1.3.4, "Ambiguous Name Resolution"): (anr=v) becomes
    # (|(A1=v*)...(An=v*)) over the attributes whose searchFlags has fANR, plus, when v holds a space, givenName/sn split
    # at the first space in both orders. The default ANR set since Windows Server 2008 (learn.microsoft.com,
    # adschema/attributes-anr): displayName, givenName, legacyExchangeDN (exact match only), msDS-AdditionalSamAccountName,
    # msDS-Phonetic*, physicalDeliveryOfficeName, proxyAddresses, name (RDN), sAMAccountName, sn. Neither mail nor
    # userPrincipalName is in it.
    function Test-RealAnr($User, [string]$Value) {
        $prefixed = @($User.DisplayName, $User.GivenName, $User.Office, $User.Name, $User.SamAccountName, $User.Surname) + @($User.proxyAddresses)
        if (@($prefixed | Where-Object { $_ -and "$_".StartsWith($Value, [System.StringComparison]::OrdinalIgnoreCase) }).Count) { return $true }
        if ($Value.Contains(' ')) {
            $first, $second = $Value.Split(' ', 2)
            $starts = { param($text, $start) $text -and "$text".StartsWith($start, [System.StringComparison]::OrdinalIgnoreCase) }
            if ((& $starts $User.GivenName $first) -and (& $starts $User.Surname $second)) { return $true }
            if ((& $starts $User.GivenName $second) -and (& $starts $User.Surname $first)) { return $true }
        }
        $false
    }

    function Test-RealUserFilter($User, [string]$Filter) {
        # The clauses a real DC evaluates in the page's filter that say who the text finds: (anr=…) as above, and the
        # prefix searches (mail=…*) and (userPrincipalName=…*). Whether any of them finds $User.
        $decode = { param($text) $text -replace '\\2a', '*' -replace '\\28', '(' -replace '\\29', ')' -replace '\\5c', '\' }
        if ($Filter -match '\(anr=([^)]*)\)' -and (Test-RealAnr $User (& $decode $Matches[1]))) { return $true }
        foreach ($attribute in 'mail', 'userPrincipalName') {
            if ($Filter -match "\($attribute=([^)*]*)\*\)" -and $User.$attribute -and "$($User.$attribute)".StartsWith((& $decode $Matches[1]), [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        $false
    }

    # A user as a real domain has her: her mail also in proxyAddresses, as Exchange or Entra Connect keep it (SMTP:…).
    $script:RealUser = [pscustomobject]@{
        Name = 'Julie Bertrand'; DisplayName = 'Julie Bertrand'; GivenName = 'Julie'; Surname = 'Bertrand'; SamAccountName = 'jbertrand'
        UserPrincipalName = 'jbertrand@demo.local'; mail = 'julie.bertrand@demo.com'; proxyAddresses = @('SMTP:julie.bertrand@demo.com')
        Office = $null; Title = "Agente d'accueil"; Department = 'Accueil'; Description = $null; Enabled = $true; LockedOut = $false
        LastLogonDate = (Get-Date).AddDays(-1); PasswordExpired = $false; PasswordNeverExpires = $false; PasswordLastSet = (Get-Date).AddDays(-20)
        'msDS-UserPasswordExpiryTimeComputed' = (Get-Date).AddDays(70).ToFileTime()
        DistinguishedName = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
    }

    function Invoke-TestUserSearch([string]$Text) {
        # The Utilisateurs page's « Nom, identifiant ou courriel » search, its filter built as Invoke-PageSearch builds it
        # (SearchPage.ps1:458-459), run by the page's own search script (UserPage.ps1's UserSearchScript).
        $type = $script:UserSearchTypes['Nom, identifiant ou courriel']
        $filter = $script:UserPage.Ldap -f ($type.Match -f (Get-LdapText $Text))
        $search = [scriptblock]::Create($script:UserSearchScript)
        & $search -Domain 'demo.local' -LdapFilter $filter -LockedOnly $false -RowBuilder '' -Today (Get-Date).Date -Limit 0 -Entries @() -Clock $null
    }

    # ComputerActions.ps1 loads only with the window: Get-LapsPassword alone, from its source (as Laps.Tests.ps1 does).
    $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
    $definition = $actions.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-LapsPassword' }, $true)
    . ([scriptblock]::Create($definition.Extent.Text))
}

Describe 'Users « Nom, identifiant ou courriel »: real ANR does not search mail (FakeAD.psm1:696 does)' {
    It 'the fake finds a user by her email (passes: what hides the bug)' {
        $result = Invoke-TestUserSearch 'jbertrand@demo.local'
        @($result.Rows | ForEach-Object Login) | Should -Contain 'jbertrand'
    }

    It 'finds a user by her email on a real DC (ANR over the default set: mail is not in it)' {
        Mock Get-ADUser {
            if (Test-RealUserFilter $script:RealUser $LDAPFilter) { $script:RealUser }
        }
        # The UI promises it: « Le début du prénom, du nom, de l'identifiant ou du courriel ».
        $result = Invoke-TestUserSearch 'julie.bertrand@demo.com'
        $result.Error | Should -BeNullOrEmpty
        @($result.Rows | ForEach-Object Login) | Should -Contain 'jbertrand' -Because 'the page says it searches the email; on a real DC (anr=…) never looks at mail'
    }

    It 'control: the real-ANR mock does find her by her login and by « first last » (passes: the harness works)' {
        Mock Get-ADUser {
            if (Test-RealUserFilter $script:RealUser $LDAPFilter) { $script:RealUser }
        }
        @((Invoke-TestUserSearch 'jbert').Rows | ForEach-Object Login) | Should -Contain 'jbertrand'
        @((Invoke-TestUserSearch 'jul ber').Rows | ForEach-Object Login) | Should -Contain 'jbertrand'
        Should -Invoke Get-ADUser -Times 2 -Exactly
    }

    It 'finds a user by the start of her email on a real DC' {
        Mock Get-ADUser {
            if (Test-RealUserFilter $script:RealUser $LDAPFilter) { $script:RealUser }
        }
        @((Invoke-TestUserSearch 'julie.bert').Rows | ForEach-Object Login) | Should -Contain 'jbertrand'
    }
}

Describe 'Mot de passe LAPS: a legacy LAPS password read through Get-LapsADPassword (FakeAD.psm1:1205 returns nothing for it)' {
    BeforeEach { $script:hasLapsCommand = $true }

    It 'names the account as it does when it reads ms-Mcs-AdmPwd itself' {
        # Get-LapsADPassword's own documented output for a legacy LAPS computer (Example 6 of its help): Account and
        # PasswordUpdateTime empty, Source LegacyLapsCleartextPassword.
        Mock Get-LapsADPassword {
            [pscustomobject]@{
                ComputerName = 'LEGACY01'; DistinguishedName = 'CN=LEGACY01,OU=Postes,DC=demo,DC=local'; Account = $null; Password = 'Z#x}&7BluHf3{r+C218'
                PasswordUpdateTime = $null; ExpirationTimestamp = (Get-Date).AddDays(10); Source = 'LegacyLapsCleartextPassword'
                DecryptionStatus = 'NotApplicable'; AuthorizedDecryptor = 'NotApplicable'
            }
        }
        Mock Get-ADComputer { throw 'not reached: Get-LapsADPassword gave the password' }
        $laps = Get-LapsPassword 'CN=LEGACY01,OU=Postes,DC=demo,DC=local' 'demo.local'
        $laps.Kind | Should -BeExactly 'LAPS hérité'
        $laps.Password | Should -BeExactly 'Z#x}&7BluHf3{r+C218'
        # What Repère says for the same password read from the attribute (ComputerActions.ps1:360, Laps.Tests.ps1:68).
        $laps.Account | Should -BeExactly 'administrateur intégré (ou celui de la GPO LAPS)'
    }
}

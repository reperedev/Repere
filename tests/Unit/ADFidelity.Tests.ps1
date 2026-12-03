# Where a real Active Directory answers differently from the fake AD (src\FakeAD\FakeAD.psm1), for the code that
# depends on it: each Describe mocks the real behaviour (documented by Microsoft, cited) and runs Repère's own code on
# it. A user's email is found although a real DC's anr leaves mail out, and a legacy LAPS password read through
# Get-LapsADPassword names its account. Then the fake AD's own user delete (Supprimer de l'AD), pinned to what
# Microsoft documents a DC does: [MS-ADTS] (learn.microsoft.com/openspecs/windows_protocols/ms-adts) and the
# ActiveDirectory module's help. Each of those Describes reloads the fake AD before and after each test.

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

    # --- A user deleted from the fake AD, and what is left of her: the user before (Get-ADUser -Properties *), and the
    # object a DC keeps in CN=Deleted Objects, read as Repère reads it, by objectGUID with -IncludeDeletedObjects (the
    # Show Deleted and Show Deactivated Links controls, as Remove-ADObject's help says of that parameter).
    function Remove-TestUser([string]$DistinguishedName) {
        $before = Get-ADUser -Identity $DistinguishedName -Properties *
        Remove-ADUser -Identity $DistinguishedName -Confirm:$false
        @{ Before = $before; Deleted = Get-ADObject -Identity "$($before.ObjectGUID)" -IncludeDeletedObjects -Properties * }
    }

    # objectSid: Get-ADUser shows it as SID, and the fake AD keeps that name on a deleted user (Get-ADObject shows it as
    # objectSid).
    function Get-TestSid($Object) {
        foreach ($name in 'objectSid', 'SID') { if ($Object.PSObject.Properties[$name]) { return "$($Object.PSObject.Properties[$name].Value)" } }
    }

    # How long a deleted object can come back, as a DC since Windows Server 2008 R2 reads it ([MS-ADTS] 3.1.1.1.5.1,
    # "Tombstone Lifetime and Deleted-Object Lifetime"), from CN=Directory Service,CN=Windows NT,CN=Services,<config>:
    # tombstoneLifetime, 60 days when not set, 2 at least; msDS-DeletedObjectLifetime, the tombstone lifetime when not
    # set, 2 at least. A deleted-object stays one for the deleted-object lifetime, then a recycled-object (a tombstone)
    # for the tombstone lifetime.
    function Get-SpecLifetime($Service) {
        $read = { param($name) $property = $Service.PSObject.Properties[$name]; if ($property -and $null -ne $property.Value) { [int]$property.Value } }
        $tombstone = & $read 'tombstoneLifetime'
        if ($null -eq $tombstone) { $tombstone = 60 } elseif ($tombstone -lt 2) { $tombstone = 2 }
        $deleted = & $read 'msDS-deletedObjectLifetime'
        if ($null -eq $deleted) { $deleted = $tombstone } elseif ($deleted -lt 2) { $deleted = 2 }
        @{ Tombstone = $tombstone; DeletedObject = $deleted }
    }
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

Describe 'Supprimer de l''AD: a user who holds objects is no leaf ([MS-ADTS] 3.1.1.5.5.5, "Constraints")' {
    # "If the object being deleted has descendants, the delete operation fails with notAllowedOnNonleaf /
    # ERROR_DS_CHILDREN_EXIST" (8332 from the DC), unless the request carries the tree delete control (3.1.1.5.5.7,
    # "Tree-delete Operation"), which Remove-ADObject -Recursive sends: Remove-ADUser has no -Recursive, and the module
    # reports the refusal as 8213, ERROR_DS_CANT_ON_NON_LEAF, "The directory service can perform the requested operation
    # only on a leaf object." (learn.microsoft.com, win32/debug/system-error-codes--8200-8999-). Remove-ADObject's help:
    # "If the object … has child objects, you must specify the Recursive parameter". Julie Bertrand holds her
    # ActiveSync devices.
    BeforeEach {
        Import-RepereFakeAD
        $script:julie = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        $script:devices = "CN=ExchangeActiveSyncDevices,$script:julie"
    }
    AfterEach { $env:REPERE_FAKEAD_RECYCLE_BIN = $null; Import-RepereFakeAD }

    It 'Remove-ADUser is refused with 8213, and deletes nothing' {
        $refused = { Remove-ADUser -Identity $script:julie -Confirm:$false } | Should -Throw -PassThru
        $refused.Exception.ErrorCode | Should -Be 8213
        $refused.Exception.Message | Should -BeExactly 'The directory service can perform the requested operation only on a leaf object'
        (Get-ADUser -Identity $script:julie).DistinguishedName | Should -BeExactly $script:julie
        @(Get-ADObject -SearchBase $script:julie -SearchScope OneLevel -Filter *).DistinguishedName | Should -Contain $script:devices
    }

    It 'once what she holds is removed (Remove-ADObject -Recursive), she is a leaf and Remove-ADUser deletes her' {
        Remove-ADObject -Identity $script:devices -Recursive -Confirm:$false
        @(Get-ADObject -SearchBase $script:julie -SearchScope OneLevel -Filter *) | Should -BeNullOrEmpty
        Remove-ADUser -Identity $script:julie -Confirm:$false
        { Get-ADUser -Identity $script:julie } | Should -Throw 'Cannot find an object with identity*'
    }

    It 'Remove-ADObject -Recursive on her (the tree delete control) deletes her with what she holds' {
        $guid = (Get-ADUser -Identity $script:julie).ObjectGUID
        Remove-ADObject -Identity $script:julie -Recursive -Confirm:$false
        { Get-ADUser -Identity $script:julie } | Should -Throw 'Cannot find an object with identity*'
        (Get-ADObject -Identity "$guid" -IncludeDeletedObjects -Properties *).isDeleted | Should -BeTrue
    }
}

Describe 'Supprimer de l''AD, Recycle Bin on: a deleted user is a deleted-object ([MS-ADTS] 3.1.1.5.5.6.2, 3.1.1.5.5.1.2)' {
    # 3.1.1.5.5.6.2, "Transformation into a Deleted-Object": isDeleted set, lastKnownParent set to the parent's DN, the
    # object moved to the Deleted Objects container, its RDN delete-mangled (3.1.1.5.5, "Delete Operation": the name,
    # 0x0A, "DEL:", the objectGUID with dashes; ADSI shows 0x0A as \0A in a DN, as in Restore-ADObject's help, example
    # 2). 3.1.1.5.5.1.2, "Deleted-Object Requirements": it keeps every attribute but objectCategory and
    # sAMAccountType, isRecycled is absent, and its link values are kept. They are seen with the Show Deactivated Links
    # control (3.1.1.3.4.1.25), which -IncludeDeletedObjects sends; without it, a link to a deleted-object shows to no
    # one: her groups no longer list her. 3.1.1.5.3.7, "Undelete Operation": a deleted-object comes back as it was,
    # same objectGUID and objectSid, its links with it (3.1.1.9.1, "Recycle Bin Optional Feature": "link values are
    # maintained to and from deleted-objects").
    BeforeEach { Import-RepereFakeAD }
    AfterEach { $env:REPERE_FAKEAD_RECYCLE_BIN = $null; Import-RepereFakeAD }

    It 'the Recycle Bin is on, forest-wide ([MS-ADTS] 3.1.1.9.1, 3.1.1.3.3.28)' {
        # Its feature GUID {766ddcd8-acd0-445e-f3b9-a7f9b6744f2a}; enabled for the forest, its scope is
        # CN=Partitions,<configuration NC> (enableOptionalFeature). It "cannot be disabled once it is enabled" (3.1.1.9.1):
        # the fake AD has no Disable-ADOptionalFeature, and only REPERE_FAKEAD_RECYCLE_BIN=off, read as it loads, has a
        # forest without one.
        $configuration = (Get-ADRootDSE).configurationNamingContext
        $feature = Get-ADOptionalFeature -Identity 'Recycle Bin Feature'
        $feature.FeatureGUID | Should -Be ([guid]'766ddcd8-acd0-445e-f3b9-a7f9b6744f2a')
        @($feature.EnabledScopes) | Should -Contain "CN=Partitions,$configuration"
    }

    It 'she moves to CN=Deleted Objects, her RDN delete-mangled, isDeleted and lastKnownParent set, isRecycled absent' {
        $result = Remove-TestUser 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local'
        $guid = "$($result.Before.ObjectGUID)"
        $result.Deleted.DistinguishedName | Should -BeExactly "CN=Léa Perrin\0ADEL:$guid,CN=Deleted Objects,DC=demo,DC=local"
        $result.Deleted.Name | Should -BeExactly "Léa Perrin`nDEL:$guid"
        $result.Deleted.isDeleted | Should -BeTrue
        $result.Deleted.lastKnownParent | Should -BeExactly 'OU=Utilisateurs,DC=demo,DC=local'
        $result.Deleted.PSObject.Properties['isRecycled'] | Should -BeNullOrEmpty
    }

    It 'she keeps her objectGUID, her objectSid and her attributes' {
        $result = Remove-TestUser 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local'
        $result.Deleted.ObjectGUID | Should -Be $result.Before.ObjectGUID
        Get-TestSid $result.Deleted | Should -BeExactly (Get-TestSid $result.Before)
        foreach ($name in 'SamAccountName', 'DisplayName', 'GivenName', 'Surname', 'mail', 'UserPrincipalName', 'Title', 'Department', 'userAccountControl', 'whenCreated') {
            $result.Before.$name | Should -Not -BeNullOrEmpty -Because "she had a $name to keep"
            $result.Deleted.$name | Should -Be $result.Before.$name -Because "a deleted-object keeps $name"
        }
    }

    It 'her links stay on her, seen with -IncludeDeletedObjects; her group and her manager no longer show her ([MS-ADTS] 3.1.1.3.4.1.25)' {
        $result = Remove-TestUser 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local'
        @($result.Before.MemberOf) | Should -Contain 'CN=GG-Accueil,OU=Groupes,DC=demo,DC=local'
        @($result.Deleted.MemberOf) | Should -Contain 'CN=GG-Accueil,OU=Groupes,DC=demo,DC=local'
        $result.Before.Manager | Should -BeExactly 'CN=Nathalie Lévy,OU=Utilisateurs,DC=demo,DC=local'
        $result.Deleted.Manager | Should -BeExactly $result.Before.Manager
        @((Get-ADGroup -Identity 'CN=GG-Accueil,OU=Groupes,DC=demo,DC=local' -Properties member).member) | Should -Not -Contain $result.Before.DistinguishedName
        @((Get-ADUser -Identity $result.Before.Manager -Properties directReports).directReports) | Should -Not -Contain $result.Before.DistinguishedName
    }

    It 'Restore-ADObject brings her back where she was, with the same objectGUID, objectSid and groups ([MS-ADTS] 3.1.1.5.3.7)' {
        $dn = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        Remove-ADObject -Identity "CN=ExchangeActiveSyncDevices,$dn" -Recursive -Confirm:$false
        $result = Remove-TestUser $dn
        Restore-ADObject -Identity "$($result.Before.ObjectGUID)" -Confirm:$false
        $after = Get-ADUser -Identity $dn -Properties *
        $after.ObjectGUID | Should -Be $result.Before.ObjectGUID
        Get-TestSid $after | Should -BeExactly (Get-TestSid $result.Before)
        @($after.MemberOf | Sort-Object) | Should -Be @($result.Before.MemberOf | Sort-Object)
        @((Get-ADGroup -Identity 'CN=GG-VPN,OU=Groupes,DC=demo,DC=local' -Properties member).member) | Should -Contain $dn
        (Get-ADObject -Identity "$($result.Before.ObjectGUID)" -IncludeDeletedObjects).DistinguishedName | Should -BeExactly $dn
    }
}

Describe 'Supprimer de l''AD, Recycle Bin off: a deleted user is a tombstone ([MS-ADTS] 3.1.1.5.5.6.1, 3.1.1.5.5.1.1)' {
    # 3.1.1.5.5.6.1, "Transformation into a Tombstone": the object keeps nTSecurityDescriptor, …, objectClass,
    # distinguishedName, objectGUID, objectSid, name, sAMAccountName, sIDHistory, userAccountControl, whenCreated, the
    # RDN attribute, and the attributes whose searchFlags has fPRESERVEONDELETE (0x8, 2.2.9, "Search Flags"); every other
    # attribute goes, and so do its link values, both ways. isDeleted set, lastKnownParent set, moved to Deleted Objects,
    # its RDN delete-mangled. 3.1.1.5.5.1.1, "Tombstone Requirements": isRecycled TRUE or absent. Not preserved
    # (learn.microsoft.com, win32/adschema, their Search-Flags): userPrincipalName 0x1, mail 0x1, displayName 0x5,
    # givenName 0x5, sn 0x5, primaryGroupID 0x11, mS-DS-ConsistencyGuid 0; manager and memberOf are links.
    # A tombstone can be reanimated (3.1.1.5.3.7, "Undelete Operation": "a tombstone or deleted-object"; 3.1.1.5.3.7.2,
    # "Undelete Constraints": without the Recycle Bin, the object must be a tombstone), coming back with what it kept and
    # no links.
    BeforeEach {
        $env:REPERE_FAKEAD_RECYCLE_BIN = 'off'
        Import-RepereFakeAD
        $script:julie = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        Remove-ADObject -Identity "CN=ExchangeActiveSyncDevices,$script:julie" -Recursive -Confirm:$false
    }
    AfterEach { $env:REPERE_FAKEAD_RECYCLE_BIN = $null; Import-RepereFakeAD }

    It 'the Recycle Bin is off: no scope enables it' {
        @((Get-ADOptionalFeature -Identity 'Recycle Bin Feature').EnabledScopes) | Should -BeNullOrEmpty
    }

    It 'she moves to CN=Deleted Objects, her RDN delete-mangled, isDeleted and lastKnownParent set, isRecycled TRUE or absent' {
        $result = Remove-TestUser $script:julie
        $guid = "$($result.Before.ObjectGUID)"
        $result.Deleted.DistinguishedName | Should -BeExactly "CN=Julie Bertrand\0ADEL:$guid,CN=Deleted Objects,DC=demo,DC=local"
        $result.Deleted.Name | Should -BeExactly "Julie Bertrand`nDEL:$guid"
        $result.Deleted.isDeleted | Should -BeTrue
        $result.Deleted.lastKnownParent | Should -BeExactly 'OU=Utilisateurs,DC=demo,DC=local'
        if ($result.Deleted.PSObject.Properties['isRecycled']) { $result.Deleted.isRecycled | Should -BeTrue }
    }

    It 'she keeps only what a tombstone keeps, with the values she had' {
        $result = Remove-TestUser $script:julie
        $kept = 'DistinguishedName', 'Name', 'ObjectClass', 'ObjectGUID', 'objectSid', 'SID', 'SamAccountName', 'userAccountControl', 'whenCreated', 'isDeleted', 'isRecycled', 'lastKnownParent'
        @($result.Deleted.PSObject.Properties.Name | Where-Object { $kept -notcontains $_ }) | Should -BeNullOrEmpty -Because 'a tombstone keeps no attribute the spec does not'
        $result.Deleted.ObjectGUID | Should -Be $result.Before.ObjectGUID
        Get-TestSid $result.Deleted | Should -BeExactly (Get-TestSid $result.Before)
        foreach ($name in 'SamAccountName', 'userAccountControl', 'whenCreated') {
            $result.Deleted.$name | Should -Be $result.Before.$name -Because "a tombstone keeps $name"
        }
    }

    It 'she loses what a tombstone does not keep, her links with it' {
        $result = Remove-TestUser $script:julie
        foreach ($name in 'DisplayName', 'GivenName', 'Surname', 'mail', 'UserPrincipalName', 'mS-DS-ConsistencyGuid', 'PrimaryGroup', 'MemberOf', 'Manager') {
            $result.Before.$name | Should -Not -BeNullOrEmpty -Because "she had a $name to lose"
            $result.Deleted.PSObject.Properties[$name] | Should -BeNullOrEmpty -Because "a tombstone loses $name"
        }
        @((Get-ADGroup -Identity 'CN=GG-VPN,OU=Groupes,DC=demo,DC=local' -Properties member).member) | Should -Not -Contain $result.Before.DistinguishedName
    }

    It 'Restore-ADObject reanimates her where she was, with her objectGUID and objectSid, and without what the tombstone lost (3.1.1.5.3.7)' {
        $result = Remove-TestUser $script:julie
        Restore-ADObject -Identity "$($result.Before.ObjectGUID)" -Confirm:$false
        $back = Get-ADUser -Identity $script:julie -Properties *
        $back.ObjectGUID | Should -Be $result.Before.ObjectGUID
        Get-TestSid $back | Should -BeExactly (Get-TestSid $result.Before)
        $back.SamAccountName | Should -Be $result.Before.SamAccountName
        @($back.MemberOf | Where-Object { $_ }) | Should -BeNullOrEmpty -Because 'a tombstone comes back without its links'
        foreach ($name in 'DisplayName', 'mail', 'UserPrincipalName', 'Manager') { $back.$name | Should -BeNullOrEmpty -Because "a tombstone comes back without $name" }
    }
}

Describe 'Supprimer de l''AD: how long a deleted user can come back ([MS-ADTS] 3.1.1.1.5.1)' {
    BeforeEach { Import-RepereFakeAD }
    AfterEach { $env:REPERE_FAKEAD_RECYCLE_BIN = $null; Import-RepereFakeAD }

    It 'the forest''s Directory Service object: 180 days for both, as in a forest made since Windows Server 2003 SP1' {
        # Its place and class ([MS-ADTS] 6.1.1.2.4.1.1, "Directory Service": an nTDSService under CN=Windows NT,
        # CN=Services). tombstoneLifetime 180 in a forest created since Windows Server 2003 SP1 (learn.microsoft.com,
        # "Determine the Tombstone Lifetime for the Forest"); msDS-deletedObjectLifetime not set.
        $configuration = (Get-ADRootDSE).configurationNamingContext
        $service = Get-ADObject -Identity "CN=Directory Service,CN=Windows NT,CN=Services,$configuration" -Properties tombstoneLifetime, 'msDS-deletedObjectLifetime'
        $service.ObjectClass | Should -BeExactly 'nTDSService'
        $lifetime = Get-SpecLifetime $service
        $lifetime.Tombstone | Should -Be 180
        $lifetime.DeletedObject | Should -Be 180
    }

    It 'control: the rule, <Case> (passes: the harness works)' -ForEach @(
        @{ Case = 'neither set'; Tombstone = $null; Deleted = $null; ExpectTombstone = 60; ExpectDeleted = 60 }
        @{ Case = 'both set'; Tombstone = 180; Deleted = 365; ExpectTombstone = 180; ExpectDeleted = 365 }
        @{ Case = 'the tombstone lifetime alone'; Tombstone = 180; Deleted = $null; ExpectTombstone = 180; ExpectDeleted = 180 }
        @{ Case = 'values under 2 days'; Tombstone = 1; Deleted = 0; ExpectTombstone = 2; ExpectDeleted = 2 }
    ) {
        $lifetime = Get-SpecLifetime ([pscustomobject]@{ tombstoneLifetime = $Tombstone; 'msDS-deletedObjectLifetime' = $Deleted })
        $lifetime.Tombstone | Should -Be $ExpectTombstone
        $lifetime.DeletedObject | Should -Be $ExpectDeleted
    }
}

Describe 'Supprimer de l''AD: an account protected from accidental deletion is refused ([MS-ADTS] 3.1.1.5.5.4)' {
    # 3.1.1.5.5.4, "Security Considerations": a delete needs RIGHT_DELETE on the object or RIGHT_DS_DELETE_CHILD on its
    # parent. "Protect object from accidental deletion" adds a Deny ACE for Everyone on Delete and Delete subtree
    # (learn.microsoft.com, Set-ADObject -ProtectedFromAccidentalDeletion; "Access Control and Object Deletion"), and
    # the module reports the refusal as an UnauthorizedAccessException, "Access is denied". Remove-ADObject -Recursive
    # removes protected children, but not a protected object itself. Luc Lefebvre is protected.
    BeforeEach {
        Import-RepereFakeAD
        $script:luc = 'CN=Luc Lefebvre,OU=Utilisateurs,DC=demo,DC=local'
    }
    AfterEach { $env:REPERE_FAKEAD_RECYCLE_BIN = $null; Import-RepereFakeAD }

    It '<Command> is refused, and deletes nothing' -ForEach @(
        @{ Command = 'Remove-ADUser'; Delete = { Remove-ADUser -Identity $script:luc -Confirm:$false } }
        @{ Command = 'Remove-ADObject -Recursive'; Delete = { Remove-ADObject -Identity $script:luc -Recursive -Confirm:$false } }
    ) {
        $refused = $Delete | Should -Throw -PassThru
        $refused.Exception | Should -BeOfType [System.UnauthorizedAccessException]
        $refused.Exception.Message | Should -BeExactly 'Access is denied'
        (Get-ADUser -Identity $script:luc).DistinguishedName | Should -BeExactly $script:luc
    }
}

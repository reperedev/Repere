# Where a real Active Directory answers differently from the fake AD (src\FakeAD\FakeAD.psm1), for the code that
# depends on it: each Describe mocks the real behaviour (documented by Microsoft, cited) and runs Repère's own code on
# it. A user's email is found on a real DC, whose anr leaves mail out, and a legacy LAPS password read through
# Get-LapsADPassword names its account. Then the fake AD's own user delete (Supprimer de l'AD), pinned to what
# Microsoft documents a DC does: [MS-ADTS] (learn.microsoft.com/openspecs/windows_protocols/ms-adts) and the
# ActiveDirectory module's help. Each of those Describes reloads the fake AD before and after each test. Then the
# properties each Get-AD* of the fake returns, the module's own, and tests\Test-RepereAD.ps1 run on the fake.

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
        # (Get-PageFilter), run by the page's own search script (UserPage.ps1's UserSearchScript).
        $filter = Get-PageFilter $script:UserPage $script:UserSearchTypes['Nom, identifiant ou courriel'] $Text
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

Describe 'Users « Nom, identifiant ou courriel »: real ANR does not search mail, so the page asks for mail and userPrincipalName too' {
    It 'the fake finds a user by her email, through (mail=…*) and (userPrincipalName=…*): its anr leaves both out, as a real DC''s' {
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

Describe 'Mot de passe LAPS: a legacy LAPS password read through Get-LapsADPassword (the fake''s returns nothing for it)' {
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
        # What Repère says for the same password read from the attribute (Get-LapsPassword's ms-Mcs-AdmPwd read, Laps.Tests.ps1).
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

Describe 'Fake AD: each Get-AD* returns what the ActiveDirectory module does, its default properties and those asked for' {
    # The module's default property sets, what every read returns, empty when not set (learn.microsoft.com,
    # archive/technet-wiki 12037 "Active Directory: Get-ADUser Default and Extended Properties", 12056 for Get-ADComputer,
    # 12079 for Get-ADGroup; Get-ADObject's and Get-ADOrganizationalUnit's help). Any other property comes only when
    # -Properties names it, under the name it was asked by; * gives every attribute but the constructed ones (RFC 4511
    # 4.5.1.8: * is all user attributes; [MS-ADTS] 3.1.1.4.5, "Constructed Attributes"), which come only by name. Code
    # that reads a property its query didn't ask for gets nothing on a real domain: the fake now gives it nothing too.
    BeforeAll {
        Import-RepereFakeAD
        $script:Julie = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        $script:Accueil = 'CN=GG-Accueil,OU=Groupes,DC=demo,DC=local'
        $script:Defaults = @{
            User               = 'DistinguishedName', 'Enabled', 'GivenName', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'SID', 'Surname', 'UserPrincipalName'
            Computer           = 'DistinguishedName', 'DNSHostName', 'Enabled', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'SID', 'UserPrincipalName'
            Group              = 'DistinguishedName', 'GroupCategory', 'GroupScope', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'SID'
            Object             = 'DistinguishedName', 'Name', 'ObjectClass', 'ObjectGUID'
            OrganizationalUnit = 'City', 'Country', 'DistinguishedName', 'LinkedGroupPolicyObjects', 'ManagedBy', 'Name', 'ObjectClass', 'ObjectGUID', 'PostalCode', 'State', 'StreetAddress'
        }
        $script:Constructed = 'tokenGroups', 'msDS-UserPasswordExpiryTimeComputed', 'msDS-ReplAttributeMetaData', 'msDS-ResultantPSO'
        # What the fake keeps for itself (who may change what, its log of saves…), which no cmdlet returns.
        $script:FakeOwn = 'DenyWrite', 'DenyAttributes', 'DenyTokenGroups', 'DenyDelete', 'UacChanged', 'FakeLapsDecrypted', 'FakeSaved', 'IPAddress'
    }

    It '<Kind> <Read>, without -Properties: its default set, nothing else' -ForEach @(
        @{ Kind = 'User'; Read = 'by DN'; Get = { Get-ADUser -Server demo.local -Identity $script:Julie } }
        @{ Kind = 'User'; Read = 'by LDAP filter'; Get = { Get-ADUser -Server demo.local -LDAPFilter '(&(objectCategory=person)(objectClass=user)(sAMAccountName=jbertrand))' } }
        @{ Kind = 'Computer'; Read = 'by -Filter'; Get = { Get-ADComputer -Server demo.local -Filter "Name -eq 'ORD-01'" } }
        @{ Kind = 'Computer'; Read = 'by LDAP filter'; Get = { Get-ADComputer -Server demo.local -LDAPFilter '(&(name=ORD-01*))' } }
        @{ Kind = 'Group'; Read = 'by DN'; Get = { Get-ADGroup -Server demo.local -Identity $script:Accueil } }
        @{ Kind = 'Group'; Read = 'by LDAP filter'; Get = { Get-ADGroup -Server demo.local -LDAPFilter '(&(objectCategory=group)(name=GG-Accueil))' } }
        @{ Kind = 'Object'; Read = 'by DN'; Get = { Get-ADObject -Server demo.local -Identity $script:Julie } }
        @{ Kind = 'Object'; Read = 'as a group''s members (memberOf)'; Get = { Get-ADObject -Server demo.local -LDAPFilter "(&(memberOf=$script:Accueil))" } }
        @{ Kind = 'OrganizationalUnit'; Read = 'by -Filter'; Get = { Get-ADOrganizationalUnit -Server demo.local -Filter "Name -like 'Post*'" } }
    ) {
        $found = @(& $Get)
        $found.Count | Should -BeGreaterThan 0
        foreach ($object in $found) { @($object.PSObject.Properties.Name | Sort-Object) | Should -Be @($script:Defaults[$Kind] | Sort-Object) }
    }

    It 'leaves out what was not asked for, and gives what was: a user''s Title, mail and MemberOf' {
        $plain = Get-ADUser -Server demo.local -Identity $script:Julie
        foreach ($name in 'Title', 'mail', 'MemberOf', 'Description', 'LockedOut', 'whenCreated') {
            $plain.PSObject.Properties[$name] | Should -BeNullOrEmpty -Because "$name was not asked for"
        }
        $asked = Get-ADUser -Server demo.local -Identity $script:Julie -Properties Title, mail, MemberOf
        $asked.Title | Should -BeExactly "Agente d'accueil"
        $asked.mail | Should -BeExactly 'jbertrand@demo.local'
        @($asked.MemberOf) | Should -Contain $script:Accueil
        $asked.PSObject.Properties['Description'] | Should -BeNullOrEmpty -Because 'Description was not asked for'
    }

    It 'gives a group''s Description, and a computer''s OperatingSystem, only when asked for' {
        (Get-ADGroup -Server demo.local -Identity $script:Accueil).PSObject.Properties['Description'] | Should -BeNullOrEmpty
        (Get-ADGroup -Server demo.local -Identity $script:Accueil -Properties Description).Description | Should -Not -BeNullOrEmpty
        (Get-ADComputer -Server demo.local -Filter "Name -eq 'ORD-01'").PSObject.Properties['OperatingSystem'] | Should -BeNullOrEmpty
        (Get-ADComputer -Server demo.local -Filter "Name -eq 'ORD-01'" -Properties OperatingSystem).OperatingSystem | Should -Not -BeNullOrEmpty
    }

    It '* gives every property a user has, but the constructed ones' {
        $all = Get-ADUser -Server demo.local -Identity $script:Julie -Properties *
        foreach ($name in @($script:Defaults.User) + 'Title', 'Department', 'mail', 'MemberOf', 'PrimaryGroup', 'PrimaryGroupID', 'whenCreated', 'userAccountControl', 'directReports') {
            $all.PSObject.Properties[$name] | Should -Not -BeNullOrEmpty -Because "* gives $name"
        }
        foreach ($name in $script:Constructed) { $all.PSObject.Properties[$name] | Should -BeNullOrEmpty -Because "$name is constructed: only by name" }
    }

    It 'a constructed attribute comes when asked for by name: <Name>' -ForEach @(
        @{ Name = 'tokenGroups' }
        @{ Name = 'msDS-UserPasswordExpiryTimeComputed' }
        @{ Name = 'msDS-ReplAttributeMetaData' }
        @{ Name = 'msDS-ResultantPSO' }
    ) {
        (Get-ADUser -Server demo.local -Identity $script:Julie -Properties $Name).PSObject.Properties[$Name] | Should -Not -BeNullOrEmpty
    }

    It '* never gives what the fake keeps for itself, on any user, computer or group' {
        $objects = @(Get-ADUser -Server demo.local -LDAPFilter '(&(objectCategory=person)(objectClass=user))' -Properties *) +
                   @(Get-ADComputer -Server demo.local -Filter "Name -like '*'" -Properties *) +
                   @(Get-ADGroup -Server demo.local -LDAPFilter '(objectCategory=group)' -Properties *)
        $objects.Count | Should -BeGreaterThan 30
        @($objects | ForEach-Object { $_.PSObject.Properties.Name } | Where-Object { $script:FakeOwn -contains $_ } | Sort-Object -Unique) | Should -BeNullOrEmpty
        # Members is the module's own name for a group's member, and Get-ADGroup gives both; Get-ADUser has none.
        $group = Get-ADGroup -Server demo.local -Identity $script:Accueil -Properties *
        @($group.member) | Should -Contain $script:Julie
        @($group.Members) | Should -Contain $script:Julie
        (Get-ADUser -Server demo.local -Identity $script:Julie -Properties *).PSObject.Properties['Members'] | Should -BeNullOrEmpty
    }

    It 'gives a property asked for by its LDAP name under that name: sn, objectSid, physicalDeliveryOfficeName, member' {
        $user = Get-ADUser -Server demo.local -Identity $script:Julie -Properties sn, objectSid, physicalDeliveryOfficeName
        $names = @($user.PSObject.Properties.Name)
        foreach ($name in 'sn', 'objectSid', 'physicalDeliveryOfficeName') { $names -ccontains $name | Should -BeTrue -Because "asked for as $name" }
        $user.sn | Should -BeExactly $user.Surname
        "$($user.objectSid)" | Should -BeExactly "$($user.SID)"
        @((Get-ADGroup -Server demo.local -Identity $script:Accueil -Properties member).member) | Should -Contain $script:Julie
    }

    It 'leaves the stored objects whole: what a read left out is still there for the next one asking' {
        $null = Get-ADUser -Server demo.local -Identity $script:Julie
        (Get-ADUser -Server demo.local -Identity $script:Julie -Properties Title).Title | Should -BeExactly "Agente d'accueil"
    }
}

Describe 'tests\Test-RepereAD.ps1: what it sends a real domain is Repère''s own code' {
    # It checks, on a real domain, what the UI tests can't: so it must send what Repère sends. It reads Repère's functions
    # and lists from src rather than copying them, and is run here on the fake AD, so a function renamed or a list moved
    # in src fails here rather than on the day it's run against a domain.
    It 'defines none of Repère''s functions itself: it imports them from src' {
        $functions = { param($Path) @((Get-RepereScriptAst $Path).FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object Name) }
        $repere = @(Get-ChildItem -LiteralPath $script:RepereSource -Filter *.ps1 | ForEach-Object { & $functions $_.FullName })
        $own = & $functions (Join-Path $script:RepereRoot 'tests\Test-RepereAD.ps1')
        $own.Count | Should -BeGreaterThan 3
        @($own | Where-Object { $repere -contains $_ }) | Should -BeNullOrEmpty -Because 'a copy of a function of src tests the copy, not Repère'
    }

    It 'passes every check on the fake AD, the changes and Supprimer de l''AD included' {
        $report = Join-Path $TestDrive 'verification.txt'
        $user = $env:REPERE_FAKEAD_USER
        $env:REPERE_FAKEAD_USER = 'admin@demo.local'
        try {
            $null = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $script:RepereRoot 'tests\Test-RepereAD.ps1') -FakeAD -User jbertrand -Group GG-Accueil -Computer ORD-01 `
                -Write -TestUser lperrin -TestGroup GG-VPN -TestOU 'OU=Utilisateurs,DC=demo,DC=local' -Report $report 2>&1
            $code = $LASTEXITCODE
        }
        finally { $env:REPERE_FAKEAD_USER = $user }
        $lines = @(Get-Content -LiteralPath $report -Encoding utf8)
        $code | Should -Be 0 -Because (@($lines | Where-Object { $_ -like 'ÉCHEC*' }) -join "`n")
        @($lines | Where-Object { $_ -like 'OK*' }).Count | Should -BeGreaterThan 35
    }
}

Describe 'Fake AD: every domain has its built-in Administrateur (RID 500) and krbtgt (RID 502), as a real one' {
    # The well-known RIDs (learn.microsoft.com, windows-server/identity/ad-ds/manage/understand-security-identifiers):
    # S-<domain>-500, the domain's Administrator, a member of Domain Admins; S-<domain>-502, KRBTGT, the key distribution
    # center's account, disabled and never signed in with. Both live in CN=Users, and AdminSDHolder protects them
    # (adminCount 1; "AdminSDHolder, Protected Groups and SDPROP", which lists Administrator and Krbtgt).
    BeforeAll { Import-RepereFakeAD }

    It '<Login> of <Domain>: RID <Rid>, in CN=Users, adminCount 1, enabled: <Enabled>' -ForEach @(
        @{ Domain = 'demo.local'; Base = 'DC=demo,DC=local'; Sid = 'S-1-5-21-1111-2222-3333'; Login = 'Administrateur'; Rid = 500; Enabled = $true }
        @{ Domain = 'demo.local'; Base = 'DC=demo,DC=local'; Sid = 'S-1-5-21-1111-2222-3333'; Login = 'krbtgt'; Rid = 502; Enabled = $false }
        @{ Domain = 'nord.demo.local'; Base = 'DC=nord,DC=demo,DC=local'; Sid = 'S-1-5-21-4444-5555-6666'; Login = 'Administrateur'; Rid = 500; Enabled = $true }
        @{ Domain = 'nord.demo.local'; Base = 'DC=nord,DC=demo,DC=local'; Sid = 'S-1-5-21-4444-5555-6666'; Login = 'krbtgt'; Rid = 502; Enabled = $false }
    ) {
        $account = Get-ADUser -Server $Domain -LDAPFilter "(&(objectCategory=person)(objectClass=user)(sAMAccountName=$Login))" -Properties adminCount, MemberOf, LastLogonDate
        $account.DistinguishedName | Should -BeExactly "CN=$Login,CN=Users,$Base"
        "$($account.SID)" | Should -BeExactly "$Sid-$Rid"
        $account.adminCount | Should -Be 1
        $account.Enabled | Should -Be $Enabled
        if ($Rid -eq 500) { @($account.MemberOf) | Should -Be @("CN=Admins du domaine,CN=Users,$Base") }
        else {
            @($account.MemberOf | Where-Object { $_ }) | Should -BeNullOrEmpty
            $account.LastLogonDate | Should -BeNullOrEmpty
        }
    }
}

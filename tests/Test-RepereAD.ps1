# Runs, against a real domain, the Active Directory commands Repère's Utilisateurs and Groupes use, and a computer's
# groups, LAPS and BitLocker reads, with the same parameters, and says for each whether it works and how long it took:
# what the UI tests can't check, as they run on the fake AD. Read only, unless -Write is given with a test account and
# a test group (unlock, disable and enable, expiration, membership, and with -ResetPassword a new password). With
# -TestOU too, Supprimer de l'AD end to end: a throwaway account created in that OU and put in the test group, deleted
# by Repère's own code, found among the deleted objects, and when the forest's Recycle Bin is on, restored and checked,
# then deleted again.
#
# Nothing secret is shown or saved: no password (the one -ResetPassword sets is random and never printed), no LAPS
# password, no BitLocker key: only whether one exists and can be read. Names and paths of AD objects are shown: remove what you don't want to share before
# pasting the report. The record Repère saves of the throwaway account before deleting it goes to a temporary folder,
# removed at the end.
#
#   .\tests\Test-RepereAD.ps1 -User jbertrand -Group GG-Accueil
#   .\tests\Test-RepereAD.ps1 -User jbertrand -Group GG-Accueil -Write -TestUser test.repere -TestGroup GG-Test-Repere
#   .\tests\Test-RepereAD.ps1 -User jbertrand -Group GG-Accueil -Write -TestUser test.repere -TestGroup GG-Test-Repere -TestOU 'OU=Tests,DC=corp,DC=local'
#   .\tests\Test-RepereAD.ps1 -FakeAD          (the same checks on the fake AD, to try the script itself)
[CmdletBinding()]
param(
    # A user to read (login), and a group whose name contains this text.
    [string]$User = $env:USERNAME,
    [string]$Group = 'Utilisateurs du domaine',
    # A computer to read its groups, LAPS and BitLocker (its name); the computer running the script by default.
    [string]$Computer = $env:COMPUTERNAME,
    # The domain searched; the user's by default.
    [string]$Domain,
    # Changes, on these only: a test account (login) and a test group (name), made for the purpose.
    [switch]$Write,
    [string]$TestUser,
    [string]$TestGroup,
    # With -Write: also resets the test account's password (random, never shown; to be changed at the next logon).
    [switch]$ResetPassword,
    # With -Write: an OU (its DN, in the domain searched) where a throwaway account may be created, disabled and named
    # repere-test-<random>, to delete it as Repère does; it's removed at the end, whatever happens. Without it, that
    # check is skipped.
    [string]$TestOU,
    # The fake AD instead of a real domain.
    [switch]$FakeAD,
    # Where the report is also saved, as text.
    [string]$Report = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) ('Repere_verification_{0:yyyy-MM-dd_HHmm}.txt' -f (Get-Date)))
)

$ErrorActionPreference = 'Stop'
if ($Write -and (-not $TestUser -or -not $TestGroup)) { throw '-Write needs -TestUser and -TestGroup: an account and a group made for testing.' }
if ($TestOU -and -not $Write) { throw '-TestOU needs -Write: the throwaway account it creates there is a change.' }
if ($FakeAD) { Import-Module (Join-Path $PSScriptRoot '..\src\FakeAD\FakeAD.psm1') -Force } else { Import-Module ActiveDirectory }

$lines = [System.Collections.Generic.List[string]]::new()
$results = [System.Collections.Generic.List[object]]::new()

function Write-Line([string]$Text, [string]$Color = 'Gray') {
    Write-Host $Text -ForegroundColor $Color
    $lines.Add($Text)
}

function Invoke-Step([string]$Name, [scriptblock]$Step) {
    # One check: its result's summary (what the step returns), or its error; and its time.
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $detail = & $Step
        $watch.Stop()
        $results.Add([pscustomobject]@{ Name = $Name; Ok = $true })
        Write-Line ("OK     {0,6} ms  {1}{2}" -f $watch.ElapsedMilliseconds, $Name, $(if ($detail) { " : $detail" })) 'Green'
    }
    catch {
        $watch.Stop()
        $results.Add([pscustomobject]@{ Name = $Name; Ok = $false })
        Write-Line ("ÉCHEC  {0,6} ms  {1} : {2}" -f $watch.ElapsedMilliseconds, $Name, $_.Exception.Message) 'Red'
    }
}

function Get-LdapText([string]$Text) {
    # As UserPage.ps1 escapes a value in an LDAP filter.
    $Text.Replace('\', '\5c').Replace('*', '\2a').Replace('(', '\28').Replace(')', '\29').Replace([string][char]0, '\00')
}

function Get-DomainOfDN([string]$DistinguishedName) {
    (@($DistinguishedName -split '(?<!\\),' | Where-Object { $_ -like 'DC=*' } | ForEach-Object { $_.Substring(3) })) -join '.'
}

function Import-RepereCode([string[]]$FunctionName, [string[]]$VariableName) {
    # Repère's own functions and script variables, taken from its files in src without running them (the main script
    # would open its window, the others need what it loads before them), and defined in this script's scope: the
    # variables in the order given. Get-DomainOfDN replaces this script's copy above, the same. One not found is an error.
    $statements = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot '..\src') -Filter *.ps1) {
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$errors)
        if ($errors) { throw "$($file.Name) ne se lit pas : $($errors[0].Message)" }
        $ast.EndBlock.Statements
    }
    foreach ($name in $FunctionName) {
        $definition = $statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -eq $name } | Select-Object -First 1
        if (-not $definition) { throw "fonction $name introuvable dans src" }
        & ([scriptblock]::Create(($definition.Extent.Text -replace '^function\s+', 'function script:')))
    }
    foreach ($name in $VariableName) {
        $assignment = $statements | Where-Object {
            $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
            $_.Left.VariablePath.UserPath -eq "script:$name"
        } | Select-Object -First 1
        if (-not $assignment) { throw "`$script:$name introuvable dans src" }
        & ([scriptblock]::Create($assignment.Extent.Text))
    }
}

# What Repère reads, as in UserPage.ps1 (the search) and UserDetails.ps1 (Propriétés).
$searchProperties = 'DisplayName', 'GivenName', 'Surname', 'mail', 'Title', 'Department', 'Description', 'Enabled', 'LockedOut', 'LastLogonDate',
                    'PasswordExpired', 'PasswordNeverExpires', 'PasswordLastSet', 'msDS-UserPasswordExpiryTimeComputed', 'UserPrincipalName'
$detailProperties = 'DisplayName', 'GivenName', 'Surname', 'UserPrincipalName', 'mail', 'EmployeeID', 'Title', 'Department', 'Company', 'Office', 'Manager',
                    'OfficePhone', 'MobilePhone', 'Description', 'Enabled', 'LockedOut', 'AccountLockoutTime', 'badPwdCount', 'LastBadPasswordAttempt',
                    'LastLogonDate', 'PasswordLastSet', 'PasswordExpired', 'PasswordNeverExpires', 'msDS-UserPasswordExpiryTimeComputed',
                    'AccountExpirationDate', 'whenCreated', 'whenChanged', 'HomeDirectory', 'HomeDrive', 'ProfilePath', 'ScriptPath', 'MemberOf',
                    'PrimaryGroup', 'msDS-ResultantPSO', 'tokenGroups'

Write-Line "Vérification de Repère sur l'AD — $(Get-Date -Format 'yyyy-MM-dd HH:mm'), PowerShell $($PSVersionTable.PSVersion)$(if ($FakeAD) { ', AD fictif' })" 'Cyan'
Write-Line "Lecture seule : $(-not $Write)" 'Cyan'
Write-Line ''

# The forest, the domain and its PDC.
$state = @{ Domains = @(); Pdc = $null; User = $null; Group = $null; Catalog = $null; Computer = $null; PrimaryRids = @() }
Invoke-Step 'Get-ADForest : les domaines de la forêt' {
    $forest = Get-ADForest
    $state.Domains = @($forest.Domains | ForEach-Object { [string]$_ })
    if (-not $Domain) { $script:Domain = if ($FakeAD) { 'demo.local' } else { [string](Get-ADDomain).DNSRoot } }
    "$($state.Domains.Count) domaine(s) : $($state.Domains -join ', ')"
}
if (-not $Domain) { $Domain = 'demo.local' }
$others = @($state.Domains | Where-Object { $_ -ne $Domain })
Invoke-Step "Get-ADDomain -Server $Domain : le PDC (Verrouillage y est lu)" {
    $state.Pdc = [string](Get-ADDomain -Server $Domain).PDCEmulator
    $state.Pdc
}
Invoke-Step 'Get-ADDefaultDomainPasswordPolicy : la stratégie de verrouillage' {
    $policy = Get-ADDefaultDomainPasswordPolicy -Server $Domain
    "seuil $($policy.LockoutThreshold), durée $($policy.LockoutDuration), fenêtre $($policy.LockoutObservationWindow)"
}

Write-Line ''
Write-Line 'Utilisateurs' 'Cyan'
Invoke-Step "Recherche (anr=$User), avec les propriétés de la grille" {
    $found = @(Get-ADUser -Server $Domain -LDAPFilter "(&(objectCategory=person)(objectClass=user)(anr=$(Get-LdapText $User)))" -Properties $searchProperties)
    $state.User = $found | Where-Object SamAccountName -eq $User | Select-Object -First 1
    if (-not $state.User) { $state.User = $found | Select-Object -First 1 }
    $missing = @($searchProperties | Where-Object { $state.User -and -not $state.User.PSObject.Properties[$_] })
    "$($found.Count) trouvé(s)$(if ($missing) { " ; propriétés absentes : $($missing -join ', ')" })"
}
Invoke-Step "Recherche par identifiant (sAMAccountName=$User), comme Utilisateurs connectés…" {
    $found = @(Get-ADUser -Server $Domain -LDAPFilter "(&(objectCategory=person)(objectClass=user)(sAMAccountName=$(Get-LdapText $User)))" -Properties $searchProperties)
    "$($found.Count) trouvé(s)"
}
Invoke-Step 'Recherche Verrouillés (lockoutTime>=1)' { "$(@(Get-ADUser -Server $Domain -LDAPFilter '(&(objectCategory=person)(objectClass=user)(lockoutTime>=1))' -Properties LockedOut | Where-Object LockedOut).Count) compte(s) verrouillé(s)" }
Invoke-Step 'Recherche Désactivés (userAccountControl, bit 2)' { "$(@(Get-ADUser -Server $Domain -LDAPFilter '(&(objectCategory=person)(objectClass=user)(userAccountControl:1.2.840.113556.1.4.803:=2))').Count) compte(s)" }
if ($state.User) {
    $userDn = [string]$state.User.DistinguishedName
    Invoke-Step "Propriétés de $($state.User.SamAccountName), lues sur le PDC (tokenGroups compris)" {
        $detail = Get-ADUser -Server $(if ($state.Pdc) { $state.Pdc } else { $Domain }) -Identity $userDn -Properties $detailProperties
        $state.UserDetail = $detail
        "MemberOf : $(@($detail.MemberOf).Count), tokenGroups : $(@($detail.tokenGroups).Count), mauvais mots de passe : $($detail.badPwdCount), expiration du mot de passe : $(if ($detail.'msDS-UserPasswordExpiryTimeComputed') { 'lue' } else { 'absente' })"
    }
    Invoke-Step 'Sa stratégie affinée (msDS-ResultantPSO, Get-ADFineGrainedPasswordPolicy), pour Verrouillage' {
        $psoDn = if ($state.UserDetail.PSObject.Properties['msDS-ResultantPSO']) { [string]$state.UserDetail.'msDS-ResultantPSO' }
        if (-not $psoDn) { return 'aucune, ou msDS-ResultantPSO non lisible avec ce compte : la stratégie du domaine est montrée' }
        $pso = Get-ADFineGrainedPasswordPolicy -Server $(if ($state.Pdc) { $state.Pdc } else { $Domain }) -Identity $psoDn
        "$($pso.Name) : seuil $($pso.LockoutThreshold), durée $($pso.LockoutDuration), fenêtre $($pso.LockoutObservationWindow)"
    }
    Invoke-Step 'Ses groupes directs, lus un par un (Get-ADGroup -Identity)' {
        $read = foreach ($dn in @($state.UserDetail.MemberOf)) { $null = Get-ADGroup -Server (Get-DomainOfDN $dn) -Identity $dn -Properties Description; 1 }
        "$(@($read).Count) groupe(s)"
    }
    Invoke-Step 'Ses groupes hérités (tokenGroups), résolus dans son domaine' {
        $unresolved = 0
        foreach ($sid in @($state.UserDetail.tokenGroups)) { try { $null = Get-ADGroup -Server $Domain -Identity ([string]$sid) } catch { $unresolved++ } }
        "$(@($state.UserDetail.tokenGroups).Count) SID, $unresolved non résolu(s) dans $Domain"
    }
    foreach ($other in $others) {
        Invoke-Step "Groupes de $other qui le listent (member=…)" { "$(@(Get-ADGroup -Server $other -LDAPFilter "(member=$(Get-LdapText $userDn))" -Properties Description).Count) groupe(s)" }
    }
}

Write-Line ''
Write-Line 'Groupes' 'Cyan'
Invoke-Step "Recherche (name=*$Group*), avec les propriétés de la grille" {
    $found = @(Get-ADGroup -Server $Domain -LDAPFilter "(&(objectCategory=group)(name=*$(Get-LdapText $Group)*))" -Properties Description, mail, ManagedBy)
    $state.Group = $found | Where-Object Name -eq $Group | Select-Object -First 1
    if (-not $state.Group) { $state.Group = $found | Select-Object -First 1 }
    "$($found.Count) trouvé(s)"
}
# Sans membres: the primary groups in use are read first (the accounts whose primary group is unusual: every account is
# read on the DC; then one account at most for each usual one), and the groups that are one of them aren't shown. An
# account sent without primaryGroupID is one whose primary group can't be read: Repère then fails the search.
Invoke-Step 'Sans membres : comptes dont le groupe principal est inhabituel (le DC lit tous les comptes)' {
    $accounts = @(Get-ADObject -Server $Domain -LDAPFilter '(&(objectClass=user)(!(primaryGroupID=513))(!(primaryGroupID=515))(!(primaryGroupID=516))(!(primaryGroupID=521)))' -Properties primaryGroupID)
    $unreadable = @($accounts | Where-Object { "$($_.primaryGroupID)" -eq '' })
    $state.PrimaryRids = @($accounts | Where-Object { "$($_.primaryGroupID)" -ne '' } | ForEach-Object { "$($_.primaryGroupID)" } | Sort-Object -Unique)
    "$($accounts.Count) compte(s), groupes principaux : $(if ($state.PrimaryRids) { $state.PrimaryRids -join ', ' } else { 'aucun' }), illisibles : $($unreadable.Count)"
}
Invoke-Step 'Sans membres : un compte au plus par groupe principal habituel (513, 515, 516, 521)' {
    $used = @(foreach ($rid in '513', '515', '516', '521') { if (@(Get-ADObject -Server $Domain -LDAPFilter "(&(objectClass=user)(primaryGroupID=$rid))" -ResultSetSize 1).Count) { $rid } })
    $state.PrimaryRids = @($state.PrimaryRids) + $used
    "utilisés : $($used -join ', ')"
}
Invoke-Step 'Recherche Sans membres (!(member=*)), sans les groupes principaux' {
    $found = @(Get-ADGroup -Server $Domain -LDAPFilter '(&(objectCategory=group)(!(member=*)))')
    $primary = @($found | Where-Object { "$($_.SID)" -match '^S-1-5-21-.+-(\d+)$' -and @($state.PrimaryRids) -contains $Matches[1] })
    "$($found.Count - $primary.Count) groupe(s), sans $($primary.Count) groupe(s) principal(aux) : $(($primary | ForEach-Object Name) -join ', ')"
}
if ($state.Group) {
    $groupDn = [string]$state.Group.DistinguishedName
    Invoke-Step "Propriétés de $($state.Group.Name) (sans tokenGroups ni la liste des membres)" {
        $state.GroupDetail = Get-ADGroup -Server $Domain -Identity $groupDn -Properties Description, mail, ManagedBy, whenCreated, whenChanged, MemberOf
        "$($state.GroupDetail.GroupScope), $($state.GroupDetail.GroupCategory), MemberOf : $(@($state.GroupDetail.MemberOf).Count)"
    }
    Invoke-Step 'Ses membres : (memberOf=…), 201 au plus' {
        $members = @(Get-ADObject -Server $Domain -LDAPFilter "(&(memberOf=$(Get-LdapText $groupDn)))" -Properties sAMAccountName -ResultSetSize 201)
        "$($members.Count)$(if ($members.Count -gt 200) { ' (plus de 200 : la liste dit de chercher)' }) ; types : $((@($members | Group-Object ObjectClass | ForEach-Object { "$($_.Name) $($_.Count)" })) -join ', ')"
    }
    Invoke-Step 'Ses membres dont le nom commence par « a » (anr), 201 au plus' {
        "$(@(Get-ADObject -Server $Domain -LDAPFilter "(&(memberOf=$(Get-LdapText $groupDn))(anr=a))" -Properties sAMAccountName -ResultSetSize 201).Count)"
    }
    Invoke-Step 'Ceux dont c''est le groupe principal (primaryGroupID), 201 au plus' {
        $rid = ([string]$state.Group.SID -split '-')[-1]
        "RID $rid : $(@(Get-ADObject -Server $Domain -LDAPFilter "(&(primaryGroupID=$rid))" -Properties sAMAccountName -ResultSetSize 201).Count)"
    }
    Invoke-Step 'tokenGroups sur un groupe (Repère ne le lit plus pour un groupe : pour information)' {
        "$(@((Get-ADGroup -Server $Domain -Identity $groupDn -Properties tokenGroups).tokenGroups).Count) SID"
    }
    foreach ($other in $others) {
        Invoke-Step "Groupes de $other qui listent ce groupe (member=…)" { "$(@(Get-ADGroup -Server $other -LDAPFilter "(member=$(Get-LdapText $groupDn))").Count) groupe(s)" }
    }
}

# Across domains: a global catalog, a universal group's members through it, a domain local group's member list.
if ($others.Count) {
    Write-Line ''
    Write-Line 'Plusieurs domaines' 'Cyan'
    Invoke-Step 'Get-ADDomainController -Discover -Service GlobalCatalog' {
        $state.Catalog = "$(@((Get-ADDomainController -Discover -Service GlobalCatalog).HostName)[0]):3268"
        $state.Catalog
    }
    # One group of each scope, from whichever domain has one.
    $pick = {
        param([int]$Bit)
        @(foreach ($searched in @($Domain) + $others) {
            try { Get-ADGroup -Server $searched -LDAPFilter "(&(objectCategory=group)(groupType:1.2.840.113556.1.4.803:=$Bit))" -ResultSetSize 1 } catch { Write-Verbose "$searched : $_" }
        }) | Select-Object -First 1
    }
    $universal = & $pick 8
    if (-not $universal) { Write-Line "INFO              aucun groupe universel : la recherche sur le catalogue global n'est pas essayée" 'Yellow' }
    if ($state.Catalog -and $universal) {
        Invoke-Step "Membres de $($universal.Name) (universel) sur le catalogue global, toute la forêt (-SearchBase '')" {
            $members = @(Get-ADObject -Server $state.Catalog -SearchBase '' -LDAPFilter "(&(memberOf=$(Get-LdapText $universal.DistinguishedName)))" -Properties sAMAccountName -ResultSetSize 201)
            "$($members.Count) ; domaines : $((@($members | ForEach-Object { Get-DomainOfDN $_.DistinguishedName } | Sort-Object -Unique)) -join ', ')"
        }
    }
    $local = & $pick 4
    if ($local) {
        Invoke-Step "Liste de membres de $($local.Name) (domaine local), ceux d'autres domaines lus dans le leur" {
            $localDomain = Get-DomainOfDN $local.DistinguishedName
            $foreign = @((Get-ADGroup -Server $localDomain -Identity $local.DistinguishedName -Properties member).member | Where-Object { (Get-DomainOfDN $_) -ne $localDomain })
            foreach ($dn in @($foreign | Select-Object -First 5)) { $null = Get-ADObject -Server (Get-DomainOfDN $dn) -Identity $dn -Properties sAMAccountName }
            "$($foreign.Count) membre(s) d'autres domaines"
        }
    }
}

Write-Line ''
Write-Line 'Ajouter des membres, Ajouter à un groupe, Groupes d''un ordinateur' 'Cyan'
Invoke-Step 'Utilisateurs (anr), ordinateurs (Name -like), groupes (anr) qui commencent par « a »' {
    $users = @(Get-ADUser -Server $Domain -LDAPFilter '(&(objectCategory=person)(objectClass=user)(anr=a))').Count
    $computers = @(Get-ADComputer -Server $Domain -Filter "Name -like 'a*'").Count
    $groups = @(Get-ADGroup -Server $Domain -LDAPFilter '(&(objectCategory=group)(anr=a))').Count
    "$users utilisateur(s), $computers ordinateur(s), $groups groupe(s)"
}
Invoke-Step 'Groupes dont le nom contient « a » (Get-ADGroup -Filter, Ajouter à un groupe)' { "$(@(Get-ADGroup -Server $Domain -Filter "Name -like '*a*'" -Properties Description).Count)" }
Invoke-Step "Groupes de l'ordinateur $Computer (MemberOf, PrimaryGroup, tokenGroups)" {
    $found = Get-ADComputer -Server $Domain -Filter "Name -eq '$($Computer -replace "'", "''")'" | Select-Object -First 1
    if (-not $found) { throw "$Computer introuvable dans $Domain" }
    $state.Computer = $found
    $detail = Get-ADComputer -Server $Domain -Identity $found.DistinguishedName -Properties MemberOf, PrimaryGroup, tokenGroups
    "MemberOf : $(@($detail.MemberOf).Count), tokenGroups : $(@($detail.tokenGroups).Count)"
}

# LAPS and BitLocker, as ComputerActions.ps1 reads them: what exists and whether it can be read, never the value.
Write-Line ''
Write-Line "LAPS et BitLocker de l'ordinateur $Computer (ce qui existe et s'il est lisible, jamais la valeur)" 'Cyan'
if ($state.Computer) {
    $computerDn = [string]$state.Computer.DistinguishedName
    if (Get-Command Get-LapsADPassword -ErrorAction SilentlyContinue) {
        Invoke-Step 'Get-LapsADPassword (Windows LAPS ; le mot de passe reste chiffré en mémoire)' {
            # Without -AsPlainText: the password, if any, stays a SecureString, and only whether there is one is said.
            $laps = Get-LapsADPassword -Identity $computerDn -Domain $Domain | Select-Object -First 1
            if (-not $laps) { 'aucun' } else { "source $($laps.Source), compte $(if ($laps.Account) { 'lu' } else { 'absent' }), mot de passe $(if ($laps.Password) { 'lisible' } else { 'non lisible' }), expiration $(if ($laps.ExpirationTimestamp) { 'lue' } else { 'absente' })" }
        }
    }
    else { Write-Line 'INFO              Get-LapsADPassword absent : Repère ne lit alors que le LAPS hérité' 'Yellow' }
    Invoke-Step 'Get-ADComputer -Properties * : les attributs LAPS (hérité et Windows)' {
        $all = Get-ADComputer -Server $Domain -Identity $computerDn -Properties *
        $said = foreach ($name in 'ms-Mcs-AdmPwd', 'ms-Mcs-AdmPwdExpirationTime', 'msLAPS-PasswordExpirationTime', 'msLAPS-Password', 'msLAPS-EncryptedPassword') {
            "$name $(if ($all.PSObject.Properties[$name] -and $all.$name) { 'présent' } else { 'absent' })"
        }
        $said -join ', '
    }
    Invoke-Step "Clés BitLocker sous l'ordinateur (msFVE-RecoveryInformation, un niveau)" {
        $keys = @(Get-ADObject -Server $Domain -Filter "objectClass -eq 'msFVE-RecoveryInformation'" -SearchBase $computerDn -SearchScope OneLevel -Properties 'msFVE-RecoveryPassword', 'msFVE-VolumeGuid')
        "$($keys.Count) clé(s), $(@($keys | Where-Object { $_.'msFVE-RecoveryPassword' }).Count) mot(s) de passe de récupération lisible(s)"
    }
}

if ($Write) {
    Write-Line ''
    Write-Line "Changements, sur $TestUser et $TestGroup seulement" 'Yellow'
    Invoke-Step "Le compte de test et le groupe de test, dans $Domain" {
        $state.Test = Get-ADUser -Server $Domain -LDAPFilter "(&(objectCategory=person)(objectClass=user)(sAMAccountName=$(Get-LdapText $TestUser)))" -Properties AccountExpirationDate
        $state.TestGroup = Get-ADGroup -Server $Domain -LDAPFilter "(&(objectCategory=group)(name=$(Get-LdapText $TestGroup)))"
        if (-not $state.Test -or -not $state.TestGroup) { throw "$TestUser ou $TestGroup introuvable" }
        "$($state.Test.DistinguishedName) ; $($state.TestGroup.DistinguishedName)"
    }
    $testAccount = $state.Test
    $testList = $state.TestGroup
    $pdc = if ($state.Pdc) { $state.Pdc } else { $Domain }
}
if ($Write -and $testAccount -and $testList) {
    Invoke-Step 'Unlock-ADAccount (sans effet s''il n''est pas verrouillé)' { Unlock-ADAccount -Server $Domain -Identity $testAccount.DistinguishedName; 'fait' }
    Invoke-Step 'Set-ADAccountExpiration (dans un an), puis remise comme avant' {
        $before = $testAccount.AccountExpirationDate
        Set-ADAccountExpiration -Server $Domain -Identity $testAccount.DistinguishedName -DateTime (Get-Date).Date.AddYears(1).AddDays(1)
        $after = (Get-ADUser -Server $pdc -Identity $testAccount.DistinguishedName -Properties AccountExpirationDate).AccountExpirationDate
        if ($before) { Set-ADAccountExpiration -Server $Domain -Identity $testAccount.DistinguishedName -DateTime $before } else { Clear-ADAccountExpiration -Server $Domain -Identity $testAccount.DistinguishedName }
        "posée au $($after.ToString('yyyy-MM-dd HH:mm')), puis $(if ($before) { 'remise' } else { 'effacée' })"
    }
    Invoke-Step 'Disable-ADAccount et Enable-ADAccount, dans l''ordre qui le remet comme avant' {
        $enabled = (Get-ADUser -Server $pdc -Identity $testAccount.DistinguishedName).Enabled
        if ($enabled) {
            Disable-ADAccount -Server $Domain -Identity $testAccount.DistinguishedName
            $between = (Get-ADUser -Server $pdc -Identity $testAccount.DistinguishedName).Enabled
            Enable-ADAccount -Server $Domain -Identity $testAccount.DistinguishedName
        }
        else {
            Enable-ADAccount -Server $Domain -Identity $testAccount.DistinguishedName
            $between = (Get-ADUser -Server $pdc -Identity $testAccount.DistinguishedName).Enabled
            Disable-ADAccount -Server $Domain -Identity $testAccount.DistinguishedName
        }
        if ($between -eq $enabled) { throw "l'état lu sur le PDC n'a pas changé ($between)" }
        "$(if ($enabled) { 'désactivé, puis réactivé' } else { 'activé, puis désactivé de nouveau' })"
    }
    Invoke-Step "Add-ADGroupMember, puis Remove-ADGroupMember ($TestUser dans $TestGroup)" {
        Add-ADGroupMember -Server $Domain -Identity $testList.DistinguishedName -Members $testAccount.DistinguishedName
        $listed = @(Get-ADObject -Server $Domain -LDAPFilter "(&(memberOf=$(Get-LdapText $testList.DistinguishedName))(sAMAccountName=$(Get-LdapText $TestUser)))").Count
        Remove-ADGroupMember -Server $Domain -Identity $testList.DistinguishedName -Members $testAccount.DistinguishedName -Confirm:$false
        "ajouté ($listed trouvé par memberOf), puis retiré"
    }
    if ($ResetPassword) {
        Invoke-Step 'Set-ADAccountPassword -Reset (aléatoire, non affiché), puis Set-ADUser -ChangePasswordAtLogon' {
            $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
            # Drawn straight into the SecureString: 16 letters and digits, then a symbol, a digit and one more symbol.
            $secure = [securestring]::new()
            foreach ($i in 1..16) { $secure.AppendChar($chars[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($chars.Length)]) }
            foreach ($char in '-9!'.ToCharArray()) { $secure.AppendChar($char) }
            Set-ADAccountPassword -Server $Domain -Identity $testAccount.DistinguishedName -Reset -NewPassword $secure
            Set-ADUser -Server $Domain -Identity $testAccount.DistinguishedName -ChangePasswordAtLogon $true
            'fait (à changer à la prochaine connexion)'
        }
    }
}

# Supprimer de l'AD end to end, on an account made for it: deleted by Repère's own code (Remove-UserFromAD,
# UserRemoval.ps1), and every step on the PDC, so no replication delay comes between them. Only that account is
# touched: created here, then found by its objectGUID, and removed in the finally if it's still there.
if ($Write) {
    Write-Line ''
    Write-Line "Suppression d'un compte (Supprimer de l'AD)$(if ($TestOU) { ", sur un compte jetable créé dans $TestOU seulement" })" 'Yellow'
    if (-not $TestOU) { Write-Line "INFO              -TestOU absent : la suppression n'est pas essayée (elle crée un compte jetable dans cette OU)" 'Yellow' }
}
if ($Write -and $TestOU) {
    $throwaway = 'repere-test-' + [guid]::NewGuid().ToString('N').Substring(0, 6)
    $removal = @{ Name = $throwaway; Folder = Join-Path ([System.IO.Path]::GetTempPath()) $throwaway; Ready = $false; Recovery = $null; Account = $null
                  Group = $null; Deleted = $false; Restored = $false }
    try {
        Invoke-Step 'Les fonctions de Repère pour la suppression, lues dans src' {
            # What Start-UserRemovalWrite gives its runspace, Get-UserRecovery, and Tr and ConvertTo-FrenchError.
            Import-RepereCode -FunctionName 'Tr', 'ConvertTo-FrenchError', 'Get-DomainOfDN', 'Test-GroupRefusal', 'Test-SelfAccount', 'Get-ADEntryValue',
                'Get-UserRemovalRefusal', 'Get-UserRecovery', 'Save-UserRemovalRecord', 'Test-UserNotFound', 'Remove-UserFromAD' `
                -VariableName 'FrenchErrorList', 'FrenchErrors', 'UserNotLeaf'
            # The account running the script, as the main script names it ($script:Self): Remove-UserFromAD refuses that
            # one, and refuses every account without it.
            $script:Self = if ($FakeAD) { $named = "$env:REPERE_FAKEAD_USER" -split '@', 2; @{ User = $named[0]; UserDomain = $named[-1] } }
                           else { @{ User = [string]$env:USERNAME; UserDomain = [string]$env:USERDNSDOMAIN } }
            $removal.Ready = $true
            'Remove-UserFromAD, Get-UserRecovery et ce qu''elles appellent'
        }
        if ($removal.Ready) {
            Invoke-Step "Get-UserRecovery sur $pdc : la corbeille AD de la forêt, et combien de temps un compte supprimé y reste" {
                $removal.Recovery = Get-UserRecovery $pdc
                if ($removal.Recovery.Problem) { throw "non lue : $($removal.Recovery.Problem)" }
                if ($removal.Recovery.RecycleBin) { "activée : un compte supprimé se restaure pendant $($removal.Recovery.Days) jours, avec ses groupes et ses attributs" }
                else { "désactivée : un compte supprimé n'est plus qu'un tombstone, gardé $($removal.Recovery.Days) jours, sans ses groupes ni la plupart de ses attributs" }
            }
            Invoke-Step "New-ADUser : $($removal.Name), désactivé, dans $TestOU" {
                if ((Get-DomainOfDN $TestOU) -ne $Domain) { throw "$TestOU n'est pas dans $Domain" }
                # Without a password, New-ADUser leaves the account disabled: no one can sign in with it while it exists.
                $made = New-ADUser -Server $pdc -Name $removal.Name -SamAccountName $removal.Name -Path $TestOU -PassThru
                $removal.Account = @{ DistinguishedName = [string]$made.DistinguishedName; Guid = [string]$made.ObjectGUID; Sid = [string]$made.SID }
                $read = Get-ADUser -Server $pdc -Identity $removal.Account.Guid
                $removal.Account.Sid = [string]$read.SID
                "$($read.DistinguishedName), $(if ($read.Enabled) { 'activé' } else { 'désactivé' })"
            }
        }
        if ($removal.Account) {
            if ($testList) {
                Invoke-Step "Add-ADGroupMember : $($removal.Name) dans $TestGroup" {
                    Add-ADGroupMember -Server $pdc -Identity $testList.DistinguishedName -Members $removal.Account.DistinguishedName
                    $memberOf = @((Get-ADUser -Server $pdc -Identity $removal.Account.Guid -Properties MemberOf).MemberOf)
                    if ($memberOf -notcontains $testList.DistinguishedName) { throw "$TestGroup absent de son MemberOf, lu sur $pdc" }
                    $removal.Group = [string]$testList.DistinguishedName
                    'ajouté (MemberOf relu)'
                }
            }
            else { Write-Line "INFO              $TestGroup introuvable : l'appartenance à un groupe, puis son retour, ne sont pas vérifiés" 'Yellow' }
            Invoke-Step "Remove-UserFromAD (le code de Repère) sur $pdc, sa fiche dans un dossier temporaire" {
                $done = Remove-UserFromAD $removal.Account.DistinguishedName $pdc $removal.Folder
                $removal.Deleted = $true
                if ($done.Unconfirmed) { throw $done.Unconfirmed }
                if (-not (Test-Path -LiteralPath $done.Record)) { throw "fiche absente : $($done.Record)" }
                $saved = Get-Content -LiteralPath $done.Record -Raw | ConvertFrom-Json
                if ([string]$saved.SID -ne $removal.Account.Sid) { throw "la fiche n'a pas son SID : « $($saved.SID) »" }
                if ($removal.Group -and @($saved.MemberOf) -notcontains $removal.Group) { throw "la fiche n'a pas son groupe $TestGroup" }
                "supprimé ; fiche enregistrée avec son SID et $(@($saved.MemberOf).Count) groupe(s)$(if ($done.Children) { " ; $($done.Children) objet(s) qu'il contenait supprimé(s) avec lui" })"
            }
        }
        if ($removal.Deleted) {
            $tombstone = $removal.Recovery -and $removal.Recovery.RecycleBin -eq $false
            Invoke-Step "Get-ADObject -IncludeDeletedObjects : le compte parmi les objets supprimés, par son objectGUID$(if ($tombstone) { ' (tombstone, sans groupes)' })" {
                $found = Get-ADObject -Server $pdc -Identity $removal.Account.Guid -IncludeDeletedObjects -Properties isDeleted, lastKnownParent, objectSid, 'msDS-LastKnownRDN', memberOf
                if (-not (Get-ADEntryValue $found 'isDeleted')) { throw "trouvé, mais pas supprimé : $($found.DistinguishedName)" }
                # The fake AD names objectSid SID, as Get-ADUser does.
                $sid = Get-ADEntryValue $found 'objectSid'
                if (-not $sid) { $sid = Get-ADEntryValue $found 'SID' }
                if ([string]$sid -ne $removal.Account.Sid) { throw "pas le même SID : « $sid »" }
                $parent = $removal.Account.DistinguishedName -replace '^CN=[^,]+,', ''
                $lastParent = [string](Get-ADEntryValue $found 'lastKnownParent')
                if ($lastParent -ne $parent) { throw "lastKnownParent « $lastParent », et non $parent" }
                # A tombstone keeps none of its links. With the Recycle Bin, a deleted account keeps them, deactivated
                # ([MS-ADTS] 3.1.1.3.4.1.25; -IncludeDeletedObjects shows them): they're checked once it's restored,
                # where they count.
                $groups = @(Get-ADEntryValue $found 'memberOf' | Where-Object { $_ })
                if ($tombstone -and $groups.Count) { throw "tombstone encore membre de $($groups.Count) groupe(s)" }
                $rdn = Get-ADEntryValue $found 'msDS-LastKnownRDN'
                if (-not $rdn) { $rdn = ([string]$found.Name -split "`n")[0] }
                "isDeleted, même SID, nom $rdn, lastKnownParent $lastParent$(if ($tombstone) { ', aucun groupe' })"
            }
            if ($removal.Recovery -and $removal.Recovery.RecycleBin) {
                Invoke-Step 'Restore-ADObject : le compte revient, avec le même objectSid, le même objectGUID et ses groupes' {
                    Restore-ADObject -Server $pdc -Identity $removal.Account.Guid -Confirm:$false
                    $removal.Restored = $true
                    $back = Get-ADUser -Server $pdc -Identity $removal.Account.Guid -Properties MemberOf
                    if ([string]$back.SID -ne $removal.Account.Sid) { throw "revenu avec un autre SID : $($back.SID)" }
                    if ([string]$back.ObjectGUID -ne $removal.Account.Guid) { throw "revenu avec un autre objectGUID : $($back.ObjectGUID)" }
                    if ($removal.Group -and @($back.MemberOf) -notcontains $removal.Group) { throw "revenu sans son groupe $TestGroup" }
                    "revenu à $($back.DistinguishedName)$(if ($removal.Group) { ", membre de $TestGroup" })"
                }
            }
            elseif ($tombstone) { Write-Line "INFO              corbeille AD désactivée : la restauration n'est pas essayée ; rien d'autre à nettoyer, le tombstone disparaît de lui-même" 'Yellow' }
            else { Write-Line "INFO              corbeille AD non lue : la restauration n'est pas essayée" 'Yellow' }
            if ($removal.Restored) {
                # Deleted again, for good as far as this script goes: it then sits among the deleted objects until its
                # lifetime ends, as any deleted account does. Purging it from there isn't this script's to do.
                Invoke-Step "Remove-ADUser : le compte jetable supprimé de nouveau (il reste parmi les objets supprimés $($removal.Recovery.Days) jours)" {
                    Remove-ADUser -Server $pdc -Identity $removal.Account.Guid -Confirm:$false
                    'fait'
                }
            }
        }
    }
    finally {
        # Whatever happened above: the throwaway account, if it's still there (not deleted, or restored and not deleted
        # again), deleted by its objectGUID, its own and no other's; then the temporary folder of its record.
        if ($removal.Account -and $removal.Account.Guid) {
            Invoke-Step "Nettoyage : $($removal.Name) ne reste pas dans $TestOU" {
                try {
                    $left = try { Get-ADObject -Server $pdc -Identity $removal.Account.Guid } catch { if (-not (Test-UserNotFound $_.Exception)) { throw }; $null }
                    if (-not $left) { return 'rien à supprimer' }
                    Remove-ADUser -Server $pdc -Identity $removal.Account.Guid -Confirm:$false
                    'il y était encore : supprimé'
                }
                catch { throw "$($_.Exception.Message) ; à supprimer à la main : $($removal.Account.DistinguishedName)" }
            }
        }
        Remove-Item -LiteralPath $removal.Folder -Recurse -Force -ErrorAction Ignore
    }
}

Write-Line ''
$failures =@($results | Where-Object { -not $_.Ok }).Count
Write-Line "$($results.Count - $failures)/$($results.Count) commandes réussies" $(if ($failures) { 'Red' } else { 'Green' })
try {
    Set-Content -LiteralPath $Report -Value $lines -Encoding utf8BOM
    Write-Host "Rapport enregistré : $Report"
}
catch { Write-Host "Rapport non enregistré : $($_.Exception.Message)" -ForegroundColor Yellow }
exit [int]($failures -gt 0)

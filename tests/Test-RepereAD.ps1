# Runs, against a real domain, the Active Directory commands Repère's Utilisateurs and Groupes use, and a computer's
# groups, LAPS and BitLocker reads, with the same parameters, and says for each whether it works and how long it took:
# what the UI tests can't check, as they run on the fake AD. Read only, unless -Write is given with a test account and
# a test group (unlock, disable and enable, expiration, membership, a description with * and \ found by the search, and
# with -ResetPassword a new password). With -TestOU too, Supprimer de l'AD end to end: a throwaway account created in
# that OU and put in the test group, deleted by Repère's own code, found among the deleted objects, and when the
# forest's Recycle Bin is on, restored and checked, then deleted again.
#
# What's sent is what Repère sends, from its own code in src (Import-RepereCode, Get-RepereList), never a copy: its
# pages' filters (Get-PageFilter and their search types), the properties each read asks for, and the functions that read
# a user's or a computer's groups, a group's members, and the pickers' choices.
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
    # A description searched for as typed, on Utilisateurs and Ordinateurs: its * and \ are characters, not a wildcard
    # or an escape, so AD must take the filter and find only descriptions that hold them.
    [string]$Description = '*\',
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

function Get-RepereStatement {
    # The statements of Repère's files in src, parsed once, not run.
    if (-not $script:RepereStatements) {
        $script:RepereStatements = @(foreach ($file in Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot '..\src') -Filter *.ps1) {
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$errors)
            if ($errors) { throw "$($file.Name) ne se lit pas : $($errors[0].Message)" }
            $ast.EndBlock.Statements
        })
    }
    $script:RepereStatements
}

function Import-RepereCode([string[]]$FunctionName, [string[]]$VariableName) {
    # Repère's own functions and script variables, taken from its files in src without running them (the main script
    # would open its window, the others need what it loads before them), and defined in this script's scope: the
    # variables in the order given. A function is looked for among each file's own first, then inside its script blocks
    # (the row builder's Format-Age and Get-OUPath, in ComputerPage.ps1). One not found is an error.
    $statements = Get-RepereStatement
    foreach ($name in $FunctionName) {
        $named = { param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }.GetNewClosure()
        $definition = $statements | Where-Object { & $named $_ } | Select-Object -First 1
        if (-not $definition) { $definition = $statements | ForEach-Object { $_.Find($named, $true) } | Where-Object { $_ } | Select-Object -First 1 }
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

function Get-RepereList([string]$Inside, [string]$Name) {
    # The constant list Repère assigns to $Name in its function or variable $Inside (a file's own, $script: or not: the
    # properties a read asks AD for), read from src: what Repère asks for, not a copy. One not found, or not constant, is
    # an error.
    $owner = Get-RepereStatement | Where-Object {
        ($_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -eq $Inside) -or
        ($_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
         $_.Left.VariablePath.UserPath -in "script:$Inside", $Inside)
    } | Select-Object -First 1
    if (-not $owner) { throw "$Inside introuvable dans src" }
    $assignment = $owner.Find({
        param($node)
        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
        $node.Left.VariablePath.UserPath -eq $Name
    }.GetNewClosure(), $true)
    if (-not $assignment) { throw "`$$Name introuvable dans $Inside" }
    @($assignment.Right.Expression.SafeGetValue())
}

function Get-SearchType($Types, [string]$Id) {
    # A page's search type by its Id (Name, Locked, List…): its key is its name in this run's language.
    @($Types.Values | Where-Object { $_.Id -eq $Id })[0]
}

function Get-GroupProblem($Groups) {
    # The rows Get-ObjectGroup gives for what it couldn't read (a group, another domain's, the inherited ones): their
    # description says why. Each « name : why ».
    @($Groups | Where-Object { "$($_.Description)" -match '^(non lu|non lus|groupes de ce domaine non lus) : ' } | ForEach-Object { "$($_.Name) : $($_.Description)" })
}

# Repère's code for what it sends AD (above): the pages' filters and search types, the reads' properties, and what reads
# groups, members and the pickers' choices, with what they call.
Import-RepereCode -FunctionName 'Tr', 'Get-TextCulture', 'Format-TextDate', 'ConvertTo-FrenchError', 'Get-LdapText', 'Get-ADFilterText', 'Get-DomainOfDN',
        'Get-DnName', 'Get-PageFilter', 'Add-ListEntry', 'ConvertTo-UserEntryList', 'ConvertTo-GroupEntryList', 'Format-Age', 'Get-OUPath', 'Test-ServerDown',
        'Get-DomainFallback', 'Get-DomainDown', 'Set-DomainDown', 'Get-DomainOfSid', 'Read-TokenGroup', 'Get-ObjectGroup', 'Get-ComputerGroup', 'Test-AdminGroupSid',
        'Test-PrivilegedGroup', 'Get-UserGroupChoice', 'Get-GroupMemberChoice', 'Get-GlobalCatalog', 'Read-GroupMember', 'Read-GroupDetail', 'Get-BitLockerKey' `
    -VariableName 'FrenchErrorList', 'FrenchErrors', 'UserNameMatch', 'UserSearchTypes', 'UserPage', 'GroupSearchTypes', 'GroupSearchScript', 'GroupPage',
        'GroupTypes', 'GroupScopes', 'DomainSidMap', 'DomainDown', 'MemberKinds', 'MemberListMax', 'MemberForeignMax', 'GlobalCatalog'
# What Repère reads: a user found (UserPage.ps1's search), a user's Propriétés (UserDetails.ps1), a computer found
# (ComputerPage.ps1's search).
$searchProperties = Get-RepereList 'UserSearchScript' 'properties'
$detailProperties = Get-RepereList 'Read-UserDetail' 'properties'
$computerProperties = Get-RepereList 'domainSearchScript' 'properties'

Write-Line "Vérification de Repère sur l'AD — $(Get-Date -Format 'yyyy-MM-dd HH:mm'), PowerShell $($PSVersionTable.PSVersion)$(if ($FakeAD) { ', AD fictif' })" 'Cyan'
Write-Line "Lecture seule : $(-not $Write)" 'Cyan'
Write-Line ''

# The forest, the domain and its PDC.
$state = @{ Domains = @(); Pdc = $null; User = $null; Group = $null; Computer = $null }
Invoke-Step 'Get-ADForest : les domaines de la forêt' {
    $forest = Get-ADForest
    $state.Domains = @($forest.Domains | ForEach-Object { [string]$_ })
    if (-not $Domain) { $script:Domain = if ($FakeAD) { 'demo.local' } else { [string](Get-ADDomain).DNSRoot } }
    "$($state.Domains.Count) domaine(s) : $($state.Domains -join ', ')"
}
if (-not $Domain) { $Domain = 'demo.local' }
# The forest's domains, as the main script keeps them: where Repère's reads look for another domain's groups and members.
$script:domainList = @($state.Domains)
$others = @($state.Domains | Where-Object { $_ -ne $Domain })
Invoke-Step "Get-ADDomain -Server $Domain : le PDC (Verrouillage y est lu)" {
    $state.Pdc = [string](Get-ADDomain -Server $Domain).PDCEmulator
    $state.Pdc
}
# Where Repère reads an object's Propriétés and sends its changes (Get-UserServer): the PDC.
$pdc = if ($state.Pdc) { $state.Pdc } else { $Domain }
Invoke-Step 'Get-ADDefaultDomainPasswordPolicy : la stratégie de verrouillage' {
    $policy = Get-ADDefaultDomainPasswordPolicy -Server $Domain
    "seuil $($policy.LockoutThreshold), durée $($policy.LockoutDuration), fenêtre $($policy.LockoutObservationWindow)"
}

Write-Line ''
Write-Line 'Utilisateurs' 'Cyan'
# A search of the page, as it sends it: its type's filter (Get-PageFilter), asking for what its rows read.
$userSearch = {
    param([string]$Id, [string]$Text, [string[]]$Entries)
    @(Get-ADUser -Server $Domain -LDAPFilter (Get-PageFilter $script:UserPage (Get-SearchType $script:UserSearchTypes $Id) $Text $Entries) -Properties $searchProperties)
}
Invoke-Step "Recherche « Nom, identifiant ou courriel » : $User, avec les propriétés de la grille" {
    $found = & $userSearch 'Name' $User
    $state.User = $found | Where-Object SamAccountName -eq $User | Select-Object -First 1
    if (-not $state.User) { $state.User = $found | Select-Object -First 1 }
    $missing = @($searchProperties | Where-Object { $state.User -and -not $state.User.PSObject.Properties[$_] })
    "$($found.Count) trouvé(s)$(if ($missing) { " ; propriétés absentes : $($missing -join ', ')" })"
}
Invoke-Step "Recherche « Liste d'identifiants » : $User (comme Utilisateurs connectés…)" {
    "$((& $userSearch 'List' '' @(ConvertTo-UserEntryList $User)).Count) trouvé(s)"
}
Invoke-Step 'Recherche Verrouillés' { "$(@(& $userSearch 'Locked' '' | Where-Object LockedOut).Count) compte(s) verrouillé(s)" }
Invoke-Step 'Recherche Désactivés' { "$((& $userSearch 'Disabled' '').Count) compte(s)" }
# A description typed with * and \: characters to find, not a wildcard or an escape. A * taken for a wildcard would find
# every account with a description; AD refuses a \ sent as it is.
$described = {
    param($Found, [string]$Login)
    # (Nothing found comes as $null, which isn't an account.)
    $Found = @($Found | Where-Object { $null -ne $_ })
    $wrong = @($Found | Where-Object { "$($_.Description)".IndexOf($Description, [System.StringComparison]::OrdinalIgnoreCase) -lt 0 })
    if ($wrong) { throw "$($wrong.Count) trouvé(s) sans « $Description » dans leur description : $(@($wrong | Select-Object -First 3 | ForEach-Object $Login) -join ', ')" }
    "$($Found.Count) trouvé(s)$(if ($Found.Count) { ", chacun avec « $Description » dans sa description" })"
}
Invoke-Step "Recherche « Description contient » : « $Description »" { & $described @(& $userSearch 'Description' $Description) 'SamAccountName' }
if ($state.User) {
    $userDn = [string]$state.User.DistinguishedName
    Invoke-Step "Propriétés de $($state.User.SamAccountName), lues sur le PDC (celles de Read-UserDetail)" {
        $detail = Get-ADUser -Server $pdc -Identity $userDn -Properties $detailProperties
        $state.UserDetail = $detail
        "MemberOf : $(@($detail.MemberOf).Count), mauvais mots de passe : $($detail.badPwdCount), expiration du mot de passe : $(if ($detail.'msDS-UserPasswordExpiryTimeComputed') { 'lue' } else { 'absente' })"
    }
    Invoke-Step 'Sa stratégie affinée (msDS-ResultantPSO, Get-ADFineGrainedPasswordPolicy), pour Verrouillage' {
        $psoDn = if ($state.UserDetail -and $state.UserDetail.PSObject.Properties['msDS-ResultantPSO']) { [string]$state.UserDetail.'msDS-ResultantPSO' }
        if (-not $psoDn) { return 'aucune, ou msDS-ResultantPSO non lisible avec ce compte : la stratégie du domaine est montrée' }
        $pso = Get-ADFineGrainedPasswordPolicy -Server $pdc -Identity $psoDn
        "$($pso.Name) : seuil $($pso.LockoutThreshold), durée $($pso.LockoutDuration), fenêtre $($pso.LockoutObservationWindow)"
    }
    if ($state.UserDetail) {
        # As its Propriétés reads them (Read-UserDetail): tokenGroups on its own, then Get-ObjectGroup, which reads each
        # group in its domain, and asks the other domains for those that list the user.
        Invoke-Step 'Ses groupes : directs, principal, hérités (tokenGroups), ceux des autres domaines (Get-ObjectGroup)' {
            $inherited = Read-TokenGroup { Get-ADUser -Server $pdc -Identity $userDn -Properties tokenGroups -ErrorAction Stop }
            $groups = @(Get-ObjectGroup $state.UserDetail $Domain $inherited)
            $problems = Get-GroupProblem $groups
            if ($problems) { throw ($problems -join ' ; ') }
            "$($groups.Count) groupe(s) ($(@($groups | Group-Object Membership | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', ')), tokenGroups : $(@($inherited.Sids).Count) SID"
        }
    }
}

Write-Line ''
Write-Line 'Groupes' 'Cyan'
# A search of the page, run by its own search script (GroupPage.ps1) on the filter it sends, with its parameters.
$groupSearch = {
    param([string]$Id, [string]$Text, [string[]]$Entries)
    $type = Get-SearchType $script:GroupSearchTypes $Id
    $parameters = $script:GroupPage.Parameters
    $extra = & $parameters $type
    $answer = & ([scriptblock]::Create($script:GroupSearchScript)) -Domain $Domain -LdapFilter (Get-PageFilter $script:GroupPage $type $Text $Entries) -RowBuilder '' -Limit 0 -Entries $Entries @extra
    if ($answer.Error) { throw $answer.Error }
    @($answer.Rows)
}
Invoke-Step "Recherche « Nom contient » : $Group, avec les propriétés de la grille" {
    $found = & $groupSearch 'Name' $Group
    $state.Group = $found | Where-Object Name -eq $Group | Select-Object -First 1
    if (-not $state.Group) { $state.Group = $found | Select-Object -First 1 }
    "$($found.Count) trouvé(s)"
}
# Sans membres: the page's script reads the primary groups in use first (every account whose primary group is unusual,
# then one account at most for each usual one), and leaves those groups out. An account it can't read the primary
# group of fails the search.
Invoke-Step 'Recherche Sans membres, sans les groupes principaux en usage' { "$((& $groupSearch 'Empty' '').Count) groupe(s)" }
if ($state.Group) {
    $groupRow = @{ Domain = $Domain; DistinguishedName = [string]$state.Group.DistinguishedName }
    Invoke-Step "Propriétés de $($state.Group.Name) (Read-GroupDetail : le groupe, ses membres, ses groupes)" {
        $detail = Read-GroupDetail $groupRow '' $pdc
        $state.GroupDetail = $detail
        $problems = @(Get-GroupProblem $detail.Parents) + @($detail.Members.Problem | Where-Object { $_ })
        if ($problems) { throw ($problems -join ' ; ') }
        $members = @($detail.Members.List)
        "$($detail.Group.GroupScope), $($detail.Group.GroupCategory) ; membres : $($members.Count)$(if ($detail.Members.Truncated) { ' (plus de 200 : la liste dit de chercher)' })$(if ($members) { " ($(@($members | Group-Object Kind | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '))" }) ; membre de : $(@($detail.Parents).Count)"
    }
    if ($state.GroupDetail) {
        Invoke-Step 'Ses membres dont le nom commence par « a » (Read-GroupMember)' {
            $members = Read-GroupMember $groupRow $state.GroupDetail.Group 'a' $pdc
            if ($members.Problem) { throw $members.Problem }
            "$(@($members.List).Count)$(if ($members.Truncated) { ' (plus de 200)' })"
        }
    }
    Invoke-Step 'tokenGroups sur un groupe (Repère ne le lit plus pour un groupe : pour information)' {
        "$(@((Get-ADGroup -Server $Domain -Identity $groupRow.DistinguishedName -Properties tokenGroups).tokenGroups).Count) SID"
    }
}

# Across domains: a global catalog, a universal group's members through it, a domain local group's members of other
# domains, each read in its own.
if ($others.Count) {
    Write-Line ''
    Write-Line 'Plusieurs domaines' 'Cyan'
    Invoke-Step 'Le catalogue global (Get-GlobalCatalog)' {
        $catalog = Get-GlobalCatalog
        if (-not $catalog) { throw 'aucun trouvé' }
        $catalog
    }
    # One group of each scope, from whichever domain has one.
    $pick = {
        param([int]$Bit)
        @(foreach ($searched in @($Domain) + $others) {
            try { Get-ADGroup -Server $searched -LDAPFilter "(&(objectCategory=group)(groupType:1.2.840.113556.1.4.803:=$Bit))" -ResultSetSize 1 } catch { Write-Verbose "$searched : $_" }
        }) | Select-Object -First 1
    }
    $members = {
        param($Group)
        $row = @{ Domain = Get-DomainOfDN $Group.DistinguishedName; DistinguishedName = [string]$Group.DistinguishedName }
        $read = Read-GroupMember $row $Group '' ''
        if ($read.Problem) { throw $read.Problem }
        $list = @($read.List)
        "$($list.Count) membre(s)$(if ($read.Truncated) { ' (plus de 200)' }) ; domaines : $(@($list | ForEach-Object Domain | Sort-Object -Unique) -join ', ')"
    }
    $universal = & $pick 8
    if ($universal) { Invoke-Step "Membres de $($universal.Name) (universel), sur le catalogue global : toute la forêt (Read-GroupMember)" { & $members $universal } }
    else { Write-Line "INFO              aucun groupe universel : la recherche sur le catalogue global n'est pas essayée" 'Yellow' }
    $local = & $pick 4
    if ($local) { Invoke-Step "Membres de $($local.Name) (domaine local), ceux d'autres domaines lus dans le leur (Read-GroupMember)" { & $members $local } }
}

Write-Line ''
Write-Line 'Ajouter des membres, Ajouter à un groupe, Ordinateurs' 'Cyan'
Invoke-Step "Ajouter des membres… : les comptes qui commencent par « a »$(if ($state.Group) { ", hors membres de $($state.Group.Name)" }) (Get-GroupMemberChoice)" {
    $items = @((Get-GroupMemberChoice $Domain 'a' @() $(if ($state.Group) { [string]$state.Group.DistinguishedName })).Items)
    "$($items.Count) proposé(s)$(if ($items) { " ($(@($items | Group-Object { ($_.Details -split ' · ')[0] } | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '))" })"
}
Invoke-Step 'Ajouter à un groupe… : les groupes dont le nom contient « a », ceux des autres domaines compris (Get-UserGroupChoice)' {
    $found = Get-UserGroupChoice $Domain 'a' @() $true
    if ($found.Unsearched) { throw (@($found.Unsearched | ForEach-Object { "$($_.Domain) : $($_.Problem)" }) -join ' ; ') }
    "$(@($found.Items).Count) proposé(s), dont $(@($found.Items | Where-Object Privileged).Count) marqué(s) comme privilégié(s)"
}
Invoke-Step "Ordinateurs « Description contient » : « $Description » (Get-ADFilterText)" {
    # The clause the page adds to its name's for that type (ComputerPage.ps1), the text escaped by Get-ADFilterText.
    & $described @(Get-ADComputer -Server $Domain -Filter "Name -like '*' -and Description -like '*$(Get-ADFilterText $Description)*'" -Properties $computerProperties) 'Name'
}
Invoke-Step "Groupes de l'ordinateur $Computer (Get-ComputerGroup : MemberOf, PrimaryGroup, tokenGroups)" {
    # Found by its whole name, as Ordinateurs › Liste de noms finds it.
    $found = Get-ADComputer -Server $Domain -Filter "Name -eq '$($Computer -replace "'", "''")'" -Properties $computerProperties | Select-Object -First 1
    if (-not $found) { throw "$Computer introuvable dans $Domain" }
    $state.Computer = $found
    $groups = @(Get-ComputerGroup @{ Domain = $Domain; DistinguishedName = [string]$found.DistinguishedName })
    $problems = Get-GroupProblem $groups
    if ($problems) { throw ($problems -join ' ; ') }
    "$($groups.Count) groupe(s) ($(@($groups | Group-Object Membership | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '))"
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
    Invoke-Step "Clés BitLocker sous l'ordinateur (Get-BitLockerKey)" {
        $keys = @(Get-BitLockerKey $computerDn $Domain)
        "$($keys.Count) clé(s), $(@($keys | Where-Object RecoveryPassword).Count) mot(s) de passe de récupération lisible(s)"
    }
}

if ($Write) {
    Write-Line ''
    Write-Line "Changements, sur $TestUser et $TestGroup seulement" 'Yellow'
    Invoke-Step "Le compte de test et le groupe de test, dans $Domain (Liste d'identifiants, Liste de noms)" {
        $userFilter = Get-PageFilter $script:UserPage (Get-SearchType $script:UserSearchTypes 'List') '' @($TestUser)
        $state.Test = @(Get-ADUser -Server $pdc -LDAPFilter $userFilter -Properties AccountExpirationDate, Description) | Select-Object -First 1
        $state.TestGroup = @(Get-ADGroup -Server $pdc -LDAPFilter (Get-PageFilter $script:GroupPage (Get-SearchType $script:GroupSearchTypes 'List') '' @($TestGroup))) | Select-Object -First 1
        if (-not $state.Test -or -not $state.TestGroup) { throw "$TestUser ou $TestGroup introuvable" }
        "$($state.Test.DistinguishedName) ; $($state.TestGroup.DistinguishedName)"
    }
    $testAccount = $state.Test
    $testList = $state.TestGroup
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
    Invoke-Step "Add-ADGroupMember, puis Remove-ADGroupMember ($TestUser dans $TestGroup, sur le PDC)" {
        Add-ADGroupMember -Server $pdc -Identity $testList.DistinguishedName -Members $testAccount.DistinguishedName
        try {
            # Found among its members as the group's Propriétés finds them, by the start of its login.
            $read = Read-GroupMember @{ Domain = $Domain; DistinguishedName = [string]$testList.DistinguishedName } $testList $TestUser $pdc
            $listed = @($read.List | Where-Object DistinguishedName -eq $testAccount.DistinguishedName).Count
        }
        finally { Remove-ADGroupMember -Server $pdc -Identity $testList.DistinguishedName -Members $testAccount.DistinguishedName -Confirm:$false }
        if ($read.Problem) { throw "ajouté puis retiré, ses membres non lus : $($read.Problem)" }
        if (-not $listed) { throw 'ajouté puis retiré, sans être trouvé parmi ses membres (Read-GroupMember)' }
        'ajouté, trouvé parmi ses membres (Read-GroupMember), puis retiré'
    }
    Invoke-Step "Une description avec « $Description » : posée sur $TestUser, trouvée par « Description contient », puis remise" {
        $before = [string]$testAccount.Description
        $typed = "$Description test"
        Set-ADUser -Server $pdc -Identity $testAccount.DistinguishedName -Replace @{ description = "Repère $typed $([guid]::NewGuid().ToString('N').Substring(0, 6))" }
        try {
            $find = { param([string]$Text) @(Get-ADUser -Server $pdc -LDAPFilter (Get-PageFilter $script:UserPage (Get-SearchType $script:UserSearchTypes 'Description') $Text) | Where-Object DistinguishedName -eq $testAccount.DistinguishedName).Count }
            $found = & $find $typed
            # Rep*re: a * taken for a wildcard would find « Repère ».
            $wild = & $find 'Rep*re'
        }
        finally {
            if ($before) { Set-ADUser -Server $pdc -Identity $testAccount.DistinguishedName -Replace @{ description = $before } }
            else { Set-ADUser -Server $pdc -Identity $testAccount.DistinguishedName -Clear description }
        }
        if (-not $found) { throw "« $typed » ne le trouve pas" }
        if ($wild) { throw '« Rep*re » le trouve : le * a été pris pour n''importe quel texte' }
        "trouvé par « $typed », pas par « Rep*re », puis $(if ($before) { 'remise' } else { 'effacée' })"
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

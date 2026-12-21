# Supprimer de l'AD, for users: from the Utilisateurs page (its right-click menu, its bar's button, Suppr) and from a
# user's Propriétés. The technician decides: Repère deletes the accounts selected, after a confirmation that says, for
# each, what the delete takes with it or leaves behind, and whether the forest can give it back (Read-UserRemoval, on
# the DC each account is deleted on). It refuses, whatever the selection, only the accounts that are nobody's to
# offboard (Get-UserRemovalRefusal); everything else is a warning, never a refusal. Each account is read again on that
# DC, its record saved before anything is deleted, then deleted, the objects it holds first when AD refuses it for
# them, then looked for (Remove-UserFromAD).
# Dot-sourced by the main script after UserDetails.ps1. Control names double as UI Automation ids.

# How AD refuses to delete an account that holds objects (an ActiveSync partnership, a printer): the DC's
# ERROR_DS_CHILDREN_EXIST, or the module's ERROR_DS_CANT_ON_NON_LEAF for the same LDAP result; its text in Windows'
# language (Test-GroupRefusal).
$script:UserNotLeaf = @{ Pattern = 'leaf object|objet feuille'; Code = 8213, 8332 }

# Where the record of each account deleted is saved, before it is (Save-UserRemovalRecord): next to the settings.
$script:UserRemovalFolder = Get-SettingPath 'Suppressions'

function Get-ADEntryValue($Entry, [string]$Name) {
    # An attribute of what Get-ADUser returned, $null when the account doesn't have it: -Properties * leaves out what's
    # not set, and the fake AD's accounts have only what it gives them.
    $property = $Entry.PSObject.Properties[$Name]
    if ($property) { $property.Value }
}

function Get-UserRemovalRefusal($User, [string]$Domain) {
    # Why Repère won't delete this account, or $null: the account running it (Test-SelfAccount, in $Domain, its DN's),
    # a built-in one (a RID under 1000, which the domain itself refuses to delete, [MS-SAMR] SamrDeleteUser; and a
    # read-only DC's krbtgt_<number>, whose RID isn't), a trust between domains (userAccountControl 0x800), and one
    # protected from accidental deletion, whose protection Repère never removes. Nothing else: an enabled or privileged
    # account is the technician's call, said in the confirmation.
    $login = [string](Get-ADEntryValue $User 'SamAccountName')
    $sid = [string](Get-ADEntryValue $User 'SID')
    $rid = if ($sid -match '-(\d+)$') { [int64]$Matches[1] }
    if (Test-SelfAccount $login $Domain) { return Tr 'votre compte' }
    if (($null -ne $rid -and $rid -lt 1000) -or $login -match '^krbtgt(_\d+)?$' -or $null -ne (Get-ADEntryValue $User 'msDS-SecondaryKrbTgtNumber')) {
        return Tr 'compte intégré du domaine'
    }
    if ([int64](Get-ADEntryValue $User 'userAccountControl') -band 0x800) { return Tr "compte d'approbation entre domaines" }
    if (Get-ADEntryValue $User 'ProtectedFromAccidentalDeletion') { return Tr 'protégé contre la suppression accidentelle' }
}

function Get-UserRemovalPrivilege($Tokens) {
    # The protected groups (AdminSDHolder's) among the SIDs of tokenGroups, nested ones included, by their names.
    foreach ($sid in @($Tokens)) {
        $text = [string]$sid
        $rid = if ($text -match '^S-1-5-32-(\d+)$' -or $text -match '^S-1-5-21-.+-(\d+)$') { [int]$Matches[1] }
        $builtin = $text.StartsWith('S-1-5-32-')
        $name = switch ($rid) {
            512 { if (-not $builtin) { Tr 'Admins du domaine' } }
            518 { if (-not $builtin) { Tr 'Administrateurs du schéma' } }
            519 { if (-not $builtin) { Tr "Administrateurs de l'entreprise" } }
            526 { if (-not $builtin) { Tr 'Administrateurs clés' } }
            527 { if (-not $builtin) { Tr 'Administrateurs clés Enterprise' } }
            544 { if ($builtin) { Tr 'Administrateurs' } }
            548 { if ($builtin) { Tr 'Opérateurs de compte' } }
            549 { if ($builtin) { Tr 'Opérateurs de serveur' } }
            550 { if ($builtin) { Tr "Opérateurs d'impression" } }
            551 { if ($builtin) { Tr 'Opérateurs de sauvegarde' } }
            552 { if ($builtin) { Tr 'Duplicateurs' } }
        }
        if ($name) { $name }
    }
}

function Get-UserRemovalChangeTime($MetaData) {
    # When userAccountControl (Enabled) last changed, from msDS-ReplAttributeMetaData: XML whose values a DC ends with a
    # NUL character. $null when it doesn't say.
    foreach ($entry in @($MetaData)) {
        $text = ([string]$entry).Replace([string][char]0, '')
        # (Its tags matched without their opening <, which the language tests would read as a window's XAML.)
        if ($text -notmatch 'pszAttributeName>userAccountControl</') { continue }
        if ($text -match 'ftimeLastOriginatingChange>([^<]+)</') {
            $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
            return [datetime]::Parse($Matches[1], [System.Globalization.CultureInfo]::InvariantCulture, $styles).ToLocalTime()
        }
    }
}

function Get-UserRemovalDNName([string]$DistinguishedName) {
    # A DN's name: its first RDN's value, its escaped characters as they are (CN=Durand\, Marc,… -> Durand, Marc).
    $first = @($DistinguishedName -split '(?<!\\),')[0]
    $first.Substring($first.IndexOf('=') + 1) -replace '\\([,+"\\<>;=#])', '$1'
}

function Get-UserRemovalFact($User, $Tokens, $Children, [datetime]$Now) {
    # What the confirmation says of an account: who it is, where, whether it's still enabled and its last sign-in,
    # whether it's privileged, its mailbox, its sync to Entra ID, the reports who lose their manager, the objects it
    # holds, its groups, and what stays behind (home folder, profile). $Tokens: its tokenGroups, $null when they couldn't
    # be read. Flags: what the counts above several accounts count (Get-UserRemovalSummary).
    $dn = [string](Get-ADEntryValue $User 'DistinguishedName')
    $name = [string](Get-ADEntryValue $User 'DisplayName')
    if (-not $name) { $name = [string](Get-ADEntryValue $User 'Name') }
    $enabled = [bool](Get-ADEntryValue $User 'Enabled')
    $expires = Get-ADEntryValue $User 'AccountExpirationDate'
    $privileged = @(if ($null -ne $Tokens) { Get-UserRemovalPrivilege $Tokens })
    # adminCount = 1: in a protected group, or once in one (AD doesn't clear it). Only tokenGroups tell which: unread,
    # it's said as it is, never as the past.
    $adminCount = [int](Get-ADEntryValue $User 'adminCount') -eq 1
    $wasPrivileged = $null -ne $Tokens -and $adminCount -and -not $privileged.Count
    # A mailbox in Exchange (user, linked, shared, room, equipment: 1, 2, 4, 16, 32), or in Exchange Online (the remote
    # mailboxes, 2^31 and above); a mail user or contact has none.
    $type = [int64](Get-ADEntryValue $User 'msExchRecipientTypeDetails')
    $mailbox = if ($type -band 0x37) { 'Exchange' } elseif ($type -ge 2147483648) { 'Online' }
    $synced = [bool](Get-ADEntryValue $User 'mS-DS-ConsistencyGuid')
    $reports = @(Get-ADEntryValue $User 'directReports' | Where-Object { $_ } | ForEach-Object { Get-UserRemovalDNName ([string]$_) })
    $flags = [System.Collections.Generic.List[string]]::new()
    if ($enabled) { $flags.Add('Enabled') }
    if ($privileged.Count -or $adminCount) { $flags.Add('Privileged') }
    if ($mailbox) { $flags.Add('Mailbox') }
    if ($synced) { $flags.Add('Synced') }
    if ($reports.Count) { $flags.Add('Reports') }
    @{
        Name = $name; Login = [string](Get-ADEntryValue $User 'SamAccountName'); Domain = Get-DomainOfDN $dn; Place = Get-OUPath $dn
        Enabled = $enabled; StateChanged = Get-UserRemovalChangeTime (Get-ADEntryValue $User 'msDS-ReplAttributeMetaData')
        LastLogon = Get-ADEntryValue $User 'LastLogonDate'; Expired = $(if ($expires -and [datetime]$expires -le $Now) { [datetime]$expires })
        Privileged = $privileged; PrivilegedUnknown = $null -eq $Tokens; WasPrivileged = $wasPrivileged; AdminCount = $adminCount
        Groups = @(Get-ADEntryValue $User 'MemberOf' | Where-Object { $_ }).Count; Mailbox = $mailbox; Synced = $synced; Reports = $reports
        Home = [string](Get-ADEntryValue $User 'HomeDirectory'); Profile = [string](Get-ADEntryValue $User 'ProfilePath')
        Children = @($Children | ForEach-Object { '{0} ({1})' -f $_.Name, @($_.ObjectClass)[-1] }); Flags = @($flags)
    }
}

function Format-UserRemovalFact($Fact) {
    # An account's lines in the confirmation's details: ⚠ what to weigh, · the rest. Dates as the Propriétés' (the
    # expiration by its last day, the one before AccountExpirationDate).
    $date = { param($value) Format-TextDate ([datetime]$value) -Day }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(('{0} ({1}) · {2} · {3}' -f $Fact.Name, $Fact.Login, $Fact.Domain, $Fact.Place))
    $logon = if ($Fact.LastLogon) { & $date $Fact.LastLogon }
    $state = if ($Fact.Enabled) {
        if ($logon) { '⚠', ((Tr 'Encore actif, dernière connexion le {0}') -f $logon) } else { '⚠', (Tr 'Encore actif, jamais connecté') }
    }
    elseif ($Fact.StateChanged) {
        $changed = & $date $Fact.StateChanged
        if ($logon) { '·', ((Tr 'Désactivé (état changé le {0}), dernière connexion le {1}') -f $changed, $logon) }
        else { '·', ((Tr 'Désactivé (état changé le {0}), jamais connecté') -f $changed) }
    }
    elseif ($logon) { '·', ((Tr 'Désactivé, dernière connexion le {0}') -f $logon) }
    else { '·', (Tr 'Désactivé, jamais connecté') }
    $lines.Add(('  {0} {1}' -f $state[0], $state[1]))
    if ($Fact.Expired) { $lines.Add('  · ' + ((Tr 'Expiré depuis le {0}') -f (& $date ([datetime]$Fact.Expired).AddDays(-1)))) }
    if (@($Fact.Privileged).Count) { $lines.Add('  ⚠ ' + ((Tr 'Membre de {0}') -f (@($Fact.Privileged) -join ', '))) }
    elseif ($Fact.WasPrivileged) { $lines.Add('  ⚠ ' + (Tr "A été dans un groupe protégé (adminCount = 1) : ses droits n'héritent plus de son OU, la suppression peut être refusée")) }
    elseif ($Fact.PrivilegedUnknown -and $Fact.AdminCount) { $lines.Add('  ⚠ ' + (Tr 'Groupes protégés non vérifiés (tokenGroups refusé), adminCount = 1')) }
    elseif ($Fact.PrivilegedUnknown) { $lines.Add('  · ' + (Tr 'Groupes protégés non vérifiés (tokenGroups refusé)')) }
    if ($Fact.Mailbox -eq 'Exchange') { $lines.Add('  ⚠ ' + (Tr 'Boîte aux lettres Exchange : la suppression la déconnecte')) }
    elseif ($Fact.Mailbox -eq 'Online') { $lines.Add('  ⚠ ' + (Tr 'Boîte aux lettres dans Exchange Online')) }
    if ($Fact.Synced) { $lines.Add('  ⚠ ' + (Tr 'Synchronisé avec Entra ID : le compte cloud sera supprimé à la prochaine synchronisation')) }
    $reports = @($Fact.Reports)
    if ($reports.Count) {
        $names = (@($reports | Select-Object -First 3) -join ', ') + $(if ($reports.Count -gt 3) { [string][char]0x2026 })
        $text = if ($reports.Count -eq 1) { (Tr '1 subordonné perd son responsable : {0}') -f $names } else { (Tr '{0} subordonnés perdent leur responsable : {1}') -f $reports.Count, $names }
        $lines.Add("  ⚠ $text")
    }
    if (@($Fact.Children).Count) { $lines.Add('  · ' + ((Tr 'Supprimés avec lui : {0}') -f (@($Fact.Children) -join ', '))) }
    $left = @(if ($Fact.Home) { (Tr 'dossier de base {0}') -f $Fact.Home }; if ($Fact.Profile) { (Tr 'profil itinérant {0}') -f $Fact.Profile })
    if ($left.Count) { $lines.Add('  · ' + ((Tr 'Restent en place : {0}') -f ($left -join ' ; '))) }
    if ($Fact.Groups -eq 1) { $lines.Add('  · ' + (Tr 'Membre de 1 groupe')) }
    elseif ($Fact.Groups -gt 1) { $lines.Add('  · ' + ((Tr 'Membre de {0} groupes') -f $Fact.Groups)) }
    $lines -join "`n"
}

function Get-UserRemovalSummary($Facts) {
    # Above a confirmation of several accounts: how many of them have each warning, or $null when none has any.
    $words = [ordered]@{
        Enabled    = (Tr '1 encore actif'), (Tr '{0} encore actifs')
        Privileged = (Tr '1 privilégié'), (Tr '{0} privilégiés')
        Mailbox    = (Tr '1 avec une boîte aux lettres'), (Tr '{0} avec une boîte aux lettres')
        Synced     = (Tr '1 synchronisé avec Entra ID'), (Tr '{0} synchronisés avec Entra ID')
        Reports    = (Tr '1 avec des subordonnés'), (Tr '{0} avec des subordonnés')
    }
    $parts = foreach ($flag in $words.Keys) {
        $count = @($Facts | Where-Object { @($_.Flags) -contains $flag }).Count
        if ($count -eq 1) { $words[$flag][0] } elseif ($count) { $words[$flag][1] -f $count }
    }
    if (@($parts).Count) { (Tr 'À vérifier : {0}.') -f (@($parts) -join ', ') }
}

function Get-UserRecovery([string]$Server) {
    # Whether the forest $Server is in gets its deleted accounts back whole: its Recycle Bin, on when EnabledScopes holds
    # the forest's CN=Partitions (a DC's NTDS Settings alone is not the forest's switch; neither can be undone once
    # set), and for how long, msDS-deletedObjectLifetime, else tombstoneLifetime, else 60 days ([MS-ADTS] 3.1.1.1.5.1).
    # Problem: why it couldn't be read; the confirmation then promises nothing.
    try {
        $forest = [string](Get-ADRootDSE -Server $Server -ErrorAction Stop).configurationNamingContext
        $feature = Get-ADOptionalFeature -Identity 'Recycle Bin Feature' -Server $Server -ErrorAction Stop
        $service = Get-ADObject -Server $Server -Identity "CN=Directory Service,CN=Windows NT,CN=Services,$forest" -Properties 'tombstoneLifetime', 'msDS-deletedObjectLifetime' -ErrorAction Stop
        # Not set: 60 days, and the tombstone lifetime; set under 2 days: 2.
        $tombstone = Get-ADEntryValue $service 'tombstoneLifetime'
        $tombstone = if ($null -eq $tombstone) { 60 } else { [Math]::Max(2, [int]$tombstone) }
        $deleted = Get-ADEntryValue $service 'msDS-deletedObjectLifetime'
        $deleted = if ($null -eq $deleted) { $tombstone } else { [Math]::Max(2, [int]$deleted) }
        $partitions = "CN=Partitions,$forest"
        $on = [bool]@($feature.EnabledScopes | Where-Object { "$_" -eq $partitions }).Count
        @{ Forest = $forest; RecycleBin = $on; Days = $(if ($on) { $deleted } else { $tombstone }); Problem = $null; Domains = @() }
    }
    catch { @{ Forest = "?$Server"; RecycleBin = $null; Days = $null; Problem = ConvertTo-FrenchError $_.Exception.Message; Domains = @() } }
}

function Get-UserRecoveryText($Recoveries) {
    # What the confirmation says of getting the accounts back: a sentence per forest, its domains first when the
    # accounts are in several forests that differ.
    $all = @($Recoveries)
    $lines = foreach ($recovery in $all) {
        $text = if ($recovery['Problem']) { (Tr "Repère n'a pas pu lire si la corbeille AD est activée ({0}) : comptez qu'un compte supprimé revient sans ses groupes.") -f $recovery.Problem }
                elseif ($recovery.RecycleBin) { (Tr 'Corbeille AD activée : un administrateur du domaine peut récupérer un compte supprimé pendant {0} jours, avec ses groupes et ses attributs.') -f $recovery.Days }
                else { Tr 'Corbeille AD désactivée : un administrateur du domaine ne peut récupérer un compte supprimé que sans ses groupes, son responsable ni la plupart de ses attributs (nom affiché, courriel…).' }
        if ($all.Count -gt 1) { '{0} : {1}' -f (@($recovery['Domains']) -join ', '), $text } else { $text }
    }
    @($lines) -join "`n"
}

function Read-UserRemoval($Users) {
    # On a search runspace, before the confirmation: each account (ConvertTo-WriteUser's copies) read whole on the DC
    # it would be deleted on (Invoke-UserChange's), its tokenGroups and the objects it holds, and each forest's
    # Recycle Bin, once. Users: by their place in the selection, Skip (« login (why) ») for those Repère won't delete or
    # couldn't read, Fact for the others. Recoveries: Get-UserRecovery's, with the domains of each forest.
    $forests = [ordered]@{}
    $domainForest = @{}
    $answers = for ($i = 0; $i -lt @($Users).Count; $i++) {
        $user = @($Users)[$i]
        try {
            $read = @{}
            $server = Invoke-UserChange $user.Domain {
                param($at)
                $read.User = Get-ADUser -Server $at -Identity $user.DistinguishedName -Properties *, 'msDS-ReplAttributeMetaData' -ErrorAction Stop
            }
            $domain = Get-DomainOfDN $user.DistinguishedName
            $why = Get-UserRemovalRefusal $read.User $domain
            if ($why) { @{ Index = $i; Skip = '{0} ({1})' -f $user.Login, $why; Fact = $null }; continue }
            # A hardened domain refuses tokenGroups to whoever reads: its groups are then said unread, not guessed.
            $tokens = try { @((Get-ADUser -Server $server -Identity $user.DistinguishedName -Properties tokenGroups -ErrorAction Stop).tokenGroups | ForEach-Object { [string]$_ }) } catch { $null }
            $children = @(Get-ADObject -Server $server -Filter * -SearchBase $user.DistinguishedName -SearchScope OneLevel -ErrorAction Stop)
            if (-not $domainForest.ContainsKey($domain)) {
                $forest = try { [string](Get-ADRootDSE -Server $server -ErrorAction Stop).configurationNamingContext } catch { "?$domain" }
                if (-not $forests.Contains($forest)) { $forests[$forest] = Get-UserRecovery $server }
                $forests[$forest].Domains = @($forests[$forest].Domains) + $domain
                $domainForest[$domain] = $forest
            }
            @{ Index = $i; Skip = $null; Fact = Get-UserRemovalFact $read.User $tokens $children (Get-Date) }
        }
        catch { @{ Index = $i; Skip = '{0} ({1})' -f $user.Login, ((Tr 'non lu : {0}') -f (ConvertTo-FrenchError $_.Exception.Message)); Fact = $null } }
    }
    @{ Users = @($answers); Recoveries = @($forests.Values) }
}

function Save-UserRemovalRecord($User, [string]$Server, [string]$Folder) {
    # The account as it is just before its delete, in a JSON file of its own in $Folder: what recreating it, or putting
    # back what a restore without the Recycle Bin loses, needs (its SID, groups, manager, folders), who deleted it,
    # when, and on which DC. Nothing secret. Its path.
    $value = { param($name) Get-ADEntryValue $User $name }
    $date = { param($name) $when = & $value $name; if ($when) { ([datetime]$when).ToString('o') } }
    $record = [ordered]@{
        DeletedAt = (Get-Date).ToString('o'); DeletedBy = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name; Server = $Server
        DistinguishedName = [string](& $value 'DistinguishedName'); ObjectGUID = [string](& $value 'ObjectGUID'); SID = [string](& $value 'SID')
        SamAccountName = & $value 'SamAccountName'; UserPrincipalName = & $value 'UserPrincipalName'; DisplayName = & $value 'DisplayName'
        GivenName = & $value 'GivenName'; Surname = & $value 'Surname'; Mail = & $value 'mail'; EmployeeID = & $value 'EmployeeID'
        Title = & $value 'Title'; Department = & $value 'Department'; Company = & $value 'Company'; Office = & $value 'Office'; Description = & $value 'Description'
        OfficePhone = & $value 'OfficePhone'; MobilePhone = & $value 'MobilePhone'; ProxyAddresses = @(& $value 'proxyAddresses' | Where-Object { $_ } | ForEach-Object { [string]$_ })
        Manager = & $value 'Manager'; DirectReports = @(& $value 'directReports' | Where-Object { $_ } | ForEach-Object { [string]$_ })
        MemberOf = @(& $value 'MemberOf' | Where-Object { $_ } | ForEach-Object { [string]$_ }); PrimaryGroupID = & $value 'PrimaryGroupID'
        HomeDirectory = & $value 'HomeDirectory'; HomeDrive = & $value 'HomeDrive'; ProfilePath = & $value 'ProfilePath'; ScriptPath = & $value 'ScriptPath'
        Enabled = & $value 'Enabled'; WhenCreated = & $date 'whenCreated'; AccountExpirationDate = & $date 'AccountExpirationDate'
    }
    $null = New-Item -ItemType Directory -Path $Folder -Force -ErrorAction Stop
    $login = [string]$record.SamAccountName -replace '[\\/:*?"<>|]', '_'
    # The date by which Remove-OldUserRemovalRecord finds it: the Gregorian calendar's, whatever Windows' region.
    $when = (Get-Date).ToString('yyyy-MM-dd_HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    $base = '{0}_{1}_{2}' -f $when, $login, (Get-DomainOfDN $record.DistinguishedName)
    $path = Join-Path $Folder "$base.json"
    for ($n = 2; Test-Path -LiteralPath $path; $n++) { $path = Join-Path $Folder "$base-$n.json" }
    [System.IO.File]::WriteAllText($path, ($record | ConvertTo-Json -Depth 3), [System.Text.UTF8Encoding]::new($true))
    $path
}

function Remove-OldUserRemovalRecord([string]$Folder) {
    # The records over a year old, removed from $Folder: they hold personal data, which isn't kept for good, and a year
    # is longer than AD usually keeps a deleted account (180 days). By the date in the name (Save-UserRemovalRecord),
    # which a copy or a synced profile doesn't change. A file named otherwise stays; one that can't be removed waits for
    # the next time, and is no error: the accounts are deleted already.
    $limit = (Get-Date).AddYears(-1).ToString('yyyy-MM-dd_HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    foreach ($file in @(Get-ChildItem -LiteralPath $Folder -Filter '*.json' -File -ErrorAction Ignore)) {
        if ($file.Name -match '^(20\d\d-\d\d-\d\d_\d{6})_.+\.json$' -and [string]::CompareOrdinal($Matches[1], $limit) -lt 0) {
            Remove-Item -LiteralPath $file.FullName -ErrorAction Ignore
        }
    }
}

function Test-UserNotFound($Exception) {
    # Whether AD said it has no such object (the module's ADIdentityNotFoundException, or its text in English).
    $Exception.GetType().Name -eq 'ADIdentityNotFoundException' -or "$($Exception.Message)" -match '^Cannot find an object with identity'
}

function Remove-UserFromAD([string]$DistinguishedName, [string]$Server, [string]$Folder) {
    # On a search runspace: the account read again on $Server and refused again there for what Read-UserRemoval would
    # have skipped, whatever its row said; its record saved (Save-UserRemovalRecord), or nothing is deleted; then
    # deleted. When AD refuses it for the objects it holds, those are removed, each with what it holds, then the
    # account. Then looked for on $Server by its objectGUID. Without $Self (not passed to this runspace), it can't say
    # which account is its own: refused, rather than deleted. Children: how many objects it held. Record: the record's
    # path. Unconfirmed: why $Server couldn't say it's gone (no answer, or it still finds it), when it couldn't.
    if (-not $script:Self) { throw (Tr 'impossible de savoir quel compte ouvre Repère, non supprimé') }
    $user = Get-ADUser -Server $Server -Identity $DistinguishedName -Properties * -ErrorAction Stop
    $why = Get-UserRemovalRefusal $user (Get-DomainOfDN $DistinguishedName)
    if ($why) { throw ((Tr '{0}, non supprimé') -f $why) }
    $record = try { Save-UserRemovalRecord $user $Server $Folder } catch { throw ((Tr 'fiche non enregistrée, non supprimé : {0}') -f $_.Exception.Message) }
    $children = 0
    try {
        try { Remove-ADUser -Server $Server -Identity $DistinguishedName -Confirm:$false -ErrorAction Stop }
        catch {
            if (-not (Test-GroupRefusal $_.Exception $script:UserNotLeaf)) { throw }
            $held = @(Get-ADObject -Server $Server -Filter * -SearchBase $DistinguishedName -SearchScope OneLevel -ErrorAction Stop)
            $gone = 0
            foreach ($child in $held) {
                try { Remove-ADObject -Server $Server -Identity $child.DistinguishedName -Recursive -Confirm:$false -ErrorAction Stop }
                catch {
                    # The objects removed before it stay removed: said, or the report would read as if nothing changed.
                    $text = if ($gone -eq 1) { Tr "impossible de supprimer l'objet {0} qu'il contient, non supprimé (1 objet enfant déjà supprimé) : {1}" }
                            elseif ($gone) { Tr "impossible de supprimer l'objet {0} qu'il contient, non supprimé ({2} objets enfants déjà supprimés) : {1}" }
                            else { Tr "impossible de supprimer l'objet {0} qu'il contient, non supprimé : {1}" }
                    throw ($text -f $child.Name, $_.Exception.Message, $gone)
                }
                $gone++
            }
            $children = $held.Count
            Remove-ADUser -Server $Server -Identity $DistinguishedName -Confirm:$false -ErrorAction Stop
        }
    }
    catch {
        # Not deleted: no record of a delete that wasn't made.
        Remove-Item -LiteralPath $record -ErrorAction Ignore
        throw
    }
    $unconfirmed = $null
    try {
        # Still found after a delete that returned without error: unconfirmed, not failed. When $Server is only the
        # domain's name (Get-UserServer's fallback), the lookup can reach a DC the delete hasn't replicated to yet.
        if (Get-ADObject -Server $Server -Identity ([string](Get-ADEntryValue $user 'ObjectGUID')) -ErrorAction Stop) {
            $unconfirmed = (Tr 'supprimé, mais {0} ne le confirme pas : {1}') -f $Server, (Tr 'toujours trouvé')
        }
    }
    catch {
        if (-not (Test-UserNotFound $_.Exception)) { $unconfirmed = (Tr 'supprimé, mais {0} ne le confirme pas : {1}') -f $Server, (ConvertTo-FrenchError $_.Exception.Message) }
    }
    @{ Children = $children; Record = $record; Unconfirmed = $unconfirmed }
}

function Invoke-UserRemoval($Rows, [string]$Folder) {
    # On a search runspace (Start-ADWrite): each account deleted on the DC its Propriétés read from (Invoke-UserChange),
    # one that fails not stopping the others. Each one's outcome as it goes (Add-WriteProgress, by index): Problem
    # ($null when deleted), Children, Record, Unconfirmed. Then the old records go (Remove-OldUserRemovalRecord).
    $Rows = @($Rows)
    for ($i = 0; $i -lt $Rows.Count; $i++) {
        $row = $Rows[$i]
        $result = try {
            $done = @{}
            $null = Invoke-UserChange $row.Domain { param($at) $done.Result = Remove-UserFromAD $row.DistinguishedName $at $Folder }
            @{ Problem = $null; Children = $done.Result.Children; Record = $done.Result.Record; Unconfirmed = $done.Result.Unconfirmed }
        }
        catch { @{ Problem = $_.Exception.Message } }
        Add-WriteProgress $i $result
    }
    Remove-OldUserRemovalRecord $Folder
}

function Get-UserRemovalReadFunction {
    # What Read-UserRemoval needs on its runspace besides Invoke-UserChange's (Get-ADWriteFunction).
    'Read-UserRemoval', 'Get-UserRemovalRefusal', 'Get-UserRemovalPrivilege', 'Get-UserRemovalChangeTime', 'Get-UserRemovalDNName', 'Get-UserRemovalFact',
    'Get-UserRecovery', 'Get-ADEntryValue', 'Test-SelfAccount', 'Get-DomainOfDN'
}

function Start-UserRemoval($Rows, [System.Windows.Window]$Owner, $Detail) {
    # Supprimer de l'AD…: the read before the confirmation in the background (Read-UserRemoval), the window usable
    # meanwhile, then Show-UserRemovalConfirmation. One at a time for the same accounts: another Supprimer of them
    # while it reads is ignored (Start-WindowRead). An account already being deleted is left out. $Owner, $Detail: the
    # Propriétés it was asked from, if any, whose pointer says it reads.
    $Rows = @($Rows | Where-Object { $_ -and -not (Test-ADWriteBusy (Get-UserWriteKey 'Remove' $_)) })
    if (-not $Rows.Count) { return }
    Start-WindowRead -Kind 'UserRemoval' -Target (Get-WindowReadTarget $Rows) -Owner $Owner -Command 'Read-UserRemoval' -Arguments @(, @(ConvertTo-WriteUser $Rows)) `
        -Functions (@(Get-UserRemovalReadFunction) + @(Get-ADWriteFunction)) -Variables @{ Self = $script:Self; DomainCache = $script:DomainCache.Clone(); WriteProgress = $null } `
        -Timeout (Get-ReadTimeout (2 * $Rows.Count)) -Context @{ Rows = $Rows; Owner = $Owner; Detail = $Detail } -OnDone {
        param($context, $read, $problem)
        Show-UserRemovalConfirmation $context $read $problem
    }
}

function Get-UserRemovalOwner($Detail, [System.Windows.Window]$Owner) {
    # The window what it says opens over: the Propriétés it was asked from while open, else the main one ($null).
    if ($Detail) { Get-DetailOwner $Detail } else { $Owner }
}

function Get-UserRemovalSkipText([string[]]$Skipped) {
    # Those left out (« login (why) »), for a dialog, which grows with its text: Shown, for its sentence, the first 15
    # and how many others, as Format-ComputerList, so a long list can't push its buttons off the screen; Details, all of
    # them a line each, when some aren't shown. 16 are all shown: never « et 1 autres ».
    $Skipped = @($Skipped)
    if ($Skipped.Count -le 16) { return @{ Shown = $Skipped -join ', '; Details = $null } }
    $shown = (@($Skipped | Select-Object -First 15) -join ', ') + ' ' + ((Tr 'et {0} autres') -f ($Skipped.Count - 15))
    @{ Shown = $shown; Details = $Skipped -join "`n" }
}

function Show-UserRemovalConfirmation($Context, $Read, [string]$Problem) {
    # The confirmation, where the technician decides: each account named, whether the forest gets it back, the counts of
    # what to weigh, where its record goes, those left out and why; and in its details, each account's facts, those
    # with something to weigh first, then all those left out when the message names only some (Get-UserRemovalSkipText).
    # Annuler is the default; above $TypeToConfirmAbove accounts, their number is typed. When every account is left out,
    # it says so, the full list in its details when long, and nothing else happens.
    $title = Tr "Supprimer de l'AD"
    $owner = Get-UserRemovalOwner $Context.Detail $Context.Owner
    if ($Problem -or -not $Read) {
        $reason = if ($Problem) { $Problem } else { Tr 'AD n''a rien renvoyé' }
        Show-ActionReport @($Context.Rows | ForEach-Object { (Tr '✖ {0} : {1}') -f $_.Login, $reason }) $title -Owner $owner
        return
    }
    $allowed = [System.Collections.Generic.List[object]]::new()
    $facts = [System.Collections.Generic.List[object]]::new()
    $skipped = [System.Collections.Generic.List[string]]::new()
    foreach ($answer in @($Read.Users)) {
        if ($answer.Skip) { $skipped.Add($answer.Skip) }
        else {
            $allowed.Add($Context.Rows[$answer.Index])
            $facts.Add($answer.Fact)
        }
    }
    $skip = Get-UserRemovalSkipText $skipped
    if (-not $allowed.Count) {
        Show-Dialog -Title $title -Icon 'trash' -Tone 'warn' -Heading ((Tr '{0} : rien à faire') -f $title) -Owner $owner `
            -Message ((Tr 'Repère ne supprime pas ces comptes : {0}.') -f $skip.Shown) -Details $skip.Details
        return
    }
    $names = @($allowed | ForEach-Object { $_.Name })
    $heading = if ($names.Count -eq 1) { (Tr "Supprimer {0} de l'AD ?") -f $names[0] } else { (Tr "Supprimer {0} utilisateurs de l'AD ?") -f $names.Count }
    $parts = @(
        Get-UserRecoveryText $Read.Recoveries
        if ($facts.Count -gt 1) { Get-UserRemovalSummary $facts }
        (Tr 'Avant chaque suppression, Repère enregistre la fiche du compte (SID, groupes, responsable, dossiers) dans {0}. Les fiches de plus d''un an sont effacées.') -f $script:UserRemovalFolder
        if ($skipped.Count) { (Tr 'Laissés de côté : {0}.') -f $skip.Shown }
    ) | Where-Object { $_ }
    $ordered = @($facts | Where-Object { @($_.Flags).Count }) + @($facts | Where-Object { -not @($_.Flags).Count })
    $details = (@($ordered | ForEach-Object { Format-UserRemovalFact $_ }) -join "`n`n") + "`n`n" + (Tr "La dernière connexion vient de lastLogonTimestamp, qui peut avoir jusqu'à 14 jours de retard.")
    if ($skip.Details) { $details += "`n`n" + ((Tr 'Laissés de côté ({0}) :') -f $skipped.Count) + "`n" + $skip.Details }
    $label = if ($facts.Count -eq 1) { Tr 'Ce que ce compte emporte ou laisse derrière lui' } else { Tr 'Ce que chaque compte emporte ou laisse derrière lui' }
    $typed = if ($allowed.Count -gt $script:TypeToConfirmAbove) { [string]$allowed.Count }
    Show-Dialog -Title $title -Heading $heading -Names $(if ($names.Count -gt 1) { $names }) -Message ($parts -join "`n`n") -Icon 'trash' -Tone 'danger' `
        -Details $details -DetailsLabel $label -OkText (Tr 'Supprimer') -CancelIsDefault -TypeToConfirm $typed -Owner $owner `
        -State @{ Rows = @($allowed); Detail = $Context.Detail; Owner = $Context.Owner } -OnOk {
        param($state)
        Start-UserRemovalWrite $state.Rows $state.Detail $state.Owner
    }
}

function Start-UserRemovalWrite($Rows, $Detail, [System.Windows.Window]$Owner) {
    # The confirmed delete, in the background (Invoke-UserRemoval, Start-ADWrite): the window usable meanwhile, the bar
    # at its bottom saying it's under way. Then Complete-UserRemoval.
    $Rows = @($Rows | Where-Object { -not (Test-ADWriteBusy (Get-UserWriteKey 'Remove' $_)) })
    if (-not $Rows.Count) { return }
    $title = Tr "Supprimer de l'AD"
    $keys = @($Rows | ForEach-Object { Get-UserWriteKey 'Remove' $_ })
    $notice = '{0} {1}' -f $title, ($keys -join ' ')
    $window = Get-UserRemovalOwner $Detail $Owner
    $functions = 'Remove-UserFromAD', 'Get-UserRemovalRefusal', 'Save-UserRemovalRecord', 'Remove-OldUserRemovalRecord', 'Test-UserNotFound', 'Get-ADEntryValue', 'Test-SelfAccount', 'Get-DomainOfDN', 'Test-GroupRefusal'
    $started = Start-ADWrite -Keys $keys -Command 'Invoke-UserRemoval' -Arguments @(@(ConvertTo-WriteUser $Rows), $script:UserRemovalFolder) -Functions $functions `
        -Count $Rows.Count -Window $window -Variables @{ Self = $script:Self; UserNotLeaf = $script:UserNotLeaf } `
        -Context @{ Rows = $Rows; Title = $title; Notice = $notice; Detail = $Detail; Owner = $Owner } -OnDone {
        param($write, $outcome)
        Complete-UserRemoval $write $outcome
    }
    $who = if ($Rows.Count -eq 1) { $Rows[0].Login } else { (Tr '{0} utilisateurs') -f $Rows.Count }
    if ($started) { Show-ActionNotice $title ((Tr '{0} : en cours…') -f $who) -Persist -Owner $notice }
}

function Complete-UserRemoval($Write, $Outcome) {
    # Start-UserRemovalWrite's delete: the rows of the accounts gone leave the page and their Propriétés close; a line
    # each in the report: deleted (with the objects it held), not deleted and why, or perhaps (the DC didn't answer in
    # time, or couldn't say it's gone: its row stays).
    $removed = [System.Collections.Generic.List[object]]::new()
    $report = for ($i = 0; $i -lt $Write.Rows.Count; $i++) {
        $row = $Write.Rows[$i]
        $answer = Get-WriteAnswer $Outcome $i
        if ($answer.Problem -or $answer.Unsure) { Get-WriteLine $row.Login $answer $Outcome.Timeout; continue }
        if ($answer.Value.Unconfirmed) { (Tr '⚠ {0} : {1}') -f $row.Login, $answer.Value.Unconfirmed; continue }
        $removed.Add($row)
        $children = [int]$answer.Value.Children
        if ($children -eq 1) { (Tr '✔ {0} (avec 1 objet enfant)') -f $row.Login }
        elseif ($children -gt 1) { (Tr '✔ {0} (avec {1} objets enfants)') -f $row.Login, $children }
        else { "✔ $($row.Login)" }
    }
    Remove-UserPageRow $removed
    foreach ($row in $removed) {
        $open = $script:DetailWindows[(Get-DetailWindowKey 'user_detail' $row)]
        if ($open) { $open.Close() }
    }
    Hide-ActionNotice -Owner $Write.Notice
    Show-ActionReport @($report) $Write.Title -Owner (Get-UserRemovalOwner $Write.Detail $Write.Owner) -Many (Tr '✔ {0} utilisateurs') -Outcome (Tr 'Supprimé de l''AD'), (Tr 'Supprimés de l''AD')
}

function Remove-UserPageRow($Rows) {
    # The rows of accounts deleted leave the page, found by DN and domain (a search since may have replaced the row
    # deleted from), and a search under way won't bring them back (Complete-PageSearch leaves out its Removed).
    $page = $script:UserPage
    if (-not @($Rows).Count) { return }
    $search = $page['Search']
    if ($search -and -not $search['Removed']) { $search.Removed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase) }
    foreach ($row in @($Rows)) {
        if ($search) { $null = $search.Removed.Add("$($row.Domain)|$($row.DistinguishedName)") }
        if (-not $page['Rows']) { continue }
        foreach ($shown in @($page.Rows | Where-Object { $_.DistinguishedName -eq $row.DistinguishedName -and $_.Domain -eq $row.Domain })) { $null = $page.Rows.Remove($shown) }
    }
    if ($page['Rows']) {
        Update-PageFilter $page
        Update-UserAction
    }
}

function Invoke-UserRemove {
    # Supprimer de l'AD… from the page: the users selected, held first (piped as it comes, the list would go through as
    # one object).
    $selected = Get-PageSelection $script:UserPage
    if (@($selected).Count) { Start-UserRemoval $selected }
}

function Invoke-UserDetailRemove($State) {
    # Supprimer de l'AD… from a user's Propriétés: its account, the confirmation and the report over this window.
    Start-UserRemoval @($State.Row) $State.Window $State
}

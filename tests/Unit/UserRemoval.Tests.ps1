# Supprimer de l'AD for users (UserRemoval.ps1), without the window: the accounts Repère never deletes, what the
# confirmation says of each account and of the forest's Recycle Bin, the read done before it on the DC the delete goes
# to, and the delete itself on the fake AD: the account read again there, its record saved first, the objects it holds
# removed when AD refuses it for them, then looked for. The window's side (the menu, Suppr, the dialog) is tested by
# Test-RepereUI.ps1's UserRemoval session.
#   In the fake AD, Julie Bertrand has a mailbox, is synced to Entra ID and holds her ActiveSync devices; Luc Lefebvre
#   is protected from accidental deletion; Hugo Tremblay has adminCount = 1; the user may not change Nathalie Lévy
#   (DenyWrite), everyone's manager.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $env:REPERE_FAKEAD_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-user-removal-tests-$PID.log"

    # Test-SelfAccount is the main script's: the function alone, from its source.
    $main = Get-RepereScriptAst $script:RepereMainScript
    $definition = $main.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-SelfAccount' }, $true)
    . ([scriptblock]::Create($definition.Extent.Text))
    $script:TypeToConfirmAbove = 25

    function Set-SelfUser([string]$Login = 'jebertrand', [string]$Domain = 'DEMO.LOCAL') {
        # The account running Repère, as the main script reads it ($env:USERDNSDOMAIN is upper case).
        $script:Self = @{ Computer = @('SALLE-REU2'); ComputerDN = ''; ComputerDomain = 'demo.local'; User = $Login; UserDomain = $Domain }
    }

    function New-TestUser([string]$Login = 'test', [string]$Sid = 'S-1-5-21-1111-2222-3333-1500', [hashtable]$More = @{}) {
        # An account as Get-ADUser -Properties * gives it, with only what the test needs.
        $user = [ordered]@{ SamAccountName = $Login; DistinguishedName = "CN=$Login,OU=Utilisateurs,DC=demo,DC=local"; SID = $Sid; Name = $Login; userAccountControl = 0x200 }
        foreach ($key in $More.Keys) { $user[$key] = $More[$key] }
        [pscustomobject]$user
    }

    function Get-Logged([string]$Command) {
        @(Read-FakeADLog | Where-Object Command -eq $Command)
    }

    function Get-TestRow([string]$Login, [string]$Domain = 'demo.local') {
        # What a change on a search runspace gets of a row (ConvertTo-WriteUser).
        $user = Get-ADUser -Server $Domain -LDAPFilter "(sAMAccountName=$Login)"
        [pscustomobject]@{ Login = $Login; Domain = $Domain; DistinguishedName = [string]$user.DistinguishedName }
    }

    $script:Now = [datetime]'2026-12-02T10:00:00'
}

AfterAll {
    Clear-FakeADLog
    $env:REPERE_FAKEAD_LOG = $null
    $env:REPERE_FAKEAD_UNREACHABLE = $null
    $env:REPERE_FAKEAD_RECYCLE_BIN = $null
    $script:WriteProgress = $null
    Import-RepereFakeAD
}

Describe 'Get-UserRemovalRefusal: the accounts that are nobody''s to offboard' {
    BeforeAll { Set-SelfUser }

    It 'Refuses the account running Repère, whatever the case of its domain' {
        Get-UserRemovalRefusal (New-TestUser 'jebertrand') 'demo.local' | Should -Be 'votre compte'
    }

    It 'Leaves the same login of another domain alone' {
        Get-UserRemovalRefusal (New-TestUser 'jebertrand') 'nord.demo.local' | Should -BeNullOrEmpty
    }

    It 'Refuses a built-in account: RID <Rid>, under 1000, which the domain itself won''t delete ([MS-SAMR] SamrDeleteUser)' -TestCases @(
        @{ Rid = 500 }, @{ Rid = 501 }, @{ Rid = 502 }, @{ Rid = 503 }, @{ Rid = 504 }, @{ Rid = 999 }) {
        param($Rid)
        Get-UserRemovalRefusal (New-TestUser 'compte' "S-1-5-21-1111-2222-3333-$Rid") 'demo.local' | Should -Be 'compte intégré du domaine'
    }

    It 'Refuses a read-only DC''s krbtgt account, whose RID is over 1000' {
        Get-UserRemovalRefusal (New-TestUser 'krbtgt_31337' 'S-1-5-21-1111-2222-3333-1602' @{ 'msDS-SecondaryKrbTgtNumber' = 31337 }) 'demo.local' | Should -Be 'compte intégré du domaine'
        Get-UserRemovalRefusal (New-TestUser 'krbtgt_31337' 'S-1-5-21-1111-2222-3333-1602') 'demo.local' | Should -Be 'compte intégré du domaine'
    }

    It 'Refuses a trust account (userAccountControl 0x800)' {
        Get-UserRemovalRefusal (New-TestUser 'NORD$' 'S-1-5-21-1111-2222-3333-1103' @{ userAccountControl = 0x820 }) 'demo.local' | Should -Be "compte d'approbation entre domaines"
    }

    It 'Refuses an account protected from accidental deletion, never removing the protection' {
        Get-UserRemovalRefusal (New-TestUser 'llefebvre' -More @{ ProtectedFromAccidentalDeletion = $true }) 'demo.local' | Should -Be 'protégé contre la suppression accidentelle'
    }

    It 'Refuses nothing else: an enabled, privileged account with a mailbox is the technician''s call' {
        $user = New-TestUser 'admin.paul' -More @{ Enabled = $true; adminCount = 1; msExchRecipientTypeDetails = 1; ProtectedFromAccidentalDeletion = $false }
        Get-UserRemovalRefusal $user 'demo.local' | Should -BeNullOrEmpty
    }
}

Describe 'Get-UserRemovalFact and Format-UserRemovalFact: what the confirmation says of each account' {
    It 'Calls out an enabled account, with its last sign-in' {
        $fact = Get-UserRemovalFact (New-TestUser -More @{ Enabled = $true; LastLogonDate = [datetime]'2026-11-30T08:30:00' }) @() @() $script:Now
        $fact.Flags | Should -Contain 'Enabled'
        Format-UserRemovalFact $fact | Should -Match '⚠ Encore actif, dernière connexion le 2026-11-30'
    }

    It 'Says since when a disabled account is, from when userAccountControl last changed (msDS-ReplAttributeMetaData, NULs stripped)' {
        $meta = "<DS_REPL_ATTR_META_DATA>`n`t<pszAttributeName>userAccountControl</pszAttributeName>`n`t<ftimeLastOriginatingChange>2026-05-26T20:45:00Z</ftimeLastOriginatingChange>`n</DS_REPL_ATTR_META_DATA>`n`0"
        $fact = Get-UserRemovalFact (New-TestUser -More @{ Enabled = $false; 'msDS-ReplAttributeMetaData' = @($meta) }) @() @() $script:Now
        $fact.Flags | Should -Not -Contain 'Enabled'
        $fact.StateChanged.ToUniversalTime() | Should -Be ([datetime]'2026-05-26T20:45:00')
        Format-UserRemovalFact $fact | Should -Match "· Désactivé \(état changé le 2026-05-2\d\), jamais connecté"
    }

    It 'Names the protected groups it belongs to, from tokenGroups (nested ones included)' {
        $tokens = 'S-1-5-21-1111-2222-3333-513', 'S-1-5-21-1111-2222-3333-512', 'S-1-5-32-551', 'S-1-5-21-1111-2222-3333-1110'
        $fact = Get-UserRemovalFact (New-TestUser) $tokens @() $script:Now
        $fact.Privileged | Should -Be @('Admins du domaine', 'Opérateurs de sauvegarde')
        $fact.Flags | Should -Contain 'Privileged'
        Format-UserRemovalFact $fact | Should -Match '⚠ Membre de Admins du domaine, Opérateurs de sauvegarde'
    }

    It 'Names DnsAdmins, by the SID it has in the domain, and the domain controllers'' groups' {
        $dns = 'S-1-5-21-1111-2222-3333-1101'
        $fact = Get-UserRemovalFact (New-TestUser) @('S-1-5-21-1111-2222-3333-513', $dns, 'S-1-5-21-1111-2222-3333-516') @() $script:Now $dns
        $fact.Privileged | Should -Be @('DnsAdmins', 'Contrôleurs de domaine')
        $fact.Flags | Should -Contain 'Privileged'
        # AD doesn't protect DnsAdmins: adminCount = 1 then comes from another group, once.
        $text = Format-UserRemovalFact (Get-UserRemovalFact (New-TestUser -More @{ adminCount = 1 }) @($dns) @() $script:Now $dns)
        $text | Should -Match '⚠ Membre de DnsAdmins'
        $text | Should -Match '⚠ A été dans un groupe protégé'
    }

    It 'Says an account with adminCount = 1 and no protected group once was in one, which AD doesn''t clear' {
        $fact = Get-UserRemovalFact (New-TestUser -More @{ adminCount = 1 }) @('S-1-5-21-1111-2222-3333-513') @() $script:Now
        $fact.WasPrivileged | Should -BeTrue
        $fact.Flags | Should -Contain 'Privileged'
        Format-UserRemovalFact $fact | Should -Match 'adminCount = 1'
    }

    It 'Doesn''t guess when tokenGroups couldn''t be read' {
        $fact = Get-UserRemovalFact (New-TestUser) $null @() $script:Now
        $fact.Privileged | Should -BeNullOrEmpty
        Format-UserRemovalFact $fact | Should -Match 'Groupes protégés non vérifiés'
    }

    It 'Says it when DnsAdmins couldn''t be looked up, and nothing of it when the domain has no such group' {
        $tokens = @('S-1-5-21-1111-2222-3333-513')
        Format-UserRemovalFact (Get-UserRemovalFact (New-TestUser) $tokens @() $script:Now $null) | Should -Match '· Appartenance à DnsAdmins non vérifiée'
        Format-UserRemovalFact (Get-UserRemovalFact (New-TestUser) $tokens @() $script:Now '') | Should -Not -Match 'DnsAdmins'
        # With tokenGroups unread too, no group was checked: said once.
        $text = Format-UserRemovalFact (Get-UserRemovalFact (New-TestUser) $null @() $script:Now $null)
        $text | Should -Match 'Groupes protégés non vérifiés'
        $text | Should -Not -Match 'DnsAdmins'
    }

    It 'Says adminCount = 1 as it is when tokenGroups couldn''t be read: in a protected group or once in one, never the past' {
        $fact = Get-UserRemovalFact (New-TestUser -More @{ adminCount = 1 }) $null @() $script:Now
        $fact.WasPrivileged | Should -BeFalse
        $fact.Flags | Should -Contain 'Privileged'
        $text = Format-UserRemovalFact $fact
        $text | Should -Match '⚠ Groupes protégés non vérifiés \(tokenGroups refusé\), adminCount = 1'
        $text | Should -Not -Match 'A été dans un groupe protégé'
    }

    It 'Tells an Exchange mailbox (<Type>) from one in Exchange Online, and a mail user from neither' -TestCases @(
        @{ Type = 1; Mailbox = 'Exchange' }, @{ Type = 4; Mailbox = 'Exchange' }, @{ Type = 2147483648; Mailbox = 'Online' },
        @{ Type = 34359738368; Mailbox = 'Online' }, @{ Type = 128; Mailbox = $null }) {
        param($Type, $Mailbox)
        (Get-UserRemovalFact (New-TestUser -More @{ msExchRecipientTypeDetails = [int64]$Type }) @() @() $script:Now).Mailbox | Should -Be $Mailbox
    }

    It 'Names the reports who lose their manager, a DN''s escaped comma kept in the name' {
        $reports = 'CN=Durand\, Marc,OU=Utilisateurs,DC=demo,DC=local', 'CN=Sophie Rey,OU=Utilisateurs,DC=demo,DC=local'
        $fact = Get-UserRemovalFact (New-TestUser -More @{ directReports = $reports }) @() @() $script:Now
        $fact.Reports | Should -Be @('Durand, Marc', 'Sophie Rey')
        Format-UserRemovalFact $fact | Should -Match '⚠ 2 subordonnés perdent leur responsable : Durand, Marc, Sophie Rey'
    }

    It 'Says what goes with it and what stays behind' {
        $children = @([pscustomobject]@{ Name = 'ExchangeActiveSyncDevices'; ObjectClass = 'msExchActiveSyncDevices' })
        $user = New-TestUser -More @{ HomeDirectory = '\\fichiers\home$\test'; ProfilePath = '\\fichiers\profils$\test'; MemberOf = @('CN=GG-VPN,OU=Groupes,DC=demo,DC=local'); AccountExpirationDate = [datetime]'2026-11-01' }
        $text = Format-UserRemovalFact (Get-UserRemovalFact $user @() $children $script:Now)
        $text | Should -Match 'Supprimés avec lui : ExchangeActiveSyncDevices \(msExchActiveSyncDevices\)'
        $text | Should -Match 'Restent en place : dossier de base \\\\fichiers\\home\$\\test ; profil itinérant \\\\fichiers\\profils\$\\test'
        $text | Should -Match 'Membre de 1 groupe'
        # By its last day, as Propriétés says it: the day before AccountExpirationDate.
        $text | Should -Match 'Expiré depuis le 2026-10-31'
    }

    It 'Reads it all from the fake AD as Get-ADUser -Properties * gives it: Julie Bertrand' {
        Import-RepereFakeAD
        $dn = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        $user = Get-ADUser -Server demo.local -Identity $dn -Properties *, 'msDS-ReplAttributeMetaData'
        $children = @(Get-ADObject -Server demo.local -Filter * -SearchBase $dn -SearchScope OneLevel)
        $fact = Get-UserRemovalFact $user @() $children $script:Now
        $fact.Flags | Should -Be @('Enabled', 'Mailbox', 'Synced')
        $fact.Login | Should -Be 'jbertrand'
        $fact.Domain | Should -Be 'demo.local'
        $fact.Place | Should -Be 'Utilisateurs'
        $fact.Groups | Should -Be 2
        $fact.Children | Should -Be @('ExchangeActiveSyncDevices (msExchActiveSyncDevices)')
    }
}

Describe 'Get-UserRemovalSummary: the counts above a confirmation of several accounts' {
    It 'Counts each warning, singular and plural' {
        $facts = @(@{ Flags = @('Enabled', 'Mailbox') }, @{ Flags = @('Enabled', 'Reports') }, @{ Flags = @() })
        Get-UserRemovalSummary $facts | Should -Be 'À vérifier : 2 encore actifs, 1 avec une boîte aux lettres, 1 avec des subordonnés.'
    }

    It 'Says nothing when there''s nothing to check' {
        Get-UserRemovalSummary @(@{ Flags = @() }, @{ Flags = @() }) | Should -BeNullOrEmpty
    }
}

Describe 'Get-UserRemovalSkipText: a long list of those left out keeps the dialog on screen' {
    BeforeAll {
        function Show-Dialog {
            param([string]$Title, [string]$Heading, [string[]]$Names, [string]$Message, [string]$Icon, [string]$Tone, [string]$Details, [string]$DetailsLabel,
                  [string]$OkText, [switch]$CancelIsDefault, [string]$TypeToConfirm, $Owner, [hashtable]$State, [scriptblock]$OnOk)
            $script:Dialog = @{ Heading = $Heading; Message = $Message; Details = $Details }
        }
        $script:Skips = @(1..40 | ForEach-Object { 'compte{0:00} (votre compte)' -f $_ })
        $script:SkipRows = @(0..40 | ForEach-Object { [pscustomobject]@{ Login = "compte$_"; Name = "Compte $_"; Domain = 'demo.local' } })
        function Get-SkipRead([int]$Allowed) {
            # Read-UserRemoval's answer: the 40 left out, then $Allowed accounts it would delete.
            $users = @(for ($i = 0; $i -lt 40; $i++) { @{ Index = $i; Skip = $script:Skips[$i]; Fact = $null } })
            $users += @(for ($i = 40; $i -lt 40 + $Allowed; $i++) { @{ Index = $i; Skip = $null; Fact = Get-UserRemovalFact (New-TestUser "ok$i") @() @() $script:Now } })
            @{ Users = $users; Recoveries = @(@{ Forest = 'a'; RecycleBin = $true; Days = 180; Domains = @('demo.local'); Problem = $null }) }
        }
    }

    It 'Names the first 15 and counts the others, all of them a line each for the details' {
        $skip = Get-UserRemovalSkipText $script:Skips
        $skip.Shown | Should -Be ((@($script:Skips[0..14]) -join ', ') + ' et 25 autres')
        @($skip.Details -split "`n") | Should -Be $script:Skips
    }

    It 'Names all of 16 rather than « et 1 autres », with no details' {
        $skip = Get-UserRemovalSkipText @($script:Skips[0..15])
        $skip.Shown | Should -Be (@($script:Skips[0..15]) -join ', ')
        $skip.Details | Should -BeNullOrEmpty
    }

    It 'Cuts the list in the confirmation, and gives all of them after the accounts'' facts' {
        Show-UserRemovalConfirmation @{ Rows = $script:SkipRows; Owner = $null; Detail = $null } (Get-SkipRead 1) $null
        $script:Dialog.Message | Should -Match ([regex]::Escape('Laissés de côté : compte01 (votre compte), ') + '.*' + [regex]::Escape('compte15 (votre compte) et 25 autres.'))
        $script:Dialog.Message | Should -Not -Match 'compte16'
        $script:Dialog.Details | Should -Match ("`nLaissés de côté \(40\) :`n" + [regex]::Escape($script:Skips -join "`n") + '$')
    }

    It 'Cuts it too when every account is left out, all of them in the details' {
        Show-UserRemovalConfirmation @{ Rows = $script:SkipRows; Owner = $null; Detail = $null } (Get-SkipRead 0) $null
        $script:Dialog.Heading | Should -Be "Supprimer de l'AD : rien à faire"
        $script:Dialog.Message | Should -BeLike 'Repère ne supprime pas ces comptes : compte01 (votre compte), *, compte15 (votre compte) et 25 autres.'
        $script:Dialog.Message | Should -Not -Match 'compte16'
        $script:Dialog.Details | Should -Be ($script:Skips -join "`n")
    }
}

Describe 'Get-UserRecovery and Get-UserRecoveryText: whether a deleted account comes back' {
    AfterEach {
        $env:REPERE_FAKEAD_RECYCLE_BIN = $null
        $env:REPERE_FAKEAD_UNREACHABLE = $null
        Import-RepereFakeAD
    }

    It 'Reads the Recycle Bin as on, for msDS-deletedObjectLifetime or else tombstoneLifetime days ([MS-ADTS] 3.1.1.1.5.1)' {
        $recovery = Get-UserRecovery 'dc1.demo.local'
        $recovery.RecycleBin | Should -BeTrue
        $recovery.Days | Should -Be 180
        $recovery.Forest | Should -Be 'CN=Configuration,DC=demo,DC=local'
        Get-UserRecoveryText @($recovery) | Should -Be 'Corbeille AD activée : un administrateur du domaine peut récupérer un compte supprimé pendant 180 jours, avec ses groupes et ses attributs.'
    }

    It 'Reads it as off, and says what a tombstone loses' {
        $env:REPERE_FAKEAD_RECYCLE_BIN = 'off'
        Import-RepereFakeAD
        $recovery = Get-UserRecovery 'dc1.demo.local'
        $recovery.RecycleBin | Should -BeFalse
        Get-UserRecoveryText @($recovery) | Should -Match '^Corbeille AD désactivée : un administrateur du domaine ne peut récupérer un compte supprimé que sans ses groupes'
    }

    It 'Reads it as off when only a DC''s NTDS Settings is in EnabledScopes, not the forest''s CN=Partitions' {
        Mock Get-ADOptionalFeature { [pscustomobject]@{ EnabledScopes = @('CN=NTDS Settings,CN=DC1,CN=Servers,CN=Siege,CN=Sites,CN=Configuration,DC=demo,DC=local') } }
        $recovery = Get-UserRecovery 'dc1.demo.local'
        $recovery.RecycleBin | Should -BeFalse
        $recovery.Days | Should -Be 180
    }

    It 'Falls back to 60 days when neither lifetime is set, uses msDS-deletedObjectLifetime when it is, and 2 days at least' {
        Mock Get-ADObject { [pscustomobject]@{ tombstoneLifetime = $null; 'msDS-deletedObjectLifetime' = $null } } -ParameterFilter { $Identity -like 'CN=Directory Service,*' }
        (Get-UserRecovery 'dc1.demo.local').Days | Should -Be 60
        Mock Get-ADObject { [pscustomobject]@{ tombstoneLifetime = 180; 'msDS-deletedObjectLifetime' = 365 } } -ParameterFilter { $Identity -like 'CN=Directory Service,*' }
        (Get-UserRecovery 'dc1.demo.local').Days | Should -Be 365
        Mock Get-ADObject { [pscustomobject]@{ tombstoneLifetime = 1; 'msDS-deletedObjectLifetime' = 0 } } -ParameterFilter { $Identity -like 'CN=Directory Service,*' }
        (Get-UserRecovery 'dc1.demo.local').Days | Should -Be 2
    }

    It 'Says it couldn''t tell, rather than promising, when the forest can''t be read' {
        $env:REPERE_FAKEAD_UNREACHABLE = 'demo.local'
        $recovery = Get-UserRecovery 'demo.local'
        $recovery.RecycleBin | Should -BeNullOrEmpty
        $recovery.Problem | Should -Not -BeNullOrEmpty
        Get-UserRecoveryText @($recovery) | Should -Match "^Repère n'a pas pu lire si la corbeille AD est activée"
    }

    It 'Says it per domain when the accounts are in forests that differ' {
        $text = Get-UserRecoveryText @(@{ Forest = 'a'; RecycleBin = $true; Days = 180; Domains = @('demo.local') }, @{ Forest = 'b'; RecycleBin = $false; Days = 60; Domains = @('autre.local') })
        @($text -split "`n") | Should -HaveCount 2
        $text | Should -Match '^demo\.local : Corbeille AD activée'
        $text | Should -Match "`nautre\.local : Corbeille AD désactivée"
    }
}

Describe 'Get-DomainRecovery: the forest of the computers to delete' {
    AfterEach { $env:REPERE_FAKEAD_RECYCLE_BIN = $null; Import-RepereFakeAD }

    It 'Says it once for the domains of a forest, and what a computer loses without the Recycle Bin' {
        $env:REPERE_FAKEAD_RECYCLE_BIN = 'off'
        Import-RepereFakeAD
        $recoveries = @(Get-DomainRecovery @('demo.local', 'nord.demo.local', 'demo.local'))
        $recoveries | Should -HaveCount 1
        $recoveries[0].Domains | Should -Be @('demo.local', 'nord.demo.local')
        Get-UserRecoveryText $recoveries -Computer | Should -BeExactly 'Corbeille AD désactivée : un administrateur du domaine ne peut récupérer un compte supprimé que sans ses groupes ni la plupart de ses attributs.'
        Get-UserRecoveryText $recoveries | Should -BeLike '*nom affiché, courriel*'
    }
}

Describe 'Read-UserRemoval: the confirmation''s read, on the DC each account is deleted on' {
    BeforeAll { Set-SelfUser }
    BeforeEach {
        Import-RepereFakeAD
        Clear-FakeADLog
        $script:DomainCache = @{}
    }

    It 'Reads each account on its domain''s PDC, skips those Repère never deletes, and reads the forest once' {
        $rows = @((Get-TestRow 'jbertrand'), (Get-TestRow 'llefebvre'), (Get-TestRow 'jebertrand'), (Get-TestRow 'nmoreau' 'nord.demo.local'))
        $read = Read-UserRemoval $rows
        @($read.Users | Where-Object Fact | ForEach-Object Index) | Should -Be @(0, 3)
        @($read.Users | Where-Object Skip | ForEach-Object Skip) | Should -Be @('llefebvre (protégé contre la suppression accidentelle)', 'jebertrand (votre compte)')
        ($read.Users | Where-Object Index -eq 0).Fact.Flags | Should -Contain 'Mailbox'
        @(Get-Logged 'Get-ADUser' | Where-Object Identity -eq $rows[0].DistinguishedName | ForEach-Object Server | Sort-Object -Unique) | Should -Be @('dc1.demo.local')
        @(Get-Logged 'Get-ADUser' | Where-Object Identity -eq $rows[3].DistinguishedName | ForEach-Object Server | Sort-Object -Unique) | Should -Be @('dc1.nord.demo.local')
        @($read.Recoveries) | Should -HaveCount 1
        @($read.Recoveries[0].Domains | Sort-Object) | Should -Be @('demo.local', 'nord.demo.local')
        Get-Logged 'Get-ADOptionalFeature' | Should -HaveCount 1
    }

    It 'Names DnsAdmins for its members, its SID read once per domain, and goes on without it' {
        $rows = @((Get-TestRow 'lperrin'), (Get-TestRow 'jbertrand'), (Get-TestRow 'nmoreau' 'nord.demo.local'))
        # The fake AD has no such group: added for this test.
        $store = [System.AppDomain]::CurrentDomain.GetData('Repere.FakeAD')
        $group = ($store.Groups | Where-Object Name -eq 'DL-Partage-Accueil').PSObject.Copy()
        $group.Name = $group.SamAccountName = 'DnsAdmins'
        $group.DistinguishedName = 'CN=DnsAdmins,CN=Users,DC=demo,DC=local'
        $group.SID = 'S-1-5-21-1111-2222-3333-1101'
        $group.Members = @($rows[0].DistinguishedName)
        $store.Groups = @($store.Groups) + $group
        $read = Read-UserRemoval $rows
        @($read.Users | ForEach-Object { $_.Fact.Privileged -join ',' }) | Should -Be @('DnsAdmins', '', '')
        @(Get-Logged 'Get-ADGroup' | ForEach-Object Server) | Should -Be @('dc1.demo.local', 'dc1.nord.demo.local')

        Mock Get-ADGroup { throw [System.Exception]::new('Access is denied') }
        $read = Read-UserRemoval $rows
        @($read.Users | Where-Object Fact) | Should -HaveCount 3
        Should -Invoke Get-ADGroup -Times 2 -Exactly
    }

    It 'Says DnsAdmins couldn''t be checked in a domain that doesn''t answer the lookup, and nothing in one without that group' {
        $rows = @((Get-TestRow 'lperrin'), (Get-TestRow 'jbertrand'), (Get-TestRow 'nmoreau' 'nord.demo.local'))
        Mock Get-ADGroup { throw [System.Exception]::new('Access is denied') } -ParameterFilter { $Server -eq 'dc1.demo.local' }
        Mock Get-ADGroup { } -ParameterFilter { $Server -eq 'dc1.nord.demo.local' }
        $texts = @((Read-UserRemoval $rows).Users | ForEach-Object { Format-UserRemovalFact $_.Fact })
        $texts | Should -HaveCount 3
        $texts[0] | Should -Match '· Appartenance à DnsAdmins non vérifiée'
        $texts[1] | Should -Match '· Appartenance à DnsAdmins non vérifiée'
        $texts[2] | Should -Not -Match 'DnsAdmins'
    }

    It 'Skips an account it can''t read, saying why: no informed decision without its facts' {
        $gone = [pscustomobject]@{ Login = 'parti'; Domain = 'demo.local'; DistinguishedName = 'CN=Parti,OU=Utilisateurs,DC=demo,DC=local' }
        $read = Read-UserRemoval @($gone, (Get-TestRow 'lperrin'))
        @($read.Users | Where-Object Skip)[0].Skip | Should -Match '^parti \(non lu : '
        @($read.Users | Where-Object Fact)[0].Index | Should -Be 1
    }

    It 'Still offers an account whose tokenGroups the DC refuses: its groups are said unread' {
        $read = Read-UserRemoval @(Get-TestRow 'svc-sauvegarde')
        $read.Users[0].Fact | Should -Not -BeNullOrEmpty
        $read.Users[0].Fact.Privileged | Should -BeNullOrEmpty
        $read.Users[0].Fact.PrivilegedUnknown | Should -BeTrue
    }
}

Describe 'Remove-UserFromAD: read again, recorded, deleted, then looked for' {
    BeforeAll {
        Set-SelfUser
        $script:UserNotLeaf = @{ Pattern = 'leaf object|objet feuille'; Code = 8213, 8332 }
    }
    BeforeEach {
        Import-RepereFakeAD
        Clear-FakeADLog
        $script:Folder = Join-Path $TestDrive "fiches-$([guid]::NewGuid())"
    }

    It 'Deletes a leaf account, its record saved first, and checks the DC no longer finds it' {
        $dn = 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local'
        Set-ADUser -Server dc1.demo.local -Identity $dn -Replace @{ mobile = '555 555-0199' }
        $result = Remove-UserFromAD $dn 'dc1.demo.local' $script:Folder
        $result.Children | Should -Be 0
        $result.Unconfirmed | Should -BeNullOrEmpty
        { Get-ADUser -Server demo.local -Identity $dn } | Should -Throw 'Cannot find an object*'
        $record = Get-Content -LiteralPath $result.Record -Raw | ConvertFrom-Json
        $record.SamAccountName | Should -Be 'lperrin'
        $record.SID | Should -Be 'S-1-5-21-1111-2222-3333-1310'
        $record.MemberOf | Should -Be @('CN=GG-Accueil,OU=Groupes,DC=demo,DC=local')
        $record.Manager | Should -Be 'CN=Nathalie Lévy,OU=Utilisateurs,DC=demo,DC=local'
        # What Propriétés edits, its phone numbers included.
        $record.OfficePhone | Should -Be '555 555-0176'
        $record.MobilePhone | Should -Be '555 555-0199'
        $record.Server | Should -Be 'dc1.demo.local'
        $record.DeletedBy | Should -Not -BeNullOrEmpty
        Split-Path $result.Record -Leaf | Should -Match '^\d{4}-\d{2}-\d{2}_\d{6}_lperrin_demo\.local\.json$'
        @(Read-FakeADLog | Where-Object Command -like 'Remove-*' | ForEach-Object Command) | Should -Be @('Remove-ADUser')
        @(Get-Logged 'Get-ADObject' | Where-Object Identity -eq "$($record.ObjectGUID)") | Should -HaveCount 1
    }

    It 'Removes the objects an account holds when AD refuses it for them, then the account' {
        $dn = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        $result = Remove-UserFromAD $dn 'dc1.demo.local' $script:Folder
        $result.Children | Should -Be 1
        @(Read-FakeADLog | Where-Object Command -like 'Remove-*' | ForEach-Object { "$($_.Command) $($_.Identity) $(if ($_.PSObject.Properties['Recursive']) { $_.Recursive })" }) | Should -Be @(
            "Remove-ADUser $dn ", "Remove-ADObject CN=ExchangeActiveSyncDevices,$dn True", "Remove-ADUser $dn ")
    }

    It 'Knows that refusal by its code in any language: 8332, as the DC sends it, as well as 8213' {
        $dn = 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        $script:Refused = $false
        Mock Remove-ADUser {
            if (-not $script:Refused) {
                $script:Refused = $true
                $failure = [System.InvalidOperationException]::new('Der Vorgang kann nicht ausgeführt werden, da untergeordnete Objekte vorhanden sind.')
                $failure | Add-Member ErrorCode 8332
                throw $failure
            }
        }
        # What the account holds, still read from the fake AD.
        $script:FakeADObject = Get-Command Get-ADObject -Module FakeAD
        Mock Get-ADObject { & $script:FakeADObject @PesterBoundParameters }
        Mock Get-ADObject { } -ParameterFilter { $Identity }
        (Remove-UserFromAD $dn 'dc1.demo.local' $script:Folder).Children | Should -Be 1
        Should -Invoke Remove-ADUser -Times 2 -Exactly
    }

    It 'Keeps the record when objects it holds were removed before one that couldn''t be: they stay removed' {
        Mock Get-ADObject {
            'A', 'B', 'C' | ForEach-Object { [pscustomobject]@{ Name = $_; DistinguishedName = "CN=$_,CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local" } }
        } -ParameterFilter { $SearchBase }
        Mock Remove-ADObject { if ($Identity -like 'CN=C,*') { throw [System.Exception]::new('Access is denied') } }
        { Remove-UserFromAD 'CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local' 'dc1.demo.local' $script:Folder } |
            Should -Throw "impossible de supprimer l'objet C qu'il contient, non supprimé : Access is denied"
        Should -Invoke Remove-ADObject -Times 3 -Exactly
        @(Get-ChildItem -LiteralPath $script:Folder) | Should -HaveCount 1
    }

    It 'Refuses again, on that DC, what Read-UserRemoval would have skipped, and removes nothing: <Login>' -TestCases @(
        @{ Login = 'jebertrand'; Name = 'Jean Bertrand'; Why = 'votre compte, non supprimé' },
        @{ Login = 'llefebvre'; Name = 'Luc Lefebvre'; Why = 'protégé contre la suppression accidentelle, non supprimé' }) {
        { Remove-UserFromAD "CN=$Name,OU=Utilisateurs,DC=demo,DC=local" 'dc1.demo.local' $script:Folder } | Should -Throw $Why
        @(Read-FakeADLog | Where-Object Command -like 'Remove-*') | Should -BeNullOrEmpty
        Test-Path -LiteralPath $script:Folder | Should -BeFalse
    }

    It 'Refuses everything when it can''t tell which account is its own (Self not passed to the runspace)' {
        $saved = $script:Self
        $script:Self = $null
        try { { Remove-UserFromAD 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local' 'dc1.demo.local' $script:Folder } | Should -Throw 'impossible de savoir quel compte ouvre Repère*' }
        finally { $script:Self = $saved }
        @(Read-FakeADLog | Where-Object Command -like 'Remove-*') | Should -BeNullOrEmpty
    }

    It 'Deletes nothing when the record can''t be saved' {
        $blocked = Join-Path $TestDrive 'un-fichier'
        Set-Content -LiteralPath $blocked -Value 'pas un dossier'
        { Remove-UserFromAD 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local' 'dc1.demo.local' $blocked } | Should -Throw 'fiche non enregistrée, non supprimé*'
        @(Read-FakeADLog | Where-Object Command -like 'Remove-*') | Should -BeNullOrEmpty
    }

    It 'Keeps the account''s addresses (proxyAddresses) in its record, each as text' {
        $user = New-TestUser 'adresses' -More @{ proxyAddresses = @('SMTP:adresses@demo.local', 'smtp:a@demo.local') }
        $record = Get-Content -LiteralPath (Save-UserRemovalRecord $user 'dc1.demo.local' $script:Folder) -Raw | ConvertFrom-Json
        $record.ProxyAddresses | Should -Be @('SMTP:adresses@demo.local', 'smtp:a@demo.local')
    }

    It 'Takes back the record of an account AD refused to delete (no right: Nathalie Lévy)' {
        { Remove-UserFromAD 'CN=Nathalie Lévy,OU=Utilisateurs,DC=demo,DC=local' 'dc1.demo.local' $script:Folder } | Should -Throw '*Insufficient access rights*'
        @(Get-ChildItem -LiteralPath $script:Folder -ErrorAction Ignore) | Should -BeNullOrEmpty
    }

    It 'Says the delete is unconfirmed, not failed, when the account is still found after a delete that returned without error' {
        # As when the server is only the domain's name, and the lookup reaches a DC the delete hasn't replicated to yet.
        Mock Remove-ADUser { }
        $result = Remove-UserFromAD 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local' 'demo.local' $script:Folder
        $result.Unconfirmed | Should -Be 'supprimé, mais demo.local ne le confirme pas : toujours trouvé'
        # Kept, as for any delete that may have been made.
        $result.Record | Should -Exist
    }

    It 'Says the delete is unconfirmed, not failed, when the DC stops answering after it' {
        Mock Get-ADObject { throw [System.Exception]::new('Unable to contact the server.') } -ParameterFilter { $Identity }
        $result = Remove-UserFromAD 'CN=Léa Perrin,OU=Utilisateurs,DC=demo,DC=local' 'dc1.demo.local' $script:Folder
        $result.Unconfirmed | Should -Match '^supprimé, mais dc1\.demo\.local ne le confirme pas'
    }
}

Describe 'Invoke-UserRemoval: each account in its domain, one failure not stopping the others' {
    BeforeAll { Set-SelfUser }
    BeforeEach {
        Import-RepereFakeAD
        Clear-FakeADLog
        $script:DomainCache = @{}
        $script:UserNotLeaf = @{ Pattern = 'leaf object|objet feuille'; Code = 8213, 8332 }
        $script:WriteProgress = [hashtable]::Synchronized(@{})
    }
    AfterEach { $script:WriteProgress = $null }

    It 'Deletes each on its domain''s PDC, and records how each went' {
        $rows = @((Get-TestRow 'nlevy'), (Get-TestRow 'lperrin'), (Get-TestRow 'pbertrand' 'nord.demo.local'))
        Invoke-UserRemoval $rows (Join-Path $TestDrive 'fiches')
        $script:WriteProgress[0].Problem | Should -Match 'Insufficient access rights'
        $script:WriteProgress[1].Problem | Should -BeNullOrEmpty
        $script:WriteProgress[1].Record | Should -Exist
        $script:WriteProgress[2].Problem | Should -BeNullOrEmpty
        @(Get-Logged 'Remove-ADUser' | ForEach-Object Server) | Should -Be @('dc1.demo.local', 'dc1.demo.local', 'dc1.nord.demo.local')
    }

    It 'Says how many objects are gone, and that the record is kept, when the account itself then can''t be deleted' {
        $folder = Join-Path $TestDrive 'fiches-partielles'
        $script:Tried = 0
        Mock Remove-ADUser {
            if (++$script:Tried -eq 1) { throw [System.Exception]::new('The directory service can perform the requested operation only on a leaf object') }
            throw [System.Exception]::new('Access is denied')
        }
        Invoke-UserRemoval @((Get-TestRow 'jbertrand'), (Get-TestRow 'lperrin')) $folder
        $script:WriteProgress[0].Problem | Should -BeExactly 'Access is denied (1 objet enfant déjà supprimé, fiche conservée)'
        # Counted for each account: nothing of this one is gone, its record neither kept nor said to be.
        $script:WriteProgress[1].Problem | Should -BeExactly 'Access is denied'
        @(Get-ChildItem -LiteralPath $folder).Name | Should -BeLike '*_jbertrand_demo.local.json'
    }

    It 'Still tries another DC when the first stops answering before the last delete, and says what the first removed if that fails too' {
        $folder = Join-Path $TestDrive 'fiches-dc'
        $script:Tried = 0
        Mock Remove-ADUser {
            if (++$script:Tried -eq 1) { throw [System.Exception]::new('The directory service can perform the requested operation only on a leaf object') }
            if ($Server -eq 'dc1.demo.local') { throw [System.Exception]::new('Unable to contact the server.') }
            throw [System.Exception]::new('Access is denied')
        }
        Invoke-UserRemoval @(Get-TestRow 'jbertrand') $folder
        Should -Invoke Remove-ADUser -Times 1 -Exactly -ParameterFilter { $Server -ne 'dc1.demo.local' }
        $script:WriteProgress[0].Problem | Should -BeExactly 'Access is denied (1 objet enfant déjà supprimé, fiche conservée)'
        # Why the PDC isn't used, as Propriétés' lockout card says it: the DC's own error alone.
        $script:DomainCache['demo.local'].PdcProblem | Should -BeExactly 'Unable to contact the server.'
        @(Get-ChildItem -LiteralPath $folder) | Should -Not -BeNullOrEmpty
    }

    It 'Then removes the records over a year old, and keeps the new one' {
        $folder = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'fiches-un-an')
        $old = Join-Path $folder '2020-01-31_120000_ancien_demo.local.json'
        Set-Content -LiteralPath $old -Value '{}'
        Invoke-UserRemoval @(Get-TestRow 'lperrin') $folder.FullName
        $script:WriteProgress[0].Problem | Should -BeNullOrEmpty
        $script:WriteProgress[0].Record | Should -Exist
        $old | Should -Not -Exist
    }
}

Describe 'Remove-OldUserRemovalRecord: the records are kept a year' {
    BeforeEach {
        $script:Records = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid()))).FullName
        function New-TestRecord([string]$Name) { Set-Content -LiteralPath (Join-Path $script:Records $Name) -Value '{}' }
        function Get-TestRecord { @(Get-ChildItem -LiteralPath $script:Records | ForEach-Object Name) }
        Mock Get-Date { [datetime]::new(2026, 12, 21, 14, 30, 0) }
    }

    It 'By the date in the name, to the second, not the file''s own' {
        New-TestRecord '2025-12-21_142959_avant_demo.local.json'
        New-TestRecord '2025-12-21_143000_juste_demo.local.json'
        New-TestRecord '2026-12-02_143005_srey_demo.local-2.json'
        # As a copy or a synced profile leaves them: an old record written today, a recent one that looks old.
        (Get-Item -LiteralPath (Join-Path $script:Records '2026-12-02_143005_srey_demo.local-2.json')).LastWriteTime = [datetime]::new(2020, 1, 1)
        Remove-OldUserRemovalRecord $script:Records
        Get-TestRecord | Should -Be @('2025-12-21_143000_juste_demo.local.json', '2026-12-02_143005_srey_demo.local-2.json')
    }

    It 'Leaves what isn''t one of its records, whatever its age: <Name>' -ForEach @(
        @{ Name = 'notes.json' }
        @{ Name = '2020-01-31_120000_ancien_demo.local.txt' }
        @{ Name = '2020-01-31_ancien.json' }
        @{ Name = 'copie de 2020-01-31_120000_ancien_demo.local.json' }
        # Another calendar's year, which reads as centuries ago: 0.16.1 wrote the date in Windows' region.
        @{ Name = '1448-07-02_120000_ancien_demo.local.json' }
    ) {
        New-TestRecord $Name
        Remove-OldUserRemovalRecord $script:Records
        Get-TestRecord | Should -Be @($Name)
    }

    It 'Leaves a folder named as a record, and what is in it' {
        $null = New-Item -ItemType Directory -Path (Join-Path $script:Records '2020-01-31_120000_dossier.json')
        Remove-OldUserRemovalRecord $script:Records
        Get-TestRecord | Should -Be @('2020-01-31_120000_dossier.json')
    }

    It 'Without the folder, or with a record another program keeps open, gives no error and goes on' {
        { Remove-OldUserRemovalRecord (Join-Path $script:Records 'absent') } | Should -Not -Throw
        New-TestRecord '2020-01-31_120000_a-ouverte_demo.local.json'
        New-TestRecord '2020-01-31_120001_b-libre_demo.local.json'
        $open = [System.IO.File]::Open((Join-Path $script:Records '2020-01-31_120000_a-ouverte_demo.local.json'), 'Open', 'Read', 'None')
        try { { $ErrorActionPreference = 'Stop'; Remove-OldUserRemovalRecord $script:Records } | Should -Not -Throw }
        finally { $open.Dispose() }
        Get-TestRecord | Should -Be @('2020-01-31_120000_a-ouverte_demo.local.json')
    }

    It 'Finds the records Save-UserRemovalRecord writes, in a region with another calendar too' {
        $culture = [cultureinfo]::CurrentCulture
        try {
            [cultureinfo]::CurrentCulture = [cultureinfo]::new('ar-SA')
            $path = Save-UserRemovalRecord (New-TestUser 'region') 'dc1.demo.local' $script:Records
        }
        finally { [cultureinfo]::CurrentCulture = $culture }
        Split-Path $path -Leaf | Should -BeExactly '2026-12-21_143000_region_demo.local.json'
        Mock Get-Date { [datetime]::new(2027, 12, 22) }
        Remove-OldUserRemovalRecord $script:Records
        $path | Should -Not -Exist
    }
}

Describe 'Remove-UserPageRow: a deleted account leaves the page, and a search under way doesn''t bring it back' {
    BeforeEach {
        $script:Shown = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
        foreach ($login in 'jbertrand', 'lperrin') { $script:Shown.Add([pscustomobject]@{ Login = $login; Domain = 'demo.local'; DistinguishedName = "CN=$login,OU=Utilisateurs,DC=demo,DC=local" }) }
        $script:SavedPage = $script:UserPage
        $script:UserPage = @{ Rows = $script:Shown; Search = @{ Removed = $null } }
        Mock Update-PageFilter { }
        Mock Update-UserAction { }
    }
    AfterEach { $script:UserPage = $script:SavedPage }

    It 'Takes its row out, by DN and domain, and keeps it for the search under way' {
        Remove-UserPageRow @([pscustomobject]@{ Login = 'jbertrand'; Domain = 'demo.local'; DistinguishedName = 'CN=jbertrand,OU=Utilisateurs,DC=demo,DC=local' })
        @($script:Shown.Login) | Should -Be @('lperrin')
        $script:UserPage.Search.Removed.Contains('demo.local|CN=jbertrand,OU=Utilisateurs,DC=demo,DC=local') | Should -BeTrue
        Should -Invoke Update-PageFilter -Times 1 -Exactly
    }

    It 'Leaves the same DN of another domain' {
        Remove-UserPageRow @([pscustomobject]@{ Login = 'jbertrand'; Domain = 'nord.demo.local'; DistinguishedName = 'CN=jbertrand,OU=Utilisateurs,DC=demo,DC=local' })
        @($script:Shown.Login) | Should -Be @('jbertrand', 'lperrin')
    }
}

Describe 'Every change Supprimer de l''AD makes to a user goes through Invoke-UserChange' {
    It 'Names no server but the one Invoke-UserChange gives it' {
        $writes = 'Remove-ADUser|Remove-ADObject'
        $found = Select-String -LiteralPath (Join-Path $script:RepereSource 'UserRemoval.ps1') -Pattern "\b($writes)\b.*-Server\s+(?!\`$Server\b)\S+" |
            ForEach-Object { "$($_.LineNumber): $($_.Line.Trim())" }
        @($found) | Should -BeNullOrEmpty
    }
}

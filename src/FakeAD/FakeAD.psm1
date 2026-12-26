# Fake AD, for trying and testing Repère without a domain (a computer that isn't joined to one, or -FakeAD). The objects
# are kept once per process (New-FakeADStore), so every background runspace sees the same AD and the changes made from
# the window, which last until the app closes.
#
# For the UI tests:
# - $env:REPERE_FAKEAD_LOG: a file path; each call is appended to it as a JSON line (Command and its parameters).
# - $env:REPERE_FAKEAD_NO_COMMON_OU: when set, the Communs OUs don't exist.
# - $env:REPERE_FAKEAD_UNREACHABLE: a domain name; every call to it fails as if its DCs were down. Or a DC's name
#   (dc1.demo.local, the PDC; dc2 and dc3 too): only the calls to that DC fail, and the DC locator finds the next one.
#   Several, separated by semicolons.
# - $env:REPERE_FAKEAD_SLOW: domain=milliseconds pairs separated by semicolons, e.g. nord.demo.local=3000; every call
#   to that domain takes that long, like a slow DC.
# - $env:REPERE_FAKEAD_SPECS_DELAY: milliseconds; each CIM query of the Caractéristiques window takes that long, like
#   a computer slow to answer.
# - $env:REPERE_FAKEAD_QUSER_HANG: a computer's DNS name; quser on it doesn't answer for 2 minutes.
# - $env:REPERE_FAKEAD_OFFLINE: a file path; while it exists, the computers it lists (DNS names, one per line) answer
#   nothing, as computers that are off. Deleting it brings them back.
# - $env:REPERE_FAKEAD_CIM_DENIED: DNS names separated by semicolons; WinRM's port and DCOM's answer there, and CIM
#   refuses this account (access denied).
# - $env:REPERE_FAKEAD_WINRM_ON_ERROR: when set, turning WinRM on fails once it's on: deleting the task that turned it
#   on throws, as Unregister-ScheduledTask -Confirm:$false did over DCOM (#316), for any other such failure.
# - $env:REPERE_FAKEAD_RECYCLE_BIN: 'off' for a forest without AD's Recycle Bin: a deleted user becomes a tombstone,
#   which keeps its SID and login but loses its groups and most attributes ([MS-ADTS] 3.1.1.5.5.6.1). On by default.
# - $env:REPERE_FAKEAD_NO_GC: when set, no global catalog is found.
# - $env:REPERE_FAKEAD_NO_REMOTING: when set, WinRM answers and PowerShell's remoting is refused.
# - $env:REPERE_FAKEAD_HOSTILE_USER: when set, demo.local also has « piege », a disabled account whose display name is
#   markup, a binding and format placeholders, for what a window shows of a name: as text, never read.
#
# For trying large results (the main script's -ExtraFakeComputers sets it):
# - $env:REPERE_FAKEAD_EXTRA_COMPUTERS: a number of extra computers in demo.local, PC-001, PC-002 and so on.
# - $env:REPERE_FAKEAD_EXTRA_OUS: a number of extra OUs under demo.local's Postes, Site_01, Site_02 and so on.
#
# The fake computers don't exist on the network either: the module also replaces the commands the online check and the
# Caractéristiques window use to reach them (Test-Connection, Resolve-DnsName and the CIM commands), and the scheduled
# tasks that Forcer les stratégies and PowerShell à distance create there.

# The errors are thrown as Windows throws them, with their types and codes: Repère knows them by those (Get-ErrorKind,
# Test-GroupRefusal, Test-ServerDown), not by their text, which is in Windows' language. ADException and
# ADServerDownException stand in for the ActiveDirectory module's, by their names and ErrorCode (a Win32 code).
class ADException : System.InvalidOperationException {
    [int]$ErrorCode
    ADException([string]$Message, [int]$ErrorCode) : base($Message) { $this.ErrorCode = $ErrorCode }
}

class ADServerDownException : System.Exception {
    ADServerDownException([string]$Message) : base($Message) { }
}

function New-FakeCimError([string]$Message, [int64]$Code) {
    # As CIM gives one: its code (an HRESULT) in its error data, as error_Code and MessageId.
    $data = CimCmdlets\New-CimInstance -ClassName MSFT_WmiError -Namespace root/cimv2 -ClientOnly -Property @{
        error_Code = [uint32]$Code; Message = $Message; MessageID = 'HRESULT 0x{0:x8}' -f $Code; CIMStatusCode = [uint32]1
    }
    [Microsoft.Management.Infrastructure.CimException]::new($data)
}

function New-FakeRemotingError([string]$Message, [int]$Code) {
    # With WinRM's code (5: access denied).
    $failure = [System.Management.Automation.Remoting.PSRemotingTransportException]::new($Message)
    $failure.ErrorCode = $Code
    $failure
}

# One forest with two domains: demo.local and its child nord.demo.local. Like the real AD, a command without
# -Server goes to the user's domain (demo.local), and a search of demo.local doesn't return nord's objects. Across
# domains, a group's membership is known in the group's domain only (its member list), and for a universal group in
# the global catalog too (dc1.demo.local:3268, which searches the whole forest).
$script:Domains = [ordered]@{
    'demo.local'      = 'DC=demo,DC=local'
    'nord.demo.local' = 'DC=nord,DC=demo,DC=local'
}
$script:DefaultDomain = 'demo.local'
$script:DomainSids = @{ 'demo.local' = 'S-1-5-21-1111-2222-3333'; 'nord.demo.local' = 'S-1-5-21-4444-5555-6666' }
# Where the forest's Recycle Bin and its objects' lifetimes are kept.
$script:ConfigurationDN = 'CN=Configuration,DC=demo,DC=local'

# What each Get-AD… cmdlet returns of an object without -Properties: its default property set, as the module's
# documentation lists it (learn.microsoft.com, archive/technet-wiki 12037, 12056 and 12079, "Active Directory: Get-ADUser
# (Get-ADComputer, Get-ADGroup) Default and Extended Properties"). Any other property comes only when -Properties names
# it, or with * (Select-FakeADProperty): code that reads one it didn't ask for gets $null here, as on a real domain.
$script:DefaultProperties = @{
    User               = 'DistinguishedName', 'Enabled', 'GivenName', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'SID', 'Surname', 'UserPrincipalName'
    Computer           = 'DistinguishedName', 'DNSHostName', 'Enabled', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'SID', 'UserPrincipalName'
    Group              = 'DistinguishedName', 'GroupCategory', 'GroupScope', 'Name', 'ObjectClass', 'ObjectGUID', 'SamAccountName', 'SID'
    Object             = 'DistinguishedName', 'Name', 'ObjectClass', 'ObjectGUID'
    OrganizationalUnit = 'City', 'Country', 'DistinguishedName', 'LinkedGroupPolicyObjects', 'ManagedBy', 'Name', 'ObjectClass', 'ObjectGUID', 'PostalCode', 'State', 'StreetAddress'
}
# Constructed attributes: a DC computes them when one is asked for by name, never for * (which means all user attributes,
# RFC 4511 4.5.1.8; a constructed one isn't stored).
$script:ConstructedProperties = 'tokenGroups', 'msDS-UserPasswordExpiryTimeComputed', 'msDS-ReplAttributeMetaData', 'msDS-ResultantPSO'
# The fake's own bookkeeping (who may change what, a group's member list as it keeps it, the address its DNS gives…):
# no cmdlet returns them, with * either. But Members, which Get-ADGroup gives (the module's own name for member).
$script:FakeOnlyProperties = 'DenyWrite', 'DenyAttributes', 'DenyTokenGroups', 'DenyDelete', 'UacChanged', 'FakeLapsDecrypted', 'FakeSaved', 'IPAddress', 'Members'
# The properties the fake keeps under another name than the one they may be asked for by: the LDAP name of one it keeps
# under the module's name (sn, Surname), or the module's name of one it keeps under the LDAP name (EmailAddress, mail).
# Asked for by either, it comes under the name asked, as from the real module.
$script:FakeADAliases = @{
    sn = 'Surname'; objectSid = 'SID'; physicalDeliveryOfficeName = 'Office'; telephoneNumber = 'OfficePhone'; mobile = 'MobilePhone'
    EmailAddress = 'mail'; Members = 'member'; Created = 'whenCreated'; Modified = 'whenChanged'
}

function New-FakeADGuid([string]$Seed) {
    # The same at each start.
    [guid]::new([System.Security.Cryptography.MD5]::HashData([System.Text.Encoding]::UTF8.GetBytes($Seed)))
}

# The Communs OUs cover what the Communs search must handle: one inside another, one elsewhere in the
# tree, and Labo-Communs, which isn't one (its name doesn't start with "Communs"). nord has its own. The others are
# destinations for « Déplacer vers… », Domain Controllers included (Repère doesn't offer it).
$script:OrganizationalUnits = @(
    'OU=Postes,DC=demo,DC=local'
    'OU=Communs,OU=Postes,DC=demo,DC=local'
    'OU=Communs-Entree,OU=Communs,OU=Postes,DC=demo,DC=local'
    'OU=Labo-Communs,OU=Postes,DC=demo,DC=local'
    'OU=Kiosques,DC=demo,DC=local'
    'OU=Communs-Kiosques,OU=Kiosques,DC=demo,DC=local'
    'OU=Ordinateurs désactivés,DC=demo,DC=local'
    'OU=Serveurs,DC=demo,DC=local'
    'OU=Domain Controllers,DC=demo,DC=local'
    'OU=Postes,DC=nord,DC=demo,DC=local'
    'OU=Communs,OU=Postes,DC=nord,DC=demo,DC=local'
    'OU=Domain Controllers,DC=nord,DC=demo,DC=local'
) | ForEach-Object { [pscustomobject]@{ Name = ($_ -split ',')[0] -replace '^OU=', ''; DistinguishedName = $_; ObjectClass = 'organizationalUnit'; ObjectGUID = New-FakeADGuid "ou|$_" } }
$extraOuCount = 0
if ([int]::TryParse("$env:REPERE_FAKEAD_EXTRA_OUS", [ref]$extraOuCount) -and $extraOuCount -gt 0) {
    $script:OrganizationalUnits += 1..$extraOuCount | ForEach-Object {
        $name = 'Site_{0:00}' -f $_
        [pscustomobject]@{ Name = $name; DistinguishedName = "OU=$name,OU=Postes,DC=demo,DC=local"; ObjectClass = 'organizationalUnit'; ObjectGUID = New-FakeADGuid "ou|$name" }
    }
}

# The fake computers that are on the network, for the online check: ord-01 answers ping, ord-04 blocks it but has
# Remote Desktop (3389) open. ord-08 answers ping only, behind a firewall that closes WinRM and DCOM too. The others
# don't answer.
$script:OnlineHosts = @{
    'ord-01.demo.local' = 'ping'
    'ord-04.demo.local' = '3389'
    'ord-08.demo.local' = 'ping'
}

function New-FakeADStore {
    # LogLock: one log line at a time. Last logons are relative to today, so the data never looks frozen in time.
    $today = (Get-Date).Date
    $computers = @(
        [pscustomobject]@{ Name = 'ORD-01'; Description = "Bureau d'accueil";          Enabled = $true;  LastLogonDate = $today.AddDays(-1) + [timespan]'08:15';   DistinguishedName = 'CN=ORD-01,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-02'; Description = 'Salle de réunion 1';        Enabled = $true;  LastLogonDate = $today.AddDays(-3) + [timespan]'13:40';   DistinguishedName = 'CN=ORD-02,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-03'; Description = $null;                       Enabled = $true;  LastLogonDate = $null;                                    DistinguishedName = 'CN=ORD-03,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-04'; Description = 'Poste commun cafétéria'; Enabled = $true;  LastLogonDate = $today.AddDays(-1) + [timespan]'06:55';   DistinguishedName = 'CN=ORD-04,OU=Communs-Kiosques,OU=Kiosques,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-05'; Description = $null;                       Enabled = $false; LastLogonDate = $today.AddDays(-210) + [timespan]'16:20'; DistinguishedName = 'CN=ORD-05,OU=Communs,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-06'; Description = "Salle de pause";           Enabled = $true;  LastLogonDate = $today.AddDays(-6) + [timespan]'09:05';   DistinguishedName = 'CN=ORD-06,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-07'; Description = $null;                       Enabled = $false; LastLogonDate = $null;                                    DistinguishedName = 'CN=ORD-07,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-08'; Description = 'Laboratoire';               Enabled = $true;  LastLogonDate = $today.AddDays(-45) + [timespan]'11:30';  DistinguishedName = 'CN=ORD-08,OU=Labo-Communs,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-09'; Description = 'Poste des ventes';          Enabled = $false; LastLogonDate = $today.AddDays(-120) + [timespan]'07:45'; DistinguishedName = 'CN=ORD-09,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-10'; Description = 'Salle de réunion 2';        Enabled = $true;  LastLogonDate = $today.AddDays(-2) + [timespan]'15:10';   DistinguishedName = 'CN=ORD-10,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-11'; Description = 'Poste commun entrée';    Enabled = $true;  LastLogonDate = $today.AddDays(-4) + [timespan]'07:00';   DistinguishedName = 'CN=ORD-11,OU=Communs-Entree,OU=Communs,OU=Postes,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'ORD-12'; Description = $null;                       Enabled = $true;  LastLogonDate = $today.AddDays(-30) + [timespan]'10:00';  DistinguishedName = 'CN=ORD-12,OU=Postes,DC=demo,DC=local' }
        # nord.demo.local: its ORD-01 has the same name as demo.local's, so an action must reach the right one.
        [pscustomobject]@{ Name = 'ORD-01'; Description = 'Accueil Nord';              Enabled = $true;  LastLogonDate = $today.AddDays(-2) + [timespan]'08:40';   DistinguishedName = 'CN=ORD-01,OU=Postes,DC=nord,DC=demo,DC=local' }
        [pscustomobject]@{ Name = 'NRD-01'; Description = 'Poste commun Nord';      Enabled = $true;  LastLogonDate = $today.AddDays(-1) + [timespan]'07:20';   DistinguishedName = 'CN=NRD-01,OU=Communs,OU=Postes,DC=nord,DC=demo,DC=local' }
        # NRD-02's description names a user of demo.local: Ordinateurs de l'utilisateur searches every domain.
        [pscustomobject]@{ Name = 'NRD-02'; Description = 'Portable Julie Bertrand';   Enabled = $false; LastLogonDate = $null;                                    DistinguishedName = 'CN=NRD-02,OU=Postes,DC=nord,DC=demo,DC=local' }
    )

    $extraCount = 0
    if ([int]::TryParse("$env:REPERE_FAKEAD_EXTRA_COMPUTERS", [ref]$extraCount) -and $extraCount -gt 0) {
        $places = 'Accueil', 'Bureau', 'Salle de réunion', 'Laboratoire', 'Poste vendeur', 'Kiosque'
        $digits = [Math]::Max(3, "$extraCount".Length)
        $computers += foreach ($n in 1..$extraCount) {
            $name = "PC-{0:D$digits}" -f $n
            $ou = if ($n % 25 -eq 0) { 'OU=Communs,OU=Postes' } else { 'OU=Postes' }
            [pscustomobject]@{
                Name              = $name
                Description       = if ($n % 10 -eq 0) { $null } else { "$($places[$n % $places.Count]) $n" }
                Enabled           = $n % 7 -ne 0
                LastLogonDate     = if ($n % 13 -eq 0) { $null } else { $today.AddDays(-($n * 37 % 400)) + [timespan]'08:00' }
                DistinguishedName = "CN=$name,$ou,DC=demo,DC=local"
            }
        }
    }
    # demo.local's domain controller, last: the other computers keep their numbers (and so their addresses). Every
    # computer's primary group: Ordinateurs du domaine (515), Contrôleurs de domaine (516) for DC1, and Labo-Principal
    # (1106) for ORD-08, a group that lists no member and isn't empty. Repère never disables, deletes or
    # moves a domain controller.
    $computers += [pscustomobject]@{ Name = 'DC1'; Description = 'Contrôleur de domaine'; Enabled = $true; LastLogonDate = $today + [timespan]'06:00'; DistinguishedName = 'CN=DC1,OU=Domain Controllers,DC=demo,DC=local' }
    foreach ($computer in $computers) { $computer | Add-Member PrimaryGroupID $(switch ($computer.Name) { 'DC1' { 516 } 'ORD-08' { 1106 } default { 515 } }) }
    # Each computer's account (sAMAccountName): its name followed by $, but for ORD-10, once SALLE-REU2 and renamed in
    # ADUC, which changes only the CN. The UI tests run Repère on SALLE-REU2, which must know ORD-10 is itself.
    foreach ($computer in $computers) { $computer | Add-Member SamAccountName $(if ($computer.Name -eq 'ORD-10') { 'SALLE-REU2$' } else { "$($computer.Name)$" }) }

    # Cases the right-click menu must handle: ORD-07 is protected from accidental deletion, and the current
    # user can't change ORD-12 (access denied).
    foreach ($computer in $computers) {
        $computer | Add-Member ProtectedFromAccidentalDeletion ($computer.Name -eq 'ORD-07')
        $computer | Add-Member DenyWrite ($computer.Name -eq 'ORD-12')
    }

    # LAPS passwords, as the current user sees their attributes (expirations are FILETIMEs, relative to today):
    # - ORD-01: Windows LAPS, in clear (msLAPS-Password holds JSON: n the account, t when it was set, p the password);
    # - ORD-04: legacy LAPS;
    # - ORD-12: legacy LAPS the user can't read: the password is confidential, so only its expiration shows;
    # - ORD-06: Windows LAPS encrypted for others: the user can't decrypt it;
    # - nord.demo.local's ORD-01: Windows LAPS encrypted for the user (FakeLapsDecrypted: what decryption gives).
    $lapsComputers = @(
        @{ DN = 'CN=ORD-01,OU=Postes,DC=demo,DC=local'; Days = 18; Time = '14:00'; Account = 'Administrateur'; Password = 'Vq7#mR2t!xL9pW4z' }
        @{ DN = 'CN=ORD-04,OU=Communs-Kiosques,OU=Kiosques,DC=demo,DC=local'; Days = 9; Time = '03:30'; Legacy = $true; Password = 'K3n$8vTq2Lm+Hd' }
        @{ DN = 'CN=ORD-12,OU=Postes,DC=demo,DC=local'; Days = 21; Time = '22:00'; Legacy = $true }
        @{ DN = 'CN=ORD-06,OU=Postes,DC=demo,DC=local'; Days = 5; Time = '10:15'; Encrypted = $true }
        @{ DN = 'CN=ORD-01,OU=Postes,DC=nord,DC=demo,DC=local'; Days = 12; Time = '08:00'; Encrypted = $true; Account = 'Administrateur'; Password = 'Nord-8fK2#qZ7wB' }
    )
    foreach ($laps in $lapsComputers) {
        $computer = $computers | Where-Object DistinguishedName -eq $laps.DN
        $expires = ($today.AddDays($laps.Days) + [timespan]$laps.Time).ToFileTime()
        if ($laps.Legacy) {
            $computer | Add-Member 'ms-Mcs-AdmPwdExpirationTime' $expires
            if ($laps.Password) { $computer | Add-Member 'ms-Mcs-AdmPwd' $laps.Password }
            continue
        }
        $computer | Add-Member 'msLAPS-PasswordExpirationTime' $expires
        $content = @{ n = $laps.Account; t = '{0:x}' -f $today.AddDays($laps.Days - 30).ToFileTimeUtc(); p = $laps.Password } | ConvertTo-Json -Compress
        if ($laps.Encrypted) {
            $computer | Add-Member 'msLAPS-EncryptedPassword' ([byte[]](1..64 | ForEach-Object { ($_ * 37) % 256 }))
            $computer | Add-Member FakeLapsDecrypted $(if ($laps.Password) { $content })
        }
        else {
            $computer | Add-Member 'msLAPS-Password' $content
        }
    }

    # The address the fake DNS gives each: 10.0.1.x in demo.local, 10.0.2.x in nord. ORD-03 never logged on, so it has
    # neither a DNS name nor an address. The extra computers are in 10.1.x.x: they don't take the sample computers'
    # addresses, which the IP search's checks look for. No UPN, as a computer has none unless someone sets one.
    $number = 0
    $extra = 0
    foreach ($computer in $computers) {
        $number++
        $domainName = ($computer.DistinguishedName -split ',' | Where-Object { $_ -like 'DC=*' } | ForEach-Object { $_.Substring(3) }) -join '.'
        $computer | Add-Member ObjectClass 'computer'
        $computer | Add-Member ObjectGUID (New-FakeADGuid "computer|$($computer.Name)|$domainName")
        $computer | Add-Member SID "$($script:DomainSids[$domainName])-$(2000 + $number)"
        $computer | Add-Member UserPrincipalName $null
        $hasDns = $computer.Name -ne 'ORD-03'
        $computer | Add-Member DNSHostName $(if ($hasDns) { "$($computer.Name).$domainName".ToLowerInvariant() })
        $subnet = if ($domainName -eq 'nord.demo.local') { 2 } else { 1 }
        $address = if ($computer.Name -like 'PC-*') { $extra++; "10.1.$([math]::Floor($extra / 250)).$(1 + $extra % 250)" } else { "10.0.$subnet.$(10 + $number % 240)" }
        $computer | Add-Member IPAddress $(if ($hasDns) { $address })
    }

    # For the Système column: current and old Windows 11, Windows 10 past its end of support, an unknown build and a
    # server. Computers that never logged on have none. ORD-01 and ORD-04 match their Caractéristiques.
    $systems = @{
        'ORD-01' = 'Windows 11 Professionnel', '10.0 (26200)'; 'ORD-02' = 'Windows 11 Professionnel', '10.0 (26100)'
        'ORD-04' = 'Windows 10 Professionnel', '10.0 (19045)'; 'ORD-05' = 'Windows 10 Entreprise', '10.0 (19045)'
        'ORD-06' = 'Windows 11 Professionnel', '10.0 (26100)'; 'ORD-08' = 'Windows 11 Éducation', '10.0 (22631)'
        'ORD-09' = 'Windows 10 Professionnel', '10.0 (19044)'; 'ORD-10' = 'Windows 11 Professionnel', '10.0 (29100)'
        'ORD-11' = 'Windows 11 Entreprise', '10.0 (22631)'; 'ORD-12' = 'Windows Server 2022 Standard', '10.0 (20348)'
        'NRD-01' = 'Windows 10 Professionnel', '10.0 (19045)'; 'DC1' = 'Windows Server 2022 Datacenter', '10.0 (20348)'
    }
    $extraSystems = @(('Windows 11 Professionnel', '10.0 (26100)'), ('Windows 11 Professionnel', '10.0 (26200)'), ('Windows 10 Professionnel', '10.0 (19045)'), ('Windows 11 Entreprise', '10.0 (22631)'))
    $number = 0
    foreach ($computer in $computers) {
        $number++
        $system = if (-not $computer.LastLogonDate) { $null }
                  elseif ($computer.DistinguishedName -like '*DC=nord,*' -and $computer.Name -eq 'ORD-01') { 'Windows 11 Professionnel', '10.0 (26100)' }
                  elseif ($systems.ContainsKey($computer.Name)) { $systems[$computer.Name] }
                  else { $extraSystems[$number % $extraSystems.Count] }
        $computer | Add-Member OperatingSystem $(if ($system) { $system[0] })
        $computer | Add-Member OperatingSystemVersion $(if ($system) { $system[1] })
    }

    # lastLogonTimestamp (what LastLogonDate is read from, as a FILETIME) and whenCreated, for the inactive search.
    # ORD-03 never logged on because it was joined to the domain 5 days ago: that search leaves it out. The other
    # computers that never logged on were created long ago.
    foreach ($computer in $computers) {
        $computer | Add-Member lastLogonTimestamp $(if ($computer.LastLogonDate) { [int64]$computer.LastLogonDate.ToFileTimeUtc() })
        $computer | Add-Member whenCreated $(if ($computer.Name -eq 'ORD-03') { $today.AddDays(-5) } else { $today.AddYears(-2) })
    }
    # A computer on the domain changes its password every 30 days, so one off for long has an old one: 12 days before
    # its last logon, or when it joined.
    foreach ($computer in $computers) {
        $computer | Add-Member Location $(switch ($computer.DistinguishedName) { 'CN=ORD-01,OU=Postes,DC=demo,DC=local' { 'Bâtiment A, accueil' } 'CN=ORD-02,OU=Postes,DC=demo,DC=local' { 'Bâtiment A, bureau 204' } })
        $computer | Add-Member PasswordLastSet $(if ($computer.LastLogonDate) { $computer.LastLogonDate.Date.AddDays(-12) + [timespan]'07:45' } else { $computer.whenCreated })
        $computer | Add-Member whenChanged $(if ($computer.Name -eq 'ORD-03') { $computer.whenCreated } else { $today.AddDays(-3) + [timespan]'15:20' })
        $computer | Add-Member ManagedBy $(if ($computer.Name -eq 'ORD-01' -and $computer.DistinguishedName -like '*,DC=demo,DC=local' -and $computer.DistinguishedName -notlike '*DC=nord*') { 'CN=Nathalie Lévy,OU=Utilisateurs,DC=demo,DC=local' })
    }

    # Objects held by a computer: ORD-09 and ORD-07 (the protected one) have BitLocker recovery information,
    # so they aren't leaf objects. ORD-06 is a Hyper-V virtual machine, with the entry Hyper-V keeps under it, and DC1
    # holds its RID Set, as a domain controller does. ORD-09 has two disks: C: (its key replaced in January, the 2024 one left behind) and
    # D:. The current user can neither read nor delete ORD-07's key (no rights).
    $volumeC = ([guid]'5A0C3E91-2B7D-4F18-9C6A-0E4D8B1F7A23').ToByteArray()
    $volumeD = ([guid]'B83F6D02-9E41-4A7C-8D25-61F0C9E3A4B7').ToByteArray()
    $childObjects = @(
        [pscustomobject]@{
            Name                     = '2026-01-15T09:30:00-05:00{6F1C2E7A-0B9D-4C55-9E3B-1D2A4F8B7C61}'
            ObjectClass              = 'msFVE-RecoveryInformation'
            'msFVE-RecoveryPassword' = '418649-302104-655721-128930-583011-472560-090288-361757'
            'msFVE-VolumeGuid'       = $volumeC
            DistinguishedName        = 'CN=2026-01-15T09:30:00-05:00{6F1C2E7A-0B9D-4C55-9E3B-1D2A4F8B7C61},CN=ORD-09,OU=Postes,DC=demo,DC=local'
        }
        [pscustomobject]@{
            Name                     = '2024-03-02T11:05:00-05:00{A2E47C19-5D3B-4F60-B8E1-7C9A0D2F6E54}'
            ObjectClass              = 'msFVE-RecoveryInformation'
            'msFVE-RecoveryPassword' = '207152-660011-394580-512237-081664-725903-466312-150898'
            'msFVE-VolumeGuid'       = $volumeC
            DistinguishedName        = 'CN=2024-03-02T11:05:00-05:00{A2E47C19-5D3B-4F60-B8E1-7C9A0D2F6E54},CN=ORD-09,OU=Postes,DC=demo,DC=local'
        }
        [pscustomobject]@{
            Name                     = '2025-06-20T16:40:00-04:00{C93B8E05-1F6A-4D27-A0B4-3E8F5C7D9A16}'
            ObjectClass              = 'msFVE-RecoveryInformation'
            'msFVE-RecoveryPassword' = '533841-102498-719620-284317-650650-097185-381194-626701'
            'msFVE-VolumeGuid'       = $volumeD
            DistinguishedName        = 'CN=2025-06-20T16:40:00-04:00{C93B8E05-1F6A-4D27-A0B4-3E8F5C7D9A16},CN=ORD-09,OU=Postes,DC=demo,DC=local'
        }
        [pscustomobject]@{
            Name                     = '2025-11-03T14:12:00-05:00{0D8B5F21-7A3C-4E9A-8C16-5B2E9F4A3D70}'
            ObjectClass              = 'msFVE-RecoveryInformation'
            'msFVE-RecoveryPassword' = $null
            'msFVE-VolumeGuid'       = $null
            DistinguishedName        = 'CN=2025-11-03T14:12:00-05:00{0D8B5F21-7A3C-4E9A-8C16-5B2E9F4A3D70},CN=ORD-07,OU=Postes,DC=demo,DC=local'
            DenyDelete               = $true
        }
        [pscustomobject]@{
            Name                     = 'Windows Virtual Machine'
            ObjectClass              = 'serviceConnectionPoint'
            'msFVE-RecoveryPassword' = $null
            'msFVE-VolumeGuid'       = $null
            DistinguishedName        = 'CN=Windows Virtual Machine,CN=ORD-06,OU=Postes,DC=demo,DC=local'
        }
        [pscustomobject]@{
            Name                     = 'Windows Virtual Machine'
            ObjectClass              = 'serviceConnectionPoint'
            'msFVE-RecoveryPassword' = $null
            'msFVE-VolumeGuid'       = $null
            DistinguishedName        = 'CN=Windows Virtual Machine,CN=ORD-12,OU=Postes,DC=demo,DC=local'
        }
        [pscustomobject]@{
            Name                     = 'RID Set'
            ObjectClass              = 'rIDSet'
            'msFVE-RecoveryPassword' = $null
            'msFVE-VolumeGuid'       = $null
            DistinguishedName        = 'CN=RID Set,CN=DC1,OU=Domain Controllers,DC=demo,DC=local'
        }
        # A user can hold objects too: Exchange keeps a mobile's ActiveSync partnership under its owner's account, which
        # makes it no leaf object.
        [pscustomobject]@{
            Name                     = 'ExchangeActiveSyncDevices'
            ObjectClass              = 'msExchActiveSyncDevices'
            'msFVE-RecoveryPassword' = $null
            'msFVE-VolumeGuid'       = $null
            DistinguishedName        = 'CN=ExchangeActiveSyncDevices,CN=Julie Bertrand,OU=Utilisateurs,DC=demo,DC=local'
        }
    )
    foreach ($child in $childObjects) { $child | Add-Member ObjectGUID (New-FakeADGuid "child|$($child.DistinguishedName)") }
    # Groups, for Groupes…: each domain's Ordinateurs du domaine (the primary group of every computer but DC1 and
    # ORD-08, RID 515), software and GPO filtering groups, Labo-Principal (ORD-08's primary group, so it lists no member
    # and isn't empty), a domain local group that holds a global one (so ORD-01 belongs to it through that one), a
    # distribution list, and a universal group of nord.demo.local that holds computers of both domains. There's no
    # Contrôleurs de domaine (516): DC1's Groupes… shows no primary group.
    $sid = $script:DomainSids
    $demo = 'DC=demo,DC=local'
    $nord = 'DC=nord,DC=demo,DC=local'
    $groups = @(
        @{ Name = 'Ordinateurs du domaine'; Base = "CN=Users,$demo"; Domain = 'demo.local'; Rid = 515; Category = 'Security'; Scope = 'Global'; Description = 'Tous les ordinateurs joints au domaine'; Members = @() }
        @{ Name = 'GG-Logiciel-Office'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1101; Category = 'Security'; Scope = 'Global'; Description = 'Déploiement de Microsoft 365 Apps'
           Members = "CN=ORD-01,OU=Postes,$demo", "CN=ORD-02,OU=Postes,$demo", "CN=ORD-06,OU=Postes,$demo" }
        @{ Name = 'GG-Postes-Accueil'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1102; Category = 'Security'; Scope = 'Global'; Description = "Postes de l'accueil"
           Members = @("CN=ORD-01,OU=Postes,$demo") }
        @{ Name = 'DL-Imprimantes-Accueil'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1103; Category = 'Security'; Scope = 'DomainLocal'; Description = "Accès aux imprimantes de l'accueil"
           Members = @("CN=GG-Postes-Accueil,OU=Groupes,$demo") }
        @{ Name = 'GG-GPO-Kiosques'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1104; Category = 'Security'; Scope = 'Global'; Description = 'Filtre de la GPO des kiosques'
           Members = "CN=ORD-04,OU=Communs-Kiosques,OU=Kiosques,$demo", "CN=ORD-11,OU=Communs-Entree,OU=Communs,OU=Postes,$demo" }
        @{ Name = 'Labo-Principal'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1106; Category = 'Security'; Scope = 'Global'; Description = 'Groupe principal du laboratoire'; Members = @() }
        @{ Name = 'Liste-Inventaire'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1105; Category = 'Distribution'; Scope = 'Global'; Description = 'Inventaire annuel'; Mail = 'inventaire@demo.local'
           Members = @("CN=ORD-01,OU=Postes,$demo") }
        @{ Name = 'Ordinateurs du domaine'; Base = "CN=Users,$nord"; Domain = 'nord.demo.local'; Rid = 515; Category = 'Security'; Scope = 'Global'; Description = 'Tous les ordinateurs joints au domaine'; Members = @() }
        @{ Name = 'GU-Postes-Nord'; Base = "OU=Groupes,$nord"; Domain = 'nord.demo.local'; Rid = 1201; Category = 'Security'; Scope = 'Universal'; Description = "Postes gérés par l'équipe Nord"
           Members = "CN=ORD-01,OU=Postes,$nord", "CN=ORD-04,OU=Communs-Kiosques,OU=Kiosques,$demo", "CN=GG-Postes-Accueil,OU=Groupes,$demo" }
    ) | ForEach-Object {
        [pscustomobject]@{
            Name = $_.Name; DistinguishedName = "CN=$($_.Name),$($_.Base)"; SID = "$($sid[$_.Domain])-$($_.Rid)"; SamAccountName = $_.Name
            ObjectClass = 'group'; ObjectGUID = New-FakeADGuid "group|$($_.Name)|$($_.Domain)"
            mail = $_.Mail; ManagedBy = $_.ManagedBy; whenCreated = $today.AddYears(-3) + [timespan]'09:00'; whenChanged = $today.AddDays(-12) + [timespan]'14:00'
            GroupCategory = $_.Category; GroupScope = $_.Scope; Description = $_.Description; Members = @($_.Members); isCriticalSystemObject = $_.Rid -lt 1000
            adminCount = $_.AdminCount
        }
    }
    # Users, for the Utilisateurs page. Their password expires 90 days after it was set (msDS-UserPasswordExpiryTimeComputed,
    # a FILETIME; never for a service account). The cases it must show: two Bertrands in demo.local and one in nord (so
    # « bert » finds three), Marc Durand locked out, Sophie Rey disabled, Luc Lefebvre's password expired, Jean Bertrand's
    # about to (and his employee number, which the current user can't change: DenyAttributes), Nathalie Lévy, whose
    # password the current user can't reset (DenyWrite), and Hugo Tremblay, in enough groups for Groupes' filter (#322).
    # For Supprimer de l'AD: Julie Bertrand has an Exchange mailbox, is synced to Entra ID (mS-DS-ConsistencyGuid) and
    # holds an object (her ActiveSync devices, below); Luc Lefebvre is protected from accidental deletion; Hugo Tremblay
    # was once in a protected group (adminCount, which AD doesn't clear); Sophie Rey was disabled 190 days ago.
    $people = @(
        @{ Given = 'Julie'; Surname = 'Bertrand'; Login = 'jbertrand'; Title = "Agente d'accueil"; Department = 'Accueil'; Logon = -1; PasswordSet = -20; Domain = $demo; Mailbox = 1; Synced = $true }
        @{ Given = 'Jean'; Surname = 'Bertrand'; Login = 'jebertrand'; Title = 'Technicien'; Department = 'Informatique'; Logon = 0; PasswordSet = -87; Domain = $demo; DenyAttributes = 'employeeID' }
        @{ Given = 'Marc'; Surname = 'Durand'; Login = 'mdurand'; Title = 'Représentant'; Department = 'Ventes'; Logon = -2; PasswordSet = -30; Domain = $demo; Locked = $true }
        @{ Given = 'Sophie'; Surname = 'Rey'; Login = 'srey'; Title = 'Comptable'; Department = 'Finances'; Logon = -200; PasswordSet = -230; Domain = $demo; Disabled = $true; UacChanged = -190 }
        @{ Given = 'Luc'; Surname = 'Lefebvre'; Login = 'llefebvre'; Title = 'Commis'; Department = 'Entretien'; Logon = -95; PasswordSet = -100; Domain = $demo; Protected = $true }
        @{ Given = 'Nathalie'; Surname = 'Lévy'; Login = 'nlevy'; Title = 'Directrice'; Department = 'Direction'; Logon = -1; PasswordSet = -10; Domain = $demo; DenyWrite = $true }
        @{ Given = $null; Surname = $null; Name = 'Sauvegarde'; Login = 'svc-sauvegarde'; Description = 'Compte de service de la sauvegarde'; Logon = 0; PasswordSet = -400; Domain = $demo; NeverExpires = $true; Base = 'OU=Comptes de service'; DenyTokenGroups = $true }
        @{ Given = 'Nadia'; Surname = 'Moreau'; Login = 'nmoreau'; Title = "Agente d'accueil"; Department = 'Accueil Nord'; Logon = -2; PasswordSet = -15; Domain = $nord }
        @{ Given = 'Paul'; Surname = 'Bertrand'; Login = 'pbertrand'; Title = 'Magasinier'; Department = 'Entrepôt'; Logon = -6; PasswordSet = -40; Domain = $nord }
        @{ Given = 'Léa'; Surname = 'Perrin'; Login = 'lperrin'; Title = 'Stagiaire'; Department = 'Accueil'; Logon = -3; PasswordSet = -12; Domain = $demo; Expires = 20 }
        @{ Given = 'Hugo'; Surname = 'Tremblay'; Login = 'htremblay'; Title = "Chef d'atelier"; Department = 'Atelier'; Logon = -1; PasswordSet = -25; Domain = $demo; AdminCount = 1 }
        # Each domain's built-in accounts, as the domain made them (CN=Users, no first or last name, mail or UPN): the
        # Administrateur (RID 500), in Admins du domaine, and krbtgt (RID 502), the key distribution center's account,
        # disabled for good and never signed in with. AD protects both (adminCount 1).
        @{ Name = 'Administrateur'; Login = 'Administrateur'; Rid = 500; Description = "Compte d'utilisateur d'administration"; Logon = -4; PasswordSet = -60; Domain = $demo; Base = 'CN=Users'; AdminCount = 1; BuiltIn = $true }
        @{ Name = 'krbtgt'; Login = 'krbtgt'; Rid = 502; Description = 'Compte de service du centre de distribution de clés'; Logon = $null; PasswordSet = -730; Domain = $demo; Base = 'CN=Users'; AdminCount = 1; BuiltIn = $true; Disabled = $true }
        @{ Name = 'Administrateur'; Login = 'Administrateur'; Rid = 500; Description = "Compte d'utilisateur d'administration"; Logon = -9; PasswordSet = -75; Domain = $nord; Base = 'CN=Users'; AdminCount = 1; BuiltIn = $true }
        @{ Name = 'krbtgt'; Login = 'krbtgt'; Rid = 502; Description = 'Compte de service du centre de distribution de clés'; Logon = $null; PasswordSet = -700; Domain = $nord; Base = 'CN=Users'; AdminCount = 1; BuiltIn = $true; Disabled = $true }
    )
    if ($env:REPERE_FAKEAD_HOSTILE_USER) {
        $people += @{ Name = 'Compte piege'; Display = '<Bold>Pirate</Bold> {Binding Login} {0} &amp; "x"'; Login = 'piege'; Logon = -30; PasswordSet = -40; Domain = $demo; Disabled = $true }
    }
    $rid = 1300
    $users = foreach ($person in $people) {
        $name = if ($person.Name) { $person.Name } else { "$($person.Given) $($person.Surname)" }
        $dns = (($person.Domain -replace 'DC=', '') -split ',') -join '.'
        $passwordSet = $today.AddDays($person.PasswordSet) + [timespan]'09:00'
        # A built-in account's RID is its own; the others' follow from 1301, whatever comes between them.
        if ($person.Rid) { $userRid = $person.Rid } else { $rid++; $userRid = $rid }
        [pscustomobject]@{
            ObjectClass = 'user'; ObjectGUID = New-FakeADGuid "user|$($person.Login)|$dns"; SID = "$($script:DomainSids[$dns])-$userRid"
            adminCount = $person.AdminCount; ProtectedFromAccidentalDeletion = [bool]$person.Protected
            msExchRecipientTypeDetails = $person.Mailbox; 'mS-DS-ConsistencyGuid' = if ($person.Synced) { (New-FakeADGuid "anchor|$($person.Login)").ToByteArray() }
            # When userAccountControl last changed (Enabled, here): msDS-ReplAttributeMetaData's date for it.
            UacChanged = if ($person.UacChanged) { $today.AddDays($person.UacChanged) + [timespan]'16:45' } else { $today.AddYears(-2) + [timespan]'10:00' }
            Name = $name; DisplayName = if ($person.Display) { $person.Display } else { $name }; GivenName = $person.Given; Surname = $person.Surname; SamAccountName = $person.Login
            UserPrincipalName = if (-not $person.BuiltIn) { "$($person.Login)@$dns" }; mail = if ($person.Given) { "$($person.Login)@$dns" }
            Title = $person.Title; Department = $person.Department; Description = $person.Description
            Enabled = -not $person.Disabled; LockedOut = [bool]$person.Locked; lockoutTime = if ($person.Locked) { $today.AddHours(-1).ToFileTime() } else { 0 }
            LastLogonDate = if ($null -ne $person.Logon) { $today.AddDays($person.Logon) + [timespan]'08:30' }; PasswordLastSet = $passwordSet; PasswordNeverExpires = [bool]$person.NeverExpires
            'msDS-UserPasswordExpiryTimeComputed' = if ($person.NeverExpires) { [int64]::MaxValue } else { $passwordSet.AddDays(90).ToFileTime() }
            PasswordExpired = -not $person.NeverExpires -and $passwordSet.AddDays(90) -lt (Get-Date)
            DistinguishedName = "CN=$name,$(if ($person.Base) { $person.Base } else { 'OU=Utilisateurs' }),$($person.Domain)"
            DenyWrite = [bool]$person.DenyWrite
            # The attributes the current user can't change on it (Set-ADUser), as a help desk delegated only some.
            DenyAttributes = @($person.DenyAttributes | Where-Object { $_ })
            # Its tokenGroups can't be read, as a hardened domain refuses them to whoever reads.
            DenyTokenGroups = [bool]$person.DenyTokenGroups
            # The account's expiration: the start of the day after its last day, as AD keeps it (none: never).
            AccountExpirationDate = if ($person.Expires) { $today.AddDays($person.Expires + 1) } else { $null }
            # The lockout: bad passwords (counted by each DC; the PDC's count is the one that locks), and when.
            badPwdCount = if ($person.Locked) { 5 } elseif ($person.Login -eq 'jbertrand') { 2 } else { 0 }
            LastBadPasswordAttempt = if ($person.Locked) { (Get-Date).AddMinutes(-40) } elseif ($person.Login -eq 'jbertrand') { $today.AddDays(-1) + [timespan]'07:58' } else { $null }
            AccountLockoutTime = if ($person.Locked) { (Get-Date).AddMinutes(-40) } else { $null }
            whenCreated = $today.AddYears(-2) + [timespan]'10:00'; whenChanged = $today.AddDays(-3) + [timespan]'15:20'
            EmployeeID = if ($person.Given) { "10$($person.Login.Length)$($person.Surname.Length)4" }
            Company = if ($person.Given) { 'Entreprise Démo' }; Office = if ($person.Department) { "$($person.Department), rez-de-chaussée" }
            Manager = if ($person.Given -and $person.Login -ne 'nlevy') { "CN=Nathalie Lévy,OU=Utilisateurs,$demo" }
            OfficePhone = if ($person.Given) { "555 555-01$($person.Login.Length)$($person.Surname.Length)" }; MobilePhone = $null
            HomeDirectory = if ($person.Given) { "\\fichiers\home$\$($person.Login)" }; HomeDrive = if ($person.Given) { 'H:' }
            ProfilePath = $null; ScriptPath = if ($person.Given) { 'logon.bat' }
        }
    }
    # Groups of users: each domain's Utilisateurs du domaine (every user's primary group, RID 513), Admins du domaine
    # (its Administrateur in it; which the current user can't change), and groups for the accueil (managed by Nathalie Lévy), the VPN and the care
    # staff; DL-Partage-Accueil holds GG-Accueil, so its members belong to it through that one, and Nadia Moreau, of
    # nord.demo.local. GG-Projet-2019 is empty. For Ajouter à un groupe from another domain: nord.demo.local's
    # Personnel-Nord (global: refuses an account of another domain), DL-Imprimantes-Nord (domain local: takes one), and
    # the groups Windows creates (isCriticalSystemObject: a RID under 1000), Administrateurs (built-in, domain local) and
    # demo.local's Administrateurs de l'entreprise (universal). AD's protected groups keep adminCount = 1 (Admins du
    # domaine, Administrateurs de l'entreprise, Administrateurs), and so does GG-Projet-2019, once nested in Admins du
    # domaine: AD doesn't clear it when a group stops being protected. The workshop's groups hold Hugo Tremblay alone,
    # named so that no other test's search finds them (no « gg », « nord », « postes »…), with accents to filter without.
    $user = @{}
    foreach ($entry in $users) { $user[$entry.SamAccountName] = $entry.DistinguishedName }
    $workshop = @(
        @('Atelier-Bois', 1120, 'Global', 'Menuiserie'), @('Atelier-Métal', 1121, 'Global', 'Soudure et découpe'), @('Atelier-Peinture', 1122, 'Global', 'Cabine de peinture')
        @('Atelier-Outillage', 1123, 'DomainLocal', 'Prêt des outils'), @('Atelier-Sécurité', 1124, 'Global', 'Équipements de protection'), @('Atelier-Horaires', 1125, 'Global', 'Quarts de travail')
        @('Atelier-Stock', 1126, 'Global', 'Pièces de rechange'), @('Atelier-Véhicules', 1127, 'Global', 'Chariots et camions')
        @('Atelier-Formation', 1128, 'Global', 'Cours obligatoires'), @('Atelier-Rapports', 1129, 'DomainLocal', 'Rapports mensuels')
    ) | ForEach-Object { @{ Name = $_[0]; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = $_[1]; Category = 'Security'; Scope = $_[2]; Description = $_[3]; Members = @($user.htremblay) } }
    $groups += @(
        @{ Name = 'Utilisateurs du domaine'; Base = "CN=Users,$demo"; Domain = 'demo.local'; Rid = 513; Category = 'Security'; Scope = 'Global'; Description = 'Tous les utilisateurs du domaine'; Members = @() }
        @{ Name = 'Admins du domaine'; Base = "CN=Users,$demo"; Domain = 'demo.local'; Rid = 512; Category = 'Security'; Scope = 'Global'; Description = 'Administrateurs désignés du domaine'
           Members = @("CN=Administrateur,CN=Users,$demo"); DenyWrite = $true; AdminCount = 1 }
        @{ Name = 'Admins du domaine'; Base = "CN=Users,$nord"; Domain = 'nord.demo.local'; Rid = 512; Category = 'Security'; Scope = 'Global'; Description = 'Administrateurs désignés du domaine'
           Members = @("CN=Administrateur,CN=Users,$nord"); DenyWrite = $true; AdminCount = 1 }
        @{ Name = 'GG-Accueil'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1110; Category = 'Security'; Scope = 'Global'; Description = "Personnel de l'accueil"; ManagedBy = "CN=Nathalie Lévy,OU=Utilisateurs,$demo"
           Members = $user.jbertrand, $user.lperrin }
        @{ Name = 'GG-VPN'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1111; Category = 'Security'; Scope = 'Global'; Description = 'Accès au VPN'
           Members = $user.jbertrand, $user.jebertrand }
        @{ Name = 'GG-Ventes'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1112; Category = 'Security'; Scope = 'Global'; Description = 'Personnel des ventes'
           Members = @($user.mdurand) }
        @{ Name = 'DL-Partage-Accueil'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1113; Category = 'Security'; Scope = 'DomainLocal'; Description = "Partage de fichiers de l'accueil"
           Members = "CN=GG-Accueil,OU=Groupes,$demo", $user.nmoreau }
        @{ Name = 'GG-Projet-2019'; Base = "OU=Groupes,$demo"; Domain = 'demo.local'; Rid = 1114; Category = 'Security'; Scope = 'Global'; Description = 'Ancien projet de numérisation'; Members = @(); AdminCount = 1 }
        @{ Name = 'Utilisateurs du domaine'; Base = "CN=Users,$nord"; Domain = 'nord.demo.local'; Rid = 513; Category = 'Security'; Scope = 'Global'; Description = 'Tous les utilisateurs du domaine'; Members = @() }
        @{ Name = "Administrateurs de l'entreprise"; Base = "CN=Users,$demo"; Domain = 'demo.local'; Rid = 519; Category = 'Security'; Scope = 'Universal'; Description = "Administrateurs désignés de l'entreprise"; Members = @(); DenyWrite = $true; AdminCount = 1 }
        @{ Name = 'Administrateurs'; Base = "CN=Builtin,$nord"; Domain = 'nord.demo.local'; Rid = 544; Category = 'Security'; Scope = 'DomainLocal'; Description = "Les administrateurs ont un accès complet à l'ordinateur ou au domaine"; Members = @(); AdminCount = 1 }
        @{ Name = 'Personnel-Nord'; Base = "OU=Groupes,$nord"; Domain = 'nord.demo.local'; Rid = 1210; Category = 'Security'; Scope = 'Global'; Description = "Personnel de l'équipe Nord"; Members = @() }
        @{ Name = 'DL-Imprimantes-Nord'; Base = "OU=Groupes,$nord"; Domain = 'nord.demo.local'; Rid = 1211; Category = 'Security'; Scope = 'DomainLocal'; Description = "Accès aux imprimantes de l'équipe Nord"
           Members = @("CN=Personnel-Nord,OU=Groupes,$nord") }
        $workshop
    ) | ForEach-Object {
        [pscustomobject]@{
            Name = $_.Name; DistinguishedName = "CN=$($_.Name),$($_.Base)"; SID = "$($sid[$_.Domain])-$($_.Rid)"; SamAccountName = $_.Name
            ObjectClass = 'group'; ObjectGUID = New-FakeADGuid "group|$($_.Name)|$($_.Domain)"
            mail = $_.Mail; ManagedBy = $_.ManagedBy; whenCreated = $today.AddYears(-3) + [timespan]'09:00'; whenChanged = $today.AddDays(-12) + [timespan]'14:00'
            GroupCategory = $_.Category; GroupScope = $_.Scope; Description = $_.Description; Members = @($_.Members); DenyWrite = [bool]$_.DenyWrite
            isCriticalSystemObject = $_.Rid -lt 1000; adminCount = $_.AdminCount
        }
    }
    # WinRM: the computers where it runs. WinRMRules: the firewall rules PowerShell à distance added, by computer.
    # Deleted: what CN=Deleted Objects has.
    [hashtable]::Synchronized(@{ Computers = $computers; ChildObjects = $childObjects; Groups = @($groups); Users = @($users); LogLock = [object]::new()
                                 Tasks = [hashtable]::Synchronized(@{}); WinRM = [hashtable]::Synchronized(@{ 'ord-01.demo.local' = $true }); WinRMRules = [hashtable]::Synchronized(@{})
                                 Deleted = @(); RecycleBin = $env:REPERE_FAKEAD_RECYCLE_BIN -ne 'off' })
}

# The first runspace to import the module creates the store; the others find it in the process's AppDomain.
[System.Threading.Monitor]::Enter([System.AppDomain]::CurrentDomain)
try {
    $script:Store = [System.AppDomain]::CurrentDomain.GetData('Repere.FakeAD')
    if (-not $script:Store) {
        $script:Store = New-FakeADStore
        [System.AppDomain]::CurrentDomain.SetData('Repere.FakeAD', $script:Store)
    }
}
finally {
    [System.Threading.Monitor]::Exit([System.AppDomain]::CurrentDomain)
}

function ConvertFrom-FakeADFilter {
    # Only what Repère builds: anything else fails like a real AD parse error. A variable (whenCreated -lt $Variable) is
    # read from $SessionState, the caller's, as AD reads it where it's called. Returns a tree that Test-FakeADFilter
    # evaluates, $null for *.
    param([string]$Filter, [System.Management.Automation.SessionState]$SessionState)

    if ($Filter.Trim() -eq '*') { return $null }
    $tokens = [System.Collections.Generic.List[string]]::new()
    foreach ($match in [regex]::Matches($Filter, "\s*(\(|\)|-and\b|-or\b|-not\b|-like\b|-eq\b|-lt\b|-le\b|-gt\b|-ge\b|'(?:[^']|'')*'|\d+|\$\w+|[A-Za-z][\w-]*)", 'IgnoreCase')) {
        $tokens.Add($match.Groups[1].Value)
    }
    if ((($tokens -join '') -replace '\s', '').Length -ne ($Filter -replace '\s', '').Length) { throw "Error parsing query: '$Filter'" }
    $state = @{ Tokens = $tokens; Position = 0; Filter = $Filter; SessionState = $SessionState }
    $tree = Read-FakeADExpression $state
    if ($state.Position -ne $tokens.Count) { throw "Error parsing query: '$Filter'" }
    $tree
}

function Get-FakeADToken($State) {
    if ($State.Position -lt $State.Tokens.Count) { $State.Tokens[$State.Position] }
}

function Read-FakeADExpression($State) {
    # expression := and (-or and)*
    $left = Read-FakeADAnd $State
    while ((Get-FakeADToken $State) -eq '-or') {
        $State.Position++
        $left = @{ Kind = 'or'; Left = $left; Right = Read-FakeADAnd $State }
    }
    $left
}

function Read-FakeADAnd($State) {
    # and := unary (-and unary)*
    $left = Read-FakeADUnary $State
    while ((Get-FakeADToken $State) -eq '-and') {
        $State.Position++
        $left = @{ Kind = 'and'; Left = $left; Right = Read-FakeADUnary $State }
    }
    $left
}

function Read-FakeADUnary($State) {
    # unary := -not unary | ( expression ) | Attribute operator value
    $token = Get-FakeADToken $State
    if ($token -eq '-not') {
        $State.Position++
        return @{ Kind = 'not'; Operand = Read-FakeADUnary $State }
    }
    if ($token -eq '(') {
        $State.Position++
        $inner = Read-FakeADExpression $State
        if ((Get-FakeADToken $State) -ne ')') { throw "Error parsing query: '$($State.Filter)'" }
        $State.Position++
        return $inner
    }
    $attribute = $token
    $operator = $State.Tokens[$State.Position + 1]
    $value = $State.Tokens[$State.Position + 2]
    $State.Position += 3
    if ($attribute -notmatch '^(Name|SamAccountName|Description|dNSHostName|DistinguishedName|objectClass|lastLogonTimestamp|whenCreated|Enabled|OperatingSystem)$' -or $null -eq $value) { throw "Error parsing query: '$($State.Filter)'" }
    if ($operator -in '-like', '-eq' -and $value -match "^'(.*)'$") {
        return @{ Kind = 'clause'; Attribute = $attribute; Operator = $operator; Value = $Matches[1] -replace "''", "'" }
    }
    if ($operator -in '-lt', '-le', '-gt', '-ge' -and $value -match '^\d+$') {
        return @{ Kind = 'clause'; Attribute = $attribute; Operator = $operator; Value = [int64]$value }
    }
    if ($operator -in '-lt', '-le', '-gt', '-ge' -and $attribute -eq 'whenCreated' -and $value -match '^\$(\w+)$') {
        $date = if ($State.SessionState) { $State.SessionState.PSVariable.GetValue($Matches[1]) }
        if ($date -isnot [datetime]) { throw "Variable: '$($Matches[1])' found in expression: $value is not defined." }
        return @{ Kind = 'clause'; Attribute = $attribute; Operator = $operator; Value = $date }
    }
    throw "Error parsing query: '$($State.Filter)'"
}

function Test-FakeADLike {
    # AD's -like only knows the * wildcard (a literal * is \2a, a parenthesis \28 or \29, and a backslash \5c), and never
    # matches an attribute that isn't set. An LDAP filter's value comes here as it was sent, still escaped: unescaped
    # before, its \2a would be a wildcard.
    param($Value, [string]$Pattern)

    if ($null -eq $Value) { return $false }
    $parts = foreach ($part in $Pattern -split '\*') { [regex]::Escape(($part -replace '\\2a', '*' -replace '\\28', '(' -replace '\\29', ')' -replace '\\5c', '\')) }
    $regex = '^' + ($parts -join '.*') + '$'
    return [regex]::IsMatch($Value, $regex, 'IgnoreCase')
}

function Test-FakeADFilter($Tree, $Object) {
    # Like AD, a clause on an attribute that isn't set is false.
    switch ($Tree.Kind) {
        'and' { return (Test-FakeADFilter $Tree.Left $Object) -and (Test-FakeADFilter $Tree.Right $Object) }
        'or' { return (Test-FakeADFilter $Tree.Left $Object) -or (Test-FakeADFilter $Tree.Right $Object) }
        'not' { return -not (Test-FakeADFilter $Tree.Operand $Object) }
    }
    $value = $Object.($Tree.Attribute)
    if ($Tree.Operator -notin '-like', '-eq' -and $null -ne $value) {
        $value = if ($Tree.Value -is [datetime]) { [datetime]$value } else { [int64]$value }
    }
    switch ($Tree.Operator) {
        '-like' { Test-FakeADLike $value $Tree.Value }
        '-eq' { $null -ne $value -and [string]::Equals([string]$value, $Tree.Value, [System.StringComparison]::OrdinalIgnoreCase) }
        '-lt' { $null -ne $value -and $value -lt $Tree.Value }
        '-le' { $null -ne $value -and $value -le $Tree.Value }
        '-gt' { $null -ne $value -and $value -gt $Tree.Value }
        '-ge' { $null -ne $value -and $value -ge $Tree.Value }
    }
}

function Select-FakeADObject {
    # $SessionState: the caller's, for the variables a filter names.
    param([object[]]$InputObject, [string]$Filter, [System.Management.Automation.SessionState]$SessionState)

    $tree = ConvertFrom-FakeADFilter $Filter $SessionState
    foreach ($object in $InputObject) {
        if (-not $tree -or (Test-FakeADFilter $tree $object)) { $object }
    }
}
function Get-FakeADOrganizationalUnitList {
    if ($env:REPERE_FAKEAD_NO_COMMON_OU) {
        $script:OrganizationalUnits | Where-Object { $_.Name -notlike 'Communs*' }
    }
    else {
        $script:OrganizationalUnits
    }
}

function Write-FakeADLog([hashtable]$Entry) {
    # Searches of several domains log at the same time, from their own runspaces.
    if ($env:REPERE_FAKEAD_LOG) {
        $line = ($Entry | ConvertTo-Json -Compress) + [Environment]::NewLine
        [System.Threading.Monitor]::Enter($script:Store.LogLock)
        try { [System.IO.File]::AppendAllText($env:REPERE_FAKEAD_LOG, $line) }
        finally { [System.Threading.Monitor]::Exit($script:Store.LogLock) }
    }
}

function Resolve-FakeADDomain([string]$Server) {
    # -Server: a domain, or one of its DCs (dc1, its PDC, dc2 or dc3). Returns the domain's DN.
    if (-not $Server) { $Server = $script:DefaultDomain }
    $Server = $Server -replace ':3268$', ''
    # A DC's name (dc1.demo.local, the PDC) takes that DC down alone: its domain itself, and its other DCs, still answer.
    $unreachable = @("$env:REPERE_FAKEAD_UNREACHABLE" -split ';' | Where-Object { $_ })
    $down = $unreachable -contains $Server
    if ($Server -match '^dc[1-3]\.' -and $script:Domains.Contains($Server.Substring(4))) { $Server = $Server.Substring(4) }
    if ($down -or -not $script:Domains.Contains($Server) -or $unreachable -contains $Server) {
        throw [ADServerDownException]::new('Unable to contact the server. This may be because this server does not exist, it is currently down, or it does not have the Active Directory Web Services running.')
    }
    foreach ($pair in "$env:REPERE_FAKEAD_SLOW" -split ';') {
        $domain, $milliseconds = $pair -split '=', 2
        if ($domain.Trim() -eq $Server -and [int]::TryParse("$milliseconds", [ref]$null)) { Start-Sleep -Milliseconds ([int]$milliseconds) }
    }
    $script:Domains[$Server]
}

function Test-FakeADInDomain([string]$DistinguishedName, [string]$DomainDN) {
    # demo.local's DN ends nord's DNs too, so the domain is the longest DN that ends the object's.
    $owner = $script:Domains.Values |
        Where-Object { $DistinguishedName.EndsWith(",$_", [System.StringComparison]::OrdinalIgnoreCase) } |
        Sort-Object Length -Descending |
        Select-Object -First 1
    $owner -eq $DomainDN
}

function Find-FakeADComputer([string]$Identity, [string]$DomainDN) {
    # A computer of another domain isn't found, as in the real AD.
    $computer = $script:Store.Computers | Where-Object { $_.DistinguishedName -eq $Identity -and (Test-FakeADInDomain $_.DistinguishedName $DomainDN) }
    if (-not $computer) { throw "Cannot find an object with identity: '$Identity' under: '$DomainDN'." }
    $computer
}

function Add-FakeADMembership($Copy, [string]$DomainDN, [int]$PrimaryRid) {
    # MemberOf: the direct groups of the domain asked, as a DC that isn't a global catalog knows them. tokenGroups:
    # every security group it belongs to, nested ones included, but the domain local ones of other domains.
    $direct = @($script:Store.Groups | Where-Object { $_.Members -contains $Copy.DistinguishedName -and (Test-FakeADInDomain $_.DistinguishedName $DomainDN) })
    $primary = $script:Store.Groups | Where-Object { $_.SID -like "*-$PrimaryRid" -and (Test-FakeADInDomain $_.DistinguishedName $DomainDN) }
    $counts = { param($group) $group.GroupCategory -eq 'Security' -and ($group.GroupScope -ne 'DomainLocal' -or (Test-FakeADInDomain $group.DistinguishedName $DomainDN)) }
    $security = [System.Collections.Generic.List[object]]::new()
    $listing = @($script:Store.Groups | Where-Object { $_.Members -contains $Copy.DistinguishedName })
    foreach ($group in @($listing) + @($primary)) { if ((& $counts $group) -and -not $security.Contains($group)) { $security.Add($group) } }
    for ($i = 0; $i -lt $security.Count; $i++) {
        foreach ($outer in $script:Store.Groups) {
            if ((& $counts $outer) -and $outer.Members -contains $security[$i].DistinguishedName -and -not $security.Contains($outer)) { $security.Add($outer) }
        }
    }
    $Copy | Add-Member MemberOf @($direct | ForEach-Object DistinguishedName) -Force
    $Copy | Add-Member PrimaryGroup $primary.DistinguishedName -Force
    $Copy | Add-Member tokenGroups @($security | ForEach-Object SID) -Force
    $Copy
}

function Test-FakeADAsked([string[]]$Properties, [string[]]$Names) {
    # By name, or with *. What's costly to work out (a search's memberships) is only for those that ask.
    [bool]@($Properties | Where-Object { $_ -eq '*' -or $Names -contains $_ }).Count
}

function Select-FakeADProperty {
    # As a Get-AD… cmdlet returns it: its default properties ($DefaultProperties[$Kind]), then those asked for, each
    # under the name asked ($FakeADAliases), $null for one the object hasn't. * adds every property but the constructed
    # ones, which come only by name. Never the fake's own ($FakeOnlyProperties).
    param(
        [Parameter(ValueFromPipeline)]$InputObject,
        [Parameter(Mandatory, Position = 0)][string]$Kind,
        [Parameter(Position = 1)][string[]]$Properties
    )

    begin {
        $all = $Properties -contains '*'
        $named = @($Properties | Where-Object { $_ -and $_ -ne '*' })
        $defaults = $script:DefaultProperties[$Kind]
        $fakeOnly = if ($Kind -eq 'Group') { @($script:FakeOnlyProperties | Where-Object { $_ -ne 'Members' }) } else { $script:FakeOnlyProperties }
    }
    process {
        if ($null -eq $InputObject) { return }
        $stored = $InputObject.PSObject.Properties
        # [ordered]: case-insensitive, as property names are.
        $out = [ordered]@{}
        # The values as they are: assigned, not output (an if's output would unroll an array of one, MemberOf's).
        foreach ($name in $defaults) {
            $property = $stored[$name]
            if ($property) { $out[$name] = $property.Value } else { $out[$name] = $null }
        }
        if ($all) {
            foreach ($property in $stored) {
                if ($fakeOnly -notcontains $property.Name -and $script:ConstructedProperties -notcontains $property.Name -and -not $out.Contains($property.Name)) {
                    $out[$property.Name] = $property.Value
                }
            }
        }
        foreach ($name in $named) {
            $property = $stored[$name]
            if ($property -and $fakeOnly -notcontains $property.Name) {
                if (-not $out.Contains($property.Name)) { $out[$property.Name] = $property.Value }
                continue
            }
            $alias = $script:FakeADAliases[$name]
            $property = if ($alias) { $stored[$alias] }
            if ($property) { $out[$name] = $property.Value } else { $out[$name] = $null }
        }
        [pscustomobject]$out
    }
}

function Assert-FakeADBaseSearch([string[]]$Properties) {
    # AD computes tokenGroups for one object only, and refuses a search that asks for it.
    if ($Properties -contains 'tokenGroups') { throw 'The requested search operation is only supported for base searches' }
}

function Find-FakeADGroup([string]$Identity, [string]$DomainDN) {
    $group = $script:Store.Groups | Where-Object { ($_.DistinguishedName -eq $Identity -or $_.SID -eq $Identity) -and (Test-FakeADInDomain $_.DistinguishedName $DomainDN) }
    if (-not $group) { throw "Cannot find an object with identity: '$Identity' under: '$DomainDN'." }
    $group
}

function Get-FakeADChildObject([string]$ParentDN) {
    $script:Store.ChildObjects | Where-Object { $_.DistinguishedName.Substring($_.DistinguishedName.IndexOf(',') + 1) -eq $ParentDN }
}

function Remove-FakeADComputer([string]$Identity, [string]$DomainDN, [switch]$Recursive) {
    $computer = Find-FakeADComputer $Identity $DomainDN
    if ($computer.ProtectedFromAccidentalDeletion) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    if ($computer.PSObject.Properties['DenyWrite'] -and $computer.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $children = @(Get-FakeADChildObject $Identity)
    if ($children.Count -and -not $Recursive) {
        throw [ADException]::new('The directory service can perform the requested operation only on a leaf object', 8213)
    }
    $script:Store.ChildObjects = @($script:Store.ChildObjects | Where-Object { $children -notcontains $_ })
    # Replaced, not changed in place: a search may be reading the current list from another runspace.
    $script:Store.Computers = @($script:Store.Computers | Where-Object { $_ -ne $computer })
}

# What a tombstone keeps of a user when the Recycle Bin is off ([MS-ADTS] 3.1.1.5.5.6.1 and its list of attributes
# always kept): its identity (objectGUID, objectSid, sAMAccountName), userAccountControl, name and when it was created.
# Every link goes, both ways: its groups (memberOf), its manager and its reports.
$script:TombstoneKept = 'Name', 'ObjectClass', 'ObjectGUID', 'SID', 'SamAccountName', 'userAccountControl', 'whenCreated'
# What a reanimated tombstone comes back without: the user's attributes the fake has that a tombstone doesn't keep.
$script:TombstoneLost = 'DisplayName', 'GivenName', 'Surname', 'mail', 'UserPrincipalName', 'Title', 'Department', 'Description', 'Company', 'Office',
    'EmployeeID', 'OfficePhone', 'MobilePhone', 'HomeDirectory', 'HomeDrive', 'ProfilePath', 'ScriptPath', 'Manager', 'adminCount', 'msExchRecipientTypeDetails',
    'mS-DS-ConsistencyGuid'

function Remove-FakeADUser([string]$Identity, [string]$DomainDN, [switch]$Recursive) {
    # As a DC deletes a user: refused when protected (the Deny ACEs the protection adds) or without the right, and,
    # without -Recursive (the tree delete control), when it holds objects. Then it goes to CN=Deleted Objects, renamed
    # « name\0ADEL:guid », with lastKnownParent: whole, its links kept (Recycle Bin on), or as a tombstone. Its groups no
    # longer list it, and its reports have no manager: AD shows a deleted object's links to no one.
    $user = Find-FakeADUser $Identity $DomainDN
    if ($user.ProtectedFromAccidentalDeletion) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    if ($user.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $dn = $user.DistinguishedName
    $children = @(Get-FakeADChildObject $dn)
    if ($children.Count -and -not $Recursive) {
        throw [ADException]::new('The directory service can perform the requested operation only on a leaf object', 8213)
    }
    $groups = @($script:Store.Groups | Where-Object { $_.Members -contains $dn })
    $reports = @($script:Store.Users | Where-Object { $_.Manager -eq $dn })
    $copy = Add-FakeADUserComputed (Add-FakeADMembership ($user | Select-Object *) $DomainDN 513) @('*')
    $copy.PSObject.Properties.Remove('tokenGroups')
    if (-not $script:Store.RecycleBin) { $copy = $copy | Select-Object $script:TombstoneKept }
    $parent = $dn.Substring($dn.IndexOf(',') + 1)
    $copy | Add-Member DistinguishedName "CN=$($user.Name)\0ADEL:$($user.ObjectGUID),CN=Deleted Objects,$DomainDN" -Force
    $copy | Add-Member Name "$($user.Name)`nDEL:$($user.ObjectGUID)" -Force
    $copy | Add-Member isDeleted $true -Force
    $copy | Add-Member lastKnownParent $parent -Force
    if (-not $script:Store.RecycleBin) { $copy | Add-Member isRecycled $true -Force }
    # What Restore-ADObject puts back.
    $copy | Add-Member FakeSaved @{ User = $user; Groups = @($groups | ForEach-Object DistinguishedName); Reports = @($reports | ForEach-Object DistinguishedName) } -Force
    foreach ($group in $groups) { $group.Members = @($group.Members | Where-Object { $_ -ne $dn }) }
    foreach ($report in $reports) { $report.Manager = $null }
    foreach ($group in @($script:Store.Groups | Where-Object { $_.ManagedBy -eq $dn })) { $group.ManagedBy = $null }
    $script:Store.ChildObjects = @($script:Store.ChildObjects | Where-Object { $children -notcontains $_ })
    $script:Store.Users = @($script:Store.Users | Where-Object { $_ -ne $user })
    $script:Store.Deleted = @($script:Store.Deleted) + $copy
}

function Find-FakeADDeleted([string]$Identity, [string]$DomainDN) {
    # By its objectGUID or its DN in CN=Deleted Objects.
    $script:Store.Deleted | Where-Object { ("$($_.ObjectGUID)" -eq $Identity -or $_.DistinguishedName -eq $Identity) -and (Test-FakeADInDomain $_.DistinguishedName $DomainDN) }
}

function Test-FakeLdapUser($User, [string]$Filter) {
    # The filters the Utilisateurs page builds, and nothing else. anr matches the start of the first name, last name,
    # display name or login, or of « first last »: not the email, which a real DC's default ANR attributes leave out.
    # An OR inside the AND: whether one of its clauses matches, then taken out of it; a NOT: whether it doesn't.
    foreach ($inner in [regex]::Matches($Filter, '\(\|(?:\([^()]+\))+\)')) {
        if (-not @([regex]::Matches($inner.Value, '\([^()|]+\)') | Where-Object { Test-FakeLdapUser $User $_.Value }).Count) { return $false }
        $Filter = $Filter.Replace($inner.Value, '')
    }
    foreach ($inner in [regex]::Matches($Filter, '\(!(\([^()]+\))\)')) {
        if (Test-FakeLdapUser $User $inner.Groups[1].Value) { return $false }
        $Filter = $Filter.Replace($inner.Value, '')
    }
    foreach ($clause in [regex]::Matches($Filter, '\(([^()&|!]+)\)')) {
        $text = $clause.Groups[1].Value
        # As sent ($raw) for the -like clauses, which unescape it themselves (Test-FakeADLike); unescaped for the others.
        $raw = if ($text -match '^[^=<>]+[<>]?=(.*)$') { $Matches[1] } else { '' }
        $value = $raw -replace '\\2a', '*' -replace '\\28', '(' -replace '\\29', ')' -replace '\\5c', '\'
        $matched = switch -Regex ($text) {
            '^objectCategory=person$' { $true }
            '^objectClass=user$' { $true }
            '^anr=' {
                $candidates = @($User.GivenName, $User.Surname, $User.DisplayName, $User.SamAccountName, "$($User.GivenName) $($User.Surname)", "$($User.Surname) $($User.GivenName)")
                [bool]@($candidates | Where-Object { $_ -and $_.StartsWith($value, [System.StringComparison]::OrdinalIgnoreCase) }).Count
            }
            '^lockoutTime>=1$' { [int64]$User.lockoutTime -ge 1 }
            '^userAccountControl:1\.2\.840\.113556\.1\.4\.803:=2$' { -not $User.Enabled }
            '^description=' { Test-FakeADLike $User.Description $raw }
            '^distinguishedName=' { $User.DistinguishedName -eq $value }
            '^sAMAccountName=' { $User.SamAccountName -eq $value }
            '^userPrincipalName=' { Test-FakeADLike $User.UserPrincipalName $raw }
            '^mail=' { Test-FakeADLike $User.mail $raw }
            '^displayName=' { $User.DisplayName -and $User.DisplayName -eq $value }
            '^name=' { $User.Name -eq $value }
            '^memberOf=' { [bool]@($script:Store.Groups | Where-Object { $_.DistinguishedName -eq $value -and $_.Members -contains $User.DistinguishedName }).Count }
            default { throw "Error parsing query: '$Filter'" }
        }
        if (-not $matched) { return $false }
    }
    $true
}

function Find-FakeADUser([string]$Identity, [string]$DomainDN) {
    # By its DN, or its objectGUID (as Remove-UserFromAD looks for it once deleted).
    $user = $script:Store.Users | Where-Object { ($_.DistinguishedName -eq $Identity -or "$($_.ObjectGUID)" -eq $Identity) -and (Test-FakeADInDomain $_.DistinguishedName $DomainDN) }
    if (-not $user) { throw "Cannot find an object with identity: '$Identity' under: '$DomainDN'." }
    $user
}

function Add-FakeADUserComputed($Copy, [string[]]$Properties) {
    # What AD computes or links: directReports is a back link; msDS-ReplAttributeMetaData and msDS-ResultantPSO are
    # constructed, so they come only by name. A real DC sends each metadata value as XML ending with a NUL character,
    # which readers strip.
    $uac = 0x200 -bor $(if (-not $Copy.Enabled) { 0x2 } else { 0 }) -bor $(if ($Copy.PasswordNeverExpires) { 0x10000 } else { 0 })
    $Copy | Add-Member userAccountControl $uac -Force
    # Utilisateurs du domaine (513) for every user here.
    if (-not $Copy.PSObject.Properties['PrimaryGroupID']) { $Copy | Add-Member PrimaryGroupID 513 }
    if ($Properties -contains '*' -or $Properties -contains 'directReports') {
        $dn = $Copy.DistinguishedName
        $Copy | Add-Member directReports @($script:Store.Users | Where-Object { $_.Manager -eq $dn } | ForEach-Object DistinguishedName) -Force
    }
    if ($Properties -contains 'msDS-ReplAttributeMetaData') {
        $changed = ([datetime]$Copy.UacChanged).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        $Copy | Add-Member 'msDS-ReplAttributeMetaData' @(
            "<DS_REPL_ATTR_META_DATA>`n`t<pszAttributeName>userAccountControl</pszAttributeName>`n`t<dwVersion>4</dwVersion>`n`t<ftimeLastOriginatingChange>$changed</ftimeLastOriginatingChange>`n</DS_REPL_ATTR_META_DATA>`n`0"
            "<DS_REPL_ATTR_META_DATA>`n`t<pszAttributeName>description</pszAttributeName>`n`t<dwVersion>1</dwVersion>`n`t<ftimeLastOriginatingChange>2024-01-10T15:00:00Z</ftimeLastOriginatingChange>`n</DS_REPL_ATTR_META_DATA>`n`0"
        ) -Force
    }
    if ($Properties -contains 'msDS-ResultantPSO') { $Copy | Add-Member 'msDS-ResultantPSO' $script:FakeResultantPso[[string]$Copy.SamAccountName] -Force }
    $Copy
}

function Get-ADUser {
    [CmdletBinding(DefaultParameterSetName = 'Filter')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Filter')]
        [string]$LDAPFilter,

        [Parameter(Mandatory, ParameterSetName = 'Identity')]
        [string]$Identity,

        # Logged, for the tests that check a search is bounded.
        [Parameter(ParameterSetName = 'Filter')]
        [int]$ResultSetSize = [int]::MaxValue,

        [string[]]$Properties,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADUser'; LDAPFilter = $LDAPFilter; Identity = $Identity; Server = $Server
                       ResultSetSize = $(if ($PSBoundParameters.ContainsKey('ResultSetSize')) { $ResultSetSize }) }
    $domainDN = Resolve-FakeADDomain $Server
    if ($Identity) {
        $user = Find-FakeADUser $Identity $domainDN
        if ($Properties -contains 'tokenGroups' -and $user.DenyTokenGroups) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
        $copy = Add-FakeADMembership ($user | Select-Object *) $domainDN 513
        return Add-FakeADUserComputed $copy $Properties | Select-FakeADProperty User $Properties
    }
    Assert-FakeADBaseSearch $Properties
    $membership = Test-FakeADAsked $Properties 'MemberOf', 'PrimaryGroup'
    $script:Store.Users | Where-Object { (Test-FakeADInDomain $_.DistinguishedName $domainDN) -and (Test-FakeLdapUser $_ $LDAPFilter) } |
        Select-Object -First $ResultSetSize | ForEach-Object {
            $copy = $_ | Select-Object *
            if ($membership) { $copy = Add-FakeADMembership $copy $domainDN 513 }
            Add-FakeADUserComputed $copy $Properties
        } | Select-FakeADProperty User $Properties
}

function Unlock-ADAccount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Unlock-ADAccount'; Identity = $Identity; Server = $Server }
    $user = Find-FakeADUser $Identity (Resolve-FakeADDomain $Server)
    if ($user.DenyWrite) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    $user.LockedOut = $false
    $user.lockoutTime = 0
}

function Set-ADAccountPassword {
    # Like a domain whose policy wants at least 10 characters. The password itself is never logged: only its length.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [switch]$Reset,
        [securestring]$NewPassword,
        [string]$Server
    )

    $length = if ($NewPassword) { $NewPassword.Length } else { 0 }
    Write-FakeADLog @{ Command = 'Set-ADAccountPassword'; Identity = $Identity; Reset = [bool]$Reset; Length = $length; Server = $Server }
    $user = Find-FakeADUser $Identity (Resolve-FakeADDomain $Server)
    if ($user.DenyWrite) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    if ($length -lt 10) { throw 'The password does not meet the length, complexity, or history requirement of the domain.' }
    $user.PasswordLastSet = Get-Date
    $user.PasswordExpired = $false
    $user.'msDS-UserPasswordExpiryTimeComputed' = if ($user.PasswordNeverExpires) { [int64]::MaxValue } else { (Get-Date).AddDays(90).ToFileTime() }
}

# The attributes Set-ADUser's -Replace and -Clear change (Propriétés' Modifier…, #138), by their LDAP name in lower
# case: the property the fake user keeps it as, and the most characters AD takes (the schema's rangeUpper; 0: none).
$script:FakeUserAttributes = @{
    givenname = 'GivenName', 64; sn = 'Surname', 64; displayname = 'DisplayName', 256; mail = 'mail', 256; employeeid = 'EmployeeID', 16
    title = 'Title', 128; department = 'Department', 64; company = 'Company', 64; physicaldeliveryofficename = 'Office', 128; manager = 'Manager', 0
    telephonenumber = 'OfficePhone', 64; mobile = 'MobilePhone', 64; description = 'Description', 1024
    homedirectory = 'HomeDirectory', 0; homedrive = 'HomeDrive', 0; profilepath = 'ProfilePath', 0; scriptpath = 'ScriptPath', 0
}

function Set-ADUser {
    # Like AD's one LDAP modify, written whole or not at all. Refused: a user the current one can't change (DenyWrite),
    # an attribute it has no right on (DenyAttributes), a value longer than AD takes, a manager that isn't a user, and
    # ChangePasswordAtLogon for a password that never expires.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [bool]$ChangePasswordAtLogon,
        [hashtable]$Replace,
        [string[]]$Clear,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Set-ADUser'; Identity = $Identity; ChangePasswordAtLogon = $ChangePasswordAtLogon; Server = $Server
                       Replace = $(if ($Replace) { @($Replace.Keys | Sort-Object | ForEach-Object { "$_=$($Replace[$_])" }) -join ';' }); Clear = $Clear -join ',' }
    $user = Find-FakeADUser $Identity (Resolve-FakeADDomain $Server)
    if ($user.DenyWrite) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    $denied = @($user.PSObject.Properties['DenyAttributes'] | ForEach-Object { $_.Value })
    $writes = @(@($Replace.Keys) + @($Clear) | Where-Object { $_ })
    foreach ($name in $writes) {
        $attribute = $script:FakeUserAttributes[$name.ToLowerInvariant()]
        if (-not $attribute) { throw "The specified directory service attribute or value does not exist: $name" }
        if ($denied -contains $name) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
        if ($Replace -and $Replace.ContainsKey($name)) {
            $value = [string]$Replace[$name]
            if ($attribute[1] -and $value.Length -gt $attribute[1]) { throw 'A value for the attribute was not in the acceptable range of values' }
            if ($name -eq 'manager' -and -not @($script:Store.Users | Where-Object DistinguishedName -eq $value).Count) { throw 'The name reference is invalid' }
        }
    }
    foreach ($name in $writes) {
        $user.($script:FakeUserAttributes[$name.ToLowerInvariant()][0]) = if ($Replace -and $Replace.ContainsKey($name)) { [string]$Replace[$name] } else { $null }
    }
    if ($ChangePasswordAtLogon -and $user.PasswordNeverExpires) {
        throw "ChangePasswordAtLogon can not be set to `$true for an account that also has the PasswordNeverExpires property set to true."
    }
    if ($ChangePasswordAtLogon) {
        $user.PasswordLastSet = $null
        $user.PasswordExpired = $true
        $user.'msDS-UserPasswordExpiryTimeComputed' = 0
    }
}

function Get-ADForest {
    # Only the domain list Repère reads.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Current', Justification = 'Same parameters as the real cmdlet.')]
    [CmdletBinding()]
    param(
        [string]$Current,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADForest'; Server = $Server }
    $null = Resolve-FakeADDomain $Server
    [pscustomobject]@{ Name = $script:DefaultDomain; Domains = @($script:Domains.Keys) }
}

function Get-ADDomain {
    [CmdletBinding()]
    param(
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADDomain'; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    $root = if ($Server) { $Server } else { $script:DefaultDomain }
    $name = @($script:Domains.Keys | Where-Object { $script:Domains[$_] -eq $domainDN })[0]
    [pscustomobject]@{ DistinguishedName = $domainDN; DNSRoot = $root; ComputersContainer = "CN=Computers,$domainDN"; PDCEmulator = "dc1.$root"; DomainSID = $script:DomainSids[$name] }
}

function Get-ADComputer {
    [CmdletBinding(DefaultParameterSetName = 'Filter')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Filter')]
        [string]$Filter,

        [Parameter(Mandatory, ParameterSetName = 'LDAPFilter')]
        [string]$LDAPFilter,

        [Parameter(Mandatory, ParameterSetName = 'Identity')]
        [string]$Identity,

        [Parameter(ParameterSetName = 'Filter')]
        [string]$SearchBase,

        # Logged, for the tests that check a search is bounded.
        [Parameter(ParameterSetName = 'Filter')]
        [Parameter(ParameterSetName = 'LDAPFilter')]
        [int]$ResultSetSize = [int]::MaxValue,

        [string[]]$Properties,

        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADComputer'; Filter = $Filter; LDAPFilter = $LDAPFilter; Identity = $Identity; SearchBase = $SearchBase; Server = $Server
                       ResultSetSize = $(if ($PSBoundParameters.ContainsKey('ResultSetSize')) { $ResultSetSize }) }
    $domainDN = Resolve-FakeADDomain $Server
    if ($Identity) {
        $computer = Find-FakeADComputer $Identity $domainDN
        return Add-FakeADMembership ($computer | Select-Object *) $domainDN $computer.PrimaryGroupID | Select-FakeADProperty Computer $Properties
    }
    Assert-FakeADBaseSearch $Properties
    $membership = Test-FakeADAsked $Properties 'MemberOf', 'PrimaryGroup'
    $copy = { process { if ($membership) { Add-FakeADMembership ($_ | Select-Object *) $domainDN $_.PrimaryGroupID } else { $_ } } }
    if ($LDAPFilter) {
        return $script:Store.Computers | Where-Object {
            (Test-FakeADInDomain $_.DistinguishedName $domainDN) -and (Test-FakeLdapMember ([pscustomobject]@{ DistinguishedName = $_.DistinguishedName; ObjectClass = 'computer'; Name = $_.Name; sAMAccountName = $_.SamAccountName; PrimaryGroupID = $_.PrimaryGroupID }) $LDAPFilter $domainDN)
        } | Select-Object -First $ResultSetSize | & $copy | Select-FakeADProperty Computer $Properties
    }
    $computers = $script:Store.Computers | Where-Object { Test-FakeADInDomain $_.DistinguishedName $domainDN }
    if ($SearchBase) {
        $ouDNs = @(Get-FakeADOrganizationalUnitList | Where-Object { Test-FakeADInDomain $_.DistinguishedName $domainDN }).DistinguishedName
        if ($SearchBase -ne $domainDN -and $ouDNs -notcontains $SearchBase) {
            throw "Directory object not found: '$SearchBase'"
        }
        $computers = $computers | Where-Object { $_.DistinguishedName.EndsWith(",$SearchBase", [System.StringComparison]::OrdinalIgnoreCase) }
    }
    Select-FakeADObject $computers $Filter $PSCmdlet.SessionState | Select-Object -First $ResultSetSize | & $copy | Select-FakeADProperty Computer $Properties
}

function Get-ADOrganizationalUnit {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Filter,

        [string[]]$Properties,

        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADOrganizationalUnit'; Filter = $Filter; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    Select-FakeADObject @(Get-FakeADOrganizationalUnitList | Where-Object { Test-FakeADInDomain $_.DistinguishedName $domainDN }) $Filter |
        Select-FakeADProperty OrganizationalUnit $Properties
}

function Test-FakeLdapMember($Object, [string]$Filter, [string]$DomainDN, [switch]$GlobalCatalog) {
    # The LDAP filters of a group's Propriétés and of the selection's groups, and nothing else. memberOf is known where
    # the group's member list is: a DC of its domain, or the global catalog for a universal one. A filter that starts
    # with (| matches when any of its clauses does; otherwise all of them must, a (!(…)) inside must not, and a
    # (|(…)(…)) inside must.
    $any = $Filter.StartsWith('(|')
    if (-not $any) {
        foreach ($inner in [regex]::Matches($Filter, '\(!(\([^()]+\))\)')) {
            if (Test-FakeLdapMember $Object $inner.Groups[1].Value $DomainDN -GlobalCatalog:$GlobalCatalog) { return $false }
            $Filter = $Filter.Replace($inner.Value, '')
        }
        foreach ($inner in [regex]::Matches($Filter, '\(\|(?:\([^()]+\))+\)')) {
            if (-not (Test-FakeLdapMember $Object $inner.Value $DomainDN -GlobalCatalog:$GlobalCatalog)) { return $false }
            $Filter = $Filter.Replace($inner.Value, '')
        }
    }
    foreach ($clause in [regex]::Matches($Filter, '\(([^()&|!]+)\)')) {
        $text = $clause.Groups[1].Value
        $value = if ($text -match '^[^=]+=(.*)$') { $Matches[1] } else { '' }
        # A value that ends with a * not escaped (\2a) is the start of one: name=jul*.
        $starts = $value.Length -gt 1 -and $value.EndsWith('*')
        if ($starts) { $value = $value.Substring(0, $value.Length - 1) }
        $value = $value -replace '\\2a', '*' -replace '\\28', '(' -replace '\\29', ')' -replace '\\5c', '\'
        # A user's primary group is always Utilisateurs du domaine (513); a group has none.
        $primaryGroup = if ($Object.PSObject.Properties['PrimaryGroupID']) { $Object.PrimaryGroupID } elseif ($Object.ObjectClass -eq 'user') { 513 }
        $matched = switch -Regex ($text) {
            '^memberOf=' {
                [bool]@($script:Store.Groups | Where-Object {
                    $_.DistinguishedName -eq $value -and $_.Members -contains $Object.DistinguishedName -and
                    $(if ($GlobalCatalog) { $_.GroupScope -eq 'Universal' } else { Test-FakeADInDomain $_.DistinguishedName $DomainDN })
                }).Count
            }
            # Has one at all; break: switch -Regex would also run the next case, and two answers count as a match.
            '^primaryGroupID=\*$' { $null -ne $primaryGroup; break }
            '^primaryGroupID=' { $null -ne $primaryGroup -and "$primaryGroup" -eq $value }
            # Users and computers (a computer is a user to AD).
            '^objectClass=user$' { $Object.ObjectClass -in 'user', 'computer' }
            '^(name|sAMAccountName|displayName|givenName|sn)=' {
                $actual = [string]$Object.(@{ name = 'Name'; sAMAccountName = 'sAMAccountName'; displayName = 'DisplayName'; givenName = 'GivenName'; sn = 'Surname' }[$Matches[1]])
                if ($starts) { $actual -and $actual.StartsWith($value, [System.StringComparison]::OrdinalIgnoreCase) } else { $actual -eq $value }
            }
            '^distinguishedName=' { $Object.DistinguishedName -eq $value }
            '^anr=' { [bool]@($Object.Name, $Object.sAMAccountName, $Object.GivenName, $Object.Surname | Where-Object { $_ -and $_.StartsWith($value, [System.StringComparison]::OrdinalIgnoreCase) }).Count }
            default { throw "Error parsing query: '$Filter'" }
        }
        if ($any -and $matched) { return $true }
        if (-not $any -and -not $matched) { return $false }
    }
    -not $any
}

function Get-ADObject {
    # Only what Repère asks for. -Server <dc>:3268 with -SearchBase '': the whole forest, from the global catalog.
    [CmdletBinding()]
    param(
        [string]$Identity,
        [string]$Filter,
        [string]$LDAPFilter,
        [string]$SearchBase,
        [string]$SearchScope,
        [string[]]$Properties,
        [int]$ResultSetSize = [int]::MaxValue,
        [switch]$IncludeDeletedObjects,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADObject'; Identity = $Identity; Filter = $Filter; LDAPFilter = $LDAPFilter; SearchBase = $SearchBase; SearchScope = $SearchScope
                       ResultSetSize = $(if ($PSBoundParameters.ContainsKey('ResultSetSize')) { $ResultSetSize }); IncludeDeletedObjects = [bool]$IncludeDeletedObjects; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    $memberOf = Test-FakeADAsked $Properties 'MemberOf'
    $complete = {
        process {
            $copy = $_ | Select-Object *
            if ($copy.ObjectClass -eq 'user') { $copy | Add-Member PrimaryGroupID 513 -Force }
            if ($copy.ObjectClass -eq 'group') { $copy | Add-Member member @($copy.Members) -Force }
            if ($memberOf) {
                $dn = $copy.DistinguishedName
                $copy | Add-Member MemberOf @($script:Store.Groups | Where-Object { $_.Members -contains $dn -and (Test-FakeADInDomain $_.DistinguishedName $domainDN) } | ForEach-Object DistinguishedName) -Force
            }
            $copy
        }
    }
    # The forest's lifetimes: tombstoneLifetime set, as in a forest created since Windows Server 2003 SP1, and
    # msDS-deletedObjectLifetime not, which then is the tombstone's ([MS-ADTS] 3.1.1.1.5.1).
    if ($Identity -eq "CN=Directory Service,CN=Windows NT,CN=Services,$script:ConfigurationDN") {
        return [pscustomobject]@{ Name = 'Directory Service'; DistinguishedName = $Identity; ObjectClass = 'nTDSService'; tombstoneLifetime = 180; 'msDS-deletedObjectLifetime' = $null } |
            Select-FakeADProperty Object $Properties
    }
    if ($Identity -and $IncludeDeletedObjects) {
        $deleted = Find-FakeADDeleted $Identity $domainDN
        if ($deleted) { return $deleted | Select-FakeADProperty Object $Properties }
    }
    $globalCatalog = $Server -match ':3268$'
    if (-not $Identity) { Assert-FakeADBaseSearch $Properties }
    if ($LDAPFilter -match '^\(&\(objectClass=msFVE-RecoveryInformation\)\(name=\*\{([0-9A-F-]+)\*\)\)$') {
        # ID de clé BitLocker: the name holds {<the ID's start>.
        $id = $Matches[1]
        return $script:Store.ChildObjects | Where-Object {
            $_.ObjectClass -eq 'msFVE-RecoveryInformation' -and $_.Name -like "*{$id*" -and (Test-FakeADInDomain $_.DistinguishedName $domainDN)
        } | Select-Object -First $ResultSetSize | Select-FakeADProperty Object $Properties
    }
    if ($LDAPFilter) {
        $objects = @($script:Store.Users) + @($script:Store.Computers) + @($script:Store.Groups)
        return $objects | Where-Object { ($globalCatalog -or (Test-FakeADInDomain $_.DistinguishedName $domainDN)) -and (Test-FakeLdapMember $_ $LDAPFilter $domainDN -GlobalCatalog:$globalCatalog) } |
            Select-Object -First $ResultSetSize | & $complete | Select-FakeADProperty Object $Properties
    }
    if ($Identity) {
        $user = $script:Store.Users | Where-Object { ($_.DistinguishedName -eq $Identity -or "$($_.ObjectGUID)" -eq $Identity) -and (Test-FakeADInDomain $_.DistinguishedName $domainDN) }
        $group = $script:Store.Groups | Where-Object { $_.DistinguishedName -eq $Identity -and (Test-FakeADInDomain $_.DistinguishedName $domainDN) }
        $found = if ($user) { $user } elseif ($group) { $group } else { Find-FakeADComputer $Identity $domainDN }
        return $found | & $complete | Select-FakeADProperty Object $Properties
    }
    if ($SearchScope -ne 'OneLevel') { throw 'The fake AD only lists the objects directly under a computer or a user (-SearchScope OneLevel).' }
    if (-not ($script:Store.Users | Where-Object { $_.DistinguishedName -eq $SearchBase -and (Test-FakeADInDomain $_.DistinguishedName $domainDN) })) {
        $null = Find-FakeADComputer $SearchBase $domainDN
    }
    Select-FakeADObject @(Get-FakeADChildObject $SearchBase) $Filter | Select-FakeADProperty Object $Properties
}

function Get-ADRootDSE {
    [CmdletBinding()]
    param([string]$Server)

    Write-FakeADLog @{ Command = 'Get-ADRootDSE'; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    [pscustomobject]@{ defaultNamingContext = $domainDN; rootDomainNamingContext = 'DC=demo,DC=local'; configurationNamingContext = $script:ConfigurationDN }
}

function Get-ADOptionalFeature {
    # The forest's Recycle Bin: EnabledScopes lists where it's on (none when off), as the real cmdlet's does.
    [CmdletBinding()]
    param([string]$Identity, [string]$Filter, [string]$Server)

    Write-FakeADLog @{ Command = 'Get-ADOptionalFeature'; Identity = $Identity; Filter = $Filter; Server = $Server }
    $null = Resolve-FakeADDomain $Server
    $partitions = "CN=Partitions,$script:ConfigurationDN"
    [pscustomobject]@{
        Name = 'Recycle Bin Feature'; FeatureGUID = [guid]'766ddcd8-acd0-445e-f3b9-a7f9b6744f2a'; FeatureScope = @('ForestOrConfigurationSet')
        DistinguishedName = "CN=Recycle Bin Feature,CN=Optional Features,CN=Directory Service,CN=Windows NT,CN=Services,$script:ConfigurationDN"
        EnabledScopes = @(if ($script:Store.RecycleBin) { $partitions })
    }
}

function Remove-ADUser {
    # Without -Recursive, as the real cmdlet has none: a user that holds objects is refused (not a leaf).
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Remove-ADUser'; Identity = $Identity; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    if ($PSCmdlet.ShouldProcess($Identity)) { Remove-FakeADUser $Identity $domainDN }
}

function Restore-ADObject {
    # A deleted user put back where it was (lastKnownParent): with its groups and its reports while the Recycle Bin
    # keeps it whole; a tombstone (Recycle Bin off) with only what it kept, no groups, manager or reports, and none of
    # the other attributes it lost ([MS-ADTS] 3.1.1.5.3.7 and 3.1.1.5.3.7.2, Undelete).
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Restore-ADObject'; Identity = $Identity; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    $deleted = Find-FakeADDeleted $Identity $domainDN
    if (-not $deleted) { throw "Cannot find an object with identity: '$Identity' under: '$domainDN'." }
    if (-not $PSCmdlet.ShouldProcess($Identity)) { return }
    $saved = $deleted.FakeSaved
    $user = $saved.User
    $dn = $user.DistinguishedName
    if ($deleted.isRecycled) {
        # The account's own values, emptied of what a tombstone doesn't keep; its fake-only settings (DenyWrite…) stay.
        $user = $user.PSObject.Copy()
        foreach ($name in $script:TombstoneLost) { if ($user.PSObject.Properties[$name]) { $user.$name = $null } }
    }
    else {
        foreach ($group in @($script:Store.Groups | Where-Object { $saved.Groups -contains $_.DistinguishedName })) { $group.Members = @($group.Members) + $dn }
        foreach ($report in @($script:Store.Users | Where-Object { $saved.Reports -contains $_.DistinguishedName })) { $report.Manager = $dn }
    }
    $script:Store.Deleted = @($script:Store.Deleted | Where-Object { $_ -ne $deleted })
    $script:Store.Users = @($script:Store.Users) + $user
}

function New-ADUser {
    # For the deletion's round trip in tests\Test-RepereAD.ps1: a disabled account with only a name and a login.
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [string]$SamAccountName,
        [Parameter(Mandatory)]
        [string]$Path,
        [switch]$PassThru,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'New-ADUser'; Name = $Name; SamAccountName = $SamAccountName; Path = $Path; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    $dn = "CN=$Name,$Path"
    if (-not (Test-FakeADInDomain $dn $domainDN)) { throw "Directory object not found: '$Path'" }
    if ($script:Store.Users | Where-Object { $_.SamAccountName -eq $SamAccountName -or $_.DistinguishedName -eq $dn }) {
        throw [ADException]::new('The specified account already exists', 1316)
    }
    if (-not $PSCmdlet.ShouldProcess($dn)) { return }
    $user = $script:Store.Users[0] | Select-Object *
    foreach ($property in $user.PSObject.Properties) { $property.Value = $null }
    $dns = (($domainDN -replace 'DC=', '') -split ',') -join '.'
    $user.Name = $Name; $user.DisplayName = $Name; $user.SamAccountName = $SamAccountName; $user.UserPrincipalName = "$SamAccountName@$dns"
    $user.DistinguishedName = $dn; $user.ObjectClass = 'user'; $user.ObjectGUID = [guid]::NewGuid(); $user.SID = "$($script:DomainSids[$dns])-$(Get-Random -Minimum 5000 -Maximum 99999)"
    $user.Enabled = $false; $user.LockedOut = $false; $user.lockoutTime = 0; $user.PasswordNeverExpires = $false; $user.PasswordExpired = $true
    $user.ProtectedFromAccidentalDeletion = $false; $user.DenyWrite = $false; $user.DenyAttributes = @(); $user.DenyTokenGroups = $false
    $user.badPwdCount = 0; $user.whenCreated = Get-Date; $user.whenChanged = Get-Date; $user.UacChanged = Get-Date
    $script:Store.Users = @($script:Store.Users) + $user
    if ($PassThru) { $user | Select-FakeADProperty User }
}

function Set-ADComputer {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Description,
        [string]$Location,
        [string]$ManagedBy,
        [string[]]$Clear,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Set-ADComputer'; Identity = $Identity; Description = $Description; Location = $Location; ManagedBy = $ManagedBy; Clear = $Clear -join ','; Server = $Server }
    $computer = Find-FakeADComputer $Identity (Resolve-FakeADDomain $Server)
    if ($computer.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    if ($Clear -contains 'Description') { $computer.Description = $null }
    elseif ($PSBoundParameters.ContainsKey('Description')) { $computer.Description = $Description }
    if ($Clear -contains 'location') { $computer.Location = $null }
    elseif ($PSBoundParameters.ContainsKey('Location')) { $computer.Location = $Location }
    if ($Clear -contains 'managedBy') { $computer.ManagedBy = $null }
    elseif ($PSBoundParameters.ContainsKey('ManagedBy')) { $computer.ManagedBy = $ManagedBy }
}

function Set-ADObject {
    # Only a computer's protection from accidental deletion.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [bool]$ProtectedFromAccidentalDeletion,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Set-ADObject'; Identity = $Identity; ProtectedFromAccidentalDeletion = $ProtectedFromAccidentalDeletion; Server = $Server }
    $computer = Find-FakeADComputer $Identity (Resolve-FakeADDomain $Server)
    if ($computer.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $computer.ProtectedFromAccidentalDeletion = $ProtectedFromAccidentalDeletion
}

function Enable-ADAccount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Enable-ADAccount'; Identity = $Identity; Server = $Server }
    $account = Find-FakeADAccount $Identity (Resolve-FakeADDomain $Server)
    if ($account.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $account.Enabled = $true
    if ($account.PSObject.Properties['UacChanged']) { $account.UacChanged = Get-Date }
}

function Find-FakeADAccount([string]$Identity, [string]$DomainDN) {
    $user = $script:Store.Users | Where-Object { $_.DistinguishedName -eq $Identity }
    if ($user) { Find-FakeADUser $Identity $DomainDN } else { Find-FakeADComputer $Identity $DomainDN }
}

function Disable-ADAccount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Disable-ADAccount'; Identity = $Identity; Server = $Server }
    $account = Find-FakeADAccount $Identity (Resolve-FakeADDomain $Server)
    if ($account.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $account.Enabled = $false
    if ($account.PSObject.Properties['UacChanged']) { $account.UacChanged = Get-Date }
}

function Remove-ADComputer {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Remove-ADComputer'; Identity = $Identity; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    if ($PSCmdlet.ShouldProcess($Identity)) { Remove-FakeADComputer $Identity $domainDN }
}

function Remove-ADObject {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [switch]$Recursive,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Remove-ADObject'; Identity = $Identity; Recursive = [bool]$Recursive; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    if (-not $PSCmdlet.ShouldProcess($Identity)) { return }
    $child = $script:Store.ChildObjects | Where-Object { $_.DistinguishedName -eq $Identity -and (Test-FakeADInDomain $_.DistinguishedName $domainDN) }
    if ($child) {
        if ($child.DenyDelete) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
        $script:Store.ChildObjects = @($script:Store.ChildObjects | Where-Object { $_ -ne $child })
    }
    elseif ($script:Store.ChildObjects | Where-Object DistinguishedName -eq $Identity) {
        throw "Cannot find an object with identity: '$Identity' under: '$domainDN'."
    }
    elseif ($script:Store.Users | Where-Object DistinguishedName -eq $Identity) {
        Remove-FakeADUser $Identity $domainDN -Recursive:$Recursive
    }
    else {
        Remove-FakeADComputer $Identity $domainDN -Recursive:$Recursive
    }
}

function Get-LapsADPassword {
    # msLAPS-EncryptedPassword is decrypted only when the user is allowed to: otherwise Password and Account are empty,
    # and DecryptionStatus is Unauthorized. Nothing for a computer without a Windows LAPS password.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingConvertToSecureStringWithPlainText', '', Justification = 'Fake passwords, returned as SecureString like the real cmdlet.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$Identity,

        [string]$Domain,

        [switch]$AsPlainText
    )

    Write-FakeADLog @{ Command = 'Get-LapsADPassword'; Identity = "$Identity"; Domain = $Domain; AsPlainText = [bool]$AsPlainText }
    $domainDN = Resolve-FakeADDomain $Domain
    foreach ($name in $Identity) {
        $computer = Find-FakeADComputer $name $domainDN
        if ($computer.'msLAPS-Password') {
            $source, $status, $content = 'CleartextPassword', 'NotApplicable', $computer.'msLAPS-Password'
        }
        elseif ($computer.'msLAPS-EncryptedPassword') {
            $content = $computer.FakeLapsDecrypted
            $source, $status = 'EncryptedPassword', $(if ($content) { 'Success' } else { 'Unauthorized' })
        }
        else {
            continue
        }
        $decoded = if ($content) { $content | ConvertFrom-Json }
        $password = if ($decoded) { if ($AsPlainText) { $decoded.p } else { ConvertTo-SecureString $decoded.p -AsPlainText -Force } }
        [pscustomobject]@{
            ComputerName        = $computer.Name
            DistinguishedName   = $computer.DistinguishedName
            Account             = if ($decoded) { $decoded.n }
            Password            = $password
            PasswordUpdateTime  = if ($decoded) { [datetime]::FromFileTimeUtc([Convert]::ToInt64($decoded.t, 16)).ToLocalTime() }
            ExpirationTimestamp = [datetime]::FromFileTime($computer.'msLAPS-PasswordExpirationTime')
            Source              = $source
            DecryptionStatus    = $status
            AuthorizedDecryptor = if ($source -eq 'EncryptedPassword') { 'DEMO\Admins LAPS' } else { 'NotApplicable' }
        }
    }
}

function Move-ADObject {
    # To an OU or its domain's default computers container, with the objects it holds.
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [string]$TargetPath,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Move-ADObject'; Identity = $Identity; TargetPath = $TargetPath; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    $computer = Find-FakeADComputer $Identity $domainDN
    if ($computer.ProtectedFromAccidentalDeletion) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    if ($computer.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $targets = @(@(Get-FakeADOrganizationalUnitList | Where-Object { Test-FakeADInDomain $_.DistinguishedName $domainDN }).DistinguishedName) + "CN=Computers,$domainDN"
    if ($targets -notcontains $TargetPath) { throw "Directory object not found: '$TargetPath'" }
    if (-not $PSCmdlet.ShouldProcess($Identity)) { return }
    $newDN = "CN=$($computer.Name),$TargetPath"
    foreach ($child in Get-FakeADChildObject $Identity) {
        $child.DistinguishedName = $child.DistinguishedName.Substring(0, $child.DistinguishedName.Length - $Identity.Length) + $newDN
    }
    $computer.DistinguishedName = $newDN
}

function Test-FakeOffline([string]$HostName) {
    $file = $env:REPERE_FAKEAD_OFFLINE
    if (-not $file -or -not (Test-Path -LiteralPath $file)) { return $false }
    @(Get-Content -LiteralPath $file | ForEach-Object { $_.Trim() }) -contains $HostName
}

function Test-FakeCimDenied([string]$HostName) {
    $HostName -and @("$env:REPERE_FAKEAD_CIM_DENIED" -split ';' | ForEach-Object { $_.Trim() }) -contains $HostName
}

function Test-Connection {
    # Only what Repère uses: one ping or one TCP port. Not logged: the online check calls it from parallel runspaces.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [CmdletBinding()]
    param(
        [string]$TargetName,
        [int]$TcpPort,
        [int]$Count,
        [int]$TimeoutSeconds,
        [switch]$Quiet
    )

    if (Test-FakeOffline $TargetName) { return $false }
    $online = $script:OnlineHosts[$TargetName]
    if ($PSBoundParameters.ContainsKey('TcpPort')) { $online -eq [string]$TcpPort } else { $online -eq 'ping' }
}

function Test-ComputerPort {
    # The first of the ports that's open, or $null. WinRM (5985) on the computers where it runs (ord-01, and ord-04 once
    # Repère turns it on), DCOM (135) on those that answer CIM (ord-01 and ord-04).
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'TimeoutMilliseconds', Justification = 'Same parameters as the real one.')]
    param([string]$HostName, [int[]]$Ports, [int]$TimeoutMilliseconds)
    if (Test-FakeOffline $HostName) { return $null }
    foreach ($port in $Ports) {
        if ($port -in 5985, 135 -and (Test-FakeCimDenied $HostName)) { return $port }
        if ($script:OnlineHosts[$HostName] -eq [string]$port) { return $port }
        if ($port -eq 5985 -and $script:Store.WinRM[$HostName]) { return $port }
        if ($port -eq 135 -and (Get-FakeCimData $HostName)) { return $port }
    }
    $null
}

function Resolve-DnsName {
    # Only what Repère uses. With -Type PTR, ord-04's address has no record: the IP search then looks up each computer's
    # name. ord-01 has an IPv6 address too.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'QuickTimeout', Justification = 'Same parameters as the real cmdlet.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'DnsOnly', Justification = 'Same parameters as the real cmdlet.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name,
        [string]$Type,
        [switch]$QuickTimeout,
        [switch]$DnsOnly
    )

    if ($Type -eq 'PTR') {
        $computer = $script:Store.Computers | Where-Object { $_.IPAddress -and $_.IPAddress -eq $Name -and $_.DNSHostName -ne 'ord-04.demo.local' } | Select-Object -First 1
        if (-not $computer) { throw "$Name : DNS name does not exist" }
        return [pscustomobject]@{ Name = $Name; Type = 'PTR'; NameHost = $computer.DNSHostName }
    }
    $computer = $script:Store.Computers | Where-Object { $_.DNSHostName -and $_.DNSHostName -eq $Name } | Select-Object -First 1
    if (-not $computer) { throw "$Name : DNS name does not exist" }
    [pscustomobject]@{ Name = $Name; Type = 'A'; IPAddress = $computer.IPAddress }
    if ($Name -eq 'ord-01.demo.local') { [pscustomobject]@{ Name = $Name; Type = 'AAAA'; IPAddress = 'fd00:10::11' } }
}

function quser {
    # The sessions open on the fake computers, as a French Windows' quser lists them, for Prendre la main…: ord-01 has
    # the person at the desk (a local account) and the disconnected session of a technician of the domain (Jean
    # Bertrand), ord-04 its kiosk account (signed in on its own, through Remote Desktop), nobody is logged on ord-08, and ord-06
    # refuses the query (not an administrator). The others don't answer. Its errors come out as text, as quser's would
    # through 2>&1. Only what Repère uses: /server:<name>.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Replaces quser.exe, by its name.')]
    param()
    $server = "$(@($args) -match '^/server:')" -replace '^/server:', ''
    Write-FakeADLog @{ Command = 'quser'; Server = $server }
    # A computer whose RPC never answers: quser waits, much longer than Repère does.
    if ($server -and $server -eq $env:REPERE_FAKEAD_QUSER_HANG) { Start-Sleep -Seconds 120 }
    $today = (Get-Date).Date
    $header = ' UTILISATEUR           SESSION            ID  ÉTAT    TEMPS INACT TEMPS SESSION'
    $line = {
        param($User, $Session, $Id, $State, $Idle, [datetime]$Logon)
        [string]::Format([cultureinfo]'fr-FR', ' {0,-21} {1,-18} {2,2}  {3,-7} {4,10}  {5:dd/MM/yyyy HH:mm}', $User, $Session, $Id, $State, $Idle, $Logon)
    }
    switch ($server) {
        'ord-01.demo.local' {
            $header
            & $line 'accueil' 'console' 1 'Actif' '12' ($today + [timespan]'07:58')
            & $line 'jebertrand' '' 3 'Déco' '1:05' ($today.AddDays(-1) + [timespan]'16:20')
        }
        'ord-04.demo.local' {
            $header
            & $line 'kiosque' 'rdp-tcp#0' 2 'Actif' 'aucun' ($today.AddDays(-2) + [timespan]'06:55')
        }
        'ord-08.demo.local' { 'Aucun utilisateur pour *' }
        'ord-06.demo.local' { "Erreur 0x00000005 lors de l'énumération des noms de sessions`nErreur [5]:Accès refusé." }
        default { "Erreur 0x000006BA lors de l'énumération des noms de sessions`nErreur [1722]:Le serveur RPC n'est pas disponible." }
    }
}

function ConvertTo-FakeEdidText([string]$Text, [int]$Length = 16) {
    # As WmiMonitorID gives it: its UTF-16 codes, padded with zeros.
    $codes = [System.Collections.Generic.List[uint16]]::new()
    foreach ($char in $Text.ToCharArray()) { $codes.Add([uint16]$char) }
    while ($codes.Count -lt $Length) { $codes.Add(0) }
    [uint16[]]$codes.ToArray()
}

function New-FakeMonitor([string]$Instance, [string]$Maker, [string]$Name, [string]$Code, [string]$Serial, [int]$Width, [int]$Height, [int]$Pixels, [int]$Lines, [int64]$Output, [bool]$Active = $true) {
    # By class name. Its modes: the preferred one second.
    @{
        WmiMonitorID                         = [pscustomobject]@{
            InstanceName = $Instance; Active = $Active; ManufacturerName = ConvertTo-FakeEdidText $Maker; UserFriendlyName = ConvertTo-FakeEdidText $Name 13
            ProductCodeID = ConvertTo-FakeEdidText $Code; SerialNumberID = ConvertTo-FakeEdidText $Serial
        }
        WmiMonitorBasicDisplayParams         = [pscustomobject]@{ InstanceName = $Instance; MaxHorizontalImageSize = [byte]$Width; MaxVerticalImageSize = [byte]$Height }
        WmiMonitorListedSupportedSourceModes = [pscustomobject]@{
            InstanceName = $Instance; PreferredMonitorSourceModeIndex = [uint16]1
            MonitorSourceModes = @(
                [pscustomobject]@{ HorizontalActivePixels = [uint16]1024; VerticalActivePixels = [uint16]768 }
                [pscustomobject]@{ HorizontalActivePixels = [uint16]$Pixels; VerticalActivePixels = [uint16]$Lines }
            )
        }
        WmiMonitorConnectionParams           = [pscustomobject]@{ InstanceName = $Instance; VideoOutputTechnology = [uint32]$Output }
    }
}

function New-FakePnPDevice([string]$Name, [string]$DeviceId, [string]$Class, [string]$Revision, [bool]$Present = $true, [string]$DriverVersion = '10.0.26100.1', [string]$DriverProvider = 'Microsoft') {
    # Its hardware ids are its DeviceID's first part, with its revision and without. One no longer connected isn't
    # Present, with error 45.
    $hardware = $DeviceId.Split('\')[0..1] -join '\'
    [pscustomobject]@{
        Name = $Name; DeviceID = $DeviceId; PNPClass = $Class; Present = $Present; ConfigManagerErrorCode = [uint32]$(if ($Present) { 0 } else { 45 })
        HardwareID = [string[]]@("$hardware&REV_$Revision", $hardware); DriverVersion = $DriverVersion; DriverProvider = $DriverProvider
    }
}

function Join-FakeMonitor($Monitors) {
    $classes = @{}
    foreach ($class in 'WmiMonitorID', 'WmiMonitorBasicDisplayParams', 'WmiMonitorListedSupportedSourceModes', 'WmiMonitorConnectionParams') {
        $classes[$class] = @($Monitors | ForEach-Object { $_[$class] })
    }
    $classes
}

# The computers the Caractéristiques window can read (WinRM answers): ord-01, a laptop with a worn battery (whose
# firmware doesn't support BatteryStaticData, so its original capacity comes from SMBIOS), a nearly full C: and no
# restart for 20 days; ord-04, a kiosk without brand or serial number (motherboard model instead),
# still on Windows 10, whose C: is full and where the adapters and the storage namespace can't be read (so the window
# falls back to the older classes). The others don't answer.
#
# Their registry, for the Logiciels section, holds the Uninstall keys (each a path and its values). ord-01: programs in
# the 64-bit and 32-bit keys (Chrome in both), one installed for the logged-on user only, and keys Windows doesn't list
# (two system components, one marked by text, an update of Office, a key without a name); 7-Zip's InstallDate is a
# number, Adobe's in its installer's locale (30/09/2026), Dell's a digit short (2025610), so not a date. HKU also has the system's and a _Classes key, which aren't users. ord-04: no 32-bit key at all, which isn't an error.
#
# Their monitors, for the Écrans section (root\wmi, made by New-FakeMonitor). ord-01, docked: its own screen (no name in its EDID), a Dell on
# DisplayPort, a Samsung on HDMI, and an LG no longer connected. ord-04: a ViewSonic on VGA, without a serial number,
# whose size can't be read.
#
# Their chassis and USB devices, for Batterie and Station d'accueil. ord-01, a laptop on a Dell dock: the dock's two hubs
# (known by their USB ids, named as generic hubs by Windows), its Realtek network adapter, a mouse, and the audio of a
# ThinkPad dock no longer connected. ord-04, a desktop: a keyboard and a mouse.
function Get-FakeCimData([string]$HostName) {
    $now = Get-Date
    $uninstall = 'Software\Microsoft\Windows\CurrentVersion\Uninstall'
    $uninstall32 = 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    $user = 'S-1-5-21-1111-2222-3333-1105'
    $monitors = switch ($HostName) {
        'ord-01.demo.local' {
            Join-FakeMonitor @(
                New-FakeMonitor 'DISPLAY\DELA1D0\5&2b4a3c1&0&UID4357_0' 'DEL' 'DELL P2422H' 'A1D0' 'CN0J5H2X7C' 53 30 1920 1080 10
                New-FakeMonitor 'DISPLAY\AUO25A4\4&1f0c5e2&0&UID8388688_0' 'AUO' '' '25A4' '0' 31 17 1920 1200 11
                New-FakeMonitor 'DISPLAY\SAM0D44\5&2b4a3c1&0&UID4358_0' 'SAM' 'S24F350' '0D44' 'H4ZN301234' 52 29 1920 1080 5
                New-FakeMonitor 'DISPLAY\GSM5B7F\5&2b4a3c1&0&UID4359_0' 'GSM' 'LG ULTRAGEAR' '5B7F' '305NTAB1C234' 60 34 2560 1440 10 $false
            )
        }
        'ord-04.demo.local' {
            $classes = Join-FakeMonitor @(New-FakeMonitor 'DISPLAY\VSC9E2F\5&3c1a2b&0&UID256_0' 'VSC' 'VA2405-H' '9E2F' '' 52 29 1920 1080 0)
            $classes.WmiMonitorBasicDisplayParams = 'Access denied'
            $classes
        }
    }
    $data = switch ($HostName) {
        'ord-01.demo.local' {
            @{
                Win32_ComputerSystem               = [pscustomobject]@{ Name = 'ORD-01'; Manufacturer = 'Dell Inc.'; Model = 'Latitude 5440'; SystemSKUNumber = '0C0F'; UserName = 'DEMO\accueil'; PartOfDomain = $true; Domain = 'demo.local'; DNSHostName = 'ORD-01'; PCSystemType = [uint16]2 }
                Win32_OperatingSystem              = [pscustomobject]@{ Caption = 'Microsoft Windows 11 Professionnel'; OSArchitecture = '64 bits'; Version = '10.0.26200'; BuildNumber = '26200'; LastBootUpTime = $now.AddDays(-20).AddHours(-3); SystemDrive = 'C:' }
                Win32_BIOS                         = [pscustomobject]@{ SerialNumber = '7H2KQ54'; SMBIOSBIOSVersion = '1.21.0'; ReleaseDate = [datetime]'2025-06-10' }
                Win32_ComputerSystemProduct        = [pscustomobject]@{ Version = '' }
                Win32_BaseBoard                    = [pscustomobject]@{ Product = '0VKXJ9' }
                Win32_Process                      = [pscustomobject]@{ Name = 'explorer.exe'; Owner = 'DEMO\accueil' }
                Win32_Service                      = [pscustomobject]@{ Name = 'WinRM'; StartMode = 'Auto'; State = 'Running' }
                Win32_NetworkAdapterConfiguration  = @(
                    [pscustomobject]@{ IPEnabled = $true; IPAddress = @('10.0.1.11', 'fd00:10::11'); InterfaceIndex = 12; DefaultIPGateway = @('10.0.1.1'); IPConnectionMetric = 35; Description = 'Intel(R) Wi-Fi 6E AX211 160MHz'; MACAddress = '3C:21:9C:4E:7A:10'; DNSServerSearchOrder = @('10.0.0.10', '10.0.0.11') }
                    [pscustomobject]@{ IPEnabled = $true; IPAddress = @('172.20.48.1'); InterfaceIndex = 31; DefaultIPGateway = $null; IPConnectionMetric = 5000; Description = 'Hyper-V Virtual Ethernet Adapter'; MACAddress = '00:15:5D:01:22:0A'; DNSServerSearchOrder = $null }
                )
                MSFT_NetAdapter                    = @(
                    [pscustomobject]@{ InterfaceIndex = 12; Name = 'Wi-Fi'; InterfaceDescription = 'Intel(R) Wi-Fi 6E AX211 160MHz'; NdisPhysicalMedium = 9; Virtual = $false; ReceiveLinkSpeed = 1201000000 }
                    [pscustomobject]@{ InterfaceIndex = 31; Name = 'vEthernet (Default Switch)'; InterfaceDescription = 'Hyper-V Virtual Ethernet Adapter'; NdisPhysicalMedium = 0; Virtual = $true; ReceiveLinkSpeed = 10000000000 }
                )
                Win32_NetworkAdapter               = @()
                Win32_Processor                    = [pscustomobject]@{ Name = '13th Gen Intel(R) Core(TM) i5-1345U'; Manufacturer = 'GenuineIntel'; Architecture = 9; NumberOfCores = 10; NumberOfLogicalProcessors = 12; L3CacheSize = 12288; CurrentClockSpeed = 2400; MaxClockSpeed = 1600 }
                Win32_PhysicalMemory               = @(
                    # Samsung, as its JEDEC code, with a part number padded with spaces as SMBIOS gives it.
                    [pscustomobject]@{ Capacity = 8GB; SMBIOSMemoryType = 34; ConfiguredClockSpeed = 5200; Speed = 5600; Manufacturer = '80CE'; PartNumber = 'M425R1GB4BB0-CWM   ' }
                    [pscustomobject]@{ Capacity = 8GB; SMBIOSMemoryType = 34; ConfiguredClockSpeed = 5200; Speed = 5600; Manufacturer = '80CE'; PartNumber = 'M425R1GB4BB0-CWM   ' }
                )
                Win32_LogicalDisk                  = [pscustomobject]@{ DriveType = 3; DeviceID = 'C:'; VolumeName = 'Windows'; Size = 510GB; FreeSpace = 71GB }
                MSFT_Partition                     = @(
                    [pscustomobject]@{ DriveLetter = ''; DiskNumber = 0 }
                    [pscustomobject]@{ DriveLetter = 'C'; DiskNumber = 0 }
                )
                MSFT_PhysicalDisk                  = [pscustomobject]@{ DeviceId = '0'; FriendlyName = 'KXG80ZNV512G KIOXIA'; Size = 512GB; MediaType = 4; BusType = 17 }
                Win32_DiskDrive                    = [pscustomobject]@{ Index = 0; Model = 'KXG80ZNV512G KIOXIA'; Size = 512GB; InterfaceType = 'SCSI' }
                Win32_Battery                      = [pscustomobject]@{ EstimatedChargeRemaining = 87; BatteryStatus = 2 }
                BatteryFullChargedCapacity         = [pscustomobject]@{ InstanceName = 'ACPI\PNP0C0A\1_0'; FullChargedCapacity = 33480 }
                BatteryStaticData                  = 'Not supported'
                Win32_PortableBattery              = [pscustomobject]@{ DesignCapacity = 54000 }
                BatteryCycleCount                  = [pscustomobject]@{ InstanceName = 'ACPI\PNP0C0A\1_0'; CycleCount = 412 }
                Win32_SystemEnclosure              = [pscustomobject]@{ ChassisTypes = [uint16[]]@(10) }
                Win32_PnPEntity                    = @(
                    New-FakePnPDevice 'Generic USB Hub' 'USB\VID_413C&PID_B06E\6&2C7A1F3B&0&1' 'USB' '0101'
                    New-FakePnPDevice 'Generic SuperSpeed USB Hub' 'USB\VID_413C&PID_B06F\6&1E5D2A9C&0&2' 'USB' '0101'
                    # The same hub seen again on another port: listed once.
                    New-FakePnPDevice 'Generic USB Hub' 'USB\VID_413C&PID_B06E\6&2C7A1F3B&0&5' 'USB' '0101'
                    New-FakePnPDevice 'Realtek USB GbE Family Controller' 'USB\VID_0BDA&PID_8153\301000001' 'Net' '3100' -DriverVersion '1153.12.20.1011' -DriverProvider 'Realtek'
                    New-FakePnPDevice 'USB Input Device' 'USB\VID_046D&PID_C077\5&3A8B21F&0&3' 'HIDClass' '7200'
                    New-FakePnPDevice 'ThinkPad USB-C Dock Gen2 USB Audio' 'USB\VID_17EF&PID_A396&MI_00\7&1B2C3D4E&0&0000' 'MEDIA' '3109' -Present $false
                )
                Registry                           = @{
                    "HKLM\$uninstall\{90160000-0011-0000-1000-0000000FF1CE}" = @{ DisplayName = 'Microsoft 365 Apps for enterprise - fr-fr'; DisplayVersion = '16.0.19127.20154'; Publisher = 'Microsoft Corporation'; InstallDate = '20260912' }
                    "HKLM\$uninstall\Google Chrome"                           = @{ DisplayName = 'Google Chrome'; DisplayVersion = '141.0.7390.66'; Publisher = 'Google LLC'; InstallDate = '20261008' }
                    "HKLM\$uninstall\7-Zip"                                   = @{ DisplayName = '7-Zip 24.08 (x64)'; DisplayVersion = '24.08'; Publisher = 'Igor Pavlov'; InstallDate = [uint32]20240815 }
                    "HKLM\$uninstall\{4A9F3E2B-7C1D-4F8A-B6E5-2D9C0A1B3F47}" = @{ DisplayName = 'Dell Command | Update'; DisplayVersion = '5.5.0'; Publisher = 'Dell Inc.'; InstallDate = '2025610' }
                    "HKLM\$uninstall\{6F320B93-EE3C-4826-85E0-ADF79F8D4C61}" = @{ DisplayName = 'Microsoft Visual C++ 2015-2022 Redistributable (x64) - 14.44.35211'; DisplayVersion = '14.44.35211.0'; Publisher = 'Microsoft Corporation'; InstallDate = '20260402' }
                    "HKLM\$uninstall\{D5D19E2F-7189-42FE-8103-92CD1FA457C2}" = @{ DisplayName = 'Microsoft Visual C++ 2022 X64 Minimum Runtime - 14.44.35211'; DisplayVersion = '14.44.35211'; Publisher = 'Microsoft Corporation'; SystemComponent = [uint32]1 }
                    "HKLM\$uninstall\Pilote-Audio"                            = @{ DisplayName = 'Pilote audio Realtek'; DisplayVersion = '6.0.9733.1'; Publisher = 'Realtek'; SystemComponent = '1' }
                    "HKLM\$uninstall\{90160000-0011-0000-1000-0000000FF1CE}_Office16.PROPLUS_{KB5002700}" = @{ DisplayName = 'Mise à jour de sécurité pour Microsoft Office (KB5002700)'; ParentKeyName = 'Office16.PROPLUS' }
                    "HKLM\$uninstall\AddressBook"                             = @{}
                    "HKLM\$uninstall32\{AC76BA86-7AD7-1036-7B44-AC0F074E4100}" = @{ DisplayName = 'Adobe Acrobat Reader'; DisplayVersion = '25.001.20756'; Publisher = 'Adobe'; InstallDate = '30/09/2026' }
                    "HKLM\$uninstall32\Google Chrome"                         = @{ DisplayName = 'Google Chrome'; DisplayVersion = '141.0.7390.66'; Publisher = 'Google LLC'; InstallDate = '20261008' }
                    "HKU\$user\$uninstall\ZoomUMX"                            = @{ DisplayName = 'Zoom Workplace'; DisplayVersion = '6.4.3 (60103)'; Publisher = 'Zoom Video Communications, Inc.'; InstallDate = '20261001' }
                    "HKU\$($user)_Classes\$uninstall\Phantom"                 = @{ DisplayName = 'Pas un utilisateur' }
                    "HKU\S-1-5-18\$uninstall\Phantom"                         = @{ DisplayName = 'Pas un utilisateur' }
                }
            }
        }
        'ord-04.demo.local' {
            @{
                Win32_ComputerSystem               = [pscustomobject]@{ Name = 'ORD-04'; Manufacturer = 'To be filled by O.E.M.'; Model = 'System Product Name'; SystemSKUNumber = 'SKU'; UserName = ''; PartOfDomain = $true; Domain = 'demo.local'; DNSHostName = 'ORD-04'; PCSystemType = [uint16]1 }
                Win32_OperatingSystem              = [pscustomobject]@{ Caption = 'Microsoft Windows 10 Professionnel'; OSArchitecture = '64 bits'; Version = '10.0.19045'; BuildNumber = '19045'; LastBootUpTime = $now.AddDays(-2).AddHours(-5); SystemDrive = 'C:' }
                Win32_BIOS                         = [pscustomobject]@{ SerialNumber = 'Default string'; SMBIOSBIOSVersion = '2.10'; ReleaseDate = [datetime]'2021-03-02' }
                Win32_ComputerSystemProduct        = [pscustomobject]@{ Version = 'System Version' }
                Win32_BaseBoard                    = [pscustomobject]@{ Product = 'PRIME B460M-A' }
                # Signed in on its own through Remote Desktop: no UserName, so the owner of explorer.exe.
                Win32_Process                      = [pscustomobject]@{ Name = 'explorer.exe'; Owner = 'DEMO\kiosque' }
                # WinRM off, as on a Windows client nobody set up.
                Win32_Service                      = [pscustomobject]@{ Name = 'WinRM'; StartMode = 'Manual'; State = $(if ($script:Store.WinRM[$HostName]) { 'Running' } else { 'Stopped' }) }
                Win32_NetworkAdapterConfiguration  = [pscustomobject]@{ IPEnabled = $true; IPAddress = @('10.0.1.14'); InterfaceIndex = 7; DefaultIPGateway = @('10.0.1.1'); IPConnectionMetric = 25; Description = 'Realtek PCIe GbE Family Controller'; MACAddress = '04:D9:F5:8A:31:C2'; DNSServerSearchOrder = @('10.0.0.10') }
                MSFT_NetAdapter                    = 'Access denied'
                Win32_NetworkAdapter               = [pscustomobject]@{ NetEnabled = $true; InterfaceIndex = 7; Name = 'Realtek PCIe GbE Family Controller'; NetConnectionID = 'Ethernet'; PhysicalAdapter = $true; Speed = 1000000000 }
                Win32_Processor                    = [pscustomobject]@{ Name = 'Intel(R) Core(TM) i3-10100 CPU @ 3.60GHz'; Manufacturer = 'GenuineIntel'; Architecture = 9; NumberOfCores = 4; NumberOfLogicalProcessors = 8; L3CacheSize = 6144; CurrentClockSpeed = 3600; MaxClockSpeed = 3600 }
                Win32_PhysicalMemory               = [pscustomobject]@{ Capacity = 8GB; SMBIOSMemoryType = 26; ConfiguredClockSpeed = 2666; Speed = 2666; Manufacturer = 'Undefined'; PartNumber = '                    ' }
                Win32_LogicalDisk                  = [pscustomobject]@{ DriveType = 3; DeviceID = 'C:'; VolumeName = ''; Size = 237GB; FreeSpace = 14GB }
                MSFT_Partition                     = 'Access denied'
                MSFT_PhysicalDisk                  = 'Access denied'
                Win32_DiskDrive                    = [pscustomobject]@{ Index = 0; Model = 'SanDisk SDSSDA240G'; Size = 240GB; InterfaceType = 'IDE' }
                Win32_Battery                      = @()
                BatteryFullChargedCapacity         = 'Not supported'
                BatteryStaticData                  = 'Not supported'
                Win32_PortableBattery              = @()
                BatteryCycleCount                  = 'Not supported'
                Win32_SystemEnclosure              = [pscustomobject]@{ ChassisTypes = [uint16[]]@(3) }
                Win32_PnPEntity                    = @(
                    New-FakePnPDevice 'USB Input Device' 'USB\VID_046D&PID_C31C\5&2F1A3B4&0&1' 'HIDClass' '6400'
                    New-FakePnPDevice 'USB Input Device' 'USB\VID_046D&PID_C077\5&2F1A3B4&0&2' 'HIDClass' '7200'
                )
                Registry                           = @{
                    "HKLM\$uninstall\Google Chrome"           = @{ DisplayName = 'Google Chrome'; DisplayVersion = '139.0.7258.155'; Publisher = 'Google LLC'; InstallDate = '20260820' }
                    "HKLM\$uninstall\Borne-Accueil"           = @{ DisplayName = "Borne d'accueil"; DisplayVersion = '2.3'; Publisher = 'Service informatique'; InstallDate = '20240115' }
                    "HKLM\$uninstall\VLC media player"        = @{ DisplayName = 'VLC media player'; DisplayVersion = '3.0.21'; Publisher = 'VideoLAN' }
                    "HKU\S-1-5-18\Software\Microsoft"          = @{}
                }
            }
        }
    }
    if ($data -and $monitors) { foreach ($class in $monitors.Keys) { $data[$class] = $monitors[$class] } }
    $data
}

function New-CimSessionOption {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates nothing.')]
    [CmdletBinding()]
    param([string]$Protocol)

    [pscustomobject]@{ Protocol = $Protocol }
}

function New-CimSession {
    # A computer without data fails like one that's off or blocks WinRM (and DCOM).
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Same parameters as the real cmdlet.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'OperationTimeoutSec', Justification = 'Same parameters as the real cmdlet.')]
    [CmdletBinding()]
    param(
        [string]$ComputerName,
        [int]$OperationTimeoutSec,
        $SessionOption
    )

    if (Test-FakeCimDenied $ComputerName) { throw (New-FakeCimError 'Access is denied.' 0x80070005L) }
    if (-not $ComputerName -or (Test-FakeOffline $ComputerName) -or -not (Get-FakeCimData $ComputerName)) {
        if ($SessionOption -and $SessionOption.Protocol -eq 'Dcom') { throw (New-FakeCimError 'The RPC server is unavailable.' 0x800706BAL) }
        throw (New-FakeCimError "WinRM cannot complete the operation. Verify that the specified computer name is valid, that the computer is accessible over the network, and that a firewall exception for the WinRM service is enabled and allows access from this computer." 0x80338126L)
    }
    $protocol = if ($SessionOption -and $SessionOption.Protocol -eq 'Dcom') { 'Dcom' } else { 'WSMan' }
    [pscustomobject]@{ FakeHost = $ComputerName; Data = Get-FakeCimData $ComputerName; Protocol = $protocol }
}

function Test-WSMan {
    # Anything but a fake computer: the real cmdlet.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [CmdletBinding()]
    param(
        [string]$ComputerName,
        [string]$Authentication
    )

    if (-not $ComputerName -or -not (Get-FakeCimData $ComputerName)) { return Microsoft.WSMan.Management\Test-WSMan @PSBoundParameters }
    if (-not $script:Store.WinRM[$ComputerName]) { throw "WinRM cannot complete the operation. Verify that the specified computer name is valid, that the computer is accessible over the network, and that a firewall exception for the WinRM service is enabled and allows access from this computer." }
    [pscustomobject]@{ ProductVendor = 'Microsoft Corporation'; ProductVersion = 'OS: 0.0.0 SP: 0.0 Stack: 3.0' }
}

function Invoke-Command {
    # Logiciels read in one call over WinRM: a fake computer's Uninstall entries, as PCSpecs.ps1's $UninstallEntryReader
    # returns them. $env:REPERE_FAKEAD_NO_REMOTING: WinRM up, PowerShell's remoting refused. Anything else: the real
    # cmdlet.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [CmdletBinding()]
    param(
        [string[]]$ComputerName,
        [scriptblock]$ScriptBlock,
        $SessionOption
    )

    $data = if ($ComputerName) { Get-FakeCimData $ComputerName[0] }
    if (-not $data) { return Microsoft.PowerShell.Core\Invoke-Command @PSBoundParameters }
    if ($env:REPERE_FAKEAD_NO_REMOTING) { throw (New-FakeRemotingError "Connecting to remote server $($ComputerName[0]) failed with the following error message : Access is denied." 5) }
    if (-not $script:Store.WinRM[$ComputerName[0]]) { throw (New-FakeRemotingError "Connecting to remote server $($ComputerName[0]) failed with the following error message : WinRM cannot complete the operation." 53) }
    $registry = $data['Registry']
    if ($registry -is [string]) { throw $registry }
    foreach ($path in $registry.Keys) {
        $scope = if ($path -match '^HKLM\\Software\\(WOW6432Node\\)?Microsoft\\Windows\\CurrentVersion\\Uninstall\\[^\\]+$') { 'Computer' }
                 elseif ($path -match '^HKU\\S-1-5-21-[\d-]+\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\[^\\]+$') { 'User' }
        if (-not $scope) { continue }
        $values = $registry[$path]
        $entry = [ordered]@{ Scope = $scope }
        foreach ($name in 'DisplayName', 'DisplayVersion', 'Publisher', 'InstallDate', 'SystemComponent', 'ParentKeyName') {
            $entry[$name] = if ($values.ContainsKey($name)) { "$($values[$name])".Trim() } else { $null }
        }
        [pscustomobject]$entry
    }
}

function Remove-CimSession {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Same parameters as the real cmdlet.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'CimSession', Justification = 'Nothing to close.')]
    [CmdletBinding()]
    param([Parameter(Position = 0)] $CimSession)
}

function Get-CimInstance {
    # Filter: one Property = value or Property LIKE 'text%' clause. -Property: the others are $null, but for DeviceID, a
    # key Windows always gives, and what the fake methods read. A class given as text fails with that text. Without a
    # fake session, the real cmdlet.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [CmdletBinding()]
    param(
        $CimSession,
        [Parameter(Position = 0)]
        [string]$ClassName,
        [string]$Namespace,
        [string]$Filter,
        [string[]]$Property,
        [int]$OperationTimeoutSec
    )

    if (-not ($CimSession -and $CimSession.PSObject.Properties['FakeHost'])) {
        return CimCmdlets\Get-CimInstance @PSBoundParameters
    }
    $delay = 0
    if ([int]::TryParse("$env:REPERE_FAKEAD_SPECS_DELAY", [ref]$delay) -and $delay -gt 0) { Start-Sleep -Milliseconds $delay }
    # The firewall rules PowerShell à distance added, as they are now (Restore-TemporaryWinRM checks its own is gone).
    if ($ClassName -eq 'MSFT_NetFirewallRule') { $instances = @($script:Store.WinRMRules[$CimSession.FakeHost] | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ DisplayName = $_ } }) }
    elseif (-not $CimSession.Data.ContainsKey($ClassName)) { throw "Invalid class: $ClassName" }
    else { $instances = $CimSession.Data[$ClassName] }
    if ($instances -is [string]) { throw $instances }
    foreach ($instance in @($instances)) {
        if ($Filter) {
            if ($Filter -notmatch "^\s*(?<property>\w+)\s*(?<operator>=|LIKE)\s*'?(?<value>[^']*)'?\s*$") { throw "Invalid query: $Filter" }
            $value = "$($instance.($Matches.property))"
            # WQL's % is any text, and its other wildcards aren't used here.
            if ($Matches.operator -eq 'LIKE') { if ($value -notlike $Matches.value.Replace('%', '*')) { continue } }
            elseif ($Matches.value -eq 'TRUE') { if ($value -ne 'True') { continue } }
            elseif ($value -ne $Matches.value) { continue }
        }
        if (-not $Property) { $instance; continue }
        # A copy: the store's own keeps its values.
        $asked = [ordered]@{}
        foreach ($member in $instance.PSObject.Properties) {
            $asked[$member.Name] = if ($member.Name -in $Property -or $member.Name -in 'DeviceID', 'DriverVersion', 'DriverProvider', 'Owner') { $member.Value }
        }
        foreach ($name in $Property) { if (-not $asked.Contains($name)) { $asked[$name] = $null } }
        [pscustomobject]$asked
    }
}

function Invoke-CimMethod {
    # GetOwner, on a fake process; StdRegProv's methods, on a fake computer's registry: ReturnValue 2 when the key or
    # the value doesn't exist, as the real one answers.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Namespace', Justification = 'Same parameters as the real cmdlet.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'OperationTimeoutSec', Justification = 'Same parameters as the real cmdlet.')]
    [CmdletBinding()]
    param(
        $InputObject,
        $CimSession,
        [string]$Namespace,
        [string]$ClassName,
        [string]$MethodName,
        [hashtable]$Arguments,
        [int]$OperationTimeoutSec
    )

    if ($ClassName -eq 'StdRegProv') {
        if (-not ($CimSession -and $CimSession.PSObject.Properties['FakeHost'])) { throw 'StdRegProv: no fake session.' }
        $registry = $CimSession.Data['Registry']
        if ($registry -is [string]) { throw $registry }
        $hive = @{ 2147483650 = 'HKLM'; 2147483651 = 'HKU' }[[int64]$Arguments.hDefKey]
        $path = (@($hive, $Arguments.sSubKeyName) | Where-Object { $_ }) -join '\'
        $values = $registry[$path]
        switch ($MethodName) {
            'EnumKey' {
                # WinRM's listener, once Repère has turned it on.
                if ($path -like '*\WSMAN\Listener' -and $script:Store.WinRM[$CimSession.FakeHost]) { return [pscustomobject]@{ ReturnValue = [uint32]0; sNames = [string[]]@('*+HTTP') } }
                $prefix = "$path\"
                $names = @($registry.Keys | Where-Object { $_.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) } |
                    ForEach-Object { $_.Substring($prefix.Length).Split('\')[0] } | Select-Object -Unique)
                if (-not $names.Count -and $null -eq $values) { return [pscustomobject]@{ ReturnValue = [uint32]2; sNames = $null } }
                return [pscustomobject]@{ ReturnValue = [uint32]0; sNames = [string[]]$names }
            }
            'EnumValues' {
                if ($null -eq $values) { return [pscustomobject]@{ ReturnValue = [uint32]2; sNames = $null; Types = $null } }
                $names = [string[]]@($values.Keys)
                # A number is a REG_DWORD (4), anything else a REG_SZ (1).
                return [pscustomobject]@{ ReturnValue = [uint32]0; sNames = $names; Types = [int[]]@($names | ForEach-Object { if ($values[$_] -is [string]) { 1 } else { 4 } }) }
            }
            'GetStringValue' {
                if ($null -eq $values -or -not $values.ContainsKey($Arguments.sValueName)) { return [pscustomobject]@{ ReturnValue = [uint32]2; sValue = $null } }
                # 2147749893: the value is of another type.
                if ($values[$Arguments.sValueName] -isnot [string]) { return [pscustomobject]@{ ReturnValue = [uint32]2147749893; sValue = $null } }
                return [pscustomobject]@{ ReturnValue = [uint32]0; sValue = $values[$Arguments.sValueName] }
            }
            'GetDWORDValue' {
                if ($null -eq $values -or -not $values.ContainsKey($Arguments.sValueName)) { return [pscustomobject]@{ ReturnValue = [uint32]2; uValue = $null } }
                if ($values[$Arguments.sValueName] -is [string]) { return [pscustomobject]@{ ReturnValue = [uint32]2147749893; uValue = $null } }
                return [pscustomobject]@{ ReturnValue = [uint32]0; uValue = [uint32]$values[$Arguments.sValueName] }
            }
            default { throw "Method not supported: $MethodName" }
        }
    }
    if ($MethodName -eq 'GetDeviceProperties' -and $InputObject.PSObject.Properties['DriverVersion']) {
        $known = @{ DEVPKEY_Device_DriverVersion = $InputObject.DriverVersion; DEVPKEY_Device_DriverProvider = $InputObject.DriverProvider }
        return [pscustomobject]@{ deviceProperties = @(foreach ($key in $Arguments.devicePropertyKeys) { [pscustomobject]@{ KeyName = $key; Data = $known[$key] } }) }
    }
    if ($MethodName -ne 'GetOwner' -or -not $InputObject.PSObject.Properties['Owner']) { throw "Method not supported: $MethodName" }
    $domain, $user = $InputObject.Owner -split '\\', 2
    [pscustomobject]@{ Domain = $domain; User = $user }
}

# The scheduled tasks Forcer les stratégies and PowerShell à distance create on a fake computer (RemoteAccess.ps1),
# through a fake session. Starting one does at once what its command would: gpupdate succeeds, and the commands that
# turn WinRM on and put it back add and delete their firewall rule (Store.WinRMRules), WinRM running (Store.WinRM) while
# a Repère rule is left; the one that puts it back deletes itself once its rule is gone, as its schtasks /Delete would.
# The New-ScheduledTask* commands too, so the real ScheduledTasks module never loads over these.
function New-ScheduledTaskAction {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates nothing.')]
    [CmdletBinding()]
    param([string]$Execute, [string]$Argument)
    [pscustomobject]@{ Execute = $Execute; Arguments = $Argument }
}

function New-ScheduledTaskTrigger {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates nothing.')]
    [CmdletBinding()]
    param([switch]$Once, [datetime]$At, [switch]$AtStartup)
    [pscustomobject]@{
        Kind          = if ($AtStartup) { 'Boot' } else { 'Once' }
        # As Windows writes it, whatever the culture: Enable-TemporaryWinRM reads it back.
        StartBoundary = if ($Once) { $At.ToUniversalTime().ToString("yyyy-MM-dd'T'HH':'mm':'ss'Z'", [cultureinfo]::InvariantCulture) }
        EndBoundary   = $null
    }
}

function New-ScheduledTaskSettingsSet {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates nothing.')]
    [CmdletBinding()]
    param([switch]$AllowStartIfOnBatteries, [switch]$DontStopIfGoingOnBatteries, [timespan]$ExecutionTimeLimit)
    [pscustomobject]@{
        DisallowStartIfOnBatteries = -not $AllowStartIfOnBatteries; StopIfGoingOnBatteries = -not $DontStopIfGoingOnBatteries
        ExecutionTimeLimit = $ExecutionTimeLimit; StartWhenAvailable = $false; DeleteExpiredTaskAfter = $null
    }
}

function New-ScheduledTaskPrincipal {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates nothing.')]
    [CmdletBinding()]
    param([string]$UserId, [string]$LogonType, [string]$RunLevel)
    [pscustomobject]@{ UserId = $UserId; LogonType = $LogonType; RunLevel = $RunLevel }
}

function Get-FakeTaskKey($CimSession, [string]$TaskPath, [string]$TaskName) {
    if (-not ($CimSession -and $CimSession.PSObject.Properties['FakeHost'])) { throw 'ScheduledTasks: no fake session.' }
    "$($CimSession.FakeHost)|$TaskPath$TaskName"
}

function Register-ScheduledTask {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Same parameters as the real one.')]
    [CmdletBinding()]
    param($CimSession, [string]$TaskName, [string]$TaskPath = '\', $Action, $Trigger, $Settings, $Principal, [string]$Description, [switch]$Force)
    $key = Get-FakeTaskKey $CimSession $TaskPath $TaskName
    if ($script:Store.Tasks.ContainsKey($key) -and -not $Force) { throw 'Cannot create a file when that file already exists.' }
    $first = @($Action)[0]
    Write-FakeADLog @{ Command = 'Register-ScheduledTask'; Server = $CimSession.FakeHost; TaskName = $TaskName; Execute = $first.Execute; Arguments = $first.Arguments
                       UserId = $Principal.UserId; Triggers = @($Trigger | ForEach-Object { $_.Kind }) }
    $task = [pscustomobject]@{
        TaskName = $TaskName; TaskPath = $TaskPath; State = 'Ready'; Actions = @($Action); Triggers = @($Trigger); Settings = $Settings
        Principal = $Principal; Description = $Description; LastTaskResult = [uint32]0x41303; LastRunTime = $null
    }
    $script:Store.Tasks[$key] = $task
    $task
}

function Set-ScheduledTask {
    # As the real one by a task's name: what isn't given stays as it is.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Same parameters as the real one.')]
    [CmdletBinding()]
    param($CimSession, [string]$TaskName, [string]$TaskPath = '\', $Trigger)
    $task = Get-ScheduledTask -CimSession $CimSession -TaskName $TaskName -TaskPath $TaskPath -ErrorAction Stop
    Write-FakeADLog @{ Command = 'Set-ScheduledTask'; Server = $CimSession.FakeHost; TaskName = $TaskName; Triggers = @($Trigger | ForEach-Object { $_.Kind }) }
    $task.Triggers = @($Trigger)
    $task
}

function Get-ScheduledTask {
    [CmdletBinding()]
    param($CimSession, [string]$TaskName, [string]$TaskPath = '\')
    if ($TaskName.Contains('*')) {
        $pattern = Get-FakeTaskKey $CimSession $TaskPath $TaskName
        foreach ($key in @($script:Store.Tasks.Keys)) { if ($key -like $pattern) { $script:Store.Tasks[$key] } }
        return
    }
    $task = $script:Store.Tasks[(Get-FakeTaskKey $CimSession $TaskPath $TaskName)]
    if (-not $task) { Write-Error "No MSFT_ScheduledTask objects found with property 'TaskName' equal to '$TaskName'."; return }
    $task
}

function Get-ScheduledTaskInfo {
    [CmdletBinding()]
    param($CimSession, [string]$TaskName, [string]$TaskPath = '\')
    $task = Get-ScheduledTask -CimSession $CimSession -TaskName $TaskName -TaskPath $TaskPath -ErrorAction Stop
    [pscustomobject]@{ TaskName = $TaskName; LastTaskResult = $task.LastTaskResult; LastRunTime = $task.LastRunTime }
}

function Start-ScheduledTask {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Same parameters as the real one.')]
    [CmdletBinding()]
    param($CimSession, [string]$TaskName, [string]$TaskPath = '\')
    $key = Get-FakeTaskKey $CimSession $TaskPath $TaskName
    $task = Get-ScheduledTask -CimSession $CimSession -TaskName $TaskName -TaskPath $TaskPath -ErrorAction Stop
    $hostName = $CimSession.FakeHost
    Write-FakeADLog @{ Command = 'Start-ScheduledTask'; Server = $hostName; TaskName = $TaskName }
    $command = "$($task.Actions[0].Execute) $($task.Actions[0].Arguments)"
    $rules = @($script:Store.WinRMRules[$hostName] | Where-Object { $_ })
    if ($command -match 'firewall add rule name=(\S+)') { $rules += $Matches[1] }
    if ($command -match 'firewall delete rule name=(\S+)') { $deleted = $Matches[1]; $rules = @($rules | Where-Object { $_ -ne $deleted }) }
    if ($command -match 'firewall (add|delete) rule') {
        $script:Store.WinRMRules[$hostName] = $rules
        $script:Store.WinRM[$hostName] = [bool]@($rules | Where-Object { $_ -like 'Repere-WinRM*' }).Count
    }
    $task.LastTaskResult = [uint32]0
    $task.LastRunTime = Get-Date
    # Only once its rule is gone, when it says so (show rule name=… || schtasks /Delete).
    if ($command -match 'schtasks\.exe /Delete' -and -not ($command -match 'show rule name=(\S+) >nul \|\|' -and $rules -contains $Matches[1])) { $script:Store.Tasks.Remove($key) }
}

function Stop-ScheduledTask {
    # Nothing to stop: a fake task does all it does as it starts. Noted, so the tests see a task that didn't end stopped.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Same parameters as the real one.')]
    [CmdletBinding()]
    param($CimSession, [string]$TaskName, [string]$TaskPath = '\')
    $null = Get-FakeTaskKey $CimSession $TaskPath $TaskName
    Write-FakeADLog @{ Command = 'Stop-ScheduledTask'; Server = $CimSession.FakeHost; TaskName = $TaskName }
}

function Unregister-ScheduledTask {
    # As the real one: it asks first (ConfirmImpact High), and a DCOM session refuses -Confirm, which PowerShell 7.6 and
    # later report as a disposed CancellationTokenSource, whatever -ErrorAction says (#316).
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param($CimSession, [string]$TaskName, [string]$TaskPath = '\')
    if ($PSBoundParameters.ContainsKey('Confirm') -and $CimSession.Protocol -eq 'Dcom') { throw [System.ObjectDisposedException]::new($null, 'The CancellationTokenSource has been disposed.') }
    $key = Get-FakeTaskKey $CimSession $TaskPath $TaskName
    if (-not $script:Store.Tasks.ContainsKey($key)) { Write-Error "No MSFT_ScheduledTask objects found with property 'TaskName' equal to '$TaskName'."; return }
    Write-FakeADLog @{ Command = 'Unregister-ScheduledTask'; Server = $CimSession.FakeHost; TaskName = $TaskName }
    if ($PSCmdlet.ShouldProcess($TaskName)) { $script:Store.Tasks.Remove($key) }
    if ($env:REPERE_FAKEAD_WINRM_ON_ERROR -and $TaskName -like 'Repere-WinRM-on-*') { throw [System.ObjectDisposedException]::new($null, 'The CancellationTokenSource has been disposed.') }
}

function Remove-CimInstance {
    # A fake task deleted as Invoke-RemoteTask deletes it (Get-ScheduledTask | Remove-CimInstance: the cim:DeleteInstance
    # of Unregister-ScheduledTask, without its confirmation). Anything else: the real cmdlet.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Replacing it for the fake computers is the point.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Same parameters as the real cmdlet.')]
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline)] $InputObject, $CimSession)
    process {
        if (-not ($CimSession -and $CimSession.PSObject.Properties['FakeHost'])) { return CimCmdlets\Remove-CimInstance @PSBoundParameters }
        $key = Get-FakeTaskKey $CimSession $InputObject.TaskPath $InputObject.TaskName
        if (-not $script:Store.Tasks.ContainsKey($key)) { Write-Error 'The system cannot find the file specified.'; return }
        Write-FakeADLog @{ Command = 'Remove-CimInstance'; Server = $CimSession.FakeHost; TaskName = $InputObject.TaskName }
        $script:Store.Tasks.Remove($key)
        if ($env:REPERE_FAKEAD_WINRM_ON_ERROR -and $InputObject.TaskName -like 'Repere-WinRM-on-*') { throw [System.ObjectDisposedException]::new($null, 'The CancellationTokenSource has been disposed.') }
    }
}

function Test-FakeLdapGroup($Group, [string]$Filter) {
    # The LDAP filters the Groupes page, Ajouter des membres… and Ajouter à un groupe… build, and nothing else.
    # An OR of clauses (several groups at once): whether one of them matches.
    if ($Filter.StartsWith('(|')) {
        foreach ($clause in [regex]::Matches($Filter, '\(([^()&|!]+)\)')) { if (Test-FakeLdapGroup $Group "($($clause.Groups[1].Value))") { return $true } }
        return $false
    }
    if ($Filter.Contains('(!(member=*))')) {
        if (@($Group.Members).Count) { return $false }
        $Filter = $Filter.Replace('(!(member=*))', '')
    }
    # An OR or a NOT inside the AND: tested on its own, then taken out of it.
    foreach ($inner in [regex]::Matches($Filter, '\(\|(?:\([^()]+\))+\)')) {
        if (-not (Test-FakeLdapGroup $Group $inner.Value)) { return $false }
        $Filter = $Filter.Replace($inner.Value, '')
    }
    foreach ($inner in [regex]::Matches($Filter, '\(!(\([^()]+\))\)')) {
        if (Test-FakeLdapGroup $Group $inner.Groups[1].Value) { return $false }
        $Filter = $Filter.Replace($inner.Value, '')
    }
    foreach ($clause in [regex]::Matches($Filter, '\(([^()&|!]+)\)')) {
        $text = $clause.Groups[1].Value
        # As sent ($raw) for the -like clauses, which unescape it themselves (Test-FakeADLike); unescaped for the others.
        $raw = if ($text -match '^[^=<>]+=(.*)$') { $Matches[1] } else { '' }
        $value = $raw -replace '\\2a', '*' -replace '\\28', '(' -replace '\\29', ')' -replace '\\5c', '\'
        $matched = switch -Regex ($text) {
            '^objectCategory=group$' { $true }
            '^name=' { Test-FakeADLike $Group.Name $raw }
            '^sAMAccountName=' { $Group.SamAccountName -eq $value }
            '^description=' { Test-FakeADLike $Group.Description $raw }
            '^anr=' { [bool]@($Group.Name, $Group.SamAccountName | Where-Object { $_ -and $_.StartsWith($value, [System.StringComparison]::OrdinalIgnoreCase) }).Count }
            '^member=' { $Group.Members -contains $value }
            '^memberOf=' { [bool]@($script:Store.Groups | Where-Object { $_.DistinguishedName -eq $value -and $_.Members -contains $Group.DistinguishedName }).Count }
            # groupType's bits: 4 domain local, 8 universal (tests\Test-RepereAD.ps1 picks one of each).
            '^groupType:1\.2\.840\.113556\.1\.4\.803:=4$' { $Group.GroupScope -eq 'DomainLocal' }
            '^groupType:1\.2\.840\.113556\.1\.4\.803:=8$' { $Group.GroupScope -eq 'Universal' }
            '^isCriticalSystemObject=TRUE$' { [bool]$Group.isCriticalSystemObject }
            '^distinguishedName=' { $Group.DistinguishedName -eq $value }
            '^objectSid=' { $Group.SID -eq $value }
            default { throw "Error parsing query: '$Filter'" }
        }
        if (-not $matched) { return $false }
    }
    $true
}

function Get-ADDomainController {
    # Only -Discover: the forest's global catalog (dc1 of its root domain), or the first DC of -DomainName that answers.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Discover', Justification = 'Same parameters as the real cmdlet.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Writable', Justification = 'Same parameters as the real cmdlet.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'ForceDiscover', Justification = 'Same parameters as the real cmdlet.')]
    [CmdletBinding()]
    param(
        [switch]$Discover,
        [string[]]$Service,
        [string]$DomainName,
        [switch]$Writable,
        [switch]$ForceDiscover
    )

    Write-FakeADLog @{ Command = 'Get-ADDomainController'; Service = $Service -join ','; DomainName = $DomainName }
    if ($DomainName) {
        $null = Resolve-FakeADDomain $DomainName
        $unreachable = @("$env:REPERE_FAKEAD_UNREACHABLE" -split ';' | Where-Object { $_ })
        $name = 1..3 | ForEach-Object { "dc$_.$DomainName" } | Where-Object { $unreachable -notcontains $_ } | Select-Object -First 1
        if (-not $name) { throw 'Unable to find a default server with Active Directory Web Services running.' }
        return [pscustomobject]@{ HostName = @($name); Domain = $DomainName }
    }
    if ($Service -notcontains 'GlobalCatalog') { throw 'The fake AD only finds a global catalog.' }
    if ($env:REPERE_FAKEAD_NO_GC) { throw 'Unable to find a default server with Active Directory Web Services running.' }
    [pscustomobject]@{ HostName = @("dc1.$(@($script:Domains.Keys)[0])"); Domain = @($script:Domains.Keys)[0] }
}

function Get-ADGroup {
    # A group of another domain isn't found there, as in the real AD.
    [CmdletBinding(DefaultParameterSetName = 'Identity')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Identity')]
        [string]$Identity,
        [Parameter(Mandatory, ParameterSetName = 'Filter')]
        [string]$Filter,
        [Parameter(Mandatory, ParameterSetName = 'LDAPFilter')]
        [string]$LDAPFilter,
        [Parameter(ParameterSetName = 'Filter')]
        [Parameter(ParameterSetName = 'LDAPFilter')]
        [int]$ResultSetSize = [int]::MaxValue,
        [string[]]$Properties,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADGroup'; Identity = $Identity; Filter = $Filter; LDAPFilter = $LDAPFilter; Properties = $Properties -join ','; Server = $Server
                       ResultSetSize = $(if ($PSBoundParameters.ContainsKey('ResultSetSize')) { $ResultSetSize }) }
    $domainDN = Resolve-FakeADDomain $Server
    $copy = { process { $_ | Select-Object *, @{ Name = 'member'; Expression = { @($_.Members) } } } }
    $inDomain = @($script:Store.Groups | Where-Object { Test-FakeADInDomain $_.DistinguishedName $domainDN })
    if ($Filter -or $LDAPFilter) { Assert-FakeADBaseSearch $Properties }
    $membership = { process { if (Test-FakeADAsked $Properties 'MemberOf') { Add-FakeADMembership $_ $domainDN 0 } else { $_ } } }
    if ($Filter) { return Select-FakeADObject $inDomain $Filter | Select-Object -First $ResultSetSize | & $copy | & $membership | Select-FakeADProperty Group $Properties }
    if ($LDAPFilter) { return $inDomain | Where-Object { Test-FakeLdapGroup $_ $LDAPFilter } | Select-Object -First $ResultSetSize | & $copy | & $membership | Select-FakeADProperty Group $Properties }
    Add-FakeADMembership (Find-FakeADGroup $Identity $domainDN | & $copy) $domainDN 0 | Select-FakeADProperty Group $Properties
}

function Get-FakeADMemberDN($Member, [string]$DomainDN) {
    # An object read with Get-AD…, or a DN, which the group's DC finds in its own domain only, as the real one does.
    if ($Member -isnot [string]) { return [string]$Member.DistinguishedName }
    if (-not (Test-FakeADInDomain $Member $DomainDN)) { throw "Cannot find an object with identity: '$Member' under: '$DomainDN'." }
    $Member
}

function Add-ADGroupMember {
    # An account of another domain comes as an object; a global group refuses it.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [object[]]$Members,
        [string]$Server
    )

    $domainDN = Resolve-FakeADDomain $Server
    Write-FakeADLog @{ Command = 'Add-ADGroupMember'; Identity = $Identity; Members = @($Members | ForEach-Object { if ($_ -is [string]) { $_ } else { $_.DistinguishedName } }) -join ';'; Server = $Server }
    $group = Find-FakeADGroup $Identity $domainDN
    if ($group.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $dns = @(foreach ($member in $Members) { Get-FakeADMemberDN $member $domainDN })
    foreach ($dn in $dns) {
        if ($group.Members -contains $dn) { throw [ADException]::new('The specified account name is already a member of the group', 1378) }
        if ($group.GroupScope -eq 'Global' -and -not (Test-FakeADInDomain $dn $domainDN)) { throw 'A global group cannot have a cross-domain member.' }
    }
    $group.Members = @($group.Members) + $dns
}

function Remove-ADGroupMember {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [object[]]$Members,
        [string]$Server
    )

    $domainDN = Resolve-FakeADDomain $Server
    Write-FakeADLog @{ Command = 'Remove-ADGroupMember'; Identity = $Identity; Members = @($Members | ForEach-Object { if ($_ -is [string]) { $_ } else { $_.DistinguishedName } }) -join ';'; Server = $Server }
    $group = Find-FakeADGroup $Identity $domainDN
    if (-not $PSCmdlet.ShouldProcess($Identity)) { return }
    if ($group.DenyWrite) { throw [ADException]::new('Insufficient access rights to perform the operation', 8344) }
    $dns = @(foreach ($member in $Members) { Get-FakeADMemberDN $member $domainDN })
    $group.Members = @($group.Members | Where-Object { $dns -notcontains $_ })
}

function Get-ADDefaultDomainPasswordPolicy {
    [CmdletBinding()]
    param([string]$Server)

    Write-FakeADLog @{ Command = 'Get-ADDefaultDomainPasswordPolicy'; Server = $Server }
    $null = Resolve-FakeADDomain $Server
    [pscustomobject]@{ LockoutThreshold = 5; LockoutDuration = [timespan]'00:30:00'; LockoutObservationWindow = [timespan]'00:30:00'; MinPasswordLength = 10 }
}

# demo.local's fine-grained password policy (a PSO, by its DN), stricter than the domain's: 3 bad passwords within 30
# minutes lock the account for 60 minutes. It applies to Hugo Tremblay (by login: his msDS-ResultantPSO), once an admin.
$script:FakePsos = @{
    'CN=PSO-Admins,CN=Password Settings Container,CN=System,DC=demo,DC=local' = [pscustomobject]@{
        Name = 'PSO-Admins'; DistinguishedName = 'CN=PSO-Admins,CN=Password Settings Container,CN=System,DC=demo,DC=local'; Precedence = 10
        LockoutThreshold = 3; LockoutDuration = [timespan]'01:00:00'; LockoutObservationWindow = [timespan]'00:30:00'; MinPasswordLength = 15
    }
}
$script:FakeResultantPso = @{ htremblay = 'CN=PSO-Admins,CN=Password Settings Container,CN=System,DC=demo,DC=local' }

function Get-ADFineGrainedPasswordPolicy {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Get-ADFineGrainedPasswordPolicy'; Identity = $Identity; Server = $Server }
    $domainDN = Resolve-FakeADDomain $Server
    $pso = $script:FakePsos[$Identity]
    if (-not $pso -or -not (Test-FakeADInDomain $Identity $domainDN)) { throw "Cannot find an object with identity: '$Identity' under: '$domainDN'." }
    $pso
}

function Set-ADAccountExpiration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [Parameter(Mandatory)]
        [datetime]$DateTime,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Set-ADAccountExpiration'; Identity = $Identity; DateTime = $DateTime.ToString('yyyy-MM-dd HH:mm'); Server = $Server }
    $user = Find-FakeADUser $Identity (Resolve-FakeADDomain $Server)
    if ($user.DenyWrite) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    $user.AccountExpirationDate = $DateTime
}

function Clear-ADAccountExpiration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,
        [string]$Server
    )

    Write-FakeADLog @{ Command = 'Clear-ADAccountExpiration'; Identity = $Identity; Server = $Server }
    $user = Find-FakeADUser $Identity (Resolve-FakeADDomain $Server)
    if ($user.DenyWrite) { throw [System.UnauthorizedAccessException]::new('Access is denied') }
    $user.AccountExpirationDate = $null
}

Export-ModuleMember -Function Get-ADRootDSE, Get-ADOptionalFeature, Remove-ADUser, Restore-ADObject, New-ADUser, Set-ADObject, Add-ADGroupMember, Remove-ADGroupMember, Get-ADDomainController, Get-ADDefaultDomainPasswordPolicy, Get-ADFineGrainedPasswordPolicy, Set-ADAccountExpiration, Clear-ADAccountExpiration, Get-ADUser, Unlock-ADAccount, Set-ADAccountPassword, Set-ADUser, Get-ADGroup, Get-ADForest, Get-ADDomain, Move-ADObject, Get-ADComputer, Get-LapsADPassword, Get-ADOrganizationalUnit, Get-ADObject, Set-ADComputer, Enable-ADAccount, Disable-ADAccount, Remove-ADComputer, Remove-ADObject, Test-Connection, Resolve-DnsName, New-CimSessionOption, New-CimSession, Invoke-Command, Remove-CimSession, Get-CimInstance, Invoke-CimMethod, Test-WSMan, quser, Test-ComputerPort, New-ScheduledTaskAction, New-ScheduledTaskTrigger, New-ScheduledTaskSettingsSet, New-ScheduledTaskPrincipal, Register-ScheduledTask, Set-ScheduledTask, Get-ScheduledTask, Get-ScheduledTaskInfo, Start-ScheduledTask, Stop-ScheduledTask, Unregister-ScheduledTask, Remove-CimInstance

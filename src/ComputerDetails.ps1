# Propriétés… of a computer (the Ordinateurs page, #1, and its double-click, as a user's or a group's): what AD knows of
# it, in the window a user's Propriétés uses (UserDetails.ps1: Show-DetailWindow, the cards, chips and lists), read from
# AD only, so it opens for a computer that is off. Its cards: Ordinateur (with Activer / Désactiver…, Description… and
# Déplacer…, the page's own actions and checks), Système (with Caractéristiques…, which reads the computer itself, as
# the page's menu opens it), Connexion, Sécurité (whether it has a LAPS password and BitLocker keys, without reading the
# password: Mot de passe LAPS… and Clés BitLocker… open them), and Groupes, each opening its group's Propriétés. A value
# in amber says why in its tooltip, as the page's grid does. Dot-sourced by the main script, after GroupDetails.ps1; the
# actions it calls (ComputerActions.ps1) are loaded with the window.
#
# Réseau (DHCP), after Connexion, is the one card that isn't read from AD: the computer's lease, found by the address the
# DNS gives its name. It's read only when asked (its button, Lire le bail), never because the window opened: neither the DNS
# nor a DHCP server is asked for each Propriétés. The read runs on the card's own runspaces, and is shown in place when it
# ends. The card is left out when it's already known that DHCP can't be read here at all.
#
# Control names double as UI Automation ids for tests\Test-RepereUI.ps1.

# Days after which a date of Connexion takes the warning's color: the last logon as the grid's « probably unused »
# (IsStale), and the account's password, which a computer on the domain changes every 30 days, once two changes are
# missed.
$script:ComputerLogonStaleDays = 90
$script:ComputerPasswordStaleDays = 60
# What the DHCP read may spend on the DNS before it asks any server, in seconds (Get-ComputerDhcpTimeout): Resolve-DnsName
# waits for a DNS server that doesn't answer for several seconds, which is why it runs there and not on the window's thread.
$script:ComputerDhcpDnsSeconds = 10
# The servers a site usually has (two failover pairs): what the read's time limit leaves room for when AD's list isn't read
# yet (Get-ComputerDhcpTimeout).
$script:ComputerDhcpUsualServers = 4
# The runspaces the card's reads share, at most (Get-ComputerDhcpReadPool): the card's own, so that the cards and the DHCP
# tab never wait on each other. Two: a window reads one computer, and a second lets a read stuck after its time limit end
# on its own while the next goes on, as SCCM's pool does.
$script:ComputerDhcpReadRunspaces = 2
$script:ComputerDhcpReadPool = $null
# Réseau (DHCP)'s key for the fold (FoldedSections) and its icon, as the other cards' (UserDetails.ps1's tables, which are
# keyed by the title in this run's language too): through Tr, so that the title is one text for both.
$script:DetailSectionKeys[(Tr 'Réseau (DHCP)')] = 'reseau'
$script:DetailSectionIcons[(Tr 'Réseau (DHCP)')] = 'server'

function Read-ComputerDetail($Row, [string]$Server) {
    # Everything the window shows, read on a search runspace (Start-DetailRead) in the computer's domain, on $Server
    # (Get-UserServer: the PDC, where the window's changes go, so it shows them once read again). One that doesn't
    # answer: another DC (Get-DomainFallback), and Down says which (Register-ServerDown). Only the attributes the window
    # shows, and when a LAPS password expires: never the password. -Properties * would return the LAPS passwords too, to
    # whoever may read them, and a domain that audits their reads would log one nobody asked for. A LAPS attribute the
    # schema doesn't have fails a query that names it (an ArgumentException): then it's asked again without it. Its
    # groups as Groupes… reads them, and how many BitLocker keys it holds (their recovery passwords aren't read).
    $domain = $Row.Domain
    if (-not $Server) { $Server = $domain }
    $down = $null
    $dn = [string]$Row.DistinguishedName
    $properties = 'Description', 'OperatingSystem', 'OperatingSystemVersion', 'whenCreated', 'whenChanged', 'Location', 'ManagedBy', 'LastLogonDate',
        'PasswordLastSet', 'MemberOf', 'PrimaryGroup', 'PrimaryGroupID', 'ProtectedFromAccidentalDeletion'
    $expiries = 'msLAPS-PasswordExpirationTime', 'ms-Mcs-AdmPwdExpirationTime'
    $readOn = {
        param([string]$From)
        try { Get-ADComputer -Server $From -Identity $dn -Properties ($properties + $expiries) -ErrorAction Stop }
        catch [System.ArgumentException] {
            $known = @(foreach ($expiry in $expiries) {
                    try { $null = Get-ADComputer -Server $From -Identity $dn -Properties $expiry -ErrorAction Stop; $expiry } catch [System.ArgumentException] { }
                })
            Get-ADComputer -Server $From -Identity $dn -Properties ($properties + $known) -ErrorAction Stop
        }
    }
    $read = try { & $readOn $Server }
            catch {
                if ($Server -eq $domain -or -not (Test-ServerDown $_)) { throw }
                $other = Get-DomainFallback $domain $Server
                $down = @{ Server = $Server; Problem = $_.Exception.Message; Fallback = $other }
                $Server = $other
                & $readOn $Server
            }
    $computer = $read | Select-Object Name, SamAccountName, DNSHostName, Description, Enabled, OperatingSystem, OperatingSystemVersion, whenCreated,
        whenChanged, Location, ManagedBy, LastLogonDate, PasswordLastSet, MemberOf, PrimaryGroup, PrimaryGroupID, ProtectedFromAccidentalDeletion, DistinguishedName
    # Only the attributes that have a value come back: the others read as none, strict mode or not.
    $expiry = $read | Select-Object 'msLAPS-PasswordExpirationTime', 'ms-Mcs-AdmPwdExpirationTime'
    $laps = if ($expiry.'msLAPS-PasswordExpirationTime') { @{ Kind = 'Windows LAPS'; Expires = $expiry.'msLAPS-PasswordExpirationTime' } }
            elseif ($expiry.'ms-Mcs-AdmPwdExpirationTime') { @{ Kind = Tr 'LAPS hérité'; Expires = $expiry.'ms-Mcs-AdmPwdExpirationTime' } }
            else { @{ Kind = $null; Expires = $null } }
    $keys = try {
        @{ Count = @(Get-ADObject -Server $Server -Filter "objectClass -eq 'msFVE-RecoveryInformation'" -SearchBase $dn -SearchScope OneLevel -ErrorAction Stop).Count; Problem = $null }
    }
    catch { @{ Count = 0; Problem = $_.Exception.Message } }
    $inherited = Read-TokenGroup { Get-ADComputer -Server $Server -Identity $dn -Properties tokenGroups -ErrorAction Stop }
    @{
        Row = $Row; Computer = $computer; Laps = $laps; BitLocker = $keys; Server = $Server; Down = $down
        Groups = @(Get-ObjectGroup $computer $domain $inherited)
    }
}

function Get-ComputerDetailAge($Date, [int]$StaleDays) {
    # A date of Connexion, Text « 2026-11-02 à 08 h 30 (il y a 21 jours) », and its Tone: amber past $StaleDays, or
    # never.
    if (-not $Date) { return @{ Text = Tr 'Jamais'; Tone = 'warn' } }
    $today = (Get-Date).Date
    @{
        Text = '{0} ({1})' -f (Format-TextDate $Date), (Format-Age $Date $today)
        Tone = if (($today - $Date.Date).TotalDays -ge $StaleDays) { 'warn' }
    }
}

function Get-PasswordStaleText($Date) {
    # Why the account password is in amber, as the last logon's tooltip says it (Get-LogonStaleText): never changed, or
    # not for $script:ComputerPasswordStaleDays days or more (a joined computer changes it on its own every 30 days).
    if (-not $Date) { return Tr 'Mot de passe du compte jamais changé : compte créé d''avance, ou ordinateur jamais joint au domaine avec ce compte.' }
    (Tr 'Mot de passe du compte inchangé depuis {0} jours ou plus : l''ordinateur le change de lui-même tous les 30 jours, il n''a sans doute pas contacté le domaine depuis.') -f $script:ComputerPasswordStaleDays
}

function Get-ComputerDetailSection($Detail) {
    # The cards, as [ordered] title -> rows (label, value, id, tone), as a user's (Get-UserDetailSection); a fifth, its
    # tooltip, for the values the grid has one for: Système's (its full name, and when its support ended or ends), and
    # the last logon's and the account password's once they're in amber (why: Get-LogonStaleText, Get-PasswordStaleText).
    $computer = $Detail.Computer
    $system = Get-SystemInfo $computer.OperatingSystem $computer.OperatingSystemVersion (Get-Date).Date
    $systemText = if ($system.Short -and $system.Outdated) { (Tr '{0} (plus supporté)') -f $system.Short } else { $system.Short }
    $logon = Get-ComputerDetailAge $computer.LastLogonDate $script:ComputerLogonStaleDays
    $logonTip = if ($logon.Tone) { Get-LogonStaleText $computer.LastLogonDate }
    $password = Get-ComputerDetailAge $computer.PasswordLastSet $script:ComputerPasswordStaleDays
    $passwordTip = if ($password.Tone) { Get-PasswordStaleText $computer.PasswordLastSet }
    $laps = if ($Detail.Laps.Kind) { @($Detail.Laps.Kind, (Format-LapsDate $Detail.Laps.Expires)) -join ' · ' } else { Tr 'Aucun mot de passe' }
    $keys = $Detail.BitLocker
    $keysText = if ($keys.Problem) { (Tr 'non lues : {0}') -f (ConvertTo-FrenchError $keys.Problem) }
                elseif ($keys.Count -eq 0) { Tr 'Aucune clé' }
                elseif ($keys.Count -eq 1) { Tr '1 clé' }
                else { (Tr '{0} clés') -f $keys.Count }
    # Its role as AD's Général says it: by its primary group for a domain controller, else by its Windows.
    $role = switch ([int]$computer.PrimaryGroupID) {
        516 { Tr 'Contrôleur de domaine' }
        521 { Tr 'Contrôleur de domaine en lecture seule' }
        default { if ("$($computer.OperatingSystem)" -match 'Server') { Tr 'Serveur' } else { Tr 'Poste de travail' } }
    }
    $dn = [string]$computer.DistinguishedName
    $protected = [bool]$computer.ProtectedFromAccidentalDeletion
    [ordered]@{
        Ordinateur = @(
            , @((Tr 'Nom'), $computer.Name, 'name')
            , @((Tr 'Nom pré-Windows 2000'), $computer.SamAccountName, 'sam')
            , @((Tr 'Nom DNS'), $computer.DNSHostName, 'dns')
            , @((Tr 'Rôle'), $role, 'role')
            , @((Tr 'Description'), $computer.Description, 'description')
            , @((Tr 'État'), $(if ($computer.Enabled) { Tr 'Actif' } else { Tr 'Désactivé' }), 'state', $(if (-not $computer.Enabled) { 'danger' }))
        )
        Gestion = @(
            , @((Tr 'Emplacement physique'), $computer.Location, 'physical')
            , @((Tr 'Géré par'), $(Get-DnName $computer.ManagedBy), 'managed_by')
        )
        Système = @(
            , @((Tr 'Système'), $systemText, 'system', $(if ($system.Outdated) { 'warn' }), $system.Tip)
            , @((Tr 'Version'), $system.Full, 'version')
        )
        Connexion = @(
            , @((Tr 'Dernière connexion'), $logon.Text, 'last_logon', $logon.Tone, $logonTip)
            , @((Tr 'Mot de passe du compte'), $password.Text, 'password_set', $password.Tone, $passwordTip)
        )
        Sécurité = @(
            , @('LAPS', $laps, 'laps')
            , @('BitLocker', $keysText, 'bitlocker')
        )
        # AD's Objet: where it is, its canonical name (made from its DN, as AD makes it), its dates and its protection.
        Objet = @(
            , @((Tr 'Emplacement'), (Get-OUPath $dn), 'location')
            , @((Tr 'Nom canonique'), "$(Get-ShortPath $dn)/$($computer.Name)", 'canonical')
            , @((Tr 'Créé'), $(Format-TextDate $computer.whenCreated), 'created')
            , @((Tr 'Modifié'), $(Format-TextDate $computer.whenChanged), 'changed')
            , @((Tr 'Protection'), $(if ($protected) { Tr 'Protégé contre la suppression accidentelle' } else { Tr 'Non protégé' }), 'protected')
        )
    }
}

function Get-ComputerDetailChipXaml($Detail) {
    # The header's chips: what needs attention. Désactivé, a Windows past its support, and a computer not seen on the
    # domain for a while (or never).
    $computer = $Detail.Computer
    $chips = [System.Collections.Generic.List[object]]::new()
    if (-not $computer.Enabled) { $chips.Add(@((Tr 'Désactivé'), 'Danger', 'ban')) }
    $system = Get-SystemInfo $computer.OperatingSystem $computer.OperatingSystemVersion (Get-Date).Date
    if ($system.Outdated) { $chips.Add(@((Tr 'Windows plus supporté'), 'Warn', 'cpu')) }
    $today = (Get-Date).Date
    if (-not $computer.LastLogonDate) { $chips.Add(@((Tr 'Jamais connecté'), 'Warn', 'activity')) }
    elseif (($today - $computer.LastLogonDate.Date).TotalDays -ge $script:ComputerLogonStaleDays) {
        $chips.Add(@(((Tr 'Connecté {0}') -f (Format-Age $computer.LastLogonDate $today)), 'Warn', 'activity'))
    }
    ConvertTo-DetailChipXaml $chips
}

function Get-ComputerDetailXaml($Detail, $Dhcp = $null) {
    # The cards: Ordinateur (Activer or Désactiver…, Description…, Déplacer…), Système (read only, with
    # Caractéristiques…) and Connexion (read only), then Réseau (DHCP) ($Dhcp: Get-ComputerDhcpCard's, none when it's left
    # out), Sécurité (Mot de passe LAPS… and Clés BitLocker…, each while there's something to show), then Groupes.
    $sections = Get-ComputerDetailSection $Detail
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add($script:DetailPanelXaml.Replace('user_detail_', 'computer_detail_'))
    $toggle = if ($Detail.Computer.Enabled) {
        '<Button x:Name="computer_detail_toggle" ToolTip="Désactiver l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:ban:14}}<TextBlock Text="Désactiver…" Margin="8,0,0,0"/></StackPanel></Button>'
    }
    else { '<Button x:Name="computer_detail_toggle" ToolTip="Activer l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:checkcircle:14}}<TextBlock Text="Activer" Margin="8,0,0,0"/></StackPanel></Button>' }
    $hasLaps = [bool]$Detail.Laps.Kind
    $hasKeys = $Detail.BitLocker.Count -gt 0 -or [bool]$Detail.BitLocker.Problem
    foreach ($title in $sections.Keys) {
        $action = switch ($title) {
            'Ordinateur' {
                "<StackPanel Grid.Column=`"2`" Orientation=`"Horizontal`">$toggle" +
                '<Button x:Name="computer_detail_edit" Margin="8,0,0,0" ToolTip="Modifier la description"><StackPanel Orientation="Horizontal">{{icon:pencil:14}}<TextBlock Text="Description…" Margin="8,0,0,0"/></StackPanel></Button>' +
                '<Button x:Name="computer_detail_move" Margin="8,0,0,0" ToolTip="Déplacer vers une autre OU"><StackPanel Orientation="Horizontal">{{icon:move:14}}<TextBlock Text="Déplacer…" Margin="8,0,0,0"/></StackPanel></Button></StackPanel>'
            }
            # What the computer itself says of its hardware and its Windows, beside what AD knows: read only, as the card.
            'Système' {
                '<Button x:Name="computer_detail_specs" Grid.Column="2" ToolTip="Matériel, Windows et réseau, lus sur l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:cpu:14}}<TextBlock Text="Caractéristiques…" Margin="8,0,0,0"/></StackPanel></Button>'
            }
            'Sécurité' {
                "<StackPanel Grid.Column=`"2`" Orientation=`"Horizontal`">" +
                "<Button x:Name=`"computer_detail_laps_open`" IsEnabled=`"$hasLaps`"><StackPanel Orientation=`"Horizontal`">{{icon:key:14}}<TextBlock Text=`"Mot de passe LAPS…`" Margin=`"8,0,0,0`"/></StackPanel></Button>" +
                "<Button x:Name=`"computer_detail_bitlocker_open`" Margin=`"8,0,0,0`" IsEnabled=`"$hasKeys`"><StackPanel Orientation=`"Horizontal`">{{icon:drivelock:14}}<TextBlock Text=`"Clés BitLocker…`" Margin=`"8,0,0,0`"/></StackPanel></Button></StackPanel>"
            }
            'Gestion' {
                '<StackPanel Grid.Column="2" Orientation="Horizontal">' +
                '<Button x:Name="computer_detail_physical_edit" ToolTip="Modifier l''emplacement physique"><StackPanel Orientation="Horizontal">{{icon:pencil:14}}<TextBlock Text="Emplacement…" Margin="8,0,0,0"/></StackPanel></Button>' +
                '<Button x:Name="computer_detail_manager" Margin="8,0,0,0" ToolTip="Choisir qui gère l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:user:14}}<TextBlock Text="Géré par…" Margin="8,0,0,0"/></StackPanel></Button></StackPanel>'
            }
            # Protéger at once; Ne plus protéger… asks first (Invoke-ComputerProtection).
            'Objet' {
                if ($Detail.Computer.ProtectedFromAccidentalDeletion) {
                    '<Button x:Name="computer_detail_protect" Grid.Column="2" ToolTip="Permettre de le supprimer ou de le déplacer"><StackPanel Orientation="Horizontal">{{icon:unlock:14}}<TextBlock Text="Ne plus protéger…" Margin="8,0,0,0"/></StackPanel></Button>'
                }
                else { '<Button x:Name="computer_detail_protect" Grid.Column="2" ToolTip="Empêcher de le supprimer ou de le déplacer"><StackPanel Orientation="Horizontal">{{icon:lock:14}}<TextBlock Text="Protéger" Margin="8,0,0,0"/></StackPanel></Button>' }
            }
        }
        $tone = if ($title -in 'Système', 'Connexion') { 'readonly' } elseif ($title -eq 'Ordinateur' -and -not $Detail.Computer.Enabled) { 'danger' }
        $parts.Add((Get-DetailCardXaml $title (Get-DetailRowsXaml $sections[$title] 'computer_detail' -Copy 'dns') $action -Tone $tone))
        # What the network gives the computer, after what it says of its connection to the domain.
        if ($title -eq 'Connexion' -and $Dhcp) { $parts.Add((Get-ComputerDhcpXaml $Dhcp)) }
        # The groups after Sécurité: what can be changed before what's only read (Objet's protection aside).
        if ($title -eq 'Sécurité') { $parts.Add((Get-ComputerGroupXaml $Detail)) }
    }
    $parts.Add('</StackPanel>')
    Expand-Icon ($parts -join "`n")
}

function Get-ComputerGroupXaml($Detail) {
    # Groupes, as Groupes… lists them (direct, primary, inherited): each group read opens its Propriétés. The direct ones
    # have a box to tick, for Retirer…; Ajouter à un groupe… in the header, as a user's. A long list has a box to filter
    # it. Only a group that was read has a box: a row that says why groups couldn't be has no type.
    $items = foreach ($group in $Detail.Groups) {
        $kind = @($group.Type, $group.Scope, $(if ($group.Domain -ne $Detail.Row.Domain) { $group.Domain })) | Where-Object { $_ }
        $membership = Tr $group.Membership
        @{
            Name = $group.Name; Badge = $membership; Automation = "$($group.Name) | $membership"; Target = if ($group.Type) { $group }
            CanPick = $group.Membership -eq 'Directe' -and [bool]$group.Type
            Detail = (@($kind -join ', ') + @($group.Description | Where-Object { $_ })) -join ' · '
            Tone = switch ($group.Membership) { 'Directe' { 'accent' } 'Principale' { 'neutral' } default { 'outline' } }
        }
    }
    $body = if ($Detail.Groups.Count) { Get-DetailListXaml @($items) 'computer_group' (Tr 'À retirer') -FilterTip (Tr 'Filtrer les groupes') -NoMatch (Tr 'Aucun groupe.') }
            else { '<TextBlock Style="{StaticResource Txt.Muted}" Margin="14,0,14,8" Text="Membre d''aucun groupe."/>' }
    $action = @'
<StackPanel Grid.Column="2" Orientation="Horizontal">
  <Button x:Name="computer_group_remove" IsEnabled="False" ToolTip="Retirer des groupes directs cochés">
    <StackPanel Orientation="Horizontal">{{icon:trash:14}}<TextBlock x:Name="computer_group_remove_label" Text="Retirer…" Margin="8,0,0,0"/></StackPanel>
  </Button>
  <Button x:Name="computer_group_add" Margin="8,0,0,0"><StackPanel Orientation="Horizontal">{{icon:plus:14}}<TextBlock Text="Ajouter à un groupe…" Margin="8,0,0,0"/></StackPanel></Button>
</StackPanel>
'@
    Get-DetailCardXaml 'Groupes' $body $action -Count $Detail.Groups.Count -Footer (Tr "Prend effet au prochain redémarrage de l'ordinateur.")
}

function Update-ComputerDetail($State, $Detail) {
    # Reads the computer again in the background (Start-DetailRead), unless $Detail was just read: then rebuilds the
    # cards, and the page's row follows (Sync-ComputerDetailRow). The Réseau (DHCP) card has its own read, which only its
    # button starts (Lire le bail). Once it was read, Actualiser and F5 (they set Refresh) read it again with the rest; a
    # change made from the window doesn't, as it says nothing new of the lease.
    if (-not $Detail) {
        Start-DetailRead $State
        if (-not $State['DhcpStarted']) { Set-ComputerDhcpIdle $State }
        elseif ($State['Refresh']) { Start-ComputerDhcpRead $State }
        $State.Refresh = $false
        return
    }
    $State.Detail = $Detail
    # The PDC didn't answer the read: kept as down, and the changes go where it read instead.
    Register-ServerDown $State.Row.Domain $Detail.Down
    Sync-ComputerDetailRow $State
    $computer = $Detail.Computer
    $row = $State.Row
    $State.Title.Text = $row.Name
    $State.Subtitle.Text = (@([string]$computer.Description, $row.Domain, (Get-OUPath $row.DistinguishedName)) | Where-Object { $_ }) -join ' · '
    $State.Initials.Visibility = 'Collapsed'
    $State.Glyph.Visibility = 'Visible'
    $State.Chips.Content = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailChipXaml $Detail))
    # Réseau (DHCP) as its read stands (« Lecture… » while it runs): the body is rebuilt for each AD read, the card's own
    # one only fills it in place (Update-ComputerDhcpCard).
    $dhcpCard = Get-ComputerDhcpCardOf $State
    $body = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailXaml $Detail $dhcpCard))
    $State.Body.Content = $body
    $body.FindName('computer_detail_toggle').Add_Click({ param($button) Invoke-ComputerDetailAction ([System.Windows.Window]::GetWindow($button).Tag) 'Toggle' })
    $body.FindName('computer_detail_edit').Add_Click({ param($button) Invoke-ComputerDetailAction ([System.Windows.Window]::GetWindow($button).Tag) 'Description' })
    $body.FindName('computer_detail_move').Add_Click({ param($button) Invoke-ComputerDetailAction ([System.Windows.Window]::GetWindow($button).Tag) 'Move' })
    $body.FindName('computer_detail_laps_open').Add_Click({ param($button) Invoke-ComputerDetailAction ([System.Windows.Window]::GetWindow($button).Tag) 'Laps' })
    $body.FindName('computer_detail_bitlocker_open').Add_Click({ param($button) Invoke-ComputerDetailAction ([System.Windows.Window]::GetWindow($button).Tag) 'BitLocker' })
    $body.FindName('computer_detail_specs').Add_Click({ param($button) Invoke-ComputerDetailAction ([System.Windows.Window]::GetWindow($button).Tag) 'Specs' })
    $body.FindName('computer_detail_physical_edit').Add_Click({ param($button) Show-ComputerLocationDialog ([System.Windows.Window]::GetWindow($button).Tag) })
    $body.FindName('computer_detail_manager').Add_Click({ param($button) Show-ComputerManagerDialog ([System.Windows.Window]::GetWindow($button).Tag) })
    $body.FindName('computer_detail_protect').Add_Click({ param($button) Invoke-ComputerProtection ([System.Windows.Window]::GetWindow($button).Tag) })
    # Not there when the card is left out.
    $dhcpOpen = $body.FindName('computer_detail_dhcp_open')
    if ($dhcpOpen) { $dhcpOpen.Add_Click({ param($button) Show-ComputerDhcpSearch ([System.Windows.Window]::GetWindow($button).Tag) }) }
    Set-ComputerDhcpLink $body $dhcpCard
    Register-ComputerDhcpRead $body
    $body.FindName('computer_group_add').Add_Click({ param($button) Show-ComputerGroupAddDialog ([System.Windows.Window]::GetWindow($button).Tag) })
    $body.FindName('computer_group_remove').Add_Click({ param($button) Remove-ComputerGroup ([System.Windows.Window]::GetWindow($button).Tag) })
    $State.Picks = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $Detail.Groups.Count; $i++) {
        $pick = $body.FindName("computer_group_pick_$i")
        if (-not $pick) { continue }
        $pick.Tag = $Detail.Groups[$i]
        $State.Picks.Add($pick)
        $pick.Add_Checked({ param($box) Update-ComputerGroupPick ([System.Windows.Window]::GetWindow($box).Tag) })
        $pick.Add_Unchecked({ param($box) Update-ComputerGroupPick ([System.Windows.Window]::GetWindow($box).Tag) })
    }
    Register-DetailOpen $body 'computer_group' $Detail.Groups
    Register-DetailFilter $body 'computer_group' $State
    Register-DetailSection $body
    $sections = Get-ComputerDetailSection $Detail
    Register-DetailCopy $body $sections @('dns') 'computer_detail'
    # The values' tooltips (a row's fifth item), which UI Automation gives as their help text.
    foreach ($entry in @($sections.Values | ForEach-Object { $_ })) {
        if ($entry.Count -gt 4 -and $entry[4]) { $body.FindName("computer_detail_$($entry[2])").ToolTip = [string]$entry[4] }
    }
}

function Get-ComputerDetailTarget($State) {
    # The row an action of the window acts on: the page's own, while its grid lists that computer (so its row changes
    # with it), else the window's copy.
    $dn = [string]$State.Row.DistinguishedName
    $rows = if (Test-Path variable:script:results) { @($script:results.Rows) } else { @() }
    $shown = $rows | Where-Object { [string]::Equals([string]$_.DistinguishedName, $dn, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
    if ($shown) { $State.Row.Computer = $shown }
    $State.Row.Computer
}

function Sync-ComputerDetailRow($State) {
    # What was just read, on the row the window acts on, and on the page's when it lists the computer: its
    # description and state, as a change made elsewhere (ADUC, another Repère) leaves them. The grid redrawn only when
    # one of them differs.
    $computer = $State.Detail.Computer
    $target = Get-ComputerDetailTarget $State
    $description = if ($computer.Description) { [string]$computer.Description } else { $null }
    $enabled = [bool]$computer.Enabled
    if ($target.Description -eq $description -and [bool]$target.IsOn -eq $enabled) { return }
    if (Get-Command Set-RowDescription -ErrorAction SilentlyContinue) {
        Set-RowDescription $target $description
        Set-RowState $target $enabled
        Update-ChangedRow
        return
    }
    $target.Description = $description
    $target.IsOn = $enabled
    $target.Disabled = if ($enabled) { $null } else { Tr 'Désactivé' }
}

function Invoke-ComputerDetailAction($State, [string]$Action) {
    # The window's buttons: the page's actions on its computer, their dialogs over the window, their report in its toast
    # (or a dialog over it for a failure: Complete-ComputerDetailChange), with the page's checks (a domain controller or
    # the computer Repère runs on are left alone). Mot de passe LAPS… and Clés BitLocker… open their window over it, or
    # over the main one when it closed while they read. Caractéristiques…: Show-ComputerDetailSpecs.
    if (-not $State.Detail) { return }
    $target = Get-ComputerDetailTarget $State
    switch ($Action) {
        'Toggle' { if ($State.Detail.Computer.Enabled) { Request-ComputerDisable @($target) $State } else { Set-ComputerEnabled @($target) $true $State } }
        'Description' { Show-ComputerDescriptionDialog @($target) $State }
        'Move' { Request-ComputerMove @($target) $State }
        'Laps' { Show-LapsDialog @($target) $State.Window $State.Window.Icon -Detail $State }
        'BitLocker' { Show-BitLockerDialog @($target) $State.Window $State.Window.Icon -Detail $State }
        'Specs' { Show-ComputerDetailSpecs $State $target }
    }
}

function Show-ComputerDetailSpecs($State, $Computer) {
    # Caractéristiques… for the window's computer, selected in the grid or not ($Computer: Get-ComputerDetailTarget's),
    # as the page's menu opens it (Start-SpecsCheck, ComputerActions.ps1: the check of WinRM, SCCM's inventory, the
    # dialogs, then its window). Its toast and its pointer are the main window's, which this window may cover: once a
    # check starts, this window's toast says where to look. Not for a window already open, brought to the front, nor
    # for a check already under way.
    $checking = $script:SpecsChecks.Contains([string]$Computer.HostName)
    Start-SpecsCheck $Computer
    if (-not $checking -and $script:SpecsChecks.Contains([string]$Computer.HostName)) {
        Show-DetailNotice $State ((Tr 'Connexion à {0}… : son état s''affiche en bas de la fenêtre principale.') -f $Computer.ComputerName)
    }
}

function Complete-ComputerDetailChange($State, [string[]]$Lines, [string]$Title, [string[]]$Outcome) {
    # What a change made from the window did (Start-ComputerWrite): a failure in a dialog over it, a success in its toast,
    # once it has read the computer again. Moved, it's known by its new DN. Closed meanwhile: reported as the page's.
    if ($State['Closed']) { Show-ActionReport $Lines $Title -Outcome $Outcome; return }
    $row = $State.Row
    $row.DistinguishedName = [string]$row.Computer.DistinguishedName
    $key = Get-DetailWindowKey 'computer_detail' $row
    if ($key -ne $State.Key) {
        $script:DetailWindows.Remove($State.Key)
        $State.Key = $key
        $script:DetailWindows[$key] = $State.Window
    }
    if (@($Lines | Where-Object { "$_".StartsWith('✖') }).Count) { Show-ActionReport $Lines $Title -Owner $State.Window -Outcome $Outcome }
    elseif ($Outcome) { $State.NoticeAfterRead = "$($Outcome[0])." }
    Update-ComputerDetail $State
}

function Invoke-ComputerDetailChange($State, [string]$Title, [string]$Command, [hashtable]$Parameters, [string]$Done) {
    # A change the window makes itself (Emplacement…, Géré par…, the protection): & $Command -Server <DC> @Parameters,
    # in the background (Invoke-DetailChange, Start-ADWrite), on the DC it reads from (Invoke-UserChange: the PDC, or
    # the DC in its place). The window stays usable, its pointer saying it runs; the same change asked again
    # meanwhile is ignored. Then Complete-ComputerDetailWrite.
    $row = $State.Row
    $null = Start-ADWrite -Keys @("$Title|$($row.Domain)|$($row.DistinguishedName)") -Command 'Invoke-DetailChange' -Arguments @([string]$row.Domain, $Command, $Parameters) `
        -Window $State.Window -Context @{ State = $State; Title = $Title; Done = $Done } -OnDone {
        param($write, $outcome)
        Complete-ComputerDetailWrite $write.State $write.Title $write.Done (Get-WriteAnswer $outcome 0) $outcome.Timeout
    }
}

function Invoke-DetailChange([string]$Domain, [string]$Command, [hashtable]$Parameters) {
    # On a search runspace: & $Command -Server <DC> @Parameters, for an object of $Domain, on the DC its Propriétés
    # reads from (Invoke-UserChange). Its Problem (Add-WriteProgress, as step 0), $null when done.
    $problem = try {
        $null = Invoke-UserChange $Domain { param($server) & $Command -Server $server @Parameters -ErrorAction Stop }
        $null
    }
    catch { $_.Exception.Message }
    Add-WriteProgress 0 @{ Problem = $problem }
}

function Complete-ComputerDetailWrite($State, [string]$Title, [string]$Done, $Answer, [int]$Timeout) {
    # Invoke-ComputerDetailChange's change: done, $Done in the toast once the window has read the computer again; or
    # why not, in a dialog over it; or perhaps done, its DC not having answered in time, which the dialog says to
    # check. Closed meanwhile: a failure is said over the main window.
    $name = $State.Row.Name
    $owner = Get-DetailOwner $State
    if ($Answer.Unsure) { Show-Dialog -Title $Title -Icon 'warning' -Tone 'warn' -Message ((Tr '⚠ {0} : {1}') -f $name, (Get-WriteUnsureText $Timeout)) -Owner $owner }
    elseif ($Answer.Problem) { Show-Dialog -Title $Title -Message ((Tr '✖ {0} : {1}') -f $name, $Answer.Problem) -Owner $owner }
    elseif (-not $State['Closed']) { $State.NoticeAfterRead = $Done }
    if (-not $State['Closed']) { Update-ComputerDetail $State }
}

function Show-ComputerLocationDialog($State) {
    # Emplacement…: the physical location (AD's location attribute), as text; empty clears it.
    Show-Dialog -Title (Tr 'Emplacement physique') -Heading ((Tr 'Emplacement physique de {0}') -f $State.Row.Name) -Icon 'pencil' -Owner $State.Window `
        -WithTextBox -Text ([string]$State.Detail.Computer.Location) -OkText (Tr 'Enregistrer') -State @{ Detail = $State } -OnOk {
        param($dialog)
        $place = "$($dialog.TextBox.Text)".Trim()
        $dn = [string]$dialog.Detail.Row.DistinguishedName
        $change = if ($place) { @{ Identity = $dn; Location = $place } } else { @{ Identity = $dn; Clear = 'location' } }
        Invoke-ComputerDetailChange $dialog.Detail (Tr 'Emplacement physique') 'Set-ADComputer' $change `
            $(if ($place) { Tr 'Emplacement physique enregistré.' } else { Tr 'Emplacement physique effacé.' })
    }
}

function Show-ComputerManagerDialog($State) {
    # Géré par…: the person found by the start of a name, login or email (New-ManagerPickerContent), saved at once;
    # Aucun, while someone is named, clears it.
    $content = New-ManagerPickerContent $State.Row.Domain ''
    $list = $content.FindName('manager_results')
    $clear = if ($State.Detail.Computer.ManagedBy) { Tr 'Aucun' }
    Show-Dialog -Title (Tr 'Géré par') -Heading ((Tr 'Qui gère {0} ?') -f $State.Row.Name) -Icon 'user' -Owner $State.Window -Content $content -PickFrom $list `
        -OkText (Tr 'Choisir') -AltText $clear -State @{ Detail = $State; List = $list } -OnOk {
        param($dialog)
        $dialog.List.Parent.Parent.Parent.Tag.Timer.Stop()
        $picked = $dialog.List.SelectedItem
        if (-not $picked) { return }
        $manager = [string]$picked.DistinguishedName
        $dn = [string]$dialog.Detail.Row.DistinguishedName
        Invoke-ComputerDetailChange $dialog.Detail (Tr 'Géré par') 'Set-ADComputer' @{ Identity = $dn; ManagedBy = $manager } ((Tr 'Géré par {0}.') -f $picked.Name)
    } -OnAlt {
        param($dialog)
        $dialog.List.Parent.Parent.Parent.Tag.Timer.Stop()
        $dn = [string]$dialog.Detail.Row.DistinguishedName
        Invoke-ComputerDetailChange $dialog.Detail (Tr 'Géré par') 'Set-ADComputer' @{ Identity = $dn; Clear = 'managedBy' } (Tr 'Géré par : effacé.')
    }
}

function Invoke-ComputerProtection($State) {
    # Protéger, at once; Ne plus protéger… after a confirmation, Annuler the default: the protection is what stops a
    # deletion or a move by mistake.
    if (-not $State.Detail.Computer.ProtectedFromAccidentalDeletion) { Set-ComputerDetailProtection $State $true; return }
    Show-Dialog -Title (Tr 'Protection') -Heading ((Tr 'Ne plus protéger {0} ?') -f $State.Row.Name) -Icon 'unlock' -Tone 'warn' -Owner $State.Window `
        -Message (Tr 'Il pourra être supprimé ou déplacé.') -OkText (Tr 'Ne plus protéger') -CancelIsDefault -State @{ Detail = $State } -OnOk {
        param($dialog)
        Set-ComputerDetailProtection $dialog.Detail $false
    }
}

function Set-ComputerDetailProtection($State, [bool]$Protect) {
    $dn = [string]$State.Row.DistinguishedName
    Invoke-ComputerDetailChange $State (Tr 'Protection') 'Set-ADObject' @{ Identity = $dn; ProtectedFromAccidentalDeletion = $Protect } `
        $(if ($Protect) { Tr 'Protégé contre la suppression accidentelle.' } else { Tr 'Plus protégé contre la suppression accidentelle.' })
}

function Update-ComputerGroupPick($State) {
    # Retirer… says how many groups are ticked, and waits for one.
    $count = @($State.Picks | Where-Object IsChecked).Count
    $State.Body.Content.FindName('computer_group_remove').IsEnabled = $count -gt 0
    $State.Body.Content.FindName('computer_group_remove_label').Text = if ($count) { (Tr 'Retirer ({0})…') -f $count } else { Tr 'Retirer…' }
}

function Show-ComputerGroupAddDialog($State) {
    # Ajouter à un groupe…: the picker of a user's (New-GroupPickerContent), the groups it's in left out, with the second
    # confirmation for a privileged group (Confirm-PrivilegedGroup).
    $row = $State.Row
    $content = New-GroupPickerContent $row.Domain @($State.Detail.Groups | Where-Object Membership -in 'Directe', 'Principale' | ForEach-Object DistinguishedName)
    Show-Dialog -Title (Tr 'Ajouter à un groupe') -Heading ((Tr 'Ajouter {0} à des groupes') -f $row.Name) -Icon 'users' -Owner $State.Window `
        -Message ((Tr 'Cochez un ou plusieurs groupes de {0}.') -f $row.Domain) -Content $content -PickFrom $content.FindName('group_results') -OkText (Tr 'Ajouter') `
        -State @{ Detail = $State; Content = $content; Groups = @() } -OnOk {
        param($dialog)
        $dialog.Groups = @($dialog.Content.FindName('group_results').SelectedItems)
        if (-not $dialog.Groups.Count) { return }
        Confirm-PrivilegedGroup $dialog.Groups $dialog.Detail.Row.Name $dialog.Detail.Window $dialog { param($dialog) Set-ComputerGroupList $dialog.Detail $dialog.Groups $true }
    }
}

function Remove-ComputerGroup($State) {
    # Retirer…: the computer out of the direct groups ticked, after one confirmation that names them.
    $row = $State.Row
    $groups = @($State.Picks | Where-Object IsChecked | ForEach-Object Tag)
    if (-not $groups.Count) { return }
    $names = @($groups | ForEach-Object Name)
    $heading, $message = if ($groups.Count -eq 1) {
        ((Tr 'Retirer {0} de {1} ?') -f $row.Name, $names[0]), (Tr 'Il perd les accès donnés par ce groupe à son prochain redémarrage.')
    }
    else { ((Tr 'Retirer {0} de {1} groupes ?') -f $row.Name, $groups.Count), (Tr 'Il perd les accès donnés par ces groupes à son prochain redémarrage.') }
    Show-Dialog -Title (Tr 'Retirer du groupe') -Heading $heading -Names $(if ($groups.Count -gt 1) { $names }) -Icon 'users' -Tone 'danger' -Owner $State.Window `
        -Message $message -OkText (Tr 'Retirer') -CancelIsDefault -State @{ Detail = $State; Groups = $groups } -OnOk {
        param($dialog)
        Set-ComputerGroupList $dialog.Detail $dialog.Groups $false
    }
}

function Set-ComputerGroupList($State, $Groups, [bool]$Add) {
    # The computer into ($Add) or out of each group, one at a time so one refused doesn't stop the others, in the
    # background (Invoke-UserGroupWrite, Start-ADWrite): the window usable meanwhile, a group already being changed for
    # it left out. A group of another domain gets the computer as read in its own domain, which that domain's DC can't
    # find by DN (Get-ComputerAsMember). Then Complete-ComputerGroupWrite.
    $row = $State.Row
    $key = { param($group) "Group|$($row.Domain)|$($row.DistinguishedName)|$($group.DistinguishedName)" }
    $pending = @($Groups | Where-Object { -not (Test-ADWriteBusy (& $key $_)) })
    if (-not $pending.Count) { return }
    $copies = @($pending | ForEach-Object { [pscustomobject]@{ Name = [string]$_.Name; DistinguishedName = [string]$_.DistinguishedName } })
    $computer = [pscustomobject]@{ Name = [string]$row.Name; Domain = [string]$row.Domain; DistinguishedName = [string]$row.DistinguishedName }
    $null = Start-ADWrite -Keys @($pending | ForEach-Object { & $key $_ }) -Command 'Invoke-UserGroupWrite' -Arguments @($computer, $copies, $Add, 'Get-ComputerAsMember') `
        -Functions 'Get-ComputerAsMember', 'Get-DomainOfDN' -Count $copies.Count -Window $State.Window -Context @{ State = $State; Groups = $copies; Add = $Add } -OnDone {
        param($write, $outcome)
        Complete-ComputerGroupWrite $write.State $write.Groups $write.Add $outcome
    }
}

function Complete-ComputerGroupWrite($State, $Groups, [bool]$Add, $Outcome) {
    # Set-ComputerGroupList's change: the window read again, a notice of the groups that took, and a dialog of the
    # others, refused or perhaps done (the DC didn't answer in time: Get-WriteAnswer). Closed meanwhile: said over the
    # main window.
    $name = $State.Row.Name
    $done = [System.Collections.Generic.List[string]]::new()
    $lines = for ($i = 0; $i -lt $Groups.Count; $i++) {
        $group = $Groups[$i]
        $answer = Get-WriteAnswer $Outcome $i
        if ($answer.Unsure) { (Tr '⚠ {0} : {1}') -f $group.Name, (Get-WriteUnsureText $Outcome.Timeout) }
        elseif ($answer.Problem) {
            $format = if ($Add) { Tr '✖ {0} : non ajouté à {1} ({2})' } else { Tr '✖ {0} : non retiré de {1} ({2})' }
            $format -f $name, $group.Name, $answer.Problem
        }
        else { $done.Add($group.Name) }
    }
    if (-not $State['Closed']) {
        if ($done.Count) { $State.NoticeAfterRead = $(if ($Add) { Tr '{0} ajouté à {1}.' } else { Tr '{0} retiré de {1}.' }) -f $name, (Join-FrenchList $done) }
        Update-ComputerDetail $State
    }
    if ($lines) { Show-Dialog -Title $(if ($Add) { Tr 'Ajouter à un groupe' } else { Tr 'Retirer du groupe' }) -Message (@($lines) -join "`n") -Owner (Get-DetailOwner $State) }
}

function Get-ComputerAsMember($Row, [string]$Group, [hashtable]$Account) {
    # As Get-UserAsMember, for a computer: the server and the member Add-ADGroupMember and Remove-ADGroupMember take.
    $server = Get-DomainOfDN $Group
    if (-not $server -or $server -eq $Row.Domain) { return $Row.Domain, [string]$Row.DistinguishedName }
    if (-not $Account['Computer']) { $Account.Computer = Get-ADComputer -Server $Row.Domain -Identity $Row.DistinguishedName -ErrorAction Stop }
    $server, $Account.Computer
}

function Get-ComputerDhcpReadPool {
    # The runspaces the Réseau card's reads run on (Start-BackgroundRead -Pool), opened at the first read: not the DHCP
    # tab's (Get-DhcpReadPool), as slow cards would then hold its runspaces and the tab's list would wait for
    # them, and the reverse. Made as that pool is (no AD module, which no DHCP read uses; the DhcpServer module is loaded by
    # each read). The rule « one read at a time per server » is the tab's (its queue, DhcpPage.ps1), not the card's: the
    # card's reads are single light calls, outside that queue, and two cards may ask the same server together. One that
    # broke is disposed of for a new one.
    $pool = $script:ComputerDhcpReadPool
    if ($pool -and "$($pool.RunspacePoolStateInfo.State)" -notin 'Closing', 'Closed', 'Broken') { return $pool }
    if ($pool) { try { $pool.Dispose() } catch { Write-Verbose "Runspaces de la carte DHCP : $_" } }
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $script:ComputerDhcpReadPool = [runspacefactory]::CreateRunspacePool(1, $script:ComputerDhcpReadRunspaces, $state, $Host)
    $null = $script:ComputerDhcpReadPool.BeginOpen($null, $null)
    $script:ComputerDhcpReadPool
}

function Get-ComputerDhcpAdded {
    # The servers added to the DHCP tab (lower case): what the tab holds in memory once it has read them (Start-DhcpLoad),
    # which is what it asks and shows even when saving them failed (Save-DhcpServerChoice); else what parametres.json keeps
    # (Get-DhcpServerChoice), as before the tab was opened.
    $page = Get-Variable -Name DhcpPage -Scope Script -ValueOnly -ErrorAction Ignore
    if ($page -and $page['ChoiceRead']) { return @($page['Saved']) }
    @(Get-DhcpServerChoice)
}

function Get-ComputerDhcpCacheMark {
    # What tells that the DHCP tab's Tout actualiser cleared the caches (Clear-DhcpCache) since: how many full clears there
    # were (DhcpCacheGeneration), compared by value (Test-ComputerDhcpCacheMark).
    Get-Variable -Name DhcpCacheGeneration -Scope Script -ValueOnly -ErrorAction Ignore
}

function Test-ComputerDhcpCacheMark($Mark) {
    # Whether the caches are still the ones that were there when the read started ($Mark: Get-ComputerDhcpCacheMark's; none
    # taken, nothing to compare with: yes).
    if ($null -eq $Mark) { return $true }
    $Mark -eq (Get-ComputerDhcpCacheMark)
}

function Get-ComputerDhcpName($Row) {
    # The DNS name the Réseau card asks the DNS for, from the window's row: the computer's own, as the grid's row has it
    # (HostName: its dNSHostName, or its bare name when AD has none), made of its name and its domain's when that's all
    # it has. '' for a computer with no name at all.
    $computer = $Row.Computer
    $hostName = if ($computer -and $computer.PSObject.Properties['HostName']) { "$($computer.HostName)".Trim().TrimEnd('.') } else { '' }
    if ($hostName.Contains('.')) { return $hostName }
    $name = if ($hostName) { $hostName } else { "$($Row.Name)".Trim() }
    if ($name -and "$($Row.Domain)") { "$name.$($Row.Domain)" } else { $name }
}

function Resolve-ComputerDhcpAddress([string]$Name) {
    # The computer's IPv4 address from the DNS, on a DHCP runspace: Address ('' when the DNS gives none) and Problem ('' or
    # why the DNS couldn't say, in Windows' language). Resolve-DnsName can take seconds on a DNS server that doesn't
    # answer, so it never runs on the window's thread. With the fake AD the runspace has no fake DNS of its own: its
    # module (ComputerDhcpDnsModule, sent with the read) lends it Resolve-DnsName, over the same fake AD (the process
    # keeps it). A computer with several addresses (cable and Wi-Fi) has the first the DNS gives: the one a client that
    # connects to the name gets first, and what its lease is looked up by.
    $answer = [pscustomobject]@{ Address = ''; Problem = '' }
    try {
        $module = Get-Variable -Name ComputerDhcpDnsModule -Scope Script -ValueOnly -ErrorAction Ignore
        if ($module -and -not (Get-Module -Name ([System.IO.Path]::GetFileNameWithoutExtension($module)))) {
            Import-Module -Name $module -Function Resolve-DnsName -Global -ErrorAction Stop
        }
        # The DNS only: without -DnsOnly, a name the DNS doesn't know is asked of the local network (LLMNR, NetBIOS), where
        # any machine can answer it, and the card would give that machine's lease.
        $found = @(Resolve-DnsName -Name $Name -Type A -DnsOnly -ErrorAction Stop)
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        # « name : reason »: the name is in the line that says it, once.
        $reason = ConvertTo-FrenchError $_.Exception.Message
        $answer.Problem = Get-DhcpFirstSentence ($reason -replace ('^\s*' + [regex]::Escape($Name) + '\s*:\s*'), '')
        return $answer
    }
    foreach ($record in $found) {
        $ip = $null
        if ("$($record.Type)" -eq 'A' -and [System.Net.IPAddress]::TryParse("$($record.IPAddress)", [ref]$ip) -and $ip.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
            $answer.Address = $ip.ToString()
            break
        }
    }
    $answer
}

function Select-ComputerDhcpServer {
    # The servers to ask for an address, in the order to ask them: those of $Server (the checked ones) that can have its
    # lease. First the servers whose scopes are known ($Read: the server reads kept, without a problem) and that have one
    # holding the address (Test-DhcpInScope), as they are the likeliest to have it; then those that weren't read yet or
    # whose read failed, as nothing says they haven't it. A server whose scopes are known and don't hold the address is
    # left out. Each set in name order.
    param([object[]]$Server = @(), [string]$Address, [object[]]$Read = @())
    $reads = @{}
    foreach ($each in $Read) { $reads["$($each.Server)".ToLowerInvariant()] = $each }
    $inScope = [System.Collections.Generic.List[object]]::new()
    $unknown = [System.Collections.Generic.List[object]]::new()
    foreach ($each in @($Server | Sort-Object Name)) {
        $cached = $reads["$($each.Name)".ToLowerInvariant()]
        if (-not $cached -or $cached.Problem) { $unknown.Add($each) }
        elseif (@($cached.Scopes | Where-Object { Test-DhcpInScope $_ $Address }).Count) { $inScope.Add($each) }
    }
    $inScope.ToArray()
    $unknown.ToArray()
}

function Get-ComputerDhcpAnswer {
    # Find-DhcpLease on each server to ask (Select-ComputerDhcpServer), one after the other, each a single call, up to the
    # first lease found: an address has its lease on one server, or on it and its failover partner, which has the same, so
    # once a server gave it there is nothing more to learn, and the servers after it aren't asked. The answers, in the
    # order asked. $Failed: the servers that failed a moment ago (Get-DhcpRecentFailure, by name in lower case, with why),
    # not asked again: their answer is that failure, marked Kept, as each would hold the read up for as long again.
    param([object[]]$Server = @(), [string]$Address, [object[]]$Read = @(), [hashtable]$Failed = @{})
    $answers = [System.Collections.Generic.List[object]]::new()
    foreach ($each in @(Select-ComputerDhcpServer $Server $Address $Read)) {
        $why = $Failed["$($each.Name)".ToLowerInvariant()]
        if ($why) {
            $answers.Add([pscustomobject]@{ Server = $each.Name; Address = $Address; Lease = $null; Problem = [string]$why; ReadAt = [datetime]::Now; Kept = $true })
            continue
        }
        $answer = Find-DhcpLease $each.Name $Address
        $answers.Add($answer)
        if ($answer.Lease) { break }
    }
    $answers.ToArray()
}
function Read-ComputerDhcp {
    # The whole read of the Réseau card, one job on a DHCP runspace: the servers AD authorizes (the list $ServerList the
    # window kept, or read here: ServerList is then the list to keep, which only the window's thread may store), the
    # computer's address from the DNS, then its lease on the servers to ask. Everything the card shows is in what it
    # gives: Name (the DNS name asked), Address and DnsProblem, ServerList, ListProblem, ServerCount (the servers in AD),
    # CheckedCount, Answers (Find-DhcpLease's) and ReadAt. The list first, as it decides whether the card is there at all:
    # none of the rest is read when it isn't. $Added: the servers added to the DHCP tab, $Read: the servers' reads
    # the window kept (their scopes tell which servers to ask), $Failed: the servers not to ask again (Get-ComputerDhcpAnswer).
    param([string]$DnsName, $ServerList, [string[]]$Added = @(), [object[]]$Read = @(), [hashtable]$Failed = @{})
    $result = [pscustomobject]@{
        Name = $DnsName; Address = ''; DnsProblem = ''; ServerList = $null; ListProblem = ''; ServerCount = 0; CheckedCount = 0; Answers = @(); ReadAt = [datetime]::Now
    }
    $list = $ServerList
    if (-not $list) { $list = Get-DhcpServerList; $result.ServerList = $list }
    $result.ListProblem = [string]$list.Problem
    $servers = @($list.Servers)
    $result.ServerCount = $servers.Count
    if ($result.ListProblem -or -not $servers.Count -or -not $DnsName) { return $result }
    $checked = @(Get-DhcpAddedServer $servers $Added)
    $result.CheckedCount = $checked.Count
    # No server added: the card says so (Get-ComputerDhcpCard), and the DNS isn't asked either.
    if (-not $checked.Count) { return $result }
    $dns = Resolve-ComputerDhcpAddress $DnsName
    $result.Address = $dns.Address
    $result.DnsProblem = $dns.Problem
    if ($dns.Address -and $checked.Count) { $result.Answers = @(Get-ComputerDhcpAnswer $checked $dns.Address $Read $Failed) }
    $result.ReadAt = [datetime]::Now
    $result
}

function Get-ComputerDhcpReadFunction {
    # What Read-ComputerDhcp needs on its runspace besides the reads of Dhcp.ps1 (Get-DhcpReadFunction).
    @(Get-DhcpReadFunction) + 'Resolve-ComputerDhcpAddress', 'Get-ComputerDhcpAnswer', 'Select-ComputerDhcpServer', 'Test-DhcpInScope', 'Get-DhcpAddedServer', 'Resolve-DhcpAdded', 'Test-DhcpSmallSite', 'Test-DhcpAdded'
}

function Get-ComputerDhcpReadVariable {
    # And its variables: Dhcp.ps1's, and the fake AD's module when there is one, for its DNS (Resolve-ComputerDhcpAddress).
    $fake = Get-Variable -Name fakeADModule -Scope Script -ValueOnly -ErrorAction Ignore
    (Get-DhcpReadVariable) + @{ ComputerDhcpDnsModule = $(if ($fake) { [string]$fake } else { '' }) }
}

function Get-ComputerDhcpTimeout($List, [string[]]$Added = @()) {
    # How long the read may take, in seconds, counted from when it starts on its runspace: the DNS's, the list's (when it
    # has to be read: $List is $null) and a call's for each server it may ask, one after the other. A server that doesn't
    # answer takes most of a call's limit (21 seconds before Windows gives up), so the limit has to leave room for each of
    # them: the card, which waits for nothing else, then says what it found, not a time out. Without the list, the
    # servers a site usually has (ComputerDhcpUsualServers).
    $seconds = $script:ComputerDhcpDnsSeconds
    $count = $script:ComputerDhcpUsualServers
    if ($List) { $count = @(Get-DhcpAddedServer @($List.Servers) $Added).Count } else { $seconds += Get-DhcpTimeout 'List' }
    $seconds + (Get-DhcpTimeout 'Find') * [Math]::Max(1, $count)
}

function Get-ComputerDhcpFailureText($Answer, [object[]]$Server = @()) {
    # What the servers that couldn't be asked say, once for each reason: « DHCP-03 : accès refusé », or
    # « DHCP-01, DHCP-02 : le serveur ne répond pas ; DHCP-03 : accès refusé ». $Answer: Find-DhcpLease's answers with a
    # Problem; $Server: AD's list, for a name two servers share (Get-DhcpDistinctName). '' for none.
    $failed = @($Answer)
    if (-not $failed.Count) { return '' }
    $parts = foreach ($reason in @($failed | ForEach-Object { $_.Problem } | Select-Object -Unique)) {
        $names = @($failed | Where-Object { $_.Problem -eq $reason } | ForEach-Object { Get-DhcpDistinctName $_.Server $Server })
        (Tr '{0} : {1}') -f ($names -join ', '), $reason
    }
    $parts -join (Tr ' ; ')
}

function Get-ComputerDhcpCard {
    # What the Réseau card shows, from $Dhcp (the window's State.Dhcp: Result, Read-ComputerDhcp's answer, and Problem, why
    # there is none) and the computer's name; $Server and $Read: the servers AD authorizes and the ones read that the window
    # keeps, to say a lease's scope and failover partner (Étendue, Serveur) as far as they're known. $null when the card
    # is left out ($Dhcp is $null: Test-ComputerDhcpHidden): no card, no line. Before the read is asked for ($Dhcp.Idle), it
    # has only its button (Idle). A read that found no server to ask says so: it was asked for, and gets an answer.
    # Else a hashtable: Rows (label, value, id, tone, as the other cards'), or Line (one sentence, in Tone 'warn' or none) when there's no lease to show, Warn and Note (more lines: a name that doesn't fit the address,
    # the servers that failed when the others had no lease), Address (what Voir dans DHCP searches, '' for none) and Reading.
    param($Dhcp, [string]$ComputerName, [object[]]$Server = @(), [object[]]$Read = @(), [datetime]$Now = [datetime]::Now)
    if ($null -eq $Dhcp) { return $null }
    $card = @{ Idle = $false; Reading = $false; Rows = @(); Line = ''; Tone = ''; Warn = ''; Note = ''; Address = '' }
    if ($Dhcp['Idle']) { $card.Idle = $true; return $card }
    $result = $Dhcp.Result
    if (-not $result) {
        if ($Dhcp.Problem) { $card.Line = (Tr 'Non lu : {0}') -f $Dhcp.Problem; $card.Tone = 'warn' }
        else { $card.Reading = $true; $card.Line = Tr 'Lecture…' }
        return $card
    }
    if ($result.ListProblem) { $card.Line = (Tr 'Non lu : {0}') -f $result.ListProblem; $card.Tone = 'warn'; return $card }
    if (-not $result.ServerCount) { $card.Line = Tr 'Aucun serveur DHCP n''est autorisé dans l''AD.'; return $card }
    if (-not $result.CheckedCount) { $card.Line = Tr 'Aucun serveur ajouté sur la page DHCP.'; return $card }
    $card.Address = $result.Address
    if (-not $result.Name) { $card.Line = Tr 'Pas de nom DNS pour cet ordinateur'; return $card }
    if (-not $result.Address) {
        $card.Line = if ($result.DnsProblem) { (Tr 'Pas d''adresse IPv4 dans le DNS pour {0} : {1}') -f $result.Name, $result.DnsProblem }
                     else { (Tr 'Pas d''adresse IPv4 dans le DNS pour {0}') -f $result.Name }
        return $card
    }
    $answers = @($result.Answers)
    $failures = Get-ComputerDhcpFailureText @($answers | Where-Object { $_.Problem }) $Server
    $found = $answers | Where-Object { $_.Lease } | Select-Object -First 1
    if (-not $found) {
        # No server was asked: the scopes known of every checked server exclude the address (Select-ComputerDhcpServer), which
        # isn't the same as servers that had no lease for it (a VPN or a static address).
        if (-not $answers.Count) { $card.Line = (Tr 'Aucune étendue des serveurs ajoutés ne contient {0}') -f $result.Address; return $card }
        # Every server asked failed: their reasons are the line. Some did and others had no lease: no lease, and the reasons
        # under it, as the others can't have had it.
        if ($answers.Count -and @($answers | Where-Object { $_.Problem }).Count -eq $answers.Count) { $card.Line = $failures; $card.Tone = 'warn' }
        else { $card.Line = (Tr 'Aucun bail pour {0} sur les serveurs DHCP ajoutés') -f $result.Address; $card.Note = $failures }
        return $card
    }
    $lease = $found.Lease
    $key = "$($found.Server)".ToLowerInvariant()
    # What the reads kept know of the lease's server: its scope (by name and prefix, else by its id) and its failover partner.
    $scope = $null
    $cached = $Read | Where-Object { "$($_.Server)".ToLowerInvariant() -eq $key } | Select-Object -First 1
    if ($cached -and -not $cached.Problem) { $scope = @($cached.Scopes) | Where-Object { $_.ScopeId -eq $lease.ScopeId } | Select-Object -First 1 }
    $serverText = Get-DhcpDistinctName $found.Server $Server
    $pair = @(Merge-DhcpServerScope $Read $Server) | Where-Object { $_.Servers -contains $key } | Select-Object -First 1
    if ($pair -and @($pair.Servers).Count -gt 1) {
        $partners = @($pair.Servers | Where-Object { $_ -ne $key } | ForEach-Object { Get-DhcpDistinctName $_ $Server }) -join ' ⇄ '
        $serverText = (Tr '{0} ⇄ {1}, en basculement') -f $serverText, $partners
    }
    $scopeText = if (-not $scope) { $lease.ScopeId }
                 elseif ($scope.Name -and $scope.Name -ne $scope.ScopeId) { "$($scope.Name) · $($scope.Prefix)" }
                 else { $scope.Prefix }
    # A lease that isn't active says its state (expiré, réservé…), as the grid does.
    $stateText = if ($lease.State -eq 'Active') { Tr 'bail actif' } else { "$($lease.StateText)".ToLowerInvariant() }
    $leaseText = if ($null -eq $lease.Expires) { Tr 'n''expire pas' }
                 elseif ($lease.Expires -ge $Now) { (Tr 'expire {0}') -f $lease.ExpiresText }
                 else { (Tr 'expiré {0}') -f $lease.ExpiresText }
    $rows = [System.Collections.Generic.List[object]]::new()
    $rows.Add(@((Tr 'Adresse IP'), "$($lease.IPAddress) · $stateText", 'ip'))
    $rows.Add(@((Tr 'Adresse MAC'), $lease.MAC, 'mac'))
    $rows.Add(@((Tr 'Serveur'), $serverText, 'server'))
    $rows.Add(@((Tr 'Étendue'), $scopeText, 'scope'))
    $rows.Add(@((Tr 'Bail'), $leaseText, 'lease'))
    $rows.Add(@((Tr 'Réservation'), $(if ($lease.State -eq 'ActiveReservation') { Tr 'oui' } else { Tr 'aucune' }), 'reservation'))
    # The name DHCP has for the address when it isn't the computer's, whatever the domain it's given with: the DNS names
    # a computer that another one leases from the DHCP, so its DNS record is probably an old one. The computer's is its name
    # in AD or the one the DNS was asked (a computer renamed in AD whose PC still has its old name is in the DNS under that one).
    $dhcpName = "$($lease.HostName)"
    $dhcpLabel = ($dhcpName -split '\.')[0]
    # Not for a declined address: its name is BAD_ADDRESS, and what it says is an address conflict (a client found the
    # address already in use, often this very computer with a fixed address), not a stale DNS record.
    if ($lease.State -eq 'Declined' -or $dhcpName -eq 'BAD_ADDRESS') {
        $card.Warn = Tr 'Adresse refusée par un client : conflit d''adresse ?'
    }
    elseif ($dhcpName -and $dhcpLabel -ne ($ComputerName -split '\.')[0]) {
        if ($dhcpLabel -ne (("$($result.Name)") -split '\.')[0]) {
            $rows.Add(@((Tr 'Nom dans DHCP'), $dhcpName, 'name', 'warn'))
            $card.Warn = (Tr 'Le DNS donne {0} pour {1} : un ancien enregistrement ?') -f $lease.IPAddress, $ComputerName
        }
        # The lease has the name of the computer's DNS name in AD (dNSHostName), not its own: a computer renamed in AD whose
        # PC still has its old name, or a dNSHostName set to another machine's by someone who may write it. Not a stale
        # record, so no warning; but the name is shown, so the second case is seen for what it is.
        else { $rows.Add(@((Tr 'Nom dans DHCP'), $dhcpName, 'name')) }
    }
    $card.Rows = $rows.ToArray()
    # No note about the servers that failed: the lease is there, and a failure matters only when it may hide one.
    $card
}

function Get-ComputerDhcpContext {
    # What the window's thread has kept that the card's wording needs: the servers AD authorizes (Get-DhcpServerListCache)
    # and their reads (Get-DhcpServerCache), as Get-ComputerDhcpCard's -Server and -Read.
    $list = Get-DhcpServerListCache
    $servers = if ($list) { @($list.Servers) } else { @() }
    @{ Server = $servers; Read = @($servers | ForEach-Object { Get-DhcpServerCache $_.Name } | Where-Object { $_ }) }
}

function Get-ComputerDhcpCardOf($State) {
    # The card of a window, from its Dhcp and what's kept (Get-ComputerDhcpContext): $null while it's left out.
    $context = Get-ComputerDhcpContext
    Get-ComputerDhcpCard $State['Dhcp'] ([string]$State.Row.Name) $context.Server $context.Read
}

function Get-ComputerDhcpBodyXaml($Card, [switch]$Standalone) {
    # The card's content: its rows, or its line, then the warning and the note. -Standalone: with the XAML namespaces, to
    # parse on its own (Update-ComputerDhcpCard fills the card in place); else part of the body's, which has them. The
    # texts are made here (already in this run's language), so they go in as values (ConvertTo-XamlValue).
    $x = { param($value) ConvertTo-XamlValue $value }
    $parts = [System.Collections.Generic.List[string]]::new()
    if ($Card.Idle) {
        $parts.Add("<Button x:Name=`"computer_detail_dhcp_read`" HorizontalAlignment=`"Left`" Margin=`"14,2,14,8`" Content=`"$(& $x (Tr 'Lire le bail'))`" ToolTip=`"$(& $x (Tr 'Chercher l''adresse de l''ordinateur dans le DNS, puis son bail sur les serveurs DHCP'))`"/>")
    }
    if (@($Card.Rows).Count) { $parts.Add((Get-DetailRowsXaml @($Card.Rows) 'computer_detail_dhcp')) }
    if ($Card.Line) {
        $color = if ($Card.Tone -eq 'warn') { ' Foreground="{DynamicResource R.WarnText}"' } else { ' Style="{StaticResource Txt.Muted}"' }
        $parts.Add("<TextBlock x:Name=`"computer_detail_dhcp_state`"$color Margin=`"14,2,14,6`" TextWrapping=`"Wrap`" Text=`"$(& $x $Card.Line)`"/>")
    }
    if ($Card.Warn) {
        $parts.Add("<TextBlock x:Name=`"computer_detail_dhcp_warn`" Foreground=`"{DynamicResource R.WarnText}`" FontSize=`"12`" Margin=`"14,2,14,6`" TextWrapping=`"Wrap`" Text=`"$(& $x $Card.Warn)`"/>")
    }
    if ($Card.Note) {
        $parts.Add("<TextBlock x:Name=`"computer_detail_dhcp_note`" Style=`"{StaticResource Txt.Muted}`" FontSize=`"12`" Margin=`"14,2,14,6`" TextWrapping=`"Wrap`" Text=`"$(& $x $Card.Note)`"/>")
    }
    $namespaces = if ($Standalone) { ' xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"' }
    "<StackPanel$namespaces>$($parts -join '')</StackPanel>"
}

function Get-ComputerDhcpXaml($Card) {
    # The Réseau (DHCP) card: read only, with Voir dans DHCP in its header (off until there's an address to look for:
    # Set-ComputerDhcpLink). Its content is in a ContentControl that Update-ComputerDhcpCard fills when the read ends,
    # the whole card in a panel it can fold away, as left out, once it knows. Its title is Tr's, as it's the card's key
    # ($DetailSectionKeys).
    $title = Tr 'Réseau (DHCP)'
    $action = '<Button x:Name="computer_detail_dhcp_open" Grid.Column="2" IsEnabled="False" ToolTip="Chercher cette adresse dans DHCP" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:search:14}}<TextBlock Text="Voir dans DHCP" Margin="8,0,0,0"/></StackPanel></Button>'
    $body = "<ContentControl x:Name=`"computer_detail_dhcp_content`" IsTabStop=`"False`">$(Get-ComputerDhcpBodyXaml $Card)</ContentControl>"
    "<StackPanel x:Name=`"computer_detail_dhcp_card`">$(Get-DetailCardXaml $title $body $action -Tone 'readonly')</StackPanel>"
}

function Set-ComputerDhcpLink($Body, $Card) {
    # Voir dans DHCP, on when there's an address to look for and the DHCP tab to look in (Show-DhcpSearch: DhcpPage.ps1).
    $button = $Body.FindName('computer_detail_dhcp_open')
    if ($button) { $button.IsEnabled = [bool]($Card -and $Card.Address -and (Get-Command Show-DhcpSearch -ErrorAction SilentlyContinue)) }
}

function Register-ComputerDhcpRead($Content) {
    # Lire le bail, when the card has it: its click starts the read, and the button gives way to « Lecture… ». The keys it
    # had go to the card's header, or they'd be nowhere.
    $button = $Content.FindName('computer_detail_dhcp_read')
    if (-not $button) { return }
    $button.Add_Click({
        param($button)
        $state = [System.Windows.Window]::GetWindow($button).Tag
        $keys = $button.IsKeyboardFocused
        Start-ComputerDhcpRead $state
        $header = if ($keys) { $state.Body.Content.FindName('user_section_reseau') }
        if ($header) { $null = $header.Focus() }
    })
}

function Update-ComputerDhcpCard($State) {
    # What the DHCP read gave (or that it started again), in the cards already shown: the card's content in place, and the
    # card out of the body when it's left out, or back in. Not the whole body, which AD's read rebuilds (and builds the
    # card as State.Dhcp then has it). Nothing to do before AD's cards are there, or when they were built without the card:
    # the rebuild after the next AD read has it.
    $body = if ($State['Body']) { $State.Body.Content }
    if ($body -isnot [System.Windows.Controls.Panel]) { return }
    $outer = $body.FindName('computer_detail_dhcp_card')
    $content = $body.FindName('computer_detail_dhcp_content')
    if (-not $outer -or -not $content) { return }
    $card = Get-ComputerDhcpCardOf $State
    $outer.Visibility = if ($card) { 'Visible' } else { 'Collapsed' }
    if ($card) {
        $content.Content = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDhcpBodyXaml $card -Standalone))
        Register-ComputerDhcpRead $content.Content
    }
    Set-ComputerDhcpLink $body $card
}

function Test-ComputerDhcpHidden($List) {
    # Whether the card is left out, from what's known without asking the network: the DhcpServer module isn't here, or the
    # list of servers kept ($List, $null when none is) says none is authorized, couldn't be read, or has none that was added
    # to the DHCP tab. Someone without the DHCP tools, or at a site without a DHCP server, has no use for it.
    if (Get-DhcpModuleProblem) { return $true }
    if (-not $List) { return $false }
    [bool]($List.Problem -or -not @($List.Servers).Count -or -not @(Get-DhcpAddedServer @($List.Servers) @(Get-ComputerDhcpAdded)).Count)
}

function Set-ComputerDhcpIdle($State) {
    # The card before its read is asked for: its button only, or left out. Nothing is asked of AD, the DNS or a server.
    $list = Get-DhcpServerListCache
    if (Test-DhcpListRetry $list) { $list = $null }
    $State.Dhcp = if (Test-ComputerDhcpHidden $list) { $null } else { @{ Result = $null; Problem = ''; Idle = $true } }
}

function Start-ComputerDhcpRead($State) {
    # The Réseau card's read, in the background on the card's own runspaces (Get-ComputerDhcpReadPool), when Lire le bail is
    # clicked, and on Actualiser from then on: a job of its own, which never holds the AD cards up. One at a time: another
    # asked meanwhile follows it. The card stays, whatever's known: it was asked for, so when there's nothing to ask it says
    # why (Get-ComputerDhcpCard). The server list isn't read again on Actualiser (the DHCP tab's does): the job reads it only when
    # nothing has, or when the one kept couldn't be read a while ago (Test-DhcpListRetry), and gives it back for the
    # window's thread to keep, as the cache is its script's. The servers that failed a moment ago aren't asked again
    # (Get-DhcpRecentFailure), unless it's Actualiser, which also asks every server added whatever the scopes the DHCP
    # tab kept, as they may have changed.
    if ($State['DhcpReading']) { $State.DhcpAgain = $true; if ($State['Refresh']) { $State.DhcpFresh = $true }; return }
    $fresh = $State['Refresh'] -or $State['DhcpFresh']
    $State.DhcpStarted = $true
    $State.DhcpAgain = $false
    $State.DhcpFresh = $false
    $list = Get-DhcpServerListCache
    if (Test-DhcpListRetry $list) { $list = $null }
    $State.Dhcp = @{ Result = $null; Problem = Get-DhcpModuleProblem }
    if (-not $State.Dhcp.Problem) {
        try {
            $added = @(Get-ComputerDhcpAdded)
            $State.DhcpMark = Get-ComputerDhcpCacheMark
            # On Actualiser no server is left out for what its scopes were when the DHCP tab read them: they may have changed since.
            $reads = if ($list -and -not $fresh) { @(@($list.Servers) | ForEach-Object { Get-DhcpServerCache $_.Name } | Where-Object { $_ }) } else { @() }
            $failed = if ($fresh) { @{} } else { Get-DhcpRecentFailure }
            $seconds = Get-ComputerDhcpTimeout $list $added
            $State.DhcpReading = $true
            Start-BackgroundRead -Command 'Read-ComputerDhcp' -Arguments @((Get-ComputerDhcpName $State.Row), $list, $added, $reads, $failed) `
                -Functions (Get-ComputerDhcpReadFunction) -Variables (Get-ComputerDhcpReadVariable) -Pool (Get-ComputerDhcpReadPool) -Timeout $seconds `
                -Context @{ State = $State; Seconds = $seconds } -OnDone ${function:Complete-ComputerDhcpRead}
        }
        catch {
            $State.DhcpReading = $false
            $State.Dhcp = @{ Result = $null; Problem = ConvertTo-FrenchError $_.Exception.Message }
        }
    }
    Update-ComputerDhcpCard $State
}

function Complete-ComputerDhcpRead {
    # The DHCP read's end: its result in the window's state, and the card filled in place. A read that ran out of time or
    # failed says so on the card's line (Get-DhcpTimeoutReason); the AD cards are as they were. The server list it had to
    # read is kept for the DHCP tab and the next windows. Closed meanwhile: nothing to show it in.
    param($context, $result, $problem, $timedOut)
    $state = $context.State
    if ($state['Closed']) { return }
    $state.DhcpReading = $false
    if ($result -and -not $problem -and -not $timedOut) {
        # A read that began before the DHCP tab's Tout actualiser cleared the caches (Clear-DhcpCache) doesn't write what it
        # knew back: its card is shown, but the old list and the old failures aren't kept over the new ones.
        if (Test-ComputerDhcpCacheMark $state['DhcpMark']) {
            if ($result.ServerList) { Set-DhcpServerListCache $result.ServerList }
            Set-DhcpFindAnswer @($result.Answers)
        }
        $state.Dhcp = @{ Result = $result; Problem = '' }
    }
    else {
        $why = if ($timedOut) { Get-DhcpTimeoutReason $context.Seconds } elseif ($problem) { ConvertTo-FrenchError $problem } else { Tr 'rien n''a été renvoyé' }
        $state.Dhcp = @{ Result = $null; Problem = $why }
    }
    Update-ComputerDhcpCard $state
    if ($state['DhcpAgain']) { Start-ComputerDhcpRead $state }
}

function Show-ComputerDhcpSearch($State) {
    # Voir dans DHCP: the DHCP tab, searching the computer's address, on the server whose lease the card shows (DhcpPage.ps1's
    # Show-DhcpSearch), over which this window stays, as Ordinateurs de l'utilisateur's search runs under a user's.
    $dhcp = $State['Dhcp']
    $address = if ($dhcp -and $dhcp.Result) { [string]$dhcp.Result.Address }
    if (-not $address -or -not (Get-Command Show-DhcpSearch -ErrorAction SilentlyContinue)) { return }
    $found = @($dhcp.Result.Answers | Where-Object { $_.Lease })
    Show-DhcpSearch $address $(if ($found.Count) { [string]$found[0].Server })
    Show-DetailNotice $State (Tr 'Recherche lancée dans DHCP.')
}

function Get-ComputerDhcpText($State) {
    # Copier's lines for the Réseau card, once it's read: its title, each row or its line, the warning and the note, and a
    # blank line. None before its read was asked for, while it reads or when it's left out.
    $context = Get-ComputerDhcpContext
    $card = Get-ComputerDhcpCard $State['Dhcp'] ([string]$State.Row.Name) $context.Server $context.Read
    if (-not $card -or $card.Idle -or $card.Reading) { return @() }
    $lines = @(Tr 'Réseau (DHCP)')
    foreach ($entry in $card.Rows) { $lines += '  ' + ((Tr '{0} : {1}') -f $entry[0], $(if ("$($entry[1])") { $entry[1] } else { '—' })) }
    foreach ($text in $card.Line, $card.Warn, $card.Note) { if ($text) { $lines += "  $text" } }
    $lines + ''
}

function Get-ComputerDetailText($State) {
    # Copier: every card as text (Réseau (DHCP) among them once it's read), then the groups with how the computer belongs to
    # them.
    $sections = Get-ComputerDetailSection $State.Detail
    $lines = @("$($State.Row.Name) ($($State.Row.Domain))", '')
    foreach ($title in $sections.Keys) {
        $lines += Tr $title
        foreach ($entry in $sections[$title]) { $lines += '  ' + ((Tr '{0} : {1}') -f $entry[0], $(if ("$($entry[1])") { $entry[1] } else { '—' })) }
        $lines += ''
        # Réseau (DHCP), where the window shows it, once it's read.
        if ($title -eq 'Connexion') { $lines += Get-ComputerDhcpText $State }
    }
    $lines += Tr 'Groupes'
    foreach ($group in $State.Detail.Groups) { $lines += "  $($group.Name) ($(Tr $group.Membership))" }
    $lines -join [Environment]::NewLine
}

function Get-ComputerDetailRead($State) {
    # What Start-DetailRead runs for a computer: read where its changes go (Get-UserServer, argument 1), looked up on
    # the read's runspace when it isn't known yet (Start-UserServerRead).
    @{ Command = 'Read-ComputerDetail'; Arguments = @($State.Row, $null); Domain = $State.Row.Domain; At = 1
       Functions = 'Get-ObjectGroup', 'Read-TokenGroup', 'Get-DomainOfSid', 'Get-DomainOfDN', 'Get-LdapText', 'Test-ServerDown', 'Get-DomainFallback', 'Get-DomainDown', 'Set-DomainDown' }
}

function Show-ComputerDetail($Computer, $Owner, $Icon) {
    # The window opens at once, « Lecture… »; the computer is read in the background. A row of the page ($Computer):
    # the window keeps a copy, and acts on the page's row while the grid lists it (Get-ComputerDetailTarget).
    $row = [pscustomobject]@{
        Name = [string]$Computer.ComputerName; Domain = [string]$Computer.Domain; DistinguishedName = [string]$Computer.DistinguishedName; Computer = $Computer.PSObject.Copy()
    }
    # Dhcp: the Réseau (DHCP) card's read (Get-ComputerDhcpCard says what it shows), kept here for the body's rebuilds.
    Show-DetailWindow @{ Row = $row; Detail = $null; Update = 'Update-ComputerDetail'; Read = 'Get-ComputerDetailRead'; CopyText = 'Get-ComputerDetailText'
                         Dhcp = $null; DhcpStarted = $false; DhcpReading = $false; DhcpAgain = $false; DhcpMark = $null; Refresh = $false } `
        'computer_detail' ((Tr 'Propriétés de {0}') -f $row.Name) $Owner $Icon -Glyph 'monitor'
}

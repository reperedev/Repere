# Propriétés… of a computer: what AD knows of it, in the window a user's Propriétés uses (UserDetails.ps1), read from AD
# only, so it opens for a computer that is off. The Réseau (DHCP) card is the one that isn't read from AD: the
# computer's lease, found by the address the DNS gives its name. It's read only when asked (Lire le bail), never because
# the window opened, and left out when it's already known that DHCP can't be read here at all.

# Days after which a date takes the warning's color. A computer on the domain changes its account's password every 30
# days: 60 is two changes missed.
$script:ComputerLogonStaleDays = 90
$script:ComputerPasswordStaleDays = 60
# In seconds, before any DHCP server is asked: Resolve-DnsName waits several seconds for a DNS server that doesn't
# answer.
$script:ComputerDhcpDnsSeconds = 10
# The servers a site usually has (two failover pairs), for the time limit when AD's list isn't read yet.
$script:ComputerDhcpUsualServers = 4
# The card's own runspaces, so that the cards and the DHCP tab never wait on each other. Two: a read stuck after its
# time limit ends on its own while the next goes on.
$script:ComputerDhcpReadRunspaces = 2
$script:ComputerDhcpReadPool = $null
# UserDetails.ps1's tables are keyed by the title in the run's language.
$script:DetailSectionKeys[(Tr 'Réseau (DHCP)')] = 'reseau'
$script:DetailSectionIcons[(Tr 'Réseau (DHCP)')] = 'server'

function Read-ComputerDetail($Row, [string]$Server, $Keep) {
    # On a search runspace, on $Server (the PDC, where the window's changes go) or another DC when it doesn't answer
    # (Down says which). Never the LAPS password: -Properties * would return it to whoever may read it, and a domain
    # that audits those reads would log one nobody asked for. $Keep: what the window shows, for a change that doesn't
    # touch the groups: they're kept when the computer, read again, has the same MemberOf, primary group and tokenGroups.
    # None of those has another domain's domain local groups: one it was added to elsewhere waits for a full reading (F5).
    $domain = $Row.Domain
    if (-not $Server) { $Server = $domain }
    $down = $null
    $dn = [string]$Row.DistinguishedName
    $properties = 'Description', 'OperatingSystem', 'OperatingSystemVersion', 'whenCreated', 'whenChanged', 'Location', 'ManagedBy', 'LastLogonDate',
        'PasswordLastSet', 'MemberOf', 'PrimaryGroup', 'PrimaryGroupID', 'ProtectedFromAccidentalDeletion'
    $expiries = 'msLAPS-PasswordExpirationTime', 'ms-Mcs-AdmPwdExpirationTime'
    # tokenGroups comes with the rest. A hardened domain can refuse it to whoever reads, which fails the whole query: read
    # again without it, only the inherited groups are left out, and the refusal is said in their place. Not after a
    # timeout: a slow DC isn't asked twice.
    $readOn = {
        param([string]$From)
        try { @{ Computer = Read-LapsComputer $dn $From $domain $expiries ($properties + 'tokenGroups'); Problem = $null } }
        catch {
            if ($_.Exception -is [System.ArgumentException] -or $_.Exception -is [System.TimeoutException] -or (Test-ServerDown $_) -or (Test-UserNotFound $_.Exception)) { throw }
            $refusal = $_.Exception.Message
            @{ Computer = Read-LapsComputer $dn $From $domain $expiries $properties; Problem = $refusal }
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
    $computer = $read.Computer | Select-Object Name, SamAccountName, DNSHostName, Description, Enabled, OperatingSystem, OperatingSystemVersion, whenCreated,
        whenChanged, Location, ManagedBy, LastLogonDate, PasswordLastSet, MemberOf, PrimaryGroup, PrimaryGroupID, ProtectedFromAccidentalDeletion, DistinguishedName
    # Only the attributes that have a value come back: the others read as none, strict mode or not.
    $expiry = $read.Computer | Select-Object 'msLAPS-PasswordExpirationTime', 'ms-Mcs-AdmPwdExpirationTime'
    $laps = if ($expiry.'msLAPS-PasswordExpirationTime') { @{ Kind = 'Windows LAPS'; Expires = $expiry.'msLAPS-PasswordExpirationTime' } }
            elseif ($expiry.'ms-Mcs-AdmPwdExpirationTime') { @{ Kind = Tr 'LAPS hérité'; Expires = $expiry.'ms-Mcs-AdmPwdExpirationTime' } }
            else { @{ Kind = $null; Expires = $null } }
    $texts = { param($Values) @($Values | Where-Object { $_ } | ForEach-Object { [string]$_ }) }
    $inherited = @{ Sids = @(& $texts ($read.Computer | Select-Object tokenGroups).tokenGroups); Problem = $read.Problem }
    # Counted at each reading: keys are deleted from the window, and Windows saves new ones, without a change of the computer.
    $keys = try {
        @{ Count = @(Get-ADObject -Server $Server -Filter "objectClass -eq 'msFVE-RecoveryInformation'" -SearchBase $dn -SearchScope OneLevel -ErrorAction Stop).Count; Problem = $null }
    }
    catch { @{ Count = 0; Problem = $_.Exception.Message } }
    $detail = @{ Row = $Row; Computer = $computer; Laps = $laps; BitLocker = $keys; Server = $Server; Down = $down; Sids = $inherited.Sids }
    # Not when a group shown couldn't be read (it has no type): it's tried again.
    if ($Keep -and -not $inherited.Problem -and -not @($Keep.Groups | Where-Object { -not $_.Type }).Count) {
        $memberships = { param($Of, $Sids) (@(& $texts $Of.MemberOf | Sort-Object) + "primary:$($Of.PrimaryGroup)" + @(& $texts $Sids | Sort-Object)) -join "`n" }
        if ((& $memberships $computer $inherited.Sids) -eq (& $memberships $Keep.Computer $Keep.Sids)) {
            return $detail + @{ Groups = @($Keep.Groups) }
        }
    }
    # As read, with its SID, which $computer leaves out.
    $detail + @{ Groups = @(Get-ObjectGroup $read.Computer $domain $inherited) }
}

function Get-ComputerDetailAge($Date, [int]$StaleDays) {
    # Text, « 2026-11-02 à 08 h 30 (il y a 21 jours) », and Tone, amber past $StaleDays or without a date.
    if (-not $Date) { return @{ Text = Tr 'Jamais'; Tone = 'warn' } }
    $today = (Get-Date).Date
    @{
        Text = '{0} ({1})' -f (Format-TextDate $Date), (Format-Age $Date $today)
        Tone = if (($today - $Date.Date).TotalDays -ge $StaleDays) { 'warn' }
    }
}

function Get-PasswordStaleText($Date) {
    if (-not $Date) { return Tr 'Mot de passe du compte jamais changé : compte créé d''avance, ou ordinateur jamais joint au domaine avec ce compte.' }
    (Tr 'Mot de passe du compte inchangé depuis {0} jours ou plus : l''ordinateur le change de lui-même tous les 30 jours, il n''a sans doute pas contacté le domaine depuis.') -f $script:ComputerPasswordStaleDays
}

function Get-ComputerDetailSection($Detail) {
    # The cards, as [ordered] title -> rows (label, value, id, tone, tooltip). The tooltip says why a value is in amber.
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
    # 516: Domain Controllers; 521: Read-only Domain Controllers.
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

function Get-ComputerDetailXaml($Detail, $Dhcp = $null, $Sections = (Get-ComputerDetailSection $Detail)) {
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add($script:DetailPanelXaml.Replace('user_detail_', 'computer_detail_'))
    $toggle = if ($Detail.Computer.Enabled) {
        '<Button x:Name="computer_detail_toggle" AutomationProperties.Name="Désactiver…" ToolTip="Désactiver l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:ban:14}}<TextBlock Text="Désactiver…" Margin="8,0,0,0"/></StackPanel></Button>'
    }
    else { '<Button x:Name="computer_detail_toggle" AutomationProperties.Name="Activer" ToolTip="Activer l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:checkcircle:14}}<TextBlock Text="Activer" Margin="8,0,0,0"/></StackPanel></Button>' }
    $hasLaps = [bool]$Detail.Laps.Kind
    $hasKeys = $Detail.BitLocker.Count -gt 0 -or [bool]$Detail.BitLocker.Problem
    foreach ($title in $sections.Keys) {
        $action = switch ($title) {
            'Ordinateur' {
                "<StackPanel Grid.Column=`"2`" Orientation=`"Horizontal`">$toggle" +
                '<Button x:Name="computer_detail_edit" AutomationProperties.Name="Description…" Margin="8,0,0,0" ToolTip="Modifier la description"><StackPanel Orientation="Horizontal">{{icon:pencil:14}}<TextBlock Text="Description…" Margin="8,0,0,0"/></StackPanel></Button>' +
                '<Button x:Name="computer_detail_move" AutomationProperties.Name="Déplacer…" Margin="8,0,0,0" ToolTip="Déplacer vers une autre OU"><StackPanel Orientation="Horizontal">{{icon:move:14}}<TextBlock Text="Déplacer…" Margin="8,0,0,0"/></StackPanel></Button></StackPanel>'
            }
            'Système' {
                '<Button x:Name="computer_detail_specs" AutomationProperties.Name="Caractéristiques…" Grid.Column="2" ToolTip="Matériel, Windows et réseau, lus sur l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:cpu:14}}<TextBlock Text="Caractéristiques…" Margin="8,0,0,0"/></StackPanel></Button>'
            }
            'Sécurité' {
                "<StackPanel Grid.Column=`"2`" Orientation=`"Horizontal`">" +
                "<Button x:Name=`"computer_detail_laps_open`" AutomationProperties.Name=`"Mot de passe LAPS…`" IsEnabled=`"$hasLaps`"><StackPanel Orientation=`"Horizontal`">{{icon:key:14}}<TextBlock Text=`"Mot de passe LAPS…`" Margin=`"8,0,0,0`"/></StackPanel></Button>" +
                "<Button x:Name=`"computer_detail_bitlocker_open`" AutomationProperties.Name=`"Clés BitLocker…`" Margin=`"8,0,0,0`" IsEnabled=`"$hasKeys`"><StackPanel Orientation=`"Horizontal`">{{icon:drivelock:14}}<TextBlock Text=`"Clés BitLocker…`" Margin=`"8,0,0,0`"/></StackPanel></Button></StackPanel>"
            }
            'Gestion' {
                '<StackPanel Grid.Column="2" Orientation="Horizontal">' +
                '<Button x:Name="computer_detail_physical_edit" AutomationProperties.Name="Emplacement…" ToolTip="Modifier l''emplacement physique"><StackPanel Orientation="Horizontal">{{icon:pencil:14}}<TextBlock Text="Emplacement…" Margin="8,0,0,0"/></StackPanel></Button>' +
                '<Button x:Name="computer_detail_manager" AutomationProperties.Name="Géré par…" Margin="8,0,0,0" ToolTip="Choisir qui gère l''ordinateur"><StackPanel Orientation="Horizontal">{{icon:user:14}}<TextBlock Text="Géré par…" Margin="8,0,0,0"/></StackPanel></Button></StackPanel>'
            }
            'Objet' {
                if ($Detail.Computer.ProtectedFromAccidentalDeletion) {
                    '<Button x:Name="computer_detail_protect" AutomationProperties.Name="Ne plus protéger…" Grid.Column="2" ToolTip="Permettre de le supprimer ou de le déplacer"><StackPanel Orientation="Horizontal">{{icon:unlock:14}}<TextBlock Text="Ne plus protéger…" Margin="8,0,0,0"/></StackPanel></Button>'
                }
                else { '<Button x:Name="computer_detail_protect" AutomationProperties.Name="Protéger" Grid.Column="2" ToolTip="Empêcher de le supprimer ou de le déplacer"><StackPanel Orientation="Horizontal">{{icon:lock:14}}<TextBlock Text="Protéger" Margin="8,0,0,0"/></StackPanel></Button>' }
            }
        }
        $tone = if ($title -in 'Système', 'Connexion') { 'readonly' } elseif ($title -eq 'Ordinateur' -and -not $Detail.Computer.Enabled) { 'danger' }
        $parts.Add((Get-DetailCardXaml $title (Get-DetailRowsXaml $sections[$title] 'computer_detail' -Copy 'dns') $action -Tone $tone))
        if ($title -eq 'Connexion' -and $Dhcp) { $parts.Add((Get-ComputerDhcpXaml $Dhcp)) }
        # What can be changed before what's only read.
        if ($title -eq 'Sécurité') { $parts.Add((Get-ComputerGroupXaml $Detail)) }
    }
    $parts.Add('</StackPanel>')
    Expand-Icon ($parts -join "`n")
}

function Get-ComputerGroupXaml($Detail) {
    $items = Get-DetailGroupItem $Detail.Groups $Detail.Row.Domain
    $body = if ($Detail.Groups.Count) { Get-DetailListXaml @($items) 'computer_group' (Tr 'À retirer') -FilterTip (Tr 'Filtrer les groupes') -NoMatch (Tr 'Aucun groupe.') }
            else { '<TextBlock Style="{StaticResource Txt.Muted}" Margin="14,0,14,8" Text="Membre d''aucun groupe."/>' }
    $action = @'
<StackPanel Grid.Column="2" Orientation="Horizontal">
  <Button x:Name="computer_group_remove" AutomationProperties.Name="{Binding Text, ElementName=computer_group_remove_label}" IsEnabled="False" ToolTip="Retirer des groupes directs cochés">
    <StackPanel Orientation="Horizontal">{{icon:trash:14}}<TextBlock x:Name="computer_group_remove_label" Text="Retirer…" Margin="8,0,0,0"/></StackPanel>
  </Button>
  <Button x:Name="computer_group_add" AutomationProperties.Name="Ajouter à un groupe…" Margin="8,0,0,0"><StackPanel Orientation="Horizontal">{{icon:plus:14}}<TextBlock Text="Ajouter à un groupe…" Margin="8,0,0,0"/></StackPanel></Button>
</StackPanel>
'@
    Get-DetailCardXaml 'Groupes' $body $action -Count $Detail.Groups.Count -Footer (Tr "Prend effet au prochain redémarrage de l'ordinateur.")
}

function Get-ComputerDetailShown($Detail, $Sections, [string]$Chips) {
    # Everything the chips and the cards are made of but Réseau (DHCP), as a list of texts: the same list, the same
    # cards. A list, not one text: any separator can be in AD's text. Each row and each group gives as many texts, so
    # one can't pass for another. The day: « il y a 3 jours » is another text tomorrow.
    # Written out rather than added to a list: a method call for each would take longer than all the rest.
    [string[]]$shown = @(
        [string](Get-Date).ToString('yyyyMMdd')
        $Chips
        [string]$Detail.Row.Domain
        [string][bool]$Detail.Computer.Enabled
        [string][bool]$Detail.Computer.ProtectedFromAccidentalDeletion
        [string]$Detail.Laps.Kind
        [string]$Detail.BitLocker.Count
        [string]$Detail.BitLocker.Problem
        foreach ($title in $Sections.Keys) {
            [string]$title
            [string]@($Sections[$title]).Count
            foreach ($entry in $Sections[$title]) { for ($i = 0; $i -lt 5; $i++) { if ($i -lt $entry.Count) { [string]$entry[$i] } else { '' } } }
        }
        foreach ($group in $Detail.Groups) {
            [string]$group.Name
            [string]$group.Type
            [string]$group.Scope
            [string]$group.Membership
            [string]$group.Domain
            [string]$group.Description
            [string]$group.DistinguishedName
        }
    )
    , $shown
}

function Test-ComputerDetailShown($State, $Shown, [bool]$HasDhcp) {
    # $true when the window's cards already show $Shown (Get-ComputerDetailShown), and have the Réseau (DHCP) card or
    # not, as they should. Not when they were replaced by a message (Start-DetailRead).
    $before = $State['Shown']
    if (-not $before -or -not [object]::ReferenceEquals($before.Body, $State.Body.Content)) { return $false }
    if ($HasDhcp -ne ($null -ne $before.Body.FindName('computer_detail_dhcp_card'))) { return $false }
    [System.Linq.Enumerable]::SequenceEqual([string[]]$before.Values, [string[]]$Shown)
}

# One for every box (UserDetails.ps1, $DetailOpenHandler).
$script:ComputerGroupPickHandler = [System.Windows.RoutedEventHandler]{ param($box) Update-ComputerGroupPick ([System.Windows.Window]::GetWindow($box).Tag) }

function Update-ComputerDetail($State, $Detail, [switch]$Short) {
    # Reads the computer again unless $Detail was just read, then rebuilds the cards, unless what they show is the same:
    # what's ticked, the focus and the scroll then stay. The DHCP card has its own read, which only its button starts
    # (Lire le bail). Once it was read, Actualiser and F5 (they set Refresh) read it again; a change made from the window
    # doesn't, as it says nothing new of the lease. -Short: after a change of one field (Get-ComputerDetailRead).
    if (-not $Detail) {
        if (-not $Short) { $State.FullRead = $true }
        Start-DetailRead $State
        if (-not $State['DhcpStarted']) { Set-ComputerDhcpIdle $State }
        elseif ($State['Refresh']) { Start-ComputerDhcpRead $State }
        $State.Refresh = $false
        return
    }
    $State.Detail = $Detail
    # The PDC didn't answer: kept as down, and the changes go where it read instead.
    Register-ServerDown $State.Row.Domain $Detail.Down
    Sync-ComputerDetailRow $State
    $computer = $Detail.Computer
    $row = $State.Row
    $State.Title.Text = $row.Name
    $State.Subtitle.Text = (@([string]$computer.Description, $row.Domain, (Get-OUPath $row.DistinguishedName)) | Where-Object { $_ }) -join ' · '
    $State.Initials.Visibility = 'Collapsed'
    $State.Glyph.Visibility = 'Visible'
    $sections = Get-ComputerDetailSection $Detail
    $chips = Get-ComputerDetailChipXaml $Detail
    $dhcpCard = Get-ComputerDhcpCardOf $State
    $shown = Get-ComputerDetailShown $Detail $sections $chips
    # The boxes and the buttons keep the groups read before, which have the same values.
    if (Test-ComputerDetailShown $State $shown ([bool]$dhcpCard)) { return }
    $State.Chips.Content = [System.Windows.Markup.XamlReader]::Parse($chips)
    # The DHCP card as its read stands: the card's own read only fills it in place.
    $body = [System.Windows.Markup.XamlReader]::Parse((Get-ComputerDetailXaml $Detail $dhcpCard $sections))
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
        $pick.Add_Checked($script:ComputerGroupPickHandler)
        $pick.Add_Unchecked($script:ComputerGroupPickHandler)
    }
    Register-DetailOpen $body 'computer_group' $Detail.Groups
    Register-DetailFilter $body 'computer_group' $State
    Register-DetailSection $body
    Register-DetailCopy $body $sections @('dns') 'computer_detail'
    foreach ($entry in @($sections.Values | ForEach-Object { $_ })) {
        if ($entry.Count -gt 4 -and $entry[4]) { $body.FindName("computer_detail_$($entry[2])").ToolTip = [string]$entry[4] }
    }
    # Last: cards whose making failed halfway are made again by the next read.
    $State.Shown = @{ Body = $body; Values = $shown }
}

function Update-OpenComputerDetail([string]$Domain, [string[]]$DistinguishedNames) {
    # Their Propriétés, when open: BitLocker keys were deleted from a window of their own.
    foreach ($dn in $DistinguishedNames | Select-Object -Unique) {
        $open = $script:DetailWindows[(Get-DetailWindowKey 'computer_detail' @{ Domain = $Domain; DistinguishedName = $dn })]
        if ($open) { Update-ComputerDetail $open.Tag -Short }
    }
}

function Get-ComputerDetailTarget($State) {
    # The page's own row while its grid lists that computer (so it changes too), else the window's copy.
    $dn = [string]$State.Row.DistinguishedName
    # The grid can have thousands of rows: no pipeline, and -eq first, as a method call for each row takes ten times as
    # long.
    if (Test-Path variable:script:results) {
        foreach ($shown in $script:results.Rows) {
            if ($shown.DistinguishedName -eq $dn -and [string]::Equals([string]$shown.DistinguishedName, $dn, [System.StringComparison]::OrdinalIgnoreCase)) { $State.Row.Computer = $shown; break }
        }
    }
    $State.Row.Computer
}

function Sync-ComputerDetailRow($State) {
    # The page's row follows what was just read. The grid is redrawn only when something differs.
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
    # The check's toast and pointer are the main window's, which this window may cover: its own toast says where to
    # look.
    $checking = $script:SpecsChecks.Contains([string]$Computer.HostName)
    Start-SpecsCheck $Computer
    if (-not $checking -and $script:SpecsChecks.Contains([string]$Computer.HostName)) {
        Show-DetailNotice $State ((Tr 'Connexion à {0}… : son état s''affiche en bas de la fenêtre principale.') -f $Computer.ComputerName)
    }
}

function Complete-ComputerDetailChange($State, [string[]]$Lines, [string]$Title, [string[]]$Outcome) {
    # Moved, the computer is known by its new DN. The window closed meanwhile: reported as the page's.
    if ($State['Closed']) { Show-ActionReport $Lines $Title -Outcome $Outcome; return }
    $row = $State.Row
    $row.DistinguishedName = [string]$row.Computer.DistinguishedName
    $key = Get-DetailWindowKey 'computer_detail' $row
    $moved = $key -ne $State.Key
    if ($moved) {
        $script:DetailWindows.Remove($State.Key)
        $State.Key = $key
        $script:DetailWindows[$key] = $State.Window
    }
    # ⚠: perhaps done, its DC didn't answer in time.
    if (@($Lines | Where-Object { $_ -match '^[✖⚠]' }).Count) { Show-ActionReport $Lines $Title -Owner $State.Window -Outcome $Outcome }
    elseif ($Outcome) { $State.NoticeAfterRead = "$($Outcome[0])." }
    Update-ComputerDetail $State -Short:(-not $moved)
}

function Invoke-ComputerDetailChange($State, [string]$Title, [string]$Command, [hashtable]$Parameters, [string]$Done) {
    # & $Command -Server <DC> @Parameters, in the background, on the DC the window reads from. The same change asked
    # again meanwhile is ignored.
    $row = $State.Row
    $null = Start-ADWrite -Keys @("$Title|$($row.Domain)|$($row.DistinguishedName)") -Command 'Invoke-DetailChange' -Arguments @([string]$row.Domain, $Command, $Parameters) `
        -Window $State.Window -Context @{ State = $State; Title = $Title; Done = $Done } -OnDone {
        param($write, $outcome)
        Complete-ComputerDetailWrite $write.State $write.Title $write.Done (Get-WriteAnswer $outcome 0) $outcome.Timeout
    }
}

function Invoke-DetailChange([string]$Domain, [string]$Command, [hashtable]$Parameters) {
    # On a search runspace.
    $problem = try {
        $null = Invoke-UserChange $Domain { param($server) & $Command -Server $server @Parameters -ErrorAction Stop }
        $null
    }
    catch { $_.Exception.Message }
    Add-WriteProgress 0 @{ Problem = $problem }
}

function Complete-ComputerDetailWrite($State, [string]$Title, [string]$Done, $Answer, [int]$Timeout) {
    # A failure, or a change perhaps done (its DC didn't answer in time), is said in a dialog, over the main window when
    # this one has closed.
    $name = $State.Row.Name
    $owner = Get-DetailOwner $State
    if ($Answer.Unsure) { Show-Dialog -Title $Title -Icon 'warning' -Tone 'warn' -Message ((Tr '⚠ {0} : {1}') -f $name, (Get-WriteUnsureText $Timeout)) -Owner $owner }
    elseif ($Answer.Problem) { Show-Dialog -Title $Title -Message ((Tr '✖ {0} : {1}') -f $name, $Answer.Problem) -Owner $owner }
    elseif (-not $State['Closed']) { $State.NoticeAfterRead = $Done }
    if (-not $State['Closed']) { Update-ComputerDetail $State -Short }
}

function Show-ComputerLocationDialog($State) {
    # AD's location attribute.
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
    # Protéger at once; Ne plus protéger… after a confirmation: the protection is what stops a deletion or a move by
    # mistake.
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
    $count = @($State.Picks | Where-Object IsChecked).Count
    $State.Body.Content.FindName('computer_group_remove').IsEnabled = $count -gt 0
    $State.Body.Content.FindName('computer_group_remove_label').Text = if ($count) { (Tr 'Retirer ({0})…') -f $count } else { Tr 'Retirer…' }
}

function Show-ComputerGroupAddDialog($State) {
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
    # One group at a time, so one refused doesn't stop the others. A group of another domain gets the computer as read
    # in its own domain, which that domain's DC can't find by DN.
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
    # A dialog for the groups refused or perhaps done, over the main window when this one has closed.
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
    if ($lines) {
        Show-ActionReport (@($lines) + @($done | ForEach-Object { "✔ $_" })) $(if ($Add) { Tr 'Ajouter à un groupe' } else { Tr 'Retirer du groupe' }) -Owner (Get-DetailOwner $State)
    }
}

function Get-ComputerAsMember($Row, [string]$Group, [hashtable]$Account) {
    # As Get-UserAsMember, for a computer.
    $server = Get-DomainOfDN $Group
    if (-not $server -or $server -eq $Row.Domain) { return $Row.Domain, [string]$Row.DistinguishedName }
    if (-not $Account['Computer']) { $Account.Computer = Get-ADComputer -Server $Row.Domain -Identity $Row.DistinguishedName -ErrorAction Stop }
    $server, $Account.Computer
}

function Get-ComputerDhcpReadPool {
    # Not the DHCP tab's pool: slow cards would hold its runspaces, and the reverse. The tab's rule of one read at a
    # time per server isn't the card's, whose reads are single light calls. No AD module: no DHCP read uses it. A pool
    # that broke is replaced.
    $pool = $script:ComputerDhcpReadPool
    if ($pool -and "$($pool.RunspacePoolStateInfo.State)" -notin 'Closing', 'Closed', 'Broken') { return $pool }
    if ($pool) { try { $pool.Dispose() } catch { Write-Verbose "DHCP card runspaces: $_" } }
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $script:ComputerDhcpReadPool = [runspacefactory]::CreateRunspacePool(1, $script:ComputerDhcpReadRunspaces, $state, $Host)
    $null = $script:ComputerDhcpReadPool.BeginOpen($null, $null)
    $script:ComputerDhcpReadPool
}

function Get-ComputerDhcpAdded {
    # In lower case: what the DHCP tab holds in memory once it has read them, which it shows even when saving them
    # failed; else what parametres.json keeps.
    $page = Get-Variable -Name DhcpPage -Scope Script -ValueOnly -ErrorAction Ignore
    if ($page -and $page['ChoiceRead']) { return @($page['Saved']) }
    @(Get-DhcpServerChoice)
}

function Get-ComputerDhcpCacheMark {
    # How many times the DHCP tab's Tout actualiser cleared the caches, to tell whether it did since.
    Get-Variable -Name DhcpCacheGeneration -Scope Script -ValueOnly -ErrorAction Ignore
}

function Test-ComputerDhcpCacheMark($Mark) {
    if ($null -eq $Mark) { return $true }
    $Mark -eq (Get-ComputerDhcpCacheMark)
}

function Get-ComputerDhcpName($Row) {
    # The name the card asks the DNS for. '' for a computer with no name at all.
    $computer = $Row.Computer
    $hostName = if ($computer -and $computer.PSObject.Properties['HostName']) { "$($computer.HostName)".Trim().TrimEnd('.') } else { '' }
    if ($hostName.Contains('.')) { return $hostName }
    $name = if ($hostName) { $hostName } else { "$($Row.Name)".Trim() }
    if ($name -and "$($Row.Domain)") { "$name.$($Row.Domain)" } else { $name }
}

function Resolve-ComputerDhcpAddress([string]$Name) {
    # On a DHCP runspace: Resolve-DnsName can take seconds. Problem is in Windows' language. A computer with several
    # addresses has the first the DNS gives, the one a client that connects to the name gets. With the fake AD, its
    # module lends the runspace Resolve-DnsName.
    $answer = [pscustomobject]@{ Address = ''; Problem = '' }
    try {
        $module = Get-Variable -Name ComputerDhcpDnsModule -Scope Script -ValueOnly -ErrorAction Ignore
        if ($module -and -not (Get-Module -Name ([System.IO.Path]::GetFileNameWithoutExtension($module)))) {
            Import-Module -Name $module -Function Resolve-DnsName -Global -ErrorAction Stop
        }
        # -DnsOnly: a name the DNS doesn't know would be asked of the local network (LLMNR, NetBIOS), where any machine
        # can answer, and the card would give that machine's lease.
        $found = @(Resolve-DnsName -Name $Name -Type A -DnsOnly -ErrorAction Stop)
    }
    catch {
        if ($_.Exception -is [System.Management.Automation.PipelineStoppedException]) { throw }
        # The name is in the line that says it, once.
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
    # In the order to ask them: first the servers known to have a scope holding the address ($Read: the server reads
    # kept), then those not read yet or whose read failed. A server whose scopes are known and don't hold it is left
    # out.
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
    # One server after the other, up to the first lease found: only its failover partner could have it too. $Failed: the
    # servers that failed a moment ago aren't asked again, as each would hold the read up as long; their answer is that
    # failure, marked Kept.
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
    # One job on a DHCP runspace. The server list first, as it decides whether the card is there at all. ServerList in
    # the result is the list read here, for the window's thread to keep. $Added: the servers added to the DHCP tab.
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
    # The card says so then: the DNS isn't asked either.
    if (-not $checked.Count) { return $result }
    $dns = Resolve-ComputerDhcpAddress $DnsName
    $result.Address = $dns.Address
    $result.DnsProblem = $dns.Problem
    if ($dns.Address -and $checked.Count) { $result.Answers = @(Get-ComputerDhcpAnswer $checked $dns.Address $Read $Failed) }
    $result.ReadAt = [datetime]::Now
    $result
}

function Get-ComputerDhcpReadFunction {
    @(Get-DhcpReadFunction) + 'Resolve-ComputerDhcpAddress', 'Get-ComputerDhcpAnswer', 'Select-ComputerDhcpServer', 'Test-DhcpInScope', 'Get-DhcpAddedServer', 'Resolve-DhcpAdded', 'Test-DhcpSmallSite', 'Test-DhcpAdded'
}

function Get-ComputerDhcpReadVariable {
    # The fake AD's module, when there is one, for its DNS.
    $fake = Get-Variable -Name fakeADModule -Scope Script -ValueOnly -ErrorAction Ignore
    (Get-DhcpReadVariable) + @{ ComputerDhcpDnsModule = $(if ($fake) { [string]$fake } else { '' }) }
}

function Get-ComputerDhcpTimeout($List, [string[]]$Added = @()) {
    # In seconds, from when the read starts on its runspace. Room for a call to each server, one after the other: the
    # card then says what it found, not a time out. Without the list ($null), the servers a site usually has.
    $seconds = $script:ComputerDhcpDnsSeconds
    $count = $script:ComputerDhcpUsualServers
    if ($List) { $count = @(Get-DhcpAddedServer @($List.Servers) $Added).Count } else { $seconds += Get-DhcpTimeout 'List' }
    $seconds + (Get-DhcpTimeout 'Find') * [Math]::Max(1, $count)
}

function Get-ComputerDhcpFailureText($Answer, [object[]]$Server = @()) {
    # Once for each reason: « DHCP-01, DHCP-02 : le serveur ne répond pas ; DHCP-03 : accès refusé ». $Server: AD's
    # list, for a name two servers share.
    $failed = @($Answer)
    if (-not $failed.Count) { return '' }
    $parts = foreach ($reason in @($failed | ForEach-Object { $_.Problem } | Select-Object -Unique)) {
        $names = @($failed | Where-Object { $_.Problem -eq $reason } | ForEach-Object { Get-DhcpDistinctName $_.Server $Server })
        (Tr '{0} : {1}') -f ($names -join ', '), $reason
    }
    $parts -join (Tr ' ; ')
}

function Get-ComputerDhcpCard {
    # $null when the card is left out (Test-ComputerDhcpHidden). Idle: only its button, before the read is asked for. Else
    # Rows, or Line when there's no lease to show, or no server to ask; Warn and Note, more lines; Address, what Voir dans
    # DHCP searches; and Reading.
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
        # No server was asked: no known scope holds the address, which isn't the same as servers that had no lease for
        # it.
        if (-not $answers.Count) { $card.Line = (Tr 'Aucune étendue des serveurs ajoutés ne contient {0}') -f $result.Address; return $card }
        # Every server failed: their reasons are the line. Only some did: their reasons go under it, as the others had
        # no lease.
        if ($answers.Count -and @($answers | Where-Object { $_.Problem }).Count -eq $answers.Count) { $card.Line = $failures; $card.Tone = 'warn' }
        else { $card.Line = (Tr 'Aucun bail pour {0} sur les serveurs DHCP ajoutés') -f $result.Address; $card.Note = $failures }
        return $card
    }
    $lease = $found.Lease
    $key = "$($found.Server)".ToLowerInvariant()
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
    # DHCP's name for the address isn't the computer's: its DNS record is probably an old one. The computer's name is
    # its AD name or the one the DNS was asked, as a PC renamed in AD may still have its old name.
    $dhcpName = "$($lease.HostName)"
    $dhcpLabel = ($dhcpName -split '\.')[0]
    # Declined, BAD_ADDRESS: an address conflict, not a stale DNS record.
    if ($lease.State -eq 'Declined' -or $dhcpName -eq 'BAD_ADDRESS') {
        $card.Warn = Tr 'Adresse refusée par un client : conflit d''adresse ?'
    }
    elseif ($dhcpName -and $dhcpLabel -ne ($ComputerName -split '\.')[0]) {
        if ($dhcpLabel -ne (("$($result.Name)") -split '\.')[0]) {
            $rows.Add(@((Tr 'Nom dans DHCP'), $dhcpName, 'name', 'warn'))
            $card.Warn = (Tr 'Le DNS donne {0} pour {1} : un ancien enregistrement ?') -f $lease.IPAddress, $ComputerName
        }
        # The lease has the computer's dNSHostName, not its own name: a computer renamed in AD whose PC still has its
        # old name, or a dNSHostName set by someone who may write it. No warning, but the name is shown, so the second
        # case is seen.
        else { $rows.Add(@((Tr 'Nom dans DHCP'), $dhcpName, 'name')) }
    }
    $card.Rows = $rows.ToArray()
    # No note about the servers that failed: a failure matters only when it may hide a lease.
    $card
}

function Get-ComputerDhcpContext {
    $list = Get-DhcpServerListCache
    $servers = if ($list) { @($list.Servers) } else { @() }
    @{ Server = $servers; Read = @($servers | ForEach-Object { Get-DhcpServerCache $_.Name } | Where-Object { $_ }) }
}

function Get-ComputerDhcpCardOf($State) {
    # $null while it's left out.
    $context = Get-ComputerDhcpContext
    Get-ComputerDhcpCard $State['Dhcp'] ([string]$State.Row.Name) $context.Server $context.Read
}

function Get-ComputerDhcpBodyXaml($Card, [switch]$Standalone) {
    # -Standalone: with the XAML namespaces, to parse on its own.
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
    # Its content is in a ContentControl that Update-ComputerDhcpCard fills when the read ends.
    $title = Tr 'Réseau (DHCP)'
    $action = '<Button x:Name="computer_detail_dhcp_open" AutomationProperties.Name="Voir dans DHCP" Grid.Column="2" IsEnabled="False" ToolTip="Chercher cette adresse dans DHCP" ToolTipService.ShowOnDisabled="True"><StackPanel Orientation="Horizontal">{{icon:search:14}}<TextBlock Text="Voir dans DHCP" Margin="8,0,0,0"/></StackPanel></Button>'
    $body = "<ContentControl x:Name=`"computer_detail_dhcp_content`" IsTabStop=`"False`">$(Get-ComputerDhcpBodyXaml $Card)</ContentControl>"
    "<StackPanel x:Name=`"computer_detail_dhcp_card`">$(Get-DetailCardXaml $title $body $action -Tone 'readonly')</StackPanel>"
}

function Set-ComputerDhcpLink($Body, $Card) {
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
    # In the cards already shown, not the whole body, which AD's read rebuilds.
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
    # Its own job, when Lire le bail is clicked, and on Actualiser from then on. One at a time: another asked meanwhile
    # follows it. The card stays, as it was asked for: with nothing to ask, it says why. The list of servers is read only
    # when none is kept, or when the kept one failed a while ago; the window's thread keeps it, as the cache is its
    # script's. The servers that failed a moment ago aren't asked again, except on Actualiser.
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
            # On Actualiser every server is asked: its scopes may have changed since the DHCP tab read them.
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
    # The server list it had to read is kept for the DHCP tab and the next windows.
    param($context, $result, $problem, $timedOut)
    $state = $context.State
    if ($state['Closed']) { return }
    $state.DhcpReading = $false
    if ($result -and -not $problem -and -not $timedOut) {
        # A read that began before the DHCP tab's Tout actualiser cleared the caches doesn't write back what it knew.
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
    # On the server whose lease the card shows. This window stays over the DHCP tab.
    $dhcp = $State['Dhcp']
    $address = if ($dhcp -and $dhcp.Result) { [string]$dhcp.Result.Address }
    if (-not $address -or -not (Get-Command Show-DhcpSearch -ErrorAction SilentlyContinue)) { return }
    $found = @($dhcp.Result.Answers | Where-Object { $_.Lease })
    Show-DhcpSearch $address $(if ($found.Count) { [string]$found[0].Server })
    Show-DetailNotice $State (Tr 'Recherche lancée dans DHCP.')
}

function Get-ComputerDhcpText($State) {
    # None before its read was asked for, while it reads or when it's left out.
    $context = Get-ComputerDhcpContext
    $card = Get-ComputerDhcpCard $State['Dhcp'] ([string]$State.Row.Name) $context.Server $context.Read
    if (-not $card -or $card.Idle -or $card.Reading) { return @() }
    $lines = @(Tr 'Réseau (DHCP)')
    foreach ($entry in $card.Rows) { $lines += '  ' + ((Tr '{0} : {1}') -f $entry[0], $(if ("$($entry[1])") { $entry[1] } else { '—' })) }
    foreach ($text in $card.Line, $card.Warn, $card.Note) { if ($text) { $lines += "  $text" } }
    $lines + ''
}

function Get-ComputerDetailText($State) {
    $sections = Get-ComputerDetailSection $State.Detail
    $lines = @("$($State.Row.Name) ($($State.Row.Domain))", '')
    foreach ($title in $sections.Keys) {
        $lines += Tr $title
        foreach ($entry in $sections[$title]) { $lines += '  ' + ((Tr '{0} : {1}') -f $entry[0], $(if ("$($entry[1])") { $entry[1] } else { '—' })) }
        $lines += ''
        if ($title -eq 'Connexion') { $lines += Get-ComputerDhcpText $State }
    }
    $lines += Tr 'Groupes'
    foreach ($group in $State.Detail.Groups) { $lines += "  $($group.Name) ($(Tr $group.Membership))" }
    $lines -join [Environment]::NewLine
}

function Get-ComputerDetailRead($State) {
    # Argument 1 is the server, looked up on the read's runspace when it isn't known yet. A full reading asked for
    # (FullRead), even while another one ran, is never replaced by a short one: what's shown is marked as old, so it isn't
    # kept until a full reading has replaced it, should this one fail.
    $shown = $State.Detail
    if ($shown -and $State['FullRead']) { $shown.Old = $true }
    $State.FullRead = $false
    $keep = if ($shown -and -not $shown['Old']) { $shown }
    @{ Command = 'Read-ComputerDetail'; Arguments = @($State.Row, $null, $keep); Domain = $State.Row.Domain; At = 1
       Functions = 'Read-LapsComputer', 'Test-UserNotFound', 'Get-ObjectGroup', 'Get-DomainOfSid', 'Get-DomainOfDN', 'Get-LdapText', 'Test-ServerDown', 'Get-DomainFallback', 'Get-DomainDown', 'Set-DomainDown' }
}

function Show-ComputerDetail($Computer, $Owner, $Icon) {
    # The window keeps a copy of the page's row.
    $row = [pscustomobject]@{
        Name = [string]$Computer.ComputerName; Domain = [string]$Computer.Domain; DistinguishedName = [string]$Computer.DistinguishedName; Computer = $Computer.PSObject.Copy()
    }
    Show-DetailWindow @{ Row = $row; Detail = $null; Update = 'Update-ComputerDetail'; Read = 'Get-ComputerDetailRead'; CopyText = 'Get-ComputerDetailText'
                         Dhcp = $null; DhcpStarted = $false; DhcpReading = $false; DhcpAgain = $false; DhcpMark = $null; Refresh = $false } `
        'computer_detail' ((Tr 'Propriétés de {0}') -f $row.Name) $Owner $Icon -Glyph 'monitor'
}

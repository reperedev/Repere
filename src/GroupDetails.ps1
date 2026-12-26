# Propriétés… of a group: its members, the groups it belongs to and the group itself, in the window a user's Propriétés
# uses (Show-DetailWindow). A group can hold thousands of members: they're never read whole, but $MemberListMax at a
# time, and found by a search that AD runs. A group or a user listed opens in its own Propriétés: that's how nesting is
# followed, one level at a time.

# The kind is a key, in French in every language: Tr says it.
$script:MemberKinds = @{ user = 'Utilisateur'; inetOrgPerson = 'Utilisateur'; computer = 'Ordinateur'; group = 'Groupe'; contact = 'Contact'; foreignSecurityPrincipal = 'Externe' }
$script:MemberListMax = 200
# Any other kind: its class is read in its domain first (Get-GroupMemberObject).
$script:MemberReadKinds = @{ Utilisateur = 'User'; Ordinateur = 'Computer'; Groupe = 'Group' }
# A domain local group's members of other domains, read one by one: this many at most per list.
$script:MemberForeignMax = 50
$script:GlobalCatalog = $null

function Read-GroupDetail($Row, [string]$Filter, [string]$Server) {
    # On a search runspace. The groups it belongs to directly (MemberOf), not tokenGroups, which a hardened domain can
    # refuse and which leaves out distribution groups. $Server: the DC its changes go to, so the window read again shows
    # them (#256). When it doesn't answer, another DC does, and Down says which, for the next changes to go there
    # (Register-ServerDown).
    $domain = $Row.Domain
    if (-not $Server) { $Server = $domain }
    $down = $null
    $properties = 'Description', 'mail', 'ManagedBy', 'whenCreated', 'whenChanged', 'MemberOf', 'adminCount'
    $group = try { Get-ADGroup -Server $Server -Identity $Row.DistinguishedName -Properties $properties -ErrorAction Stop }
             catch {
                 if ($Server -eq $domain -or -not (Test-ServerDown $_)) { throw }
                 $problem = $_.Exception.Message
                 $other = Get-DomainFallback $domain $Server
                 $down = @{ Server = $Server; Problem = $problem; Fallback = $other }
                 $Server = $other
                 Get-ADGroup -Server $Server -Identity $Row.DistinguishedName -Properties $properties -ErrorAction Stop
             }
    @{
        Row = $Row; Group = $group; Members = Read-GroupMember $Row $group $Filter $Server
        Parents = @(Get-ObjectGroup $group $domain | Where-Object DistinguishedName -ne $group.DistinguishedName); Server = $Server; Down = $down
    }
}

function Get-GlobalCatalog([switch]$Again) {
    # Its host and port 3268, '' when none is found. The one found is kept until a search on it fails; a lookup that
    # failed isn't, so the next read looks again rather than going domain by domain for the rest of the session (#250).
    # -Again: looks past the DC locator's own cache too, which would give the same one back.
    if ($Again -or -not $script:GlobalCatalog) {
        $script:GlobalCatalog = try { "$(@((Get-ADDomainController -Discover -Service GlobalCatalog -ForceDiscover:$Again -ErrorAction Stop).HostName)[0]):3268" } catch { $null }
    }
    [string]$script:GlobalCatalog
}

function Save-GlobalCatalog($Members) {
    # What a read on a search runspace found or forgot, kept on this thread for the next reads.
    if ($Members -is [hashtable] -and $Members.ContainsKey('Catalog')) { $script:GlobalCatalog = $Members.Catalog }
}

function Read-GroupMember($Row, $Group, [string]$Filter, [string]$Server) {
    # $MemberListMax at most, each search asking AD for one more to tell whether there are others (Truncated). $Filter,
    # the start of a name or login, goes to AD with them. Not ANR, which also matches the office, the email addresses
    # and phonetic forms: « mont » would find everyone in Montréal (#250). A DC knows only its own domain's member
    # lists, so where the direct members are found depends on the group's scope. Global: its domain, where all of them
    # are. Universal, in a forest of several domains: a global catalog; when none answers, each domain, and Problem says
    # members of other domains may be missing. Domain local: its domain, then its members of other domains from its own
    # member list, each read in its domain, $MemberForeignMax at most. Then the accounts whose primary group it is
    # (primaryGroupID). A foreign security principal is named by its account when Windows can translate its SID.
    # Catalog: for Save-GlobalCatalog, only when one was used.
    $at = if ($Server) { $Server } else { $Row.Domain }
    $text = if ($Filter) {
        $value = Get-LdapText $Filter
        "(|$(@('name', 'sAMAccountName', 'displayName', 'givenName', 'sn' | ForEach-Object { "($_=$value*)" }) -join ''))"
    } else { '' }
    $max = $script:MemberListMax
    $memberOf = "(&(memberOf=$(Get-LdapText $Group.DistinguishedName))$text)"
    $scope = [string]$Group.GroupScope
    $others = @($script:domainList | Where-Object { $_ -and $_ -ne $Row.Domain })
    $found = [System.Collections.Generic.List[object]]::new()
    $problems = [System.Collections.Generic.List[string]]::new()
    $state = @{ Truncated = $false }
    $add = {
        param($Object, [string]$Membership)
        $dn = [string]$Object.DistinguishedName
        $class = [string]$Object.ObjectClass
        $name = [string]$Object.Name
        if ($class -eq 'foreignSecurityPrincipal') {
            $name = try { ([System.Security.Principal.SecurityIdentifier]$name).Translate([System.Security.Principal.NTAccount]).Value } catch { $name }
        }
        $kind = $script:MemberKinds[$class]
        $found.Add([pscustomobject]@{
            Name = $name; Login = [string]$Object.sAMAccountName; Kind = if ($kind) { $kind } else { 'Autre' }
            Membership = $Membership; Domain = Get-DomainOfDN $dn; OUPath = Get-OUPath $dn; DistinguishedName = $dn
        })
    }
    $search = {
        param([string]$Server, [string]$LdapFilter, [string]$Membership, [bool]$Forest)
        $left = $max - $found.Count
        # The list full: one more asked for, only to tell whether there are others.
        if ($left -le 0 -and $state.Truncated) { return }
        $where = if ($Forest) { @{ SearchBase = '' } } else { @{} }
        try {
            $objects = @(Get-ADObject -Server $Server -LDAPFilter $LdapFilter -Properties sAMAccountName -ResultSetSize ($left + 1) @where -ErrorAction Stop)
            if ($objects.Count -gt $left) { $state.Truncated = $true; $objects = @($objects | Select-Object -First $left) }
            foreach ($object in $objects) { & $add $object $Membership }
        }
        catch {
            if ($others -contains $Server) { Set-DomainDown $Server $_ }
            $problems.Add(((Tr '{0} : {1}') -f $Server, $_.Exception.Message))
        }
    }

    $result = @{}
    if ($scope -eq 'Universal' -and $others.Count) {
        $kept = [bool]$script:GlobalCatalog
        $catalog = Get-GlobalCatalog
        if ($catalog) {
            $before = $problems.Count
            & $search $catalog $memberOf 'Directe' $true
            if ($problems.Count -gt $before -and $kept) {
                $problems.RemoveAt($before)
                $catalog = Get-GlobalCatalog -Again
                if ($catalog) { & $search $catalog $memberOf 'Directe' $true }
            }
            if ($problems.Count -gt $before) { $script:GlobalCatalog = $null }
        }
        $result.Catalog = $script:GlobalCatalog
        if (-not $catalog) {
            $problems.Add((Tr "aucun catalogue global ne répond : des membres d'autres domaines peuvent manquer"))
            # A domain kept as down isn't asked: said instead.
            foreach ($domain in @($at) + $others) {
                $why = if ($domain -ne $at) { Get-DomainDown $domain }
                if ($why) { $problems.Add(((Tr '{0} : {1}') -f $domain, $why)) } else { & $search $domain $memberOf 'Directe' $false }
            }
        }
    }
    else { & $search $at $memberOf 'Directe' $false }

    if ($scope -eq 'DomainLocal' -and $others.Count -and -not $state.Truncated) {
        try {
            $foreign = @((Get-ADGroup -Server $at -Identity $Group.DistinguishedName -Properties member -ErrorAction Stop).member | Where-Object {
                (Get-DomainOfDN $_) -ne $Row.Domain -and (-not $Filter -or (Get-DnName $_).StartsWith($Filter, [System.StringComparison]::OrdinalIgnoreCase))
            })
            $left = [Math]::Min($max - $found.Count, $script:MemberForeignMax)
            if ($foreign.Count -gt $left) { $state.Truncated = $true; $foreign = @($foreign | Select-Object -First $left) }
            # Those of a domain kept as down, or found down here, by their DN, without asking it.
            foreach ($dn in $foreign) {
                $of = Get-DomainOfDN $dn
                if (-not (Get-DomainDown $of)) {
                    try { & $add (Get-ADObject -Server $of -Identity $dn -Properties sAMAccountName -ErrorAction Stop) 'Directe'; continue }
                    catch { Set-DomainDown $of $_ }
                }
                & $add ([pscustomobject]@{ Name = Get-DnName $dn; DistinguishedName = $dn; ObjectClass = ''; sAMAccountName = '' }) 'Directe'
            }
        }
        catch { $problems.Add(((Tr "membres d'autres domaines : {0}") -f $_.Exception.Message)) }
    }

    $rid = ([string]$Group.SID -split '-')[-1]
    & $search $at "(&(primaryGroupID=$rid)$text)" 'Principale' $false
    $order = @{ Directe = 0; Principale = 1 }
    $result.List = @($found | Sort-Object { $order[$_.Membership] }, Kind, Name)
    $result.Truncated = $state.Truncated
    $result.Filter = $Filter
    $result.Problem = $problems -join (Tr ' ; ')
    $result
}

function Get-GroupDetailSection($Detail) {
    $group = $Detail.Group
    [ordered]@{
        Groupe = @(
            , @((Tr 'Nom'), $group.Name, 'name')
            , @((Tr 'Nom pré-Windows 2000'), $group.SamAccountName, 'sam')
            , @((Tr 'Type'), $script:GroupTypes[[string]$group.GroupCategory], 'type')
            , @((Tr 'Étendue'), $script:GroupScopes[[string]$group.GroupScope], 'scope')
            , @((Tr 'Description'), $group.Description, 'description')
            , @((Tr 'Courriel'), $group.mail, 'mail')
            , @((Tr 'Géré par'), $(Get-DnName $group.ManagedBy), 'managed_by')
            , @((Tr 'Nom distinctif'), $group.DistinguishedName, 'dn')
            , @((Tr 'Créé'), $(Format-TextDate $group.whenCreated), 'created')
            , @((Tr 'Modifié'), $(Format-TextDate $group.whenChanged), 'changed')
        )
    }
}

function Get-GroupDetailChipXaml($Detail) {
    # « Vide »: as far as a search without a name tells.
    $group = $Detail.Group
    $chips = [System.Collections.Generic.List[object]]::new()
    $security = [string]$group.GroupCategory -eq 'Security'
    $chips.Add(@($script:GroupTypes[[string]$group.GroupCategory], 'Neutral', $(if ($security) { 'lock' } else { 'list' })))
    $chips.Add(@($script:GroupScopes[[string]$group.GroupScope], 'Neutral', 'users'))
    $members = $Detail.Members
    if (-not $members.List.Count -and -not $members.Filter -and -not $members.Problem) { $chips.Add(@((Tr 'Vide'), 'Warn', 'info')) }
    ConvertTo-DetailChipXaml $chips
}

function Get-GroupDetailXaml($Detail) {
    $sections = Get-GroupDetailSection $Detail
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add($script:DetailPanelXaml.Replace('user_detail_', 'group_detail_'))
    $parts.Add((Get-GroupMemberXaml $Detail))
    $parts.Add((Get-GroupParentXaml $Detail))
    $parts.Add((Get-DetailCardXaml 'Groupe' (Get-DetailRowsXaml $sections.Groupe 'group_detail') -Tone 'readonly'))
    $parts.Add('</StackPanel>')
    Expand-Icon ($parts -join "`n")
}

function Get-GroupMemberXaml($Detail) {
    # The list is apart (Get-GroupMemberListXaml), replaced as the search changes.
    $x = { param($value) ConvertTo-XamlValue $value }
    $body = @"
      <Border Style="{StaticResource Field}" Height="34" Margin="12,0,12,8">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:search:14}}</Border>
          <TextBox x:Name="group_member_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Text="$(& $x $Detail.Members.Filter)"
                   Tag="Chercher un membre (ex. bert)"/>
        </Grid>
      </Border>
      <ContentControl x:Name="group_member_list" Focusable="False"/>
"@
    $footer = if ([string]$Detail.Group.GroupCategory -eq 'Security') { Tr 'Prend effet à la prochaine ouverture de session (au redémarrage pour un ordinateur).' }
    $action = @'
<StackPanel Grid.Column="2" Orientation="Horizontal">
  <Button x:Name="group_member_remove" AutomationProperties.Name="{Binding Text, ElementName=group_member_remove_label}" IsEnabled="False" ToolTip="Retirer les membres directs cochés">
    <StackPanel Orientation="Horizontal">{{icon:trash:14}}<TextBlock x:Name="group_member_remove_label" Text="Retirer…" Margin="8,0,0,0"/></StackPanel>
  </Button>
  <Button x:Name="group_member_add" AutomationProperties.Name="Ajouter des membres…" Margin="8,0,0,0"><StackPanel Orientation="Horizontal">{{icon:plus:14}}<TextBlock Text="Ajouter des membres…" Margin="8,0,0,0"/></StackPanel></Button>
</StackPanel>
'@
    Get-DetailCardXaml 'Membres' $body $action -Footer $footer
}

function Get-GroupMemberListXaml($Detail) {
    # The members whose primary group it is have no box to tick: AD doesn't take them out of it.
    $members = $Detail.Members
    $items = foreach ($member in $members.List) {
        $where = @($member.Login, $(if ($member.Domain -ne $Detail.Row.Domain) { $member.Domain }), $member.OUPath) | Where-Object { $_ }
        if ($member.Membership -eq 'Principale') { $where += Tr 'groupe principal' }
        $kind = Tr $member.Kind
        @{
            Name = $member.Name; Badge = $kind; Detail = $where -join ' · '; Tone = if ($member.Membership -eq 'Directe') { 'accent' } else { 'outline' }
            CanPick = $member.Membership -eq 'Directe'; Automation = "$($member.Name) | $kind | $(Tr $member.Membership)"
            Target = if ($member.Kind -in 'Groupe', 'Utilisateur') { $member }
        }
    }
    $count = $members.List.Count
    $filter = $members.Filter
    $status = if ($members.Truncated -and $filter) { (Tr 'Les {0} premiers membres dont le nom commence par « {1} » : précisez la recherche.') -f $count, $filter }
              elseif ($members.Truncated) { (Tr 'Les {0} premiers membres : cherchez un nom pour trouver les autres.') -f $count }
              elseif (-not $count -and $filter) { (Tr 'Aucun membre dont le nom commence par « {0} ».') -f $filter }
              elseif (-not $count) { Tr 'Aucun membre.' }
              elseif ($count -eq 1 -and $filter) { (Tr '1 membre dont le nom commence par « {0} ».') -f $filter }
              elseif ($count -eq 1) { Tr '1 membre.' }
              elseif ($filter) { (Tr '{0} membres dont le nom commence par « {1} ».') -f $count, $filter }
              else { (Tr '{0} membres.') -f $count }
    if ($members.Problem) { $status += ' ' + ((Tr 'Non lus : {0}') -f (ConvertTo-FrenchError $members.Problem)) }
    $list = if ($count) { Get-DetailListXaml @($items) 'group_member' (Tr 'À retirer') } else { '' }
    $x = { param($value) ConvertTo-XamlValue $value }
    Expand-Icon @"
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
$list
  <TextBlock x:Name="group_member_status" Style="{StaticResource Txt.Muted}" FontSize="12" Margin="14,$(if ($count) { 8 } else { 0 }),14,0" TextWrapping="Wrap" Text="$(& $x $status)"/>
</StackPanel>
"@
}

function Get-GroupParentXaml($Detail) {
    $items = foreach ($parent in $Detail.Parents) {
        $kind = @($parent.Scope, $(if ($parent.Domain -ne $Detail.Row.Domain) { $parent.Domain })) | Where-Object { $_ }
        @{
            Name = $parent.Name; Badge = $parent.Type; Tone = 'accent'; Target = if ($parent.Type) { $parent }
            Detail = (@($kind -join ', ') + @($parent.Description | Where-Object { $_ })) -join ' · '; Automation = "$($parent.Name) | $($parent.Type)"
        }
    }
    $body = if ($Detail.Parents.Count) { Get-DetailListXaml @($items) 'group_parent' '' -FilterTip (Tr 'Filtrer les groupes') -NoMatch (Tr 'Aucun groupe.') }
            else { '<TextBlock Style="{StaticResource Txt.Muted}" Margin="14,0,14,8" Text="Membre d''aucun groupe."/>' }
    Get-DetailCardXaml 'Membre de' $body -Count $Detail.Parents.Count -Tone 'readonly'
}

function Update-GroupDetail($State, $Detail) {
    # Reads the group again in the background, unless $Detail was just read.
    if (-not $Detail) { Start-DetailRead $State; return }
    # A read started before it was typed would empty the search box.
    $typed = $null
    if ($State.Body.Content -is [System.Windows.FrameworkElement]) {
        $box = $State.Body.Content.FindName('group_member_filter')
        if ($box) { $typed = [string]$box.Text }
    }
    $Detail.Members = Get-GroupDetailMember $State.Detail $Detail $State.MemberFilter
    $State.Detail = $Detail
    Save-GlobalCatalog $Detail.Members
    # The PDC didn't answer the read: the changes go where it read instead.
    Register-ServerDown $State.Row.Domain $Detail.Down
    $group = $State.Detail.Group
    $row = $State.Row
    $State.Title.Text = $row.Name
    $State.Subtitle.Text = (@([string]$group.Description, $row.Domain, $row.OUPath) | Where-Object { $_ }) -join ' · '
    $State.Initials.Visibility = 'Collapsed'
    $State.Glyph.Visibility = 'Visible'
    $State.Chips.Content = [System.Windows.Markup.XamlReader]::Parse((Get-GroupDetailChipXaml $State.Detail))
    $body = [System.Windows.Markup.XamlReader]::Parse((Get-GroupDetailXaml $State.Detail))
    $State.Body.Content = $body
    $body.FindName('group_member_add').Add_Click({ param($button) Show-GroupMemberAddDialog ([System.Windows.Window]::GetWindow($button).Tag) })
    $body.FindName('group_member_remove').Add_Click({ param($button) Remove-GroupMember ([System.Windows.Window]::GetWindow($button).Tag) })
    # Its text put back first, without searching again.
    $filter = $body.FindName('group_member_filter')
    if ($null -ne $typed) { $filter.Text = $typed }
    $filter.Add_TextChanged({ param($box) $state = [System.Windows.Window]::GetWindow($box).Tag; $state.FilterTimer.Stop(); $state.FilterTimer.Start() })
    $filter.Add_KeyDown({
        param($box, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) { $e.Handled = $true; Update-GroupMemberSearch ([System.Windows.Window]::GetWindow($box).Tag) }
    })
    Show-GroupMemberList $State
    Register-DetailOpen $body 'group_parent' $State.Detail.Parents
    Register-DetailFilter $body 'group_parent' $State
    Register-DetailSection $body
}

function Get-GroupDetailMember($Current, $Detail, [string]$Searched) {
    # Its own, unless a search for another text started after the read did and has answered: that one's ($Current), the
    # newer.
    if ($Current -and $Detail.Members.Filter -ne $Searched -and $Current.Members.Filter -eq $Searched) { return $Current.Members }
    $Detail.Members
}

function Update-GroupMemberSearch($State) {
    # An answer for a text since changed is left.
    $State.FilterTimer.Stop()
    $text = "$($State.Body.Content.FindName('group_member_filter').Text)".Trim()
    if ($text -eq $State.MemberFilter -and $State.Detail.Members.Filter -eq $text) { return }
    $State.MemberFilter = $text
    Set-DetailReading $State $true
    Start-UserServerRead -Command 'Read-GroupMember' -Arguments @($State.Row, $State.Detail.Group, $text, $null) -Domain $State.Row.Domain -At 3 -Functions (Get-GroupReadFunction) `
        -Variables (Get-DetailReadVariable) -Context @{ State = $State; Text = $text } -OnDone {
        param($context, $members, $problem)
        $state = $context.State
        if ($state['Closed'] -or $state.MemberFilter -ne $context.Text) { return }
        if (-not $state.Reading) { Set-DetailReading $state $false }
        Save-GlobalCatalog $members
        if ($problem -or -not $members) { Show-DetailNotice $state ((Tr 'Recherche impossible : {0}') -f $(if ($problem) { $problem } else { Tr 'AD n''a rien renvoyé' })); return }
        $state.Detail.Members = $members
        Show-GroupMemberList $state
    }
}

function Get-GroupReadFunction {
    'Read-GroupMember', 'Get-GlobalCatalog', 'Get-ObjectGroup', 'Get-DomainOfSid', 'Get-DomainOfDN', 'Get-LdapText', 'Get-DnName', 'Test-ServerDown', 'Get-DomainFallback',
    'Get-DomainDown', 'Set-DomainDown'
}

function Get-GroupDetailRead($State) {
    # Read where its changes go: argument 2 (Start-UserServerRead).
    @{ Command = 'Read-GroupDetail'; Arguments = @($State.Row, $State.MemberFilter, $null); Domain = $State.Row.Domain; At = 2; Functions = Get-GroupReadFunction }
}

function Show-GroupMemberList($State) {
    $list = [System.Windows.Markup.XamlReader]::Parse((Get-GroupMemberListXaml $State.Detail))
    $State.Body.Content.FindName('group_member_list').Content = $list
    $State.Picks = [System.Collections.Generic.List[object]]::new()
    $members = $State.Detail.Members.List
    for ($i = 0; $i -lt $members.Count; $i++) {
        $pick = $list.FindName("group_member_pick_$i")
        if (-not $pick) { continue }
        $pick.Tag = $members[$i]
        $State.Picks.Add($pick)
        $pick.Add_Checked({ param($box) Update-GroupMemberPick ([System.Windows.Window]::GetWindow($box).Tag) })
        $pick.Add_Unchecked({ param($box) Update-GroupMemberPick ([System.Windows.Window]::GetWindow($box).Tag) })
    }
    Register-DetailOpen $list 'group_member' @($members | ForEach-Object { if ($_.Kind -in 'Groupe', 'Utilisateur') { $_ } else { $null } })
    Update-GroupMemberPick $State
}

function Update-GroupMemberPick($State) {
    $count = @($State.Picks | Where-Object IsChecked).Count
    $State.Body.Content.FindName('group_member_remove').IsEnabled = $count -gt 0
    $State.Body.Content.FindName('group_member_remove_label').Text = if ($count) { (Tr 'Retirer ({0})…') -f $count } else { Tr 'Retirer…' }
}

function Show-GroupMemberAddDialog($State) {
    $row = $State.Row
    Show-GroupMemberPicker $row $State.Window (Get-GroupListedMember $State) $State {
        param($state, $result)
        # Closed meanwhile, what failed is said over the main window.
        $open = -not $state['Closed']
        if ($open) { Update-GroupDetail $state }
        $text = Get-GroupMemberAddText $state.Row $result
        if ($text -and $open) { Show-DetailNotice $state $text }
        if ($result.Failed) { Show-ActionReport (Get-GroupMemberReport $result) (Tr 'Ajouter des membres') -Owner (Get-DetailOwner $state) }
    }
}

function Get-GroupMemberReport($Result) {
    # Those that failed, then those added or removed, for Show-ActionReport to count.
    $done = if ($Result.ContainsKey('Added')) { $Result.Added } else { $Result.Removed }
    @($Result.Failed) + @($done | ForEach-Object { "✔ $_" })
}

function Get-GroupListedMember($State) {
    # The direct ones, which the picker leaves out; none when it isn't open, or not read yet.
    if (-not $State -or -not $State.Detail) { return @() }
    @($State.Detail.Members.List | Where-Object Membership -eq 'Directe' | ForEach-Object DistinguishedName)
}

function Get-GroupMemberAddText($Row, $Result) {
    # « Julie Bertrand ajouté à GG-Accueil. », $null when nothing was added.
    $added = @($Result.Added)
    if (-not $added.Count) { return $null }
    $text = if ($added.Count -eq 1) { Tr '{0} ajouté à {1}.' } else { Tr '{0} ajoutés à {1}.' }
    $text -f (Join-FrenchList $added), $Row.Name
}

function Show-GroupMemberPicker($Row, $Owner, [string[]]$Listed, $Context, [scriptblock]$OnDone) {
    # $Listed: its direct members, left out. A second confirmation when the group is a privileged one (#233). Then &
    # $OnDone $Context $result (Complete-GroupMemberWrite).
    $content = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Border Style="{StaticResource Field}" Height="34">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:search:14}}</Border>
      <TextBox x:Name="member_query" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Début du nom ou de l'identifiant (ex. bert, ORD-1)"/>
    </Grid>
  </Border>
  <Border Style="{StaticResource Card}" Margin="0,10,0,0" Height="240">
    <Grid>
      <ListBox x:Name="member_results" Background="Transparent" BorderThickness="0" SelectionMode="Multiple" AutomationProperties.Name="Comptes trouvés">
        <ListBox.ItemContainerStyle>
          <Style TargetType="ListBoxItem" BasedOn="{StaticResource {x:Type ListBoxItem}}">
            <Setter Property="Foreground" Value="{DynamicResource R.Text}"/><Setter Property="Padding" Value="10,6"/>
            <Setter Property="AutomationProperties.Name" Value="{Binding Name}"/>
          </Style>
        </ListBox.ItemContainerStyle>
        <ListBox.ItemTemplate>
          <DataTemplate>
            <Grid Margin="2,2">
              <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <CheckBox IsHitTestVisible="False" Focusable="False" VerticalAlignment="Center" Margin="0,0,8,0"
                        IsChecked="{Binding IsSelected, RelativeSource={RelativeSource AncestorType=ListBoxItem}}"/>
              <StackPanel Grid.Column="1">
                <TextBlock Text="{Binding Name}" FontWeight="{DynamicResource R.FontWeightStrong}"/>
                <TextBlock Text="{Binding Details}" FontSize="12" Opacity="0.75" TextTrimming="CharacterEllipsis"/>
              </StackPanel>
            </Grid>
          </DataTemplate>
        </ListBox.ItemTemplate>
      </ListBox>
      <TextBlock x:Name="member_hint" Style="{StaticResource Txt.Muted}" HorizontalAlignment="Center" VerticalAlignment="Center" TextWrapping="Wrap" TextAlignment="Center" Margin="16"
                 Text="Tapez le début d'un nom : utilisateurs, ordinateurs ou groupes."/>
    </Grid>
  </Border>
</StackPanel>
'@))
    # Its other members are left out by the search itself (Get-GroupMemberChoice).
    $already = @($Listed) + $Row.DistinguishedName
    $content.Tag = @{ Domain = $Row.Domain; Group = [string]$Row.DistinguishedName; Already = $already; Timer = $null }
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(300)
    $timer.Tag = $content
    $timer.Add_Tick({ param($tick) $tick.Stop(); Find-GroupMemberChoice $tick.Tag })
    $content.Tag.Timer = $timer
    # Once the typing pauses, so each letter doesn't query AD.
    $content.FindName('member_query').Add_TextChanged({ param($box) $timer = $box.Parent.Parent.Parent.Tag.Timer; $timer.Stop(); $timer.Start() })
    $content.FindName('member_query').Add_KeyDown({
        $e = $args[1]
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) { $e.Handled = $true; Find-GroupMemberChoice $args[0].Parent.Parent.Parent }
    })
    $content.Add_Loaded({ param($panel) $null = $panel.FindName('member_query').Focus() })
    Register-PickerClose $content

    Show-Dialog -Title (Tr 'Ajouter des membres') -Heading ((Tr 'Ajouter des membres à {0}') -f $Row.Name) -Icon 'users' -Owner $Owner `
        -Message ((Tr 'Cochez un ou plusieurs comptes de {0}.') -f $Row.Domain) -Content $content -PickFrom $content.FindName('member_results') -OkText (Tr 'Ajouter') `
        -State @{ Row = $Row; Owner = $Owner; Context = $Context; OnDone = $OnDone; Content = $content; Members = @() } -OnOk {
        param($dialog)
        $dialog.Members = @($dialog.Content.FindName('member_results').SelectedItems)
        if (-not $dialog.Members.Count) { return }
        # For its adminCount and SID, which a row doesn't carry.
        $dn = [string]$dialog.Row.DistinguishedName
        Start-PrivilegedGroupRead @($dn) "$dn;$(Get-WindowReadTarget $dialog.Members)" $dialog.Owner $dialog { param($dialog, $read) Confirm-GroupMemberAdd $dialog $read }
    }
}

function Confirm-GroupMemberAdd($Dialog, $Read) {
    # $Read: Get-PrivilegedGroupName's.
    # Closed meanwhile (a Propriétés): over the main window.
    if ($Dialog.Owner -and -not $Dialog.Owner.IsVisible) { $Dialog.Owner = $null }
    $unread = if (@($Read.Unread).Count) { if ($Read.Problem) { [string]$Read.Problem } else { Tr 'AD n''a rien renvoyé' } }
    $target = [pscustomobject]@{ Name = $Dialog.Row.Name; Privileged = [bool](@($Read.Names).Count -or $unread); Unread = $unread }
    $who = if ($Dialog.Members.Count -eq 1) { [string]$Dialog.Members[0].Name } else { (Tr '{0} comptes') -f $Dialog.Members.Count }
    Confirm-PrivilegedGroup @($target) $who $Dialog.Owner $Dialog {
        param($dialog)
        Start-GroupMemberWrite $true $dialog.Row $dialog.Members $dialog.Owner $dialog.Context $dialog.OnDone
    }
}

function Add-GroupMemberList($Row, $Members) {
    # On a search runspace, one by one. One already in it is as wanted: added.
    $added = [System.Collections.Generic.List[string]]::new()
    $Members = @($Members)
    $failed = for ($i = 0; $i -lt $Members.Count; $i++) {
        $member = $Members[$i]
        try {
            # On the DC the window reads again, so the member shows at once (#256).
            try { $null = Invoke-UserChange $Row.Domain { param($server) Add-ADGroupMember -Server $server -Identity $Row.DistinguishedName -Members $member.DistinguishedName -ErrorAction Stop } }
            catch { if (-not (Test-GroupRefusal $_.Exception $script:GroupAlreadyIn)) { throw } }
            $added.Add($member.Name)
            Add-WriteProgress $i @{ Problem = $null }
        }
        catch {
            Add-WriteProgress $i @{ Problem = $_.Exception.Message }
            (Tr '✖ {0} : non ajouté à {1} ({2})') -f $member.Name, $Row.Name, $_.Exception.Message
        }
    }
    @{ Added = @($added); Failed = @($failed) }
}

function Start-GroupMemberWrite([bool]$Add, $Row, $Members, $Window, $Context, [scriptblock]$OnDone) {
    # A member already being added or removed is left out. Then, on the window's thread, & $OnDone $Context $result:
    # Added or Removed, the names done; Failed, a line for each refused, or perhaps done.
    $key = { param($member) "Member|$($Row.Domain)|$($Row.DistinguishedName)|$($member.DistinguishedName)" }
    $pending = @($Members | Where-Object { -not (Test-ADWriteBusy (& $key $_)) })
    if (-not $pending.Count) { return }
    # Copies, as a runspace needs them: a picker's item has neither Domain nor Kind.
    $copies = @(foreach ($member in $pending) {
        $has = $member.PSObject.Properties
        [pscustomobject]@{
            Name = [string]$member.Name; DistinguishedName = [string]$member.DistinguishedName
            Domain = [string]$(if ($has['Domain']) { $member.Domain }); Kind = [string]$(if ($has['Kind']) { $member.Kind })
        }
    })
    $group = [pscustomobject]@{ Name = [string]$Row.Name; Domain = [string]$Row.Domain; DistinguishedName = [string]$Row.DistinguishedName }
    $null = Start-ADWrite -Keys @($pending | ForEach-Object { & $key $_ }) -Command $(if ($Add) { 'Add-GroupMemberList' } else { 'Remove-GroupMemberList' }) `
        -Arguments @($group, $copies) -Functions 'Get-GroupMemberObject', 'Test-GroupRefusal' -Variables @{ MemberReadKinds = $script:MemberReadKinds; GroupAlreadyIn = $script:GroupAlreadyIn } -Count $copies.Count -Window $Window `
        -Context @{ Add = $Add; Group = $group; Members = $copies; Context = $Context; OnDone = $OnDone } -OnDone {
        param($write, $outcome)
        Complete-GroupMemberWrite $write $outcome
    }
}

function Complete-GroupMemberWrite($Write, $Outcome) {
    $done = [System.Collections.Generic.List[string]]::new()
    $failed = @(for ($i = 0; $i -lt $Write.Members.Count; $i++) {
        $member = $Write.Members[$i]
        $answer = Get-WriteAnswer $Outcome $i
        if ($answer.Unsure) { (Tr '⚠ {0} : {1}') -f $member.Name, (Get-WriteUnsureText $Outcome.Timeout) }
        elseif ($answer.Problem) {
            $format = if ($Write.Add) { Tr '✖ {0} : non ajouté à {1} ({2})' } else { Tr '✖ {0} : non retiré de {1} ({2})' }
            $format -f $member.Name, $Write.Group.Name, $answer.Problem
        }
        else { $done.Add($member.Name) }
    })
    $result = if ($Write.Add) { @{ Added = @($done); Failed = $failed } } else { @{ Removed = @($done); Failed = $failed } }
    & $Write.OnDone $Write.Context $result
}

function Find-GroupMemberChoice($Content) {
    # Those ticked stay, at the top, so a user and a computer can be added at once. An answer for a text since changed
    # is left, and its read stopped.
    Stop-BackgroundRead $Content
    $text = "$($Content.FindName('member_query').Text)".Trim()
    $hint = $Content.FindName('member_hint')
    if (-not $text) {
        Show-GroupMemberChoice $Content @()
        $hint.Text = Tr "Tapez le début d'un nom : utilisateurs, ordinateurs ou groupes."
        $hint.Visibility = if ($Content.FindName('member_results').Items.Count) { 'Collapsed' } else { 'Visible' }
        return
    }
    if (-not $Content.FindName('member_results').Items.Count) { $hint.Text = Tr 'Recherche…'; $hint.Visibility = 'Visible' }
    Start-BackgroundRead -Command 'Get-GroupMemberChoice' -Arguments @($Content.Tag.Domain, $text, $Content.Tag.Already, $Content.Tag.Group) -Functions 'Get-LdapText' `
        -Variables (Get-DetailReadVariable) -Context @{ State = $Content; Content = $Content; Text = $text } -OnDone {
        param($context, $found, $problem)
        if ($context['ReadStopped']) { return }
        $content = $context.Content
        if ("$($content.FindName('member_query').Text)".Trim() -ne $context.Text) { return }
        $hint = $content.FindName('member_hint')
        if ($problem) { $hint.Text = (Tr 'Recherche impossible : {0}') -f (ConvertTo-FrenchError $problem); $hint.Visibility = 'Visible'; return }
        Show-GroupMemberChoice $content @($found.Items)
        $hint.Text = (Tr 'Aucun compte dont le nom commence par « {0} ».') -f $context.Text
        $hint.Visibility = if ($content.FindName('member_results').Items.Count) { 'Collapsed' } else { 'Visible' }
    }
}

function Show-GroupMemberChoice($Content, $Items) {
    $list = $Content.FindName('member_results')
    $kept = @($list.SelectedItems)
    $list.Items.Clear()
    foreach ($item in $kept) {
        $null = $list.Items.Add($item)
        $null = $list.SelectedItems.Add($item)
    }
    $keptNames = @($kept | ForEach-Object DistinguishedName)
    foreach ($item in $Items) { if ($keptNames -notcontains $item.DistinguishedName) { $null = $list.Items.Add($item) } }
}

function Get-GroupMemberChoice([string]$Domain, [string]$Text, [string[]]$Already, [string]$Group) {
    # The group's members are left out by the searches themselves (memberOf), as AD would refuse them. It runs at each
    # pause in the typing: each search asks AD for no more than can be shown (50, and those in $Already, left out
    # after).
    $ldap = Get-LdapText $Text
    $notIn = if ($Group) { "(!(memberOf=$(Get-LdapText $Group)))" } else { '' }
    $size = 50 + @($Already).Count
    $found = @(
        Get-ADUser -Server $Domain -LDAPFilter "(&(objectCategory=person)(objectClass=user)(anr=$ldap)$notIn)" -ResultSetSize $size -ErrorAction Stop |
            ForEach-Object { @{ Object = $_; Kind = Tr 'Utilisateur'; Login = $_.SamAccountName } }
        Get-ADComputer -Server $Domain -LDAPFilter "(&(name=$ldap*)$notIn)" -ResultSetSize $size -ErrorAction Stop |
            ForEach-Object { @{ Object = $_; Kind = Tr 'Ordinateur'; Login = '' } }
        Get-ADGroup -Server $Domain -LDAPFilter "(&(objectCategory=group)(anr=$ldap)$notIn)" -ResultSetSize $size -ErrorAction Stop |
            ForEach-Object { @{ Object = $_; Kind = Tr 'Groupe'; Login = '' } }
    ) | Where-Object { $Already -notcontains [string]$_.Object.DistinguishedName } | Select-Object -First 50
    @{ Items = @(foreach ($entry in $found) {
        $dn = [string]$entry.Object.DistinguishedName
        [pscustomobject]@{ Name = [string]$entry.Object.Name; DistinguishedName = $dn; Details = (@($entry.Kind, $entry.Login, (Get-OUPath $dn)) | Where-Object { $_ }) -join ' · ' }
    }) }
}

function Remove-GroupMember($State) {
    $row = $State.Row
    $members = @($State.Picks | Where-Object IsChecked | ForEach-Object Tag)
    if (-not $members.Count) { return }
    $names = @($members | ForEach-Object Name)
    $one = $members.Count -eq 1
    $heading = if ($one) { (Tr 'Retirer {0} de {1} ?') -f $names[0], $row.Name } else { (Tr 'Retirer {0} membres de {1} ?') -f $members.Count, $row.Name }
    $message = if ([string]$State.Detail.Group.GroupCategory -eq 'Security') {
        if ($one) { Tr 'Il perd les accès donnés par ce groupe à la prochaine ouverture de session (au redémarrage pour un ordinateur).' }
        else { Tr 'Ils perdent les accès donnés par ce groupe à la prochaine ouverture de session (au redémarrage pour un ordinateur).' }
    }
    elseif ($one) { Tr 'Il ne recevra plus ce qui est envoyé à la liste.' }
    else { Tr 'Ils ne recevront plus ce qui est envoyé à la liste.' }
    $own = @($members | Where-Object { $_.Kind -eq 'Utilisateur' -and (Test-OwnAccount $_) })
    if ($own.Count) {
        $privileged = if (Test-PrivilegedGroup $State.Detail.Group) { [string]$row.Name }
        $message += "`n`n" + (Get-GroupRemovalNote $own[0].Login $privileged)
    }
    $typed = if ($members.Count -gt $script:TypeToConfirmAbove) { [string]$members.Count }
    Show-Dialog -Title (Tr 'Retirer du groupe') -Heading $heading -Names $(if ($members.Count -gt 1) { $names }) -Icon 'users' -Tone 'danger' -Owner $State.Window `
        -Message $message -OkText (Tr 'Retirer') -CancelIsDefault -TypeToConfirm $typed -State @{ Detail = $State; Members = $members } -OnOk {
        param($dialog)
        $state = $dialog.Detail
        Start-GroupMemberWrite $false $state.Row $dialog.Members $state.Window $state {
            param($state, $result)
            $removed = @($result.Removed)
            $open = -not $state['Closed']
            if ($open) { Update-GroupDetail $state }
            if ($removed.Count -and $open) {
                $text = if ($removed.Count -eq 1) { Tr '{0} retiré de {1}.' } else { Tr '{0} retirés de {1}.' }
                Show-DetailNotice $state ($text -f (Join-FrenchList $removed), $state.Row.Name)
            }
            if ($result.Failed.Count) { Show-ActionReport (Get-GroupMemberReport $result) (Tr 'Retirer du groupe') -Owner (Get-DetailOwner $state) }
        }
    }
}

function Remove-GroupMemberList($Row, $Members) {
    # On a search runspace, one at a time so one refused doesn't keep the others in. A member of another domain goes as
    # read in its own domain, since the group's DC can't find it by DN. A domain that doesn't answer is tried once: its
    # other members fail with the same reason, rather than a timeout each.
    $removed = [System.Collections.Generic.List[string]]::new()
    $read = @{}
    $down = @{}
    $Members = @($Members)
    $failed = @(for ($i = 0; $i -lt $Members.Count; $i++) {
        $member = $Members[$i]
        $why = $down[[string]$member.Domain]
        if (-not $why) {
            try { $as = Get-GroupMemberObject @{ Domain = $member.Domain; DistinguishedName = $member.DistinguishedName; Kind = $script:MemberReadKinds[$member.Kind] } $Row.Domain $read }
            catch {
                $why = $_.Exception.Message
                # One member not found says nothing of the others.
                if (Test-ServerDown $_) { $down[[string]$member.Domain] = $why }
            }
        }
        if (-not $why) {
            try {
                # On the DC the window reads again, so it shows at once (#256).
                $null = Invoke-UserChange $Row.Domain { param($server) Remove-ADGroupMember -Server $server -Identity $Row.DistinguishedName -Members $as -Confirm:$false -ErrorAction Stop }
                $removed.Add($member.Name)
                Add-WriteProgress $i @{ Problem = $null }
                continue
            }
            catch { $why = $_.Exception.Message }
        }
        Add-WriteProgress $i @{ Problem = $why }
        (Tr '✖ {0} : non retiré de {1} ({2})') -f $member.Name, $Row.Name, $why
    })
    @{ Removed = $removed; Failed = $failed }
}

function Get-GroupDetailText($State) {
    $detail = $State.Detail
    $members = $detail.Members
    $count = $members.List.Count
    $filter = $members.Filter
    $heading = if ($members.Truncated -and $filter) { (Tr 'Membres (les {0} premiers) dont le nom commence par « {1} »') -f $count, $filter }
               elseif ($members.Truncated) { (Tr 'Membres (les {0} premiers)') -f $count }
               elseif ($filter) { (Tr 'Membres dont le nom commence par « {0} »') -f $filter }
               else { Tr 'Membres' }
    $lines = @("$($State.Row.Name) ($($State.Row.Domain))", '', $heading)
    foreach ($member in $members.List) { $lines += "  $($member.Name) ($((@((Tr $member.Kind), $member.Login, (Tr $member.Membership)) | Where-Object { $_ }) -join ', '))" }
    $lines += '', (Tr 'Membre de')
    foreach ($parent in $detail.Parents) { $lines += "  $($parent.Name) ($(Tr $parent.Membership))" }
    $lines += '', (Tr 'Groupe')
    foreach ($entry in (Get-GroupDetailSection $detail).Groupe) { $lines += '  ' + ((Tr '{0} : {1}') -f $entry[0], $(if ("$($entry[1])") { $entry[1] } else { '—' })) }
    $lines -join [Environment]::NewLine
}

function Show-GroupDetail($Row, $Owner, $Icon) {
    $state = @{ Row = $Row; Detail = $null; Picks = $null; Update = 'Update-GroupDetail'; Read = 'Get-GroupDetailRead'; CopyText = 'Get-GroupDetailText'; MemberFilter = '' }
    # Once the typing pauses, so each letter doesn't query AD.
    $state.FilterTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $state.FilterTimer.Interval = [timespan]::FromMilliseconds(400)
    $state.FilterTimer.Tag = $state
    $state.FilterTimer.Add_Tick({ param($timer) Update-GroupMemberSearch $timer.Tag })
    Show-DetailWindow $state 'group_detail' ((Tr 'Propriétés de {0}') -f $Row.Name) $Owner $Icon
}

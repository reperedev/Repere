# Groupes…: the AD groups a computer belongs to, in a window of their own, read only. How the groups of any object are
# read (Get-ObjectGroup), and which domains aren't answering (Get-DomainDown), for the other windows too.

# In this run's language, only to show: never compared (GroupCategory and GroupScope are).
$script:GroupTypes = @{ Security = (Tr 'Sécurité'); Distribution = (Tr 'Distribution') }
$script:GroupScopes = @{ Global = (Tr 'Globale'); DomainLocal = (Tr 'Domaine local'); Universal = (Tr 'Universelle') }

function Get-DomainOfDN([string]$DistinguishedName) {
    # CN=GG-Office,OU=Groupes,DC=demo,DC=local -> demo.local.
    (@($DistinguishedName -split '(?<!\\),' | Where-Object { $_ -like 'DC=*' } | ForEach-Object { $_.Substring(3) })) -join '.'
}

function Get-ComputerGroup($Computer, [string]$Server) {
    # $Server: the DC the computer's changes go to, so a group just added shows; any DC of its domain without, or when
    # it doesn't answer.
    if (-not $Server) { $Server = $Computer.Domain }
    $object = try { Get-ADComputer -Server $Server -Identity $Computer.DistinguishedName -Properties MemberOf, PrimaryGroup -ErrorAction Stop }
              catch {
                  if ($Server -eq $Computer.Domain -or -not (Test-ServerDown $_)) { throw }
                  # Kept as down, so the next reads don't wait for it.
                  $other = Set-PdcDown $Computer.Domain $Server $_.Exception.Message
                  $Server = if ($other) { $other } else { Get-DomainFallback $Computer.Domain $Server }
                  Get-ADComputer -Server $Server -Identity $Computer.DistinguishedName -Properties MemberOf, PrimaryGroup -ErrorAction Stop
              }
    Get-ObjectGroup $object $Computer.Domain (Read-TokenGroup { Get-ADComputer -Server $Server -Identity $Computer.DistinguishedName -Properties tokenGroups -ErrorAction Stop })
}

function Read-TokenGroup([scriptblock]$Read) {
    # On its own, after the rest: a hardened domain can refuse tokenGroups to whoever reads, and that then only leaves
    # out the inherited groups instead of the whole object.
    try { @{ Sids = @((& $Read).tokenGroups | Where-Object { $_ } | ForEach-Object { [string]$_ }); Problem = $null } }
    catch { @{ Sids = @(); Problem = $_.Exception.Message } }
}

# Read once a session. Synchronized: shared with the reads' runspaces.
$script:DomainSidMap = [hashtable]::Synchronized(@{})
# By name: until when they aren't asked again (UTC), and why. Synchronized: shared with the reads' runspaces, so one
# domain down costs one wait, not one per read and per group.
$script:DomainDown = [hashtable]::Synchronized(@{})

function Get-DomainDown([string]$Domain) {
    # Why $Domain isn't asked, and until when; nothing when it is to be asked.
    $entry = if ($script:DomainDown) { $script:DomainDown[$Domain] }
    if ($entry -and $entry.Until -gt [datetime]::UtcNow) { (Tr '{0} (nouvel essai après {1})') -f $entry.Problem, $entry.Until.ToLocalTime().ToString('HH:mm') }
}

function Set-DomainDown([string]$Domain, $ErrorRecord) {
    # For 3 minutes, when its DCs didn't answer; any other error (access, an object not found) says nothing of the
    # domain.
    if ($script:DomainDown -and (Test-ServerDown $ErrorRecord)) {
        $script:DomainDown[$Domain] = @{ Until = [datetime]::UtcNow.AddMinutes(3); Problem = $ErrorRecord.Exception.Message }
    }
}

function Get-DomainOfSid([string]$Sid, [string]$Default) {
    # The domain whose SID starts it. $Default when none: a SID of another forest, or of a domain that can't be read,
    # which is asked again a few minutes later, not before.
    foreach ($domain in @($script:domainList)) {
        $known = $script:DomainSidMap["domain:$domain"]
        if ($known -is [bool] -or ($known -is [datetime] -and $known -gt [datetime]::UtcNow) -or (Get-DomainDown $domain)) { continue }
        try {
            $script:DomainSidMap[[string](Get-ADDomain -Server $domain -ErrorAction Stop).DomainSID] = $domain
            $script:DomainSidMap["domain:$domain"] = $true
        }
        catch {
            $script:DomainSidMap["domain:$domain"] = [datetime]::UtcNow.AddMinutes(3)
            Set-DomainDown $domain $_
            Write-Verbose "SID of $domain not read: $_"
        }
    }
    $prefix = $Sid.Substring(0, [Math]::Max(0, $Sid.LastIndexOf('-')))
    if ($script:DomainSidMap.ContainsKey($prefix)) { $script:DomainSidMap[$prefix] } else { $Default }
}

function Get-ObjectGroup($Object, [string]$Domain, $Inherited) {
    # The groups of a computer, user or group read with MemberOf and PrimaryGroup. Membership (Directe, Principale or
    # Héritée) is a key, in French in every language: Tr says it. A group that can't be read is listed by its DN or SID,
    # with the reason in its description, rather than left out. $Inherited: the tokenGroups read on their own
    # (Read-TokenGroup), or those of $Object.
    $seen = @{}
    $row = {
        param($Group, [string]$Membership)
        $seen[[string]$Group.SID] = $true
        [pscustomobject]@{
            Name        = [string]$Group.Name
            Type        = $script:GroupTypes[[string]$Group.GroupCategory]
            Scope       = $script:GroupScopes[[string]$Group.GroupScope]
            Membership  = $Membership
            Domain      = Get-DomainOfDN $Group.DistinguishedName
            Description = [string]$Group.Description
            DistinguishedName = [string]$Group.DistinguishedName
        }
    }
    # A domain kept as down isn't asked: its groups are listed with why.
    $read = {
        param([string]$Identity, [string]$Server, [string]$Membership)
        $why = Get-DomainDown $Server
        if (-not $why) {
            try { return & $row (Get-ADGroup -Server $Server -Identity $Identity -Properties Description -ErrorAction Stop) $Membership }
            catch {
                Set-DomainDown $Server $_
                $why = $_.Exception.Message
            }
        }
        [pscustomobject]@{ Name = $Identity; Type = ''; Scope = ''; Membership = $Membership; Domain = $Server; Description = (Tr 'non lu : {0}') -f (ConvertTo-FrenchError $why); DistinguishedName = $Identity }
    }
    # What the searches returned, by DN and by SID, the keys they were asked for, and the domain that isn't searched again.
    $found = @{}
    $sought = @{}
    $refusing = ''
    $searchIn = {
        # Whether $Server could be searched.
        param([string]$Server, [string[]]$Clauses)
        if (Get-DomainDown $Server) { return $false }
        try {
            foreach ($group in @(Get-ADGroup -Server $Server -LDAPFilter "(|$(-join $Clauses))" -Properties Description -ErrorAction Stop)) {
                $found[[string]$group.DistinguishedName] = $group
                $found[[string]$group.SID] = $group
            }
            $true
        }
        catch {
            Set-DomainDown $Server $_
            Write-Verbose "Groups read one by one ($Server): $_"
            $false
        }
    }
    $clause = { param([string]$Attribute, [string]$Key) "($Attribute=$(Get-LdapText $Key))" }
    # $Wanted: a Key (DN or SID), Server and Membership each. Up to 50 per search. Those a search doesn't return are read
    # one by one, so the reason they can't be is said; the primary group left alone is at once, one query either way.
    $readMany = {
        param([object[]]$Wanted, [string]$Attribute)
        $byServer = [ordered]@{}
        foreach ($entry in $Wanted) {
            if (-not $byServer.Contains($entry.Server)) { $byServer[$entry.Server] = [System.Collections.Generic.List[object]]::new() }
            $byServer[$entry.Server].Add($entry)
        }
        foreach ($server in $byServer.Keys) {
            $toSearch = @($byServer[$server] | Where-Object { $server -ne $refusing -and -not $sought.ContainsKey($_.Key) })
            for ($start = 0; $start -lt $toSearch.Count; $start += 50) {
                $chunk = @($toSearch[$start..([Math]::Min($start + 49, $toSearch.Count - 1))])
                if ($chunk.Count -gt 1 -or $chunk[0].Membership -ne 'Principale') { $null = & $searchIn $server @($chunk | ForEach-Object { & $clause $Attribute $_.Key }) }
            }
            foreach ($entry in $byServer[$server]) {
                if ($found.ContainsKey($entry.Key)) { & $row $found[$entry.Key] $entry.Membership } else { & $read $entry.Key $server $entry.Membership }
            }
        }
    }
    $primary = $object.PSObject.Properties['PrimaryGroup']
    $named = @(
        foreach ($dn in $object.MemberOf) { if ($dn) { @{ Key = [string]$dn; Server = Get-DomainOfDN $dn; Membership = 'Directe' } } }
        if ($primary -and $primary.Value) { @{ Key = [string]$primary.Value; Server = Get-DomainOfDN $primary.Value; Membership = 'Principale' } }
    )
    # tokenGroups: every security group, nested ones included.
    $tokens = $object.PSObject.Properties['tokenGroups']
    $sids = if ($Inherited) { $Inherited.Sids } elseif ($tokens) { @($tokens.Value | Where-Object { $_ } | ForEach-Object { [string]$_ }) } else { @() }
    # A SID that starts as the object's own, or a built-in group's, is of its domain: known without asking.
    $objectSid = $object.PSObject.Properties['SID']
    $ownPrefix = if ($objectSid -and $objectSid.Value) { [string]$objectSid.Value -replace '-[^-]*$' }
    $isOwn = { param([string]$Sid) $ownPrefix -and ($Sid -replace '-[^-]*$') -in $ownPrefix, 'S-1-5-32' }
    # The direct, primary and inherited groups of its domain in one search, when they fit: a direct group is then named
    # twice, by its DN and by its SID, not known yet to be the same one. Not when that saves nothing: no direct or primary
    # group, or the primary one and its own SID.
    $ownNamed = @($named | Where-Object { $_.Server -eq $Domain })
    $ownDirect = @($ownNamed | Where-Object { $_.Membership -eq 'Directe' }).Count
    $ownSids = @($sids | Where-Object { & $isOwn $_ })
    if ($ownNamed.Count -and $ownSids.Count -and $ownDirect + $ownSids.Count -gt 1 -and $ownNamed.Count + $ownSids.Count -le 50) {
        $done = & $searchIn $Domain (@($ownNamed | ForEach-Object { & $clause 'distinguishedName' $_.Key }) + @($ownSids | ForEach-Object { & $clause 'objectSid' $_ }))
        foreach ($entry in $ownNamed) { $sought[$entry.Key] = $true }
        # Failed, it stands for the search of the direct groups, and the inherited ones still have theirs; without a direct
        # one, it stands for theirs.
        if ($done) { foreach ($key in $ownSids) { $sought[$key] = $true } }
        elseif (-not $ownDirect) { $refusing = $Domain }
    }
    $groups = @(& $readMany $named 'distinguishedName')
    # A DC knows only its own domain's member lists, so MemberOf leaves out a domain local group of another domain, and
    # a universal one when the DC isn't a global catalog: each other domain is searched. One that can't be is said in a
    # row, once.
    $listed = @{}
    foreach ($group in $groups) { $listed[[string]$group.DistinguishedName] = $true }
    $others = @($script:domainList | Where-Object { $_ -and $_ -ne $Domain })
    $unsearched = @{}
    $notSearched = {
        param([string]$Other, [string]$Why, [string]$Membership)
        $unsearched[$Other] = $true
        [pscustomobject]@{ Name = $Other; Type = ''; Scope = ''; Membership = $Membership; Domain = $Other; Description = (Tr 'groupes de ce domaine non lus : {0}') -f (ConvertTo-FrenchError $Why); DistinguishedName = $Other }
    }
    $groups += @(foreach ($other in $others) {
        $why = Get-DomainDown $other
        if (-not $why) {
            try {
                foreach ($group in @(Get-ADGroup -Server $other -LDAPFilter "(member=$(Get-LdapText ([string]$object.DistinguishedName)))" -Properties Description -ErrorAction Stop)) {
                    if (-not $listed.ContainsKey([string]$group.DistinguishedName)) { & $row $group 'Directe' }
                }
                continue
            }
            catch {
                Set-DomainDown $other $_
                $why = $_.Exception.Message
            }
        }
        & $notSearched $other $why 'Directe'
    })
    # Of tokenGroups, those not already listed come through other groups.
    $unseen = @($sids | Where-Object { -not $seen.ContainsKey($_) })
    # Not $inherited: that's $Inherited, names ignoring case.
    $throughOthers = @(& $readMany @(foreach ($key in $unseen) {
        @{ Key = $key; Server = $(if (& $isOwn $key) { $Domain } else { Get-DomainOfSid $key $Domain }); Membership = 'Héritée' }
    }) 'objectSid')
    if ($Inherited -and $Inherited.Problem) {
        $throughOthers += [pscustomobject]@{ Name = (Tr 'Groupes hérités'); Type = ''; Scope = ''; Membership = 'Héritée'; Domain = $Domain; Description = (Tr 'non lus : {0}') -f (ConvertTo-FrenchError $Inherited.Problem); DistinguishedName = '' }
    }
    # AGDLP: a user in a global group, that group in a domain local group of another domain. tokenGroups leaves out
    # another domain's domain local groups, and only that domain's DCs know their member lists. Each other domain is
    # asked for the groups found, then for those it finds, until none is new; a group asked about once isn't again, as
    # nesting can loop. A distribution group gives no access: left out.
    if ($others.Count -and ($Inherited -or $tokens)) {
        foreach ($group in @($groups) + @($throughOthers)) { if ($group.DistinguishedName) { $listed[[string]$group.DistinguishedName] = $true } }
        $asked = @{}
        $next = @(@($groups) + @($throughOthers) | Where-Object { $_.Type -and $_.DistinguishedName } | ForEach-Object { [string]$_.DistinguishedName })
        while ($next.Count) {
            $batch = [System.Collections.Generic.List[string]]::new()
            foreach ($dn in $next) { if (-not $asked.ContainsKey($dn)) { $asked[$dn] = $true; $batch.Add($dn) } }
            $next = [System.Collections.Generic.List[string]]::new()
            foreach ($other in $others) {
                for ($start = 0; $start -lt $batch.Count -and -not $unsearched.ContainsKey($other); $start += 50) {
                    $chunk = @($batch.GetRange($start, [Math]::Min(50, $batch.Count - $start)))
                    $why = Get-DomainDown $other
                    if (-not $why) {
                        try {
                            $filter = "(|$(-join ($chunk | ForEach-Object { "(member=$(Get-LdapText $_))" })))"
                            foreach ($group in @(Get-ADGroup -Server $other -LDAPFilter $filter -Properties Description -ErrorAction Stop)) {
                                $dn = [string]$group.DistinguishedName
                                if ($listed.ContainsKey($dn) -or [string]$group.GroupCategory -ne 'Security') { continue }
                                $listed[$dn] = $true
                                $throughOthers += & $row $group 'Héritée'
                                $next.Add($dn)
                            }
                            continue
                        }
                        catch {
                            Set-DomainDown $other $_
                            $why = $_.Exception.Message
                        }
                    }
                    $throughOthers += & $notSearched $other $why 'Héritée'
                }
            }
        }
    }
    $order = @{ Directe = 0; Principale = 1; 'Héritée' = 2 }
    @($groups) + @($throughOthers) | Sort-Object { $order[$_.Membership] }, Name
}

$script:GroupsDialogXaml = @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Padding="18" Background="{DynamicResource R.Bg}" TextElement.Foreground="{DynamicResource R.Text}">
  <DockPanel>
    <StackPanel DockPanel.Dock="Top">
      <TextBlock x:Name="groups_title" FontSize="15" FontWeight="{DynamicResource R.FontWeightStrong}" TextWrapping="Wrap"/>
      <TextBlock x:Name="groups_summary" Style="{StaticResource Txt.Muted}" Margin="0,4,0,0" TextWrapping="Wrap"/>
      <Border Style="{StaticResource Field}" Height="34" Margin="0,12,0,10" HorizontalAlignment="Left" Width="300">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:filter:14}}</Border>
          <TextBox x:Name="groups_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Filtrer les groupes"/>
        </Grid>
      </Border>
    </StackPanel>
    <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
      <Button x:Name="groups_copy" AutomationProperties.Name="Copier" MinWidth="90" ToolTip="Une ligne par groupe, colonnes séparées par des tabulations (à coller dans Excel)">
        <StackPanel Orientation="Horizontal">{{icon:copy}}<TextBlock Text="Copier" Margin="8,0,0,0"/></StackPanel>
      </Button>
      <Button x:Name="dialog_cancel" Style="{StaticResource Btn.Primary}" MinWidth="90" Margin="8,0,0,0" IsDefault="True" IsCancel="True" Content="Fermer"/>
    </StackPanel>
    <Border Style="{StaticResource Card}">
      <DataGrid x:Name="groups_grid" AutoGenerateColumns="False" IsReadOnly="True" CanUserSortColumns="True" CanUserResizeColumns="True"
                CanUserAddRows="False" CanUserDeleteRows="False" SelectionMode="Extended" SelectionUnit="FullRow" HeadersVisibility="Column"
                GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="{DynamicResource R.Border}" Background="Transparent" RowBackground="Transparent"
                Foreground="{DynamicResource R.Text}" BorderThickness="0" RowHeight="34" Margin="1" Height="320"
                RowStyle="{StaticResource Grid.Row}" CellStyle="{StaticResource Grid.Cell}" ColumnHeaderStyle="{StaticResource Grid.Header}">
        <DataGrid.Columns>
          <DataGridTextColumn Header="Groupe" Binding="{Binding Name}" Width="190" ElementStyle="{StaticResource Grid.Text.Strong}"/>
          <DataGridTextColumn Header="Type" Binding="{Binding Type}" Width="95" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="Étendue" Binding="{Binding Scope}" Width="110" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="Appartenance" Binding="{Binding MembershipText}" Width="110" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="Domaine" Binding="{Binding Domain}" Width="130" ElementStyle="{StaticResource Grid.Text}"/>
          <DataGridTextColumn Header="Description" Binding="{Binding Description}" Width="*" ElementStyle="{StaticResource Grid.Text}"/>
        </DataGrid.Columns>
      </DataGrid>
    </Border>
  </DockPanel>
</Border>
'@

function Read-ComputerGroup($Computer) {
    # On a search runspace, as one object: a read gives back the last one written. Cache: for the window's $DomainCache
    # (Merge-DomainCache).
    @{ Groups = @(Get-ComputerGroup $Computer (Get-UserServer $Computer.Domain)); Cache = $script:DomainCache }
}

function Show-GroupsDialog($Computer, $Owner, $Icon) {
    # Read first, so an error is reported like the other actions instead of an empty window.
    $sent = $script:DomainCache.Clone()
    Start-WindowRead -Kind 'Groups' -Target (Get-WindowReadTarget @($Computer)) -Owner $Owner -Command 'Read-ComputerGroup' -Arguments @(ConvertTo-ReadComputer $Computer) `
        -Functions 'Get-ComputerGroup', 'Get-ObjectGroup', 'Read-TokenGroup', 'Get-DomainOfSid', 'Get-DomainOfDN', 'Get-LdapText', 'Get-DomainDown', 'Set-DomainDown', 'Test-ServerDown', 'Get-UserServer', 'Get-PdcFallback', 'Get-DomainFallback', 'Set-PdcDown' `
        -Variables ((Get-DetailReadVariable) + @{ DomainCache = $sent.Clone() }) -Context @{ Computer = $Computer; Owner = $Owner; Icon = $Icon; Sent = $sent } -OnDone {
        param($context, $read, $problem)
        if ($read) { Merge-DomainCache $context.Sent $read.Cache }
        if ($problem -or -not $read) {
            $reason = if ($problem) { $problem } else { Tr 'AD n''a rien renvoyé' }
            Show-ActionReport @((Tr '✖ {0} : groupes non lus ({1})') -f $context.Computer.ComputerName, $reason) -Title (Tr 'Groupes')
            return
        }
        Show-GroupsWindow $context.Computer @($read.Groups) $context.Owner $context.Icon
    }
}

function Show-GroupsWindow($Computer, $Groups, $Owner, $Icon) {
    $root = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:GroupsDialogXaml))
    $dialog = [System.Windows.Window]::new()
    $dialog.Title = (Tr 'Groupes de {0}') -f $Computer.ComputerName
    $dialog.Icon = $Icon
    $dialog.Owner = $Owner
    $dialog.Width = 900
    $dialog.SizeToContent = 'Height'
    $dialog.MinWidth = 640
    $dialog.ShowInTaskbar = $false
    $dialog.WindowStartupLocation = 'CenterOwner'
    $dialog.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
    $dialog.Content = $root
    Set-WindowChrome $dialog

    $count = @{ Directe = @($groups | Where-Object Membership -eq 'Directe').Count; 'Héritée' = @($groups | Where-Object Membership -eq 'Héritée').Count }
    $root.FindName('groups_title').Text = (Tr 'Groupes de {0}') -f $Computer.ComputerName
    # Each with its own singular and plural in English; French keeps its « (s) ».
    $direct = if ($count.Directe -eq 1) { Tr '1 groupe(s) direct(s)' } else { (Tr '{0} groupe(s) direct(s)') -f $count.Directe }
    $inherited = if ($count.'Héritée' -eq 1) { Tr '1 groupe(s) de sécurité hérité(s)' } else { (Tr '{0} groupe(s) de sécurité hérité(s)') -f $count.'Héritée' }
    $root.FindName('groups_summary').Text = (Tr "{0}, le groupe principal et {1} par d'autres groupes. Lecture seule.") -f $direct, $inherited

    # Membership stays the key.
    $rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
    foreach ($group in $groups) { $rows.Add(($group | Add-Member -NotePropertyName MembershipText -NotePropertyValue (Tr $group.Membership) -Force -PassThru)) }
    $grid = $root.FindName('groups_grid')
    $grid.ItemsSource = $rows
    $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($rows)
    $state = @{ View = $view; Grid = $grid; Filter = '' }
    $dialog.Tag = $state
    $view.Filter = [Predicate[object]]{
        param($row)
        $query = $state.Filter
        -not $query -or "$($row.Name) $($row.Description) $($row.Type) $($row.Scope) $($row.MembershipText) $($row.Domain)".ToLowerInvariant().Contains($query)
    }.GetNewClosure()

    $root.FindName('groups_filter').Add_TextChanged({
        param($box)
        $state = [System.Windows.Window]::GetWindow($box).Tag
        $state.Filter = "$($box.Text)".Trim().ToLowerInvariant()
        $state.View.Refresh()
    })
    $root.FindName('groups_copy').Add_Click({ param($button) Copy-GroupsWindow ([System.Windows.Window]::GetWindow($button).Tag) $button })

    $script:search.Dialogs++
    try { $null = $dialog.ShowDialog() }
    finally { $script:search.Dialogs-- }
}

function Copy-GroupsWindow($State, [System.Windows.Controls.Button]$Button) {
    # Separated by tabs: pasted in Excel, each value lands in its column, and a description that starts with = stays
    # text (#251). Another program can hold the clipboard, and nothing is then copied: said (#248).
    $lines = @((@((Tr 'Groupe'), (Tr 'Type'), (Tr 'Étendue'), (Tr 'Appartenance'), (Tr 'Domaine'), (Tr 'Description')) -join "`t")) + @(foreach ($row in $State.View) {
        Format-RowLine @($row.Name, $row.Type, $row.Scope, $row.MembershipText, $row.Domain, $row.Description)
    })
    Show-CopyFeedback $Button (Set-ClipboardText ($lines -join [Environment]::NewLine))
}

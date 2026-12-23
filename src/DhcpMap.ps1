# DHCP: what each address of a scope is, for the map of its addresses. The lease or reservation of each address by number,
# with the free addresses (Get-DhcpAddressMap), one address's state (Get-DhcpAddressState) and the next free one
# (Get-DhcpNextFree). Then what the map draws: the /24s of a subnet (Get-DhcpMapBlock), all its addresses, its /24s or
# nothing (Get-DhcpMapView), and where a key goes (Get-DhcpMapStep), all decided with no window. Then the view, as the DHCP
# page shows it in Adresses (the XAML, Update-DhcpMap and what the user does with it): the state is DhcpPage.ps1's (Map,
# MapAt, MapBlock… : the comment above $script:DhcpPage).
#
# Addresses are numbers throughout (ConvertTo-DhcpAddressNumber), and a scope can have 65,000 leases: what goes over them
# does it in one plain loop, with no function called for each.
# Dot-sourced by the main script, after DhcpAnswer.ps1.

function Get-DhcpAddressMap {
    # The map of a scope ($Scope, the rail's row) from its read ($Read: Leases and Reservations) and its exclusions (Start
    # and End, both numbers, as Read-DhcpExclusion gives them): Network and Last, the subnet's first and last addresses;
    # Start and End, the range's; Rows, the lease or, without one, the reservation of each address that has one, by number;
    # Exclusions; FirstFree, the range's first free address ($null when none is); LongestStart and LongestCount, its
    # longest stretch of free addresses (the first of those as long; $null and 0 when none is free). $null for a scope
    # whose addresses can't be read, or whose range ends before it starts.
    param($Scope, $Read, [object[]]$Exclusions = @())
    $start = ConvertTo-DhcpAddressNumber $Scope.StartRange
    $end = ConvertTo-DhcpAddressNumber $Scope.EndRange
    $network = ConvertTo-DhcpAddressNumber $Scope.ScopeId
    $mask = ConvertTo-DhcpAddressNumber $Scope.Mask
    if ($null -in $start, $end, $network, $mask -or $end -lt $start) { return $null }
    # An « if » that gives an empty list gives $null: that's no exclusion either, not one that is nothing.
    if ($null -eq $Exclusions) { $Exclusions = @() }
    $rows = [System.Collections.Generic.Dictionary[long, object]]::new()
    # Reservations first: a lease of the same address takes its place. Split, not IPAddress.TryParse, whose [ref] takes
    # 0.7 s for 65,000 rows; the split takes 0.15 s.
    foreach ($list in $Read.Reservations, $Read.Leases) {
        foreach ($row in $list) {
            $part = $row.IPAddress.Split('.')
            if ($part.Count -ne 4) { continue }
            try { $rows[16777216L * $part[0] + 65536 * $part[1] + 256 * $part[2] + $part[3]] = $row } catch { continue }
        }
    }
    # What's taken, as intervals in order: each address that has a row, and the exclusions, which may overlap. The keys are
    # copied at once: added one by one to a list, 65,000 take 0.7 s. The loop leaves out what's outside the range.
    $from = [long[]]::new($rows.Count + $Exclusions.Count)
    $rows.Keys.CopyTo($from, 0)
    $to = [long[]]$from.Clone()
    for ($i = 0; $i -lt $Exclusions.Count; $i++) { $from[$rows.Count + $i] = $Exclusions[$i].Start; $to[$rows.Count + $i] = $Exclusions[$i].End }
    [Array]::Sort($from, $to)
    # $next: the first address not known to be taken. What lies between it and the next interval is free.
    $next = $start
    $free = $null
    $longest = 0L
    $longestAt = $null
    $count = $from.Length
    for ($i = 0; $i -le $count; $i++) {
        $stop = $end + 1
        if ($i -lt $count -and $from[$i] -lt $stop) { $stop = $from[$i] }
        $gap = $stop - $next
        if ($gap -gt 0) {
            if ($null -eq $free) { $free = $next }
            if ($gap -gt $longest) { $longest = $gap; $longestAt = $next }
        }
        if ($stop -gt $end) { break }
        if ($to[$i] -ge $next) { $next = $to[$i] + 1 }
    }
    [pscustomobject]@{
        Network = $network -band $mask; Last = ($network -band $mask) + (4294967295L - $mask); Start = $start; End = $end
        Rows = $rows; Exclusions = @($Exclusions); FirstFree = $free; LongestStart = $longestAt; LongestCount = $longest
    }
}

function Get-DhcpAddressState($Map, [long]$Number) {
    # What an address is: its lease's own State; Reserved for a reservation without a lease; without either, Outside the
    # range, Excluded from it, or Free. A reservation in an excluded range is a reservation, as many sites make them there.
    $row = $null
    if ($Map.Rows.ContainsKey($Number)) { $row = $Map.Rows[$Number] }
    if ($row) { return $(if ($row.PSObject.Properties['State']) { $row.State } else { 'Reserved' }) }
    if ($Number -lt $Map.Start -or $Number -gt $Map.End) { return 'Outside' }
    foreach ($each in $Map.Exclusions) { if ($Number -ge $each.Start -and $Number -le $each.End) { return 'Excluded' } }
    'Free'
}

function Get-DhcpNextFree($Map, $After) {
    # The first free address after $After (a number, or $null for the range's first), round to the start of the range;
    # $null when none is free. Free as Get-DhcpAddressState says it, but not asked address by address: in a full scope
    # nearly all of them are taken, and that took 3 s for 65,000. An exclusion is stepped over whole.
    if ($null -eq $Map.FirstFree) { return $null }
    if ($null -ne $After) {
        $rows, $exclusions, $end = $Map.Rows, $Map.Exclusions, $Map.End
        for ($n = [Math]::Max($Map.Start, [long]$After + 1); $n -le $end; $n++) {
            if ($rows.ContainsKey($n)) { continue }
            $free = $true
            foreach ($each in $exclusions) { if ($n -ge $each.Start -and $n -le $each.End) { $n = $each.End; $free = $false; break } }
            if ($free) { return $n }
        }
    }
    $Map.FirstFree
}

function Get-DhcpMapBlock($Map) {
    # The /24s that hold part of the subnet, in address order: Start and End (the /24's part of the subnet), Label
    # (« 10.0.4.x »), and Total and Taken, the addresses of the range in it and those of them that have a lease or a
    # reservation or are excluded, each counted once. The rows are gone over once, not the addresses: a /16 has 65,536.
    # One object a /24: a caller counts them with @(). Not for a subnet Get-DhcpMapView calls TooLarge.
    $head = $Map.Network -shr 8
    $count = ($Map.Last -shr 8) - $head + 1
    # What's counted: the range, as far as the subnet goes (a server could give one that goes further).
    $low = [Math]::Max([long]$Map.Start, [long]$Map.Network)
    $high = [Math]::Min([long]$Map.End, [long]$Map.Last)
    # The exclusions within it, in order, those that overlap or touch made one: each excluded address is in one only.
    $starts = [System.Collections.Generic.List[long]]::new()
    $ends = [System.Collections.Generic.List[long]]::new()
    foreach ($each in @($Map.Exclusions | Sort-Object Start)) {
        $from = [Math]::Max([long]$each.Start, $low)
        $to = [Math]::Min([long]$each.End, $high)
        if ($to -lt $from) { continue }
        if ($ends.Count -and $from -le $ends[$ends.Count - 1] + 1) { $ends[$ends.Count - 1] = [Math]::Max($ends[$ends.Count - 1], $to) }
        else { $starts.Add($from); $ends.Add($to) }
    }
    $excluded = $starts.ToArray()
    $taken = [int[]]::new($count)
    foreach ($number in $Map.Rows.Keys) {
        if ($number -lt $low -or $number -gt $high) { continue }
        if ($excluded.Length) {
            # The last exclusion that starts at or before the address: counted below if it holds it.
            $i = [Array]::BinarySearch($excluded, $number)
            if ($i -lt 0) { $i = (-bnot $i) - 1 }
            if ($i -ge 0 -and $number -le $ends[$i]) { continue }
        }
        $taken[($number -shr 8) - $head]++
    }
    for ($block = 0; $block -lt $count; $block++) {
        $first = ($head + $block) -shl 8
        $from = [Math]::Max($first, $low)
        $to = [Math]::Min($first + 255, $high)
        $used = $taken[$block]
        for ($i = 0; $i -lt $excluded.Length; $i++) {
            $used += [Math]::Max(0L, [Math]::Min($ends[$i], $to) - [Math]::Max($excluded[$i], $from) + 1)
        }
        [pscustomobject]@{
            Start = [Math]::Max($first, [long]$Map.Network); End = [Math]::Min($first + 255, [long]$Map.Last)
            Label = (ConvertFrom-DhcpAddressNumber $first) -replace '0$', 'x'
            Taken = [int]$used; Total = [int][Math]::Max(0L, $to - $from + 1)
        }
    }
}

function Get-DhcpMapView($Map, $Block) {
    # What the map draws: Kind, and First and Last, the addresses it goes from and to. A subnet of 1,024 addresses or fewer
    # (a /22) is drawn whole, Cells: more squares take too long to make. A larger one shows its /24s, Blocks, until one is
    # chosen ($Block: any address of it, as a number, $null for none), then that /24's Cells. With more than 1,024 /24s (a
    # mask under /14) there's no map: TooLarge. An address that isn't in the subnet chooses no /24.
    $kind, $first, $last = 'Cells', $Map.Network, $Map.Last
    if ($Map.Last - $Map.Network -ge 1024) {
        if (($Map.Last -shr 8) - ($Map.Network -shr 8) -ge 1024) { $kind = 'TooLarge' }
        elseif ($null -eq $Block -or $Block -lt $Map.Network -or $Block -gt $Map.Last) { $kind = 'Blocks' }
        else {
            # A subnet this large holds its /24s whole.
            $first = ([long]$Block -shr 8) -shl 8
            $last = $first + 255
        }
    }
    [pscustomobject]@{ Kind = $kind; First = $first; Last = $last }
}

function Get-DhcpMapStep([long]$Number, [System.Windows.Input.Key]$Key, [long]$First, [long]$Last) {
    # Where a key goes from the square of $Number, in a view from $First to $Last with 32 squares a row: ← and → to the
    # address before or after, ↑ and ↓ a row up or down (no move where there's no row), PgUp and PgDn 256 addresses, as far
    # as the view goes, Home and End to its ends. $null for any other key, which the map leaves alone. A [Key], compared by
    # value: PgUp is also called Prior.
    if ($Key -eq 'Home') { return $First }
    if ($Key -eq 'End') { return $Last }
    $at = [Math]::Max($First, [Math]::Min($Last, $Number))
    if ($Key -eq 'PageUp') { return [Math]::Max($First, $at - 256) }
    if ($Key -eq 'PageDown') { return [Math]::Min($Last, $at + 256) }
    $step = 0
    if ($Key -eq 'Left') { $step = -1 }
    elseif ($Key -eq 'Right') { $step = 1 }
    elseif ($Key -eq 'Up') { $step = -32 }
    elseif ($Key -eq 'Down') { $step = 32 }
    if (-not $step) { return $null }
    if ($at + $step -lt $First -or $at + $step -gt $Last) { $at } else { $at + $step }
}

# ---- The view: the map as the page shows it, in Adresses. ----

# The map, in the card that holds the grids (DhcpPage.ps1's XAML, where it says MAP): the line above it with the button to the
# next free address, the squares with their /24 at their left, and the legend. A square is drawn by its State: the shapes
# differ too, not only the colors, which high contrast makes the same for several (a dot for a reservation in use, « ! » for
# a declined or offered address, a diagonal for an expired lease, a cross for an excluded address, a point for one outside the range). A state none of them
# names, a lease's that this version doesn't know, looks as a lease does.
$script:DhcpMapXaml = @'
<DockPanel x:Name="dhcp_map" Margin="12,10,4,10" Visibility="Collapsed">
  <DockPanel.Resources>
    <DataTemplate x:Key="Dhcp.Square">
      <Grid Margin="2">
        <Border x:Name="Square" CornerRadius="3" BorderThickness="1" Background="{DynamicResource R.Accent}" BorderBrush="{DynamicResource R.Accent}"/>
        <Path x:Name="Mark" Visibility="Collapsed" StrokeStartLineCap="Round" StrokeEndLineCap="Round" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Grid>
      <DataTemplate.Triggers>
        <DataTrigger Binding="{Binding State}" Value="Expired">
          <Setter TargetName="Square" Property="Background" Value="Transparent"/>
          <Setter TargetName="Mark" Property="Data" Value="M0,1 L1,0"/>
          <Setter TargetName="Mark" Property="Stretch" Value="Fill"/>
          <Setter TargetName="Mark" Property="HorizontalAlignment" Value="Stretch"/>
          <Setter TargetName="Mark" Property="VerticalAlignment" Value="Stretch"/>
          <Setter TargetName="Mark" Property="Margin" Value="2"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Accent}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="1.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding State}" Value="ActiveReservation">
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.SuccessText}"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.SuccessText}"/>
          <Setter TargetName="Mark" Property="Data" Value="M3,3 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Surface}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="6"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding State}" Value="Reserved">
          <Setter TargetName="Square" Property="Background" Value="Transparent"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.SuccessText}"/>
          <Setter TargetName="Square" Property="BorderThickness" Value="2"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding State}" Value="Declined">
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Mark" Property="Data" Value="M2,2 V7 M2,11 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Surface}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="2.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding State}" Value="Offered">
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Mark" Property="Data" Value="M2,2 V7 M2,11 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Surface}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="2.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding State}" Value="Excluded">
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.Control}"/>
          <Setter TargetName="Square" Property="BorderThickness" Value="0"/>
          <Setter TargetName="Mark" Property="Data" Value="M0,0 L1,1 M0,1 L1,0"/>
          <Setter TargetName="Mark" Property="Stretch" Value="Fill"/>
          <Setter TargetName="Mark" Property="HorizontalAlignment" Value="Stretch"/>
          <Setter TargetName="Mark" Property="VerticalAlignment" Value="Stretch"/>
          <Setter TargetName="Mark" Property="Margin" Value="3"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Faint}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="1.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding State}" Value="Free">
          <Setter TargetName="Square" Property="Background" Value="Transparent"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding State}" Value="Outside">
          <!-- R.Control is the card's own color in the light themes, where the square would not show. -->
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.ControlPressed}"/>
          <Setter TargetName="Square" Property="BorderThickness" Value="0"/>
          <Setter TargetName="Square" Property="Opacity" Value="0.6"/>
          <!-- Under Windows' high contrast that color is the card's too: the dot is what's left to see. -->
          <Setter TargetName="Mark" Property="Data" Value="M1,1 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Faint}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="2.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </DataTrigger>
      </DataTemplate.Triggers>
    </DataTemplate>
    <!-- A square of the map: an outline around the one chosen, which moves no other. -->
    <Style x:Key="Dhcp.Cell" TargetType="ListBoxItem">
      <Setter Property="Height" Value="22"/><Setter Property="MinHeight" Value="0"/><Setter Property="MinWidth" Value="0"/>
      <Setter Property="Padding" Value="0"/><Setter Property="Margin" Value="0"/>
      <Setter Property="ToolTip" Value="{Binding Spoken}"/>
      <Setter Property="AutomationProperties.Name" Value="{Binding Spoken}"/>
      <Setter Property="FocusVisualStyle" Value="{DynamicResource FocusRing}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Grid Background="Transparent">
              <ContentPresenter/>
              <Border x:Name="Chosen" CornerRadius="4" BorderThickness="2" BorderBrush="Transparent" IsHitTestVisible="False"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Chosen" Property="BorderBrush" Value="{DynamicResource R.Muted}"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="Chosen" Property="BorderBrush" Value="{DynamicResource R.Text}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </DockPanel.Resources>

  <!-- The square chosen in words, or the longest free stretch (Update-DhcpMapText). -->
  <Grid DockPanel.Dock="Top" Margin="0,0,8,10">
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <TextBlock x:Name="dhcp_map_text" TextWrapping="Wrap" TextTrimming="CharacterEllipsis" VerticalAlignment="Center" AutomationProperties.LiveSetting="Polite"/>
    <Button x:Name="dhcp_map_free" Grid.Column="1" Height="{DynamicResource R.ControlHeight}" Margin="12,0,0,0" Content="Première adresse libre"/>
  </Grid>

  <ItemsControl x:Name="dhcp_map_legend" DockPanel.Dock="Bottom" Margin="0,10,8,0" Focusable="False">
    <ItemsControl.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ItemsControl.ItemsPanel>
    <ItemsControl.ItemTemplate>
      <DataTemplate>
        <StackPanel Orientation="Horizontal" Margin="0,0,16,4">
          <ContentControl Content="{Binding}" ContentTemplate="{StaticResource Dhcp.Square}" Width="18" Height="18" Focusable="False" IsTabStop="False"/>
          <TextBlock Text="{Binding Text}" Margin="4,0,0,0" FontSize="12" VerticalAlignment="Center"/>
        </StackPanel>
      </DataTemplate>
    </ItemsControl.ItemTemplate>
  </ItemsControl>

  <ScrollViewer x:Name="dhcp_map_scroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False">
    <Grid Margin="0,0,8,0">
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <!-- The /24 of each block of squares: eight rows of them for a whole one. -->
      <ItemsControl x:Name="dhcp_map_labels" Margin="0,0,8,0" Focusable="False">
        <ItemsControl.ItemTemplate>
          <DataTemplate><TextBlock Text="{Binding Text}" Height="{Binding Height}" Padding="0,3,0,0" FontFamily="Consolas" FontSize="12" Foreground="{DynamicResource R.Muted}"/></DataTemplate>
        </ItemsControl.ItemTemplate>
      </ItemsControl>
      <!-- A square per address, 32 a row. No scroll of its own: the one around it scrolls the labels with it. -->
      <ListBox x:Name="dhcp_map_cells" Grid.Column="1" SelectionMode="Single" Background="Transparent" BorderThickness="0" Padding="0"
               ItemTemplate="{StaticResource Dhcp.Square}" ItemContainerStyle="{StaticResource Dhcp.Cell}">
        <ListBox.ItemsPanel><ItemsPanelTemplate><UniformGrid Columns="32" VerticalAlignment="Top"/></ItemsPanelTemplate></ListBox.ItemsPanel>
        <ListBox.Template><ControlTemplate TargetType="ListBox"><ItemsPresenter/></ControlTemplate></ListBox.Template>
        <ListBox.ContextMenu>
          <ContextMenu>
            <MenuItem x:Name="dhcp_map_menu_open" Header="Ouvrir l'ordinateur" FontWeight="{DynamicResource R.FontWeightStrong}"><MenuItem.Icon>{{icon:monitor}}</MenuItem.Icon></MenuItem>
            <Separator/>
            <MenuItem x:Name="dhcp_map_menu_group_copy" Header="Copier" HeaderTemplate="{StaticResource Menu.GroupHeader}"><MenuItem.Icon>{{icon:copy}}</MenuItem.Icon>
              <MenuItem x:Name="dhcp_map_menu_copy_ip" Header="Copier l'adresse IP" InputGestureText="Ctrl+C"><MenuItem.Icon>{{icon:copy}}</MenuItem.Icon></MenuItem>
              <MenuItem x:Name="dhcp_map_menu_copy_mac" Header="Copier l'adresse MAC"/>
              <MenuItem x:Name="dhcp_map_menu_copy_name" Header="Copier le nom"/>
            </MenuItem>
          </ContextMenu>
        </ListBox.ContextMenu>
      </ListBox>
    </Grid>
  </ScrollViewer>
</DockPanel>
'@

function Initialize-DhcpMap($Root) {
    # Wires the map's controls, once the page is built.
    $list = $Root.FindName('dhcp_map_cells')
    [System.Windows.Automation.AutomationProperties]::SetName($list, (Tr 'Adresses'))
    $list.Add_SelectionChanged({
        param($list)
        $script:DhcpPage.MapAt = if ($null -ne $list.SelectedItem) { $list.SelectedItem.Number }
        Update-DhcpMapText
        Update-DhcpAction
    })
    $list.Add_PreviewKeyDown({ Invoke-DhcpMapKey $args[1] })
    # A double-click on a square opens its computer (one between two squares has none behind it).
    $list.Add_MouseDoubleClick({
        $context = $args[1].OriginalSource.DataContext
        if ($context -and $context.PSObject.Properties['Spoken']) { Open-DhcpComputer }
    })
    $Root.FindName('dhcp_map_free').Add_Click({ Select-DhcpMapFree })
    $Root.FindName('dhcp_map_menu_open').Add_Click({ Open-DhcpComputer })
    $Root.FindName('dhcp_map_menu_copy_ip').Add_Click({ Copy-DhcpText 'IPAddress' })
    $Root.FindName('dhcp_map_menu_copy_mac').Add_Click({ Copy-DhcpText 'MAC' })
    $Root.FindName('dhcp_map_menu_copy_name').Add_Click({ Copy-DhcpText 'Name' })
}

function Invoke-DhcpMapKey($e) {
    # The squares' keys: the arrows, Home, End, PgUp and PgDn from the square chosen (Get-DhcpMapStep), or, with none
    # chosen, to the first square (the last one for ←, ↑, PgUp and End); Ctrl+C copies its address and Entrée opens its
    # computer.
    $page = $script:DhcpPage
    if (-not (Test-DhcpMapDrawn)) { return }
    $modifiers = Get-DhcpKeyModifier
    if ($e.Key -eq 'C' -and $modifiers -eq [System.Windows.Input.ModifierKeys]::Control) { $e.Handled = $true; Copy-DhcpText 'IPAddress'; return }
    if ($modifiers -ne [System.Windows.Input.ModifierKeys]::None) { return }
    if ($e.Key -eq 'Enter') { $e.Handled = $true; Open-DhcpComputer; return }
    $at = if ($null -ne $page.MapAt) { $page.MapAt } else { $page.Map.First }
    $to = Get-DhcpMapStep $at $e.Key $page.Map.First $page.Map.Last
    if ($null -eq $to) { return }
    $e.Handled = $true
    if ($null -eq $page.MapAt) {
        $to = if ($e.Key -eq 'Left' -or $e.Key -eq 'Up' -or $e.Key -eq 'PageUp' -or $e.Key -eq 'End') { $page.Map.Last } else { $page.Map.First }
    }
    Set-DhcpMapAt $to -Focus
}

function Select-DhcpMapFree {
    # The button above the squares: the first free address, then each time the next one after the square chosen, round to
    # the start of the range (Get-DhcpNextFree). The keys stay on the button, so a screen reader is told the line above.
    $page = $script:DhcpPage
    if (-not (Test-DhcpMapDrawn)) { return }
    $free = Get-DhcpNextFree $page.Map.Model $page.MapAt
    if ($null -eq $free) { return }
    Set-DhcpMapAt $free
    Send-DhcpAnswerEvent $page.Root.FindName('dhcp_map_text')
}

function Select-DhcpMapAnswer {
    # The square of the address answered (Answer) chosen and brought into view, once (MapAnswered), when the map is drawn and
    # not being read again: the user's own choice is left alone from then on. SelectAddress stays as it is: its row is
    # selected when Baux or Réservations shows.
    $page = $script:DhcpPage
    if ($page.MapAnswered -or $page.Refreshing.ContainsKey($page.AnswerScope) -or -not (Test-DhcpMapDrawn)) { return }
    $page.MapAnswered = $true
    Set-DhcpMapAt (ConvertTo-DhcpAddressNumber $page.Answer) -Focus:(Test-DhcpMapKeys)
}

function Set-DhcpMapResultFocus($Box) {
    # The keys go from the search box to the squares, as they go to a grid's rows (Set-ResultFocus): not when the user has
    # gone elsewhere while the reads ran, nor while there's no map.
    $list = $script:DhcpPage.Root.FindName('dhcp_map_cells')
    if (-not $list.Items.Count -or -not $list.IsVisible -or -not [System.Windows.Window]::GetWindow($list).IsActive) { return }
    $focus = [System.Windows.Input.Keyboard]::FocusedElement
    if ($focus -and $focus -isnot [System.Windows.Window] -and $focus -ne $Box -and -not $list.IsKeyboardFocusWithin) { return }
    Set-DhcpMapFocus
}

function Test-DhcpMapDrawn {
    # Whether there's a map to show, in Addresses.
    $map = $script:DhcpPage.Map
    [bool]($map -and $map.Items)
}

function Get-DhcpMapItem($Number) {
    # The square of an address (a number) in the map drawn, or nothing: there's no map, it doesn't have that address, or
    # no number is given.
    $map = $script:DhcpPage.Map
    if ($null -eq $Number -or -not (Test-DhcpMapDrawn) -or $Number -lt $map.First -or $Number -gt $map.Last) { return }
    $map.Items[$Number - $map.First]
}

function Get-DhcpMapWhy {
    # Why a scope read has no map: 'Reading' while its exclusions aren't in, 'TooLarge', 'Unreadable', or '' when it has one.
    $map = $script:DhcpPage.Map
    if ($map) { $map.Why } else { 'Reading' }
}

function Get-DhcpMapSquare($Map, [long]$First, [long]$Last) {
    # The squares from $First to $Last of a map (Get-DhcpAddressMap's): each one's Number, Address, State, Row (its lease or
    # reservation, $null without one) and Spoken, what a screen reader and the tooltip say of it, « 10.0.1.14, ORD-04,
    # Actif ». The words of the states without a lease are looked up once, not for each square.
    $words = @{ Reserved = Tr 'Réservation libre'; Excluded = Tr 'Exclue'; Outside = Tr 'Hors de la plage'; Free = Tr 'Libre' }
    $squares = [object[]]::new($Last - $First + 1)
    for ($number = $First; $number -le $Last; $number++) {
        $state = Get-DhcpAddressState $Map $number
        $row = $null
        if ($Map.Rows.ContainsKey($number)) { $row = $Map.Rows[$number] }
        $address = ConvertFrom-DhcpAddressNumber $number
        $spoken = $address
        if ($row -and $row.Name) { $spoken += ", $($row.Name)" }
        # A reservation's own « Libre » would say the address is: the word for its square says it's reserved.
        $word = if ($row -and $state -ne 'Reserved') { $row.StateText } else { $words[$state] }
        if ($word) { $spoken += ", $word" }
        $squares[$number - $First] = [pscustomobject]@{ Number = $number; Address = $address; State = $state; Row = $row; Spoken = $spoken }
    }
    , $squares
}

function Get-DhcpMapLabel([long]$First, [long]$Last) {
    # What's written at the left of the squares from $First to $Last: each /24 (Text, « 10.0.4.x ») beside its rows of 32,
    # whose Height it takes.
    for ($from = $First; $from -le $Last; $from = $to + 1) {
        $head = ($from -shr 8) -shl 8
        $to = [Math]::Min($Last, $head + 255)
        # A [double] said so: a whole division makes it a [decimal], which a Height doesn't take.
        [pscustomobject]@{ Text = (ConvertFrom-DhcpAddressNumber $head) -replace '0$', 'x'; Height = [double](22 * [Math]::Ceiling(($to - $from + 1) / 32)) }
    }
}

function Get-DhcpMapLegend([object[]]$Squares) {
    # The legend: the states the squares have, in the order of the table, a declined and an offered address as one, and a
    # state this version doesn't know as a lease, as it's drawn.
    $words = [ordered]@{
        Active = Tr 'Bail'; Expired = Tr 'Expiré'; ActiveReservation = Tr 'Réservation utilisée'; Reserved = Tr 'Réservation libre'
        Declined = Tr 'Refusée ou offerte'; Excluded = Tr 'Exclue'; Free = Tr 'Libre'; Outside = Tr 'Hors de la plage'
    }
    $seen = @{}
    foreach ($square in $Squares) {
        $state = if ($square.State -eq 'Offered') { 'Declined' } elseif ($words.Contains("$($square.State)")) { $square.State } else { 'Active' }
        $seen[$state] = $true
    }
    foreach ($state in $words.Keys) { if ($seen[$state]) { [pscustomobject]@{ State = $state; Text = $words[$state] } } }
}

function Set-DhcpMapContent([string]$Key) {
    # The map of the scope shown worked out from what was read, and given to its controls. $Key: what it's worked out for
    # (the scope, the /24, ReadVersion). A read that changes nothing of the scope shown keeps the squares, with the keys on
    # them. The square chosen stays so, whatever it says now.
    $page = $script:DhcpPage
    $root = $page.Root
    $model = Get-DhcpViewRow
    $scope = $model.Scope
    $read = $model.Read
    $old = $page.Map
    $known = $scope -and $scope.Active -and $read -and -not $read.Problem
    $excluded = if ($known) { Get-DhcpScopeExclusion $scope }
    $range = if ($scope) { "$($scope.ScopeId)|$($scope.Mask)|$($scope.StartRange)|$($scope.EndRange)" }
    # F5 reads the exclusions again once the rows are in: the map drawn stays until they are.
    if ($known -and -not $excluded -and $old -and $old.Items -and $old.ScopeKey -eq $page.Selected -and $page.Queue.Wanted.Contains("exclusion|$($page.Selected)")) {
        $old.Key = $Key
        return
    }
    if ($old -and $old.Items -and $excluded -and $old.ScopeKey -eq $page.Selected -and $old.Range -eq $range -and $old.Block -eq $page.MapBlock -and
        [object]::ReferenceEquals($old.Read, $read) -and [object]::ReferenceEquals($old.Excluded, $excluded)) {
        $old.Key = $Key
        return
    }
    $map = @{ Key = $Key; Why = 'Reading'; ScopeKey = "$($page.Selected)"; Block = $page.MapBlock; Range = $range; Read = $read; Excluded = $excluded
              Model = $null; Items = $null; First = [long]0; Last = [long]0; Others = $null }
    if ($excluded) {
        # Exclusions that couldn't be read are none: the text above says so.
        $map.Model = Get-DhcpAddressMap $scope $read @(if (-not $excluded.Problem) { $excluded.Exclusions })
        $map.Why = 'Unreadable'
        if ($map.Model) {
            $view = Get-DhcpMapView $map.Model $page.MapBlock
            $map.Why = 'TooLarge'
            if ($view.Kind -eq 'Cells') {
                $map.Why = ''
                $map.First = $view.First
                $map.Last = $view.Last
                $map.Items = Get-DhcpMapSquare $map.Model $view.First $view.Last
            }
        }
    }
    $page.Map = $map
    $list = $root.FindName('dhcp_map_cells')
    $hadKeys = Test-DhcpMapKeys
    # New squares lose the selection, which takes the choice with it: given back.
    $at = $page.MapAt
    $list.ItemsSource = $map.Items
    $root.FindName('dhcp_map_labels').ItemsSource = @(if ($map.Items) { Get-DhcpMapLabel $map.First $map.Last })
    $root.FindName('dhcp_map_legend').ItemsSource = @(if ($map.Items) { Get-DhcpMapLegend $map.Items })
    $page.MapAt = $at
    if ($map.Items -and $null -ne $at) {
        if (Get-DhcpMapItem $at) { Set-DhcpMapAt $at -Focus:$hadKeys }
        else { $page.MapAt = $null }
    }
    elseif ($hadKeys -and $map.Items) { Set-DhcpMapFocus }
}

function Update-DhcpMap {
    # The map of the scope shown, in Addresses: worked out once for a scope and what was read of it (Set-DhcpMapContent),
    # never for a key, a selection nor the clock, as a scope can have 65,000 leases.
    $page = $script:DhcpPage
    $panel = $page.Root.FindName('dhcp_map')
    if ($page.Mode -ne 'Addresses') { $panel.Visibility = 'Collapsed'; return }
    $key = "$($page.Selected)|$($page.MapBlock)|$($page.ReadVersion)"
    if (-not $page.Map -or $page.Map.Key -cne $key) { Set-DhcpMapContent $key }
    $panel.Visibility = ConvertTo-Visibility (Test-DhcpMapDrawn)
    Update-DhcpMapText
    Update-DhcpAction
}

function Get-DhcpMapSaid($Item, [datetime]$Now) {
    # A square in words, as the card says an address answered (Get-DhcpAnswerText): « 10.0.1.14 : ORD-04 · Actif · … ». A
    # free or excluded one names the other scopes that have that subnet, as it may be taken there.
    $page = $script:DhcpPage
    $scope = Get-DhcpSelectedScope
    $state = $Item.State
    if ($state -eq 'Outside') {
        $edge = Get-DhcpSubnetEdge $scope $Item.Address
        if ($edge) { $state = $edge }
    }
    $others = @()
    if ($state -in 'Free', 'Excluded', 'Outside') {
        # The scopes that share the subnet are looked for once for what was read: there can be a thousand scopes.
        if (-not $page.Map.Others -or $page.Map.Others.Version -ne $page.ReadVersion) {
            $shared = @(foreach ($group in Get-DhcpAddedGroup $page.Groups $page.Added) {
                    foreach ($other in $group.Scopes) {
                        if ((Get-DhcpScopeKey $other) -ne $page.Selected -and ((Test-DhcpInScope $other $scope.ScopeId) -or (Test-DhcpInScope $scope $other.ScopeId))) { $other }
                    }
                })
            $page.Map.Others = @{ Version = $page.ReadVersion; Scopes = $shared }
        }
        $others = @(foreach ($other in $page.Map.Others.Scopes) { if (Test-DhcpInScope $other $Item.Address) { (Tr '{0}, sur {1}') -f $other.Name, (Get-DhcpDistinctName $other.Server $page.Servers) } })
    }
    $read = $page.Map.Read
    $from = if ($read.PSObject.Properties['From']) { $read.From } else { $read.Server }
    $words = Get-DhcpAnswerText $Item.Address $state $Item.Row $scope (Get-DhcpDistinctName $from $page.Servers) '' $others $Now
    "$($words.Title) · $($words.Detail)"
}

function Update-DhcpMapText([datetime]$Now = [datetime]::Now) {
    # The line above the squares and its button: the square chosen, else the longest free stretch, or why it can't be told
    # (exclusions not read). Two lines at most, the whole text in the tooltip.
    $page = $script:DhcpPage
    if ($page.Mode -ne 'Addresses' -or -not (Test-DhcpMapDrawn)) { return }
    $root = $page.Root
    $model = $page.Map.Model
    $item = Get-DhcpMapItem $page.MapAt
    $text = if ($item) { Get-DhcpMapSaid $item $Now }
            elseif ($page.Map.Excluded.Problem) { (Tr 'Exclusions non lues : {0}. Une adresse libre ici peut être exclue.') -f $page.Map.Excluded.Problem }
            elseif ($model.LongestCount) {
                (Tr 'Plus longue plage libre : {0} – {1} ({2})') -f (ConvertFrom-DhcpAddressNumber $model.LongestStart),
                    (ConvertFrom-DhcpAddressNumber ($model.LongestStart + $model.LongestCount - 1)), $model.LongestCount.ToString('N0', (Get-TextCulture))
            }
            else { Tr 'Aucune adresse libre' }
    $box = $root.FindName('dhcp_map_text')
    $box.Text = $text
    $box.ToolTip = $text
    $box.MaxHeight = 2 * [Math]::Ceiling($box.FontSize * $box.FontFamily.LineSpacing) + 1
    $button = $root.FindName('dhcp_map_free')
    $button.Content = if ($item) { Tr 'Adresse libre suivante' } else { Tr 'Première adresse libre' }
    $button.IsEnabled = $null -ne $model.FirstFree
}

function Test-DhcpMapKeys {
    # Whether the map has the keys, which the tests can't give it.
    $script:DhcpPage.Root.FindName('dhcp_map_cells').IsKeyboardFocusWithin
}

function Set-DhcpMapFocus {
    # The keys on the square chosen, or on the first one when none is: the list itself has nowhere to go from. A square not
    # drawn yet is laid out first.
    $list = $script:DhcpPage.Root.FindName('dhcp_map_cells')
    $index = [Math]::Max(0, $list.SelectedIndex)
    $list.UpdateLayout()
    $square = $list.ItemContainerGenerator.ContainerFromIndex($index)
    $null = if ($square) { $square.Focus() } else { $list.Focus() }
}

function Set-DhcpMapAt([long]$Number, [switch]$Focus) {
    # The square of an address chosen and brought into view; with -Focus, the keys go to it. Nothing for one that isn't
    # drawn.
    $page = $script:DhcpPage
    if (-not (Get-DhcpMapItem $Number)) { return }
    $list = $page.Root.FindName('dhcp_map_cells')
    $page.MapAt = $Number
    $index = [int]($Number - $page.Map.First)
    if ($list.SelectedIndex -ne $index) { $list.SelectedIndex = $index }
    else { Update-DhcpMapText; Update-DhcpAction }
    $list.UpdateLayout()
    $square = $list.ItemContainerGenerator.ContainerFromIndex($index)
    if ($square) { $square.BringIntoView() }
    if ($Focus) { Set-DhcpMapFocus }
}

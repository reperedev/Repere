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

# A square of the map (Get-DhcpMapSquare says what each property is). A class, not a [pscustomobject], whose properties WPF
# reads through a slower way: a /22 has 1,024 squares, each with several bindings.
class DhcpMapSquare {
    [long]$Number
    [string]$Address
    [string]$State
    [object]$Row
    [string]$Spoken
}

function Get-DhcpAddressMap {
    # The map of a scope ($Scope, the rail's row) from its read ($Read: Leases and Reservations) and its exclusions (Start
    # and End, both numbers, as Read-DhcpExclusion gives them): Network and Last, the subnet's first and last addresses;
    # Start and End, the range's; Rows, the lease or, without one, the reservation of each address that has one, by number;
    # Exclusions; FirstFree, the range's first free address ($null when none is); Free, the first and last addresses of each
    # stretch of free ones, one after the other, in order; LongestStart and LongestCount, its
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
            # A lease read has its address as a number.
            if ($row -is $script:DhcpLeaseRowType -and $row.Number) { $rows[$row.Number] = $row; continue }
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
    $edges = [long[]]@(
        for ($i = 0; $i -le $count; $i++) {
            $stop = $end + 1
            if ($i -lt $count -and $from[$i] -lt $stop) { $stop = $from[$i] }
            $gap = $stop - $next
            if ($gap -gt 0) {
                if ($null -eq $free) { $free = $next }
                if ($gap -gt $longest) { $longest = $gap; $longestAt = $next }
                $next
                $stop - 1
            }
            if ($stop -gt $end) { break }
            if ($to[$i] -ge $next) { $next = $to[$i] + 1 }
        }
    )
    [pscustomobject]@{
        Network = $network -band $mask; Last = ($network -band $mask) + (4294967295L - $mask); Start = $start; End = $end
        Rows = $rows; Exclusions = @($Exclusions); FirstFree = $free; Free = $edges; LongestStart = $longestAt; LongestCount = $longest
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
    # $null when none is free. Free as Get-DhcpAddressState says it, but looked for among the stretches the map has (Free), not
    # address by address: in a full scope of 65,000, going over those taken held the window 0.5 s at each press.
    if ($null -eq $Map.FirstFree -or $null -eq $After) { return $Map.FirstFree }
    $next = [long]$After + 1
    $at = [Array]::BinarySearch($Map.Free, $next)
    # The first or the last of a stretch, or within one: after an odd number of the edges.
    if ($at -ge 0) { return $next }
    $at = -bnot $at
    if ($at % 2) { return $next }
    if ($at -lt $Map.Free.Length) { $Map.Free[$at] } else { $Map.FirstFree }
}

function Get-DhcpMapBlock($Map) {
    # The /24s that hold part of the subnet, in address order: Start and End (the /24's part of the subnet), Label
    # (« 10.0.4.x »), and Total and Taken, the addresses of the range in it and those of them that have a lease or a
    # reservation or are excluded, each counted once. Neither the rows nor the addresses are gone over: a /16 has 65,536.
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
    # The addresses that have a row, in order: between two of them there are as many as between their places.
    $numbers = [long[]]::new($Map.Rows.Count)
    $Map.Rows.Keys.CopyTo($numbers, 0)
    [Array]::Sort($numbers)
    for ($block = 0; $block -lt $count; $block++) {
        $first = ($head + $block) -shl 8
        $from = [Math]::Max($first, $low)
        $to = [Math]::Min($first + 255, $high)
        $used = Get-DhcpNumberCount $numbers $from $to
        for ($i = 0; $i -lt $excluded.Length; $i++) {
            # What's excluded of this /24, in place of the rows that lie in it.
            $since = [Math]::Max($excluded[$i], $from)
            $until = [Math]::Min($ends[$i], $to)
            if ($until -ge $since) { $used += $until - $since + 1 - (Get-DhcpNumberCount $numbers $since $until) }
        }
        [pscustomobject]@{
            Start = [Math]::Max($first, [long]$Map.Network); End = [Math]::Min($first + 255, [long]$Map.Last)
            Label = (ConvertFrom-DhcpAddressNumber $first) -replace '0$', 'x'
            Taken = [int]$used; Total = [int][Math]::Max(0L, $to - $from + 1)
        }
    }
}

function Get-DhcpNumberCount([long[]]$Numbers, [long]$From, [long]$To) {
    # How many of $Numbers, in order and each there once, go from $From to $To; 0 when $To is before $From.
    if ($To -lt $From) { return 0 }
    $first = [Array]::BinarySearch($Numbers, $From)
    if ($first -lt 0) { $first = -bnot $first }
    $next = [Array]::BinarySearch($Numbers, $To + 1)
    if ($next -lt 0) { $next = -bnot $next }
    $next - $first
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
# next free address, the squares with their /24 at their left, and the legend. A subnet over 1,024 addresses shows a tile per
# /24 first, with how full it is, and a tile opens its squares, with a button back to the tiles. A square is drawn by its
# State: the shapes differ too, not only the colors, which high contrast makes the same for several (a dot for a reservation
# in use, « ! » for a declined or offered address, a diagonal for an expired lease, a cross for an excluded address, a point
# for one outside the range). A state none of them names, a lease's that this version doesn't know, looks as a lease does.
$script:DhcpMapXaml = @'
<DockPanel x:Name="dhcp_map" Margin="12,10,4,10" Visibility="Collapsed">
  <DockPanel.Resources>
    <!-- What an address is, as a square. The state is bound once, as the Tag its triggers read: a binding for each of them
         made 1,024 squares slower to draw, and to draw again (Sync-DhcpMapSquare). -->
    <DataTemplate x:Key="Dhcp.Square">
      <Grid x:Name="Root" Margin="2" Tag="{Binding State}">
        <Border x:Name="Square" CornerRadius="3" BorderThickness="1" Background="{DynamicResource R.Accent}" BorderBrush="{DynamicResource R.Accent}"/>
        <Path x:Name="Mark" Visibility="Collapsed" StrokeStartLineCap="Round" StrokeEndLineCap="Round" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Grid>
      <DataTemplate.Triggers>
        <Trigger SourceName="Root" Property="Tag" Value="Expired">
          <Setter TargetName="Square" Property="Background" Value="Transparent"/>
          <Setter TargetName="Mark" Property="Data" Value="M0,1 L1,0"/>
          <Setter TargetName="Mark" Property="Stretch" Value="Fill"/>
          <Setter TargetName="Mark" Property="HorizontalAlignment" Value="Stretch"/>
          <Setter TargetName="Mark" Property="VerticalAlignment" Value="Stretch"/>
          <Setter TargetName="Mark" Property="Margin" Value="2"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Accent}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="1.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </Trigger>
        <Trigger SourceName="Root" Property="Tag" Value="ActiveReservation">
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.SuccessText}"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.SuccessText}"/>
          <Setter TargetName="Mark" Property="Data" Value="M3,3 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Surface}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="6"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </Trigger>
        <Trigger SourceName="Root" Property="Tag" Value="Reserved">
          <Setter TargetName="Square" Property="Background" Value="Transparent"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.SuccessText}"/>
          <Setter TargetName="Square" Property="BorderThickness" Value="2"/>
        </Trigger>
        <Trigger SourceName="Root" Property="Tag" Value="Declined">
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Mark" Property="Data" Value="M2,2 V7 M2,11 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Surface}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="2.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </Trigger>
        <Trigger SourceName="Root" Property="Tag" Value="Offered">
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.WarnText}"/>
          <Setter TargetName="Mark" Property="Data" Value="M2,2 V7 M2,11 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Surface}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="2.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </Trigger>
        <Trigger SourceName="Root" Property="Tag" Value="Excluded">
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
        </Trigger>
        <Trigger SourceName="Root" Property="Tag" Value="Free">
          <Setter TargetName="Square" Property="Background" Value="Transparent"/>
          <Setter TargetName="Square" Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/>
        </Trigger>
        <Trigger SourceName="Root" Property="Tag" Value="Outside">
          <!-- R.Control is the card's own color in the light themes, where the square would not show. -->
          <Setter TargetName="Square" Property="Background" Value="{DynamicResource R.ControlPressed}"/>
          <Setter TargetName="Square" Property="BorderThickness" Value="0"/>
          <Setter TargetName="Square" Property="Opacity" Value="0.6"/>
          <!-- Under Windows' high contrast that color is the card's too: the dot is what's left to see. -->
          <Setter TargetName="Mark" Property="Data" Value="M1,1 h0.01"/>
          <Setter TargetName="Mark" Property="Stroke" Value="{DynamicResource R.Faint}"/>
          <Setter TargetName="Mark" Property="StrokeThickness" Value="2.5"/>
          <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
        </Trigger>
      </DataTemplate.Triggers>
    </DataTemplate>
    <!-- A square of the map, as large as the window lets it be (Update-DhcpMapCell): an outline around the one chosen, which
         moves no other. -->
    <Style x:Key="Dhcp.Cell" TargetType="ListBoxItem">
      <Setter Property="Width" Value="{DynamicResource Dhcp.CellSize}"/><Setter Property="Height" Value="{DynamicResource Dhcp.CellSize}"/>
      <Setter Property="MinHeight" Value="0"/><Setter Property="MinWidth" Value="0"/>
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
    <!-- A tile of a /24: its address, and under it how full it is as a bar, as in the rail; « complet » once nothing is free
         in it, all of it excluded included, and neither when nothing of it is in the range. -->
    <DataTemplate x:Key="Dhcp.Tile">
      <StackPanel>
        <TextBlock x:Name="Label" Text="{Binding Label}" FontFamily="Consolas" FontSize="12"/>
        <Grid Height="16">
          <Border x:Name="Track" Height="6" CornerRadius="3" VerticalAlignment="Center" ClipToBounds="True" Background="{DynamicResource R.Control}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="{Binding Fill}"/><ColumnDefinition Width="{Binding Rest}"/></Grid.ColumnDefinitions>
              <Border x:Name="Bar" Background="{DynamicResource R.Accent}"/>
            </Grid>
          </Border>
          <TextBlock x:Name="Complete" Text="complet" FontSize="11" VerticalAlignment="Center" Foreground="{DynamicResource R.DangerText}" Visibility="Collapsed"/>
        </Grid>
      </StackPanel>
      <DataTemplate.Triggers>
        <DataTrigger Binding="{Binding High}" Value="True"><Setter TargetName="Bar" Property="Background" Value="{DynamicResource R.DangerText}"/></DataTrigger>
        <DataTrigger Binding="{Binding Complete}" Value="True">
          <Setter TargetName="Track" Property="Visibility" Value="Collapsed"/>
          <Setter TargetName="Complete" Property="Visibility" Value="Visible"/>
        </DataTrigger>
        <DataTrigger Binding="{Binding Empty}" Value="True">
          <Setter TargetName="Track" Property="Visibility" Value="Collapsed"/>
          <Setter TargetName="Label" Property="Foreground" Value="{DynamicResource R.Faint}"/>
        </DataTrigger>
      </DataTemplate.Triggers>
    </DataTemplate>
    <!-- A tile: outlined as a square is when chosen or under the mouse, over its own thin edge, so that none moves. -->
    <Style x:Key="Dhcp.TileItem" TargetType="ListBoxItem">
      <Setter Property="MinHeight" Value="0"/><Setter Property="MinWidth" Value="0"/>
      <Setter Property="Padding" Value="0"/><Setter Property="Margin" Value="0"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Setter Property="ToolTip" Value="{Binding Spoken}"/>
      <Setter Property="AutomationProperties.Name" Value="{Binding Spoken}"/>
      <Setter Property="FocusVisualStyle" Value="{DynamicResource FocusRing}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Grid Margin="2" Background="Transparent">
              <Border x:Name="Edge" CornerRadius="6" BorderThickness="1" BorderBrush="{DynamicResource R.Border}"/>
              <!-- Beside the edge, not in it: only the edge fades for an empty /24, so its label stays readable. -->
              <ContentPresenter Margin="3,5"/>
              <Border x:Name="Chosen" CornerRadius="6" BorderThickness="2" BorderBrush="Transparent" IsHitTestVisible="False"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Chosen" Property="BorderBrush" Value="{DynamicResource R.Muted}"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="Chosen" Property="BorderBrush" Value="{DynamicResource R.Text}"/></Trigger>
              <DataTrigger Binding="{Binding Empty}" Value="True"><Setter TargetName="Edge" Property="Opacity" Value="0.6"/></DataTrigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </DockPanel.Resources>

  <!-- The square chosen in words, or the longest free stretch (Update-DhcpMapText). -->
  <Grid DockPanel.Dock="Top" Margin="0,0,8,10">
    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <Button x:Name="dhcp_map_back" Height="{DynamicResource R.ControlHeight}" Margin="0,0,12,0" Content="Toutes les /24" Visibility="Collapsed"/>
    <TextBlock x:Name="dhcp_map_text" Grid.Column="1" TextWrapping="Wrap" TextTrimming="CharacterEllipsis" VerticalAlignment="Center" AutomationProperties.LiveSetting="Polite"/>
    <Button x:Name="dhcp_map_free" Grid.Column="2" Height="{DynamicResource R.ControlHeight}" Margin="12,0,0,0" Content="Première adresse libre"/>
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

  <Grid>
  <ScrollViewer x:Name="dhcp_map_scroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False">
    <Grid Margin="0,0,8,0">
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <!-- The /24 of each block of squares, beside its first row: eight rows of them for a whole one. -->
      <ItemsControl x:Name="dhcp_map_labels" Margin="0,0,8,0" Focusable="False">
        <ItemsControl.ItemTemplate>
          <DataTemplate>
            <Grid Height="{Binding Height}">
              <Border Height="{DynamicResource Dhcp.CellSize}" VerticalAlignment="Top">
                <TextBlock Text="{Binding Text}" VerticalAlignment="Center" FontFamily="Consolas" FontSize="12" Foreground="{DynamicResource R.Muted}"/>
              </Border>
            </Grid>
          </DataTemplate>
        </ItemsControl.ItemTemplate>
      </ItemsControl>
      <!-- A square per address, 32 a row. No scroll of its own: the one around it scrolls the labels with it. -->
      <ListBox x:Name="dhcp_map_cells" Grid.Column="1" SelectionMode="Single" Background="Transparent" BorderThickness="0" Padding="0"
               ItemTemplate="{StaticResource Dhcp.Square}" ItemContainerStyle="{StaticResource Dhcp.Cell}">
        <ListBox.ItemsPanel><ItemsPanelTemplate><UniformGrid Columns="32" HorizontalAlignment="Left" VerticalAlignment="Top"/></ItemsPanelTemplate></ListBox.ItemsPanel>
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
  <!-- The /24s of a subnet over 1,024 addresses, 8 a row, or 4 where the longest label wouldn't be whole (Update-DhcpMapColumn). -->
  <ScrollViewer x:Name="dhcp_map_blocks_scroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False" Visibility="Collapsed">
    <ListBox x:Name="dhcp_map_blocks" Margin="0,0,8,0" SelectionMode="Single" Background="Transparent" BorderThickness="0" Padding="0"
             ItemTemplate="{StaticResource Dhcp.Tile}" ItemContainerStyle="{StaticResource Dhcp.TileItem}">
      <ListBox.ItemsPanel><ItemsPanelTemplate><UniformGrid Columns="{DynamicResource Dhcp.TileColumns}" VerticalAlignment="Top"/></ItemsPanelTemplate></ListBox.ItemsPanel>
      <ListBox.Template><ControlTemplate TargetType="ListBox"><ItemsPresenter/></ControlTemplate></ListBox.Template>
    </ListBox>
  </ScrollViewer>
  </Grid>
</DockPanel>
'@

function Initialize-DhcpMap($Root) {
    # Wires the map's controls, once the page is built.
    $list = $Root.FindName('dhcp_map_cells')
    [System.Windows.Automation.AutomationProperties]::SetName($list, (Tr 'Adresses'))
    # Until the list is laid out, which gives its width.
    $Root.FindName('dhcp_map').Resources['Dhcp.CellSize'] = 22.0
    $list.Add_SizeChanged({ Update-DhcpMapCell })
    $list.Add_SelectionChanged({
        param($list)
        $page = $script:DhcpPage
        $number = if ($null -ne $list.SelectedItem) { $list.SelectedItem.Number }
        # One the page didn't choose (Set-DhcpMapAt gives MapAt first) is the user's, by a click or a screen reader: an
        # address searched that still waits for its read doesn't take it back.
        if ($null -ne $number -and $number -ne $page.MapAt) { $page.MapAnswered = $true }
        $page.MapAt = $number
        Update-DhcpMapText
        Update-DhcpAction
    })
    $list.Add_GotKeyboardFocus({ $script:DhcpPage.MapFocused = $true })
    $list.Add_PreviewKeyDown({ Invoke-DhcpMapKey $args[1] })
    $list.Add_PreviewMouseLeftButtonDown({ if ($args[1].ClickCount -eq 1) { $script:DhcpPage.MapTileClicked = $false } })
    # A double-click on a square opens its computer (one between two squares has none behind it). Not the second click of
    # a double-click on a tile, which the squares get once the tile's first click has opened its /24.
    $list.Add_MouseDoubleClick({
        if ($script:DhcpPage.MapTileClicked) { return }
        $context = $args[1].OriginalSource.DataContext
        if ($context -and $context.PSObject.Properties['Spoken']) { Open-DhcpComputer }
    })
    $tiles = $Root.FindName('dhcp_map_blocks')
    [System.Windows.Automation.AutomationProperties]::SetName($tiles, (Tr 'Toutes les /24'))
    $tiles.Resources['Dhcp.TileColumns'] = 8
    $tiles.Add_SelectionChanged({
        param($tiles)
        $script:DhcpPage.MapTile = if ($null -ne $tiles.SelectedItem) { $tiles.SelectedItem.Number }
    })
    $tiles.Add_SizeChanged({ Update-DhcpMapColumn })
    $tiles.Add_PreviewKeyDown({ Invoke-DhcpMapTileKey $args[1] })
    # A click opens the tile it was pressed on, which the press has chosen: not one let go from elsewhere.
    $tiles.Add_PreviewMouseLeftButtonUp({
        param($tiles, $e)
        $tile = $e.OriginalSource.DataContext
        if ($tile -and [object]::ReferenceEquals($tile, $tiles.SelectedItem)) {
            $script:DhcpPage.MapTileClicked = $true
            Open-DhcpMapTile $tile
        }
    })
    $Root.FindName('dhcp_map_back').Add_Click({ Close-DhcpMapBlock })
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
    if (-not $page.Map -or -not $page.Map.Items) { return }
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
    $page.MapAnswered = $true
    Set-DhcpMapAt $to -Focus
}

function Invoke-DhcpMapTileKey($e) {
    # The tiles' keys: the arrows, Home and End from the tile with the keys, or the chosen one, staying in the list at its
    # edges (Get-DhcpMapTileStep); Entrée and Espace open it. Ctrl+C and the computer have nothing to do with a tile.
    $page = $script:DhcpPage
    if (-not $page.Map -or $page.Map.Items -or -not $page.Map.Tiles) { return }
    if ((Get-DhcpKeyModifier) -ne [System.Windows.Input.ModifierKeys]::None) { return }
    $list = $page.Root.FindName('dhcp_map_blocks')
    $at = $list.SelectedItem
    # Tab goes into the list without choosing: what has the keys is the tile they're on.
    $focus = [System.Windows.Input.Keyboard]::FocusedElement
    if ($list.IsKeyboardFocusWithin -and $focus -is [System.Windows.Controls.ListBoxItem]) { $at = $focus.DataContext }
    if ($e.Key -eq 'Enter' -or $e.Key -eq 'Space') {
        $e.Handled = $true
        if ($at) { Open-DhcpMapTile $at }
        return
    }
    $index = if ($at) { $list.Items.IndexOf($at) } else { -1 }
    $to = Get-DhcpMapTileStep $index $e.Key $list.Items.Count $list.Resources['Dhcp.TileColumns']
    if ($null -eq $to) { return }
    $e.Handled = $true
    $list.SelectedIndex = $to
    Set-DhcpMapFocus
}

function Get-DhcpMapTileStep([int]$Index, [System.Windows.Input.Key]$Key, [int]$Count, [int]$Columns) {
    # The index of the tile a key goes to from the one at $Index (-1: none yet), in $Count tiles of $Columns a row: ← and →
    # to the one before or after, ↑ and ↓ a row up or down (no move where there's none), Home and End to the ends. With
    # none yet, to the first one, or the last for ←, ↑ and End. $null for any other key, which the tiles leave alone.
    if ($Key -eq 'Home') { return 0 }
    if ($Key -eq 'End') { return $Count - 1 }
    $step = 0
    if ($Key -eq 'Left') { $step = -1 }
    elseif ($Key -eq 'Right') { $step = 1 }
    elseif ($Key -eq 'Up') { $step = -$Columns }
    elseif ($Key -eq 'Down') { $step = $Columns }
    if (-not $step) { return $null }
    if ($Index -lt 0) { return $(if ($step -lt 0) { $Count - 1 } else { 0 }) }
    if ($Index + $step -lt 0 -or $Index + $step -ge $Count) { $Index } else { $Index + $step }
}

function Open-DhcpMapBlock([long]$Number) {
    # The squares of the /24 of an address drawn in place of the tiles, or of another /24's, with none chosen.
    $page = $script:DhcpPage
    $page.MapBlock = ($Number -shr 8) -shl 8
    $page.MapAt = $null
    Update-DhcpMap
}

function Open-DhcpMapTile($Tile) {
    # A tile chosen by a click or a key: its squares, with the keys on the first one.
    $script:DhcpPage.MapAnswered = $true
    Open-DhcpMapBlock $Tile.Number
    Set-DhcpMapFocus
}

function Close-DhcpMapBlock {
    # « Toutes les /24 » or Échap: back to the tiles, with the one of the /24 that was open chosen, in sight and with the
    # keys. No square is chosen anymore.
    $page = $script:DhcpPage
    if (-not (Test-DhcpMapOpen)) { return }
    $page.MapAnswered = $true
    $page.MapTile = $page.MapBlock
    $page.MapBlock = $null
    $page.MapAt = $null
    Update-DhcpMap
    Set-DhcpMapFocus
}

function Select-DhcpMapFree {
    # The button above the squares: the first free address, then each time the next one after the square chosen, round to
    # the start of the range (Get-DhcpNextFree), its /24 opened when it's another. With none chosen in an open /24, the
    # first one from its start on. The keys stay on the button, so a screen reader is told the line above.
    $page = $script:DhcpPage
    if (-not (Test-DhcpMapDrawn)) { return }
    $after = $page.MapAt
    if ($null -eq $after -and (Test-DhcpMapOpen)) { $after = $page.Map.First - 1 }
    $free = Get-DhcpNextFree $page.Map.Model $after
    if ($null -eq $free) { return }
    $page.MapAnswered = $true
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
    # The keys go from the search box to the squares, or the tiles, as they go to a grid's rows (Set-ResultFocus): not when
    # the user has gone elsewhere while the reads ran, nor while there's no map.
    $list = Get-DhcpMapList
    if (-not $list.Items.Count -or -not $list.IsVisible -or -not [System.Windows.Window]::GetWindow($list).IsActive) { return }
    $focus = [System.Windows.Input.Keyboard]::FocusedElement
    if ($focus -and $focus -isnot [System.Windows.Window] -and $focus -ne $Box -and -not $list.IsKeyboardFocusWithin) { return }
    Set-DhcpMapFocus
}

function Test-DhcpMapDrawn {
    # Whether there's a map to show, in Addresses: squares, or the tiles of its /24s.
    $map = $script:DhcpPage.Map
    [bool]($map -and ($map.Items -or $map.Tiles))
}

function Get-DhcpMapItem($Number) {
    # The square of an address (a number) in the map drawn, or nothing: there's no map, it doesn't have that address, or
    # no number is given.
    $map = $script:DhcpPage.Map
    if ($null -eq $Number -or -not $map -or -not $map.Items -or $Number -lt $map.First -or $Number -gt $map.Last) { return }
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
    $count = $Last - $First + 1
    # The states as Get-DhcpAddressState gives them, laid by stretch rather than asked of it for each square.
    $states = [string[]]::new($count)
    [Array]::Fill($states, 'Outside')
    $from = [Math]::Max($First, $Map.Start) - $First
    $to = [Math]::Min($Last, $Map.End) - $First
    if ($to -ge $from) { [Array]::Fill($states, 'Free', [int]$from, [int]($to - $from + 1)) }
    foreach ($each in $Map.Exclusions) {
        $low = [Math]::Max($from, $each.Start - $First)
        $high = [Math]::Min($to, $each.End - $First)
        if ($high -ge $low) { [Array]::Fill($states, 'Excluded', [int]$low, [int]($high - $low + 1)) }
    }
    $squares = [object[]]::new($count)
    for ($i = 0; $i -lt $count; $i++) {
        $number = $First + $i
        # The first three parts of the address change with the /24 only.
        if (-not $i -or -not ($number -band 255)) { $prefix = (ConvertFrom-DhcpAddressNumber $number) -replace '\d+$' }
        $address = "$prefix$($number -band 255)"
        $state = $states[$i]
        $row = $null
        if ($Map.Rows.ContainsKey($number)) {
            $row = $Map.Rows[$number]
            $state = if ($row.PSObject.Properties['State']) { $row.State } else { 'Reserved' }
        }
        $spoken = $address
        if ($row -and $row.Name) { $spoken += ", $($row.Name)" }
        # A reservation's own « Libre » would say the address is: the word for its square says it's reserved.
        $word = if ($row -and $state -ne 'Reserved') { $row.StateText } else { $words[$state] }
        if ($word) { $spoken += ", $word" }
        $squares[$i] = [DhcpMapSquare]@{ Number = $number; Address = $address; State = $state; Row = $row; Spoken = $spoken }
    }
    , $squares
}

function Get-DhcpMapPointed($List) {
    # The square under the mouse, or nothing, which the tests can't give it.
    $over = [System.Windows.Input.Mouse]::DirectlyOver
    if ($List.IsMouseOver -and $over -is [System.Windows.FrameworkElement] -and $over.DataContext -is [DhcpMapSquare]) { $over.DataContext }
}

function Sync-DhcpMapSquare($List, [object[]]$Drawn, [object[]]$Squares) {
    # The squares drawn ($Drawn, $List's) made to say what new ones ($Squares) do, each in its place: a container takes far
    # longer to make than to change. A square is a plain object, which doesn't tell the list it changed: what's bound to it
    # is read again, for those that say something else only.
    # $false, with nothing changed, when new ones have to be drawn: there aren't as many, or the one under the mouse would
    # change, whose tooltip may be open and only goes away with it.
    if (-not $Drawn -or $Drawn.Count -ne $Squares.Count) { return $false }
    $pointed = Get-DhcpMapPointed $List
    if ($pointed) {
        $i = [Array]::IndexOf($Drawn, $pointed)
        if ($i -ge 0 -and $pointed.Spoken -cne $Squares[$i].Spoken) { return $false }
    }
    $words = [System.Windows.FrameworkElement]::ToolTipProperty, [System.Windows.Automation.AutomationProperties]::NameProperty
    for ($i = 0; $i -lt $Squares.Count; $i++) {
        $square = $Drawn[$i]
        $new = $Squares[$i]
        $square.Row = $new.Row
        $other = $square.State -cne $new.State
        # Spoken starts with the address: the same one is the same square.
        if (-not $other -and $square.Spoken -ceq $new.Spoken) { continue }
        $square.Number = $new.Number
        $square.Address = $new.Address
        $square.State = $new.State
        $square.Spoken = $new.Spoken
        # None until the list is laid out: it's then made from what the square says.
        $container = $List.ItemContainerGenerator.ContainerFromIndex($i)
        if (-not $container) { continue }
        foreach ($property in $words) {
            $binding = [System.Windows.Data.BindingOperations]::GetBindingExpression($container, $property)
            if ($binding) { $binding.UpdateTarget() }
        }
        if ($other) { Update-DhcpMapState $container }
    }
    $true
}

function Update-DhcpMapState($Container) {
    # A square's state read again by its template (Dhcp.Square): the Tag of its Root, which is under the container's grid and
    # ContentPresenter. Nothing before they're made.
    $element = $Container
    foreach ($level in 1..3) {
        if (-not [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($element)) { return }
        $element = [System.Windows.Media.VisualTreeHelper]::GetChild($element, 0)
    }
    $binding = [System.Windows.Data.BindingOperations]::GetBindingExpression($element, [System.Windows.FrameworkElement]::TagProperty)
    if ($binding) { $binding.UpdateTarget() }
}

function Get-DhcpMapTile($Map) {
    # The tiles of a subnet's /24s (Get-DhcpMapBlock): each one's Number (its first address), Label, Taken, Total, Fill and
    # Rest (the two parts of its bar), High (90 % or more, as in the rail), Complete (nothing free), Empty (nothing of it in
    # the range) and Spoken, what a screen reader and the tooltip say of it. The words are looked up once, not for each tile.
    $culture = Get-TextCulture
    $one = Tr '{0}, 1 adresse prise sur {1}'
    $many = Tr '{0}, {1} adresses prises sur {2}'
    $none = Tr 'Aucune adresse libre'
    $tiles = @(foreach ($block in Get-DhcpMapBlock $Map) {
            $taken, $total = $block.Taken, $block.Total
            $spoken = if (-not $total) { "$($block.Label), $none" }
                      elseif ($taken -eq 1) { $one -f $block.Label, $total.ToString('N0', $culture) }
                      else { $many -f $block.Label, $taken.ToString('N0', $culture), $total.ToString('N0', $culture) }
            $share = if ($total) { $taken / $total } else { 0.0 }
            [pscustomobject]@{
                Number = [long]$block.Start; Label = $block.Label; Taken = $taken; Total = $total
                Fill = [System.Windows.GridLength]::new([Math]::Max(0.0001, $share), 'Star')
                Rest = [System.Windows.GridLength]::new([Math]::Max(0.0001, 1 - $share), 'Star')
                High = [bool]$total -and 100 * $taken -ge $script:DhcpFullPercent * $total
                Complete = [bool]$total -and $taken -ge $total; Empty = -not $total; Spoken = $spoken
            }
        })
    , $tiles
}

function Test-DhcpMapTile([object[]]$Drawn, [object[]]$Tiles) {
    # Whether the tiles drawn say what new ones ($Tiles) do: Spoken has all a tile shows, its /24 and both its figures.
    if (-not $Drawn -or $Drawn.Count -ne $Tiles.Count) { return $false }
    for ($i = 0; $i -lt $Tiles.Count; $i++) { if ($Drawn[$i].Spoken -cne $Tiles[$i].Spoken) { return $false } }
    $true
}

function Get-DhcpMapColumn([double]$Width, [double]$Label) {
    # How many tiles a row of $Width takes: 8, or 4 where a label $Label wide wouldn't be whole in an eighth of it, with the
    # 10 px a tile has around its text (its margins, edge and padding).
    if ($Width / 8 -ge $Label + 10) { 8 } else { 4 }
}

function Update-DhcpMapColumn {
    # The tiles 8 or 4 a row (Get-DhcpMapColumn), as wide as the longest label: worked out again when the list's width changes
    # and when it gets other tiles.
    $list = $script:DhcpPage.Root.FindName('dhcp_map_blocks')
    if ($list.ActualWidth -le 0 -or -not $list.Items.Count) { return }
    $longest = ''
    foreach ($tile in $list.Items) { if ($tile.Label.Length -gt $longest.Length) { $longest = $tile.Label } }
    # Digits are all as wide in Consolas: the longest text is the widest.
    $probe = [System.Windows.Controls.TextBlock]@{ Text = $longest; FontFamily = 'Consolas'; FontSize = 12 }
    $probe.Measure([System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
    $columns = Get-DhcpMapColumn $list.ActualWidth $probe.DesiredSize.Width
    if ($list.Resources['Dhcp.TileColumns'] -ne $columns) { $list.Resources['Dhcp.TileColumns'] = $columns }
}

function Get-DhcpMapCell([double]$Width) {
    # The side of a square, 32 of them in a row of $Width: whole pixels, so that all are the same, and 32 at most, past which
    # a larger one shows nothing more, and leaves less of a /22 in sight.
    [Math]::Clamp([Math]::Floor($Width / 32), 1.0, 32.0)
}

function Update-DhcpMapCell {
    # The squares as large as the list's width lets them be (Get-DhcpMapCell), and the /24s' labels as high as their rows:
    # worked out again when that width changes, which the scroll bar doesn't do, as it lies over the list's margin.
    $page = $script:DhcpPage
    $list = $page.Root.FindName('dhcp_map_cells')
    if ($list.ActualWidth -le 0) { return }
    $sizes = $page.Root.FindName('dhcp_map').Resources
    $cell = Get-DhcpMapCell $list.ActualWidth
    if ($sizes['Dhcp.CellSize'] -eq $cell) { return }
    $sizes['Dhcp.CellSize'] = $cell
    if ($page.Map -and $page.Map.Items) { $page.Root.FindName('dhcp_map_labels').ItemsSource = @(Get-DhcpMapLabel $page.Map.First $page.Map.Last $cell) }
}

function Get-DhcpMapLabel([long]$First, [long]$Last, [double]$Cell) {
    # What's written at the left of the squares from $First to $Last, $Cell high: each /24 (Text, « 10.0.4.x ») beside its
    # rows of 32, whose Height it takes.
    for ($from = $First; $from -le $Last; $from = $to + 1) {
        $head = ($from -shr 8) -shl 8
        $to = [Math]::Min($Last, $head + 255)
        # A [double] said so: a whole division makes it a [decimal], which a Height doesn't take.
        [pscustomobject]@{ Text = (ConvertFrom-DhcpAddressNumber $head) -replace '0$', 'x'; Height = [double]($Cell * [Math]::Ceiling(($to - $from + 1) / 32)) }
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

function Get-DhcpMapKey {
    # What the map drawn was made for: the scope, the /24 opened and what was read.
    $page = $script:DhcpPage
    "$($page.Selected)|$($page.MapBlock)|$($page.ReadVersion)"
}

function Set-DhcpMapContent {
    # The map of the scope shown worked out from what was read, and given to its controls. The model (Get-DhcpAddressMap's)
    # and the tiles of its /24s are worked out once for a scope and what was read of it: opening a /24, or going back to the
    # tiles, only makes what's drawn. The squares there are changed rather than made again (Sync-DhcpMapSquare), so a read of
    # the scope shown leaves the keys on them. The square or the tile chosen stays so, whatever it says now.
    $page = $script:DhcpPage
    $root = $page.Root
    $view = Get-DhcpViewRow
    $scope = $view.Scope
    $read = $view.Read
    $old = $page.Map
    $known = $scope -and $scope.Active -and $read -and -not $read.Problem
    $excluded = if ($known) { Get-DhcpScopeExclusion $scope }
    $range = if ($scope) { "$($scope.ScopeId)|$($scope.Mask)|$($scope.StartRange)|$($scope.EndRange)" }
    # F5 reads the exclusions again once the rows are in: the map stays drawn from what it had until they are.
    if ($known -and -not $excluded -and $old -and $old.Model -and $old.ScopeKey -eq $page.Selected -and $page.Queue.Wanted.Contains("exclusion|$($page.Selected)")) {
        $read, $excluded, $range = $old.Read, $old.Excluded, $old.Range
    }
    $same = $old -and $old.Model -and $excluded -and $old.ScopeKey -eq $page.Selected -and $old.Range -eq $range -and
        [object]::ReferenceEquals($old.Read, $read) -and [object]::ReferenceEquals($old.Excluded, $excluded)
    if ($same -and $old.Block -eq $page.MapBlock) {
        $old.Key = Get-DhcpMapKey
        return
    }
    $map = @{ Key = ''; Why = 'Reading'; ScopeKey = "$($page.Selected)"; Block = $page.MapBlock; Range = $range; Read = $read; Excluded = $excluded
              Model = $null; Large = $false; Tiles = $null; Items = $null; First = [long]0; Last = [long]0; Others = $null }
    if ($excluded) {
        # Exclusions that couldn't be read are none: the text above says so.
        $map.Model = if ($same) { $old.Model } else { Get-DhcpAddressMap $scope $read @(if (-not $excluded.Problem) { $excluded.Exclusions }) }
        # A direct assignment: an « if » that gives the array would make another, and the list would take it for new tiles.
        if ($same) { $map.Tiles = $old.Tiles }
        $map.Why = 'Unreadable'
        if ($map.Model) {
            $drawn = Get-DhcpMapView $map.Model $page.MapBlock
            $map.Why = 'TooLarge'
            $map.Large = $map.Model.Last - $map.Model.Network -ge 1024
            if ($drawn.Kind -eq 'Cells') {
                $map.Why = ''
                $map.First = $drawn.First
                $map.Last = $drawn.Last
                $map.Items = Get-DhcpMapSquare $map.Model $drawn.First $drawn.Last
            }
            elseif ($drawn.Kind -eq 'Blocks') {
                $map.Why = ''
                # A /24 the scope no longer has: none is open, and no square is chosen.
                $page.MapBlock = $null
                $page.MapAt = $null
                $map.Block = $null
                if (-not $map.Tiles) {
                    $map.Tiles = Get-DhcpMapTile $map.Model
                    # F5 that counts what was there: the same tiles, which the list then doesn't draw again.
                    if ($old -and $old.ScopeKey -eq $map.ScopeKey -and (Test-DhcpMapTile $old.Tiles $map.Tiles)) { $map.Tiles = $old.Tiles }
                }
            }
        }
    }
    $map.Key = Get-DhcpMapKey
    $page.Map = $map
    $list = $root.FindName('dhcp_map_cells')
    $tiles = $root.FindName('dhcp_map_blocks')
    $hadKeys = Test-DhcpMapKeys
    # New squares and tiles lose the selection, which takes the choice with it: given back.
    $at = $page.MapAt
    $tile = $page.MapTile
    # Another scope's squares, or another /24's, keep nothing of these. Where the list last had the keys, Tab would bring
    # them back to: it then takes new squares, which forget it.
    $moved = -not $old -or $old.ScopeKey -ne $map.ScopeKey -or $old.Block -ne $map.Block
    if ($map.Items -and $old -and $old.Items -and -not ($moved -and $page.MapFocused)) {
        # Before the squares are other addresses: the one chosen would be taken for a choice of the user's.
        if ($null -ne $list.SelectedItem -and $list.SelectedItem.Number -ne $at) { $list.SelectedIndex = -1 }
        if (Sync-DhcpMapSquare $list $old.Items $map.Items) { $map.Items = $old.Items }
    }
    if (-not [object]::ReferenceEquals($list.ItemsSource, $map.Items)) {
        $list.ItemsSource = $map.Items
        $page.MapFocused = $false
    }
    # While a /24 is open the tiles stay as they were, hidden, for the way back.
    if ($map.Tiles) { if (-not [object]::ReferenceEquals($tiles.ItemsSource, $map.Tiles)) { $tiles.ItemsSource = $map.Tiles } }
    elseif (-not $same) { $tiles.ItemsSource = $null }
    $root.FindName('dhcp_map_labels').ItemsSource = @(if ($map.Items) { Get-DhcpMapLabel $map.First $map.Last $root.FindName('dhcp_map').Resources['Dhcp.CellSize'] })
    $root.FindName('dhcp_map_legend').ItemsSource = @(if ($map.Items) { Get-DhcpMapLegend $map.Items })
    $root.FindName('dhcp_map_scroll').Visibility = ConvertTo-Visibility ([bool]$map.Items)
    $root.FindName('dhcp_map_legend').Visibility = ConvertTo-Visibility ([bool]$map.Items)
    $root.FindName('dhcp_map_blocks_scroll').Visibility = ConvertTo-Visibility (-not $map.Items -and [bool]$map.Tiles)
    $root.FindName('dhcp_map_back').Visibility = ConvertTo-Visibility (Test-DhcpMapOpen)
    if ($moved) { $root.FindName('dhcp_map_scroll').ScrollToTop() }
    $page.MapAt = $at
    $page.MapTile = $tile
    if ($map.Items) {
        if ($null -ne $at) {
            if (Get-DhcpMapItem $at) { Set-DhcpMapAt $at -Focus:$hadKeys }
            else { $page.MapAt = $null }
        }
        elseif ($hadKeys) { Set-DhcpMapFocus }
    }
    elseif ($map.Tiles) {
        Update-DhcpMapColumn
        Select-DhcpMapTile $page.MapTile
        if ($hadKeys) { Set-DhcpMapFocus }
    }
}

function Update-DhcpMap {
    # The map of the scope shown, in Addresses: worked out once for a scope and what was read of it (Set-DhcpMapContent),
    # never for a key, a selection nor the clock, as a scope can have 65,000 leases. While there's none (Tout actualiser, a
    # read that failed), the keys it had wait on Adresses, and come back with it unless the user has gone elsewhere.
    $page = $script:DhcpPage
    $panel = $page.Root.FindName('dhcp_map')
    if ($page.Mode -ne 'Addresses') { $panel.Visibility = 'Collapsed'; $page.MapKeys = $false; return }
    $within = Test-DhcpMapWithin
    if (-not $page.Map -or $page.Map.Key -cne (Get-DhcpMapKey)) { Set-DhcpMapContent }
    $drawn = Test-DhcpMapDrawn
    if ($within -and -not $drawn) { $page.MapKeys = $true; Set-DhcpMapWaitFocus }
    $panel.Visibility = ConvertTo-Visibility $drawn
    if ($drawn -and $page.MapKeys) {
        $page.MapKeys = $false
        if (Test-DhcpMapWaitKeys) { Set-DhcpMapFocus }
    }
    Update-DhcpMapText
    Update-DhcpAction
}

function Get-DhcpMapSaid($Item, [datetime]$Now) {
    # A square in words, as the card says an address answered (Get-DhcpAnswerText): « 10.0.1.14 : ORD-04 · Actif · … ». A
    # free or excluded one names the other scopes that have that subnet, as it may be taken there. One that looks free while
    # the exclusions couldn't be read says so first: the line above the map no longer does once a square is chosen.
    $page = $script:DhcpPage
    # The view's, kept, not looked for among all the scopes again: this runs at each arrow key.
    $scope = (Get-DhcpViewRow).Scope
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
    $unsure = if ($state -eq 'Free' -and $page.Map.Excluded.Problem) { (Tr 'peut être exclue (exclusions non lues)') + ' · ' }
    "$($words.Title) · $unsure$($words.Detail)"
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

function Get-DhcpMapList {
    # The list drawn: the tiles of a subnet's /24s, or the squares.
    $map = $script:DhcpPage.Map
    $script:DhcpPage.Root.FindName($(if ($map -and $map.Tiles -and -not $map.Items) { 'dhcp_map_blocks' } else { 'dhcp_map_cells' }))
}

function Test-DhcpMapKeys {
    # Whether the squares or the tiles have the keys, which the tests can't give them.
    $root = $script:DhcpPage.Root
    $root.FindName('dhcp_map_cells').IsKeyboardFocusWithin -or $root.FindName('dhcp_map_blocks').IsKeyboardFocusWithin
}

function Test-DhcpMapWithin {
    # Whether the keys are anywhere in the map, its buttons included, which the tests can't give it.
    $script:DhcpPage.Root.FindName('dhcp_map').IsKeyboardFocusWithin
}

function Test-DhcpMapWaitKeys {
    # Whether the keys are on Adresses, where Set-DhcpMapWaitFocus puts them, which the tests can't give it.
    $script:DhcpPage.Root.FindName('dhcp_mode_addresses').IsKeyboardFocused
}

function Set-DhcpMapWaitFocus {
    # The keys on the Adresses choice, while there's no map to have them: a control that goes away leaves them nowhere.
    $null = $script:DhcpPage.Root.FindName('dhcp_mode_addresses').Focus()
}

function Set-DhcpMapFocus {
    # The keys on the square or the tile chosen, or on the first one when none is: the list itself has nowhere to go from.
    # One not drawn yet is laid out first.
    $list = Get-DhcpMapList
    $index = [Math]::Max(0, $list.SelectedIndex)
    $list.UpdateLayout()
    $item = $list.ItemContainerGenerator.ContainerFromIndex($index)
    $null = if ($item) { $item.Focus(); $item.BringIntoView() } else { $list.Focus() }
}

function Test-DhcpMapOpen {
    # Whether a /24 of a subnet shown as tiles is open.
    $map = $script:DhcpPage.Map
    [bool]($map -and $map.Large -and $map.Items)
}

function Select-DhcpMapTile($Number) {
    # The tile of the /24 that starts at $Number chosen and brought into view; none for $null or for one there isn't.
    $page = $script:DhcpPage
    $list = $page.Root.FindName('dhcp_map_blocks')
    if ($null -eq $Number) { $list.SelectedIndex = -1; return }
    $index = [int](($Number -shr 8) - ($page.Map.Model.Network -shr 8))
    if ($index -lt 0 -or $index -ge $list.Items.Count) { $page.MapTile = $null; return }
    $list.SelectedIndex = $index
    $list.UpdateLayout()
    $container = $list.ItemContainerGenerator.ContainerFromIndex($index)
    if ($container) { $container.BringIntoView() }
}

function Test-DhcpMapAddress($Number) {
    # Whether the map drawn has an address (a number): it has a square for it, or a tile of its /24.
    $map = $script:DhcpPage.Map
    $null -ne $Number -and (Test-DhcpMapDrawn) -and $Number -ge $map.Model.Network -and $Number -le $map.Model.Last
}

function Set-DhcpMapAt([long]$Number, [switch]$Focus) {
    # The square of an address chosen and brought into view, its /24 opened first when it isn't drawn; with -Focus, the
    # keys go to it. Nothing for an address the map doesn't have.
    $page = $script:DhcpPage
    if (-not (Test-DhcpMapAddress $Number)) { return }
    if (-not (Get-DhcpMapItem $Number)) { Open-DhcpMapBlock $Number }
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

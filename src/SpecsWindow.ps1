# The Caractéristiques window: a computer's hardware, Windows and network (PCSpecs.ps1), read in a background runspace
# and shown section by section as they arrive. When the computer can't be read and a site is set in Paramètres › SCCM,
# SCCM's inventory instead, under a banner that says so and how old it is. One window per computer; several can stay
# open side by side.

. "$PSScriptRoot\PCSpecs.ps1"

$script:SpecsCollectorPath = "$PSScriptRoot\PCSpecs.ps1"

# Each section's fields, by column. What's asked for most is at the top and on the left. Réseau and Processeur have
# three columns, for their long values to fit on a line.
$script:SpecsLayout = [ordered]@{
    General   = @(@('ComputerName', 'LoggedOnUser', 'LastBoot'), @('Manufacturer', 'Model', 'SerialNumber'), @('OSName', 'BuildNumber', 'OSType'), @('Bios', 'SKU'))
    Network   = @(@('IPAddress', 'VirtualIPAddress', 'DNS'), @('LinkType', 'Adapter', 'MAC'), @('FQDN', 'Domain'))
    Processor = @(@('Name', 'Vendor', 'Extra'), @('Cores', 'Architecture'), @('BaseClock', 'L3Cache'))
    Memory    = @(@('Total', 'Type'), @('Speed', 'Physical'), @('Maker', 'Part'))
    Disk      = @(, @(, 'Storage'))
    Monitor   = @(, @(, 'Count'))
    Battery   = @(@(, 'Capacity'), @(, 'PowerStatus'), @(, 'Health'), @(, 'Cycles'))
    Dock      = @(@('Status', 'Model'), @('Firmware', 'Driver'), @(, 'Devices'))
    Software  = @()
}

# The programs are a long list: closed at first.
$script:SpecsClosedAtFirst = @('Software')

# Logiciels' list, in pixels: its least height, a row's, its header's, and what its section has around it.
$script:SpecsSoftwareSizes = @{ Least = 320; Row = 30; Header = 40; Around = 137 }

# The window's finished XAML (Get-SpecsFinishedXaml). The language only changes when Repère restarts, and the colors are
# resources: only loading this file again resets it.
$script:SpecsFinishedXaml = $null

# The open windows, by computer (domain|DN), and the readings stopped, disposed once they end: a query stuck on an
# unreachable computer may only end on its own.
$script:SpecsWindows = @{}
$script:SpecsStopping = [System.Collections.Generic.List[object]]::new()

# In the reading's own runspace: the fake AD's module first, when it's used, so the collector reads its computers.
$script:SpecsJobScript = {
    param([string]$Collector, [string]$FakeModule, [string]$Target, $Queue, [string]$LanguageScript, [string]$Protocol, [hashtable]$Connection,
          [System.Threading.CancellationToken]$Cancel = [System.Threading.CancellationToken]::None)
    try {
        if ($Connection) { $Connection.Holder = 'Runspace' }
        if ($FakeModule) { Import-Module $FakeModule }
        . ([scriptblock]::Create($LanguageScript))
        # Its numbers (-f) in the language's conventions, not Windows's.
        [System.Threading.Thread]::CurrentThread.CurrentCulture = Get-TextCulture
        . $Collector
        Get-PCSpec -ComputerName $Target -SectionQueue $Queue -Protocol $Protocol -Connection $Connection -Cancel $Cancel
    }
    finally {
        # Get-PCSpec closes it, unless the reading stopped before it. Twice does no harm.
        if ($Connection -and $Connection.Session -is [System.IDisposable]) { $Connection.Session.Dispose() }
    }
}.ToString()

function ConvertTo-XamlText([string]$Text) {
    # Kept as it is in English: disk models and volume labels are data.
    ConvertTo-XamlValue $Text
}

function Get-SpecsFieldXaml([string]$Section, [string]$Field) {
    # A read-only text box, so that the value can be selected and copied.
    $label = ConvertTo-XamlText $script:SpecsSections[$Section].Fields[$Field]
    "<StackPanel Margin=`"0,0,18,14`"><TextBlock x:Name=`"label_$($Section)_$Field`" Style=`"{StaticResource Spec.Label}`" Text=`"$label`"/>" +
    "<TextBox x:Name=`"spec_$($Section)_$Field`" Style=`"{StaticResource Spec.Value}`" AutomationProperties.Name=`"$label`" Text=`"…`"/></StackPanel>"
}

function Get-SpecsSectionXaml([string]$Key) {
    $title = ConvertTo-XamlText $script:SpecsSections[$Key].Title
    $copyName = ConvertTo-XamlText ((Tr 'Copier la section {0}') -f $script:SpecsSections[$Key].Title)
    $columns = foreach ($column in $script:SpecsLayout[$Key]) {
        "<StackPanel>$(($column | ForEach-Object { Get-SpecsFieldXaml $Key $_ }) -join '')</StackPanel>"
    }
    $body = if ($Key -eq 'Disk') { "<StackPanel>$columns<StackPanel x:Name=`"disk_panel`" Margin=`"0,0,0,14`"/></StackPanel>" }
            elseif ($Key -eq 'Monitor') { "<StackPanel>$columns<StackPanel x:Name=`"monitor_panel`"/></StackPanel>" }
            elseif ($Key -eq 'Software') { $script:SpecsSoftwareXaml }
            else { "<UniformGrid Columns=`"$($script:SpecsLayout[$Key].Count)`">$($columns -join '')</UniformGrid>" }
    $closed = if ($Key -in $script:SpecsClosedAtFirst) { ' Visibility="Collapsed"' }
    @"
<Border x:Name="card_$Key" Style="{StaticResource Card}" Margin="0,0,0,12">
  <StackPanel>
    <Grid Margin="6">
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <Button x:Name="toggle_$Key" Style="{StaticResource Btn.Ghost}" HorizontalContentAlignment="Left" Padding="8,6" AutomationProperties.Name="$title">
        <StackPanel Orientation="Horizontal">
          <Border x:Name="chevron_$Key" RenderTransformOrigin="0.5,0.5" TextElement.Foreground="{DynamicResource R.Muted}"><Border.RenderTransform><RotateTransform/></Border.RenderTransform>{{icon:chevron:14}}</Border>
          <TextBlock Text="$title" FontSize="14" FontWeight="{DynamicResource R.FontWeightTitle}" Foreground="{DynamicResource R.AccentText}" Margin="10,0,0,0" VerticalAlignment="Center"/>
          <TextBlock x:Name="summary_$Key" Style="{StaticResource Txt.Muted}" FontWeight="{DynamicResource R.FontWeight}" Margin="14,0,0,0" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
        </StackPanel>
      </Button>
      <Button x:Name="copy_$Key" Grid.Column="1" Style="{StaticResource Btn.Mini}" VerticalAlignment="Center" ToolTip="Copier cette section" AutomationProperties.Name="$copyName">{{icon:copy:14}}</Button>
    </Grid>
    <Border x:Name="body_$Key" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,1,0,0" Padding="18,14,18,0"$closed>$body</Border>
  </StackPanel>
</Border>
"@
}

$script:SpecsSoftwareXaml = @'
<StackPanel Margin="0,0,0,14">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
    <Border Style="{StaticResource Field}" Height="34" Width="300">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:filter:14}}</Border>
        <TextBox x:Name="software_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Filtrer par nom, éditeur ou version" AutomationProperties.Name="Filtrer les logiciels"/>
      </Grid>
    </Border>
    <TextBlock x:Name="software_count" Grid.Column="1" Style="{StaticResource Txt.Muted}" Margin="14,0,0,0" VerticalAlignment="Center"/>
  </Grid>
  <Border BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="6" Margin="0,10,0,0">
    <DataGrid x:Name="software_grid" AutoGenerateColumns="False" IsReadOnly="True" CanUserSortColumns="True" CanUserResizeColumns="True"
              CanUserAddRows="False" CanUserDeleteRows="False" SelectionMode="Extended" SelectionUnit="FullRow" HeadersVisibility="Column"
              GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="{DynamicResource R.Border}" Background="Transparent" RowBackground="Transparent"
              Foreground="{DynamicResource R.Text}" BorderThickness="0" RowHeight="30" Margin="1" Height="320"
              RowStyle="{StaticResource Grid.Row}" CellStyle="{StaticResource Grid.Cell}" ColumnHeaderStyle="{StaticResource Grid.Header}">
      <DataGrid.Columns>
        <DataGridTextColumn Header="Nom" Binding="{Binding Name}" Width="*" MinWidth="200" ElementStyle="{StaticResource Grid.Text.Strong}"/>
        <DataGridTextColumn Header="Version" Binding="{Binding Version}" Width="130" ElementStyle="{StaticResource Grid.Text}"/>
        <DataGridTextColumn Header="Éditeur" Binding="{Binding Publisher}" Width="190" ElementStyle="{StaticResource Grid.Text}"/>
        <DataGridTextColumn Header="Installé le" Binding="{Binding InstallDateText}" SortMemberPath="InstallDate" Width="95" ElementStyle="{StaticResource Grid.Text}"/>
        <DataGridTextColumn Header="Pour" Binding="{Binding Scope}" Width="95" ElementStyle="{StaticResource Grid.Text}"/>
      </DataGrid.Columns>
    </DataGrid>
  </Border>
</StackPanel>
'@

function Get-SpecsWindowXaml {
    $sections = ($script:SpecsSections.Keys | ForEach-Object { Get-SpecsSectionXaml $_ }) -join "`n"
    @"
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Background="{DynamicResource R.Bg}" TextElement.Foreground="{DynamicResource R.Text}">
  <Border.Resources>
    <Style x:Key="Spec.Label" TargetType="TextBlock"><Setter Property="FontSize" Value="12"/><Setter Property="Foreground" Value="{DynamicResource R.Muted}"/></Style>
    <Style x:Key="Spec.Value" TargetType="TextBox" BasedOn="{StaticResource {x:Type TextBox}}">
      <Setter Property="IsReadOnly" Value="True"/><Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Padding" Value="0"/><Setter Property="MinHeight" Value="0"/><Setter Property="Margin" Value="-2,3,0,0"/>
      <Setter Property="TextWrapping" Value="Wrap"/><Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/><Setter Property="VerticalContentAlignment" Value="Top"/>
    </Style>
    <Style x:Key="Spec.Banner" TargetType="TextBox" BasedOn="{StaticResource Spec.Value}">
      <Setter Property="Margin" Value="0"/><Setter Property="FontWeight" Value="{DynamicResource R.FontWeight}"/>
      <!-- A long list scrolls in its banner rather than taking a small window's sections. -->
      <Setter Property="MaxHeight" Value="110"/><Setter Property="VerticalScrollBarVisibility" Value="Auto"/>
    </Style>
    <Style x:Key="Spec.Chip" TargetType="Border" BasedOn="{StaticResource Badge.Quiet}"><Setter Property="Margin" Value="8,0,0,0"/></Style>
    <Style x:Key="Spec.Chip.Accent" TargetType="Border" BasedOn="{StaticResource Badge}"><Setter Property="Margin" Value="8,0,0,0"/></Style>
    <Style x:Key="Spec.Link" TargetType="Button" BasedOn="{StaticResource Btn.Ghost}">
      <Setter Property="MinHeight" Value="0"/><Setter Property="Padding" Value="8,3"/><Setter Property="FontWeight" Value="{DynamicResource R.FontWeight}"/>
      <Setter Property="FontSize" Value="12"/><Setter Property="Foreground" Value="{DynamicResource R.Muted}"/>
    </Style>
  </Border.Resources>
  <DockPanel>

    <Border x:Name="title_bar" DockPanel.Dock="Top" Background="{DynamicResource R.Chrome}" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,0,0,1" Padding="16,10,0,10">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <!-- A DockPanel, not a horizontal StackPanel: the text gets the width left by the buttons, and trims to it. -->
        <DockPanel VerticalAlignment="Center">
          <Border DockPanel.Dock="Left" Width="38" Height="38" CornerRadius="8" Background="{DynamicResource R.Selection}" TextElement.Foreground="{DynamicResource R.AccentText}">
            <Grid HorizontalAlignment="Center" VerticalAlignment="Center">{{icon:cpu:20}}</Grid>
          </Border>
          <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
            <TextBlock x:Name="spec_title" FontSize="17" FontWeight="{DynamicResource R.FontWeightTitle}" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="spec_subtitle" Style="{StaticResource Txt.Muted}" FontSize="12" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
          </StackPanel>
        </DockPanel>
        <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0">
          <Button x:Name="spec_cancel" Margin="0,0,8,0" Visibility="Collapsed" Content="Annuler" ToolTip="Arrêter la lecture (Échap)"/>
          <Button x:Name="spec_refresh" AutomationProperties.Name="Actualiser" ToolTip="Lire de nouveau (F5)">
            <StackPanel Orientation="Horizontal">{{icon:refresh}}<TextBlock Text="Actualiser" Margin="8,0,0,0"/></StackPanel>
          </Button>
          <Button x:Name="spec_copy" AutomationProperties.Name="Copier" Margin="8,0,0,0" ToolTip="Copier le rapport (Ctrl+C)">
            <StackPanel Orientation="Horizontal">{{icon:copy}}<TextBlock Text="Copier" Margin="8,0,0,0"/></StackPanel>
          </Button>
          <Button x:Name="spec_export" AutomationProperties.Name="Exporter" Margin="8,0,0,0" ToolTip="Enregistrer en JSON et en texte dans Documents\PCSpecs">
            <StackPanel Orientation="Horizontal">{{icon:download}}<TextBlock Text="Exporter" Margin="8,0,0,0"/></StackPanel>
          </Button>
          <Button x:Name="spec_open_folder" AutomationProperties.Name="Ouvrir le dossier" Style="{StaticResource Btn.Ghost}" Margin="8,0,0,0" Visibility="Collapsed" ToolTip="Afficher le dernier export dans l'Explorateur">
            <StackPanel Orientation="Horizontal">{{icon:folder}}<TextBlock Text="Ouvrir le dossier" Margin="8,0,0,0"/></StackPanel>
          </Button>
        </StackPanel>
        <StackPanel x:Name="caption_buttons" Grid.Column="2" Orientation="Horizontal" Margin="12,-10,0,-10"/>
      </Grid>
    </Border>

    <Grid DockPanel.Dock="Top" Margin="16,10,16,8">
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <TextBlock x:Name="spec_status" Style="{StaticResource Txt.Muted}" FontSize="12" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
      <StackPanel x:Name="spec_toolbar" Grid.Column="1" Orientation="Horizontal">
        <Button x:Name="spec_expand_all" Style="{StaticResource Spec.Link}" Content="Tout développer"/>
        <Button x:Name="spec_collapse_all" Style="{StaticResource Spec.Link}" Content="Tout réduire"/>
      </StackPanel>
    </Grid>

    <Border x:Name="spec_source" DockPanel.Dock="Top" Visibility="Collapsed" BorderThickness="1" CornerRadius="8" Padding="14,10" Margin="16,0,16,10">
      <TextBox x:Name="spec_source_text" Style="{StaticResource Spec.Banner}"/>
    </Border>

    <!-- Under the sections, so that nothing being read moves when the reading ends, and always in sight while
         scrolling. -->
    <StackPanel DockPanel.Dock="Bottom" Margin="16,0,16,0">
      <Border x:Name="spec_error" Visibility="Collapsed" Background="{DynamicResource R.DangerBg}" BorderBrush="{DynamicResource R.DangerBorder}" BorderThickness="1" CornerRadius="8" Padding="14,10" Margin="0,0,0,12">
        <TextBox x:Name="spec_error_text" Style="{StaticResource Spec.Banner}" Foreground="{DynamicResource R.DangerText}"/>
      </Border>
      <Border x:Name="spec_alert" Visibility="Collapsed" Background="{DynamicResource R.WarnBg}" BorderBrush="{DynamicResource R.WarnBorder}" BorderThickness="1" CornerRadius="8" Padding="14,10" Margin="0,0,0,12">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel>
            <TextBlock x:Name="spec_alert_summary" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
            <TextBox x:Name="spec_alert_text" Style="{StaticResource Spec.Banner}"/>
            <WrapPanel x:Name="spec_alert_goto" Margin="-8,4,0,-4"/>
          </StackPanel>
          <Button x:Name="spec_alert_toggle" Grid.Column="1" Style="{StaticResource Spec.Link}" Margin="12,-4,-8,-4" VerticalAlignment="Top" Visibility="Collapsed"/>
        </Grid>
      </Border>
    </StackPanel>

    <ScrollViewer x:Name="spec_scroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
      <StackPanel Margin="16,0,16,16">
        <StackPanel x:Name="spec_empty" Visibility="Collapsed" HorizontalAlignment="Center" Margin="0,36,0,0">
          <Border HorizontalAlignment="Center" TextElement.Foreground="{DynamicResource R.Faint}">{{icon:cpu:32}}</Border>
          <TextBlock Text="Caractéristiques non lues" FontSize="15" FontWeight="{DynamicResource R.FontWeightTitle}" HorizontalAlignment="Center" Margin="0,10,0,0"/>
          <TextBlock x:Name="spec_empty_text" Style="{StaticResource Txt.Muted}" TextAlignment="Center" TextWrapping="Wrap" MaxWidth="520" Margin="0,6,0,0"/>
        </StackPanel>
        <StackPanel x:Name="spec_sections">
$sections
        </StackPanel>
      </StackPanel>
    </ScrollViewer>
  </DockPanel>
</Border>
"@
}

function Get-SpecsFinishedXaml {
    if (-not $script:SpecsFinishedXaml) { $script:SpecsFinishedXaml = Expand-Icon (Get-SpecsWindowXaml) }
    $script:SpecsFinishedXaml
}

function Get-SpecsState($Element) {
    [System.Windows.Window]::GetWindow($Element).Tag
}

function Set-SpecsLevel($Element, [string]$Level) {
    switch ($Level) {
        'crit' { $Element.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, 'R.DangerText') }
        'warn' { $Element.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, 'R.WarnText') }
        default { $Element.ClearValue([System.Windows.Controls.Control]::ForegroundProperty) }
    }
}

function Get-SpecsSummary([string]$Key, $Data, $Alerts) {
    if (-not $Data) { return Tr 'Non lue' }
    $notAvailable = Tr 'N/D'
    $join = { ($args | Where-Object { $_ -and $_ -ne $notAvailable }) -join ' · ' }
    $text = switch ($Key) {
        General   { & $join "$($Data.Manufacturer) $($Data.Model)".Replace($notAvailable, '').Trim() $(if ($Data.SerialNumber -and $Data.SerialNumber -ne $notAvailable) { (Tr 'série {0}') -f $Data.SerialNumber }) $Data.OSName }
        Network   { & $join (("$($Data.IPAddress)" -split "`n")[0]) $Data.LinkType }
        Processor { & $join $Data.Name ((Tr '{0} cœurs / threads') -f $Data.Cores) }
        Memory    { & $join $Data.Total $Data.Type }
        Disk      { & $join $(if ($Data.DiskCount -eq 1) { Tr '1 disque' } else { (Tr '{0} disques') -f $Data.DiskCount }) $Data.Storage }
        Battery   { if ($Data.Present) { & $join $Data.Capacity $(if ($null -ne $Data.HealthPercent) { (Tr 'santé {0} %') -f $Data.HealthPercent }) } else { Tr 'Aucune batterie' } }
        Monitor   { & $join $Data.Count (@($Data.Monitors | ForEach-Object Name) -join ', ') }
        Dock      { if ($Data.Connected) { & $join $Data.Status $Data.Model } else { $Data.Status } }
        Software  { $Data.Count }
    }
    if (Test-SpecsAlert $Key $Alerts) { $text = "⚠ $text" }
    $text
}

function Show-SpecsDisk($State, $Disk, $Alerts) {
    # Parsed on its own, before it's in the window: the window's styles are DynamicResource here.
    $panel = $State.Controls['disk_panel']
    $panel.Children.Clear()
    if (-not $Disk) { return }
    $levels = @{}
    foreach ($alert in @($Alerts | Where-Object { $_.Section -eq 'Disk' })) { $levels[$alert.Field] = $alert.Level }
    foreach ($drive in $Disk.Drives) {
        $chips = ''
        if ($drive.Tech -and $drive.Tech -ne (Tr 'N/D')) { $chips += "<Border Style=`"{DynamicResource Spec.Chip}`"><TextBlock Text=`"$(ConvertTo-XamlText $drive.Tech)`"/></Border>" }
        if ($drive.IsSystem) { $chips += "<Border Style=`"{DynamicResource Spec.Chip.Accent}`"><TextBlock Text=`"$(ConvertTo-XamlText (Tr 'Système'))`"/></Border>" }
        $rows = foreach ($volume in $drive.Volumes) {
            $level = $levels["Volume:$($volume.Drive)"]
            $fill = switch ($level) { 'crit' { 'R.DangerText' } 'warn' { 'R.WarnText' } default { 'R.Accent' } }
            $used = [Math]::Min([Math]::Max([int]$volume.UsedPercent, 0), 100)
            $name = if ($volume.Label) { "$($volume.Drive) $($volume.Label)" } else { $volume.Drive }
            $id = 'vol_' + ($volume.Drive -replace '[^A-Za-z0-9]', '')
            @"
<Grid Margin="0,10,0,0">
  <Grid.ColumnDefinitions><ColumnDefinition Width="130"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
  <TextBlock Text="$(ConvertTo-XamlText $name)" FontWeight="{DynamicResource R.FontWeightStrong}" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" ToolTip="$(ConvertTo-XamlText $name)"/>
  <Border Grid.Column="1" Height="8" CornerRadius="4" Background="{DynamicResource R.Input}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1" VerticalAlignment="Center">
    <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="$used*"/><ColumnDefinition Width="$(100 - $used)*"/></Grid.ColumnDefinitions>
      <Border CornerRadius="3" Background="{DynamicResource $fill}"/></Grid>
  </Border>
  <TextBox x:Name="$id" Grid.Column="2" Style="{DynamicResource Spec.Value}" Margin="14,0,0,0" VerticalAlignment="Center" Text="$(ConvertTo-XamlText $volume.Text)" AutomationProperties.Name="$(ConvertTo-XamlText $volume.Drive)"/>
</Grid>
"@
        }
        # SCCM doesn't say which volume is on which disk: they're listed apart.
        $apart = $drive.PSObject.Properties['VolumesApart'] -and $drive.VolumesApart
        if (-not $rows -and -not $apart) { $rows = "<TextBlock Style=`"{StaticResource Txt.Muted}`" Margin=`"0,8,0,0`" Text=`"$(ConvertTo-XamlText (Tr 'Aucun volume monté'))`"/>" }
        $size = if ($drive.SizeText) { "<TextBlock Style=`"{StaticResource Txt.Muted}`" Margin=`"8,0,0,0`" VerticalAlignment=`"Center`" Text=`"$(ConvertTo-XamlText $drive.SizeText)`"/>" }
        $xaml = @"
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Margin="0,0,0,14">
  <WrapPanel><TextBlock Text="$(ConvertTo-XamlText $drive.Model)" FontWeight="{DynamicResource R.FontWeightStrong}" VerticalAlignment="Center"/>$chips$size</WrapPanel>
  $($rows -join "`n")
</StackPanel>
"@
        $block = [System.Windows.Markup.XamlReader]::Parse($xaml)
        foreach ($volume in $drive.Volumes) {
            $id = 'vol_' + ($volume.Drive -replace '[^A-Za-z0-9]', '')
            $box = $block.FindName($id)
            if ($box) { Set-SpecsLevel $box $levels["Volume:$($volume.Drive)"] }
        }
        $panel.Children.Add($block) | Out-Null
    }
}

function Show-SpecsMonitor($State, $Section) {
    $panel = $State.Controls['monitor_panel']
    $panel.Children.Clear()
    if (-not $Section) { return }
    $fields = [ordered]@{ Size = Tr 'Taille'; Resolution = Tr 'Résolution native'; Serial = Tr 'Numéro de série'; Manufacturer = Tr 'Fabricant' }
    $number = 0
    foreach ($monitor in @($Section.Monitors)) {
        $number++
        $chips = ''
        if ($monitor.Connection) {
            $style = if ($monitor.Internal) { 'Spec.Chip.Accent' } else { 'Spec.Chip' }
            $chips = "<Border Style=`"{DynamicResource $style}`"><TextBlock Text=`"$(ConvertTo-XamlText $monitor.Connection)`"/></Border>"
        }
        $values = foreach ($field in $fields.GetEnumerator()) {
            $label = ConvertTo-XamlText $field.Value
            "<StackPanel Margin=`"0,0,18,0`"><TextBlock Style=`"{DynamicResource Spec.Label}`" Text=`"$label`"/>" +
            "<TextBox x:Name=`"mon_$($number)_$($field.Key)`" Style=`"{DynamicResource Spec.Value}`" AutomationProperties.Name=`"$label`" Text=`"$(ConvertTo-XamlText "$($monitor.($field.Key))")`"/></StackPanel>"
        }
        $xaml = @"
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Margin="0,0,0,14">
  <WrapPanel><TextBlock x:Name="mon_$($number)_Name" Text="$(ConvertTo-XamlText $monitor.Name)" FontWeight="{DynamicResource R.FontWeightStrong}" VerticalAlignment="Center"/>$chips</WrapPanel>
  <UniformGrid Columns="4" Margin="0,8,0,0">$($values -join '')</UniformGrid>
</StackPanel>
"@
        $panel.Children.Add([System.Windows.Markup.XamlReader]::Parse($xaml)) | Out-Null
    }
}

function Show-SpecsSoftware($State, $Software) {
    # What's typed in the filter box stays for the next reading, and applies now even if its delay isn't over. Assigned
    # directly: through an if's output, PowerShell would unroll the view into a plain list.
    $State.FilterTimer.Stop()
    $State.SoftwareFilter = Get-SpecsFilterText $State
    $State.Software = $null
    if ($Software) { $State.Software = [System.Windows.Data.CollectionViewSource]::GetDefaultView(@($Software.Programs)) }
    # Filtered before the grid has it.
    if ($State.Software) { Set-SpecsSoftwareFilter $State }
    $State.Controls['software_grid'].ItemsSource = $State.Software
    # Between two readings, it keeps its height.
    if ($State.Software) { Set-SpecsSoftwareHeight $State }
    Update-SpecsSoftwareCount $State
}

function Set-SpecsSoftwareHeight($State) {
    # As high as the window lets the whole section show, but no higher than its programs. All of them, not only those the
    # filter shows: the list would move while typing.
    $sizes = $script:SpecsSoftwareSizes
    $count = if ($State.Software) { @($State.Software.SourceCollection).Count } else { 0 }
    $needed = $sizes.Header + $count * $sizes.Row
    $room = $State.Controls['spec_scroll'].ActualHeight - $sizes.Around
    $State.Controls['software_grid'].Height = [Math]::Max($sizes.Least, [Math]::Min($needed, $room))
}

function Move-SpecsSoftwareWheel($Grid, $Wheel) {
    # At the list's end, the wheel moves the page: the list can fill the window, and would keep the wheel to itself.
    $list = $Grid.Template.FindName('DG_ScrollViewer', $Grid)
    if (-not $list) { return }
    $ended = if ($Wheel.Delta -gt 0) { $list.VerticalOffset -le 0 } else { $list.VerticalOffset -ge $list.ScrollableHeight }
    if (-not $ended) { return }
    $Wheel.Handled = $true
    $onPage = [System.Windows.Input.MouseWheelEventArgs]::new($Wheel.MouseDevice, $Wheel.Timestamp, $Wheel.Delta)
    $onPage.RoutedEvent = [System.Windows.UIElement]::MouseWheelEvent
    $Grid.Parent.RaiseEvent($onPage)
}

function Get-SpecsFilterText($State) {
    "$($State.Controls['software_filter'].Text)".Trim().ToLowerInvariant()
}

function Set-SpecsSoftwareFilter($State) {
    # Setting the filter refreshes the view.
    if (-not $State.SoftwareFilter) { $State.Software.Filter = $null; return }
    $State.Software.Filter = [Predicate[object]]{
        param($program)
        "$($program.Name) $($program.Publisher) $($program.Version)".ToLowerInvariant().Contains($State.SoftwareFilter)
    }.GetNewClosure()
}

function Update-SpecsSoftwareFilter($State) {
    # Once the typing pauses.
    $State.FilterTimer.Stop()
    if ($State.Closed) { return }
    $query = Get-SpecsFilterText $State
    if ($query -ceq $State.SoftwareFilter) { return }
    $State.SoftwareFilter = $query
    # Not read yet: Show-SpecsSoftware filters it, and the count stays « … ».
    if (-not $State.Software) { return }
    Set-SpecsSoftwareFilter $State
    Update-SpecsSoftwareCount $State
}

function Update-SpecsSoftwareCount($State) {
    $count = $State.Controls['software_count']
    if (-not $State.Software) { $count.Text = ''; return }
    $total = @($State.Software.SourceCollection).Count
    $shown = @($State.Software).Count
    $count.Text = if ($shown -ne $total) { (Tr '{0} sur {1}') -f $shown, $total } elseif ($total -eq 1) { Tr '1 logiciel' } else { (Tr '{0} logiciels') -f $total }
}

function Set-SpecsSection($State, [string]$Key, $Data, $Alerts) {
    # N/D when Windows didn't say, — when the section couldn't be read.
    foreach ($column in $script:SpecsLayout[$Key]) {
        foreach ($field in $column) {
            $box = $State.Controls["spec_$($Key)_$field"]
            $value = if ($Data) { "$($Data.$field)" }
            $box.Text = if (-not $Data) { '—' } elseif ($value) { $value } else { Tr 'N/D' }
            # A field only shown when it has a value stays before the reading, and when the section couldn't be read.
            if ($field -in $script:SpecsOptionalFields[$Key]) { $box.Parent.Visibility = ConvertTo-Visibility (-not $Data -or [bool]$value) }
            $level = $Alerts | Where-Object { $_.Section -eq $Key -and $_.Field -eq $field } | ForEach-Object Level | Select-Object -First 1
            Set-SpecsLevel $box $level
            if ($field -eq 'VirtualIPAddress') { $box.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, 'R.Muted') }
        }
    }
    if ($Key -eq 'Disk') { Show-SpecsDisk $State $Data $Alerts }
    if ($Key -eq 'Monitor') { Show-SpecsMonitor $State $Data }
    if ($Key -eq 'Software') { Show-SpecsSoftware $State $Data }
    $State.Summaries[$Key] = Get-SpecsSummary $Key $Data $Alerts
    Update-SpecsSectionHeader $State $Key
    # Général is read first: it says whether it's a laptop, which Batterie and Station d'accueil wait for.
    if ($Key -eq 'General') { $State.Mobile = if ($Data) { $Data.Mobile } else { $null } }
    $State.Read[$Key] = $Data
    Update-SpecsOptionalCard $State
    $State.Drawn[$Key] = @{ Data = $Data; Alert = Test-SpecsAlert $Key $Alerts }
}

function Test-SpecsAlert([string]$Key, $Alerts) {
    @($Alerts | Where-Object { $_.Section -eq $Key }).Count -gt 0
}

function Test-SpecsDrawn($State, [string]$Key, $Data, $Alerts) {
    # Whether the section already shows this data, as it arrived, with no alert to color or to take away.
    $drawn = $State.Drawn[$Key]
    $drawn -and [object]::ReferenceEquals($drawn.Data, $Data) -and -not $drawn.Alert -and -not (Test-SpecsAlert $Key $Alerts)
}

function Update-SpecsOptionalCard($State) {
    # Never from SCCM, whose inventory has neither.
    foreach ($key in 'Battery', 'Dock') {
        $shown = $State.Source -ne 'SCCM' -and (Test-PCSpecSectionShown $key $State.Read[$key] $State.Mobile $State.Read.ContainsKey($key))
        $State.Controls["card_$key"].Visibility = ConvertTo-Visibility $shown
    }
}

function Update-SpecsSectionHeader($State, [string]$Key) {
    # A section SCCM's inventory doesn't have (Missing) says so even open: its values alone are « — ».
    $expanded = $State.Expanded[$Key]
    $State.Controls["body_$Key"].Visibility = ConvertTo-Visibility $expanded
    $State.Controls["chevron_$Key"].RenderTransform.Angle = if ($expanded) { 0 } else { -90 }
    $summary = $State.Controls["summary_$Key"]
    $summary.Text = $State.Summaries[$Key]
    $summary.Visibility = ConvertTo-Visibility ((-not $expanded -or $Key -in @($State.Missing)) -and $summary.Text)
}

function Set-SpecsBusy($State, [bool]$Busy) {
    # A button that goes while it has the keyboard's focus hands it on, rather than leave it nowhere and Tab start again
    # from the top.
    $cancel = $State.Controls['spec_cancel']
    $hasData = -not $Busy -and [bool]$State.Last
    $enabled = [ordered]@{ spec_refresh = -not $Busy; spec_copy = $hasData; spec_export = $hasData }
    foreach ($section in $script:SpecsSections.Keys) { $enabled["copy_$section"] = $hasData }
    $focus = if (-not $Busy -and $cancel.IsKeyboardFocused) { $State.Controls['spec_refresh'] }
    foreach ($name in $enabled.Keys) {
        $control = $State.Controls[$name]
        if (-not $control) { continue }
        if (-not $enabled[$name] -and $control.IsKeyboardFocused) {
            $focus = if ($name -like 'copy_*') { $State.Controls["toggle_$($name.Substring(5))"] } else { $cancel }
        }
        $control.IsEnabled = $enabled[$name]
    }
    $cancel.Visibility = ConvertTo-Visibility $Busy
    if ($focus) { $null = $focus.Focus() }
}

function Set-SpecsView($State, [bool]$Failed) {
    $State.Controls['spec_sections'].Visibility = ConvertTo-Visibility (-not $Failed)
    $State.Controls['spec_toolbar'].Visibility = ConvertTo-Visibility (-not $Failed)
    $State.Controls['spec_empty'].Visibility = ConvertTo-Visibility $Failed
}

function Show-SpecsBanner($State, [string]$Name, [string[]]$Lines) {
    $State.Controls["spec_$Name"].Visibility = ConvertTo-Visibility ([bool]$Lines)
    $State.Controls["spec_$($Name)_text"].Text = $Lines -join "`n"
    if ($Name -eq 'alert') {
        $State.AlertLines = @($Lines)
        if (-not $Lines) { $State.AlertSections = @() }
        Update-SpecsAlertBanner $State
    }
}

function Update-SpecsAlertBanner($State) {
    # Several alerts: the first alone, and Tout voir for the list, which then stays open for the window's next readings.
    $lines = @($State.AlertLines)
    $folded = $lines.Count -gt 1 -and -not $State.AlertsOpen
    $controls = $State.Controls
    $controls['spec_alert_summary'].Text = if ($lines) { $lines[0] } else { '' }
    $controls['spec_alert_summary'].Visibility = ConvertTo-Visibility $folded
    $controls['spec_alert_text'].Visibility = ConvertTo-Visibility (-not $folded)
    $controls['spec_alert_toggle'].Visibility = ConvertTo-Visibility ($lines.Count -gt 1)
    $controls['spec_alert_toggle'].Content = if ($folded) { (Tr 'Tout voir ({0})') -f $lines.Count } else { Tr 'Replier' }

    # A button per section the alerts are in, to go to it.
    $panel = $controls['spec_alert_goto']
    $panel.Children.Clear()
    $sections = @($State.AlertSections | Select-Object -Unique)
    if ($folded) { $sections = @($sections | Select-Object -First 1) }
    foreach ($section in $sections) {
        $label = (Tr 'Aller à {0}') -f $script:SpecsSections[$section].Title
        $button = [System.Windows.Controls.Button]::new()
        $button.Name = "spec_alert_goto_$section"
        $button.Content = $label
        $button.Style = $panel.FindResource('Spec.Link')
        [System.Windows.Automation.AutomationProperties]::SetName($button, $label)
        $button.Add_Click({ param($control) # The section is in the name, the Tag being the style's corner radius.
            Show-SpecsSectionOf (Get-SpecsState $control) $control.Name.Substring('spec_alert_goto_'.Length)
        })
        $null = $panel.Children.Add($button)
    }
    $panel.Visibility = ConvertTo-Visibility ($sections.Count -gt 0)
    $controls['spec_alert_summary'].Cursor = if ($folded) { [System.Windows.Input.Cursors]::Hand } else { $null }
}

function Show-SpecsSectionOf($State, [string]$Key) {
    # Once laid out, as it may have just opened.
    if (-not $State.Controls.ContainsKey("card_$Key")) { return }
    $State.Expanded[$Key] = $true
    Update-SpecsSectionHeader $State $Key
    $card = $State.Controls["card_$Key"]
    $toggle = $State.Controls["toggle_$Key"]
    $null = $card.Dispatcher.BeginInvoke([Action]{ $card.BringIntoView(); $null = $toggle.Focus() }.GetNewClosure(), [System.Windows.Threading.DispatcherPriority]::Loaded)
}

function Show-SpecsReading($State, $Specs) {
    $alerts = @($Specs.Alerts | Where-Object { $_ })
    $sccm = (Get-PCSpecSource $Specs) -eq 'SCCM'
    $State.Source = if ($sccm) { 'SCCM' } else { 'Live' }
    $State.Missing = if ($sccm) { @($Specs.Missing) } else { @() }
    Set-SpecsView $State $false
    foreach ($key in $script:SpecsSections.Keys) {
        if (-not (Test-SpecsDrawn $State $key $Specs.$key $alerts)) { Set-SpecsSection $State $key $Specs.$key $alerts }
    }
    if ($sccm) {
        # Its missing sections have a summary of their own.
        $State.Drawn = @{}
        foreach ($key in @($Specs.Missing)) {
            $State.Summaries[$key] = Tr "Pas dans l'inventaire SCCM"
            Update-SpecsSectionHeader $State $key
        }
    }
    $State.Controls['label_General_LoggedOnUser'].Text = Get-PCSpecLabel 'General' 'LoggedOnUser' $sccm
    $sorted = @($alerts | Where-Object Level -eq 'crit') + @($alerts | Where-Object Level -ne 'crit')
    $State.AlertSections = @($sorted | ForEach-Object Section)
    Show-SpecsBanner $State 'alert' @($sorted | ForEach-Object { "$(if ($_.Level -eq 'crit') { '⛔' } else { '⚠' })  $($_.Message)" })
    Show-SpecsBanner $State 'error' @($Specs.Errors.GetEnumerator() | ForEach-Object { (Tr '{0} non lu : {1}') -f $script:SpecsSections[$_.Key].Title, $_.Value })
    Show-SpecsSource $State $Specs
    $when = if (-not $sccm) { (Tr 'lu le {0}') -f (Format-TextDate $Specs.Timestamp) }
            elseif ($Specs.ScanDate) { (Tr 'inventaire SCCM du {0}') -f (Format-TextDate $Specs.ScanDate -Day) }
            else { Tr 'inventaire SCCM' }
    Set-SpecsSubtitle $State $when
}

function Show-SpecsSource($State, $Specs) {
    # How old the inventory is depends on how often the site inventories computers.
    $banner = $State.Controls['spec_source']
    if ((Get-PCSpecSource $Specs) -ne 'SCCM') { $banner.Visibility = 'Collapsed'; $State.SourceLevel = ''; return }
    $site = Read-SccmSetting
    $days = if ($site) { $site.InventoryDays } else { $script:SccmInventoryDays }
    $age = Get-SccmScanAge $Specs.ScanDate $days
    # Read by name: an export read back may have neither.
    $more = { param($name) $property = $Specs.PSObject.Properties[$name]; if ($property) { $property.Value } }
    $scanFailure = [string](& $more 'ScanFailure')
    $ageText = switch ($age.Level) { 'crit' { (Tr '{0}, très ancien') -f $age.Text } 'warn' { (Tr '{0}, ancien') -f $age.Text } default { $age.Text } }
    $lines = @(
        if ($State.SccmWhy) { '{0} {1}.' -f $State.Computer.ComputerName, $State.SccmWhy }
        if ($Specs.ScanDate) { (Tr 'Inventaire SCCM du {0} ({1}).') -f (Format-TextDate $Specs.ScanDate -Day), $ageText }
        else { Tr 'Inventaire SCCM sans date.' }
        Get-SccmRecordNote $Specs
    )
    $help = @(
        if ($Specs.ScanDate) { Tr 'Ses valeurs sont celles de ce jour-là.'; (Tr 'Le site inventorie les ordinateurs tous les {0} jours.') -f $days }
        elseif ($scanFailure) { (Tr "La date de l'inventaire n'a pas été lue : {0}.") -f $scanFailure }
        else { Tr "SCCM ne dit pas quand il l'a fait." }
        Tr "Actualiser (F5) essaie d'abord l'ordinateur."
    ) -join ' '
    $colors = switch ($age.Level) {
        'crit' { 'R.DangerBg', 'R.DangerBorder', 'R.DangerText' }
        'warn' { 'R.WarnBg', 'R.WarnBorder', 'R.WarnText' }
        default { 'R.Selection', 'R.Border', 'R.Text' }
    }
    $banner.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $colors[0])
    $banner.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, $colors[1])
    $State.Controls['spec_source_text'].SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, $colors[2])
    $State.Controls['spec_source_text'].Text = $lines -join ' '
    $State.Controls['spec_source_text'].ToolTip = $help
    [System.Windows.Automation.AutomationProperties]::SetHelpText($State.Controls['spec_source_text'], $help)
    $State.SourceLevel = $age.Level
    $banner.Visibility = 'Visible'
}

function Set-SpecsSubtitle($State, [string]$When) {
    $computer = $State.Computer
    $text = (@($computer.HostName, $computer.Description, $When) | Where-Object { $_ }) -join ' · '
    # All of it in the tooltip, for when it's trimmed.
    $State.Controls['spec_subtitle'].Text = $text
    $State.Controls['spec_subtitle'].ToolTip = if ($text) { $text } else { $null }
}

function Show-SpecsFailure($State, [string]$Message) {
    # An SCCM inventory may have been shown halfway before an error: what its reading set goes too.
    $State.Last = $null
    $State.Drawn = @{}
    $State.Source = 'Live'
    $State.Missing = @()
    $State.Controls['spec_source'].Visibility = 'Collapsed'
    $State.SourceLevel = ''
    Set-SpecsView $State $true
    Show-SpecsBanner $State 'alert' @()
    Show-SpecsBanner $State 'error' @(ConvertTo-FrenchError $Message)
    $State.Controls['spec_empty_text'].Text = Tr "Vérifiez qu'il est allumé, que WinRM y est activé et que vous en êtes administrateur."
    Set-SpecsSubtitle $State ''
}

function Remove-StoppedSpecsJob {
    foreach ($job in @($script:SpecsStopping)) {
        if ($job.Handle.IsCompleted) {
            $job.Shell.Dispose()
            $script:SpecsStopping.Remove($job) | Out-Null
        }
    }
}

function Close-SpecsConnection($Connection) {
    # A session no reading got to: Holder is set once a reading's script runs, which then closes it. On another thread,
    # as closing may wait for the computer. Dispose, as Remove-CimSession would load its module on the window's thread.
    if (-not $Connection -or $Connection['Holder'] -eq 'Runspace') { return }
    $session = $Connection['Session']
    if ($session -isnot [System.IDisposable]) { return }
    # [Action]$session.Dispose fails on a CimSession, which has two Dispose methods.
    $null = [System.Threading.Tasks.Task]::Run([Action][System.Delegate]::CreateDelegate([Action], $session.PSObject.BaseObject, 'Dispose'))
}

function Start-SpecsReading($State) {
    Remove-StoppedSpecsJob
    $queue = [System.Collections.Concurrent.ConcurrentQueue[object]]::new()
    $sessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $shell = [powershell]::Create($sessionState)
    # The check's, for the first reading only.
    $connection = $State.Connection
    $State.Connection = $null
    $cancel = [System.Threading.CancellationTokenSource]::new()
    $null = $shell.AddScript($script:SpecsJobScript).AddParameters(@{
        Collector = $script:SpecsCollectorPath; FakeModule = $State.FakeModule; Target = $State.Computer.HostName; Queue = $queue
        LanguageScript = $script:LanguageScript; Protocol = $State.Protocol
        Connection = $connection; Cancel = $cancel.Token
    })
    $State.Job = @{ Shell = $shell; Handle = $shell.BeginInvoke(); Queue = $queue; Watch = [System.Diagnostics.Stopwatch]::StartNew(); Read = 0; Connection = $connection; Cancel = $cancel }
    Clear-SpecsReading $State ((Tr 'Connexion à {0}…') -f $State.Computer.HostName)
    $State.Timer.Start()
}

function Clear-SpecsReading($State, [string]$Status) {
    # The subtitle's « inventaire SCCM du… » goes with the inventory; a live reading's date stays until the next.
    if ($State.Source -eq 'SCCM') { Set-SpecsSubtitle $State '' }
    $State.Source = 'Live'
    $State.Missing = @()
    $State.Controls['label_General_LoggedOnUser'].Text = Get-PCSpecLabel 'General' 'LoggedOnUser' $false
    Set-SpecsView $State $false
    Show-SpecsBanner $State 'error' @()
    Show-SpecsBanner $State 'alert' @()
    foreach ($box in $State.Values) {
        $box.Text = '…'
        Set-SpecsLevel $box $null
    }
    $State.Controls['disk_panel'].Children.Clear()
    $State.Controls['monitor_panel'].Children.Clear()
    Show-SpecsSoftware $State $null
    $State.Controls['software_count'].Text = '…'
    foreach ($key in $script:SpecsSections.Keys) {
        $State.Summaries[$key] = Tr 'Lecture…'
        Update-SpecsSectionHeader $State $key
    }
    $State.Mobile = $null
    $State.Read = @{}
    $State.Drawn = @{}
    Update-SpecsOptionalCard $State
    $State.Controls['spec_source'].Visibility = 'Collapsed'
    $State.SourceLevel = ''
    $State.Controls['spec_status'].Text = $Status
    $State.Controls['spec_status'].ToolTip = $null
    Set-SpecsBusy $State $true
}

function Start-SpecsSccmReading($State, [string]$Why, [switch]$Chosen) {
    # $Why: how the banner says why the computer couldn't be read. -Chosen: the user asked for it, which SccmChosen
    # keeps; read by itself, only an inventory shown sets it, and Annuler puts back what it was. No SID: the results
    # don't read it.
    $site = Read-SccmSetting
    $State.SccmWhy = $Why
    if ($Chosen) { $State.SccmChosen = $true }
    $context = @{ State = $State; Watch = [System.Diagnostics.Stopwatch]::StartNew(); Chosen = $State.SccmChosen }
    $State.SccmRead = $context
    Clear-SpecsReading $State (Tr "Lecture de l'inventaire SCCM…")
    if (-not $site) {
        $State.SccmRead = $null
        Complete-SpecsSccmReading $State $null (Tr "aucun site n'est indiqué dans Paramètres › SCCM")
        return
    }
    try {
        Start-BackgroundRead -Command 'Get-SccmSpec' -Arguments @($site, $State.Computer.ComputerName, $State.Computer.Domain) `
            -Functions (Get-SccmReadFunction) -Variables (Get-SccmReadVariable) -Timeout (Get-SccmReadTimeout) -Sccm -Context $context -OnDone {
            param($context, $read, $problem)
            Start-SccmStopSweep
            $state = $context.State
            if ($state.Closed -or -not [object]::ReferenceEquals($state.SccmRead, $context)) { return }
            $state.SccmRead = $null
            $context.Watch.Stop()
            Complete-SpecsSccmReading $state $read $problem $context.Watch.Elapsed.TotalSeconds
        }
    }
    catch {
        # Not started: said as SCCM's failure, rather than leave Annuler up with nothing to cancel.
        $State.SccmRead = $null
        Complete-SpecsSccmReading $State $null $_.Exception.Message
    }
}

function Complete-SpecsSccmReading($State, $Read, [string]$Problem, [double]$Seconds = -1) {
    # An error while showing it is the reading's failure: the window isn't left busy.
    try { Show-SpecsSccmReading $State $Read $Problem $Seconds }
    catch {
        $message = (Tr 'Erreur inattendue : {0}') -f $_.Exception.Message
        try {
            Show-SpecsFailure $State ((@($State.SccmFailure, $message) | Where-Object { $_ }) -join "`n")
            $State.Controls['spec_status'].Text = Tr 'Échec de la lecture.'
            $State.Controls['spec_status'].ToolTip = $null
        }
        finally { Set-SpecsBusy $State $false }
    }
}

function Show-SpecsSccmReading($State, $Read, [string]$Problem, [double]$Seconds = -1) {
    # When SCCM has nothing of the computer or couldn't say: the failure, with why the computer itself wasn't read.
    $answer = if ($Problem -or -not $Read) { 'NotChecked' } else { [string]$Read.Answer }
    if ($answer -in 'NotFound', 'NoInventory', 'NotChecked' -or -not $Read.Inventory) {
        $reason = if ($Problem) { ConvertTo-FrenchError $Problem } elseif ($Read -and $Read.Reason) { [string]$Read.Reason } else { Tr "sa réponse n'est pas lisible" }
        $sccm = if ($answer -eq 'NotFound') { Tr 'Introuvable dans SCCM (avec vos accès).' }
                elseif ($answer -eq 'NoInventory') { '{0}{1}.' -f $reason.Substring(0, 1).ToUpper(), $reason.Substring(1) }
                else { (Tr 'Vérification SCCM impossible : {0}.') -f $reason }
        Show-SpecsFailure $State ((@($State.SccmFailure, $sccm) | Where-Object { $_ }) -join "`n")
        $State.Controls['spec_status'].Text = Tr 'Échec de la lecture.'
        $State.Controls['spec_status'].ToolTip = $null
        Set-SpecsBusy $State $false
        return
    }
    $specs = ConvertFrom-SccmInventory $Read $State.Computer.ComputerName
    $State.Last = $specs
    Show-SpecsReading $State $specs
    $notes = @(if ($Seconds -ge 0) { (Tr 'Inventaire SCCM lu en {0} s') -f $Seconds.ToString('0.0', (Get-TextCulture)) } else { Tr 'Inventaire SCCM' })
    $alertCount = @($specs.Alerts | Where-Object { $_ }).Count
    if ($alertCount) { $notes += if ($alertCount -eq 1) { Tr '1 alerte' } else { (Tr '{0} alertes') -f $alertCount } }
    if ($specs.Errors.Count) { $notes += if ($specs.Errors.Count -eq 1) { Tr '1 section non lue' } else { (Tr '{0} sections non lues') -f $specs.Errors.Count } }
    $State.Controls['spec_status'].Text = $notes -join ' · '
    $State.Controls['spec_status'].ToolTip = $null
    # Once it's all shown: F5 then comes back to it whatever keeps the computer from being read.
    $State.SccmChosen = $true
    Set-SpecsBusy $State $false
}

function Show-SpecsProgress($State, $Item) {
    if ($Item.Name -eq 'Connexion') {
        if (-not $Item.Error) { $State.Controls['spec_status'].Text = Tr 'Lecture des caractéristiques…' }
        return
    }
    Set-SpecsSection $State $Item.Name $Item.Data @()
    $State.Job.Read++
    $State.Controls['spec_status'].Text = (Tr 'Lecture des caractéristiques… ({0} sur {1})') -f $State.Job.Read, $script:SpecsSections.Count
}

function Update-SpecsReading($State) {
    $job = $State.Job
    if (-not $job) { $State.Timer.Stop(); return }
    $item = $null
    while ($job.Queue.TryDequeue([ref]$item)) { Show-SpecsProgress $State $item }
    if (-not $job.Handle.IsCompleted) { return }
    while ($job.Queue.TryDequeue([ref]$item)) { Show-SpecsProgress $State $item }
    Complete-SpecsReading $State
}

function Get-SpecsReadWhy([string]$Message, [string[]]$Kinds) {
    # In Get-SpecsCheckWhy's words, and whether the computer answered (Reached). Access denied by the error's codes,
    # else by its text. è and é are escaped: it's no text to show. First, as a computer whose ping is blocked can still
    # refuse.
    $dns = @((Tr "nom '{0}' introuvable dans le DNS.") -split '\{0\}' | ForEach-Object { [regex]::Escape($_) }) -join '.*'
    if ($Message -match $dns) { return @{ Why = Tr "n'est pas dans le DNS"; Reached = $false } }
    if (@($Kinds) -contains 'AccessDenied' -or $Message -match 'Acc\xe8s refus\xe9|Access is denied|0x80070005') { return @{ Why = Tr 'ne peut pas être lu : accès refusé'; Reached = $true } }
    if ($Message.Contains((Tr "l'ordinateur semble hors ligne (pas de réponse au ping). ").Trim())) { return @{ Why = Tr 'ne répond pas'; Reached = $false } }
    @{ Why = Tr 'ne peut pas être lu'; Reached = $true }
}

function Format-SpecsTiming($Specs) {
    $culture = Get-TextCulture
    $ways = @{ WinRM = 'WinRM'; DCOM = 'DCOM'; Local = (Tr 'cet ordinateur') }
    $software = @{ WinRM = (Tr 'en un appel WinRM'); Registry = (Tr 'par le registre à distance, valeur par valeur'); Local = (Tr 'sur cet ordinateur') }
    $lines = foreach ($name in $Specs.Timings.Keys) {
        $ms = ([long]$Specs.Timings[$name]).ToString('N0', $culture)
        $how = if ($name -eq 'Connexion' -and $Specs.Protocol) { $ways[$Specs.Protocol] }
               elseif ($name -eq 'Software' -and $Specs.SoftwareVia) { $software[$Specs.SoftwareVia] }
        $title = if ($name -eq 'Connexion') { Tr 'Connexion' } else { $script:SpecsSections[$name].Title }
        $line = (Tr '{0} : {1} ms') -f $title, $ms
        if ($how) { "$line ($how)" } else { $line }
    }
    $lines -join "`n"
}

function Complete-SpecsReading($State) {
    $job = $State.Job
    $State.Timer.Stop()
    $State.Job = $null
    $job.Watch.Stop()
    $specs = $null
    $failure = $null
    try {
        $specs = @($job.Shell.EndInvoke($job.Handle))[-1]
        if (-not $specs -and $job.Shell.Streams.Error.Count) { $failure = $job.Shell.Streams.Error[0].Exception.Message }
    }
    catch {
        $failure = if (Test-PCAntivirusBlock $_) { Tr "l'antivirus de votre ordinateur a bloqué cette lecture." } else { $_.Exception.Message }
    }
    finally {
        $job.Shell.Dispose()
        Close-SpecsConnection $job.Connection
    }

    if (-not $specs -or -not $specs.Reachable) {
        $message = if ($specs) { $specs.Errors['Connexion'] } elseif ($failure) { (Tr 'Erreur inattendue : {0}') -f $failure } else { Tr 'Erreur inattendue.' }
        # SCCM's inventory by itself when the computer didn't answer at all. Reached but unreadable, only when SCCM was
        # chosen or is shown: elsewhere, the failure says what to fix.
        $kinds = if ($specs -and $specs.PSObject.Properties['ConnectionErrorKind']) { @($specs.ConnectionErrorKind) }
        $why = if ($specs) { Get-SpecsReadWhy $message $kinds }
        if ($why -and (-not $why.Reached -or $State.SccmChosen) -and (Read-SccmSetting)) {
            $State.SccmFailure = $message
            Start-SpecsSccmReading $State $why.Why
            return
        }
        Show-SpecsFailure $State $message
        $State.Controls['spec_status'].Text = Tr 'Échec de la lecture.'
        $State.Controls['spec_status'].ToolTip = if ($specs) { Format-SpecsTiming $specs } else { $null }
        Set-SpecsBusy $State $false
        return
    }

    $State.Last = $specs
    $State.SccmChosen = $false
    # F5 connects as this reading did.
    if ($specs.Protocol -in 'WinRM', 'DCOM') { $State.Protocol = $specs.Protocol }
    Show-SpecsReading $State $specs
    $notes = @(((Tr 'Lu en {0} s') -f $job.Watch.Elapsed.TotalSeconds.ToString('0.0', (Get-TextCulture))))
    $alertCount = @($specs.Alerts | Where-Object { $_ }).Count
    if ($alertCount) { $notes += if ($alertCount -eq 1) { Tr '1 alerte' } else { (Tr '{0} alertes') -f $alertCount } }
    if ($specs.Errors.Count) { $notes += if ($specs.Errors.Count -eq 1) { Tr '1 section non lue' } else { (Tr '{0} sections non lues') -f $specs.Errors.Count } }
    $State.Controls['spec_status'].Text = $notes -join ' · '
    $State.Controls['spec_status'].ToolTip = Format-SpecsTiming $specs
    Set-SpecsBusy $State $false
}

function Stop-SpecsReading($State, [switch]$Closing) {
    # The reading isn't waited for. One of SCCM's is stopped too, as it holds SCCM's turn that the next read would wait
    # for.
    $job = $State.Job
    if (-not $job -and -not $State.SccmRead) { return }
    $State.Timer.Stop()
    # A read of SCCM's by itself chose nothing: what F5 does is what it was before.
    if ($State.SccmRead) {
        $State.SccmChosen = $State.SccmRead.Chosen
        Stop-BackgroundRead $State
    }
    $State.SccmRead = $null
    if ($job) {
        $State.Job = $null
        # The queries under way, which the stop waits for. On another thread: ending them may wait for the computer.
        $null = $job.Cancel.CancelAsync()
        Stop-Shell $job.Shell
        $script:SpecsStopping.Add($job)
        Close-SpecsConnection $job.Connection
    }
    if ($Closing) { return }
    if ($State.Last) {
        Show-SpecsReading $State $State.Last
        $State.Controls['spec_status'].Text = Tr 'Lecture annulée : voici la lecture précédente.'
    }
    else {
        foreach ($box in $State.Values) { if ($box.Text -eq '…') { $box.Text = '—' } }
        if ($State.Controls['software_count'].Text -eq '…') { $State.Controls['software_count'].Text = '—' }
        foreach ($key in $script:SpecsSections.Keys) {
            if ($State.Summaries[$key] -eq (Tr 'Lecture…')) { $State.Summaries[$key] = Tr 'Non lue'; Update-SpecsSectionHeader $State $key }
        }
        $State.Controls['spec_status'].Text = Tr 'Lecture annulée.'
    }
    Set-SpecsBusy $State $false
}

function Copy-SpecsReport($State, [string]$Section) {
    # Not during a reading: Last may be another one's.
    if (-not $State.Last -or $State.Job -or $State.SccmRead) { return }
    if (-not (Set-ClipboardText (Format-PCSpecReport $State.Last $Section))) { $State.Controls['spec_status'].Text = Tr 'Copie impossible'; return }
    $what = if ($Section) { (Tr 'Section « {0} » copiée') -f $script:SpecsSections[$Section].Title } else { Tr 'Rapport copié' }
    $State.Controls['spec_status'].Text = "$what ($('{0:HH:mm:ss}' -f (Get-Date)))."
}

function Export-SpecsReport($State) {
    $specs = $State.Last
    if (-not $specs -or $State.Job -or $State.SccmRead) { return }
    try {
        $folder = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PCSpecs'
        $null = New-Item -ItemType Directory -Path $folder -Force
        $name = if ($specs.General -and $specs.General.ComputerName) { $specs.General.ComputerName } else { $State.Computer.ComputerName }
        # InvariantCulture: another calendar (th-TH) would write 2569, and the reports wouldn't sort by name.
        $base = Join-Path $folder ([string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0}_{1:yyyyMMdd-HHmmss}', ($name -replace '[^\w\-\.]', '_'), $specs.Timestamp))
        # -LiteralPath: a Documents folder's [ ] (« Documents [FR] ») would be a wildcard for -Path.
        $specs | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$base.json" -Encoding utf8
        Format-PCSpecReport $specs | Set-Content -LiteralPath "$base.txt" -Encoding utf8
        $State.LastExport = "$base.txt"
        $State.Controls['spec_open_folder'].Visibility = 'Visible'
        $State.Controls['spec_status'].Text = (Tr 'Exporté : {0}.json et .txt') -f $base
    }
    catch {
        $State.Controls['spec_status'].Text = (Tr "Échec de l'export : {0}") -f (ConvertTo-FrenchError $_.Exception.Message)
    }
}

function Show-OpenSpecsWindow($Computer) {
    # Returns whether it was open.
    $open = $script:SpecsWindows["$($Computer.Domain)|$($Computer.DistinguishedName)"]
    if (-not $open) { return $false }
    if ($open.WindowState -eq 'Minimized') { $open.WindowState = 'Normal' }
    $null = $open.Activate()
    $true
}

function New-SpecsWindow($Computer, $Owner, $Icon, [string]$FakeModule, [string]$Protocol) {
    # Shown, with nothing read yet. Returns its state.
    $key = "$($Computer.Domain)|$($Computer.DistinguishedName)"

    $root = [System.Windows.Markup.XamlReader]::Parse((Get-SpecsFinishedXaml))
    $window = [System.Windows.Window]::new()
    $window.Title = (Tr 'Caractéristiques — {0}') -f $Computer.ComputerName
    $window.Icon = $Icon
    $window.Owner = $Owner
    $window.Width = 980
    $window.Height = [Math]::Min(900, [System.Windows.SystemParameters]::WorkArea.Height - 40)
    $window.MinWidth = 760
    $window.MinHeight = 420
    $window.WindowStartupLocation = 'CenterOwner'
    $window.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
    $window.Content = $root
    Set-WindowChrome $window -TitleBar $root.FindName('title_bar') -ButtonHost $root.FindName('caption_buttons')
    Register-OwnerFocus $window

    $controls = @{}
    $names = 'spec_title', 'spec_subtitle', 'spec_cancel', 'spec_refresh', 'spec_copy', 'spec_export', 'spec_open_folder', 'spec_status', 'spec_source', 'spec_source_text', 'label_General_LoggedOnUser',
             'spec_toolbar', 'spec_expand_all', 'spec_collapse_all', 'spec_error', 'spec_error_text', 'spec_alert', 'spec_alert_text', 'spec_alert_summary', 'spec_alert_toggle', 'spec_alert_goto',
             'spec_empty', 'spec_empty_text', 'spec_sections', 'spec_scroll', 'disk_panel', 'monitor_panel', 'software_filter', 'software_count', 'software_grid'
    foreach ($name in $names) { $controls[$name] = $root.FindName($name) }
    $values = [System.Collections.Generic.List[object]]::new()
    foreach ($section in $script:SpecsSections.Keys) {
        foreach ($part in 'card', 'toggle', 'copy', 'body', 'chevron', 'summary') { $controls["$($part)_$section"] = $root.FindName("$($part)_$section") }
        foreach ($field in $script:SpecsLayout[$section] | ForEach-Object { $_ }) {
            $box = $root.FindName("spec_$($section)_$field")
            $controls["spec_$($section)_$field"] = $box
            $values.Add($box)
        }
    }
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(50)
    $filterTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $filterTimer.Interval = [timespan]::FromMilliseconds(200)
    $state = @{
        Key = $key; Window = $window; Computer = $Computer; FakeModule = $FakeModule; Controls = $controls; Values = $values
        Timer = $timer; Job = $null; Last = $null; LastExport = $null; Expanded = @{}; Summaries = @{}; Software = $null; SoftwareFilter = ''
        FilterTimer = $filterTimer
        # Drawn: what each section shows, by key, so the reading's end only draws what changes.
        Mobile = $null; Read = @{}; Drawn = @{}; Connection = $null
        AlertLines = @(); AlertSections = @(); AlertsOpen = $false
        Closed = $false
        # SourceLevel: how old SCCM's inventory is (info, warn, crit). SccmWhy and SccmFailure: why the computer itself
        # wasn't read, for the banner and for the failure. SccmChosen: SCCM was chosen, or its inventory shown, since
        # the computer was last read, so F5 goes back to it.
        Source = 'Live'; SourceLevel = ''; Missing = @(); SccmRead = $null; SccmWhy = ''; SccmFailure = ''; SccmChosen = $false
        # As the last reading connected; '' to find out.
        Protocol = $(if ($Protocol -in 'WinRM', 'DCOM') { $Protocol } else { '' })
    }
    foreach ($section in $script:SpecsSections.Keys) { $state.Expanded[$section] = $section -notin $script:SpecsClosedAtFirst }
    $window.Tag = $state
    $timer.Tag = $state
    $filterTimer.Tag = $state
    $controls['spec_title'].Text = $Computer.ComputerName
    Set-SpecsSubtitle $state ''

    $timer.Add_Tick({ param($timer) Update-SpecsReading $timer.Tag })
    $filterTimer.Add_Tick({ param($timer) Update-SpecsSoftwareFilter $timer.Tag })
    $controls['spec_refresh'].Add_Click({ param($control) Start-SpecsReading (Get-SpecsState $control) })
    $controls['spec_cancel'].Add_Click({ param($control) Stop-SpecsReading (Get-SpecsState $control) })
    $controls['spec_copy'].Add_Click({ param($control) Copy-SpecsReport (Get-SpecsState $control) })
    $controls['spec_export'].Add_Click({ param($control) Export-SpecsReport (Get-SpecsState $control) })
    $controls['spec_alert_summary'].Add_MouseLeftButtonUp({
        param($control)
        $state = Get-SpecsState $control
        if ($state.AlertSections.Count) { Show-SpecsSectionOf $state "$($state.AlertSections[0])" }
    })
    $controls['spec_alert_toggle'].Add_Click({
        param($control)
        $state = Get-SpecsState $control
        $state.AlertsOpen = -not $state.AlertsOpen
        Update-SpecsAlertBanner $state
    })
    $controls['spec_open_folder'].Add_Click({
        param($control)
        $file = (Get-SpecsState $control).LastExport
        if ($file -and (Test-Path -LiteralPath $file)) { Start-Process (Get-WindowsProgram 'explorer.exe') -ArgumentList "/select,`"$file`"" }
    })
    $controls['software_filter'].Add_TextChanged({
        param($box)
        $state = Get-SpecsState $box
        $state.FilterTimer.Stop()
        if ((Get-SpecsFilterText $state) -cne $state.SoftwareFilter) { $state.FilterTimer.Start() }
    })
    $controls['spec_scroll'].Add_SizeChanged({ param($page) Set-SpecsSoftwareHeight (Get-SpecsState $page) })
    $controls['software_grid'].Add_PreviewMouseWheel({ param($grid, $e) Move-SpecsSoftwareWheel $grid $e })
    $controls['spec_expand_all'].Add_Click({
        param($control)
        $state = Get-SpecsState $control
        foreach ($section in $script:SpecsSections.Keys) { $state.Expanded[$section] = $true; Update-SpecsSectionHeader $state $section }
    })
    $controls['spec_collapse_all'].Add_Click({
        param($control)
        $state = Get-SpecsState $control
        foreach ($section in $script:SpecsSections.Keys) { $state.Expanded[$section] = $false; Update-SpecsSectionHeader $state $section }
    })
    foreach ($section in $script:SpecsSections.Keys) {
        # In the button's name: its Tag is the corner radius.
        $controls["toggle_$section"].Add_Click({
            param($control)
            $state = Get-SpecsState $control
            $key = $control.Name.Substring('toggle_'.Length)
            $state.Expanded[$key] = -not $state.Expanded[$key]
            Update-SpecsSectionHeader $state $key
            # Brought into view once laid out: Logiciels opens below the fold.
            if ($state.Expanded[$key]) {
                $card = $state.Controls["card_$key"]
                $null = $card.Dispatcher.BeginInvoke([Action]{ $card.BringIntoView() }.GetNewClosure(), [System.Windows.Threading.DispatcherPriority]::Loaded)
            }
        })
        $controls["copy_$section"].Add_Click({ param($control) Copy-SpecsReport (Get-SpecsState $control) $control.Name.Substring('copy_'.Length) })
    }

    # Ctrl+C: when some text is selected, the text box copies it and handles the key.
    $window.Add_KeyDown({
        param($specsWindow, $e)
        $state = $specsWindow.Tag
        $ctrl = ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -ne 0
        if ($e.Key -eq 'F5' -and -not $state.Job -and -not $state.SccmRead) { Start-SpecsReading $state; $e.Handled = $true }
        elseif ($e.Key -eq 'C' -and $ctrl) { Copy-SpecsReport $state; $e.Handled = $true }
        elseif ($e.Key -eq 'Escape') {
            if ($state.Job -or $state.SccmRead) { Stop-SpecsReading $state } else { $specsWindow.Close() }
            $e.Handled = $true
        }
    })
    $window.Add_Closed({
        param($specsWindow)
        $state = $specsWindow.Tag
        $state.FilterTimer.Stop()
        Stop-SpecsReading $state -Closing
        $state.Closed = $true
        $script:SpecsWindows.Remove($state.Key)
    })

    # A little lower and to the right, so they don't hide each other.
    $offset = 28 * $script:SpecsWindows.Count
    $script:SpecsWindows[$key] = $window
    $window.Show()
    if ($offset) {
        $window.Left += $offset
        $window.Top += $offset
        Set-WindowInWorkArea $window
    }
    $state
}

function Show-SpecsWindow($Computer, $Owner, $Icon, [string]$FakeModule, $SccmRead, [string]$Why, [string]$Failure, [switch]$FromSccm, [string]$Protocol, [hashtable]$Connection) {
    # Start-SpecsCheck checks first that the computer answers. When it can't be read: $SccmRead, SCCM's answer already
    # read, or -FromSccm to read it now. $Why: how the banner says why; $Failure, how the failure says it when SCCM has
    # nothing either. $Protocol: how the check found the computer answers; $Connection, its open session (Session,
    # Protocol, System), closed here when no reading takes it.
    $state = $null
    try {
        if (Show-OpenSpecsWindow $Computer) { return }
        $state = New-SpecsWindow $Computer $Owner $Icon $FakeModule $Protocol
        if ($SccmRead) {
            $state.SccmWhy = $Why
            $state.SccmFailure = $Failure
            Clear-SpecsReading $state (Tr "Lecture de l'inventaire SCCM…")
            Complete-SpecsSccmReading $state $SccmRead '' $(if ($SccmRead.ContainsKey('Seconds')) { [double]$SccmRead.Seconds } else { -1 })
        }
        elseif ($FromSccm) {
            $state.SccmFailure = $Failure
            Start-SpecsSccmReading $state $Why -Chosen
        }
        else {
            $state.Connection = $Connection
            Start-SpecsReading $state
        }
    }
    finally {
        if (-not $state -or -not $state.Job) { Close-SpecsConnection $Connection }
    }
}

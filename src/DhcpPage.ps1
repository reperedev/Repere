# DHCP: the main window's fourth page (its tab in the title bar). The DHCP servers authorized in AD, their scopes and what
# each holds (leases, reservations), read only, to answer « which machine has this address? » without leaving Repère.
#
# On the left, a rail: a search box (an IP, a MAC or a name, in every server added), then a block for each server added,
# or for the servers in failover with each other (one entry for the pair), which lists its scopes, each with how full it
# is, and Ajouter des serveurs…, which picks others among those AD authorizes: a site with many servers isn't read all at
# once. A site with one or two has them all, with nothing to add (Test-DhcpSmallSite). On the right, the scope chosen (or the search's results): its figures, a Baux / Réservations choice, the
# actions and the grid. Ouvrir l'ordinateur opens the Propriétés of the computer a row's name is in AD (ComputerDetails.ps1).
#
# What's shown is always worked out from what was read (Dhcp.ps1's cache, DhcpPage's own state): every read, when it ends,
# only adds to the cache and draws the page again (Update-DhcpView), so a late answer can't put the page in a state it
# isn't in. What's still to read is worked out the same way (Update-DhcpWork): the servers added and not read, the scope
# chosen, and with a search each scope not read yet. It's put in a queue by server (New-DhcpQueue): one read at a time for a
# server, the servers side by side, and nothing is asked of a server that was removed meanwhile. Nothing reads by itself:
# no timer, only what was asked on this tab (Actualiser, a server added, a scope, a search).
#
# Its search box, Ctrl+F, F5, Échap and Ctrl+C are the pages' (SearchPage.ps1's keys), but not its LDAP search: the search
# here matches what was read (Test-DhcpMatch). The rail's edge is dragged to widen or narrow it (Initialize-DhcpRailSize).
# The two grids (leases and reservations have different columns) are each a page hashtable as SearchPage.ps1 describes them,
# so that their columns (shown or hidden, moved, resized, kept), their column filters, Exporter and Copier les lignes are
# SearchPage's own; the search, the count and the empty grid are not.
# Dot-sourced by the main script, after GroupPage.ps1; uses Dhcp.ps1's reads and ComputerDetails.ps1's Propriétés.
#
# Control names double as UI Automation ids for tests\Test-RepereUI.ps1.

# The two grids as pages (SearchPage.ps1's keys): the leases' (control names dhcp_…) and the reservations' (dhcpr_…). Their
# Hidden columns are those shown on request (Colonnes): Serveur and Étendue show on their own in a search's results (Forced).
# The filter box is the page's, one for both, and its text is each one's Filter. Count is what draws the count and the empty
# grid, which here also says the scope.
$script:DhcpLeasePage = @{
    Root = $null; Prefix = 'dhcp'; Rows = $null; View = $null; NameRows = $null; Filter = ''; MultiDomain = $false; Errors = $null
    Setting = 'DhcpLeaseColumns'; SearchSetting = 'DhcpLeases'; Hidden = 'HostName', 'Description', 'Server', 'ScopeName'
    Forced = { if ($script:DhcpPage.Query) { 'Server', 'ScopeName' } }
    Count = 'Update-DhcpCount'
    # Expire as a date, as the other pages export theirs: « dans 6 jours » is only true the day it's read. Empty for a lease
    # that never ends (a reservation's), as a password that never expires is.
    Export = @{ Title = (Tr 'Exporter les baux'); FileName = (Tr 'Repere_dhcp_baux_{0:yyyy-MM-dd}.csv')
                Fields = @{ AddressKey = @{ Value = 'IPAddress' }; MacKey = @{ Value = 'MAC' }; Expires = @{ Value = {
                    param($Row)
                    if ($null -ne $Row.Expires) { ([datetime]$Row.Expires).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) }
                } } }; Last = @() }
    # What each column's filter reads: the address and the MAC as shown, not their sort keys.
    FilterSpecs = { @{ Name = @{ Mode = 'Text' }; AddressKey = @{ Mode = 'Text'; Property = 'IPAddress' }; MacKey = @{ Mode = 'Text'; Property = 'MAC' }
                       Expires = @{ Mode = 'Text'; Property = 'ExpiresText' }; HostName = @{ Mode = 'Text' } } }
    ColumnFilter = $null
    Columns = @{ ByKey = [ordered]@{}; Shown = @{}; Items = @{}; Default = $null; Loaded = ''; Updating = $false; Menu = $null }
}
$script:DhcpReservationPage = @{
    Root = $null; Prefix = 'dhcpr'; Rows = $null; View = $null; NameRows = $null; Filter = ''; MultiDomain = $false; Errors = $null
    Setting = 'DhcpReservationColumns'; SearchSetting = 'DhcpReservations'; Hidden = 'Server', 'ScopeName'
    Forced = { if ($script:DhcpPage.Query) { 'Server', 'ScopeName' } }
    Count = 'Update-DhcpCount'
    Export = @{ Title = (Tr 'Exporter les réservations'); FileName = (Tr 'Repere_dhcp_reservations_{0:yyyy-MM-dd}.csv')
                Fields = @{ AddressKey = @{ Value = 'IPAddress' }; MacKey = @{ Value = 'MAC' } }; Last = @() }
    FilterSpecs = { @{ Name = @{ Mode = 'Text' }; AddressKey = @{ Mode = 'Text'; Property = 'IPAddress' }; MacKey = @{ Mode = 'Text'; Property = 'MAC' } } }
    ColumnFilter = $null
    Columns = @{ ByKey = [ordered]@{}; Shown = @{}; Items = @{}; Default = $null; Loaded = ''; Updating = $false; Menu = $null }
}

# The page once built (Initialize-DhcpPage) and what it knows:
#   Root, Shown, Started   its window part, whether its tab is the one shown, whether its first read was asked.
#   Mode                   'Leases' or 'Reservations': which grid shows.
#   ModuleProblem, ListProblem, ListReading   why DHCP can't be read here, why the servers couldn't be listed, a list under way.
#   Servers, Saved, Added  the servers AD authorizes (Get-DhcpServerList's), the names of those added (lower case, as saved)
#                          and of those to read (Update-DhcpGroup: the ones added, or all on a small site, and their partners).
#   NoFqdn                 AD's entries that aren't named by a DNS name (Get-DhcpServerList's): said in a note under the rail
#                          and in Ajouter des serveurs…, never asked.
#   ChoiceRead             Saved was read from parametres.json (the first load): from then on the page's own is the choice,
#                          even when saving it failed, and Actualiser doesn't read the file again.
#   Groups, Selected       the rail's groups (Merge-DhcpServerScope's) and the scope chosen (Get-DhcpScopeKey).
#   Query, Typed           the search under way (trimmed) and the box's text, which becomes the query after a pause.
#   Queue, Epoch, Plan     the reads to make (New-DhcpQueue); the count of Actualiser's, a read of an earlier one is dropped;
#                          what Actualiser reads again (Get-DhcpRefreshPlan).
#   ADCache, ADPending, ADProblems   AD's answer for each name (a hashtable, so whatever its case), the names being asked, the
#                          domains that failed.
#   ADBusy, ADWanted       a lookup of AD is under way (only one at a time: a broad search draws its rows again every second and
#                          would otherwise take all the search runspaces), and another was asked for meanwhile.
#   ReadVersion, Model, RailKey      what changed since the rows were worked out (Get-DhcpViewRow keeps them while it
#                          hasn't), and the rail's structure as last built, so a read that changes none of it builds
#                          nothing again.
#   RailBlocks, RailOrder  each group's block of the rail by its Id (Key: its structure, Block, Scopes: their keys), and the
#                          groups' order: a group whose structure didn't change keeps its block (Update-DhcpRail).
#   RailItems, RailState   the rail's scope buttons by key, and what each shows (a change of hits, of the scope chosen or of
#                          a percent updates the button in place); ScopeWords, the words they're read out with (Get-DhcpScopeWord).
#   RailFocus              what had the keys in the rail when Actualiser emptied it (Get-DhcpRailFocus's), until it's back in it
#                          (Restore-DhcpRailFocus).
#   RailFind               the search for which the rail has scrolled to the first scope whose name or prefix holds the text, so a
#                          scope that arrives later doesn't move the rail under the hand that is scrolling it.
#   RailPinned             the header of the server whose scopes are scrolled, held at the top of the rail (Update-DhcpRailPin).
#   SearchMemo             what each scope's read matched for the query (Get-DhcpSearchResult's Memo): a scope that arrives
#                          is matched once, not with all the others at each arrival; Gave and Kept, the rows on which the reads' index gave up\r
#                          for it or didn't.
#   SearchTimer, FilterTimer         the pause before a search starts; the one before a long list is filtered.
#   RowsAt, RowTimer       when the grid's rows were last replaced, and the one-shot timer that brings the rows a search found
#                          meanwhile (Test-DhcpRowRedraw).
#   Timing                 how long the search or the scope shown took (New-DhcpTiming's): « en 1 234 ms » under the grid.
#   InQueue, QueueAgain, ViewAgain   Invoke-DhcpQueue is running (a start that fails is handled inside it, which asks for the
#                          queue again: that only says another round is wanted), and a redraw asked meanwhile, made once it's done.
#   SplitterFocus          what had the keys when the mouse took the rail's edge, which gets them back (Initialize-DhcpRailSize).
#   Leases, Reservations   the two grids' pages; each also has NameRows, the rows it shows by the name AD is asked for
#                          (Get-DhcpNameRow).
$script:DhcpPage = @{
    Root = $null; Shown = $false; Started = $false; Mode = 'Leases'
    ModuleProblem = ''; ListProblem = ''; ListReading = $false; Servers = @(); NoFqdn = @(); Saved = @(); Added = @(); ChoiceRead = $false
    Groups = @(); Selected = $null; Query = ''; Typed = ''
    Queue = $null; Epoch = 0; Plan = @{}; InQueue = $false; QueueAgain = $false; ViewAgain = $false
    ADCache = @{}; ADPending = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase); ADProblems = @(); ADBusy = $false; ADWanted = $false
    ReadVersion = 0; Model = $null; ModelKey = ''; RailKey = ''; RailBlocks = @{}; RailOrder = @(); RailItems = @{}; RailState = @{}; RailFind = ''; RailFocus = $null; RailPinned = $null; ScopeWords = $null
    SearchMemo = @{ Query = ''; ByScope = @{} }; SearchTimer = $null; FilterTimer = $null; RowsAt = [datetime]::MinValue; RowTimer = $null; Timing = $null
    SplitterFocus = $null
    Leases = $script:DhcpLeasePage; Reservations = $script:DhcpReservationPage
}

# The rail's width: Default until it's changed, never under Least nor over Most; Right is what the other side keeps whatever the window's
# width (its buttons in the widest font, and a filter box still usable), Gap the space between the two, where its edge is dragged.
$script:DhcpRailSize = @{ Default = 300.0; Least = 220.0; Most = 600.0; Right = 640.0; Gap = 16.0 }

# A grid (Get-DhcpGridXaml gives each its prefix: dhcp for the leases, dhcpr for the reservations). Their columns' keys are
# their SortMemberPath, which Initialize-PageColumn keeps the layout by. The state's chip is bound to the state's raw value
# (State, InUse), not to its text, which is in the language of the run.
$script:DhcpGridCommonXaml = @'
        <DataGrid x:Name="@P@_grid" AutoGenerateColumns="False" IsReadOnly="True" CanUserSortColumns="True" CanUserResizeColumns="True" CanUserReorderColumns="False"
                  CanUserAddRows="False" CanUserDeleteRows="False" SelectionMode="Extended" SelectionUnit="FullRow" HeadersVisibility="Column"
                  GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="{DynamicResource R.Border}" Background="Transparent" RowBackground="Transparent"
                  Foreground="{DynamicResource R.Text}" BorderThickness="0" RowHeight="{DynamicResource R.RowHeight}" Margin="1" @VISIBILITY@
                  CellStyle="{StaticResource Grid.Cell}" ColumnHeaderStyle="{StaticResource Grid.Header}"
                  EnableRowVirtualization="True" VirtualizingPanel.VirtualizationMode="Recycling">
          <DataGrid.RowStyle>
            <!-- What a screen reader says of a row: its address and name, not every property of its object. -->
            <Style TargetType="DataGridRow" BasedOn="{StaticResource Grid.Row}">
              <Setter Property="AutomationProperties.Name">
                <Setter.Value><MultiBinding StringFormat="{}{0} {1}"><Binding Path="IPAddress"/><Binding Path="Name"/></MultiBinding></Setter.Value>
              </Setter>
            </Style>
          </DataGrid.RowStyle>
          <DataGrid.Columns>
            <DataGridTemplateColumn Header="État" SortMemberPath="StateText" Width="105" MinWidth="90"><!--@CELL:StateText@-->
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <!-- The state as a chip: Réservé in the accent, Expiré muted, Refusé and Offert in amber. -->
                  <Border HorizontalAlignment="Left" VerticalAlignment="Center" Margin="12,0" Padding="9,1" CornerRadius="9" BorderThickness="1">
                    <Border.Style>
                      <Style TargetType="Border">
                        <Setter Property="Background" Value="{DynamicResource R.Control}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
                        <Setter Property="TextElement.Foreground" Value="{DynamicResource R.Text}"/>
                        <Style.Triggers>
<!--@STATETRIGGERS@-->
                        </Style.Triggers>
                      </Style>
                    </Border.Style>
                    <TextBlock x:Name="CellTextBlock" Text="{Binding StateText}" FontSize="12"/>
                  </Border>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <!-- The name: bold, or a muted dash for a lease that has none. -->
            <DataGridTemplateColumn Header="Nom" SortMemberPath="Name" Width="1.4*" MinWidth="120"><!--@CELL:Name@-->
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <TextBlock>
                    <TextBlock.Style>
                      <Style TargetType="TextBlock" BasedOn="{StaticResource Grid.Text.Strong}">
                        <Setter Property="Text" Value="{Binding Name}"/>
                        <Style.Triggers>
                          <DataTrigger Binding="{Binding Name}" Value="">
                            <Setter Property="Text" Value="—"/><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/><Setter Property="FontStyle" Value="Italic"/>
                          </DataTrigger>
                        </Style.Triggers>
                      </Style>
                    </TextBlock.Style>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <DataGridTextColumn Header="Adresse IP" Binding="{Binding IPAddress}" SortMemberPath="AddressKey" Width="125" MinWidth="105" ElementStyle="{StaticResource Grid.Text}"><!--@CELL:IPAddress@--></DataGridTextColumn>
            <DataGridTextColumn Header="Adresse MAC" Binding="{Binding MAC}" SortMemberPath="MacKey" Width="155" MinWidth="140" FontFamily="Consolas" ElementStyle="{StaticResource Grid.Text}"><!--@CELL:MAC@--></DataGridTextColumn>
<!--@EXTRACOLUMNS@-->
            <DataGridTemplateColumn Header="Emplacement AD" SortMemberPath="ADText" Width="1.6*" MinWidth="130"><!--@CELL:ADText@-->
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <!-- Where the name is in AD, once looked up: « … » meanwhile, nothing for a name there's none to look up, muted for
                       a computer AD doesn't have, in red for a disabled one. -->
                  <TextBlock>
                    <TextBlock.Style>
                      <Style TargetType="TextBlock" BasedOn="{StaticResource Grid.Text}">
                        <Setter Property="Text" Value="{Binding ADText}"/><Setter Property="ToolTip" Value="{Binding ADText}"/>
                        <Style.Triggers>
                          <DataTrigger Binding="{Binding ADKind}" Value=""><Setter Property="Text" Value="…"/><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/><Setter Property="ToolTip" Value="{x:Null}"/></DataTrigger>
                          <DataTrigger Binding="{Binding ADKind}" Value="Absent"><Setter Property="Foreground" Value="{DynamicResource R.Muted}"/><Setter Property="FontStyle" Value="Italic"/></DataTrigger>
                          <DataTrigger Binding="{Binding ADKind}" Value="Disabled"><Setter Property="Foreground" Value="{DynamicResource R.DangerText}"/></DataTrigger>
                        </Style.Triggers>
                      </Style>
                    </TextBlock.Style>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <DataGridTextColumn Header="Serveur" Binding="{Binding Server}" SortMemberPath="Server" Width="*" MinWidth="110" ElementStyle="{StaticResource Grid.Text}"><!--@CELL:Server@--></DataGridTextColumn>
            <DataGridTextColumn Header="Étendue" Binding="{Binding ScopeName}" SortMemberPath="ScopeName" Width="*" MinWidth="110" ElementStyle="{StaticResource Grid.Text}"><!--@CELL:ScopeName@--></DataGridTextColumn>
          </DataGrid.Columns>
          <DataGrid.ContextMenu>
            <ContextMenu>
              <MenuItem x:Name="@P@_menu_open" Header="Ouvrir l'ordinateur" FontWeight="{DynamicResource R.FontWeightStrong}"><MenuItem.Icon>{{icon:monitor}}</MenuItem.Icon></MenuItem>
              <Separator/>
              <!-- The copies in a submenu, as on the other pages. -->
              <MenuItem x:Name="@P@_menu_group_copy" Header="Copier" HeaderTemplate="{StaticResource Menu.GroupHeader}"><MenuItem.Icon>{{icon:copy}}</MenuItem.Icon>
                <MenuItem x:Name="@P@_menu_copy_ip" Header="Copier l'adresse IP" InputGestureText="Ctrl+C"><MenuItem.Icon>{{icon:copy}}</MenuItem.Icon></MenuItem>
                <MenuItem x:Name="@P@_menu_copy_mac" Header="Copier l'adresse MAC"/>
                <MenuItem x:Name="@P@_menu_copy_name" Header="Copier le nom"/>
                <MenuItem x:Name="@P@_menu_copy_rows" Header="Copier les lignes"><MenuItem.InputGestureText>Ctrl+Maj+C</MenuItem.InputGestureText></MenuItem>
              </MenuItem>
            </ContextMenu>
          </DataGrid.ContextMenu>
        </DataGrid>
'@

# The state chip's colors, by the lease's State: the default is Actif. The reservation's, by InUse.
$script:DhcpLeaseTriggers = @'
                          <DataTrigger Binding="{Binding State}" Value="ActiveReservation">
                            <Setter Property="Background" Value="{DynamicResource R.Selection}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Accent}"/>
                            <Setter Property="TextElement.Foreground" Value="{DynamicResource R.AccentText}"/>
                          </DataTrigger>
                          <DataTrigger Binding="{Binding State}" Value="Expired">
                            <Setter Property="Background" Value="Transparent"/><Setter Property="TextElement.Foreground" Value="{DynamicResource R.Muted}"/>
                          </DataTrigger>
                          <DataTrigger Binding="{Binding State}" Value="Declined">
                            <Setter Property="Background" Value="{DynamicResource R.WarnBg}"/><Setter Property="BorderBrush" Value="{DynamicResource R.WarnBorder}"/>
                            <Setter Property="TextElement.Foreground" Value="{DynamicResource R.WarnText}"/>
                          </DataTrigger>
                          <DataTrigger Binding="{Binding State}" Value="Offered">
                            <Setter Property="Background" Value="{DynamicResource R.WarnBg}"/><Setter Property="BorderBrush" Value="{DynamicResource R.WarnBorder}"/>
                            <Setter Property="TextElement.Foreground" Value="{DynamicResource R.WarnText}"/>
                          </DataTrigger>
'@
$script:DhcpReservationTriggers = @'
                          <DataTrigger Binding="{Binding InUse}" Value="False">
                            <Setter Property="Background" Value="Transparent"/><Setter Property="TextElement.Foreground" Value="{DynamicResource R.Muted}"/>
                          </DataTrigger>
'@
# The columns that differ: the leases' Nom d'hôte, Expire (in amber once past, muted for « jamais ») and Description; the
# reservations' Description. Nom d'hôte and Description are hidden until chosen in Colonnes (a lease's host name is its name's
# whole form, its description is seldom set).
$script:DhcpLeaseColumnsXaml = @'
            <DataGridTemplateColumn Header="Expire" SortMemberPath="Expires" Width="*" MinWidth="110"><!--@CELL:ExpiresText@-->
              <DataGridTemplateColumn.CellTemplate>
                <DataTemplate>
                  <TextBlock>
                    <TextBlock.Style>
                      <Style TargetType="TextBlock" BasedOn="{StaticResource Grid.Text}">
                        <Setter Property="Text" Value="{Binding ExpiresText}"/>
                        <Style.Triggers>
                          <DataTrigger Binding="{Binding Late}" Value="True"><Setter Property="Foreground" Value="{DynamicResource R.WarnText}"/></DataTrigger>
                          <DataTrigger Binding="{Binding Never}" Value="True"><Setter Property="Foreground" Value="{DynamicResource R.Muted}"/></DataTrigger>
                        </Style.Triggers>
                      </Style>
                    </TextBlock.Style>
                  </TextBlock>
                </DataTemplate>
              </DataGridTemplateColumn.CellTemplate>
            </DataGridTemplateColumn>
            <DataGridTextColumn Header="Nom d'hôte" Binding="{Binding HostName}" SortMemberPath="HostName" Width="*" MinWidth="120" ElementStyle="{StaticResource Grid.Text}"><!--@CELL:HostName@--></DataGridTextColumn>
            <DataGridTextColumn Header="Description" Binding="{Binding Description}" SortMemberPath="Description" Width="1.4*" MinWidth="120" ElementStyle="{StaticResource Grid.Text}"><!--@CELL:Description@--></DataGridTextColumn>
'@
$script:DhcpReservationColumnsXaml = @'
            <DataGridTextColumn Header="Description" Binding="{Binding Description}" SortMemberPath="Description" Width="1.4*" MinWidth="120" ElementStyle="{StaticResource Grid.Text}"><!--@CELL:Description@--></DataGridTextColumn>
'@

function Get-DhcpNoFqdnXaml([string]$Id) {
    # What a note of AD's entries without a FQDN holds (Set-DhcpNoFqdnNote): its text, in a scroll of its own once Tout
    # afficher names them (fifty would otherwise push the rest away), and that button.
    @"
<ScrollViewer MaxHeight="150" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False">
  <TextBlock x:Name="$($Id)_note" Style="{StaticResource Txt.Muted}" FontSize="12" TextWrapping="Wrap"/>
</ScrollViewer>
<Button x:Name="$($Id)_more" Style="{StaticResource Btn.Ghost}" HorizontalAlignment="Left" Margin="-8,2,0,0" Padding="8,2" MinHeight="0" FontSize="12"
        Foreground="{DynamicResource R.AccentText}" Visibility="Collapsed"/>
"@
}

function Get-DhcpCellStyleXaml([string]$Column, [string]$Property) {
    # The style of a column's cells: what a screen reader says of one, the text it shows (« — » for none, « … » for a name AD
    # wasn't asked for yet). Without it, WPF says every property of the row's object. $Column: DataGridTextColumn or
    # DataGridTemplateColumn.
    $waiting = if ($Property -eq 'ADText') { '<DataTrigger Binding="{Binding ADKind}" Value=""><Setter Property="AutomationProperties.Name" Value="…"/></DataTrigger>' }
    "<$Column.CellStyle><Style TargetType=`"DataGridCell`" BasedOn=`"{StaticResource Grid.Cell}`"><Setter Property=`"AutomationProperties.Name`" Value=`"{Binding $Property}`"/>" +
    "<Style.Triggers><DataTrigger Binding=`"{Binding $Property}`" Value=`"`"><Setter Property=`"AutomationProperties.Name`" Value=`"—`"/></DataTrigger>$waiting</Style.Triggers></Style></$Column.CellStyle>"
}

function Get-DhcpGridXaml {
    # One of the two grids' XAML: Prefix dhcp (the leases) or dhcpr (the reservations, collapsed until chosen).
    param([Parameter(Mandatory)] [ValidateSet('dhcp', 'dhcpr')] [string]$Prefix)
    $leases = $Prefix -eq 'dhcp'
    $xaml = $script:DhcpGridCommonXaml.Replace('@P@', $Prefix).Replace('@VISIBILITY@', $(if ($leases) { '' } else { 'Visibility="Collapsed"' })).
        Replace('<!--@STATETRIGGERS@-->', $(if ($leases) { $script:DhcpLeaseTriggers } else { $script:DhcpReservationTriggers })).
        Replace('<!--@EXTRACOLUMNS@-->', $(if ($leases) { $script:DhcpLeaseColumnsXaml } else { $script:DhcpReservationColumnsXaml }))
    [regex]::Replace($xaml, '(?m)<(DataGrid(?:Text|Template)Column) ([^\n]*)<!--@CELL:(\w+)@-->', { param($m) "<$($m.Groups[1].Value) $($m.Groups[2].Value)$(Get-DhcpCellStyleXaml $m.Groups[1].Value $m.Groups[3].Value)" })
}

$script:DhcpPageXamlTemplate = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Grid.Resources>
    <!-- A scope of the rail: flat, the theme's selection color once chosen (the code sets its Background), the hover color
         under the mouse. -->
    <Style x:Key="Dhcp.Scope" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
      <Setter Property="BorderThickness" Value="0"/><Setter Property="Padding" Value="10,7"/><Setter Property="Margin" Value="0,1"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Back" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Back" Property="Background" Value="{DynamicResource R.ControlHover}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Grid.Resources>

  <Grid x:Name="dhcp_main">
    <DockPanel>
      <Border DockPanel.Dock="Bottom" Padding="{DynamicResource R.StatusPadding}">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel Orientation="Horizontal">
            <TextBlock x:Name="dhcp_count" Style="{StaticResource Txt.Muted}" FontSize="12"/>
            <TextBlock x:Name="dhcp_time" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="4,0,0,0"/>
            <TextBlock x:Name="dhcpr_time" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="4,0,0,0"/>
          </StackPanel>
          <!-- The domains AD couldn't answer for: the names of their computers aren't looked up, which the column leaves empty. -->
          <TextBlock x:Name="dhcp_ad_note" Grid.Column="1" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="12,0,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
          <TextBlock Grid.Column="2" Margin="16,0,0,0" Style="{StaticResource Txt.Faint}" FontSize="12" Text="Clic droit sur une ligne : toutes les actions"/>
        </Grid>
      </Border>

      <Grid x:Name="dhcp_body" Margin="{DynamicResource R.ActionRowMargin}">
        <!-- The rail's width and its bounds are set in code (Initialize-DhcpRailSize). -->
        <Grid.ColumnDefinitions><ColumnDefinition x:Name="dhcp_rail_column"/><ColumnDefinition x:Name="dhcp_rail_gap"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>

        <!-- The rail: the search, the servers with their scopes, and when they were read. -->
        <Border Style="{StaticResource Card}" Padding="12" Margin="0,0,0,0">
          <DockPanel>
            <Grid DockPanel.Dock="Bottom" Margin="0,8,0,0">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <TextBlock x:Name="dhcp_rail_footer" Style="{StaticResource Txt.Muted}" FontSize="12" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
              <Button x:Name="dhcp_refresh" Grid.Column="1" Height="{DynamicResource R.ControlHeight}" Margin="8,0,0,0" ToolTip="Lire de nouveau les serveurs ajoutés (F5)">
                <StackPanel Orientation="Horizontal">{{icon:refresh:14}}<TextBlock Text="Actualiser" Margin="6,0,0,0"/></StackPanel>
              </Button>
            </Grid>
            <!-- AD's entries without a FQDN, never read (Set-DhcpNoFqdnNote): above the footer, out of the servers' scroll. -->
            <StackPanel x:Name="dhcp_nofqdn" DockPanel.Dock="Bottom" Margin="0,8,0,0" Visibility="Collapsed">
              <!--@NOFQDN@-->
            </StackPanel>
            <Border DockPanel.Dock="Top" Style="{StaticResource Field}" Height="{DynamicResource R.BarHeight}" Margin="0,0,0,6">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <Border Margin="12,0,2,0" TextElement.Foreground="{DynamicResource R.Accent}">{{icon:search:15}}</Border>
                <TextBox x:Name="dhcp_query" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="IP, MAC ou nom, serveurs ajoutés"
                         ToolTip="Une adresse IP, une adresse MAC ou un nom, dans les serveurs ajoutés (Ctrl+F)" AutomationProperties.Name="Chercher dans les serveurs DHCP ajoutés"/>
                <Button x:Name="dhcp_query_clear" Grid.Column="2" Style="{StaticResource Btn.Mini}" Margin="0,0,5,0" Visibility="Collapsed" ToolTip="Effacer la recherche (Échap)" AutomationProperties.Name="Effacer la recherche">
                  {{icon:x:14}}
                </Button>
              </Grid>
            </Border>
            <!-- Above the servers, out of their scroll: in sight however many there are. -->
            <Button x:Name="dhcp_add" DockPanel.Dock="Top" HorizontalAlignment="Left" Height="{DynamicResource R.ControlHeight}" Margin="0,2,0,8" Visibility="Collapsed"
                    ToolTip="Choisir d'autres serveurs DHCP de l'AD à lire">
              <StackPanel Orientation="Horizontal">{{icon:plus:14}}<TextBlock Text="Ajouter des serveurs…" Margin="6,0,0,0"/></StackPanel>
            </Button>
            <ScrollViewer x:Name="dhcp_rail_scroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <!-- One Tab stop for the whole rail, the arrows going from a server's Retirer or a scope to the next: with a
                   thousand scopes, a Tab for each would be a thousand to reach the grid. -->
              <StackPanel x:Name="dhcp_rail" KeyboardNavigation.TabNavigation="Once" KeyboardNavigation.DirectionalNavigation="Contained"/>
            </ScrollViewer>
          </DockPanel>
        </Border>

        <!-- The rail's edge, dragged or moved with ← and →: the whole gap takes the mouse, a short grip shows where. -->
        <GridSplitter x:Name="dhcp_splitter" Grid.Column="1" HorizontalAlignment="Stretch" VerticalAlignment="Stretch" ResizeDirection="Columns" ResizeBehavior="PreviousAndNext"
                      KeyboardIncrement="16" AutomationProperties.Name="Largeur de la liste des serveurs">
          <!-- Around the grip, not FocusRing around the gap: that one covers the first letters of the title. -->
          <GridSplitter.FocusVisualStyle>
            <Style>
              <Setter Property="Control.Template">
                <Setter.Value>
                  <ControlTemplate><Rectangle Width="14" Height="46" RadiusX="7" RadiusY="7" Stroke="{DynamicResource R.Accent}" StrokeThickness="2" HorizontalAlignment="Center" VerticalAlignment="Center"/></ControlTemplate>
                </Setter.Value>
              </Setter>
            </Style>
          </GridSplitter.FocusVisualStyle>
          <GridSplitter.Template>
            <ControlTemplate TargetType="GridSplitter">
              <Border Background="Transparent">
                <Border x:Name="Grip" Width="4" Height="36" CornerRadius="2" HorizontalAlignment="Center" VerticalAlignment="Center" Background="{DynamicResource R.BorderStrong}"/>
              </Border>
              <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Grip" Property="Background" Value="{DynamicResource R.Accent}"/></Trigger>
                <Trigger Property="IsDragging" Value="True"><Setter TargetName="Grip" Property="Background" Value="{DynamicResource R.Accent}"/></Trigger>
              </ControlTemplate.Triggers>
            </ControlTemplate>
          </GridSplitter.Template>
        </GridSplitter>

        <DockPanel Grid.Column="2">
          <!-- The scope's name (or the search), what it holds, and the selection with what can be done to it. -->
          <Grid DockPanel.Dock="Top" Margin="0,0,0,10">
            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <StackPanel>
              <TextBlock x:Name="dhcp_title" FontSize="18" FontWeight="{DynamicResource R.FontWeightTitle}" TextTrimming="CharacterEllipsis"/>
              <TextBlock x:Name="dhcp_subtitle" Style="{StaticResource Txt.Muted}" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/>
            </StackPanel>
            <TextBlock x:Name="dhcp_selection" Grid.Column="1" Style="{StaticResource Txt.Muted}" VerticalAlignment="Center" Margin="12,0,0,0" Text="Aucune sélection"/>
            <Button x:Name="dhcp_open" Grid.Column="2" Height="{DynamicResource R.ControlHeight}" Margin="12,0,0,0" IsEnabled="False" ToolTip="Les Propriétés de l'ordinateur de cette ligne (double-clic)" ToolTipService.ShowOnDisabled="True">
              <StackPanel Orientation="Horizontal">{{icon:monitor}}<TextBlock Text="Ouvrir l'ordinateur" Margin="8,0,0,0"/></StackPanel>
            </Button>
            <Button x:Name="dhcp_copy" Grid.Column="3" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" IsEnabled="False" ToolTip="Copier l'adresse IP (Ctrl+C)" AutomationProperties.Name="Copier l'adresse IP">{{icon:copy}}</Button>
          </Grid>

          <!-- How full the scope is: leases, reservations, what's free. Not for a search, nor for a scope turned off. -->
          <Border x:Name="dhcp_strip" DockPanel.Dock="Top" Style="{StaticResource Card}" Padding="14,10" Margin="0,0,0,10" Visibility="Collapsed">
            <StackPanel>
              <!-- The bar's track is the control's color with an outline: R.Border alone is as light as the fill in the high-contrast themes. -->
              <Border Height="10" CornerRadius="5" ClipToBounds="True" Background="{DynamicResource R.Control}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition x:Name="dhcp_strip_col_leases" Width="0*"/><ColumnDefinition x:Name="dhcp_strip_col_reserved" Width="0*"/><ColumnDefinition x:Name="dhcp_strip_col_free" Width="1*"/>
                  </Grid.ColumnDefinitions>
                  <Border Background="{DynamicResource R.Accent}"/>
                  <Border Grid.Column="1" Background="{DynamicResource R.SuccessText}"/>
                </Grid>
              </Border>
              <Grid Margin="0,8,0,0">
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <StackPanel Orientation="Horizontal">
                  <Border Width="9" Height="9" CornerRadius="5" Background="{DynamicResource R.Accent}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock x:Name="dhcp_strip_leases" FontWeight="{DynamicResource R.FontWeightStrong}"/>
                  <Border Width="9" Height="9" CornerRadius="5" Background="{DynamicResource R.SuccessText}" VerticalAlignment="Center" Margin="22,0,6,0"/>
                  <TextBlock x:Name="dhcp_strip_reserved" FontWeight="{DynamicResource R.FontWeightStrong}"/>
                  <TextBlock x:Name="dhcp_strip_free" Style="{StaticResource Txt.Muted}" Margin="22,0,0,0"/>
                </StackPanel>
                <TextBlock x:Name="dhcp_strip_percent" Grid.Column="1" Style="{StaticResource Txt.Muted}" HorizontalAlignment="Right"/>
              </Grid>
            </StackPanel>
          </Border>

          <Grid DockPanel.Dock="Top" Margin="0,0,0,10">
            <Grid.ColumnDefinitions>
              <!-- The filter box gives way when the window is narrow; past its MaxWidth, the gap before the buttons grows. -->
              <ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="1000*" MaxWidth="230"/>
            </Grid.ColumnDefinitions>
            <!-- Baux or Réservations: each says how many it holds (the hits of a search). -->
            <Border BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="6" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0">
              <StackPanel Orientation="Horizontal">
                <RadioButton x:Name="dhcp_mode_leases" GroupName="dhcp_mode" Style="{StaticResource Toggle.Seg}" Tag="5,0,0,5" Padding="14,0" IsChecked="True" Content="Baux"/>
                <RadioButton x:Name="dhcp_mode_reservations" GroupName="dhcp_mode" Style="{StaticResource Toggle.Seg}" Tag="0,5,5,0" Padding="14,0" Content="Réservations"/>
              </StackPanel>
            </Border>
            <StackPanel Grid.Column="2" Orientation="Horizontal">
              <Button x:Name="dhcp_export" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" IsEnabled="False" ToolTip="Enregistrer les lignes affichées en CSV (pour Excel)" ToolTipService.ShowOnDisabled="True">
                <StackPanel Orientation="Horizontal">{{icon:download}}<TextBlock Text="Exporter" Margin="8,0,0,0"/></StackPanel>
              </Button>
              <Button x:Name="dhcp_columns" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" ToolTip="Afficher ou masquer des colonnes (ou clic droit sur un en-tête)">
                <StackPanel Orientation="Horizontal">{{icon:columns}}<TextBlock Text="Colonnes" Margin="8,0,0,0"/></StackPanel>
              </Button>
              <Button x:Name="dhcpr_columns" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" Visibility="Collapsed" ToolTip="Afficher ou masquer des colonnes (ou clic droit sur un en-tête)">
                <StackPanel Orientation="Horizontal">{{icon:columns}}<TextBlock Text="Colonnes" Margin="8,0,0,0"/></StackPanel>
              </Button>
              <ToggleButton x:Name="dhcp_column_filters" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" ToolTip="Afficher ou masquer les filtres dans les en-têtes des colonnes">
                <StackPanel Orientation="Horizontal">{{icon:filter}}<TextBlock x:Name="dhcp_column_filters_text" Text="Filtres" Margin="8,0,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="dhcpr_column_filters" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" Visibility="Collapsed" ToolTip="Afficher ou masquer les filtres dans les en-têtes des colonnes">
                <StackPanel Orientation="Horizontal">{{icon:filter}}<TextBlock x:Name="dhcpr_column_filters_text" Text="Filtres" Margin="8,0,0,0"/></StackPanel>
              </ToggleButton>
            </StackPanel>
            <Border Grid.Column="3" Style="{StaticResource Field}" Height="{DynamicResource R.ControlHeight}">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:filter:14}}</Border>
                <TextBox x:Name="dhcp_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Filtrer les résultats"/>
              </Grid>
            </Border>
          </Grid>

          <Border Style="{StaticResource Card}" Margin="0,0,0,10">
            <Grid>
<!--@GRIDS@-->
              <!-- Why there's no row: no server added, nothing found, a scope that's off or couldn't be read. -->
              <StackPanel x:Name="dhcp_empty" HorizontalAlignment="Center" VerticalAlignment="Center" IsHitTestVisible="False" MaxWidth="460">
                <Border HorizontalAlignment="Center" TextElement.Foreground="{DynamicResource R.Faint}">{{icon:network:26}}</Border>
                <TextBlock x:Name="dhcp_empty_text" Style="{StaticResource Txt.Muted}" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,10,0,0"/>
              </StackPanel>
            </Grid>
          </Border>
        </DockPanel>
      </Grid>
    </DockPanel>
  </Grid>

  <!-- DHCP can't be read at all: the one line that says why, and Actualiser to try again. -->
  <Grid x:Name="dhcp_message" Visibility="Collapsed">
    <StackPanel HorizontalAlignment="Center" VerticalAlignment="Center" MaxWidth="520">
      <Border HorizontalAlignment="Center" TextElement.Foreground="{DynamicResource R.Faint}">{{icon:network:26}}</Border>
      <TextBlock x:Name="dhcp_message_text" Style="{StaticResource Txt.Muted}" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,10,0,0"/>
      <Button x:Name="dhcp_message_refresh" HorizontalAlignment="Center" Height="{DynamicResource R.ControlHeight}" Margin="0,14,0,0" ToolTip="Lire de nouveau les serveurs ajoutés (F5)">
        <StackPanel Orientation="Horizontal">{{icon:refresh:14}}<TextBlock Text="Actualiser" Margin="6,0,0,0"/></StackPanel>
      </Button>
    </StackPanel>
  </Grid>
</Grid>
'@
$script:DhcpPageXaml = $script:DhcpPageXamlTemplate.Replace('<!--@GRIDS@-->', ((Get-DhcpGridXaml 'dhcp') + [Environment]::NewLine + (Get-DhcpGridXaml 'dhcpr'))).
    Replace('<!--@NOFQDN@-->', (Get-DhcpNoFqdnXaml 'dhcp_nofqdn'))

# One scope of the rail, made for each (New-DhcpScopeItem): its name and how full it is (or its hits), the bar, its prefix.
$script:DhcpScopeItemXaml = @'
<Button xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <StackPanel>
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <TextBlock x:Name="scope_name" FontWeight="{DynamicResource R.FontWeightStrong}" TextTrimming="CharacterEllipsis"/>
      <TextBlock x:Name="scope_count" Grid.Column="1" Margin="8,0,0,0" FontSize="12"/>
      <Border x:Name="scope_hits" Grid.Column="1" Margin="8,0,0,0" CornerRadius="9" Padding="8,0" Visibility="Collapsed" Background="{DynamicResource R.Accent}">
        <TextBlock x:Name="scope_hits_text" FontSize="12" FontWeight="{DynamicResource R.FontWeightStrong}" Foreground="{DynamicResource R.OnAccent}"/>
      </Border>
    </Grid>
    <Border Height="7" CornerRadius="3.5" Margin="0,5,0,4" ClipToBounds="True" Background="{DynamicResource R.Control}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition x:Name="scope_fill" Width="0*"/><ColumnDefinition x:Name="scope_rest" Width="1*"/></Grid.ColumnDefinitions>
        <Border x:Name="scope_bar"/>
      </Grid>
    </Border>
    <StackPanel Orientation="Horizontal">
      <TextBlock x:Name="scope_prefix" FontFamily="Consolas" FontSize="12" Foreground="{DynamicResource R.Muted}"/>
      <TextBlock x:Name="scope_off" FontSize="12" Margin="8,0,0,0" Foreground="{DynamicResource R.Faint}" Visibility="Collapsed"/>
    </StackPanel>
  </StackPanel>
</Button>
'@

# ---- Pure functions: what the page decides, with no window (tests\Unit\DhcpPage.Tests.ps1 checks them). ----

function New-DhcpQueue {
    # The reads to make: a slot for each server (Running, the read under way, and Pending, the reads waiting, in order) and
    # Wanted, the keys of every read queued or running, so that asking for the same read twice makes one.
    @{ Servers = @{}; Wanted = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase) }
}

function Get-DhcpQueueSlot($Queue, [string]$Server) {
    $key = $Server.ToLowerInvariant()
    if (-not $Queue.Servers.ContainsKey($key)) { $Queue.Servers[$key] = @{ Running = $null; Pending = [System.Collections.Generic.List[object]]::new() } }
    $Queue.Servers[$key]
}

function Add-DhcpQueueItem {
    # Queues a read ($Item: Key, which read it is; Target, the server it's asked of; Why, who asked: Select, Search, Plan),
    # at the end of its server's line, or at the front (-Front: the scope the user just chose goes before the search's).
    # Nothing is added when the read is already wanted, but -Front still brings a read that waits to the front. Returns
    # whether it was added.
    param($Queue, $Item, [switch]$Front)
    $slot = Get-DhcpQueueSlot $Queue $Item.Target
    if ($Queue.Wanted.Contains($Item.Key)) {
        if ($Front) {
            $waiting = @($slot.Pending | Where-Object { $_.Key -eq $Item.Key })
            if ($waiting.Count) { $slot.Pending.Remove($waiting[0]); $slot.Pending.Insert(0, $waiting[0]) }
        }
        return $false
    }
    $null = $Queue.Wanted.Add($Item.Key)
    if ($Front) { $slot.Pending.Insert(0, $Item) } else { $slot.Pending.Add($Item) }
    $true
}

function Get-DhcpQueueStart {
    # The reads to start now: the first waiting of each server that has none running, each marked as running. A read for
    # a server removed meanwhile is dropped, not started: nothing is asked of a server that was said not to be. $Added: the
    # servers to read (the page's Added); without it, none is dropped.
    param($Queue, [string[]]$Added)
    foreach ($key in @($Queue.Servers.Keys | Sort-Object)) {
        $slot = $Queue.Servers[$key]
        if ($slot.Running) { continue }
        while ($slot.Pending.Count) {
            $item = $slot.Pending[0]
            $slot.Pending.RemoveAt(0)
            if ($null -ne $Added -and -not (Test-DhcpAdded $item.Target $Added)) { $null = $Queue.Wanted.Remove($item.Key); continue }
            $slot.Running = $item
            $item
            break
        }
    }
}

function Complete-DhcpQueueItem {
    # A read that ended: its server may start the next. -KeepWanted: the read goes on elsewhere (a scope asked again of its
    # failover partner), so it isn't forgotten, and can't be asked a second time meanwhile.
    param($Queue, $Item, [switch]$KeepWanted)
    $slot = Get-DhcpQueueSlot $Queue $Item.Target
    if ([object]::ReferenceEquals($slot.Running, $Item)) { $slot.Running = $null }
    if (-not $KeepWanted) { $null = $Queue.Wanted.Remove($Item.Key) }
}

function Clear-DhcpQueuePending {
    # The reads waiting that were asked for $Why (a search that was cleared), which no longer matter; those under way end.
    param($Queue, [string]$Why)
    foreach ($slot in $Queue.Servers.Values) {
        foreach ($item in @($slot.Pending | Where-Object { $_.Why -eq $Why })) {
            $null = $slot.Pending.Remove($item)
            $null = $Queue.Wanted.Remove($item.Key)
        }
    }
}

function Get-DhcpQueueBusy {
    # The servers with a read running or waiting, in name order, as their names are.
    param($Queue)
    @($Queue.Servers.Keys | Where-Object { $Queue.Servers[$_].Running -or $Queue.Servers[$_].Pending.Count } | Sort-Object)
}

function Get-DhcpScopeKey($Scope) {
    # A scope's key: its server and its scope's address, lower case. A scope in failover is taken from whichever partner that sorts
    # first by name has answered so far (Merge-DhcpServerScope), so its Server changes when the other partner answers later:
    # the key uses the partner whose name is smaller, whichever the scope came from, so the choice, the queue and the plan
    # don't lose it.
    $server = "$($Scope.Server)"
    $partner = if ($Scope.PSObject.Properties['Partner']) { "$($Scope.Partner)" }
    if ($partner -and [string]::Compare($partner, $server, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { $server = $partner }
    "$server|$($Scope.ScopeId)".ToLowerInvariant()
}

function Get-DhcpScopeRead($Scope) {
    # A scope's read as it was kept: under the server the rail names, else under its failover partner, which gave the rows
    # before the other partner's list came in and changed the server the scope is listed from. $null when it wasn't read.
    $read = Get-DhcpScopeCache $Scope.Server $Scope.ScopeId
    if (-not $read -and $Scope.PSObject.Properties['Partner'] -and $Scope.Partner) { $read = Get-DhcpScopeCache $Scope.Partner $Scope.ScopeId }
    $read
}

function Get-DhcpAddedGroup {
    # The groups with a server added: those whose scopes are listed, read and searched.
    param([object[]]$Groups = @(), [string[]]$Added = @())
    @($Groups | Where-Object { $group = $_; @($group.Servers | Where-Object { Test-DhcpAdded $_ $Added }).Count })
}

function Get-DhcpAddedAfter {
    # The names of the servers added (as saved) once a group is added or removed: all its servers, as the pair is one entry.
    # The others stay as they were, including those no longer in AD's list, read again if AD lists them again.
    param([string[]]$Saved = @(), [string[]]$Servers = @(), [bool]$Add)
    $names = [System.Collections.Generic.List[string]]::new()
    $group = @($Servers | ForEach-Object { "$_".Trim().TrimEnd('.').ToLowerInvariant() })
    foreach ($name in $Saved) {
        $key = "$name".Trim().TrimEnd('.').ToLowerInvariant()
        if ($key -and $key -notin $group -and $key -notin $names) { $names.Add($key) }
    }
    if ($Add) { foreach ($key in $group) { if ($key -and $key -notin $names) { $names.Add($key) } } }
    $names.ToArray()
}

function Get-DhcpRefreshPlan {
    # What Actualiser reads again after the servers: the scopes whose leases were read, of each server added, as a set of
    # scope keys. Worked out before the cache is cleared, which forgets them. A read is kept under the server that gave it,
    # which for a scope in failover may be either partner: $Groups says which scope it is, whose key is what the page uses.
    param([object[]]$Servers = @(), [string[]]$Added = @(), [object[]]$Groups = @())
    $keys = @{}
    foreach ($group in $Groups) {
        foreach ($scope in $group.Scopes) {
            $key = Get-DhcpScopeKey $scope
            $keys["$($scope.Server)|$($scope.ScopeId)".ToLowerInvariant()] = $key
            if ($scope.PSObject.Properties['Partner'] -and $scope.Partner) { $keys["$($scope.Partner)|$($scope.ScopeId)".ToLowerInvariant()] = $key }
        }
    }
    $plan = @{}
    foreach ($server in Get-DhcpAddedServer $Servers $Added) {
        foreach ($id in @(Get-DhcpCachedScopeId $server.Name)) {
            $own = "$($server.Name)|$id".ToLowerInvariant()
            $plan[$(if ($keys.ContainsKey($own)) { $keys[$own] } else { $own })] = $true
        }
    }
    $plan
}

function Join-DhcpName([string[]]$Name) {
    # Names as a sentence says them: « A », « A et B », « A, B et C ».
    $names = @($Name | Where-Object { $_ })
    if ($names.Count -le 1) { return $names -join '' }
    (Tr '{0} et {1}') -f ($names[0..($names.Count - 2)] -join ', '), $names[-1]
}

function Get-DhcpGroupLabel([string[]]$Server) {
    # A rail block's label: the servers' names with ⇄ between a pair of failover (« DHCP-01 ⇄ DHCP-02 »), and with commas for a
    # hub with several partners, who aren't in failover with each other: « BR1 ⇄ BR2 ⇄ HUB » would say they are.
    $names = @($Server | ForEach-Object { Get-DhcpDistinctName $_ $script:DhcpPage.Servers })
    if ($names.Count -gt 2) { $names -join ', ' } else { $names -join ' ⇄ ' }
}

function Format-DhcpCount([int]$Count, [string]$One, [string]$Many) {
    # « 1 bail », « 2 baux »: $One and $Many are the texts as the language says them (Tr), the many with {0}; thousands
    # apart as the language does.
    if ($Count -eq 1) { return $One }
    $Many -f $Count.ToString('N0', (Get-TextCulture))
}

function Get-DhcpStrip {
    # The figures under a scope's title, from its row: how many leases, reservations and free addresses, the share of each in
    # the bar (a fraction of the scope's addresses) and « 84 % utilisée ». The server's InUse already counts every
    # reservation, in use or not (and the Declined and Expired leases), so the leases are what's left of it once the
    # reservations are taken off, and the bar is of InUse + Free: adding Reserved again would count each reservation twice.
    # Total is what the bar is of, at least 1.
    param($Scope)
    $inUse = [int]$Scope.InUse
    $reserved = [int]$Scope.Reserved
    $leases = [Math]::Max(0, $inUse - $reserved)
    $total = [Math]::Max(1, $inUse + [int]$Scope.Free)
    [pscustomobject]@{
        Leases = $leases; Reserved = $reserved; Free = [int]$Scope.Free; Total = $total
        LeaseShare = $leases / $total; ReservedShare = [Math]::Min($reserved, $total) / $total
        PercentText = (Tr '{0} % utilisée') -f [int]$Scope.Percent
    }
}

function Test-DhcpWholeAddress([string]$Query) {
    # Whether a search text is a full IPv4 address (four parts): the one search that only looks in the scopes that can hold it.
    $text = "$Query".Trim()
    $ip = $null
    $text -match '^\d{1,3}(\.\d{1,3}){3}$' -and [System.Net.IPAddress]::TryParse($text, [ref]$ip) -and $ip.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork
}

function Test-DhcpSearchScope {
    # Whether a search has to look in a scope. A full IPv4 address (four parts) can only be in the scopes whose subnet holds
    # it, which is what « Voir dans DHCP » sends and the commonest search: the others are neither read nor counted. Any other
    # text (a part of an address, a MAC, a name) is looked for in every scope.
    param($Scope, [string]$Query)
    if (Test-DhcpWholeAddress $Query) { return Test-DhcpInScope $Scope "$Query".Trim() }
    $true
}

function Select-DhcpMatch {
    # The rows Test-DhcpMatch keeps, in their order, with the text worked out once and .NET calls only in the loop: a call
    # of a function and its regexes for each row cost about 2 s for 100,000 leases on the window's thread, for every new
    # text. Test-DhcpMatch (Dhcp.ps1) is the reference; what's different here is only the speed.
    # $Index: the read's (New-DhcpSearchIndex, made on its runspace) for these rows: the text is then looked for in it,
    # with String.IndexOf, and the rows found are the same, in the same order. Without one, a loop over the rows. $Hint, kept
    # by the caller for one text, in rows: once the index gave up on most of them (200 rows at least, and four times more than
    # it searched to the end), the next scopes go to the loop at once. A text in all of a few scopes keeps the index; counted
    # in rows, as a scope's handful of reservations would otherwise weigh as much as its thousands of leases.
    param([object[]]$Rows, [string]$Text, [hashtable]$Index, [hashtable]$Hint)
    if (-not $Rows) { return , @() }
    $needle = "$Text".Trim().ToLowerInvariant()
    if (-not $needle) { return , $Rows }
    $whole = $needle -match '^\d{1,3}(?:\.\d{1,3}){3}$'
    # Digits and dots are an address, never a MAC: no MAC key is looked for.
    $ipLike = $needle -match '^\d{1,3}(?:\.\d{0,3})+$'
    $key = ConvertTo-DhcpMacKey $needle
    $mac = -not $whole -and -not $ipLike -and $key.Length -ge 2 -and $key -match '^[0-9a-f]+$'
    if ($Index -and $Index['SearchText'] -and $Index.SearchText.Starts.Count -eq $Rows.Count -and -not ($Hint -and [int]$Hint['Gave'] -ge 200 -and [int]$Hint['Gave'] -gt 4 * [int]$Hint['Kept'])) {
        # One part gives its rows in order, each once; the text's and the MAC's together are merged in order. Past a quarter
        # of the rows, the loop is quicker (a hit costs three calls, a row one): the index gives up, and the loop does it.
        $hits = [System.Collections.Generic.List[int]]::new()
        $most = [Math]::Max(16, [int]($Rows.Count / 4))
        $done = $true
        # A whole IPv4 address is that address and no other: between two line breaks.
        if ($whole) { $done = Add-DhcpIndexHit $Index.IPAddress "`n$needle`n" $hits $most 1 }
        else {
            $done = Add-DhcpIndexHit $Index.SearchText $needle $hits $most
            if ($done -and $mac) {
                $macHits = [System.Collections.Generic.List[int]]::new()
                $done = Add-DhcpIndexHit $Index.MacKey $key $macHits $most
                if ($macHits.Count) {
                    $merged = [System.Collections.Generic.SortedSet[int]]::new($hits)
                    $merged.UnionWith($macHits)
                    $hits = [System.Collections.Generic.List[int]]::new($merged)
                }
            }
        }
        if ($done) {
            if ($Hint) { $Hint.Kept = [int]$Hint['Kept'] + $Rows.Count }
            $rowsFound = [object[]]::new($hits.Count)
            $at = 0
            foreach ($i in $hits) { $rowsFound[$at++] = $Rows[$i] }
            return , $rowsFound
        }
        if ($Hint) { $Hint.Gave = [int]$Hint['Gave'] + $Rows.Count }
    }
    $found = [System.Collections.Generic.List[object]]::new()
    if ($whole) {
        foreach ($row in $Rows) { if ([string]::Equals([string]$row.IPAddress, $needle)) { $found.Add($row) } }
        return , $found.ToArray()
    }
    foreach ($row in $Rows) { if ($row.SearchText.Contains($needle) -or ($mac -and $row.MacKey.Contains($key))) { $found.Add($row) } }
    , $found.ToArray()
}

function Add-DhcpIndexHit([hashtable]$Part, [string]$Needle, $Hits, [int]$Most, [int]$Shift = 0) {
    # The rows of an index's part (New-DhcpSearchIndex) whose value holds $Needle, each once, into $Hits: String.IndexOf,
    # then the row by a binary search of where each starts, and on from the next row. $Shift: where the row's value starts in
    # a match (1 for a needle that begins with the line break before it). $false once there are more than $Most: a loop over
    # the rows is quicker then.
    $joined = $Part.Joined
    $starts = $Part.Starts
    $position = $joined.IndexOf($Needle, [System.StringComparison]::Ordinal)
    while ($position -ge 0) {
        $row = [Array]::BinarySearch($starts, $position + $Shift)
        if ($row -lt 0) { $row = (-bnot $row) - 1 }
        $Hits.Add($row)
        if ($Hits.Count -gt $Most) { return $false }
        if ($row + 1 -ge $starts.Length) { break }
        $position = $joined.IndexOf($Needle, $starts[$row + 1] - $Shift, [System.StringComparison]::Ordinal)
    }
    $true
}

function Get-DhcpSearchResult {
    # What a search finds in the scopes read so far: the leases and the reservations that match the text (Test-DhcpMatch),
    # in the rail's order; the hits of each scope, by its key (Hits.Leases, Hits.Reservations); the keys of those that
    # couldn't be read (Failed) and why (Problems, by key); and how many of the scopes searched (Test-DhcpSearchScope) have
    # been read (Read of Total): a scope that failed is read too, or the search would wait for it for good (Failed says
    # which). ReadAt is when the oldest of the reads that gave rows was made (nothing when none did): what the rows say of
    # expiry and of AD is as of then. $GetRead gives a scope's read, or nothing when it wasn't read: by default the cache's.
    # $Memo (Query, ByScope) keeps what each read matched: a scope is matched again only when its read isn't the one in the
    # memo, so a search that grows by a scope per read matches that scope, not all of them again. A memo made for another
    # text is emptied.
    param([object[]]$Groups = @(), [string[]]$Added = @(), [string]$Text = '',
          [scriptblock]$GetRead = { param($Scope) Get-DhcpScopeRead $Scope }, [hashtable]$Memo)
    if (-not $Memo) { $Memo = @{ Query = $Text; ByScope = @{} } }
    if ($Memo.Query -cne $Text) { $Memo.Query = $Text; $Memo.ByScope = @{}; $Memo.Gave = 0; $Memo.Kept = 0 }
    $leases = [System.Collections.Generic.List[object]]::new()
    $reservations = [System.Collections.Generic.List[object]]::new()
    $hits = @{ Leases = @{}; Reservations = @{} }
    $failed = [System.Collections.Generic.List[string]]::new()
    $problems = @{}
    $read = 0
    $total = 0
    $oldest = $null
    # Test-DhcpSearchScope's rule, with the text looked at once rather than for each of a thousand scopes.
    $address = if (Test-DhcpWholeAddress $Text) { "$Text".Trim() } else { '' }
    foreach ($group in Get-DhcpAddedGroup $Groups $Added) {
        foreach ($scope in $group.Scopes) {
            if ($address -and -not (Test-DhcpInScope $scope $address)) { continue }
            $total++
            $scopeRead = & $GetRead $scope
            if (-not $scopeRead) { continue }
            $read++
            $key = Get-DhcpScopeKey $scope
            if ($scopeRead.Problem) { $failed.Add($key); $problems[$key] = "$($scopeRead.Problem)"; continue }
            if ($null -eq $oldest -or $scopeRead.ReadAt -lt $oldest) { $oldest = $scopeRead.ReadAt }
            $entry = $Memo.ByScope[$key]
            if (-not $entry -or -not [object]::ReferenceEquals($entry.Read, $scopeRead)) {
                # The read's index (New-DhcpSearchIndex) when it has one: a read the page made itself (one that failed) has
                # none, nor do the tests' own.
                $index = if ($scopeRead.PSObject.Properties['Index'] -and $scopeRead.Index) { $scopeRead.Index } else { @{} }
                $entry = @{
                    Read         = $scopeRead
                    Leases       = (Select-DhcpMatch $scopeRead.Leases $Text $index['Leases'] $Memo)
                    Reservations = (Select-DhcpMatch $scopeRead.Reservations $Text $index['Reservations'] $Memo)
                }
                $Memo.ByScope[$key] = $entry
            }
            $leases.AddRange([object[]]$entry.Leases)
            $hits.Leases[$key] = $entry.Leases.Count
            $reservations.AddRange([object[]]$entry.Reservations)
            $hits.Reservations[$key] = $entry.Reservations.Count
        }
    }
    [pscustomobject]@{ Leases = $leases.ToArray(); Reservations = $reservations.ToArray(); Hits = $hits; Failed = $failed.ToArray(); Problems = $problems; Read = $read; Total = $total; ReadAt = $oldest }
}

function Get-DhcpRailView {
    # The rail as it's drawn, from the groups (Merge-DhcpServerScope's), the servers to read, the scope chosen's key, and,
    # during a search ($Searching), the hits by scope key ($Hits: the current Baux or Réservations') and the keys of the scopes
    # that couldn't be read ($Failed). Only the groups added are drawn (the others are in Ajouter des serveurs…). A group has
    # its Id, Label, Sub (said as muted, or Warn when it has a problem), Failed, Removable (its Retirer: $Removable, not on a
    # small site, where every server is read) and its Scopes: Key, Name, Prefix, Percent, Active, Selected, and what its right side says
    # (Badge: Count for the percent or « inactive », Hits, Waiting while it's still to be read, Failed, with its Problem from
    # $Problems, the reasons by key). A scope with no hit is Dim, unless its name or its prefix holds the text searched (Match:
    # the search is of the leases, but what a technician types is often a scope's name, and the rail is where it shows), and
    # not a scope that couldn't be read, which is no scope with nothing in it.
    param([object[]]$Groups = @(), [string[]]$Added = @(), [string]$Selected = '', [bool]$Searching = $false,
          [hashtable]$Hits = @{}, [string[]]$Failed = @(), [string]$Query = '', [hashtable]$Problems = @{}, [bool]$Removable = $true)
    $needle = if ($Searching) { "$Query".Trim() } else { '' }
    # Test-DhcpSearchScope's rule, with the text looked at once rather than for each scope.
    $address = if ($Searching -and (Test-DhcpWholeAddress $Query)) { $needle } else { '' }
    foreach ($group in $Groups) {
        if (-not @($group.Servers | Where-Object { Test-DhcpAdded $_ $Added }).Count) { continue }
        $scopes = @(foreach ($scope in $group.Scopes) {
                    $key = Get-DhcpScopeKey $scope
                    $badge = 'Count'
                    $hitCount = 0
                    # A scope a full address can't be in isn't searched: dimmed, with its percent, no hits and no « … ».
                    $searched = $Searching -and (-not $address -or (Test-DhcpInScope $scope $address))
                    $match = [bool]$needle -and ("$($scope.Name)".IndexOf($needle, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or "$($scope.Prefix)".IndexOf($needle, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
                    if ($searched) {
                        if ($Failed -contains $key) { $badge = 'Failed' }
                        elseif ($Hits.ContainsKey($key)) { $hitCount = [int]$Hits[$key]; $badge = 'Hits' }
                        else { $badge = 'Waiting' }
                    }
                    [pscustomobject]@{
                        Key = $key; Name = $scope.Name; Prefix = $scope.Prefix; Percent = [int]$scope.Percent; Active = [bool]$scope.Active
                        Selected = (-not $Searching) -and $key -eq $Selected
                        Badge = $badge; HitCount = $hitCount; Match = [bool]$match; Problem = $(if ($badge -eq 'Failed') { "$($Problems[$key])" } else { '' })
                        Dim = $Searching -and -not $match -and (-not $searched -or ($badge -eq 'Hits' -and $hitCount -eq 0))
                    }
                })
        [pscustomobject]@{
            Id = $group.Id; Label = $group.Label; Sub = $group.Sub; Warn = [bool]$group.Problem; Failed = @($group.Failed)
            Removable = $Removable; Scopes = $scopes
        }
    }
}

function Get-DhcpNoFqdnText {
    # What the note under the rail and the one in Ajouter des serveurs… say of AD's entries that aren't named by a DNS name
    # (ConvertTo-DhcpNoFqdnEntry's), never asked: how many, on one line; with $All, then every one, each with its addresses
    # when the name isn't one, in address order (10.0.200.2 before 10.0.200.10, the short names after). '' with none.
    param([object[]]$Entries = @(), [switch]$All)
    $listed = @($Entries | Where-Object { $_ } | Sort-Object { ConvertTo-DhcpAddressKey "$($_.Name)" })
    if (-not $listed.Count) { return '' }
    $said = if ($listed.Count -eq 1) { Tr '1 entrée de l''AD sans FQDN, jamais lue' } else { (Tr '{0} entrées de l''AD sans FQDN, jamais lues') -f $listed.Count }
    if (-not $All) { return $said }
    $names = foreach ($entry in $listed) {
        $addresses = @($entry.Addresses | Where-Object { $_ -and $_ -ne $entry.Name })
        if ($addresses.Count) { '{0} ({1})' -f $entry.Name, ($addresses -join ', ') } else { "$($entry.Name)" }
    }
    $said + "`n" + (@($names) -join ', ')
}

function Set-DhcpNoFqdnNote($Panel, [object[]]$Entries = @()) {
    # A note of AD's entries without a FQDN (Get-DhcpNoFqdnXaml's, in $Panel), shown only when there are some: how many, then
    # every one once its Tout afficher is pressed (its CommandParameter), which Afficher moins takes back; a screen reader
    # reaches them by that button. The entries are kept in the panel's Tag for it; why they're never read is the text's
    # tooltip and help.
    $Panel.Tag = @($Entries)
    $more = $Panel.Children[1]
    $all = $more.CommandParameter -eq $true
    $text = Get-DhcpNoFqdnText $Entries -All:$all
    $Panel.Visibility = ConvertTo-Visibility ([bool]$text)
    $note = $Panel.Children[0].Content
    $note.Text = $text
    $why = Tr 'Repère n''interroge que les serveurs autorisés sous leur FQDN dans l''AD.'
    $note.ToolTip = $why
    [System.Windows.Automation.AutomationProperties]::SetHelpText($note, $why)
    $more.Visibility = ConvertTo-Visibility ([bool]$text)
    $more.Content = if ($all) { Tr 'Afficher moins' } else { Tr 'Tout afficher' }
}

function Register-DhcpNoFqdnMore($Panel) {
    # A note's Tout afficher / Afficher moins: the other way round, with the entries the note was last given.
    $Panel.Children[1].Add_Click({
            param($button)
            $button.CommandParameter = -not ($button.CommandParameter -eq $true)
            Set-DhcpNoFqdnNote $button.Parent @($button.Parent.Tag)
        })
}

function Get-DhcpNameRow {
    # The rows a grid shows that AD hasn't been asked about (ADKind ''), by the name AD is asked for (the row's LookupName,
    # whatever its case): what an AD answer fills, so that an answer for 50 names touches the rows of those 50 names and not
    # every row on show (56,000 rows took 2 s). A name's value is its row, or a list of them when several leases have it.
    # Made once for the rows a grid is given (Set-DhcpRow), not at each redraw. The rows Dhcp.ps1 builds have their
    # LookupName; a hand-made one is worked out (Get-DhcpRowName). A row is read as the properties it has, never through
    # PSObject.Properties, which builds each row a member table of its own (3.7 KB). The loop calls no method and no
    # function: each costs as much as the rest of the loop's work (20,000 rows: 28 ms, with a list made for each name 670).
    param([object[]]$Rows = @())
    $index = @{}
    # No row, no property to read: strict mode would list that as an error.
    if (-not $Rows) { return , $index }
    $known = $true
    try { $null = $Rows.LookupName } catch { $known = $false }
    foreach ($row in $Rows) {
        if ($row.ADKind) { continue }
        $name = if ($known) { $row.LookupName } else { Get-DhcpRowName $row }
        if (-not $name) { continue }
        $held = $index[$name]
        if ($null -eq $held) { $index[$name] = $row }
        elseif ($held -is [System.Collections.Generic.List[object]]) { $held.Add($row) }
        else { $index[$name] = [System.Collections.Generic.List[object]]::new([object[]]@($held, $row)) }
    }
    , $index
}

function Set-DhcpADMatch {
    # Fills the rows not looked up yet (ADKind '') from AD's answers ($Cache, by name, a hashtable: whatever its case):
    # their ADText, ADKind and ADComputer, and their Text, which has the AD location. $Index is the rows by name
    # (Get-DhcpNameRow). $Name says which names to look at (those AD has just answered); without it the shorter of the
    # answers and the names on show is walked. Returns how many rows were filled. A row's Text is what Get-DhcpRowText
    # gives, which ends with the AD location in lower case, and the row had none: so it's added to it, not worked out again
    # for each row (20,000 rows: 300 ms less).
    param($Index, [hashtable]$Cache, [string[]]$Name)
    $filled = 0
    if (-not $Index -or -not $Index.Count -or -not $Cache.Count) { return $filled }
    $names = if ($PSBoundParameters.ContainsKey('Name')) { $Name } elseif ($Cache.Count -lt $Index.Count) { @($Cache.Keys) } else { @($Index.Keys) }
    foreach ($each in $names) {
        $held = $Index[$each]
        if ($null -eq $held) { continue }
        $match = $Cache[$each]
        if (-not $match) { continue }
        $kind = $match.ADKind
        $text = $match.ADText
        $computer = $match.ADComputer
        $added = if ($text) { ' ' + $text.ToLowerInvariant() } else { '' }
        foreach ($row in $(if ($held -is [System.Collections.Generic.List[object]]) { $held } else { , $held })) {
            if ($row.ADKind) { continue }
            $row.ADText = $text
            $row.ADKind = $kind
            $row.ADComputer = $computer
            $row.Text += $added
            $filled++
        }
    }
    $filled
}

function Get-DhcpADName {
    # The names to ask AD for: those of the rows (their LookupName), once each whatever its case, left out when AD already
    # answered ($Cache) or is being asked ($Pending). Worked out with sets and the rows' LookupName read as a
    # whole: a PowerShell loop over the rows took 575 ms for a scope of 20,000 leases, this 15 ms. Every name asked ends in
    # the cache (Complete-DhcpADLookup), so a row already looked up has its name there and is left out with it.
    param([object[]]$Rows = @(), [hashtable]$Cache, $Pending)
    if (-not $Rows) { return }
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    try { $names.UnionWith([string[]]@($Rows.LookupName)) }
    catch { foreach ($row in $Rows) { $name = Get-DhcpRowName $row; if ($name) { $null = $names.Add($name) } } }
    $null = $names.Remove('')
    $names.ExceptWith([string[]]@($Cache.Keys))
    $names.ExceptWith($Pending)
    $names
}

function Get-DhcpEmptyText {
    # Why the grid has no row, in one line (or nothing when it has some). $State: Mode, Searching, Query, Names (the servers
    # added), Scope (the scope chosen), Read (its read, or nothing when not read), Filtered (rows exist but the filter
    # hides them), Waiting (reads still to come), Added (servers to read), and with no scope chosen: Reading (the list or a
    # server added still to read), Failed (a server added couldn't be read, which its block in the rail says); and, for a
    # search: Names (the servers added that weren't failed ones, which is where it looked), FailedServers (the short names of
    # those that couldn't be read, said after « Aucun bail ne contient… »), Searched (how many scopes it looked in) and
    # FailedScopes (how many of those couldn't be read, said after it too). With every server added failed nothing was
    # looked in, and no « Aucun bail » is said.
    param($State)
    $leases = $State.Mode -eq 'Leases'
    # No server added is said only once the list is in: before, there are none to add yet.
    if (-not $State.Added) {
        if ($State.Reading) { return Tr 'Lecture des serveurs…' }
        return Tr 'Aucun serveur ajouté : ajoutez-en un à gauche.'
    }
    if ($State.Filtered) { return Tr 'Rien ne correspond au filtre.' }
    if ($State.Searching) {
        if ($State.Waiting) { return Tr 'Recherche dans les étendues…' }
        $failedServers = @($State.PSObject.Properties['FailedServers']?.Value | Where-Object { $_ })
        if ($failedServers.Count -and -not @($State.Names).Count) { return Tr 'Aucun serveur ajouté n''a pu être lu : la raison est à gauche.' }
        # A whole address that no scope of the servers read can hold: there are no leases to look in, which is the fact.
        $searched = $State.PSObject.Properties['Searched']?.Value
        $text = if ((Test-DhcpWholeAddress $State.Query) -and $null -ne $searched -and [int]$searched -eq 0) { ((Tr 'Aucune étendue des serveurs ajoutés ne contient {0}') -f $State.Query) + '.' }
                else {
                    $where = Join-DhcpName $State.Names
                    if ($leases) { (Tr 'Aucun bail ne contient « {0} » sur {1}.') -f $State.Query, $where }
                    else { (Tr 'Aucune réservation ne contient « {0} » sur {1}.') -f $State.Query, $where }
                }
        # A server or a scope that couldn't be read may hold what was looked for: the sentence above isn't the whole truth
        # without these.
        if ($failedServers.Count -eq 1) { $text += ' ' + ((Tr '{0} n''a pas pu être lu.') -f $failedServers[0]) }
        elseif ($failedServers.Count -gt 1) { $text += ' ' + ((Tr '{0} n''ont pas pu être lus.') -f (Join-DhcpName $failedServers)) }
        $unread = [int]$State.PSObject.Properties['FailedScopes']?.Value
        if ($unread -eq 1) { $text += ' ' + (Tr '1 étendue n''a pas pu être lue.') }
        elseif ($unread -gt 1) { $text += ' ' + ((Tr '{0} étendues n''ont pas pu être lues.') -f $unread) }
        return $text
    }
    # No scope chosen: the servers are still being read, or none of those read has a scope to show.
    if (-not $State.Scope) {
        if ($State.Reading) { return Tr 'Lecture des serveurs…' }
        if ($State.Failed) { return Tr 'Aucune étendue lisible : la raison est à gauche.' }
        return Tr 'Aucune étendue sur les serveurs ajoutés.'
    }
    if (-not $State.Read) { return Tr 'Lecture de l''étendue…' }
    if ($State.Read.Problem) { return (Tr 'Étendue illisible : {0}') -f $State.Read.Problem }
    if (-not $State.Scope.Active) { return Tr 'Étendue inactive : elle ne donne pas d''adresses.' }
    if ($leases) { Tr 'Aucun bail dans cette étendue.' } else { Tr 'Aucune réservation dans cette étendue.' }
}

# ---- What's read: the queue's reads and their answers. ----

function Get-DhcpPageActive {
    # The page hashtable of the grid shown: the leases' or the reservations'.
    $page = $script:DhcpPage
    if ($page.Mode -eq 'Leases') { $page.Leases } else { $page.Reservations }
}

function Get-DhcpFailedList([string]$Problem) {
    # A list of servers that couldn't be read, as Get-DhcpServerList says it.
    [pscustomobject]@{ Servers = @(); Problem = $Problem; ReadAt = [datetime]::Now }
}

function Start-DhcpLoad {
    # The first read, and Actualiser's second part: whether DHCP can be read here at all (the module), the servers added
    # (kept in parametres.json, read once: after that the page's choice is the one, even when saving it failed, so a server
    # just removed isn't asked again by Actualiser), then AD's list of servers, read once for the session (the
    # Propriétés card may have read it first). The servers themselves are read by Update-DhcpWork, as the list comes in.
    $page = $script:DhcpPage
    $page.Epoch++
    $page.ModuleProblem = Get-DhcpModuleProblem
    $page.ListProblem = ''
    $page.ListReading = $false
    if ($page.ModuleProblem) { Update-DhcpView; return }
    if (-not $page.ChoiceRead) { $page.Saved = @(Get-DhcpServerChoice); $page.ChoiceRead = $true }
    # A list kept that couldn't be read is read again after a while (Test-DhcpListRetry), as the card does.
    $cached = Get-DhcpServerListCache
    if ($cached -and -not (Test-DhcpListRetry $cached)) { Complete-DhcpList $cached; return }
    $page.ListReading = $true
    Update-DhcpView
    # A read that can't start is a list that couldn't be read, said as the others are: not « Lecture de la liste… » for good.
    try {
        Start-BackgroundRead -Command 'Get-DhcpServerList' -Functions (Get-DhcpReadFunction) -Variables (Get-DhcpReadVariable) -Pool (Get-DhcpReadPool) `
            -Timeout (Get-DhcpTimeout List) -Context @{ Epoch = $page.Epoch } -OnDone { param($context, $result, $problem, $timedOut) Complete-DhcpListRead $context $result $problem $timedOut }
    }
    catch { Complete-DhcpListRead @{ Epoch = $page.Epoch } $null $_.Exception.Message $false }
}

function Complete-DhcpListRead($Context, $Result, $Problem, [bool]$TimedOut) {
    # The list of servers came in, failed or ran out of time: kept for the session (the card reads it too), unless Actualiser
    # started a newer one meanwhile.
    $page = $script:DhcpPage
    if ($Context.Epoch -ne $page.Epoch) { return }
    $list = $Result
    if (-not $list -or -not $list.PSObject.Properties['Servers']) {
        $why = if ($TimedOut) { Get-DhcpTimeoutReason (Get-DhcpTimeout List) } else { ConvertTo-FrenchError "$Problem" }
        $list = Get-DhcpFailedList $why
    }
    Set-DhcpServerListCache $list
    Complete-DhcpList $list
}

function Complete-DhcpList($List) {
    $page = $script:DhcpPage
    $page.ListReading = $false
    $page.ListProblem = $List.Problem
    $page.Servers = @($List.Servers)
    $page.NoFqdn = @(if ($List.PSObject.Properties['NoFqdn']) { $List.NoFqdn })
    Update-DhcpGroup
    Update-DhcpWork
    Update-DhcpView
}

function Request-DhcpServer([string]$Name, [switch]$Front) {
    $page = $script:DhcpPage
    $item = @{ Key = "server|$($Name.ToLowerInvariant())"; Kind = 'Server'; Target = $Name; Why = 'Server'; Epoch = $page.Epoch }
    $null = Add-DhcpQueueItem $page.Queue $item -Front:$Front
}

function Request-DhcpScope($Scope, [string]$Why, [switch]$Front) {
    # A scope's leases and reservations, asked of the server the rail's scope names (the partner is asked only if that one
    # fails: Complete-DhcpRead).
    $page = $script:DhcpPage
    $item = @{
        Key = "scope|$(Get-DhcpScopeKey $Scope)"; Kind = 'Scope'; Target = $Scope.Server; Why = $Why; Epoch = $page.Epoch
        Server = $Scope.Server; ScopeId = $Scope.ScopeId; ScopeName = $Scope.Name; Partner = $Scope.Partner
    }
    $null = Add-DhcpQueueItem $page.Queue $item -Front:$Front
}

function Update-DhcpWork {
    # What's still to read, from what's known: the servers added and not read, the scopes Actualiser read before, the scope
    # chosen, and with a search every scope of the servers added. Called after anything that changes it, when the tab is
    # shown: a tab that isn't asks nothing new, though what's queued goes on.
    $page = $script:DhcpPage
    if ($page.Shown -and -not $page.ModuleProblem -and -not $page.ListProblem -and -not $page.ListReading) {
        foreach ($server in Get-DhcpAddedServer $page.Servers $page.Added) {
            if (-not (Get-DhcpServerCache $server.Name)) { Request-DhcpServer $server.Name }
        }
        $groups = @(Get-DhcpAddedGroup $page.Groups $page.Added)
        foreach ($group in $groups) {
            foreach ($scope in $group.Scopes) {
                $key = Get-DhcpScopeKey $scope
                $cached = Get-DhcpScopeRead $scope
                if ($page.Plan.ContainsKey($key)) {
                    $page.Plan.Remove($key)
                    if (-not $cached) { Request-DhcpScope $scope 'Plan' }
                }
                if ($page.Query -and -not $cached -and (Test-DhcpSearchScope $scope $page.Query)) { Request-DhcpScope $scope 'Search' }
                if ($key -eq $page.Selected -and -not $cached) { Request-DhcpScope $scope 'Select' -Front }
            }
        }
    }
    Invoke-DhcpQueue
}

function Invoke-DhcpQueue {
    # Starts what can start: the first read waiting of each server without one running.
    # A read that can't start is handled at once (Complete-DhcpRead), which asks for the queue again: that would start the
    # server's next read inside the first one's handling, and with a broken pool each read after the other, hundreds of frames
    # deep (a stack overflow ends Repère without a word). So a call made while this one runs only says another round is wanted
    # (QueueAgain), which the outer call makes, and the redraws asked meanwhile are made once at the end (Update-DhcpView).
    $page = $script:DhcpPage
    if ($page.InQueue) { $page.QueueAgain = $true; return }
    $page.InQueue = $true
    try {
        do {
            $page.QueueAgain = $false
            # Each item on its own: all of them are marked as running when they're taken, so one whose start (or whose
            # failure's handling) throws must not leave the others without a start.
            # The servers to read as Update-DhcpWork has them (on a small site, every one, before the groups are worked out).
            foreach ($item in @(Get-DhcpQueueStart $page.Queue @(Resolve-DhcpAdded $page.Servers $page.Added))) {
                try { Start-DhcpItemRead $item }
                catch {
                    $why = $_.Exception.Message
                    try { Complete-DhcpRead $item $null $why $false }
                    catch { Complete-DhcpQueueItem $page.Queue $item }
                }
            }
        } while ($page.QueueAgain)
    }
    finally { $page.InQueue = $false }
    if ($page.ViewAgain) { $page.ViewAgain = $false; Update-DhcpView }
}

function Start-DhcpItemRead($Item) {
    # One read, on the DHCP runspaces, limited in time (a server that doesn't answer is a failed read, not a wait).
    $common = @{ Functions = (Get-DhcpReadFunction); Variables = (Get-DhcpReadVariable); Pool = (Get-DhcpReadPool); Context = $Item
                 OnDone = { param($context, $result, $problem, $timedOut) Complete-DhcpRead $context $result $problem $timedOut } }
    if ($Item.Kind -eq 'Server') {
        Start-BackgroundRead -Command 'Read-DhcpServer' -Arguments @($Item.Target) -Timeout (Get-DhcpTimeout Server) @common
    }
    else {
        Start-BackgroundRead -Command 'Read-DhcpScope' -Arguments @($Item.Target, $Item.ScopeId, $Item.ScopeName) -Timeout (Get-DhcpTimeout Scope) @common
    }
}

function Complete-DhcpRead($Item, $Result, $Problem, [bool]$TimedOut) {
    # A server's or a scope's read came in: kept in the cache, failed ones too, so that nothing asks again until Actualiser.
    # One that ran out of time is a failed read with its reason. A scope the server couldn't give is asked of its failover
    # partner before it's said to have failed, and kept under the server the rail names, whichever answered. A read of an
    # Actualiser that has since started again is dropped: its cache is gone. It only frees its server in the new queue
    # (Invoke-DhcpRefresh kept it busy there), without forgetting the same read wanted again since. Whatever goes wrong
    # while the answer is handled, the item's server is freed (the finally), or its queue would wait for it forever.
    $page = $script:DhcpPage
    if ($Item.Epoch -ne $page.Epoch) {
        Complete-DhcpQueueItem $page.Queue $Item -KeepWanted
        Invoke-DhcpQueue
        return
    }
    $keepWanted = $false
    $handled = $false
    try {
        $seconds = if ($Item.Kind -eq 'Server') { Get-DhcpTimeout Server } else { Get-DhcpTimeout Scope }
        $why = if ($TimedOut) { Get-DhcpTimeoutReason $seconds } else { ConvertTo-FrenchError "$Problem" }
        if ($Item.Kind -eq 'Server') {
            $read = if ($Result -and $Result.PSObject.Properties['Scopes']) { $Result } else { New-DhcpServerRead $Item.Target $why }
            Set-DhcpServerCache $read
        }
        else {
            $read = if ($Result -and $Result.PSObject.Properties['Leases']) { $Result } else { New-DhcpScopeRead $Item.Target $Item.ScopeId $why }
            # The partner has the same scope: asked at the front of its line, as the scope's read isn't done yet. Not one that
            # isn't to be read (removed, or not added yet while the two aren't known as a pair): it's never asked. Nor one
            # AD doesn't authorize, which the failover may name by an address: the reads go only to the servers AD lists, by
            # their DNS names, which Kerberos can vouch for. Nor one whose own read failed: asking a server that is down would
            # make the user wait for the scope's time limit.
            $listed = @($page.Servers | Where-Object { "$($_.Name)" -eq $Item.Partner }).Count -gt 0
            $partnerDown = $false
            if ($Item.Partner) { $partnerRead = Get-DhcpServerCache $Item.Partner; $partnerDown = [bool]($partnerRead -and $partnerRead.Problem) }
            if ($read.Problem -and $Item.Partner -and $Item.Target -ne $Item.Partner -and $listed -and -not $partnerDown -and (Test-DhcpAdded $Item.Partner $page.Added)) {
                $next = @{} + $Item
                $next.Target = $Item.Partner
                $next.Partner = ''
                # Which one failed first and why, for the line that says the scope can't be read if the partner fails too.
                $next.FirstServer = $Item.Target
                $next.FirstProblem = $read.Problem
                $keepWanted = $true
                (Get-DhcpQueueSlot $page.Queue $next.Target).Pending.Insert(0, $next)
            }
            else {
                # Both servers of a pair failed: each says why, unless it's the same reason.
                if ($read.Problem -and $Item['FirstProblem'] -and $Item.FirstProblem -ne $read.Problem) {
                    $first = (Tr '{0} : {1}') -f (Get-DhcpDistinctName $Item.FirstServer $script:DhcpPage.Servers), $Item.FirstProblem
                    $second = (Tr '{0} : {1}') -f (Get-DhcpDistinctName $Item.Target $script:DhcpPage.Servers), $read.Problem
                    $read = $read.PSObject.Copy()
                    $read.Problem = $first + (Tr ' ; ') + $second
                }
                # Under the server the scope is listed from, even when its partner gave the rows; From says which one did, for
                # the count's « lu à 14:32 sur DHCP-02 ».
                if ($Item.Server -ne $read.Server) {
                    $from = $read.Server
                    $read = $read.PSObject.Copy()
                    $read.Server = $Item.Server
                    Add-Member -InputObject $read -NotePropertyName From -NotePropertyValue $from -Force
                }
                Set-DhcpScopeCache $read
            }
        }
        # When the read came in, for the timing's tooltip (Get-DhcpTimingServer): by the read's key, so that a scope Actualiser
        # reads again in the background isn't one the search waited for. A scope handed to the failover partner isn't in yet.
        if ($page.Timing -and -not $page.Timing.Done -and -not $keepWanted) { $page.Timing.Arrived[$Item.Key] = Get-DhcpTimingElapsed $page.Timing }
        $handled = $true
    }
    finally {
        Complete-DhcpQueueItem $page.Queue $Item -KeepWanted:$keepWanted
        # The answer wasn't handled: the next read of the server still starts.
        if (-not $handled) { try { Invoke-DhcpQueue } catch { Write-Verbose "DHCP queue: $($_.Exception.Message)" } }
    }
    $page.ReadVersion++
    # The groups are made from the servers' reads only (Merge-DhcpServerScope): a scope's read changes none of them, and
    # ReadVersion, raised above, is what makes the view work out its rows again.
    if ($Item.Kind -eq 'Server') { Update-DhcpGroup }
    Update-DhcpWork
    Update-DhcpView
}

# ---- AD: where a lease's name is. ----

function Start-DhcpADLookup([object[]]$Rows) {
    # Asks AD for the names of rows not looked up yet, on the search runspaces, all in one read (Read-DhcpADMatch groups them
    # by domain and by batch): the grid says « … » for them meanwhile. Names AD already answered, or is being asked, aren't.
    # One lookup at a time for the page: a broad search draws its rows again every second, and a lookup for each would take
    # all the search runspaces. While one is under way the next is only remembered (ADWanted): when it ends, one is made for
    # the rows shown then.
    $page = $script:DhcpPage
    $names = @(Get-DhcpADName $Rows $page.ADCache $page.ADPending)
    if (-not $names.Count) { return }
    if ($page.ADBusy) { $page.ADWanted = $true; return }
    $page.ADBusy = $true
    $page.ADPending.UnionWith([string[]]$names)
    $queries = [Math]::Ceiling($names.Count / [double][Math]::Max(1, $script:DhcpADBatchSize)) + @($script:domainList).Count
    $seconds = Get-DhcpTimeout Match -Count $queries
    $arguments = @($names, $script:domainList, $script:defaultDomain, (Get-Date).Date, $script:SpecsCollectorPath)
    # Timing and At: the timing the lookup is made for and when it started, for the time's tooltip (Show-DhcpTiming).
    $context = @{ Epoch = $page.Epoch; Names = $names; Seconds = $seconds; Timing = $page.Timing; At = [System.Diagnostics.Stopwatch]::GetTimestamp() }
    try {
        Start-BackgroundRead -Command 'Read-DhcpADMatch' -Arguments $arguments -Functions (Get-DhcpReadFunction) -Variables (Get-DhcpReadVariable) `
            -Timeout $seconds -Context $context `
            -OnDone { param($context, $result, $problem, $timedOut) Complete-DhcpADLookup $context $result $problem $timedOut }
    }
    catch { Complete-DhcpADLookup $context $null $_.Exception.Message $false }
}

function Complete-DhcpADLookup($Context, $Result, $Problem, [bool]$TimedOut) {
    # AD's answer: kept by name until Actualiser, put in the rows shown, and the grid told to draw them again. A name AD
    # didn't answer for (its domain failed, the read ran out of time) is kept as not looked up, ADKind Unread, so it's
    # not asked again and again; the reason is in the bar under the grid.
    # An answer of before an Actualiser touches nothing: not even the names being asked, which Actualiser forgot and which
    # are the new lookup's if they're there.
    $page = $script:DhcpPage
    if ($Context.Epoch -ne $page.Epoch) { return }
    # The lookup's time, if it was made for the timing under way: one runs at a time, so their times add up.
    if ($Context['Timing'] -and [object]::ReferenceEquals($Context.Timing, $page.Timing)) {
        $page.Timing.AD += [long][System.Diagnostics.Stopwatch]::GetElapsedTime([long]$Context.At).TotalMilliseconds
        $page.Timing.ADCount++
    }
    $page.ADBusy = $false
    $wanted = $page.ADWanted
    $page.ADWanted = $false
    $page.ADPending.ExceptWith([string[]]@($Context.Names))
    $problems = [System.Collections.Generic.List[string]]::new()
    if ($Result -and $Result.PSObject.Properties['Matches']) {
        foreach ($match in @($Result.Matches)) { $page.ADCache[$match.Name] = $match }
        foreach ($each in @($Result.Problems)) { if ($each) { $problems.Add([string]$each) } }
    }
    else {
        $problems.Add($(if ($TimedOut) { Get-DhcpTimeoutReason $Context.Seconds } else { ConvertTo-FrenchError "$Problem" }))
    }
    foreach ($name in $Context.Names) {
        if ($null -eq $page.ADCache[$name]) {
            $page.ADCache[$name] = [pscustomobject]@{ Name = $name; ADKind = 'Unread'; ADText = ''; ADComputer = $null }
        }
    }
    foreach ($each in $problems) { if ($each -notin $page.ADProblems) { $page.ADProblems += $each } }
    if (-not $page.Root) { return }
    # The rows of both grids, those on show or not: the one that isn't shown keeps its rows (switching back to it replaces
    # nothing), and would stay at « … » for good if only the grid on show were filled. Only the rows of the names answered.
    $active = Get-DhcpPageActive
    foreach ($grid in $page.Leases, $page.Reservations) {
        if (Set-DhcpADMatch $grid.NameRows $page.ADCache ([string[]]@($Context.Names))) { Update-DhcpGridCell $grid }
    }
    Update-DhcpADNote
    Update-DhcpAction
    if ($wanted) { Start-DhcpADLookup @($active.Rows) }
    # The last lookup is done: its time joins the tooltip.
    if (-not $page.ADBusy) { Show-DhcpTiming -TipOnly }
}

# ---- What's shown. ----

function Update-DhcpGroup {
    # The rail's groups from what was read (every server of AD's list that's in the cache, added or not, so that a pair
    # read once and removed is one entry of Ajouter des serveurs…), the servers to read (Added: those added, or every one on
    # a small site, and the failover partner of a server added, as the pair is one entry), and the scope chosen: still
    # there, else (once everything is read that could have it) the first scope of the first group added.
    $page = $script:DhcpPage
    $reads = @(foreach ($server in $page.Servers) { $read = Get-DhcpServerCache $server.Name; if ($read) { $read } })
    $groups = @(Merge-DhcpServerScope $reads $page.Servers)
    $added = @(Resolve-DhcpAdded $page.Servers $page.Saved)
    # A server not added is never read, so Merge-DhcpServerScope makes no group for it: it gets one of its own, for Ajouter
    # des serveurs… (a pair of failover that isn't known to be one is two entries until one of them is read).
    $known = @($groups | ForEach-Object { $_.Servers } | ForEach-Object { "$_".ToLowerInvariant() })
    $extra = foreach ($server in $page.Servers) {
        if ("$($server.Name)".ToLowerInvariant() -in $known -or (Test-DhcpAdded $server.Name $added) -or (Get-DhcpServerCache $server.Name)) { continue }
        [pscustomobject]@{
            Id = $server.Name; Servers = @($server.Name); Label = Get-DhcpDistinctName $server.Name $script:DhcpPage.Servers
            Sub = $(if ($server.Name.Contains('.')) { ($server.Name -split '\.', 2)[1] } else { '' }); Problem = ''; Failed = @(); Scopes = @()
        }
    }
    # The label is the page's (Get-DhcpGroupLabel): a hub's partners aren't in failover with each other, and two servers of the
    # same first label are told apart by their domain.
    foreach ($group in $groups) { $group.Label = Get-DhcpGroupLabel $group.Servers }
    $page.Groups = @(@($groups) + @($extra) | Sort-Object { $_.Servers[0] })
    # The partner of a server added is read with it, once the two are known as a pair: the pair is one entry.
    $names = [System.Collections.Generic.List[string]]::new([string[]]$added)
    foreach ($group in Get-DhcpAddedGroup $page.Groups $added) {
        foreach ($name in $group.Servers) { $key = "$name".ToLowerInvariant(); if ($key -notin $names) { $names.Add($key) } }
    }
    $page.Added = $names.ToArray()
    $page.ReadVersion++
    $scopes = @(foreach ($group in Get-DhcpAddedGroup $page.Groups $page.Added) { foreach ($scope in $group.Scopes) { Get-DhcpScopeKey $scope } })
    if ($page.Selected -in $scopes) { return }
    # Actualiser reads the servers again: the scope that was chosen is kept while the server it's in hasn't answered.
    $unread = @(Get-DhcpAddedServer $page.Servers $page.Added | Where-Object { -not (Get-DhcpServerCache $_.Name) }).Count
    if ($page.Selected -and ($page.ListReading -or $unread)) { return }
    $page.Selected = Get-DhcpDefaultScope
}

function Get-DhcpDefaultScope {
    # The scope chosen when none is: the first of the first group added that has any, as the groups are in order (by the
    # name of their first server). A server not read yet that sorts before that group's may make an earlier group, so
    # nothing is chosen until it has answered (or failed): the one to come last doesn't hold back the others.
    $page = $script:DhcpPage
    foreach ($group in Get-DhcpAddedGroup $page.Groups $page.Added) {
        if (-not @($group.Scopes).Count) { continue }
        $first = [string]$group.Servers[0]
        $earlier = @(Get-DhcpAddedServer $page.Servers $page.Added | Where-Object { -not (Get-DhcpServerCache $_.Name) -and [string]::Compare($_.Name, $first, [System.StringComparison]::CurrentCultureIgnoreCase) -lt 0 })
        if ($earlier.Count) { return $null }
        return Get-DhcpScopeKey @($group.Scopes)[0]
    }
    $null
}

function Get-DhcpSelectedScope {
    # The scope row the rail has chosen, or nothing.
    $page = $script:DhcpPage
    foreach ($group in Get-DhcpAddedGroup $page.Groups $page.Added) {
        foreach ($scope in $group.Scopes) { if ((Get-DhcpScopeKey $scope) -eq $page.Selected) { return $scope } }
    }
}

function Get-DhcpAddedName {
    # The names, short, of the servers added: what the search says it looked in, which is those that could be read (or aren't
    # yet) and not those that couldn't, which have no scope to look in; with -Failed, those that couldn't, which it says apart.
    # Neither is a server that failed while its failover partner answered: the pair's scopes were searched through the
    # partner (its group has no Problem), and the rail says under the pair why that one didn't answer.
    param([switch]$Failed)
    $page = $script:DhcpPage
    $covered = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($group in @($page.Groups)) {
        if ($group -and -not $group.Problem -and @($group.Servers).Count -gt 1) { $covered.UnionWith([string[]]@($group.Servers)) }
    }
    @(Get-DhcpAddedServer $page.Servers $page.Added | Where-Object {
            $read = Get-DhcpServerCache $_.Name
            $bad = [bool]($read -and $read.Problem)
            if ($bad -and $covered.Contains("$($_.Name)")) { return $false }
            $bad -eq [bool]$Failed
        } | ForEach-Object { Get-DhcpDistinctName $_.Name $script:DhcpPage.Servers })
}

function Update-DhcpView {
    # Draws the page again from what's known: the message when DHCP can't be read at all, else the rail, the title and
    # figures, the grid and the bar. Does nothing before the page is built, so what's read is kept for when it is.
    $page = $script:DhcpPage
    $root = $page.Root
    if (-not $root) { return }
    # Invoke-DhcpQueue is starting reads, and one that failed asks for this again: once, when it's done.
    if ($page.InQueue) { $page.ViewAgain = $true; return }
    $message = if ($page.ModuleProblem) { $page.ModuleProblem }
               elseif ($page.ListProblem) { (Tr 'Liste des serveurs illisible : {0}') -f $page.ListProblem }
               elseif (-not $page.ListReading -and $page.Started -and -not @($page.Servers).Count) {
                   # Entries without a DNS name only: they're never asked (ConvertTo-DhcpServer), and there's no rail to show them in.
                   $names = @(@($page.NoFqdn) | ForEach-Object { $_.Name })
                   if ($names.Count) { (Tr 'Aucun serveur DHCP n''a de FQDN dans l''AD : {0}.') -f ($names -join ', ') } else { Tr 'Aucun serveur DHCP n''est autorisé dans l''AD.' }
               }
    $root.FindName('dhcp_message').Visibility = ConvertTo-Visibility ([bool]$message)
    $root.FindName('dhcp_main').Visibility = ConvertTo-Visibility (-not $message)
    if ($message) { $root.FindName('dhcp_message_text').Text = $message; return }
    # Before the rail: it's where a search's matches are worked out first, and that's part of the time.
    Start-DhcpTiming
    Update-DhcpRail
    Set-DhcpNoFqdnNote $root.FindName('dhcp_nofqdn') $page.NoFqdn
    Update-DhcpGrid
    Update-DhcpFooter
}

function Get-DhcpRailStructure {
    # What decides whether a group's block of the rail is built again, one key per group in the rail's order: whether it
    # has its Retirer, what it says (Label, Sub, whether it's a problem, its Failed lines) and which scopes, in which order, with their
    # names and prefixes. Hits, the scope chosen, percents and dimming aren't in it: they're updated in the buttons that exist
    # (Update-DhcpScopeItem). Per group: a server's read changes its own group only, and only its block is built again.
    param([object[]]$View = @())
    foreach ($group in $View) {
        $scopes = [string[]]@(foreach ($scope in $group.Scopes) { "$($scope.Key)|$($scope.Name)|$($scope.Prefix)" })
        ConvertTo-Json -Compress -InputObject @($group.Id, $group.Label, $group.Sub, [bool]$group.Warn, [string[]]@($group.Failed), [bool]$group.Removable, $scopes)
    }
}

function Get-DhcpRailFocus($Panel) {
    # Which Retirer or scope of the rail has the keyboard, as what finds it again after the rail is built anew: its
    # AutomationId and the place of its block. $null when the keys are elsewhere (a rebuild must not take them from the
    # search box or the grid).
    if (-not $Panel.IsKeyboardFocusWithin) { return $null }
    $focus = [System.Windows.Input.Keyboard]::FocusedElement
    if ($focus -isnot [System.Windows.DependencyObject]) { return $null }
    for ($index = 0; $index -lt $Panel.Children.Count; $index++) {
        if (@(Get-DhcpBlockElement $Panel.Children[$index]) -contains $focus) {
            return @{ Id = [System.Windows.Automation.AutomationProperties]::GetAutomationId($focus); Block = $index }
        }
    }
    $null
}

function Test-DhcpFocusFree {
    # Whether no control has the keys: none, the window itself, or an element the rail's rebuild took out of the window.
    # Then the rail may take them back; not from the search box, the grid or anything else the user went to.
    $now = [System.Windows.Input.Keyboard]::FocusedElement
    if ($null -eq $now -or $now -is [System.Windows.Window]) { return $true }
    $now -is [System.Windows.DependencyObject] -and -not [System.Windows.PresentationSource]::FromDependencyObject($now)
}

function Find-DhcpRailElement($Panel, $Focus, [switch]$Same) {
    # The Retirer or scope Get-DhcpRailFocus described, in the rail as it is now: the one with the same AutomationId, else,
    # when it's gone (its server was removed, so its scopes are), the first of the block now in its place, or of the nearest
    # before it that has one (a server with no scope on a small site has none). -Same: that one or none.
    if (-not $Focus -or -not $Panel.Children.Count) { return $null }
    if ($Focus.Id) {
        foreach ($block in $Panel.Children) {
            foreach ($element in Get-DhcpBlockElement $block) {
                if ([System.Windows.Automation.AutomationProperties]::GetAutomationId($element) -ceq $Focus.Id) { return $element }
            }
        }
    }
    if ($Same) { return $null }
    for ($index = [Math]::Min([int]$Focus.Block, $Panel.Children.Count - 1); $index -ge 0; $index--) {
        $first = Get-DhcpBlockElement $Panel.Children[$index] | Select-Object -First 1
        if ($first) { return $first }
    }
    $null
}

function Restore-DhcpRailFocus($Panel) {
    # After Actualiser, the keys given back to what had them in the rail (RailFocus), once it's there again. The servers come
    # back one at a time: while some are still read, only that one gets them, not the first to come back, whose Retirer
    # Espace would press. Once they're all read without it, what's in its place does. The keys that went somewhere else
    # meanwhile stay there.
    $page = $script:DhcpPage
    if (-not $page.RailFocus -or -not $Panel.Children.Count) { return }
    $reading = Test-DhcpReadPending
    if (Test-DhcpFocusFree) {
        $element = Find-DhcpRailElement $Panel $page.RailFocus -Same:$reading
        if ($element) { $null = $element.Focus() } elseif ($reading) { return }
    }
    $page.RailFocus = $null
}

function Get-DhcpBlockElement($Block) {
    # What can take the keys in a block of the rail, in order: its Retirer (in the header's grid), then its scopes' buttons.
    foreach ($child in $Block.Children) {
        if ($child -is [System.Windows.Controls.Button]) { $child }
        elseif ($child -is [System.Windows.Controls.Grid]) { foreach ($inner in $child.Children) { if ($inner -is [System.Windows.Controls.Button]) { $inner } } }
    }
}

function Show-DhcpRailMatch($View) {
    # During a search, the rail scrolled to the first scope whose name or prefix holds the text (Match), once for each search
    # text: a scope that comes later, or a hit, doesn't move the rail again. It waits until there is one.
    $page = $script:DhcpPage
    if (-not $page.Query) { $page.RailFind = ''; return }
    if ($page.RailFind -ceq $page.Query) { return }
    foreach ($group in $View) {
        foreach ($scope in $group.Scopes) {
            if (-not $scope.Match) { continue }
            $item = $page.RailItems[$scope.Key]
            if (-not $item) { return }
            $page.RailFind = $page.Query
            $item.BringIntoView()
            return
        }
    }
}

function Update-DhcpRail {
    # The rail: a group's block built again when its structure changed (its server added, read or failed, a scope
    # more), the others kept, and the buttons kept updated in place. A search that grows by a scope at a time would otherwise
    # parse a button's XAML for every scope at each one that arrives, and each server's read would build the whole rail again
    # (2.3 s at 1,000 scopes). Building a block anew destroys the Retirer or scope that has the keys: the one that took its
    # place gets them (a server removed with Space, a server's read arriving, Actualiser). RailKey '' builds every block anew.
    $page = $script:DhcpPage
    $page.ScopeWords = Get-DhcpScopeWord
    $searching = [bool]$page.Query
    $hits = @{}
    $failed = @()
    $problems = @{}
    if ($searching) {
        $result = (Get-DhcpViewRow).Result
        $hits = $result.Hits[$page.Mode]
        $failed = $result.Failed
        $problems = $result.Problems
    }
    $small = Test-DhcpSmallSite $page.Servers
    $view = @(Get-DhcpRailView $page.Groups $page.Added ([string]$page.Selected) $searching $hits $failed ([string]$page.Query) $problems (-not $small))
    # Ajouter des serveurs… while there's one to add: not on a small site, where they're all read.
    $page.Root.FindName('dhcp_add').Visibility = ConvertTo-Visibility (-not $small -and [bool]@(Get-DhcpPickGroup).Count)
    $keys = [string[]]@(Get-DhcpRailStructure $view)
    # With the number of groups first: an empty rail's key isn't '', which says to build every block anew.
    $structure = "$($keys.Count)`n" + [string]::Join("`n", $keys)
    if ($structure -cne $page.RailKey) {
        $panel = $page.Root.FindName('dhcp_rail')
        $focus = Get-DhcpRailFocus $panel
        if ($focus) { $page.RailFocus = $null }
        $old = if ($page.RailKey) { $page.RailBlocks } else { @{} }
        if (-not $page.RailKey) { $page.RailItems = @{}; $page.RailState = @{} }
        $wanted = @{}
        for ($i = 0; $i -lt $view.Count; $i++) { $wanted[[string]$view[$i].Id] = $keys[$i] }
        # The buttons of the blocks that go or change go first: a scope keeps its key in its new block (a pair found once
        # both partners are read), whose button takes the old one's place.
        foreach ($id in @($old.Keys)) {
            if ($wanted[$id] -ceq $old[$id].Key) { continue }
            foreach ($key in $old[$id].Scopes) { $page.RailItems.Remove($key); $page.RailState.Remove($key) }
        }
        $blocks = @{}
        $order = [string[]]@(foreach ($group in $view) { [string]$group.Id })
        $built = [bool[]]::new($view.Count)
        for ($i = 0; $i -lt $view.Count; $i++) {
            $group = $view[$i]
            $kept = $old[$order[$i]]
            if ($kept -and $kept.Key -ceq $keys[$i]) {
                $blocks[$order[$i]] = $kept
                # Kept: its buttons say what changed since (hits, the scope chosen), as they would without a rebuild.
                foreach ($scope in $group.Scopes) { Update-DhcpScopeItem $page.RailItems[$scope.Key] $scope }
                continue
            }
            $blocks[$order[$i]] = @{ Key = $keys[$i]; Block = (New-DhcpGroupBlock $group); Scopes = [string[]]@($group.Scopes | ForEach-Object { $_.Key }) }
            $built[$i] = $true
        }
        # Same groups in the same order: the changed blocks are put in their place, the others aren't touched (their buttons
        # keep the keys and the layout they had). Else the rail is laid out again with the blocks kept.
        if ($page.RailKey -and [System.Linq.Enumerable]::SequenceEqual([string[]]$order, [string[]]@($page.RailOrder)) -and $panel.Children.Count -eq $order.Count) {
            for ($i = 0; $i -lt $order.Count; $i++) {
                if (-not $built[$i]) { continue }
                $panel.Children.RemoveAt($i)
                $panel.Children.Insert($i, $blocks[$order[$i]].Block)
            }
        }
        else {
            $panel.Children.Clear()
            foreach ($id in $order) { $null = $panel.Children.Add($blocks[$id].Block) }
        }
        $page.RailKey = $structure
        $page.RailBlocks = $blocks
        $page.RailOrder = $order
        if ($focus -and $panel.Children.Count) {
            $element = Find-DhcpRailElement $panel $focus
            if ($element -and -not $element.IsKeyboardFocused) { $null = $element.Focus() }
        }
        # Emptied by Actualiser: kept for when the servers are back (Restore-DhcpRailFocus, below).
        elseif ($focus) { $page.RailFocus = $focus }
    }
    else {
        foreach ($group in $view) {
            foreach ($scope in $group.Scopes) { Update-DhcpScopeItem $page.RailItems[$scope.Key] $scope }
        }
    }
    Restore-DhcpRailFocus $page.Root.FindName('dhcp_rail')
    Show-DhcpRailMatch $view
}

function New-DhcpGroupBlock($Group) {
    # A server's (or a failover pair's) block of the rail: its name, what it says under it and its Retirer (×, not on a small
    # site), the servers that couldn't be read, and its scopes.
    $block = [System.Windows.Controls.StackPanel]::new()
    $block.Margin = [System.Windows.Thickness]::new(0, 6, 0, 4)
    # Opaque, as wide as the scopes and above them: they go under it while it's held at the top (Update-DhcpRailPin).
    $header = [System.Windows.Controls.Grid]::new()
    $header.SetResourceReference([System.Windows.Controls.Panel]::BackgroundProperty, 'R.Surface')
    [System.Windows.Controls.Panel]::SetZIndex($header, 1)
    $null = $header.ColumnDefinitions.Add([System.Windows.Controls.ColumnDefinition]::new())
    $side = [System.Windows.Controls.ColumnDefinition]::new()
    $side.Width = [System.Windows.GridLength]::Auto
    $null = $header.ColumnDefinitions.Add($side)
    $label = [System.Windows.Controls.TextBlock]::new()
    $label.Text = $Group.Label
    $label.TextTrimming = 'CharacterEllipsis'
    $label.SetResourceReference([System.Windows.Controls.TextBlock]::FontWeightProperty, 'R.FontWeightStrong')
    $label.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Text')
    $sub = [System.Windows.Controls.TextBlock]::new()
    $sub.Text = $Group.Sub
    $sub.FontSize = 12
    $sub.TextWrapping = 'Wrap'
    $sub.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $(if ($Group.Warn) { 'R.WarnText' } else { 'R.Muted' }))
    $content = [System.Windows.Controls.StackPanel]::new()
    $content.Margin = [System.Windows.Thickness]::new(4, 2, 0, 2)
    $null = $content.Children.Add($label)
    $null = $content.Children.Add($sub)
    $id = ($Group.Label -replace '[^\p{L}\p{N}]+', '_')
    [System.Windows.Automation.AutomationProperties]::SetAutomationId($content, "dhcp_group_$id")
    $null = $header.Children.Add($content)
    if ($Group.Removable) {
        $remove = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon '<Button xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" VerticalAlignment="Top" Margin="6,2,0,2">{{icon:x:14}}</Button>'))
        $remove.Style = $script:DhcpPage.Root.FindResource('Btn.Mini')
        $remove.CommandParameter = $Group.Id
        $remove.ToolTip = (Tr 'Retirer {0} : il n''est plus interrogé') -f $Group.Label
        [System.Windows.Controls.Grid]::SetColumn($remove, 1)
        [System.Windows.Automation.AutomationProperties]::SetAutomationId($remove, "dhcp_remove_$id")
        # What a screen reader says of it: the action, then what the block says under the name (its domain, « basculement »,
        # or what went wrong), with the servers that couldn't be read.
        [System.Windows.Automation.AutomationProperties]::SetName($remove, (Tr 'Retirer {0}') -f $Group.Label)
        [System.Windows.Automation.AutomationProperties]::SetHelpText($remove, ((@($Group.Sub) + @($Group.Failed) | Where-Object { $_ }) -join ', '))
        $remove.Add_Click({ param($button) Remove-DhcpGroup ([string]$button.CommandParameter) })
        $null = $header.Children.Add($remove)
    }
    # The line between it and the scopes that go under it, only while they do.
    $line = [System.Windows.Controls.Border]::new()
    $line.Height = 1
    $line.VerticalAlignment = 'Bottom'
    $line.Visibility = 'Collapsed'
    $line.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'R.Border')
    [System.Windows.Controls.Grid]::SetColumnSpan($line, 2)
    $null = $header.Children.Add($line)
    $header.Tag = $line
    # A block built again while its scopes are scrolled: its new header takes the old one's place once it's laid out.
    $header.Add_SizeChanged({ Update-DhcpRailPin })
    $null = $block.Children.Add($header)
    foreach ($line in $Group.Failed) {
        $note = [System.Windows.Controls.TextBlock]::new()
        $note.Text = $line
        $note.FontSize = 12
        $note.TextWrapping = 'Wrap'
        $note.Margin = [System.Windows.Thickness]::new(25, 0, 0, 1)
        $note.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Muted')
        $null = $block.Children.Add($note)
    }
    foreach ($scope in $Group.Scopes) { $null = $block.Children.Add((New-DhcpScopeItem $scope $Group.Label)) }
    $block
}

function Update-DhcpRailPin {
    # The server whose scopes are scrolled stays named at the top of the rail: its header follows the scroll inside its block,
    # whose end pushes it out as the next server comes. The header itself is moved, not a copy: its Retirer still works, and a
    # screen reader has it once. The other headers are where they're laid out.
    $page = $script:DhcpPage
    $offset = $page.Root.FindName('dhcp_rail_scroll').VerticalOffset
    $pinned = $null
    $shift = 0.0
    if ($offset -gt 0) {
        foreach ($block in $page.Root.FindName('dhcp_rail').Children) {
            $past = $offset - [System.Windows.Media.VisualTreeHelper]::GetOffset($block).Y
            if ($past -ge $block.ActualHeight) { continue }
            $header = $block.Children[0]
            $shift = [Math]::Min($past, $block.ActualHeight - $header.ActualHeight)
            if ($shift -gt 0) { $pinned = $header }
            break
        }
    }
    $old = $page.RailPinned
    if ($old -and -not [object]::ReferenceEquals($old, $pinned)) {
        $old.RenderTransform = [System.Windows.Media.Transform]::Identity
        $old.Tag.Visibility = 'Collapsed'
    }
    if ($pinned) {
        $pinned.RenderTransform = [System.Windows.Media.TranslateTransform]::new(0, $shift)
        $pinned.Tag.Visibility = 'Visible'
    }
    $page.RailPinned = $pinned
}

function Get-DhcpRailNext($Panel, $Element, [int]$Step) {
    # The Retirer or scope after $Element in the rail's order ($Step 1), or before it (-1); none past its ends.
    for ($index = 0; $index -lt $Panel.Children.Count; $index++) {
        $elements = @(Get-DhcpBlockElement $Panel.Children[$index])
        $at = [Array]::IndexOf($elements, $Element)
        if ($at -lt 0) { continue }
        $at += $Step
        if ($at -ge 0 -and $at -lt $elements.Count) { return $elements[$at] }
        for ($index += $Step; $index -ge 0 -and $index -lt $Panel.Children.Count; $index += $Step) {
            $elements = @(Get-DhcpBlockElement $Panel.Children[$index])
            if ($elements.Count) { return $elements[$(if ($Step -gt 0) { 0 } else { -1 })] }
        }
        return $null
    }
    $null
}

function Invoke-DhcpRailKey($Panel, $e) {
    # ↑ and ↓ in the rail, by its order: WPF goes by where things show, and from the scope under the header held at the top, ↑
    # would go to that header's Retirer, which Espace presses, instead of the scope before.
    if ($e.Key -notin 'Up', 'Down' -or (Get-DhcpKeyModifier) -ne [System.Windows.Input.ModifierKeys]::None) { return }
    $next = Get-DhcpRailNext $Panel $e.OriginalSource $(if ($e.Key -eq 'Down') { 1 } else { -1 })
    if (-not $next) { return }
    $null = $next.Focus()
    $e.Handled = $true
}

function Show-DhcpRailScope($Panel, $e) {
    # A scope asked into view (the arrows, a search's match): with its server's header above it, which would otherwise cover it.
    $item = $e.TargetObject
    # Not the request made here, nor a Retirer's: its header is already in sight, or is where it's laid out.
    if (-not $e.TargetRect.IsEmpty -or $item -isnot [System.Windows.Controls.Button]) { return }
    $block = $item.Parent
    if ($block -isnot [System.Windows.Controls.StackPanel] -or -not [object]::ReferenceEquals($block.Parent, $Panel)) { return }
    # A block just built has no height yet.
    $item.UpdateLayout()
    if (-not $item.ActualHeight) { return }
    $e.Handled = $true
    $room = $block.Children[0].ActualHeight
    $item.BringIntoView([System.Windows.Rect]::new(0, -$room, $item.ActualWidth, $item.ActualHeight + $room))
}

function New-DhcpScopeItem($Scope, [string]$GroupLabel) {
    # A scope of the rail, a button: its name, « 84 % » (or its hits in a search), a bar as full as it is (in red from 90 %),
    # its prefix; muted and « inactive » when it's off, dimmed when a search found nothing in it. What changes without the
    # structure (Update-DhcpScopeItem) is set there; this gives the button what doesn't, and keeps it by key.
    $item = [System.Windows.Markup.XamlReader]::Parse($script:DhcpScopeItemXaml)
    $item.Style = $script:DhcpPage.Root.FindResource('Dhcp.Scope')
    $item.CommandParameter = $Scope.Key
    $id = ("$GroupLabel $($Scope.Key)" -replace '[^\p{L}\p{N}.]+', '_')
    [System.Windows.Automation.AutomationProperties]::SetAutomationId($item, "dhcp_scope_$id")
    $item.FindName('scope_name').Text = $Scope.Name
    $item.FindName('scope_prefix').Text = $Scope.Prefix
    $item.Add_Click({ param($control) Select-DhcpScope ([string]$control.CommandParameter) })
    $script:DhcpPage.RailItems[$Scope.Key] = $item
    Update-DhcpScopeItem $item $Scope
    $item
}

function Get-DhcpScopeWord {
    # The words of a scope button's speech, in this run's language: worked out once for a redraw of the rail (Update-DhcpRail
    # keeps them in ScopeWords), not by each of a thousand buttons.
    @{
        OneHit = Tr '1 résultat'; Hits = Tr '{0} résultats'; NoHit = Tr 'aucun résultat'; Waiting = Tr 'pas encore lue'
        Failed = Tr 'Étendue illisible : {0}'; Unreadable = Tr 'illisible'; Full = Tr 'remplie à {0} %'; Off = Tr 'inactive'
        Chosen = Tr 'choisie'
    }
}

function Get-DhcpScopeSpeech($Scope, [hashtable]$Words) {
    # What a screen reader says of a scope's button: its name and prefix (two scopes can have the same name), then what the
    # button shows, a bar and a badge that it can't read out: how full it is or « inactive », the hits, the wait or why the
    # scope couldn't be read, and whether it's the one chosen. $Words: Get-DhcpScopeWord's, when the caller has them.
    if (-not $Words) { $Words = Get-DhcpScopeWord }
    $badge = $Scope.Badge
    $state = if ($badge -eq 'Hits') { if ($Scope.HitCount) { Format-DhcpCount $Scope.HitCount $Words.OneHit $Words.Hits } else { $Words.NoHit } }
             elseif ($badge -eq 'Waiting') { $Words.Waiting }
             elseif ($badge -eq 'Failed') { if ($Scope.Problem) { $Words.Failed -f $Scope.Problem } else { $Words.Unreadable } }
             elseif ($Scope.Active) { $Words.Full -f $Scope.Percent }
             else { $Words.Off }
    $text = "$($Scope.Name), $($Scope.Prefix), $state"
    if ($Scope.Selected) { $text += ', ' + $Words.Chosen }
    $text
}

function Update-DhcpScopeItem($Item, $Scope) {
    # What a scope's button shows that can change while its place in the rail doesn't: chosen or not, the percent and its
    # bar, « inactive », the hits, « … » or « ! » of a search (with the reason as its tooltip), dimmed, and what a screen reader
    # says of it. Done only when it differs from what it showed.
    $page = $script:DhcpPage
    $state = "$($Scope.Selected)|$($Scope.Badge)|$($Scope.HitCount)|$($Scope.Percent)|$($Scope.Active)|$($Scope.Dim)|$($Scope.Problem)"
    if ($page.RailState[$Scope.Key] -ceq $state) { return }
    $page.RailState[$Scope.Key] = $state
    if ($Scope.Selected) { $Item.SetResourceReference([System.Windows.Controls.Control]::BackgroundProperty, 'R.Selection') }
    else { $Item.ClearValue([System.Windows.Controls.Control]::BackgroundProperty) }
    $Item.Opacity = if ($Scope.Dim) { 0.45 } else { 1.0 }
    $words = $page.ScopeWords
    if (-not $words) { $words = Get-DhcpScopeWord }
    [System.Windows.Automation.AutomationProperties]::SetName($Item, (Get-DhcpScopeSpeech $Scope $words))
    $Item.ToolTip = if ($Scope.Badge -eq 'Failed' -and $Scope.Problem) { $words.Failed -f $Scope.Problem }
    $count = $Item.FindName('scope_count')
    $hitBox = $Item.FindName('scope_hits')
    $full = $Scope.Percent -ge 90
    $muted = 'R.Muted'
    $hitBox.Visibility = 'Collapsed'
    $count.Visibility = 'Visible'
    switch ($Scope.Badge) {
        'Hits' { $hitBox.Visibility = 'Visible'; $Item.FindName('scope_hits_text').Text = [string]$Scope.HitCount; $count.Visibility = 'Collapsed' }
        'Waiting' { $count.Text = [string][char]0x2026; $muted = 'R.Faint' }
        'Failed' { $count.Text = '!'; $muted = 'R.WarnText' }
        default {
            $count.Text = if ($Scope.Active) { (Tr '{0} %') -f $Scope.Percent } else { '' }
            if ($full) { $muted = 'R.DangerText' }
        }
    }
    $count.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $muted)
    $percent = if ($Scope.Active) { $Scope.Percent } else { 0 }
    $Item.FindName('scope_fill').Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, $percent), 'Star')
    $Item.FindName('scope_rest').Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, 100 - $percent), 'Star')
    $Item.FindName('scope_bar').SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $(if ($full) { 'R.DangerText' } else { 'R.Accent' }))
    $off = $Item.FindName('scope_off')
    if ($Scope.Active) {
        $Item.ClearValue([System.Windows.Controls.Control]::ForegroundProperty)
        $off.Visibility = 'Collapsed'
    }
    else {
        $Item.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, 'R.Faint')
        $off.Text = Tr 'inactive'
        $off.Visibility = 'Visible'
    }
}

function Get-DhcpViewRow {
    # What the grid shows for the mode: a search's matches, or the scope's leases or reservations once read. Also the figures
    # the title, the count and the empty grid are made from (Result, Scope, Read). Kept until something read, chosen or
    # searched changes (ReadVersion, which every change of groups and of boxes raises): a search is worked out once for a
    # redraw, not by each part of it.
    $page = $script:DhcpPage
    $modelKey = "$($page.Mode)|$($page.Query)|$($page.Selected)|$($page.ReadVersion)"
    if ($page.ModelKey -eq $modelKey) { return $page.Model }
    $result = $null
    $scope = $null
    $read = $null
    if ($page.Query) {
        $result = Get-DhcpSearchResult $page.Groups $page.Added $page.Query -Memo $page.SearchMemo
        $rows = if ($page.Mode -eq 'Leases') { $result.Leases } else { $result.Reservations }
    }
    else {
        $scope = Get-DhcpSelectedScope
        $read = if ($scope) { Get-DhcpScopeRead $scope }
        $rows = if ($read -and -not $read.Problem) { if ($page.Mode -eq 'Leases') { $read.Leases } else { $read.Reservations } } else { @() }
    }
    $page.Model = [pscustomobject]@{ Rows = @($rows); Result = $result; Scope = $scope; Read = $read }
    $page.ModelKey = $modelKey
    $page.Model
}

function Update-DhcpGrid {
    # The title, the figures, the toggle and the rows. The rows are replaced only when what they're made of changed (the
    # mode, the search, the scope, something read): a read of another scope changes nothing here.
    $page = $script:DhcpPage
    $root = $page.Root
    $model = Get-DhcpViewRow
    $searching = [bool]$page.Query
    $names = @(Get-DhcpAddedName)
    $title = $root.FindName('dhcp_title')
    $subtitle = $root.FindName('dhcp_subtitle')
    if ($searching) {
        $title.Text = (Tr 'Résultats pour « {0} »') -f $page.Query
        # The scopes searched: all of them, or for a whole address those that can hold it (Test-DhcpSearchScope).
        # The servers named are those that were read: one that failed has no scope in the count, and is said under the grid.
        $searched = [int]$model.Result.Total
        $failedNames = @(Get-DhcpAddedName -Failed)
        $where = Join-DhcpName $(if ($names.Count) { $names } else { $failedNames })
        $subtitle.Text = if (-not ($names.Count + $failedNames.Count)) { Tr 'Aucun serveur ajouté' }
                         elseif ($searched -eq 0) { (Tr 'Dans aucune étendue de {0}') -f $where }
                         elseif ($searched -eq 1) { (Tr 'Dans 1 étendue de {0}') -f $where }
                         else { (Tr 'Dans les {0} étendues de {1}') -f $searched.ToString('N0', (Get-TextCulture)), $where }
    }
    elseif ($model.Scope) {
        $scope = $model.Scope
        $title.Text = $scope.Name
        $servers = if ($scope.Partner) { "$(Get-DhcpDistinctName $scope.Server $script:DhcpPage.Servers) ⇄ $(Get-DhcpDistinctName $scope.Partner $script:DhcpPage.Servers)" } else { Get-DhcpDistinctName $scope.Server $script:DhcpPage.Servers }
        $subtitle.Text = @($scope.Prefix, $scope.Range, ((Tr 'bail : {0}') -f $scope.DurationText), $servers) -join ' · '
    }
    else {
        $title.Text = 'DHCP'
        $subtitle.Text = ''
    }
    # The strip: a scope's figures, which a search and a scope that's off don't have.
    $strip = $root.FindName('dhcp_strip')
    if (-not $searching -and $model.Scope -and $model.Scope.Active) {
        $figures = Get-DhcpStrip $model.Scope
        $strip.Visibility = 'Visible'
        $root.FindName('dhcp_strip_col_leases').Width = [System.Windows.GridLength]::new($figures.LeaseShare, 'Star')
        $root.FindName('dhcp_strip_col_reserved').Width = [System.Windows.GridLength]::new($figures.ReservedShare, 'Star')
        $root.FindName('dhcp_strip_col_free').Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, 1 - $figures.LeaseShare - $figures.ReservedShare), 'Star')
        $root.FindName('dhcp_strip_leases').Text = Format-DhcpCount $figures.Leases (Tr '1 bail') (Tr '{0} baux')
        $root.FindName('dhcp_strip_reserved').Text = Format-DhcpCount $figures.Reserved (Tr '1 réservation') (Tr '{0} réservations')
        $root.FindName('dhcp_strip_free').Text = Format-DhcpCount $figures.Free (Tr '1 libre') (Tr '{0} libres')
        $root.FindName('dhcp_strip_percent').Text = $figures.PercentText
    }
    else { $strip.Visibility = 'Collapsed' }
    # Baux (N) and Réservations (N): N is what a search found, or what the scope holds once read.
    $leasesCount = $null
    $reservationsCount = $null
    if ($model.Result) { $leasesCount = @($model.Result.Leases).Count; $reservationsCount = @($model.Result.Reservations).Count }
    elseif ($model.Read -and -not $model.Read.Problem) { $leasesCount = @($model.Read.Leases).Count; $reservationsCount = @($model.Read.Reservations).Count }
    $root.FindName('dhcp_mode_leases').Content = if ($null -ne $leasesCount) { (Tr 'Baux ({0})') -f $leasesCount.ToString('N0', (Get-TextCulture)) } else { Tr 'Baux' }
    $root.FindName('dhcp_mode_reservations').Content = if ($null -ne $reservationsCount) { (Tr 'Réservations ({0})') -f $reservationsCount.ToString('N0', (Get-TextCulture)) } else { Tr 'Réservations' }
    # The rows: while a search still has scopes to read, at most once a second (the rail, the counts and the footer follow
    # every arrival, which is cheap), else at once. The time a redraw is made is taken when it's done: a redraw of 56,000
    # rows takes seconds, and the second to wait is from its end (taken before, the next arrival would find it already past
    # and redraw too, for every arrival).
    $now = [datetime]::Now
    $pending = $searching -and $model.Result.Read -lt $model.Result.Total
    if (Test-DhcpRowRedraw $page.RowsAt $now $pending) {
        $page.RowTimer.Stop()
        if (-not (Test-DhcpSameRow $model.Rows (Get-DhcpPageActive).Rows)) {
            $drawn = [System.Diagnostics.Stopwatch]::StartNew()
            Set-DhcpRow $model.Rows
            $page.RowsAt = [datetime]::Now
            # The tooltip's Grille: the last redraw before the timing is done.
            if ($page.Timing -and -not $page.Timing.Done) { $page.Timing.Grid = $drawn.ElapsedMilliseconds }
        }
    }
    elseif (-not $page.RowTimer.IsEnabled) {
        $page.RowTimer.Interval = [timespan]::FromMilliseconds([Math]::Max(50, 1000 - ($now - $page.RowsAt).TotalMilliseconds))
        $page.RowTimer.Start()
    }
    Update-DhcpCount (Get-DhcpPageActive)
    Complete-DhcpTiming $model
}

function Test-DhcpRowRedraw {
    # Whether the grid's rows are replaced now: always, unless a search still has scopes to read ($Pending), when it's at most
    # once a second ($LastAt: when they last were): a broad search holds thousands of rows, and replacing them at each of
    # a hundred scopes' arrival would keep the window busy for the whole search. What's found meanwhile comes with the timer.
    param([datetime]$LastAt, [datetime]$Now, [bool]$Pending)
    -not $Pending -or ($Now - $LastAt).TotalMilliseconds -ge 1000
}

function Request-DhcpRowRedraw {
    # The next Update-DhcpGrid replaces the rows whatever the pace: after what the user did (a query, Baux or Réservations,
    # Actualiser, a box, a scope).
    $script:DhcpPage.RowsAt = [datetime]::MinValue
}

function Clear-DhcpTime {
    # The grids' « · 17 lignes exportées » (Export-PageRow writes it, with the file's path as its tooltip) goes when the rows
    # shown change: it said something of rows no longer there.
    $root = $script:DhcpPage.Root
    if (-not $root) { return }
    foreach ($name in 'dhcp_time', 'dhcpr_time') {
        $time = $root.FindName($name)
        $time.Text = ''
        Set-SearchTimingTip $time $null
    }
}

# ---- How long a search took. ----
# As on the other pages, « en 1 234 ms » after the count, with where the time went in its tooltip. What's timed is a search
# (from its start to when every scope it looks in has been read and its rows are shown) or a scope chosen (until its leases
# are shown). The servers' reads queue one behind another, so each server's line says when its last read came in, counted
# from the start, rather than how long its reads took: what the user waited for. AD's lookup of the rows' names comes after
# the rows show, so it isn't in the time; its own is added to the tooltip when it's done.

function New-DhcpTiming([string]$Key) {
    # Key: what's timed, « search|text » or « scope|key » (Start-DhcpTiming), '' when it's not known yet. Arrived: when each
    # read came in, by its queue key, in ms from the start. Total and Grid: the time, and the last redraw's. AD, ADCount:
    # AD's lookups' time and number. Servers: the tooltip's lines once it's done (Get-DhcpTimingServer).
    @{
        Key = $Key; Start = [System.Diagnostics.Stopwatch]::GetTimestamp(); Arrived = @{}; Done = $false
        Total = [long]0; Grid = [long]0; AD = [long]0; ADCount = 0; Servers = @()
    }
}

function Get-DhcpTimingElapsed($Timing) {
    # The ms since the timing started.
    [long][System.Diagnostics.Stopwatch]::GetElapsedTime([long]$Timing.Start).TotalMilliseconds
}

function Start-DhcpTiming {
    # A new timing when what's shown changes (another search, another scope), or when the work starts again (-Again:
    # Actualiser, a box ticked). One whose Key isn't known yet (the servers aren't read, no scope is chosen) takes the first
    # it's given: the time a scope takes to show after the tab opens counts the servers' reads.
    param([switch]$Again)
    $page = $script:DhcpPage
    $key = if ($page.Query) { "search|$($page.Query)" } elseif ($page.Selected) { "scope|$($page.Selected)" } else { '' }
    $timing = $page.Timing
    if ($Again -or -not $timing -or ($timing.Key -and $timing.Key -cne $key)) { $page.Timing = New-DhcpTiming $key }
    elseif (-not $timing.Key) { $timing.Key = $key }
}

function Test-DhcpReadPending {
    # Whether AD's list or a server added is still to come (read, or in line for it).
    $page = $script:DhcpPage
    $page.ListReading -or [bool]@(Get-DhcpAddedServer $page.Servers $page.Added | Where-Object { -not (Get-DhcpServerCache $_.Name) }).Count
}

function Complete-DhcpTiming($Model) {
    # The timing ends once the rows it waited for are shown: a search's when every scope it looks in has been read (failed
    # ones too) and no server added is still to come, a scope's when its read is in. Update-DhcpGrid calls it last, after
    # the redraw.
    $page = $script:DhcpPage
    $timing = $page.Timing
    if (-not $timing -or $timing.Done -or -not $timing.Key) { return }
    if ($page.Query) {
        if ((Test-DhcpReadPending) -or -not $Model.Result -or $Model.Result.Read -lt $Model.Result.Total) { return }
    }
    elseif (-not $Model.Read) { return }
    $timing.Done = $true
    $timing.Total = Get-DhcpTimingElapsed $timing
    $timing.Servers = @(Get-DhcpTimingServer $page.Groups $page.Added $Model $page.Query $page.Selected $timing.Arrived)
    Show-DhcpTiming
}

function Get-DhcpTimingServer {
    # The tooltip's lines: one for each group of servers added that the search looked in (or the group of the scope shown),
    # by its rail label. At: when the last of its reads the timing waited for came in (its scopes', its servers'), in ms from
    # the start; nothing when everything was already read (« en mémoire »). Scopes: how many were searched. Leases and
    # Reservations: the rows found. Failed: its server couldn't be read, or none of its scopes searched could.
    param([object[]]$Groups = @(), [string[]]$Added = @(), $Model, [string]$Query = '', [string]$Selected = '', [hashtable]$Arrived = @{})
    # Test-DhcpSearchScope's rule, with the text looked at once.
    $address = if ($Query -and (Test-DhcpWholeAddress $Query)) { "$Query".Trim() } else { '' }
    foreach ($group in Get-DhcpAddedGroup $Groups $Added) {
        $keys = @(foreach ($scope in $group.Scopes) {
                $key = Get-DhcpScopeKey $scope
                if ($Query) { if (-not $address -or (Test-DhcpInScope $scope $address)) { $key } }
                elseif ($key -eq $Selected) { $key }
            })
        if (-not $keys.Count -and -not ($Query -and $group.Problem)) { continue }
        $leases = 0
        $reservations = 0
        $failed = 0
        if ($Query) {
            foreach ($key in $keys) {
                if (@($Model.Result.Failed) -contains $key) { $failed++ }
                $leases += [int]$Model.Result.Hits.Leases[$key]
                $reservations += [int]$Model.Result.Hits.Reservations[$key]
            }
        }
        elseif ($Model.Read.Problem) { $failed = 1 }
        else { $leases = @($Model.Read.Leases).Count; $reservations = @($Model.Read.Reservations).Count }
        $reads = @($keys | ForEach-Object { "scope|$_" }) + @($group.Servers | ForEach-Object { "server|$("$_".ToLowerInvariant())" })
        $times = @(foreach ($read in $reads) { if ($Arrived.ContainsKey($read)) { [long]$Arrived[$read] } })
        [pscustomobject]@{
            Name = $group.Label; At = $(if ($times.Count) { [long]($times | Measure-Object -Maximum).Maximum } else { $null })
            Scopes = $keys.Count; Leases = $leases; Reservations = $reservations
            Failed = [bool]$group.Problem -or ($keys.Count -gt 0 -and $failed -eq $keys.Count)
        }
    }
}

function Get-DhcpTimingTable($Timing, [string]$Mode, [bool]$WithAD) {
    # The tooltip's table, as Get-SearchTimingTable makes the other pages' (New-SearchTimingTip draws both): each group's
    # time, scopes and rows (Baux or Réservations, the grid shown's), the grid's time, then AD's lookup when it's done
    # ($WithAD) and there was one. Lines: the same as sentences, for screen readers.
    $culture = Get-TextCulture
    $leases = $Mode -eq 'Leases'
    $format = if ($leases) { Tr '{0} : DHCP {1}, étendues : {2}, baux : {3}' } else { Tr '{0} : DHCP {1}, étendues : {2}, réservations : {3}' }
    $domains = [System.Collections.Generic.List[object]]::new()
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($server in @($Timing.Servers)) {
        $time = if ($server.Failed) { Tr 'illisible' } elseif ($null -eq $server.At) { Tr 'en mémoire' } else { "$(([long]$server.At).ToString('N0', $culture)) ms" }
        $scopes = ([int]$server.Scopes).ToString('N0', $culture)
        $rows = ([int]$(if ($leases) { $server.Leases } else { $server.Reservations })).ToString('N0', $culture)
        $domains.Add([pscustomobject]@{ Name = $server.Name; Cells = @($time, $scopes, $rows) })
        $lines.Add(($format -f $server.Name, $time, $scopes, $rows))
    }
    $grid = ([long]$Timing.Grid).ToString('N0', $culture)
    $lines.Add(((Tr 'Grille : {0} ms') -f $grid))
    $extra = @()
    if ($WithAD -and $Timing.ADCount) {
        $ad = ([long]$Timing.AD).ToString('N0', $culture)
        $extra = @([pscustomobject]@{ Name = Tr 'Emplacement AD'; Text = "$ad ms" })
        $lines.Add(((Tr 'Emplacement AD : {0} ms') -f $ad))
    }
    $rowsName = if ($leases) { Tr 'Baux' } else { Tr 'Réservations' }
    [pscustomobject]@{ Columns = @('DHCP', (Tr 'Étendues'), $rowsName); Domains = $domains.ToArray(); Grid = "$grid ms"; Extra = $extra; Lines = $lines.ToArray() }
}

function Get-DhcpTimingText($Timing) {
    # What follows the count: « · en 1 234 ms », as an export's « · 17 lignes exportées » does.
    '· ' + ((Tr 'en {0} ms') -f ([long]$Timing.Total).ToString('N0', (Get-TextCulture)))
}

function Show-DhcpTiming {
    # The time after the count of the grid shown, with its table in the tooltip, once the timing is done. -TipOnly, when AD's
    # lookup ends: the tooltip again, with its time, if the time is still what's there (an export's line replaces it).
    param([switch]$TipOnly)
    $page = $script:DhcpPage
    $timing = $page.Timing
    if (-not $page.Root -or -not $timing -or -not $timing.Done) { return }
    $time = $page.Root.FindName("$((Get-DhcpPageActive).Prefix)_time")
    $text = Get-DhcpTimingText $timing
    if ($TipOnly -and $time.Text -cne $text) { return }
    $time.Text = $text
    Set-SearchTimingTip $time (Get-DhcpTimingTable $timing $page.Mode (-not $page.ADBusy))
}

function Update-DhcpRowLate {
    # The timer's tick, one second after a redraw was put off: the rows are replaced with what has been found since.
    $page = $script:DhcpPage
    $page.RowTimer.Stop()
    Request-DhcpRowRedraw
    Update-DhcpGrid
}

function Test-DhcpSameRow([object[]]$Rows, $Current) {
    # Whether the grid already has exactly these rows (the same objects, in the same order): a read that changes nothing of
    # what's shown then leaves the grid, its selection and its scroll alone. Done by .NET, which takes 3 ms for 56,000 rows
    # where a PowerShell loop took 280 ms, at each arrival of a search.
    if ($Rows.Count -ne $Current.Count) { return $false }
    [System.Linq.Enumerable]::SequenceEqual([object[]]$Rows, [System.Collections.Generic.IEnumerable[object]]$Current, [System.Collections.Generic.ReferenceEqualityComparer]::Instance)
}

function Set-DhcpRow([object[]]$Rows) {
    # Gives the grid shown its rows, all at once (Set-PageRow), with what the user had selected still selected and the grid
    # scrolled where it was, so a search that grows doesn't throw the user back to the top. The rows' AD columns are filled
    # from what AD already answered, and what it didn't is asked. The rows come from Dhcp.ps1's builders with their Text and
    # their Late and Never, so nothing is made for each row here but the index by name that AD's answers fill them by.
    $page = $script:DhcpPage
    $active = Get-DhcpPageActive
    $grid = $page.Root.FindName("$($active.Prefix)_grid")
    Clear-DhcpTime
    $active.NameRows = Get-DhcpNameRow $Rows
    $null = Set-DhcpADMatch $active.NameRows $page.ADCache
    $selected = @($grid.SelectedItems | ForEach-Object { $_ })
    $offset = Get-DhcpGridScroll $grid
    Set-PageRow $active $Rows
    if ($selected.Count -and $selected.Count -le 200) {
        $kept = [System.Collections.Generic.HashSet[object]]::new($Rows)
        foreach ($row in $selected) { if ($kept.Contains($row)) { $null = $grid.SelectedItems.Add($row) } }
    }
    if ($offset) { Set-DhcpGridScroll $grid $offset }
    Update-DhcpAction
    Start-DhcpADLookup $Rows
}

function Find-DhcpScrollViewer($Element) {
    # The scroll viewer inside a grid, found by walking its visual tree.
    if ($Element -is [System.Windows.Controls.ScrollViewer]) { return $Element }
    for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Element); $i++) {
        $found = Find-DhcpScrollViewer ([System.Windows.Media.VisualTreeHelper]::GetChild($Element, $i))
        if ($found) { return $found }
    }
}

function Get-DhcpGridScroll($Grid) {
    # How far a grid is scrolled (its vertical offset), or 0 before it has drawn.
    $viewer = Find-DhcpScrollViewer $Grid
    if ($viewer) { $viewer.VerticalOffset } else { 0 }
}

function Set-DhcpGridScroll($Grid, [double]$Offset) {
    $viewer = Find-DhcpScrollViewer $Grid
    if ($viewer) { $viewer.ScrollToVerticalOffset($Offset) }
}

function Update-DhcpGridCell($Page) {
    # The grid drawn again after AD's names filled the rows' cells (a row isn't told when a property changes), with its
    # selection and scroll as they were: the view's refresh keeps the first, the offset is put back.
    $grid = $script:DhcpPage.Root.FindName("$($Page.Prefix)_grid")
    $offset = Get-DhcpGridScroll $grid
    $Page.View.Refresh()
    if ($offset) { Set-DhcpGridScroll $grid $offset }
}

function Update-DhcpCount($Page) {
    # The count under the grid and why the grid is empty, from the rows shown (after the filter box and the column filters):
    # « 17 baux · Postes · lu à 14:32 sur DHCP-01 », or a search's progress. Called by the page's own (Update-PageFilter's
    # Count) and by Update-DhcpGrid.
    $dhcp = $script:DhcpPage
    $root = $dhcp.Root
    if (-not $root -or -not [object]::ReferenceEquals($Page, (Get-DhcpPageActive))) { return }
    $shown = $Page.View.Count
    $total = $Page.Rows.Count
    $leases = $dhcp.Mode -eq 'Leases'
    $text = if ($leases) { Format-DhcpCount $shown (Tr '1 bail') (Tr '{0} baux') } else { Format-DhcpCount $shown (Tr '1 réservation') (Tr '{0} réservations') }
    if ($shown -ne $total) { $text = (Tr '{0} sur {1}') -f $text, $total.ToString('N0', (Get-TextCulture)) }
    $model = Get-DhcpViewRow
    if ($dhcp.Query) {
        # Read counts the scopes that failed too (the search is done with them), so how many of them is said here: one hit
        # must not make a search of scopes that couldn't be read look complete. The time is of the oldest read that gave rows:
        # what they say of expiry and of AD is as of then.
        $culture = Get-TextCulture
        $text += ' · ' + ((Tr 'étendues lues : {0} sur {1}') -f $model.Result.Read.ToString('N0', $culture), $model.Result.Total.ToString('N0', $culture))
        $unreadable = @($model.Result.Failed).Count
        if ($unreadable -eq 1) { $text += Tr ', dont 1 illisible' }
        elseif ($unreadable -gt 1) { $text += (Tr ', dont {0} illisibles') -f $unreadable.ToString('N0', $culture) }
        if ($null -ne $model.Result.ReadAt) { $text += ' · ' + ((Tr 'lu à {0}') -f $model.Result.ReadAt.ToString('HH:mm')) }
    }
    elseif ($model.Scope) {
        # A scope still being read, or that couldn't be, has no count: « 0 baux » would say it's empty.
        $known = $model.Read -and -not $model.Read.Problem
        $text = if ($known) { "$text · $($model.Scope.Name)" } else { $model.Scope.Name }
        if ($known) {
            # The server that gave the rows: the failover partner's when the first couldn't (Complete-DhcpRead's From).
            $from = if ($model.Read.PSObject.Properties['From']) { $model.Read.From } else { $model.Read.Server }
            $text += ' · ' + ((Tr 'lu à {0} sur {1}') -f $model.Read.ReadAt.ToString('HH:mm'), (Get-DhcpDistinctName $from $script:DhcpPage.Servers))
        }
    }
    else { $text = '' }
    if ($dhcp.Typed.Length -eq 1 -and -not $dhcp.Query) { $text = @(@($text, (Tr 'Au moins 2 caractères pour chercher')) | Where-Object { $_ }) -join ' · ' }
    $root.FindName('dhcp_count').Text = $text
    $root.FindName('dhcp_export').IsEnabled = $shown -gt 0
    $empty = $root.FindName('dhcp_empty')
    $empty.Visibility = ConvertTo-Visibility (-not $shown)
    if (-not $shown) {
        $checked = @(Get-DhcpAddedServer $dhcp.Servers $dhcp.Added)
        # The list, or a server added, still to come: a search waits for their scopes too (Voir dans DHCP may open the
        # tab before its servers are read), and no scope chosen yet is no scope at all only once they're in.
        $reading = $dhcp.ListReading -or [bool]@($checked | Where-Object { -not (Get-DhcpServerCache $_.Name) }).Count
        $waiting = [bool]($dhcp.Query -and ($reading -or $model.Result.Read -lt $model.Result.Total))
        $state = [pscustomobject]@{
            Mode = $dhcp.Mode; Searching = [bool]$dhcp.Query; Query = $dhcp.Query; Names = @(Get-DhcpAddedName); FailedServers = @(Get-DhcpAddedName -Failed)
            Scope = $model.Scope; Read = $model.Read; Searched = $(if ($dhcp.Query) { [int]$model.Result.Total } else { 0 })
            Filtered = $total -gt 0; Waiting = $waiting; Added = $checked.Count -gt 0; Reading = $reading
            Failed = [bool]@(Get-DhcpAddedGroup $dhcp.Groups $dhcp.Added | Where-Object { $_.Problem -or @($_.Failed).Count }).Count
            FailedScopes = $(if ($dhcp.Query) { @($model.Result.Failed).Count } else { 0 })
        }
        $root.FindName('dhcp_empty_text').Text = Get-DhcpEmptyText $state
    }
}

function Update-DhcpFooter {
    # What the rail's foot says: what's being read, else when the servers were read (the latest of those added that could
    # be: a read that failed gave nothing, so nothing is said when they all did).
    $page = $script:DhcpPage
    # A server removed while it was read finishes into the cache without being said.
    $busy = @(Get-DhcpQueueBusy $page.Queue | Where-Object { Test-DhcpAdded $_ $page.Added } | ForEach-Object { Get-DhcpDistinctName $_ $script:DhcpPage.Servers })
    $text = if ($page.ListReading) { Tr 'Lecture de la liste des serveurs…' }
            elseif ($busy.Count) { (Tr 'Lecture de {0}…') -f (Join-DhcpName $busy) }
            elseif (-not @(Get-DhcpAddedServer $page.Servers $page.Added).Count) { Tr 'Aucun serveur ajouté' }
            else {
                $times = @(foreach ($server in Get-DhcpAddedServer $page.Servers $page.Added) { $read = Get-DhcpServerCache $server.Name; if ($read -and -not $read.Problem) { $read.ReadAt } })
                if ($times.Count) { (Tr 'Lu à {0}') -f ($times | Sort-Object | Select-Object -Last 1).ToString('HH:mm') } else { '' }
            }
    $page.Root.FindName('dhcp_rail_footer').Text = $text
}

function Update-DhcpADNote {
    # The domains AD couldn't answer for, in a short muted line under the grid (the whole text in its tooltip), said by what
    # isn't shown: the Emplacement AD column.
    $page = $script:DhcpPage
    $note = $page.Root.FindName('dhcp_ad_note')
    if (-not $page.ADProblems.Count) { $note.Visibility = 'Collapsed'; return }
    $note.Text = (Tr 'Emplacement AD non lu : {0}') -f ($page.ADProblems -join (Tr ' ; '))
    $note.ToolTip = $note.Text
    $note.Visibility = 'Visible'
}

function Update-DhcpAction {
    # What can be done to the rows selected: Ouvrir l'ordinateur for one whose name AD has, the copies for any; and the
    # selection said at the top right.
    $page = $script:DhcpPage
    $root = $page.Root
    if (-not $root) { return }
    $selected = Get-PageSelection (Get-DhcpPageActive)
    $open = $selected.Count -eq 1 -and $null -ne $selected[0].ADComputer
    foreach ($name in 'dhcp_open', 'dhcp_menu_open', 'dhcpr_menu_open') { $root.FindName($name).IsEnabled = $open }
    foreach ($name in 'dhcp_copy', 'dhcp_menu_group_copy', 'dhcpr_menu_group_copy') { $root.FindName($name).IsEnabled = $selected.Count -gt 0 }
    $root.FindName('dhcp_selection').Text = switch ($selected.Count) {
        0 { Tr 'Aucune sélection' }
        1 { (Tr '{0} sélectionné') -f $(if ($selected[0].Name) { $selected[0].Name } else { $selected[0].IPAddress }) }
        default { (Tr '{0} lignes sélectionnées') -f $selected.Count }
    }
}

# ---- What the user does. ----

function Select-DhcpScope([string]$Key) {
    # A scope clicked in the rail. During a search it ends the search and the filter, and shows that scope, as the design
    # has it: the scope clicked is what was meant.
    $page = $script:DhcpPage
    $page.Selected = $Key
    Request-DhcpRowRedraw
    if ($page.Query) { Clear-DhcpSearch }
    Start-DhcpTiming
    $filter = $page.Root.FindName('dhcp_filter')
    if ($filter.Text) { $filter.Clear() }
    $page.ReadVersion++
    Update-DhcpWork
    Update-DhcpView
}

function Set-DhcpChoice([string[]]$Saved) {
    # The servers added, changed: kept at once (Save-DhcpServerChoice) for the next time and for the Réseau card. A server
    # removed: its scopes go from the rail and nothing more is asked of it; a read under way ends into the cache, unshown.
    # A server added: read if it wasn't.
    $page = $script:DhcpPage
    $page.Saved = @($Saved)
    $null = Save-DhcpServerChoice $page.Saved
    Request-DhcpRowRedraw
    # The search or the scope is timed again: what it waits for changed.
    Start-DhcpTiming -Again
    Update-DhcpGroup
    Update-DhcpWork
    Update-DhcpView
}

function Remove-DhcpGroup([string]$GroupId) {
    # A server's Retirer (×): it and its failover partner, as the pair is one entry.
    $page = $script:DhcpPage
    $group = @($page.Groups | Where-Object { $_.Id -eq $GroupId })[0]
    if (-not $group) { return }
    Set-DhcpChoice @(Get-DhcpAddedAfter $page.Saved $group.Servers $false)
}

function Add-DhcpChoice([object[]]$Groups) {
    # The entries ticked in Ajouter des serveurs…: each group's servers, a pair together.
    $saved = @($script:DhcpPage.Saved)
    foreach ($group in $Groups) { $saved = @(Get-DhcpAddedAfter $saved @($group.Servers) $true) }
    Set-DhcpChoice $saved
}

function Get-DhcpPickGroup {
    # What Ajouter des serveurs… offers: the groups no server of which is to read, in the rail's order. A pair read before
    # (and removed since) is one entry; one never read is two, as nothing says yet that they're a pair.
    $page = $script:DhcpPage
    @($page.Groups | Where-Object { $group = $_; -not @($group.Servers | Where-Object { Test-DhcpAdded $_ $page.Added }).Count })
}

function Get-DhcpAddXaml {
    # Ajouter des serveurs…'s list: a box to filter it, then a row for each entry, ticked as it's chosen.
    $filter = ConvertTo-XamlValue (Tr 'Filtrer les serveurs')
    $list = ConvertTo-XamlValue (Tr 'Serveurs DHCP de l''AD')
    Expand-Icon @"
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Margin="0,12,0,0">
  <Border Style="{StaticResource Field}" Height="{DynamicResource R.BarHeight}" Margin="0,0,0,8">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border Margin="12,0,2,0" TextElement.Foreground="{DynamicResource R.Accent}">{{icon:search:15}}</Border>
      <TextBox x:Name="dhcp_add_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="$filter" AutomationProperties.Name="$filter"/>
    </Grid>
  </Border>
  <Border Style="{StaticResource Card}" MaxHeight="320">
    <ListBox x:Name="dhcp_add_list" Background="Transparent" BorderThickness="0" SelectionMode="Multiple" AutomationProperties.Name="$list">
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
            <!-- Ticked as the entry is chosen: a click on the row ticks or unticks it. -->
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
  </Border>
  <!-- AD's entries without a FQDN, which can't be added: said where a server missing from the list is looked for. -->
  <StackPanel x:Name="dhcp_add_nofqdn" Margin="2,8,0,0" Visibility="Collapsed">
    $(Get-DhcpNoFqdnXaml 'dhcp_add_nofqdn')
  </StackPanel>
</StackPanel>
"@
}

function New-DhcpAddPick {
    # Ajouter des serveurs…'s content and what's ticked in it ($pick: Content, List, Picked, the entries ticked, kept apart
    # from the list's selection, which the filter empties of the rows it hides; Filtering while it does), with, under the
    # list, the note of AD's entries without a FQDN ($NoFqdn), which can't be added.
    param([object[]]$Groups = @(), [object[]]$NoFqdn = @())
    $content = [System.Windows.Markup.XamlReader]::Parse((Get-DhcpAddXaml))
    $note = $content.FindName('dhcp_add_nofqdn')
    Register-DhcpNoFqdnMore $note
    Set-DhcpNoFqdnNote $note $NoFqdn
    $list = $content.FindName('dhcp_add_list')
    foreach ($group in $Groups) { $null = $list.Items.Add([pscustomobject]@{ Name = $group.Label; Details = $group.Sub; Servers = @($group.Servers); Group = $group }) }
    $pick = @{ Content = $content; List = $list; Picked = [System.Collections.Generic.List[object]]::new(); Filtering = $false }
    $list.Tag = $pick
    $list.Add_SelectionChanged({
            param($box, $change)
            $pick = $box.Tag
            if ($pick.Filtering) { return }
            foreach ($item in $change.AddedItems) { if (-not $pick.Picked.Contains($item)) { $pick.Picked.Add($item) } }
            foreach ($item in $change.RemovedItems) { $null = $pick.Picked.Remove($item) }
        })
    # The filter box's Tag is its placeholder (Text.Bare): it reaches $pick through the list's.
    $content.FindName('dhcp_add_filter').Add_TextChanged({ param($box) Set-DhcpAddFilter $box.FindName('dhcp_add_list').Tag $box.Text })
    $pick
}

function Set-DhcpAddFilter($Pick, [string]$Text) {
    # Ajouter des serveurs…'s filter: the rows whose name, what's said under it or a server's DNS name has the text; those
    # ticked are ticked again as they show.
    $needle = $Text.Trim()
    $Pick.Filtering = $true
    try {
        $Pick.List.Items.Filter = if ($needle) {
            [Predicate[object]]{ param($item) "$($item.Name) $($item.Details) $($item.Servers -join ' ')".IndexOf($needle, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }.GetNewClosure()
        }
        foreach ($item in @($Pick.List.Items)) { if ($Pick.Picked.Contains($item) -and -not $Pick.List.SelectedItems.Contains($item)) { $null = $Pick.List.SelectedItems.Add($item) } }
    }
    finally { $Pick.Filtering = $false }
}

function Show-DhcpAddDialog {
    # Ajouter des serveurs…: AD's servers not in the rail, to tick, and added with Ajouter.
    $groups = @(Get-DhcpPickGroup)
    if (-not $groups.Count) { return }
    $pick = New-DhcpAddPick $groups $script:DhcpPage.NoFqdn
    Show-Dialog -Title (Tr 'Ajouter des serveurs DHCP') -Heading (Tr 'Ajouter des serveurs DHCP') -Icon 'network' -Owner $script:win `
        -Message (Tr 'Cochez les serveurs à lire ici et dans la carte Réseau des Propriétés.') -Content $pick.Content -PickFrom $pick.List -OkText (Tr 'Ajouter') `
        -State @{ Pick = $pick } -OnOk {
        param($dialog)
        $picked = @($dialog.Pick.Picked)
        if ($picked.Count) { Add-DhcpChoice @($picked | ForEach-Object { $_.Group }) }
    }
}

function Set-DhcpMode([string]$Mode) {
    # Baux or Réservations: the other grid shows, with its own Colonnes and Filtres, and the rows it's now to show.
    $page = $script:DhcpPage
    if ($page.Mode -eq $Mode) { return }
    $page.Mode = $Mode
    Request-DhcpRowRedraw
    Clear-DhcpTime
    $leases = $Mode -eq 'Leases'
    $root = $page.Root
    $root.FindName('dhcp_grid').Visibility = ConvertTo-Visibility $leases
    $root.FindName('dhcpr_grid').Visibility = ConvertTo-Visibility (-not $leases)
    $root.FindName('dhcp_columns').Visibility = ConvertTo-Visibility $leases
    $root.FindName('dhcpr_columns').Visibility = ConvertTo-Visibility (-not $leases)
    $root.FindName('dhcp_column_filters').Visibility = ConvertTo-Visibility $leases
    $root.FindName('dhcpr_column_filters').Visibility = ConvertTo-Visibility (-not $leases)
    $root.FindName('dhcp_mode_leases').IsChecked = $leases
    $root.FindName('dhcp_mode_reservations').IsChecked = -not $leases
    Update-DhcpView
    # The grid that comes on show may have names AD wasn't asked for (they were asked for the other's rows, and its own rows
    # aren't replaced when they're the ones it had).
    Start-DhcpADLookup @((Get-DhcpPageActive).Rows)
    # The filter box set both pages' Filter, but only the one that was shown was refreshed: this one is now.
    Update-PageFilter (Get-DhcpPageActive)
    # The same search's time, with this grid's rows in its tooltip.
    Show-DhcpTiming
}

function Start-DhcpSearch {
    # The search box's text becomes the search: what to read for it is queued (every scope of the servers added, or
    # those that can hold a full address; a server's one at a time), and what's already read is searched at once. Under two
    # characters, or empty, the text ends the search.
    $page = $script:DhcpPage
    $page.SearchTimer.Stop()
    # A single character matches nearly every row of every scope: it isn't a search (the scope stays, the count says so).
    $typed = "$($page.Root.FindName('dhcp_query').Text)".Trim()
    $text = if ($typed.Length -ge 2) { $typed } else { '' }
    $hint = ($typed.Length -eq 1) -ne ($page.Typed.Length -eq 1)
    $page.Typed = $typed
    if ($text -eq $page.Query) {
        if ($hint) { Update-DhcpCount (Get-DhcpPageActive) }
        return
    }
    $page.Query = $text
    Request-DhcpRowRedraw
    # What the earlier text queued and hasn't started is dropped first: Update-DhcpWork queues what this one needs (a full
    # address that follows a name must not go on reading every scope).
    Clear-DhcpQueuePending $page.Queue 'Search'
    $page.SearchMemo = @{ Query = $text; ByScope = @{} }
    # Serveur and Étendue show for a search's results, and go again with it.
    Update-PageColumn $page.Leases
    Update-PageColumn $page.Reservations
    Start-DhcpTiming
    Update-DhcpWork
    Update-DhcpView
}

function Set-DhcpResultFocus {
    # Entrée in the search box: the keys go to the grid shown, as they do after a search on the other pages (Set-ResultFocus,
    # which leaves them where they are when the box's text has changed since, or when the grid has no row yet: the reads
    # that come later don't take the keys from whoever is typing).
    $box = $script:DhcpPage.Root.FindName('dhcp_query')
    $grid = $script:DhcpPage.Root.FindName("$((Get-DhcpPageActive).Prefix)_grid")
    Set-ResultFocus $grid @($box) $box.Text
}

function Clear-DhcpSearch {
    # × or Échap in the box: back to the scope chosen.
    $page = $script:DhcpPage
    $box = $page.Root.FindName('dhcp_query')
    $box.Clear()
    Start-DhcpSearch
}

function Invoke-DhcpRefresh {
    # Actualiser: everything is read again, in the order the page needs it: the list of servers, then the servers added,
    # then the scopes whose leases were read before (what was on show comes back, not every scope). What was kept is
    # forgotten first (Dhcp.ps1's cache, AD's answers), and the reads already under way are dropped when they end.
    $page = $script:DhcpPage
    $plan = Get-DhcpRefreshPlan $page.Servers $page.Added $page.Groups
    # A second Actualiser before the first one's reads are back finds nothing in the cache: the scopes the first one still
    # had to read stay in the plan, those it hadn't asked for yet (Plan) and those it had (the queue's: waiting, or running,
    # whose answer is dropped when it ends), which Update-DhcpWork took out of the plan as it queued them.
    foreach ($key in @($page.Plan.Keys)) { $plan[$key] = $true }
    if ($page.Queue) {
        foreach ($slot in @($page.Queue.Servers.Values)) {
            foreach ($item in @($slot.Running) + @($slot.Pending)) {
                if ($item -and $item.Kind -eq 'Scope' -and $item.Why -eq 'Plan') { $plan[($item.Key -replace '^scope\|', '')] = $true }
            }
        }
    }
    Clear-DhcpCache
    $page.ADCache = @{}
    $page.ADPending.Clear()
    $page.ADProblems = @()
    # A lookup still under way isn't stopped: its answer is dropped when it ends (its epoch is the old one), and the new
    # page may have a lookup of its own running by then, so two can run at once for a moment.
    $page.ADBusy = $false
    $page.ADWanted = $false
    # A read still under way keeps its server busy in the new queue until it ends (Complete-DhcpRead lets it go): one read
    # at a time for a server, Actualiser or not.
    $old = $page.Queue
    $page.Queue = New-DhcpQueue
    if ($old) {
        foreach ($slot in @($old.Servers.Values)) { if ($slot.Running) { (Get-DhcpQueueSlot $page.Queue $slot.Running.Target).Running = $slot.Running } }
    }
    $page.Plan = $plan
    $page.Groups = @()
    $page.Servers = @()
    $page.NoFqdn = @()
    $page.RailKey = ''
    $page.SearchMemo = @{ Query = $page.Query; ByScope = @{} }
    # What's shown is the old model until the list comes back: the grid goes to its loading state, not the old rows that
    # copy and export would act on while the rail is empty.
    $page.ReadVersion++
    $page.ModelKey = ''
    Request-DhcpRowRedraw
    Clear-DhcpTime
    Start-DhcpTiming -Again
    # Whoever just installed the DHCP tools can press Actualiser: the module is looked for again, not after the minute.
    Reset-DhcpModuleCheck
    if ($page.Root) { Update-DhcpADNote }
    Start-DhcpLoad
}

function Open-DhcpComputer {
    # The Propriétés of the computer behind the row selected: the row AD's answer made for it (the Ordinateurs grid's own).
    $selected = Get-PageSelection (Get-DhcpPageActive)
    if ($selected.Count -ne 1 -or $null -eq $selected[0].ADComputer) { return }
    Show-ComputerDetail $selected[0].ADComputer $script:win $script:windowIcon
}

function Copy-DhcpText([string]$Property) {
    # The selected rows' address, MAC or name, one per line (the rows without one are left out), with the toast the other
    # pages' copies give. A name is the one the device gave itself: one Excel would read as a formula (« =HYPERLINK(…) »)
    # is copied behind an apostrophe, as Exporter writes it (Protect-SpreadsheetText). Each value on one line first, as
    # Format-RowLine does: a line break inside one would make its next line a cell of its own, unprotected.
    $rows = Get-PageSelection (Get-DhcpPageActive)
    $selected = @($rows | Where-Object { "$($_.$Property)" })
    if (-not $selected.Count) { return }
    $values = Protect-SpreadsheetText @($selected | ForEach-Object { "$($_.$Property)" -replace '\s*[\r\n\t]+\s*', ' ' })
    Set-Clipboard -Value ($values -join [Environment]::NewLine)
    $notice = if ($selected.Count -eq 1) { "✔ $($selected[0].$Property)" }
              else {
                  switch ($Property) {
                      'IPAddress' { (Tr '✔ {0} adresses IP copiées') -f $selected.Count }
                      'MAC' { (Tr '✔ {0} adresses MAC copiées') -f $selected.Count }
                      default { (Tr '✔ {0} noms copiés') -f $selected.Count }
                  }
              }
    Show-ActionNotice (Tr 'Copié dans le presse-papiers') $notice
}

function Export-DhcpRow {
    # Exporter: the rows shown, as the other pages do (Export-PageRow), the file named after the scope or the search.
    $page = $script:DhcpPage
    $active = Get-DhcpPageActive
    $scope = if (-not $page.Query) { Get-DhcpSelectedScope }
    $part = if ($page.Query) { "$(Tr 'recherche')-$($page.Query)" } elseif ($scope) { $scope.Name } else { '' }
    $part = ($part -replace '[^\p{L}\p{N}]+', '-').Trim('-')
    $leases = $page.Mode -eq 'Leases'
    $what = if ($leases) { Tr 'Exporter les baux' } else { Tr 'Exporter les réservations' }
    $active.Export.Title = if ($page.Query) { (Tr '{0} : recherche « {1} »') -f $what, $page.Query } elseif ($part) { (Tr '{0} : {1}') -f $what, $scope.Name } else { $what }
    $stem = if ($leases) { Tr 'Repere_dhcp_baux_{0:yyyy-MM-dd}.csv' } else { Tr 'Repere_dhcp_reservations_{0:yyyy-MM-dd}.csv' }
    $active.Export.FileName = if ($part) { $stem.Replace('{0:yyyy-MM-dd}', "$part`_{0:yyyy-MM-dd}") } else { $stem }
    Export-PageRow $active
}

function Get-DhcpKeyModifier {
    # The modifier keys held down, which the tests can't press.
    [System.Windows.Input.Keyboard]::Modifiers
}

function Invoke-DhcpKey($e) {
    # The window's keys while the tab shows: Ctrl+F the search box, F5 Actualiser, Échap ends the search, then the filter.
    # (Ctrl+C and Ctrl+Maj+C are the grids'.)
    $page = $script:DhcpPage
    $root = $page.Root
    if ($e.Key -eq 'F' -and (Get-DhcpKeyModifier) -eq [System.Windows.Input.ModifierKeys]::Control) {
        $box = $root.FindName('dhcp_query')
        $null = $box.Focus()
        $box.SelectAll()
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'F5') {
        Invoke-DhcpRefresh
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'Escape') {
        $filter = $root.FindName('dhcp_filter')
        if ($page.Query -or $root.FindName('dhcp_query').Text) { Clear-DhcpSearch; $e.Handled = $true }
        elseif ($filter.Text) { $filter.Clear(); $e.Handled = $true }
    }
}

function Enter-DhcpPage {
    # The tab was chosen (Show-Page): the first time, the first read; after that, what's asked since (a box ticked, a search
    # typed while it was hidden) is worked out again, which asks for nothing that's already read.
    $page = $script:DhcpPage
    if (-not $page.Started) {
        $page.Started = $true
        Start-DhcpLoad
        return
    }
    Update-DhcpWork
    Update-DhcpView
}

function Show-DhcpSearch([string]$Text) {
    # The DHCP tab with $Text searched at once (the Propriétés card's « Rechercher dans DHCP »): the window comes to the front,
    # and the search box holds the text.
    Show-Page 'dhcp'
    if ($script:win) { $null = $script:win.Activate() }
    $box = $script:DhcpPage.Root.FindName('dhcp_query')
    $box.Text = $Text
    $box.CaretIndex = $box.Text.Length
    Start-DhcpSearch
}

function Get-DhcpRailWidth {
    # The rail's width as it was left (apparence.json), within its bounds; the default without one.
    $saved = $script:Appearance.DhcpRailWidth
    if ($saved) { [Math]::Clamp($saved, $script:DhcpRailSize.Least, $script:DhcpRailSize.Most) } else { $script:DhcpRailSize.Default }
}

function Get-DhcpRailLimit([double]$Width) {
    # The most the rail may take of the $Width it shares with the other side: Most, or less when that side needs the room.
    [Math]::Clamp($Width - $script:DhcpRailSize.Gap - $script:DhcpRailSize.Right, $script:DhcpRailSize.Least, $script:DhcpRailSize.Most)
}

function Initialize-DhcpRailSize($Root) {
    # The rail as wide as it was left, and its edge: dragged, moved with ← and → (GridSplitter's own), or double-clicked for
    # the default width.
    $size = $script:DhcpRailSize
    $column = $Root.FindName('dhcp_rail_column')
    $column.MinWidth = $size.Least
    $column.Width = [System.Windows.GridLength]::new((Get-DhcpRailWidth))
    $Root.FindName('dhcp_rail_gap').Width = [System.Windows.GridLength]::new($size.Gap)
    # A limit, not a new width: in a window made narrower the rail gives way, and it has its width back in a wider one.
    $Root.FindName('dhcp_body').Add_SizeChanged({
        param($body)
        $script:DhcpPage.Root.FindName('dhcp_rail_column').MaxWidth = Get-DhcpRailLimit $body.ActualWidth
    })
    $splitter = $Root.FindName('dhcp_splitter')
    # Handled: else the second click would also start a drag, from where the edge no longer is.
    $splitter.Add_MouseDoubleClick({
        $args[1].Handled = $true
        $script:DhcpPage.Root.FindName('dhcp_rail_column').Width = [System.Windows.GridLength]::new($script:DhcpRailSize.Default)
    })
    # A drag takes the keys: they go back to the box or the row that had them.
    $splitter.Add_PreviewMouseLeftButtonDown({ $script:DhcpPage.SplitterFocus = [System.Windows.Input.Keyboard]::FocusedElement })
    $splitter.Add_DragCompleted({
        $focus = $script:DhcpPage.SplitterFocus
        $script:DhcpPage.SplitterFocus = $null
        if ($focus) { $null = $focus.Focus() }
    })
    $script:win.Add_Closing({ Save-DhcpRailWidth })
}

function Save-DhcpRailWidth {
    # The rail's width, kept when Repère closes, as the columns' are: only if it changed. 0: the default, which isn't written.
    $width = [Math]::Round($script:DhcpPage.Root.FindName('dhcp_rail_column').Width.Value)
    if ($width -eq (Get-DhcpRailWidth)) { return }
    $script:Appearance.DhcpRailWidth = if ($width -eq $script:DhcpRailSize.Default) { 0.0 } else { $width }
    Save-Appearance
}

function Set-DhcpSpokenName($Root) {
    # What a screen reader calls the grids and the buttons.
    [System.Windows.Automation.AutomationProperties]::SetName($Root.FindName('dhcp_grid'), (Tr 'Baux'))
    [System.Windows.Automation.AutomationProperties]::SetName($Root.FindName('dhcpr_grid'), (Tr 'Réservations'))
    # The buttons made of an icon and a text have no name of their own for a screen reader: their text is, as it changes.
    foreach ($id in 'dhcp_refresh', 'dhcp_message_refresh', 'dhcp_add', 'dhcp_open', 'dhcp_export', 'dhcp_columns', 'dhcpr_columns', 'dhcp_column_filters', 'dhcpr_column_filters') {
        $button = $Root.FindName($id)
        $text = @($button.Content.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] -and $_.Text })[-1]
        $binding = [System.Windows.Data.Binding]::new('Text')
        $binding.Source = $text
        $null = $button.SetBinding([System.Windows.Automation.AutomationProperties]::NameProperty, $binding)
    }
}

function Initialize-DhcpPage($HostControl) {
    # Builds the page the first time its tab is chosen, and wires it: the grids as pages (their columns, filters and
    # selection), the rail's box and buttons, the keys. Nothing is read here: Enter-DhcpPage does, once the tab shows.
    $page = $script:DhcpPage
    $root = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:DhcpPageXaml))
    $HostControl.Content = $root
    $page.Root = $root
    $page.Queue = New-DhcpQueue
    $page.SearchTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.SearchTimer.Interval = [timespan]::FromMilliseconds(300)
    $page.SearchTimer.Add_Tick({ Start-DhcpSearch })
    $page.RowTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.RowTimer.Add_Tick({ Update-DhcpRowLate })
    $page.FilterTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.FilterTimer.Interval = [timespan]::FromMilliseconds(200)
    $page.FilterTimer.Add_Tick({
        $script:DhcpPage.FilterTimer.Stop()
        Update-PageFilter (Get-DhcpPageActive)
    })
    foreach ($grid in $page.Leases, $page.Reservations) {
        $grid.Root = $root
        $grid.Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
        $control = $root.FindName("$($grid.Prefix)_grid")
        $control.ItemsSource = $grid.Rows
        $grid.View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($grid.Rows)
        $script:SearchPages[$grid.Prefix] = $grid
        $control.Add_SelectionChanged({ Update-DhcpAction })
        # A double-click on a row opens its computer, when AD has it (one on a header has no row behind it).
        $control.Add_MouseDoubleClick({
            $e = $args[1]
            $context = $e.OriginalSource.DataContext
            if ($context -and $context.PSObject.Properties['ADComputer'] -and $context.ADComputer) { Open-DhcpComputer }
        })
        $control.Add_PreviewKeyDown({
            param($grid, $e)
            if (Enter-GridByKey $grid $e) { return }
            $modifiers = [System.Windows.Input.Keyboard]::Modifiers
            if ($e.Key -eq [System.Windows.Input.Key]::C -and $modifiers -eq [System.Windows.Input.ModifierKeys]::Control) { $e.Handled = $true; Copy-DhcpText 'IPAddress' }
            elseif ($e.Key -eq [System.Windows.Input.Key]::C -and $modifiers -eq ([System.Windows.Input.ModifierKeys]::Control -bor [System.Windows.Input.ModifierKeys]::Shift)) {
                $e.Handled = $true
                Copy-PageRow (Get-DhcpPageActive)
            }
        })
        Initialize-GridText $control
        Initialize-PageColumn $grid
        # The Emplacement AD header says what the match rests on. Its style is based on the grid's (which Initialize-PageColumn
        # gave the columns' menu) and is the base of the funnel's styles, as a header's own style is (Initialize-ColumnFilter).
        $adColumn = @($control.Columns | Where-Object { $_.SortMemberPath -eq 'ADText' })[0]
        $adStyle = [System.Windows.Style]::new([System.Windows.Controls.Primitives.DataGridColumnHeader], $control.ColumnHeaderStyle)
        $adStyle.Setters.Add([System.Windows.Setter]::new([System.Windows.FrameworkElement]::ToolTipProperty, (Tr 'Cherché d''après le nom que l''appareil s''est donné')))
        $adColumn.HeaderStyle = $adStyle
        $grid.ColumnFilter.Bases['ADText'] = $adStyle
        foreach ($tag in 'Filter', 'Active') { $grid.ColumnFilter.Styles.Remove("ADText|$tag") }
        Update-ColumnFilterHeader $grid.ColumnFilter
        $prefix = $grid.Prefix
        $root.FindName("$($prefix)_menu_open").Add_Click({ Open-DhcpComputer })
        $root.FindName("$($prefix)_menu_copy_ip").Add_Click({ Copy-DhcpText 'IPAddress' })
        $root.FindName("$($prefix)_menu_copy_mac").Add_Click({ Copy-DhcpText 'MAC' })
        $root.FindName("$($prefix)_menu_copy_name").Add_Click({ Copy-DhcpText 'Name' })
        $root.FindName("$($prefix)_menu_copy_rows").Add_Click({ Copy-PageRow (Get-DhcpPageActive) })
    }
    $query = $root.FindName('dhcp_query')
    $query.Add_TextChanged({
        param($box)
        $script:DhcpPage.Root.FindName('dhcp_query_clear').Visibility = ConvertTo-Visibility ([bool]$box.Text)
        $script:DhcpPage.SearchTimer.Stop()
        $script:DhcpPage.SearchTimer.Start()
    })
    $query.Add_KeyDown({
        $e = $args[1]
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) { $e.Handled = $true; Start-DhcpSearch; Set-DhcpResultFocus }
    })
    $query.Add_PreviewKeyDown({
        param($box, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Escape -and $box.Text) { $e.Handled = $true; Clear-DhcpSearch }
    })
    $root.FindName('dhcp_query_clear').Add_Click({ Clear-DhcpSearch })
    # The filter box narrows both grids' rows (each has the text as its Filter); a long list waits for a pause in the typing.
    $root.FindName('dhcp_filter').Add_TextChanged({
        param($box)
        $page = $script:DhcpPage
        $text = "$($box.Text)".Trim().ToLowerInvariant()
        $page.Leases.Filter = $text
        $page.Reservations.Filter = $text
        $page.FilterTimer.Stop()
        if ((Get-DhcpPageActive).Rows.Count -ge 1000) { $page.FilterTimer.Start() } else { Update-PageFilter (Get-DhcpPageActive) }
    })
    # Checked, not Click: a screen reader or voice control chooses one without a click.
    $root.FindName('dhcp_mode_leases').Add_Checked({ Set-DhcpMode 'Leases' })
    $root.FindName('dhcp_mode_reservations').Add_Checked({ Set-DhcpMode 'Reservations' })
    foreach ($name in 'dhcp_refresh', 'dhcp_message_refresh') { $root.FindName($name).Add_Click({ Invoke-DhcpRefresh }) }
    $root.FindName('dhcp_add').Add_Click({ Show-DhcpAddDialog })
    Initialize-DhcpRailSize $root
    Set-DhcpSpokenName $root
    Register-DhcpNoFqdnMore $root.FindName('dhcp_nofqdn')
    $root.FindName('dhcp_rail_scroll').Add_ScrollChanged({ Update-DhcpRailPin })
    $root.FindName('dhcp_rail').Add_RequestBringIntoView({ param($panel, $e) Show-DhcpRailScope $panel $e })
    $root.FindName('dhcp_rail').Add_PreviewKeyDown({ param($panel, $e) Invoke-DhcpRailKey $panel $e })
    $root.FindName('dhcp_open').Add_Click({ Open-DhcpComputer })
    $root.FindName('dhcp_copy').Add_Click({ Copy-DhcpText 'IPAddress' })
    $root.FindName('dhcp_export').Add_Click({ Export-DhcpRow })
    Update-DhcpAction
}

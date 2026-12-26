# DHCP: the main window's fourth page (its tab in the title bar). The DHCP servers authorized in AD, their scopes and what
# each holds (leases, reservations), read only, to answer « which machine has this address? » without leaving Repère.
#
# On the left, a rail: a search box (a scope's name, an IP address or a server), then a block for each server added, or for
# the servers in failover with each other (one entry for the pair), which lists its scopes, each with how full it is, and
# folds them by its header. Ajouter ou retirer des serveurs… picks the servers among those AD authorizes: a site with many
# isn't read all at once. A site with one or two has them all, with nothing to pick (Test-DhcpSmallSite). On the right, the scope chosen: its figures, a
# Baux / Réservations / Adresses choice, the actions and the grid, or the map of the scope's addresses (DhcpMap.ps1).
# Ouvrir l'ordinateur looks a row's name up in AD, that one only, and opens its Propriétés (ComputerDetails.ps1).
#
# What's shown is always worked out from what was read (Dhcp.ps1's cache, DhcpPage's own state): every read, when it ends,
# only adds to the cache and draws the page again (Update-DhcpView), so a late answer can't put the page in a state it
# isn't in. What's still to read is worked out the same way (Update-DhcpWork): the servers added and not read, and the scope
# chosen. It's put in a queue by server (New-DhcpQueue): one read at a time for a server, the servers side by side, and
# nothing is asked of a server that was removed meanwhile. Nothing reads by itself: no timer, only what was asked on this
# tab (Tout actualiser, a server added, a scope, F5 or its Actualiser for the scope shown). The times said of what was read
# (when a lease ends, how long ago it was read) follow the clock, which only says them again (Update-DhcpClock).
#
# The search narrows the rail to the scopes and the servers that have the text (Get-DhcpRailView), from what was read of the
# servers: it reads no lease. A full address also shows the scope that holds it (Set-DhcpAddressScope), says above it who
# has the address, or why nobody does (DhcpAnswer.ps1), and selects its row (Select-DhcpAnswerRow). Any other lease is
# looked for on the right, in the scope shown, with Filtrer les résultats (ConvertTo-DhcpFilterText), which a button under
# the box fills when the rail finds nothing (Get-DhcpFindFilterText).
#
# Ctrl+F, F5, Échap and Ctrl+C are the pages' keys (SearchPage.ps1's), F5 reading the scope shown again and Ctrl+F5
# everything. The rail's edge is dragged to widen or narrow it (Initialize-DhcpRailSize).
# The two grids (leases and reservations have different columns) are each a page hashtable as SearchPage.ps1 describes them,
# so that their columns (shown or hidden, moved, resized, kept), their column filters, Exporter and Copier les lignes are
# SearchPage's own; the count and the empty grid are not.
# Dot-sourced by the main script, after GroupPage.ps1; uses Dhcp.ps1's reads and ComputerDetails.ps1's Propriétés.
#
# Control names double as UI Automation ids for tests\Test-RepereUI.ps1.

# The two grids as pages (SearchPage.ps1's keys): the leases' (control names dhcp_…) and the reservations' (dhcpr_…). Their
# Hidden columns are those shown on request (Colonnes).
# The filter box is the page's, one for both, and its text is each one's Filter. Count is what draws the count and the empty
# grid, which here also says the scope.
$script:DhcpLeasePage = @{
    Root = $null; Prefix = 'dhcp'; Rows = $null; View = $null; Filter = ''; MultiDomain = $false; Errors = $null
    Setting = 'DhcpLeaseColumns'; SearchSetting = 'DhcpLeases'; Hidden = 'HostName', 'Description', 'Server', 'ScopeName'
    Count = 'Update-DhcpCount'
    # Expire as a date, as the other pages export theirs: « dans 6 jours » is only true the day it's read. Empty for a lease
    # that never ends (a reservation's), as a password that never expires is.
    Export = @{ Title = (Tr 'Exporter les baux'); FileName = (Tr 'Repere_dhcp_baux_{0:yyyy-MM-dd}.csv')
                Fields = @{ AddressKey = @{ Value = 'IPAddress' }; MacKey = @{ Value = 'MAC' }; Expires = @{ Value = {
                    param($Row)
                    if ($null -ne $Row.Expires) { ([datetime]$Row.Expires).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) }
                }; Values = {
                    # The same for all the rows, each minute written once.
                    param($Rows)
                    $texts = @{}
                    foreach ($row in $Rows) {
                        if ($null -eq $row.Expires) { $null; continue }
                        $ticks = $row.Expires.Ticks
                        $minute = $ticks - $ticks % 600000000
                        $text = $texts[$minute]
                        if ($null -eq $text) { $text = $texts[$minute] = ([datetime]$row.Expires).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) }
                        $text
                    }
                } } }; Last = @() }
    # What each column's filter reads: the address and the MAC as shown, not their sort keys.
    FilterSpecs = { @{ Name = @{ Mode = 'Text' }; AddressKey = @{ Mode = 'Text'; Property = 'IPAddress' }; MacKey = @{ Mode = 'Text'; Property = 'MAC' }
                       Expires = @{ Mode = 'Text'; Property = 'ExpiresText' }; HostName = @{ Mode = 'Text' } } }
    ColumnFilter = $null
    Columns = @{ ByKey = [ordered]@{}; Shown = @{}; Items = @{}; Default = $null; Loaded = ''; Updating = $false; Menu = $null }
}
$script:DhcpReservationPage = @{
    Root = $null; Prefix = 'dhcpr'; Rows = $null; View = $null; Filter = ''; MultiDomain = $false; Errors = $null
    Setting = 'DhcpReservationColumns'; SearchSetting = 'DhcpReservations'; Hidden = 'Server', 'ScopeName'
    Count = 'Update-DhcpCount'
    Export = @{ Title = (Tr 'Exporter les réservations'); FileName = (Tr 'Repere_dhcp_reservations_{0:yyyy-MM-dd}.csv')
                Fields = @{ AddressKey = @{ Value = 'IPAddress' }; MacKey = @{ Value = 'MAC' } }; Last = @() }
    FilterSpecs = { @{ Name = @{ Mode = 'Text' }; AddressKey = @{ Mode = 'Text'; Property = 'IPAddress' }; MacKey = @{ Mode = 'Text'; Property = 'MAC' } } }
    ColumnFilter = $null
    Columns = @{ ByKey = [ordered]@{}; Shown = @{}; Items = @{}; Default = $null; Loaded = ''; Updating = $false; Menu = $null }
}

# The page once built (Initialize-DhcpPage) and what it knows:
#   Root, Shown, Started   its window part, whether its tab is the one shown, whether its first read was asked.
#   Mode                   'Leases' or 'Reservations', which grid shows, or 'Addresses', the map of the addresses. Not kept
#                          from one start to the next.
#   ModuleProblem, ListProblem, ListReading   why DHCP can't be read here, why the servers couldn't be listed, a list under way.
#   Servers, Saved, Added  the servers AD authorizes (Get-DhcpServerList's), the names of those added (lower case, as saved)
#                          and of those to read (Update-DhcpGroup: the ones added, or all on a small site, and their partners).
#   NoFqdn                 AD's entries that aren't named by a DNS name (Get-DhcpServerList's): said in a note under the rail
#                          and in Ajouter ou retirer des serveurs…, never asked.
#   ChoiceRead             Saved was read from parametres.json (the first load): from then on the page's own is the choice,
#                          even when saving it failed, and Tout actualiser doesn't read the file again.
#   Groups, Selected       the rail's groups (Merge-DhcpServerScope's) and the scope chosen (Get-DhcpScopeKey).
#   ScopeIndex             the scopes of the servers added, by key (Get-DhcpScopeIndex), for the Groups and Added it was made from.
#   Query                  what the rail is searched for: the box's text (trimmed), after a pause in the typing.
#   SearchFolded           the servers folded while this search is on (Get-DhcpFolded): a search opens them all.
#   FoundFor, LeaseOf      the full address whose scope was shown (Set-DhcpAddressScope: once for a search, so that the scope
#                          chosen since stays), and the one Voir dans DHCP asked the lease of (Show-DhcpSearch), with the
#                          server that has it (LeaseAt), until its scope is shown.
#   Answer, AnswerScope    the address answered in the card above the scope ('' when none) and its scope's key: set with the
#                          scope that holds it, moved to another that does when it's clicked, cleared by Clear-DhcpAnswer.
#                          While that scope isn't read, the address alone is asked (Request-DhcpFind).
#   AnswerSince            the oldest read of that scope the answer may come from: a minute before the address was asked. One
#                          older is checked with the server, for that address (Test-DhcpAnswerOld).
#   Find                   the last answer to that (Key, its queue key; Server, the one that answered; Lease, Reservation,
#                          Problem, ReadAt), $null when there's none: forgotten when another address is asked, when the
#                          scope's own read comes in without a problem and by Tout actualiser, so that no old answer comes back.
#   SelectAddress          the address whose row is still to be selected among its scope's, '' once it was
#                          (Select-DhcpAnswerRow): the user's own selection is left alone from then on. SelectTried: the
#                          grids that were looked in and didn't have it, by their prefix.
#   AnswerKept, AnswerSaid the card's state as last worked out (Get-DhcpAnswer), kept until what it's made from changes; what
#                          a screen reader was last told of it: its state, its address and the device's MAC.
#   Queue, Epoch, Plan     the reads to make (New-DhcpQueue); the count of Tout actualiser's, a read of an earlier one is dropped;
#                          what Tout actualiser reads again (Get-DhcpRefreshPlan).
#   Refreshing             the scopes F5 is reading again (Invoke-DhcpScopeRefresh), each one's row by its key, until its
#                          read with the figures has ended or is no longer wanted: meanwhile the old rows stay, its
#                          Actualiser is off and its timing doesn't end.
#   ReadVersion, Model, RailKey      what changed since the rows were worked out (Get-DhcpViewRow keeps them while it
#                          hasn't), and the rail's structure as last built, so a read that changes none of it builds
#                          nothing again.
#   Merged                 the groups as last made from the reads, by Id, with what each was made from: one whose reads are
#                          the same is kept (Merge-DhcpServerScope).
#   RailBlocks, RailOrder  each group's block of the rail by its Id (Key: its structure, Block, Scopes: their keys), and the
#                          groups' order: a group whose structure didn't change keeps its block (Update-DhcpRail).
#   RailItems, RailState   the rail's scope buttons by key, and what each shows (a search, a change of the scope chosen or of
#                          a percent updates the button in place); ScopeWords, the words they're read out with (Get-DhcpScopeWord);
#                          ScopeTemplate, what they're made from ($script:DhcpScopeItemXaml, parsed once).
#   RailDrawn              what the rail was last drawn from: its View, and the Groups, Added, Query and Folded it was worked out
#                          from. While they're the same, a click changes two buttons (Update-DhcpRail -Choice). Known, each
#                          group's view by the group itself, with the Text and the Selected they're of: a group that's still
#                          there has only what changed worked out again (Update-DhcpRailView).
#   RailSpare              the blocks Tout actualiser took out of the rail (Get-DhcpRailSpare's), each put back when its server
#                          gives the same scopes again; $null once every server has answered.
#   RailFocus              what had the keys in the rail when Tout actualiser emptied it (Get-DhcpRailFocus's), until it's back in it
#                          (Restore-DhcpRailFocus).
#   RailPinned             the header of the server whose scopes are scrolled, held at the top of the rail (Update-DhcpRailPin).
#   RailHeld               the rail's edge is dragged, and its blocks out of sight keep their width (Set-DhcpRailHeld).
#   SearchTimer, FilterTimer         the pause before a search starts; the one before a long list is filtered.
#   ViewAt, ViewTimer      when the page was last drawn whole (a Stopwatch timestamp), and the one-shot timer that draws it for the
#                          scopes Tout actualiser read meanwhile (Update-DhcpViewSoon).
#   ScopeTimer             the one-shot timer that ends the wait for a server that would come first in the rail, when no scope is
#                          chosen and another server's could be (Update-DhcpGroup, Select-DhcpScopeLate).
#   Timing                 how long the scope shown took (New-DhcpTiming's): « en 1 234 ms » under the grid.
#   ClockTimer, ClockTurn  the timer that says the times again each minute (Update-DhcpClock), and its calls since the grid
#                          was given rows or the tab chosen: a long list's leases are worked out on one in five.
#   ClockLeft              the leases whose Expire cell it left as it was, its text being selected (Update-DhcpExpiryCell).
#   InQueue, QueueAgain, ViewAgain   Invoke-DhcpQueue is running (a start that fails is handled inside it, which asks for the
#                          queue again: that only says another round is wanted), and a redraw asked meanwhile, made once it's done.
#   SplitterFocus          what had the keys when the mouse took the rail's edge, which gets them back (Initialize-DhcpRailSize).
#   RowScope               the scope each grid's rows are of, by the grid's prefix: rows read again are selected again
#                          within it only (Set-DhcpRow).
#   Map                    the map of the scope shown as last drawn (Update-DhcpMap), $null when none was: Key, what it
#                          was worked out for, and Why, why there's none ('' when there is); its Model and its Tiles are
#                          kept while what they're made from is (Set-DhcpMapContent).
#   MapAt, MapBlock        the address of the square chosen in the map, as a number, and of the /24 opened in a subnet
#                          shown as tiles ($null when none): kept when the scope is read again, cleared when another is
#                          shown (MapScope, its key). MapAnswered: whether the square of the address answered was chosen
#                          (Select-DhcpMapAnswer).
#   MapTile                the first address, as a number, of the /24 whose tile is chosen ($null when none): kept and
#                          cleared as MapAt is.
#   MapKeys                the map had the keys when it went away, and is to have them back (Update-DhcpMap).
#   MapFocused             the squares drawn have had the keys (Set-DhcpMapContent).
#   MapTileClicked         a tile was opened by a click: the second click of a double-click lands on a square, which then
#                          opens no computer.
#   OptionAsked            the keys of the scopes whose gateway and DNS servers were asked for, by selecting a row
#                          (Show-DhcpOption): only those are read, and read again with their scope.
#   Leases, Reservations   the two grids' pages.
$script:DhcpPage = @{
    Root = $null; Shown = $false; Started = $false; Mode = 'Leases'
    ModuleProblem = ''; ListProblem = ''; ListReading = $false; Servers = @(); NoFqdn = @(); Saved = @(); Added = @(); ChoiceRead = $false
    Groups = @(); Merged = @{}; ScopeIndex = $null; Selected = $null; Query = ''; SearchFolded = @(); FoundFor = ''; LeaseOf = ''; LeaseAt = ''
    Answer = ''; AnswerScope = ''; AnswerSince = [datetime]::MinValue; Find = $null; SelectAddress = ''; SelectTried = @(); AnswerKept = $null; AnswerSaid = ''
    Queue = $null; Epoch = 0; Plan = @{}; Refreshing = @{}; InQueue = $false; QueueAgain = $false; ViewAgain = $false; RowScope = @{}
    ReadVersion = 0; Model = $null; ModelKey = ''; RailKey = ''; RailBlocks = @{}; RailOrder = @(); RailItems = @{}; RailState = @{}; RailFocus = $null; RailPinned = $null; RailHeld = $false; RailDrawn = $null; RailSpare = $null; ScopeWords = $null; ScopeTemplate = $null
    SearchTimer = $null; FilterTimer = $null; ViewAt = [long]0; ViewTimer = $null; ScopeTimer = $null; Timing = $null; ClockTimer = $null; ClockTurn = 0; ClockLeft = @()
    SplitterFocus = $null
    Map = $null; MapAt = $null; MapBlock = $null; MapTile = $null; MapTileClicked = $false; MapKeys = $false; MapFocused = $false; MapScope = ''; MapAnswered = $false
    OptionAsked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    Leases = $script:DhcpLeasePage; Reservations = $script:DhcpReservationPage
}

# How full, in percent, is nearly full: the rail's bar, the scope's and a /24's in the map turn red from there.
$script:DhcpFullPercent = 90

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
    # The style of a column's cells: what a screen reader says of one, the text it shows (« — » for none). Without it, WPF
    # says every property of the row's object. $Column: DataGridTextColumn or DataGridTemplateColumn.
    "<$Column.CellStyle><Style TargetType=`"DataGridCell`" BasedOn=`"{StaticResource Grid.Cell}`"><Setter Property=`"AutomationProperties.Name`" Value=`"{Binding $Property}`"/>" +
    "<Style.Triggers><DataTrigger Binding=`"{Binding $Property}`" Value=`"`"><Setter Property=`"AutomationProperties.Name`" Value=`"—`"/></DataTrigger></Style.Triggers></Style></$Column.CellStyle>"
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
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      xmlns:sys="clr-namespace:System;assembly=System.Runtime">
  <Grid.Resources>
    <!-- A server of the rail: a filled band that folds its scopes, so that it isn't taken for one of them. Under the mouse,
         its edge takes the accent: its fill is already the hover color. -->
    <Style x:Key="Dhcp.Server" TargetType="ToggleButton">
      <Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/><Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="10,7"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{DynamicResource FocusRing}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToggleButton">
            <Border x:Name="Band" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}"
                    CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Band" Property="BorderBrush" Value="{DynamicResource R.Accent}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- A scope of the rail, set in from its server: flat, the theme's selection color once chosen (the code sets its
         Background), the hover color under the mouse. -->
    <Style x:Key="Dhcp.Scope" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
      <Setter Property="BorderThickness" Value="0"/><Setter Property="Padding" Value="10,7"/><Setter Property="Margin" Value="12,1,0,1"/>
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
    <!-- The rail's scroll bar: slim, on the right as every other one, in the card's margin, so it takes no room from the
         scopes. The whole margin takes the mouse; the grip has the gap past the card's edge. -->
    <Style x:Key="Dhcp.RailBar" TargetType="ScrollBar">
      <Setter Property="Width" Value="12"/><Setter Property="MinWidth" Value="0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <!-- The thumb is never shorter than half of this: with a thousand scopes, still one to take hold of. -->
                <Track.Resources><sys:Double x:Key="{x:Static SystemParameters.VerticalScrollBarButtonHeightKey}">56</sys:Double></Track.Resources>
                <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False" IsTabStop="False"/></Track.DecreaseRepeatButton>
                <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False" IsTabStop="False"/></Track.IncreaseRepeatButton>
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Border Background="Transparent">
                          <Border x:Name="Bar" Width="6" CornerRadius="3" HorizontalAlignment="Center" Background="{DynamicResource R.Faint}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bar" Property="Background" Value="{DynamicResource R.Muted}"/></Trigger>
                          <Trigger Property="IsDragging" Value="True"><Setter TargetName="Bar" Property="Background" Value="{DynamicResource R.Muted}"/></Trigger>
                        </ControlTemplate.Triggers>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Grid.Resources>

  <Grid x:Name="dhcp_main">
    <DockPanel>
      <Border DockPanel.Dock="Bottom" Padding="{DynamicResource R.StatusPadding}">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <StackPanel Orientation="Horizontal">
            <TextBlock x:Name="dhcp_count" Style="{StaticResource Txt.Muted}" FontSize="12"/>
            <TextBlock x:Name="dhcp_time" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="4,0,0,0"/>
            <TextBlock x:Name="dhcpr_time" Style="{StaticResource Txt.Faint}" FontSize="12" Margin="4,0,0,0"/>
          </StackPanel>
          <!-- The selection, or what a right click offers when nothing is selected (Update-DhcpAction). -->
          <TextBlock x:Name="dhcp_selection" Grid.Column="1" Margin="16,0,0,0" HorizontalAlignment="Right" Style="{StaticResource Txt.Muted}" FontSize="12" TextTrimming="CharacterEllipsis"
                     Text="Clic droit sur une ligne : toutes les actions"/>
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
              <Button x:Name="dhcp_refresh" Grid.Column="1" Height="{DynamicResource R.ControlHeight}" Margin="8,0,0,0" ToolTip="Lire de nouveau les serveurs ajoutés (Ctrl+F5)">
                <StackPanel Orientation="Horizontal">{{icon:refresh:14}}<TextBlock Text="Tout actualiser" Margin="6,0,0,0"/></StackPanel>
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
                <TextBox x:Name="dhcp_query" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Étendue, adresse IP ou serveur"
                         ToolTip="Trouver une étendue par son nom, son serveur ou une adresse IP (Ctrl+F)" AutomationProperties.Name="Chercher une étendue ou un serveur DHCP"/>
                <Button x:Name="dhcp_query_clear" Grid.Column="2" Style="{StaticResource Btn.Mini}" Margin="0,0,5,0" Visibility="Collapsed" ToolTip="Effacer la recherche (Échap)" AutomationProperties.Name="Effacer la recherche">
                  {{icon:x:14}}
                </Button>
              </Grid>
            </Border>
            <!-- What a search didn't find, or couldn't look in (Update-DhcpFindNote). -->
            <TextBlock x:Name="dhcp_find_note" DockPanel.Dock="Top" Style="{StaticResource Txt.Muted}" FontSize="12" TextWrapping="Wrap" Margin="4,0,4,6" Visibility="Collapsed"/>
            <!-- Nothing found, and the scope shown has rows: the same text, looked for in them. A Grid around the text, which
                 wraps in the rail's width. -->
            <Button x:Name="dhcp_find_filter" DockPanel.Dock="Top" Margin="0,0,0,8" Visibility="Collapsed">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                {{icon:filter:14}}
                <TextBlock x:Name="dhcp_find_filter_text" Grid.Column="1" Margin="8,0,0,0" TextWrapping="Wrap"/>
              </Grid>
            </Button>
            <!-- Above the servers, out of their scroll: in sight however many there are. -->
            <Button x:Name="dhcp_servers" DockPanel.Dock="Top" Height="{DynamicResource R.ControlHeight}" Margin="0,2,0,10" Visibility="Collapsed"
                    ToolTip="Choisir les serveurs DHCP de l'AD à lire">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                {{icon:plusminus:16}}
                <TextBlock Grid.Column="1" Text="Ajouter ou retirer des serveurs…" Margin="8,0,0,0" TextTrimming="CharacterEllipsis"/>
              </Grid>
            </Button>
            <!-- Out to the card's edge on the right: its padding is the scroll bar's column. -->
            <ScrollViewer x:Name="dhcp_rail_scroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False" Margin="0,0,-12,0">
              <ScrollViewer.Template>
                <ControlTemplate TargetType="ScrollViewer">
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/></Grid.ColumnDefinitions>
                    <ScrollBar x:Name="PART_VerticalScrollBar" Grid.Column="1" Style="{StaticResource Dhcp.RailBar}" Orientation="Vertical" Minimum="0" Maximum="{TemplateBinding ScrollableHeight}"
                               ViewportSize="{TemplateBinding ViewportHeight}" Value="{Binding VerticalOffset, Mode=OneWay, RelativeSource={RelativeSource TemplatedParent}}"
                               Visibility="{TemplateBinding ComputedVerticalScrollBarVisibility}"/>
                    <ScrollContentPresenter x:Name="PART_ScrollContentPresenter" CanContentScroll="{TemplateBinding CanContentScroll}"/>
                  </Grid>
                </ControlTemplate>
              </ScrollViewer.Template>
              <!-- One Tab stop for the whole rail, the arrows going from a server or a scope to the next: with a
                   thousand scopes, a Tab for each would be a thousand to reach the grid. -->
              <StackPanel x:Name="dhcp_rail" KeyboardNavigation.TabNavigation="Once" KeyboardNavigation.DirectionalNavigation="Contained"/>
            </ScrollViewer>
          </DockPanel>
        </Border>

        <!-- The rail's edge, dragged or moved with ← and →: the whole gap takes the mouse, a grip of dots shows where. -->
        <GridSplitter x:Name="dhcp_splitter" Grid.Column="1" HorizontalAlignment="Stretch" VerticalAlignment="Stretch" ResizeDirection="Columns" ResizeBehavior="PreviousAndNext"
                      KeyboardIncrement="16" AutomationProperties.Name="Largeur de la liste des serveurs">
          <!-- Around the grip, not FocusRing around the gap: that one covers the first letters of the title. -->
          <GridSplitter.FocusVisualStyle>
            <Style>
              <Setter Property="Control.Template">
                <Setter.Value>
                  <ControlTemplate><Rectangle Width="16" Height="32" RadiusX="6" RadiusY="6" Stroke="{DynamicResource R.Accent}" StrokeThickness="2" HorizontalAlignment="Center" VerticalAlignment="Center"/></ControlTemplate>
                </Setter.Value>
              </Setter>
            </Style>
          </GridSplitter.FocusVisualStyle>
          <GridSplitter.Template>
            <ControlTemplate TargetType="GridSplitter">
              <Border Background="Transparent">
                <!-- Two columns of four dots: dashes of no length, whose round caps are the dots. -->
                <Path x:Name="Grip" Width="9" Height="21" HorizontalAlignment="Center" VerticalAlignment="Center" Data="M1.5,1.5 V20 M7.5,1.5 V20"
                      Stroke="{DynamicResource R.Faint}" StrokeThickness="3" StrokeDashArray="0 2" StrokeDashCap="Round" StrokeStartLineCap="Round"/>
              </Border>
              <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Grip" Property="Stroke" Value="{DynamicResource R.Accent}"/></Trigger>
                <Trigger Property="IsDragging" Value="True"><Setter TargetName="Grip" Property="Stroke" Value="{DynamicResource R.Accent}"/></Trigger>
              </ControlTemplate.Triggers>
            </ControlTemplate>
          </GridSplitter.Template>
        </GridSplitter>

        <DockPanel Grid.Column="2">
          <!-- The answer for an address searched (Update-DhcpAnswer), above the scope it's in: who has it in one line, the rest
               under it. Its names are the devices' own: they're only ever set as Text. -->
          <Border x:Name="dhcp_answer" DockPanel.Dock="Top" Style="{StaticResource Card}" Margin="0,0,0,10" Padding="12,8,8,8" Visibility="Collapsed">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <StackPanel VerticalAlignment="Center">
                <TextBlock x:Name="dhcp_answer_title" FontSize="16" FontWeight="{DynamicResource R.FontWeightStrong}" TextTrimming="CharacterEllipsis" AutomationProperties.LiveSetting="Polite"/>
                <TextBlock x:Name="dhcp_answer_detail" Style="{StaticResource Txt.Muted}" TextWrapping="Wrap" Margin="0,2,0,0"/>
              </StackPanel>
              <Button x:Name="dhcp_answer_close" Grid.Column="1" Style="{StaticResource Btn.Mini}" Margin="8,0,0,0" VerticalAlignment="Top" ToolTip="Fermer la réponse (Échap)" AutomationProperties.Name="Fermer la réponse">
                {{icon:x:14}}
              </Button>
            </Grid>
          </Border>

          <!-- The scope's name with what can be done to the row selected; under it, what the scope holds and how full it is, in
               figures (dhcp_usage) and as a bar (dhcp_usage_bar). Both hide for a scope turned off, or without statistics. -->
          <StackPanel DockPanel.Dock="Top" Margin="0,0,0,10">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <TextBlock x:Name="dhcp_title" FontSize="18" FontWeight="{DynamicResource R.FontWeightTitle}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
              <Button x:Name="dhcp_refresh_scope" Grid.Column="1" Height="{DynamicResource R.ControlHeight}" Margin="12,0,0,0" IsEnabled="False" ToolTip="Lire de nouveau cette étendue (F5)" ToolTipService.ShowOnDisabled="True">
                <StackPanel Orientation="Horizontal">{{icon:refresh:14}}<TextBlock Text="Actualiser" Margin="6,0,0,0"/></StackPanel>
              </Button>
              <Button x:Name="dhcp_open" Grid.Column="2" Height="{DynamicResource R.ControlHeight}" Margin="8,0,0,0" IsEnabled="False" ToolTip="Les Propriétés de l'ordinateur de ce nom dans l'AD (double-clic)" ToolTipService.ShowOnDisabled="True">
                <StackPanel Orientation="Horizontal">{{icon:monitor}}<TextBlock Text="Ouvrir l'ordinateur" Margin="8,0,0,0"/></StackPanel>
              </Button>
              <Button x:Name="dhcp_copy" Grid.Column="3" Style="{StaticResource Btn.Icon}" Margin="8,0,0,0" IsEnabled="False" ToolTip="Copier l'adresse IP (Ctrl+C)" AutomationProperties.Name="Copier l'adresse IP">{{icon:copy}}</Button>
            </Grid>
            <Grid Margin="0,3,0,0">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <TextBlock x:Name="dhcp_subtitle" Style="{StaticResource Txt.Muted}" TextTrimming="CharacterEllipsis"/>
              <!-- « 16 sur 200 utilisées » and « 184 libres »: the server's figures, which count every reservation as in use. -->
              <StackPanel x:Name="dhcp_usage" Grid.Column="1" Orientation="Horizontal" Margin="12,0,0,0" Background="Transparent" Visibility="Collapsed"
                          ToolTip="Baux, réservations et adresses refusées, comme le serveur les compte">
                <TextBlock x:Name="dhcp_usage_text" FontWeight="{DynamicResource R.FontWeightStrong}"/>
                <TextBlock x:Name="dhcp_usage_free" Style="{StaticResource Txt.Muted}" Margin="12,0,0,0"/>
              </StackPanel>
            </Grid>
            <!-- The scope's gateway and DNS servers, read once a row is selected (Show-DhcpOption). Its room is kept while it's
                 empty: rows that moved at the first click would have a double-click open another computer. -->
            <TextBlock x:Name="dhcp_options" MinHeight="20" Margin="0,3,0,0" Style="{StaticResource Txt.Muted}" TextTrimming="CharacterEllipsis" AutomationProperties.LiveSetting="Polite" Visibility="Collapsed"/>
            <!-- The track is the control's color with an outline, as the rail's: R.Border alone is as light as the fill in the
                 high-contrast themes. -->
            <Border x:Name="dhcp_usage_bar" Height="6" CornerRadius="3" Margin="0,8,0,0" ClipToBounds="True" Background="{DynamicResource R.Control}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1" Visibility="Collapsed">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition x:Name="dhcp_usage_fill" Width="0*"/><ColumnDefinition x:Name="dhcp_usage_rest" Width="1*"/></Grid.ColumnDefinitions>
                <Border x:Name="dhcp_usage_color" Background="{DynamicResource R.Accent}"/>
              </Grid>
            </Border>
          </StackPanel>

          <Grid DockPanel.Dock="Top" Margin="0,0,0,10">
            <Grid.ColumnDefinitions>
              <!-- The filter box gives way when the window is narrow; past its MaxWidth, the gap before the buttons grows. -->
              <ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="1000*" MaxWidth="230"/>
            </Grid.ColumnDefinitions>
            <!-- Baux or Réservations: each says how many the scope holds. -->
            <Border BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="6" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0">
              <StackPanel Orientation="Horizontal">
                <RadioButton x:Name="dhcp_mode_leases" GroupName="dhcp_mode" Style="{StaticResource Toggle.Seg}" Tag="5,0,0,5" Padding="14,0" IsChecked="True" Content="Baux"/>
                <RadioButton x:Name="dhcp_mode_reservations" GroupName="dhcp_mode" Style="{StaticResource Toggle.Seg}" Tag="0" Padding="14,0" Content="Réservations"/>
                <RadioButton x:Name="dhcp_mode_addresses" GroupName="dhcp_mode" Style="{StaticResource Toggle.Seg}" Tag="0,5,5,0" Padding="14,0" Content="Adresses"
                             ToolTip="Chaque adresse de l'étendue. Libre : ni bail ni réservation ; une adresse fixe n'y paraît pas."/>
              </StackPanel>
            </Border>
            <StackPanel Grid.Column="2" Orientation="Horizontal">
              <Button x:Name="dhcp_export" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" IsEnabled="False" ToolTip="Enregistrer les lignes affichées en CSV (pour Excel)" ToolTipService.ShowOnDisabled="True">
                <StackPanel Orientation="Horizontal">{{icon:download}}<TextBlock Text="Exporter" Margin="8,0,0,0"/></StackPanel>
              </Button>
              <Button x:Name="dhcp_columns" Style="{StaticResource Btn.Icon}" Margin="0,0,8,0" AutomationProperties.Name="Colonnes" ToolTip="Afficher ou masquer des colonnes (ou clic droit sur un en-tête)">{{icon:columns}}</Button>
              <Button x:Name="dhcpr_columns" Style="{StaticResource Btn.Icon}" Margin="0,0,8,0" Visibility="Collapsed" AutomationProperties.Name="Colonnes" ToolTip="Afficher ou masquer des colonnes (ou clic droit sur un en-tête)">{{icon:columns}}</Button>
              <ToggleButton x:Name="dhcp_column_filters" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" ToolTip="Afficher ou masquer les filtres dans les en-têtes des colonnes">
                <StackPanel Orientation="Horizontal">{{icon:filter}}<TextBlock x:Name="dhcp_column_filters_text" Text="Filtres" Margin="8,0,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="dhcpr_column_filters" Height="{DynamicResource R.ControlHeight}" Margin="0,0,8,0" Visibility="Collapsed" ToolTip="Afficher ou masquer les filtres dans les en-têtes des colonnes">
                <StackPanel Orientation="Horizontal">{{icon:filter}}<TextBlock x:Name="dhcpr_column_filters_text" Text="Filtres" Margin="8,0,0,0"/></StackPanel>
              </ToggleButton>
            </StackPanel>
            <Border x:Name="dhcp_filter_box" Grid.Column="3" Style="{StaticResource Field}" Height="{DynamicResource R.ControlHeight}">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:filter:14}}</Border>
                <TextBox x:Name="dhcp_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Filtrer les résultats"
                         ToolTip="Un nom, une adresse IP ou une adresse MAC, dans l'étendue affichée"/>
              </Grid>
            </Border>
          </Grid>

          <Border Style="{StaticResource Card}" Margin="0,0,0,10">
            <Grid>
<!--@GRIDS@-->
<!--@MAP@-->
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
      <Button x:Name="dhcp_message_refresh" HorizontalAlignment="Center" Height="{DynamicResource R.ControlHeight}" Margin="0,14,0,0" ToolTip="Lire de nouveau les serveurs ajoutés (Ctrl+F5)">
        <StackPanel Orientation="Horizontal">{{icon:refresh:14}}<TextBlock Text="Actualiser" Margin="6,0,0,0"/></StackPanel>
      </Button>
    </StackPanel>
  </Grid>
</Grid>
'@
$script:DhcpPageXaml = $script:DhcpPageXamlTemplate.Replace('<!--@GRIDS@-->', ((Get-DhcpGridXaml 'dhcp') + [Environment]::NewLine + (Get-DhcpGridXaml 'dhcpr'))).
    Replace('<!--@NOFQDN@-->', (Get-DhcpNoFqdnXaml 'dhcp_nofqdn'))

# A server's header in the rail, made for each (New-DhcpGroupBlock): what folds its scopes, with its name and what's said
# under it. Around it, the card's own background, as wide as the rail and above the scopes: they go under it while it's
# held at the top (Update-DhcpRailPin). Its texts are the ordinary text's color, which reads on the band in every theme.
$script:DhcpServerXaml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      Background="{DynamicResource R.Surface}" Panel.ZIndex="1">
  <ToggleButton x:Name="server_fold" Margin="0,0,0,4" ToolTip="Replier ou déplier" AutomationProperties.Name="{Binding Text, ElementName=server_label}">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border x:Name="server_chevron" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
        <Border.RenderTransform><RotateTransform Angle="0"/></Border.RenderTransform>
        {{icon:chevron:12}}
      </Border>
      <Border x:Name="server_icon" Grid.Column="1" Margin="8,0,0,0" VerticalAlignment="Center">{{icon:server:18}}</Border>
      <StackPanel Grid.Column="2" Margin="10,0,0,0" VerticalAlignment="Center">
        <TextBlock x:Name="server_label" FontSize="14" FontWeight="{DynamicResource R.FontWeightTitle}" TextWrapping="Wrap"/>
        <TextBlock x:Name="server_sub" FontSize="12" TextWrapping="Wrap"/>
      </StackPanel>
    </Grid>
  </ToggleButton>
</Grid>
'@

# One scope of the rail, made for each (New-DhcpScopeItem), on two lines: its name and how full it is (« inactive » when it's
# off), then its prefix with the bar beside it (none when it's off). A template, parsed once: a thousand scopes parsed one by
# one took a third of a second.
$script:DhcpScopeItemXaml = @'
<DataTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
<Button>
  <StackPanel>
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <TextBlock x:Name="scope_name" FontWeight="{DynamicResource R.FontWeightStrong}" TextTrimming="CharacterEllipsis"/>
      <TextBlock x:Name="scope_count" Grid.Column="1" Margin="8,0,0,0" FontSize="12"/>
    </Grid>
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <TextBlock x:Name="scope_prefix" FontFamily="Consolas" FontSize="12" Foreground="{DynamicResource R.Muted}"/>
      <Border x:Name="scope_track" Grid.Column="1" Height="6" CornerRadius="3" Margin="12,0,0,0" VerticalAlignment="Center" ClipToBounds="True" Background="{DynamicResource R.Control}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition x:Name="scope_fill" Width="0*"/><ColumnDefinition x:Name="scope_rest" Width="1*"/></Grid.ColumnDefinitions>
          <Border x:Name="scope_bar"/>
        </Grid>
      </Border>
    </Grid>
  </StackPanel>
</Button>
</DataTemplate>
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
    # Queues a read ($Item: Key, which read it is; Target, the server it's asked of; Why, who asked: Select, Plan),
    # at the end of its server's line, or at the front (-Front: the scope the user just chose goes before Tout actualiser's).
    # Nothing is added when the read is already wanted, but -Front still brings a read that waits to the front. Returns
    # whether it was added.
    param($Queue, $Item, [switch]$Front)
    $slot = Get-DhcpQueueSlot $Queue $Item.Target
    if ($Queue.Wanted.Contains($Item.Key)) {
        if ($Front) {
            $waiting = @($slot.Pending | Where-Object { $_.Key -eq $Item.Key })
            if ($waiting.Count) { $null = $slot.Pending.Remove($waiting[0]); $slot.Pending.Insert(0, $waiting[0]) }
        }
        return $false
    }
    $null = $Queue.Wanted.Add($Item.Key)
    if ($Front) { $slot.Pending.Insert(0, $Item) } else { $slot.Pending.Add($Item) }
    $true
}

function Remove-DhcpQueueItem {
    # Takes the reads of a kind ($Kind: Find, Exclusion, Option, Scope) that still wait out of every line, but for the one of $Keep
    # (its key, '' for none): what isn't wanted anymore isn't asked of a server. One under way goes on. -Why: only those
    # asked for that reason and nothing else since: not one F5 wants too (Figures), nor one handed to the failover partner
    # (FirstServer), whose first server was already asked.
    param($Queue, [string]$Kind, [string]$Keep = '', [string]$Why = '')
    foreach ($slot in @($Queue.Servers.Values)) {
        if (-not $slot.Pending.Count) { continue }
        foreach ($item in @($slot.Pending)) {
            if ($item.Kind -ne $Kind -or $item.Key -eq $Keep) { continue }
            if ($Why -and ($item.Why -ne $Why -or $item['Figures'] -or $item['FirstServer'])) { continue }
            $null = $slot.Pending.Remove($item)
            $null = $Queue.Wanted.Remove($item.Key)
        }
    }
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

# The keys of each group's scopes (Get-DhcpGroupKey), by the group itself, held weakly: they go when it does.
$script:DhcpGroupKeys = [System.Runtime.CompilerServices.ConditionalWeakTable[object, hashtable]]::new()

function Get-DhcpGroupKey($Group) {
    # The keys of a group's scopes (Get-DhcpScopeKey), in its order, worked out once for a group: a click, a search and each
    # server's read ask for those of the whole site. A read gives a group other scopes, never others in the same list.
    $kept = $null
    if (-not $script:DhcpGroupKeys.TryGetValue($Group, [ref]$kept) -or -not [object]::ReferenceEquals($kept.Scopes, $Group.Scopes)) {
        $kept = @{ Scopes = $Group.Scopes; Keys = [string[]]@(foreach ($scope in $Group.Scopes) { Get-DhcpScopeKey $scope }) }
        $script:DhcpGroupKeys.AddOrUpdate($Group, $kept)
    }
    , $kept.Keys
}

function Get-DhcpScopeRead($Scope) {
    # A scope's read as it was kept: under the server the rail names, else under its failover partner, which gave the rows
    # before the other partner's list came in and changed the server the scope is listed from. $null when it wasn't read.
    $read = Get-DhcpScopeCache $Scope.Server $Scope.ScopeId
    if (-not $read -and $Scope.PSObject.Properties['Partner'] -and $Scope.Partner) { $read = Get-DhcpScopeCache $Scope.Partner $Scope.ScopeId }
    $read
}

function Get-DhcpScopeExclusion($Scope) {
    # What a scope excludes from its range as it was kept (Read-DhcpExclusion's, failed or not), looked for as its read is
    # (Get-DhcpScopeRead). $null when it wasn't read.
    $read = Get-DhcpExclusionCache $Scope.Server $Scope.ScopeId
    if (-not $read -and $Scope.PSObject.Properties['Partner'] -and $Scope.Partner) { $read = Get-DhcpExclusionCache $Scope.Partner $Scope.ScopeId }
    $read
}

function Get-DhcpScopeOption($Scope) {
    # A scope's gateway and DNS servers as they were kept (Read-DhcpOption's, failed or not), looked for as its read is
    # (Get-DhcpScopeRead). $null when they weren't read.
    $read = Get-DhcpOptionCache $Scope.Server $Scope.ScopeId
    if (-not $read -and $Scope.PSObject.Properties['Partner'] -and $Scope.Partner) { $read = Get-DhcpOptionCache $Scope.Partner $Scope.ScopeId }
    $read
}

function Get-DhcpAddedGroup {
    # The groups with a server added: those whose scopes are listed and read.
    param([object[]]$Groups = @(), [string[]]$Added = @())
    # A set, not Test-DhcpAdded for each server: it goes over every name added.
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($name in $Added) { $null = $names.Add("$name".Trim().TrimEnd('.')) }
    @(foreach ($group in $Groups) {
            foreach ($server in $group.Servers) { if ($names.Contains("$server".Trim().TrimEnd('.'))) { $group; break } }
        })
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
    # What Tout actualiser reads again after the servers: the scopes whose leases were read, of each server added, as a set of
    # scope keys. Worked out before the cache is cleared, which forgets them. A read is kept under the server that gave it,
    # which for a scope in failover may be either partner: $Groups says which scope it is, whose key is what the page uses.
    param([object[]]$Servers = @(), [string[]]$Added = @(), [object[]]$Groups = @())
    $keys = @{}
    foreach ($group in $Groups) {
        $own = Get-DhcpGroupKey $group
        $at = 0
        foreach ($scope in $group.Scopes) {
            $key = $own[$at++]
            $keys["$($scope.Server)|$($scope.ScopeId)".ToLowerInvariant()] = $key
            if ($scope.PSObject.Properties['Partner'] -and $scope.Partner) { $keys["$($scope.Partner)|$($scope.ScopeId)".ToLowerInvariant()] = $key }
        }
    }
    $plan = @{}
    foreach ($server in Get-DhcpAddedServer $Servers $Added) {
        foreach ($id in @(Get-DhcpCachedScopeId $server.Name -Unsorted)) {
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

function Get-DhcpUsage {
    # How full a scope is, from its row, as the header says it: « 16 sur 200 utilisées » and « 184 libres », and the share
    # the bar fills. Used is the server's InUse, which already counts every reservation, in use or not, with the Declined and
    # Expired leases: nothing is taken off it or added to it, as a reservation would then count twice or not at all. Total is
    # InUse + Free, the addresses the server can give, and Share is 0 when it's 0 (a scope without statistics). Full is the
    # rail's: from 90 % the bar is red.
    param($Scope)
    $used = [int]$Scope.InUse
    $free = [int]$Scope.Free
    $total = $used + $free
    $culture = Get-TextCulture
    $text = if ($used -eq 1) { (Tr '1 sur {0} utilisée') -f $total.ToString('N0', $culture) }
            else { (Tr '{0} sur {1} utilisées') -f $used.ToString('N0', $culture), $total.ToString('N0', $culture) }
    [pscustomobject]@{
        Used = $used; Free = $free; Total = $total
        Share = $(if ($total -gt 0) { [Math]::Min(1.0, $used / $total) } else { 0.0 })
        Full = [int]$Scope.Percent -ge $script:DhcpFullPercent
        Text = $text; FreeText = Format-DhcpCount $free (Tr '1 libre') (Tr '{0} libres')
    }
}

function Test-DhcpWholeAddress([string]$Query) {
    # Whether a text is a full IPv4 address (four parts): the scope that holds it is looked for, and that lease alone.
    # Not one with a part that starts with a zero: .NET reads 10.0.1.014 in octal, as 10.0.1.12, another address.
    $text = "$Query".Trim()
    $ip = $null
    $text -match '^(?:0|[1-9]\d{0,2})(?:\.(?:0|[1-9]\d{0,2})){3}$' -and [System.Net.IPAddress]::TryParse($text, [ref]$ip) -and $ip.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork
}

function Test-DhcpFoundScope($Scope, [string]$Text) {
    # Whether the rail's search finds a scope: a full IPv4 address, when its subnet holds it; any other text, in its name or
    # its prefix. The start of an address is also looked for as the subnet it begins: 10.0.21 is in the /23 called 10.0.20.0.
    # Not one with a part that starts with a zero, as in Test-DhcpWholeAddress: 10.010 would be 10.8.
    if (Test-DhcpWholeAddress $Text) { return Test-DhcpInScope $Scope $Text }
    foreach ($value in $Scope.Name, $Scope.Prefix) { if ("$value".Contains($Text, [System.StringComparison]::OrdinalIgnoreCase)) { return $true } }
    if ($Text -notmatch '^(?:0|[1-9]\d{0,2})(?:\.(?:0|[1-9]\d{0,2})){1,2}\.?$') { return $false }
    $parts = @($Text.TrimEnd('.').Split('.'))
    Test-DhcpInScope $Scope ((@($parts) + @('0') * (4 - $parts.Count)) -join '.')
}

function Get-DhcpFoundFlag([object[]]$Scopes, [string]$Text) {
    # Whether the rail's search finds each of a list of scopes, in its order: what Test-DhcpFoundScope says, for a text that isn't
    # a full address. A search goes over every scope of the site: what depends on the text alone is worked out once.
    $contains = [System.StringComparison]::OrdinalIgnoreCase
    $holding = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    if ($Text -match '^(?:0|[1-9]\d{0,2})(?:\.(?:0|[1-9]\d{0,2})){1,2}\.?$') {
        $parts = @($Text.TrimEnd('.').Split('.'))
        $first = (@($parts) + @('0') * (4 - $parts.Count)) -join '.'
        foreach ($scope in Get-DhcpHoldingScope $Scopes $first) { $null = $holding.Add($scope) }
    }
    $flags = [bool[]]::new($Scopes.Count)
    $at = 0
    foreach ($scope in $Scopes) {
        $flags[$at++] = "$($scope.Name)".Contains($Text, $contains) -or "$($scope.Prefix)".Contains($Text, $contains) -or $holding.Contains($scope)
    }
    , $flags
}

function Test-DhcpFoundServer([string[]]$Servers, [string]$Text) {
    # Whether the rail's search finds a group by one of its servers: the text is in the server's short name, or its whole name
    # starts with it. Not in the domain alone, which every server of a site has: its scopes would all be found.
    foreach ($server in $Servers) {
        if ((Get-DhcpShortName $server).Contains($Text, [System.StringComparison]::OrdinalIgnoreCase) -or $server.StartsWith($Text, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    $false
}

function ConvertTo-DhcpFilterText([string]$Text) {
    # What Filtrer les résultats looks for in a row's Text (Join-DhcpRowText), from what was typed. A full IPv4 address is that
    # one and no other: with the spaces it has around it there, as 10.0.1.1 is also in 10.0.1.15. A MAC address, or its start,
    # typed with : or spaces or as Cisco writes it (0015.5d0a) loses its separators: the Text has it without them. With
    # dashes, it's in the Text as it is, and so may a name be (PC-10-20).
    $needle = "$Text".Trim().ToLowerInvariant()
    if (Test-DhcpWholeAddress $needle) { return " $needle " }
    if ($needle -match '^[0-9a-f]{2}(?:[: ][0-9a-f]{0,2})+$' -or $needle -match '^[0-9a-f]{4}(?:\.[0-9a-f]{0,4})+$') { return ConvertTo-DhcpMacKey $needle }
    $needle
}

function Get-DhcpRailView {
    # The rail as it's drawn, from the groups (Merge-DhcpServerScope's), the servers to read, the scope chosen's key, the
    # search's text and the servers folded (Get-DhcpFolded). Only the groups added are drawn (the others are in Ajouter ou
    # retirer des serveurs…). A group has its Id, Label, Sub (its problem when it has one: Warn), Failed, Folded and its
    # Scopes: Key, Name, Prefix, Percent, Active, Selected. Shown says what's in sight: the scopes a search finds
    # (Test-DhcpFoundScope) and their server, or a server it finds (Test-DhcpFoundServer) with all its scopes; not the scopes
    # of a server folded. $Holding: the keys of the scopes that hold the text when it's a full address, when the caller has
    # them (Get-DhcpHolding's).
    param([object[]]$Groups = @(), [string[]]$Added = @(), [string]$Selected = '', [string]$Query = '', [string[]]$Folded = @(), $Holding)
    $text = "$Query".Trim()
    $drawn = @(Get-DhcpAddedGroup $Groups $Added)
    $whole = Test-DhcpWholeAddress $text
    if ($whole -and $null -eq $Holding) { $Holding = @(Get-DhcpHoldingScope @($drawn | ForEach-Object { $_.Scopes }) $text | ForEach-Object { Get-DhcpScopeKey $_ }) }
    foreach ($group in $drawn) {
        $all = -not $text -or (Test-DhcpFoundServer $group.Servers $text)
        $found = $all
        $closed = Test-DhcpFolded $group.Servers $Folded
        $keys = Get-DhcpGroupKey $group
        $flags = if (-not $all -and -not $whole) { Get-DhcpFoundFlag $group.Scopes $text }
        $at = -1
        $scopes = @(foreach ($scope in $group.Scopes) {
                    $at++
                    $key = $keys[$at]
                    $match = $all -or $(if ($whole) { $Holding -contains $key } else { $flags[$at] })
                    if ($match) { $found = $true }
                    [pscustomobject]@{
                        Key = $key; Name = $scope.Name; Prefix = $scope.Prefix; Percent = [int]$scope.Percent; Active = [bool]$scope.Active
                        Selected = $key -eq $Selected; Shown = $match -and -not $closed
                    }
                })
        [pscustomobject]@{
            Id = $group.Id; Label = $group.Label; Sub = $group.Sub; Warn = [bool]$group.Problem; Failed = @($group.Failed)
            Folded = $closed; Shown = $found; Scopes = $scopes
        }
    }
}

function Test-DhcpFolded([string[]]$Servers, [string[]]$Folded = @()) {
    # Whether a group is folded: one of its servers is, so that a pair stays so whichever of the two was read first.
    [bool]@($Servers | Where-Object { "$_" -in $Folded }).Count
}

function Get-DhcpFindText {
    # What's said under the search box, or nothing: that no server nor scope has the text ($Found: the rail shows one), once
    # they're all read ($Reading), and which servers couldn't be read ($Failed, their names), whose scopes aren't known.
    param([string]$Query, [bool]$Found, [bool]$Reading, [string[]]$Failed = @())
    if (-not $Query) { return '' }
    $names = @($Failed | Where-Object { $_ })
    $said = @(
        if (-not $Found) {
            if ($Reading) { Tr 'Lecture des serveurs…' }
            elseif (Test-DhcpWholeAddress $Query) { ((Tr 'Aucune étendue des serveurs ajoutés ne contient {0}') -f $Query) + '.' }
            else { (Tr 'Aucune étendue ni aucun serveur ajouté ne contient « {0} ».') -f $Query }
        }
        if ($names.Count -eq 1) { (Tr '{0} n''a pas pu être lu.') -f $names[0] }
        elseif ($names.Count) { (Tr '{0} n''ont pas pu être lus.') -f (Join-DhcpName $names) }
    )
    $said -join ' '
}

function Get-DhcpFindFilterText {
    # What the button under the search box says, or nothing when there's no button. The rail's search reads no lease: a text it
    # finds nowhere ($Found) may be a lease's name or MAC in the scope shown, which the button looks for there. Not for a
    # full address, whose note says that no scope holds it; not while a server is still to come ($Reading), as it may be
    # found there; nor without rows to look in ($Scope, the scope shown, and $Rows, how many its read gave the grid shown).
    # The scope's name and the text are cut short here only: the filter gets the text whole.
    param([string]$Query, [bool]$Found, [bool]$Reading, $Scope, [int]$Rows)
    if (-not $Query -or $Found -or $Reading -or -not $Scope -or -not $Rows -or (Test-DhcpWholeAddress $Query)) { return '' }
    (Tr 'Filtrer {0} sur « {1} »') -f (Limit-DhcpText $Scope.Name 40), (Limit-DhcpText $Query 30)
}

function Get-DhcpNoFqdnText {
    # What the note under the rail and the one in Ajouter ou retirer des serveurs… say of AD's entries that aren't named by a DNS name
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

function Get-DhcpEmptyText {
    # Why the grid has no row, or why there's no map, in one line (or nothing when it has some). $State: Mode, Scope (the
    # scope chosen), Read (its read, or nothing when not read), Filtered (rows exist but the filter hides them), Added (servers
    # to read), and with no scope chosen: Reading (the list or a server added still to read), Failed (a server added couldn't
    # be read, which its block in the rail says). In Addresses, Map too: why a scope read has no map yet (Get-DhcpMapWhy's).
    param($State)
    $leases = $State.Mode -eq 'Leases'
    # No server added is said only once the list is in: before, there are none to add yet.
    if (-not $State.Added) {
        if ($State.Reading) { return Tr 'Lecture des serveurs…' }
        return Tr 'Aucun serveur ajouté : ajoutez-en un à gauche.'
    }
    if ($State.Filtered) { return Tr 'Rien ne correspond au filtre.' }
    # No scope chosen: the servers are still being read, or none of those read has a scope to show.
    if (-not $State.Scope) {
        if ($State.Reading) { return Tr 'Lecture des serveurs…' }
        if ($State.Failed) { return Tr 'Aucune étendue lisible : la raison est à gauche.' }
        return Tr 'Aucune étendue sur les serveurs ajoutés.'
    }
    if (-not $State.Read) { return Tr 'Lecture de l''étendue…' }
    if ($State.Read.Problem) { return (Tr 'Étendue illisible : {0}') -f $State.Read.Problem }
    if (-not $State.Scope.Active) { return Tr 'Étendue inactive : elle ne donne pas d''adresses.' }
    if ($State.Mode -eq 'Addresses') {
        if ($State.Map -eq 'TooLarge') { return Tr 'Étendue trop grande pour la carte.' }
        if ($State.Map -eq 'Unreadable') { return (Tr 'Étendue illisible : {0}') -f (Tr 'réponse illisible du serveur') }
        # Its exclusions aren't in yet.
        return Tr 'Lecture de l''étendue…'
    }
    if ($leases) { Tr 'Aucun bail dans cette étendue.' } else { Tr 'Aucune réservation dans cette étendue.' }
}

# ---- What's read: the queue's reads and their answers. ----

function Get-DhcpPageActive {
    # The page hashtable of the grid shown: the leases' or the reservations'. In Addresses, the leases', whose hidden grid
    # keeps its rows and filter.
    $page = $script:DhcpPage
    if ($page.Mode -eq 'Reservations') { $page.Reservations } else { $page.Leases }
}

function Get-DhcpPageSelection {
    # What the actions act on, as Get-PageSelection gives it: the rows selected in the grid shown or, in Addresses, the
    # square chosen, as its lease or reservation row, or as an address alone when it has none (a free one is copied like
    # any other, and has no computer to open).
    $page = $script:DhcpPage
    if ($page.Mode -ne 'Addresses') {
        $rows = Get-PageSelection (Get-DhcpPageActive)
        return , $rows
    }
    $item = Get-DhcpMapItem $page.MapAt
    if (-not $item) { return , @() }
    if ($item.Row) { return , @($item.Row) }
    , @([pscustomobject]@{ IPAddress = $item.Address; Name = ''; MAC = ''; LookupName = '' })
}

function Get-DhcpFailedList([string]$Problem) {
    # A list of servers that couldn't be read, as Get-DhcpServerList says it.
    [pscustomobject]@{ Servers = @(); Problem = $Problem; ReadAt = [datetime]::Now }
}

function Start-DhcpLoad {
    # The first read, and Tout actualiser's second part: whether DHCP can be read here at all (the module), the servers added
    # (kept in parametres.json, read once: after that the page's choice is the one, even when saving it failed, so a server
    # just removed isn't asked again by Tout actualiser), then AD's list of servers, read once for the session (the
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
    # The list of servers came in, failed or ran out of time: kept for the session (the card reads it too), unless Tout actualiser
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
    # No server to come back to the rail.
    if ($List.Problem -or -not $page.Servers.Count) { $page.RailSpare = $null }
    Update-DhcpGroup
    Update-DhcpWork
    Update-DhcpView
}

function Request-DhcpServer([string]$Name, [switch]$Front) {
    $page = $script:DhcpPage
    $item = @{ Key = "server|$($Name.ToLowerInvariant())"; Kind = 'Server'; Target = $Name; Why = 'Server'; Epoch = $page.Epoch }
    $null = Add-DhcpQueueItem $page.Queue $item -Front:$Front
}

function Request-DhcpScope($Scope, [string]$Why, [switch]$Front, [switch]$Figures) {
    # A scope's leases and reservations, asked of the server the rail's scope names (the partner is asked only if that one
    # fails: Complete-DhcpRead). -Figures: its statistics too.
    $page = $script:DhcpPage
    $item = @{
        Key = "scope|$(Get-DhcpScopeKey $Scope)"; Kind = 'Scope'; Target = $Scope.Server; Why = $Why; Epoch = $page.Epoch
        Server = $Scope.Server; ScopeId = $Scope.ScopeId; ScopeName = $Scope.Name; Partner = $Scope.Partner; Figures = [bool]$Figures
    }
    $null = Add-DhcpQueueItem $page.Queue $item -Front:$Front
}

function Request-DhcpExclusion($Scope) {
    # What the scope shown excludes from its range, which only the map needs: asked in Adresses, once the scope's own read is
    # in without a problem, for a scope that's on, and once until it's forgotten (F5, Tout actualiser): a failed read is kept
    # too, so it isn't asked again and again. At the front of the line, as the user waits for the map, of the server that
    # gave the scope's rows, as the two of a failover may not have the same exclusions. If it fails, the other one is asked,
    # unless it already failed to give the rows (the read then has a From). Those of the scopes shown before that still wait
    # are taken out of the lines: scopes gone through while a server is busy make one read of it, not one each, and none once
    # Adresses is left ($Scope: $null).
    $page = $script:DhcpPage
    $asked = $Scope -and $page.Mode -eq 'Addresses' -and $page.Shown -and $Scope.Active
    $key = if ($asked) { "exclusion|$(Get-DhcpScopeKey $Scope)" } else { '' }
    Remove-DhcpQueueItem $page.Queue 'Exclusion' $key
    if (-not $asked) { return }
    $read = Get-DhcpScopeRead $Scope
    if (-not $read -or $read.Problem -or (Get-DhcpScopeExclusion $Scope)) { return }
    $gave = [bool]$read.PSObject.Properties['From']
    $from = if ($gave) { $read.From } else { $read.Server }
    $other = if ($from -eq $Scope.Server) { $Scope.Partner } elseif ($gave) { '' } else { $Scope.Server }
    $item = @{
        Key = $key; Kind = 'Exclusion'; Target = $from; Why = 'Map'; Epoch = $page.Epoch
        Server = $Scope.Server; ScopeId = $Scope.ScopeId; Partner = $other
    }
    $null = Add-DhcpQueueItem $page.Queue $item -Front
}

function Request-DhcpOption($Scope) {
    # The gateway and DNS servers of the scope shown, only when they were asked for (Show-DhcpOption), once its own read is in
    # without a problem, and once until they're forgotten (F5, Tout actualiser). Of the server that gave the scope's rows,
    # then of its failover partner, as its exclusions are (Request-DhcpExclusion). Those of a scope left that still wait are
    # taken out of the lines ($Scope: $null for none).
    $page = $script:DhcpPage
    $key = if ($Scope) { Get-DhcpScopeKey $Scope } else { '' }
    $asked = $key -and $page.Shown -and $page.OptionAsked.Contains($key)
    Remove-DhcpQueueItem $page.Queue 'Option' $(if ($asked) { "option|$key" } else { '' })
    if (-not $asked) { return }
    $read = Get-DhcpScopeRead $Scope
    if (-not $read -or $read.Problem -or (Get-DhcpScopeOption $Scope)) { return }
    $gave = [bool]$read.PSObject.Properties['From']
    $from = if ($gave) { $read.From } else { $read.Server }
    $other = if ($from -eq $Scope.Server) { $Scope.Partner } elseif ($gave) { '' } else { $Scope.Server }
    $item = @{
        Key = "option|$key"; Kind = 'Option'; Target = $from; Why = 'Option'; Epoch = $page.Epoch
        Server = $Scope.Server; ScopeId = $Scope.ScopeId; Partner = $other
    }
    $null = Add-DhcpQueueItem $page.Queue $item -Front
}

function Update-DhcpWork {
    # What's still to read, from what's known: the servers added and not read, the scopes Tout actualiser read before, the scope
    # chosen (with its exclusions, in Adresses, and its gateway and DNS once asked for) and the address answered. Called after anything that changes it, when the tab
    # is shown: a tab that isn't asks nothing new, though what's queued goes on.
    $page = $script:DhcpPage
    if ($page.Shown -and -not $page.ModuleProblem -and -not $page.ListProblem -and -not $page.ListReading) {
        foreach ($server in Get-DhcpAddedServer $page.Servers $page.Added) {
            if (-not (Get-DhcpServerCache $server.Name)) { Request-DhcpServer $server.Name }
        }
        $scopes = (Get-DhcpScopeIndex).Scopes
        # In the rail's order, which the index keeps and the plan doesn't.
        if ($page.Plan.Count) {
            foreach ($key in $scopes.Keys) {
                if (-not $page.Plan.ContainsKey($key)) { continue }
                $page.Plan.Remove($key)
                if (-not (Get-DhcpScopeRead $scopes[$key])) { Request-DhcpScope $scopes[$key] 'Plan' }
            }
        }
        $shown = Get-DhcpSelectedScope
        # Scopes gone through while a server is busy: those left before their turn came aren't read for nothing. One chosen
        # again is asked again.
        Remove-DhcpQueueItem $page.Queue 'Scope' "scope|$($page.Selected)" -Why 'Select'
        if ($shown -and -not (Get-DhcpScopeRead $shown)) {
            Stop-DhcpLeftScope $shown
            Request-DhcpScope $shown 'Select' -Front
            $shown = $null
        }
        $unreadAnswer = $scopes["$($page.AnswerScope)"]
        if ($unreadAnswer) {
            $cached = Get-DhcpScopeRead $unreadAnswer
            if ($cached -and -not (Test-DhcpAnswerOld $cached)) { $unreadAnswer = $null }
        }
        Request-DhcpExclusion $shown
        Request-DhcpOption $shown
        # Last: at the front of its line, it goes before the scope's own read.
        Request-DhcpFind $unreadAnswer
    }
    Invoke-DhcpQueue
}

function Stop-DhcpLeftScope($Shown) {
    # The scope shown waits for the server it's read from ($Shown), which still reads the one the user left: that read is
    # asked to stop, once, rather than waited for. Its server is asked nothing more until it has ended (Complete-DhcpRead),
    # which a call that can't be stopped does in its own time. As for those taken out of the line, not one Tout actualiser or
    # F5 wants, nor one handed to the failover partner, whose first server was already asked.
    $page = $script:DhcpPage
    $running = (Get-DhcpQueueSlot $page.Queue $Shown.Server).Running
    if (-not $running -or $running.Kind -ne 'Scope' -or $running.Why -ne 'Select' -or $running.Epoch -ne $page.Epoch) { return }
    $key = $running.Key -replace '^scope\|', ''
    if ($key -eq (Get-DhcpScopeKey $Shown) -or $running['Left'] -or $running['FirstServer'] -or $page.Refreshing.ContainsKey($key)) { return }
    $running.Left = $true
    Stop-BackgroundRead $running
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
    # An F5 whose read is no longer wanted won't end: its server was removed while it waited, or its answer couldn't be
    # handled. Kept, the scope's Actualiser would stay off.
    foreach ($key in @($page.Refreshing.Keys)) { if (-not $page.Queue.Wanted.Contains("scope|$key")) { $page.Refreshing.Remove($key) } }
    if ($page.ViewAgain) { $page.ViewAgain = $false; Update-DhcpView }
}

function Start-DhcpItemRead($Item) {
    # One read, on the DHCP runspaces, limited in time (a server that doesn't answer is a failed read, not a wait). What's
    # asked for the scope shown or the address answered goes before the servers and Tout actualiser's scopes when they come in
    # together: its rows don't wait for the rail.
    $common = @{ Functions = (Get-DhcpReadFunction); Variables = (Get-DhcpReadVariable); Pool = (Get-DhcpReadPool); Context = $Item
                 First = $Item.Kind -ne 'Server' -and $Item.Why -ne 'Plan'
                 OnDone = { param($context, $result, $problem, $timedOut) Complete-DhcpRead $context $result $problem $timedOut } }
    if ($Item.Kind -eq 'Server') {
        Start-BackgroundRead -Command 'Read-DhcpServer' -Arguments @($Item.Target) -Timeout (Get-DhcpTimeout Server) @common
    }
    elseif ($Item.Kind -eq 'Find') {
        Start-BackgroundRead -Command 'Find-DhcpLease' -Arguments @($Item.Target, $Item.Address) -Timeout (Get-DhcpTimeout Find) @common
    }
    elseif ($Item.Kind -eq 'Exclusion') {
        # One call that lists a few ranges: the same limit as for one address.
        Start-BackgroundRead -Command 'Read-DhcpExclusion' -Arguments @($Item.Target, $Item.ScopeId) -Timeout (Get-DhcpTimeout Find) @common
    }
    elseif ($Item.Kind -eq 'Option') {
        # Two calls at most, each for a few values.
        Start-BackgroundRead -Command 'Read-DhcpOption' -Arguments @($Item.Target, $Item.ScopeId) -Timeout (Get-DhcpTimeout Find) @common
    }
    else {
        Start-BackgroundRead -Command 'Read-DhcpScope' -Arguments @($Item.Target, $Item.ScopeId, $Item.ScopeName, [bool]$Item['Figures']) -Timeout (Get-DhcpTimeout Scope) @common
    }
}

function Resolve-DhcpFailover($Item, $Read) {
    # What becomes of a read of a scope, of its exclusions, of its options or of an address ($Read, failed or not) when its scope is in
    # failover. One the server couldn't give is asked of the partner: $Item goes to the partner's line, still wanted, and
    # nothing is returned. Else the read to keep, with both servers' reasons when both failed.
    $page = $script:DhcpPage
    # The partner has the same scope: asked at the front of its line, as the read isn't done yet. Not one that
    # isn't to be read (removed, or not added yet while the two aren't known as a pair): it's never asked. Nor one
    # AD doesn't authorize, which the failover may name by an address: the reads go only to the servers AD lists, by
    # their DNS names, which Kerberos can vouch for. Nor one whose own read failed: asking a server that is down would
    # make the user wait for the read's time limit.
    $listed = @($page.Servers | Where-Object { "$($_.Name)" -eq $Item.Partner }).Count -gt 0
    $partnerDown = $false
    if ($Item.Partner) { $partnerRead = Get-DhcpServerCache $Item.Partner; $partnerDown = [bool]($partnerRead -and $partnerRead.Problem) }
    if ($Read.Problem -and $Item.Partner -and $Item.Target -ne $Item.Partner -and $listed -and -not $partnerDown -and (Test-DhcpAdded $Item.Partner $page.Added)) {
        $next = @{} + $Item
        $next.Target = $Item.Partner
        $next.Partner = ''
        # Which one failed first and why, for the line that says it can't be read if the partner fails too.
        $next.FirstServer = $Item.Target
        $next.FirstProblem = $Read.Problem
        # Left while its first server was asked, whose call couldn't be stopped: the partner's read is a new one.
        $next.Remove('Left')
        (Get-DhcpQueueSlot $page.Queue $next.Target).Pending.Insert(0, $next)
        return
    }
    # Both servers of a pair failed: each says why, unless it's the same reason.
    if ($Read.Problem -and $Item['FirstProblem'] -and $Item.FirstProblem -ne $Read.Problem) {
        $first = (Tr '{0} : {1}') -f (Get-DhcpDistinctName $Item.FirstServer $page.Servers), $Item.FirstProblem
        $second = (Tr '{0} : {1}') -f (Get-DhcpDistinctName $Item.Target $page.Servers), $Read.Problem
        $Read = $Read.PSObject.Copy()
        $Read.Problem = $first + (Tr ' ; ') + $second
    }
    $Read
}

function Complete-DhcpRead($Item, $Result, $Problem, [bool]$TimedOut) {
    # A server's, a scope's, its exclusions', its options' or an address's read came in. All but an address's are kept in
    # the cache, failed ones too, so that nothing asks again until Tout actualiser (or F5, for the scope shown); an address's
    # is the page's Find while it's still the one asked, else it's dropped, and never enters the cache. One that ran out of
    # time is a failed read with its reason. What the server couldn't give of a scope or an address is asked of its failover
    # partner before it's said to have failed (Resolve-DhcpFailover), and a scope's reads are kept under the server the rail
    # names, whichever answered. A read from before the last Tout actualiser is dropped: its cache is gone. It only frees its
    # server in the new queue (Invoke-DhcpRefresh kept it busy there), without forgetting the same read wanted again since.
    # Whatever goes wrong while the answer is handled, the item's server is freed (the finally), or its queue would wait for
    # it forever.
    $page = $script:DhcpPage
    if ($Item.Epoch -ne $page.Epoch) {
        Complete-DhcpQueueItem $page.Queue $Item -KeepWanted
        Invoke-DhcpQueue
        return
    }
    if ($Item['Left'] -and $Item['ReadStopped']) {
        # A scope left whose read was stopped (Stop-DhcpLeftScope): nothing was learnt of it, so nothing is kept or said. It's
        # read again when it's chosen again, which it may be by now, and for F5 pressed on it meanwhile, with its figures. One
        # that failed or came in all the same goes on below, as any read.
        Complete-DhcpQueueItem $page.Queue $Item
        $again = $page.Refreshing[($Item.Key -replace '^scope\|', '')]
        if ($again) { Request-DhcpScope $again 'Refresh' -Front -Figures }
        Update-DhcpWork
        # The rail's foot says which servers are still read.
        Update-DhcpViewSoon $Item
        return
    }
    $keepWanted = $false
    $handled = $false
    $figures = $false
    # The server didn't answer at all: the reason, for what it was to be asked next.
    $silent = ''
    try {
        $limit = if ($Item.Kind -in 'Exclusion', 'Option') { 'Find' } else { $Item.Kind }
        $why = if ($TimedOut) { Get-DhcpTimeoutReason (Get-DhcpTimeout $limit) } else { ConvertTo-FrenchError "$Problem" }
        if ($Item.Kind -eq 'Server') {
            $read = if ($Result -and $Result.PSObject.Properties['Scopes']) { $Result } else { New-DhcpServerRead $Item.Target $why }
            Set-DhcpServerCache $read
        }
        else {
            $read = if ($Item.Kind -eq 'Find') {
                if ($Result -and $Result.PSObject.Properties['Lease']) { $Result }
                else { [pscustomobject]@{ Server = $Item.Target; Address = $Item.Address; Lease = $null; Reservation = $null; Problem = $why; ReadAt = [datetime]::Now } }
            }
            elseif ($Item.Kind -eq 'Exclusion') {
                if ($Result -and $Result.PSObject.Properties['Exclusions']) { $Result }
                else { [pscustomobject]@{ Server = $Item.Target; ScopeId = $Item.ScopeId; Exclusions = @(); Problem = $why; ReadAt = [datetime]::Now } }
            }
            elseif ($Item.Kind -eq 'Option') {
                if ($Result -and $Result.PSObject.Properties['Gateway']) { $Result }
                else { [pscustomobject]@{ Server = $Item.Target; ScopeId = $Item.ScopeId; Gateway = @(); Dns = @(); Problem = $why; ReadAt = [datetime]::Now } }
            }
            elseif ($Result -and $Result.PSObject.Properties['Leases']) { $Result }
            else { New-DhcpScopeRead $Item.Target $Item.ScopeId $why }
            if ($TimedOut -or $read.Problem -eq (Tr 'le serveur ne répond pas')) { $silent = $read.Problem }
            $read = Resolve-DhcpFailover $Item $read
            if (-not $read) { $keepWanted = $true }
            elseif ($Item.Kind -eq 'Find') {
                if ($Item.Key -eq (Get-DhcpFindKey)) {
                    $page.Find = [pscustomobject]@{ Key = $Item.Key; Server = $read.Server; Lease = $read.Lease; Reservation = $read.Reservation; Problem = $read.Problem; ReadAt = $read.ReadAt }
                }
            }
            elseif ($Item.Kind -in 'Exclusion', 'Option') {
                # Under the server the scope is listed from, where the page looks for them.
                if ($Item.Server -ne $read.Server) {
                    $read = $read.PSObject.Copy()
                    $read.Server = $Item.Server
                }
                if ($Item.Kind -eq 'Option') { Set-DhcpOptionCache $read } else { Set-DhcpExclusionCache $read }
            }
            else {
                # Under the server the scope is listed from, even when its partner gave the rows; From says which one did, for
                # the count's « lu il y a 5 min sur DHCP-02 ».
                if ($Item.Server -ne $read.Server) {
                    $from = $read.Server
                    $read = $read.PSObject.Copy()
                    $read.Server = $Item.Server
                    Add-Member -InputObject $read -NotePropertyName From -NotePropertyValue $from -Force
                }
                Set-DhcpScopeCache $read
                # The scope's rows say more than an address's answer, which would come back if F5 then failed.
                if (-not $read.Problem -and $page.Find -and $page.Find.Key.StartsWith("find|$($Item.Key -replace '^scope\|')|", [System.StringComparison]::OrdinalIgnoreCase)) { $page.Find = $null }
                # Read with the scope's figures (F5): the rail's rows take them, on the server and on its failover partner,
                # which the rail may list the scope from. After the partner gave the answer, it's the server asked (Target).
                if ($read.Figures) {
                    foreach ($name in @($Item.Server, $Item.Target, $Item.Partner) | Where-Object { $_ }) { Set-DhcpScopeFigure $name $Item.ScopeId $read.Figures }
                    $figures = $true
                }
            }
        }
        # When the read came in, for the timing's tooltip (Get-DhcpTimingServer): by the read's key, so that a scope Tout
        # actualiser reads again in the background isn't one the scope shown waited for. A scope handed to the failover partner
        # isn't in yet.
        if ($page.Timing -and -not $page.Timing.Done -and -not $keepWanted) { $page.Timing.Arrived[$Item.Key] = Get-DhcpTimingElapsed $page.Timing }
        $handled = $true
    }
    finally {
        Complete-DhcpQueueItem $page.Queue $Item -KeepWanted:$keepWanted
        # The answer wasn't handled: the next read of the server still starts.
        if (-not $handled) { try { Invoke-DhcpQueue } catch { Write-Verbose "DHCP queue: $($_.Exception.Message)" } }
    }
    $page.ReadVersion++
    if ($Item.Kind -eq 'Server') {
        # Servers that answered together change the rail once. Meanwhile, this one's next read starts.
        if (Add-BackgroundTurnEnd 'DhcpServer' ${function:Update-DhcpAnswered}) { Invoke-DhcpQueue }
        else { Update-DhcpAnswered }
        return
    }
    if ($Item.Kind -in 'Exclusion', 'Option') {
        # The map waits for the exclusions, and the card may say its address is excluded; the user waits for the options:
        # drawn at once.
        Invoke-DhcpQueue
        Update-DhcpView
        return
    }
    if ($Item.Kind -eq 'Find') {
        # A server that didn't answer isn't asked for the scope's rows next, which would take as long again: that read, if it
        # waits, has failed too, and goes to the partner behind the address's.
        $waiting = if ($silent) { @((Get-DhcpQueueSlot $page.Queue $Item.Target).Pending | Where-Object { $_.Key -eq "scope|$($Item.ScopeKey)" }) | Select-Object -First 1 }
        if ($waiting) { $null = (Get-DhcpQueueSlot $page.Queue $Item.Target).Pending.Remove($waiting) }
        try { Invoke-DhcpQueue }
        finally { if ($waiting) { Complete-DhcpRead $waiting $null $silent $false } }
        # The rows on show aren't what the server has now: read again, so that the address's is there to select.
        if (-not $keepWanted -and (Test-DhcpAnswerChanged)) {
            $page.SelectTried = @()
            Invoke-DhcpScopeRefresh
        }
        # An answer the user waits for is drawn at once.
        Update-DhcpView
        return
    }
    # F5 waits for this scope (the partner isn't done with it yet when it was just asked). A read already under way when it
    # was pressed brings no figures: the same read is made once more, with them, of the server that answered (not of the one
    # that just failed before its partner did). One that failed is said as it is: nothing more is asked.
    $key = $Item.Key -replace '^scope\|', ''
    $refreshed = $false
    if (-not $keepWanted -and $page.Refreshing.ContainsKey($key)) {
        if ($Item['Figures'] -or $read.Problem) { $page.Refreshing.Remove($key); $refreshed = $true }
        else {
            $again = @{} + $Item
            $again.Why = 'Refresh'
            $again.Figures = $true
            $null = Add-DhcpQueueItem $page.Queue $again -Front
        }
    }
    # A scope's read changes no group, unless it brought the scope's figures, and gives nothing more to read: only the
    # server's next read starts. Update-DhcpWork would look at every scope again for nothing, at each scope's arrival, and so
    # would a redraw for each: 300 scopes kept the window busy 13 seconds. ReadVersion, raised above, is what makes the view
    # work out its rows again.
    if ($figures) { Update-DhcpGroup }
    # F5 reads the exclusions of its scope again too, once its rows are in, and its gateway and DNS if they were asked for;
    # the map shown asks for those it still lacks.
    if ($refreshed) {
        foreach ($name in @($Item.Server, $Item.Target, $Item.Partner) | Where-Object { $_ }) {
            Clear-DhcpExclusionCache $name $Item.ScopeId
            Clear-DhcpOptionCache $name $Item.ScopeId
        }
    }
    if (-not $keepWanted -and $key -eq $page.Selected) { Request-DhcpOption (Get-DhcpSelectedScope) }
    if (-not $keepWanted -and $key -eq $page.Selected -and $page.Mode -eq 'Addresses') { Request-DhcpExclusion (Get-DhcpSelectedScope) }
    Invoke-DhcpQueue
    Update-DhcpViewSoon $Item
}

function Update-DhcpAnswered {
    # What a server's answer, or that of several, changes: the groups are made from the servers' reads
    # (Merge-DhcpServerScope), and their scopes may be ones to read.
    Update-DhcpGroup
    Update-DhcpWork
    Update-DhcpView
}

# ---- What's shown. ----

function Update-DhcpGroup {
    # The rail's groups from what was read (every server of AD's list that's in the cache, added or not, so that a pair
    # read once and removed is one entry of Ajouter ou retirer des serveurs…), the servers to read (Added: those added, or every one on
    # a small site, and the failover partner of a server added, as the pair is one entry), and the scope chosen: the one that
    # holds the address searched, when it comes in with a server just read, else the same if it's still there, else (once
    # everything is read that could have it, or a second after another could be shown) the first scope of the first group added.
    $page = $script:DhcpPage
    $reads = @(foreach ($server in $page.Servers) { $read = Get-DhcpServerCache $server.Name; if ($read) { $read } })
    $groups = @(Merge-DhcpServerScope $reads $page.Servers $page.Merged)
    $added = @(Resolve-DhcpAdded $page.Servers $page.Saved)
    # A server not added is never read, so Merge-DhcpServerScope makes no group for it: it gets one of its own, for Ajouter
    # des serveurs… (a pair of failover that isn't known to be one is two entries until one of them is read).
    # Sets, not Test-DhcpAdded for each server: it goes over every name added (Get-DhcpAddedServer).
    $known = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($group in $groups) { foreach ($name in $group.Servers) { $null = $known.Add("$name") } }
    $asked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($name in $added) { $null = $asked.Add("$name".Trim().TrimEnd('.')) }
    $extra = foreach ($server in $page.Servers) {
        if ($known.Contains("$($server.Name)") -or $asked.Contains("$($server.Name)".Trim().TrimEnd('.')) -or (Get-DhcpServerCache $server.Name)) { continue }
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
    # An address answered whose scope is gone once everything that could have it is read: its card closes.
    if ($page.Answer -and -not (Get-DhcpScopeIndex).Scopes.Contains("$($page.AnswerScope)") -and -not (Test-DhcpReadPending)) { Clear-DhcpAnswer }
    if ((Set-DhcpAddressScope) -or (Get-DhcpSelectedScope)) { return }
    # Tout actualiser reads the servers again: the scope that was chosen is kept while the server it's in hasn't answered. And with
    # an address searched, none is chosen, and read for nothing, while the one that holds it may still come.
    $unread = @(Get-DhcpAddedServer $page.Servers $page.Added | Where-Object { -not (Get-DhcpServerCache $_.Name) }).Count
    if (($page.Selected -or (Test-DhcpWholeAddress $page.Query)) -and ($page.ListReading -or $unread)) { return }
    $page.Selected = Get-DhcpDefaultScope
    # Another server's scope could be shown: the one waited for has a second more, not the 21 it takes when it's down.
    if (-not $page.Selected -and $page.ScopeTimer -and -not $page.ScopeTimer.IsEnabled -and (Get-DhcpDefaultScope -NoWait)) { $page.ScopeTimer.Start() }
}

function Select-DhcpScopeLate {
    # The timer's tick: the scope chosen without the servers that haven't answered yet. Not when one was chosen meanwhile, nor
    # while the scope of an address searched may still come; and once one is, a server that answers later never changes it
    # (Update-DhcpGroup).
    $page = $script:DhcpPage
    $page.ScopeTimer.Stop()
    if ($page.Selected -or (Test-DhcpWholeAddress $page.Query)) { return }
    $page.Selected = Get-DhcpDefaultScope -NoWait
    if (-not $page.Selected) { return }
    $page.ReadVersion++
    Update-DhcpWork
    Update-DhcpView
}

function Get-DhcpDefaultScope([switch]$NoWait) {
    # The scope chosen when none is: the first of the first group added that has any and isn't folded, as the groups are in
    # order (by the name of their first server); of the first folded when they all are. A server not read yet that sorts
    # before that group's may make an earlier group, so nothing is chosen until it has answered (or failed): the one to
    # come last doesn't hold back the others. -NoWait: nor does any, as if those not read had failed.
    $page = $script:DhcpPage
    $folded = @($script:Appearance.FoldedDhcpServers)
    $groups = @(Get-DhcpAddedGroup $page.Groups $page.Added | Where-Object { @($_.Scopes).Count })
    $unread = @(if (-not $NoWait) { Get-DhcpAddedServer $page.Servers $page.Added | Where-Object { -not (Get-DhcpServerCache $_.Name) -and -not (Test-DhcpFolded $_.Name $folded) } })
    $group = $groups | Where-Object { -not (Test-DhcpFolded $_.Servers $folded) } | Select-Object -First 1
    if (-not $group) {
        if ($unread.Count -or -not $groups.Count) { return $null }
        $group = $groups[0]
    }
    $first = [string]$group.Servers[0]
    if (@($unread | Where-Object { [string]::Compare($_.Name, $first, [System.StringComparison]::CurrentCultureIgnoreCase) -lt 0 }).Count) { return $null }
    Get-DhcpScopeKey @($group.Scopes)[0]
}

function Get-DhcpScopeIndex {
    # The scopes of the servers added by key (Scopes: an ordered dictionary, in the rail's order), so that one is found without
    # going over a thousand. Kept while Groups and Added are the very lists it was made from: a read or a change of the servers
    # makes new ones (Update-DhcpGroup). List: their rows alone. Holding: Get-DhcpHolding's, which goes with it.
    $page = $script:DhcpPage
    $index = $page.ScopeIndex
    if ($index -and [object]::ReferenceEquals($index.Groups, $page.Groups) -and [object]::ReferenceEquals($index.Added, $page.Added)) { return $index }
    $scopes = [ordered]@{}
    foreach ($group in Get-DhcpAddedGroup $page.Groups $page.Added) {
        $keys = Get-DhcpGroupKey $group
        $at = 0
        foreach ($scope in $group.Scopes) {
            $key = $keys[$at++]
            # The first of two with one key.
            if (-not $scopes.Contains($key)) { $scopes[$key] = $scope }
        }
    }
    $page.ScopeIndex = @{ Groups = $page.Groups; Added = $page.Added; Scopes = $scopes; List = [object[]]@($scopes.Values); Holding = $null }
    $page.ScopeIndex
}

function Get-DhcpHolding([string]$Address) {
    # Which scopes of the servers added hold an address: Scopes, their rows in the rail's order, and Keys. Worked out once for
    # an address, which a search asks for three times (the scope to show, the rail, the card), and again with new groups.
    $index = Get-DhcpScopeIndex
    if (-not $index.Holding -or $index.Holding.Address -cne $Address) {
        $holding = @(Get-DhcpHoldingScope $index.List $Address)
        $index.Holding = [pscustomobject]@{ Address = $Address; Scopes = $holding; Keys = @($holding | ForEach-Object { Get-DhcpScopeKey $_ }) }
    }
    $index.Holding
}

function Get-DhcpSelectedScope {
    # The scope row the rail has chosen, or nothing.
    $scope = (Get-DhcpScopeIndex).Scopes["$($script:DhcpPage.Selected)"]
    if ($scope) { $scope }
}

function Set-DhcpAddressScope {
    # A full address searched shows the scope that holds it, once for the search: the first, unless the one shown holds it too
    # (two servers can share a subnet: one whose rows, already read, have the address goes first), and the address is
    # answered there, its row to be selected. Nothing until such a scope is known: it's looked for again as each server comes in (Update-DhcpGroup). The filter goes, whether another scope shows
    # or not: it could hide that row. With Voir dans DHCP, what's asked for is the address's lease: the scope is the one of
    # the server that has it (LeaseAt), waited for while that server isn't read. Whether it was found now: what's still to
    # read is then worked out again (Update-DhcpWork), which asks for the address.
    $page = $script:DhcpPage
    if ($page.FoundFor -ceq $page.Query -or -not (Test-DhcpWholeAddress $page.Query)) { return $false }
    $scopes = @((Get-DhcpHolding $page.Query.Trim()).Scopes)
    $lease = $page.LeaseOf -ceq $page.Query
    if ($lease -and $page.LeaseAt) {
        $there = @($scopes | Where-Object { $_.Server -eq $page.LeaseAt -or $_.Partner -eq $page.LeaseAt })
        if ($there.Count) { $scopes = $there }
        elseif ((Test-DhcpAdded $page.LeaseAt $page.Added) -and -not (Get-DhcpServerCache $page.LeaseAt)) { return $false }
    }
    if (-not $scopes.Count) { return $false }
    $page.FoundFor = $page.Query
    $address = $page.Query.Trim()
    if ($scopes.Count -gt 1) {
        $have = @($scopes | Where-Object { $read = Get-DhcpScopeRead $_; $read -and -not $read.Problem -and (Get-DhcpAnswerState $address $_ $read $null).Row })
        if ($have.Count) { $scopes = $have }
    }
    $keys = @($scopes | ForEach-Object { Get-DhcpScopeKey $_ })
    if ($page.Selected -notin $keys) { $page.Selected = $keys[0] }
    if ($lease) { $page.LeaseOf = '' }
    Set-DhcpAnswer $address $page.Selected
    Clear-DhcpFilter
    $true
}

function Clear-DhcpFilter {
    # The filter emptied and its rows let through at once, without the pause a long list gets while it's typed in
    # (FilterTimer): the row of an address answered is looked for among them right after.
    $page = $script:DhcpPage
    $filter = $page.Root.FindName('dhcp_filter')
    if (-not $filter.Text -and -not $page.FilterTimer.IsEnabled) { return }
    $filter.Clear()
    $page.FilterTimer.Stop()
    Update-PageFilter (Get-DhcpPageActive)
}

function Set-DhcpGridSelected($Grid, $Row) {
    # That row selected, alone, and in view.
    $Grid.UnselectAll()
    $Grid.SelectedItem = $Row
    $Grid.ScrollIntoView($Row)
}

function Get-DhcpGridRow($Grid, [string]$Address) {
    # The row of an address among those a grid shows, or nothing.
    foreach ($row in $Grid.Items) { if ($row.IPAddress -eq $Address) { return $row } }
}

function Update-DhcpView {
    # Draws the page again from what's known: the message when DHCP can't be read at all, else the rail, the title and
    # figures, the grid and the bar. Does nothing before the page is built, so what's read is kept for when it is. -Choice:
    # only the scope chosen changed, for the rail (Update-DhcpRail).
    param([switch]$Choice)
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
    Start-DhcpTiming
    Update-DhcpRail -Choice:$Choice
    Set-DhcpNoFqdnNote $root.FindName('dhcp_nofqdn') $page.NoFqdn
    Update-DhcpGrid
    Update-DhcpAnswer
    # After the card, which takes its height from the grid's.
    Select-DhcpAnswerRow
    Update-DhcpFooter
    # Taken once it's drawn: a page that takes long to draw leaves the window that long before the next.
    $page.ViewTimer.Stop()
    $page.ViewAt = [System.Diagnostics.Stopwatch]::GetTimestamp()
}

function Update-DhcpViewSoon($Item) {
    # The page drawn again after a scope's read ($Item): at once when it's the last one, or the scope shown, else at most
    # four times a second. The rail alone goes over every scope, so with many for Tout actualiser to read again, a redraw for each
    # would leave the window no time for anything else. What came meanwhile is drawn by the timer.
    $page = $script:DhcpPage
    if (-not $page.Root) { return }
    $shown = $Item.Key -eq "scope|$($page.Selected)"
    $left = 250 - [System.Diagnostics.Stopwatch]::GetElapsedTime([long]$page.ViewAt).TotalMilliseconds
    if ($shown -or $left -le 0 -or -not @(Get-DhcpQueueBusy $page.Queue).Count) { Update-DhcpView; return }
    if ($page.ViewTimer.IsEnabled) { return }
    $page.ViewTimer.Interval = [timespan]::FromMilliseconds([Math]::Max(10, $left))
    $page.ViewTimer.Start()
}

function Update-DhcpViewLate {
    # The timer's tick: the page with what has been read since it was last drawn.
    $script:DhcpPage.ViewTimer.Stop()
    Update-DhcpView
}

function Get-DhcpRailStructure {
    # What decides whether a group's block of the rail is built again, one key per group in the rail's order: what it says
    # (Label, Sub, whether it's a problem, its Failed lines) and which scopes, in which order, with their names and prefixes.
    # The scope chosen, percents, a fold and what a search hides aren't in it: they're updated in the buttons that exist
    # (Update-DhcpGroupBlock, Update-DhcpScopeItem). Per group: a server's read changes its own group only, and only its block is built again.
    param([object[]]$View = @())
    foreach ($group in $View) {
        $scopes = [string[]]@(foreach ($scope in $group.Scopes) { "$($scope.Key)|$($scope.Name)|$($scope.Prefix)" })
        ConvertTo-Json -Compress -InputObject @($group.Id, $group.Label, $group.Sub, [bool]$group.Warn, [string[]]@($group.Failed), $scopes)
    }
}

function Get-DhcpRailFocus($Panel) {
    # Which server or scope of the rail has the keyboard, as what finds it again after the rail is built anew: its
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
    # The server or scope Get-DhcpRailFocus described, in the rail as it is now: the one with the same AutomationId, else,
    # when it's gone (its server was removed, so its scopes are), the first of the block now in its place, or of the nearest
    # before it that has one (one a search hides has none). -Same: that one or none.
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
    # After Tout actualiser, the keys given back to what had them in the rail (RailFocus), once it's there again. The servers come
    # back one at a time: while some are still read, only that one gets them, not the first to come back, which Espace
    # would fold. Once they're all read without it, what's in its place does. The keys that went somewhere else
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
    # What can take the keys in a block of the rail, in order: its server, which folds it, then its scopes' buttons. Not
    # what a search or a fold hides.
    if ($Block.Visibility -ne 'Visible') { return }
    $Block.Children[0].FindName('server_fold')
    foreach ($child in $Block.Children) { if ($child -is [System.Windows.Controls.Button] -and $child.Visibility -eq 'Visible') { $child } }
}

function Update-DhcpFindNote([object[]]$View = @()) {
    # What's under the search box: the line (Get-DhcpFindText), from the rail as it's drawn, and the button that looks for the
    # text in the scope shown (Get-DhcpFindFilterText). Both are worked out at each redraw of the rail, which every change of
    # the search, of the scope chosen and every read brings. A server that couldn't be read is named when the search hides
    # it: in sight, its block says why.
    $page = $script:DhcpPage
    $hidden = @($View | Where-Object { $_.Warn -and -not $_.Shown } | ForEach-Object { $_.Id })
    $failed = @($page.Groups | Where-Object { $_.Id -in $hidden } | ForEach-Object { $_.Servers } | ForEach-Object { Get-DhcpDistinctName $_ $script:DhcpPage.Servers })
    $found = [bool]@($View | Where-Object { $_.Shown }).Count
    $reading = Test-DhcpReadPending
    $text = Get-DhcpFindText $page.Query $found $reading $failed
    $note = $page.Root.FindName('dhcp_find_note')
    $note.Text = $text
    $note.Visibility = ConvertTo-Visibility ([bool]$text)
    $model = Get-DhcpViewRow
    $offer = Get-DhcpFindFilterText $page.Query $found $reading $model.Scope $model.Rows.Count
    $page.Root.FindName('dhcp_find_filter_text').Text = $offer
    $page.Root.FindName('dhcp_find_filter').Visibility = ConvertTo-Visibility ([bool]$offer)
}

function Get-DhcpRailKnown($Drawn) {
    # The groups the rail shows as they were last drawn ($Drawn: RailDrawn), each with its view, without those whose header says
    # something else now. A dictionary by the group itself: one whose servers were read again is another (Update-DhcpGroup).
    $known = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    if (-not $Drawn) { return , $known }
    foreach ($group in $Drawn.Known.Keys) {
        $view = $Drawn.Known[$group]
        if ($view.Label -cne $group.Label -or $view.Sub -cne $group.Sub -or $view.Warn -ne [bool]$group.Problem) { continue }
        if ((@($view.Failed) -join "`n") -cne (@($group.Failed) -join "`n")) { continue }
        $known[$group] = $view
    }
    , $known
}

function Update-DhcpRailView {
    # A group of the rail as it was last drawn ($View, Get-DhcpRailView's, and $Drawn, RailDrawn), whose reads are the same, brought
    # up to what that would give now: the scope chosen, the search's text, trimmed, and whether it's folded. Changed in
    # place; gives back its scopes that changed, whose buttons are the only ones to update.
    param($View, $Group, $Drawn, [string]$Selected, [string]$Text, [bool]$Folded, $Holding)
    $keys = Get-DhcpGroupKey $Group
    if ($Text -ceq $Drawn.Text -and $Folded -eq $View.Folded) {
        # The search and the fold are the same: only the scope chosen can have changed.
        if ($Selected -ceq $Drawn.Selected) { return }
        foreach ($key in $Drawn.Selected, $Selected) {
            for ($at = [Array]::IndexOf($keys, $key); $at -ge 0; $at = [Array]::IndexOf($keys, $key, $at + 1)) {
                $View.Scopes[$at].Selected = $key -ceq $Selected
                $View.Scopes[$at]
            }
        }
        return
    }
    $all = -not $Text -or (Test-DhcpFoundServer $Group.Servers $Text)
    $whole = Test-DhcpWholeAddress $Text
    $flags = if (-not $all -and -not $whole) { Get-DhcpFoundFlag $Group.Scopes $Text }
    $found = $all
    $at = -1
    foreach ($scope in $View.Scopes) {
        $at++
        $match = $all -or $(if ($whole) { $Holding -contains $keys[$at] } else { $flags[$at] })
        if ($match) { $found = $true }
        $shown = $match -and -not $Folded
        $chosen = $keys[$at] -ceq $Selected
        if ($scope.Shown -eq $shown -and $scope.Selected -eq $chosen) { continue }
        $scope.Shown = $shown
        $scope.Selected = $chosen
        $scope
    }
    $View.Folded = $Folded
    $View.Shown = $found
}

function Get-DhcpRailLook {
    # What the rail's look is made from besides its groups: the language, the theme's colors, the font and the density.
    $root = $script:DhcpPage.Root
    (Get-TextCulture).Name
    foreach ($name in 'R.Surface', 'R.Text', 'R.Accent', 'R.FontFamily', 'R.FontWeight', 'R.FontWeightStrong', 'R.ItemPadding') { $root.TryFindResource($name) }
}

function Test-DhcpRailLook([object[]]$Look) {
    # Whether the rail's look (Get-DhcpRailLook) is still $Look. A theme applied again counts as another: its colors are new.
    $now = @(Get-DhcpRailLook)
    if ($now.Count -ne $Look.Count) { return $false }
    for ($i = 0; $i -lt $now.Count; $i++) { if (-not [object]::Equals($now[$i], $Look[$i])) { return $false } }
    $true
}

function Get-DhcpRailSpare {
    # The rail's blocks, for Tout actualiser, which empties it: Blocks, by their group's Id, each with the buttons it's found by, and
    # the Look they have. A thousand buttons take the window a third of a second to make, and most servers give the same
    # scopes again. With those of the Tout actualiser before that are still to come back, if any.
    $page = $script:DhcpPage
    $blocks = @{}
    if ($page.RailSpare -and (Test-DhcpRailLook $page.RailSpare.Look)) { $blocks += $page.RailSpare.Blocks }
    foreach ($id in $page.RailBlocks.Keys) { $blocks[$id] = @{ Kept = $page.RailBlocks[$id]; Items = $page.RailItems; State = $page.RailState } }
    @{ Look = @(Get-DhcpRailLook); Blocks = $blocks }
}

function Restore-DhcpRailBlock([string]$Id, [string]$Key) {
    # A group's block from before Tout actualiser, as RailBlocks has it and its buttons with it, when it's of the same structure
    # ($Key); nothing otherwise. Its place in RailSpare is freed either way.
    $page = $script:DhcpPage
    $spare = if ($page.RailSpare) { $page.RailSpare.Blocks[$Id] }
    if (-not $spare) { return }
    $page.RailSpare.Blocks.Remove($Id)
    if ($spare.Kept.Key -cne $Key) { return }
    foreach ($scope in $spare.Kept.Scopes) {
        $page.RailItems[$scope] = $spare.Items[$scope]
        $page.RailState[$scope] = $spare.State[$scope]
    }
    $spare.Kept
}

function Update-DhcpRail {
    # The rail: a group's block built again when its structure changed (its server added, read or failed, a scope more), the
    # others kept, and the buttons kept updated in place, hidden or shown again by a search. Each text searched and each
    # server's read would otherwise build the whole rail again (2.3 s at 1,000 scopes). Building a block anew destroys the
    # server or scope that has the keys: the one that took its place gets them (a server's read arriving, Tout actualiser). RailKey '' builds every block anew.
    # -Choice: a scope was clicked. When nothing else changed since the rail was drawn, only the button that was chosen and the
    # one that is now are updated, not worked out for every scope.
    param([switch]$Choice)
    $page = $script:DhcpPage
    $folded = @(Get-DhcpFolded)
    $drawn = $page.RailDrawn
    if ($Choice -and $page.RailKey -and $drawn -and [object]::ReferenceEquals($drawn.Groups, $page.Groups) -and [object]::ReferenceEquals($drawn.Added, $page.Added) -and
        $drawn.Query -ceq $page.Query -and $drawn.Folded -ceq ($folded -join '|')) {
        foreach ($group in $drawn.View) {
            foreach ($scope in $group.Scopes) {
                if ($scope.Selected -eq ($scope.Key -eq $page.Selected)) { continue }
                $scope.Selected = -not $scope.Selected
                Update-DhcpScopeItem $page.RailItems[$scope.Key] $scope
            }
        }
        $drawn.Selected = [string]$page.Selected
        Restore-DhcpRailFocus $page.Root.FindName('dhcp_rail')
        Update-DhcpFindNote $drawn.View
        return
    }
    # Put back once the rail is drawn whole.
    $page.RailDrawn = $null
    Set-DhcpRailHeld $false
    # Every block anew, or another look: those from before Tout actualiser aren't used.
    if ($page.RailSpare -and (-not $page.RailKey -or -not (Test-DhcpRailLook $page.RailSpare.Look))) { $page.RailSpare = $null }
    $page.ScopeWords = Get-DhcpScopeWord
    $holding = $null
    if (Test-DhcpWholeAddress $page.Query) { $holding = (Get-DhcpHolding $page.Query.Trim()).Keys }
    # A group drawn already whose reads are the same isn't worked out again, only what changed in it: its scopes to update
    # are in $changed, by the group's Id. The others are new: all of theirs are.
    $selected = [string]$page.Selected
    $text = "$($page.Query)".Trim()
    $groups = @(Get-DhcpAddedGroup $page.Groups $page.Added)
    $known = Get-DhcpRailKnown $(if ($page.RailKey) { $drawn })
    $new = @($groups | Where-Object { -not $known.ContainsKey($_) })
    $made = @(Get-DhcpRailView $new $page.Added $selected $text $folded $holding)
    $changed = @{}
    $views = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    for ($i = 0; $i -lt $new.Count; $i++) {
        $views[$new[$i]] = $made[$i]
        $changed[[string]$made[$i].Id] = $made[$i].Scopes
    }
    foreach ($group in $groups) {
        if ($views.ContainsKey($group)) { continue }
        $views[$group] = $known[$group]
        $closed = Test-DhcpFolded $group.Servers $folded
        $changed[[string]$group.Id] = @(Update-DhcpRailView $known[$group] $group $drawn $selected $text $closed $holding)
    }
    $view = @(foreach ($group in $groups) { $views[$group] })
    # Not on a small site, where every server is read (nor before AD's list is in: there are none yet).
    $page.Root.FindName('dhcp_servers').Visibility = ConvertTo-Visibility (-not (Test-DhcpSmallSite $page.Servers))
    $keys = [string[]]@(foreach ($group in $groups) {
            if ($known.ContainsKey($group)) { $page.RailBlocks[[string]$group.Id].Key } else { Get-DhcpRailStructure @($views[$group]) }
        })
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
        for ($i = 0; $i -lt $view.Count; $i++) {
            $group = $view[$i]
            $kept = $old[$order[$i]]
            if (-not $kept) { $kept = Restore-DhcpRailBlock $order[$i] $keys[$i] }
            if ($kept -and $kept.Key -ceq $keys[$i]) {
                $blocks[$order[$i]] = $kept
                Update-DhcpGroupBlock $kept.Block $group
                # Kept: its buttons say what changed since (the search, the scope chosen), as they would without a rebuild.
                foreach ($scope in $changed[$order[$i]]) { Update-DhcpScopeItem $page.RailItems[$scope.Key] $scope }
                continue
            }
            $blocks[$order[$i]] = @{ Key = $keys[$i]; Block = (New-DhcpGroupBlock $group); Scopes = [string[]]@($group.Scopes | ForEach-Object { $_.Key }) }
            Update-DhcpGroupBlock $blocks[$order[$i]].Block $group
        }
        # The blocks that went or changed come out, and the new ones go in at their place. The others aren't touched: taken off
        # and put back, their buttons would lose the keys and be laid out again, a thousand of them at each server that comes in.
        $keep = [System.Collections.Generic.HashSet[object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
        foreach ($id in $order) { $null = $keep.Add($blocks[$id].Block) }
        for ($i = $panel.Children.Count - 1; $i -ge 0; $i--) { if (-not $keep.Contains($panel.Children[$i])) { $panel.Children.RemoveAt($i) } }
        for ($i = 0; $i -lt $order.Count; $i++) {
            $block = $blocks[$order[$i]].Block
            if ($i -lt $panel.Children.Count -and [object]::ReferenceEquals($panel.Children[$i], $block)) { continue }
            # One kept that isn't at its place: the order changed.
            if ($block.Parent) { $panel.Children.Remove($block) }
            $panel.Children.Insert($i, $block)
        }
        $page.RailKey = $structure
        $page.RailBlocks = $blocks
        $page.RailOrder = $order
        if ($focus -and $panel.Children.Count) {
            $element = Find-DhcpRailElement $panel $focus
            if ($element -and -not $element.IsKeyboardFocused) { $null = $element.Focus() }
        }
        # Emptied by Tout actualiser: kept for when the servers are back (Restore-DhcpRailFocus, below).
        elseif ($focus) { $page.RailFocus = $focus }
    }
    else {
        foreach ($group in $view) {
            Update-DhcpGroupBlock $page.RailBlocks[[string]$group.Id].Block $group
            foreach ($scope in $changed[[string]$group.Id]) { Update-DhcpScopeItem $page.RailItems[$scope.Key] $scope }
        }
    }
    $page.RailDrawn = @{
        View = $view; Groups = $page.Groups; Added = $page.Added; Query = $page.Query; Folded = $folded -join '|'
        Known = $views; Text = $text; Selected = $selected
    }
    # Every server has answered: what didn't come back won't.
    if ($page.RailSpare -and -not (Test-DhcpReadPending)) { $page.RailSpare = $null }
    Restore-DhcpRailFocus $page.Root.FindName('dhcp_rail')
    Update-DhcpFindNote $view
}

function New-DhcpGroupBlock($Group) {
    # A server's (or a failover pair's) block of the rail: its header (its name and what's said under it, its icon and its
    # edge amber when that's a problem), which folds its scopes, the servers that couldn't be read, and its scopes. What
    # changes without the structure (Update-DhcpGroupBlock) isn't set here.
    $block = [System.Windows.Controls.StackPanel]::new()
    $block.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
    $header = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:DhcpServerXaml))
    $fold = $header.FindName('server_fold')
    $fold.Style = $script:DhcpPage.Root.FindResource('Dhcp.Server')
    $fold.CommandParameter = $Group.Id
    $header.FindName('server_label').Text = $Group.Label
    $sub = $header.FindName('server_sub')
    $sub.Text = $Group.Sub
    $sub.Visibility = ConvertTo-Visibility ([bool]$Group.Sub)
    $header.FindName('server_icon').SetResourceReference([System.Windows.Documents.TextElement]::ForegroundProperty, $(if ($Group.Warn) { 'R.WarnText' } else { 'R.AccentText' }))
    if ($Group.Warn) { $fold.SetResourceReference([System.Windows.Controls.Control]::BorderBrushProperty, 'R.WarnBorder') }
    # With no scope, there's nothing to fold: it still takes the keys, for a screen reader to say why.
    if (-not @($Group.Scopes).Count) {
        $header.FindName('server_chevron').Visibility = 'Hidden'
        $fold.ToolTip = $null
        $fold.Cursor = [System.Windows.Input.Cursors]::Arrow
    }
    # What a screen reader says of it: its name (set at once: the XAML's waits for the window), whether it's folded (the
    # button's own state), then what's under the name (its domain, « basculement », or what went wrong), with the servers
    # that couldn't be read.
    [System.Windows.Automation.AutomationProperties]::SetAutomationId($fold, "dhcp_server_$($Group.Label -replace '[^\p{L}\p{N}]+', '_')")
    [System.Windows.Automation.AutomationProperties]::SetName($fold, $Group.Label)
    [System.Windows.Automation.AutomationProperties]::SetHelpText($fold, ((@($Group.Sub) + @($Group.Failed) | Where-Object { $_ }) -join ', '))
    $fold.Add_Click({ param($button) Switch-DhcpFold ([string]$button.CommandParameter) })
    # A block built again while its scopes are scrolled: its new header takes the old one's place once it's laid out.
    $header.Add_SizeChanged({ Update-DhcpRailPin })
    $null = $block.Children.Add($header)
    foreach ($line in $Group.Failed) {
        $note = [System.Windows.Controls.TextBlock]::new()
        $note.Text = $line
        $note.FontSize = 12
        $note.TextWrapping = 'Wrap'
        $note.Margin = [System.Windows.Thickness]::new(22, 0, 0, 3)
        $note.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Muted')
        $null = $block.Children.Add($note)
    }
    foreach ($scope in $Group.Scopes) { $null = $block.Children.Add((New-DhcpScopeItem $scope $Group.Label)) }
    $block
}

function Update-DhcpGroupBlock($Block, $Group) {
    # What a server's block shows that can change while its place in the rail doesn't: whether a search leaves it in sight,
    # and its fold (its scopes' buttons are hidden by Update-DhcpScopeItem).
    $Block.Visibility = ConvertTo-Visibility $Group.Shown
    $header = $Block.Children[0]
    $header.FindName('server_fold').IsChecked = -not $Group.Folded
    $header.FindName('server_chevron').RenderTransform.Angle = if ($Group.Folded) { -90 } else { 0 }
}

function Get-DhcpFolded {
    # The servers folded in the rail (DNS names, lower case): those kept in apparence.json, or, with a search, those folded
    # since it started. A search opens them all, as what it finds may be in one, and they're folded again once it ends.
    if ($script:DhcpPage.Query) { @($script:DhcpPage.SearchFolded) } else { @($script:Appearance.FoldedDhcpServers) }
}

function Switch-DhcpFold([string]$GroupId) {
    # A server's header: folds its scopes, or unfolds them, and keeps it for the next time (not during a search). It's still
    # read: only its scopes are out of sight, and the scope shown on the right stays.
    $page = $script:DhcpPage
    $group = $page.Groups | Where-Object { $_.Id -eq $GroupId } | Select-Object -First 1
    if (-not $group) { return }
    if (@($group.Scopes).Count) {
        $names = @($group.Servers | ForEach-Object { "$_".ToLowerInvariant() })
        $folded = @(Get-DhcpFolded)
        $after = @($folded | Where-Object { $_ -notin $names })
        if (-not (Test-DhcpFolded $names $folded)) { $after += $names }
        if ($page.Query) { $page.SearchFolded = $after }
        else {
            $script:Appearance.FoldedDhcpServers = $after
            Save-Appearance
        }
    }
    # Folded while it was held at the top, its scopes are gone from above: the rail goes back to it.
    $block = $page.RailBlocks[$GroupId].Block
    $held = [object]::ReferenceEquals($page.RailPinned, $block.Children[0])
    $top = [System.Windows.Media.VisualTreeHelper]::GetOffset($block).Y
    # Drawn even with nothing to fold: the click changed the button's own state.
    Update-DhcpRail
    if ($held) { $page.Root.FindName('dhcp_rail_scroll').ScrollToVerticalOffset($top) }
}

function Update-DhcpRailPin {
    # The server whose scopes are scrolled stays named at the top of the rail: its header follows the scroll inside its block,
    # whose end pushes it out as the next server comes. The header itself is moved, not a copy: it still folds, and a
    # screen reader has it once. The other headers are where they're laid out.
    $page = $script:DhcpPage
    $offset = $page.Root.FindName('dhcp_rail_scroll').VerticalOffset
    $pinned = $null
    $shift = 0.0
    if ($offset -gt 0) {
        foreach ($block in $page.Root.FindName('dhcp_rail').Children) {
            # One a search hides still has the place it had.
            if ($block.Visibility -ne 'Visible') { continue }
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
    }
    if ($pinned) { $pinned.RenderTransform = [System.Windows.Media.TranslateTransform]::new(0, $shift) }
    $page.RailPinned = $pinned
}

function Get-DhcpRailNext($Panel, $Element, [int]$Step) {
    # The server or scope after $Element in the rail's order ($Step 1), or before it (-1); none past its ends.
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
    # would go to that header, which Espace folds, instead of the scope before.
    if ($e.Key -notin 'Up', 'Down' -or (Get-DhcpKeyModifier) -ne [System.Windows.Input.ModifierKeys]::None) { return }
    $next = Get-DhcpRailNext $Panel $e.OriginalSource $(if ($e.Key -eq 'Down') { 1 } else { -1 })
    if (-not $next) { return }
    $null = $next.Focus()
    $e.Handled = $true
}

function Invoke-DhcpRailClick($e) {
    # A click in the rail, by the mouse, the keys or a screen reader: the scope's, when it's one's button. One handler for
    # them all, not one each. A server's header, which isn't a Button but a ToggleButton, has its own (New-DhcpGroupBlock).
    if ($e.OriginalSource -is [System.Windows.Controls.Button]) { Select-DhcpScope ([string]$e.OriginalSource.CommandParameter) }
}

function Show-DhcpRailScope($Panel, $e) {
    # A scope asked into view (the arrows, the one chosen once a search ends): with its server's header above it, which would
    # otherwise cover it.
    $item = $e.TargetObject
    # Not the request made here, nor a server's: its header is already in sight, or is where it's laid out.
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
    # A scope of the rail, a button: its name and « 84 % », then its prefix and a bar as full as it is (in red from 90 %);
    # muted, with « inactive » for the percent and no bar, when it's off; hidden when a search doesn't find it. What changes
    # without the structure (Update-DhcpScopeItem) is set there; this gives the button what doesn't, and keeps it by key. Its
    # click is the rail's (Invoke-DhcpRailClick).
    $item = $script:DhcpPage.ScopeTemplate.LoadContent()
    $item.Style = $script:DhcpPage.Root.FindResource('Dhcp.Scope')
    $item.CommandParameter = $Scope.Key
    $id = ("$GroupLabel $($Scope.Key)" -replace '[^\p{L}\p{N}.]+', '_')
    [System.Windows.Automation.AutomationProperties]::SetAutomationId($item, "dhcp_scope_$id")
    # Two servers can each have a « Wi-Fi »: a screen reader says whose this one is, after its name.
    [System.Windows.Automation.AutomationProperties]::SetHelpText($item, $GroupLabel)
    $item.FindName('scope_name').Text = $Scope.Name
    $item.FindName('scope_prefix').Text = $Scope.Prefix
    $script:DhcpPage.RailItems[$Scope.Key] = $item
    Update-DhcpScopeItem $item $Scope
    $item
}

function Get-DhcpScopeWord {
    # The words of a scope button's speech, in this run's language: worked out once for a redraw of the rail (Update-DhcpRail
    # keeps them in ScopeWords), not by each of a thousand buttons.
    @{ Full = Tr 'remplie à {0} %'; Off = Tr 'inactive'; Chosen = Tr 'choisie' }
}

function Get-DhcpScopeSpeech($Scope, [hashtable]$Words) {
    # What a screen reader says of a scope's button: its name and prefix (two scopes can have the same name), then what the
    # button shows and can't read out: how full it is or « inactive », and whether it's the one chosen. $Words:
    # Get-DhcpScopeWord's, when the caller has them.
    if (-not $Words) { $Words = Get-DhcpScopeWord }
    $state = if ($Scope.Active) { $Words.Full -f $Scope.Percent } else { $Words.Off }
    $text = "$($Scope.Name), $($Scope.Prefix), $state"
    if ($Scope.Selected) { $text += ', ' + $Words.Chosen }
    $text
}

function Update-DhcpScopeItem($Item, $Scope) {
    # What a scope's button shows that can change while its place in the rail doesn't: whether a search leaves it in sight,
    # chosen or not, the percent and its bar, « inactive », and what a screen reader says of it. Done only when it differs
    # from what it showed. What hides it is apart: a search that hides a thousand scopes changes nothing else of them, and
    # one hidden is kept up to date for when it shows again.
    $page = $script:DhcpPage
    $visibility = if ($Scope.Shown) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    if ($Item.Visibility -ne $visibility) { $Item.Visibility = $visibility }
    $state = "$($Scope.Selected)|$($Scope.Percent)|$($Scope.Active)"
    if ($page.RailState[$Scope.Key] -ceq $state) { return }
    $page.RailState[$Scope.Key] = $state
    if ($Scope.Selected) { $Item.SetResourceReference([System.Windows.Controls.Control]::BackgroundProperty, 'R.Selection') }
    else { $Item.ClearValue([System.Windows.Controls.Control]::BackgroundProperty) }
    $words = $page.ScopeWords
    if (-not $words) { $words = Get-DhcpScopeWord }
    [System.Windows.Automation.AutomationProperties]::SetName($Item, (Get-DhcpScopeSpeech $Scope $words))
    $full = $Scope.Percent -ge $script:DhcpFullPercent
    $count = $Item.FindName('scope_count')
    $count.Text = if ($Scope.Active) { (Tr '{0} %') -f $Scope.Percent } else { Tr 'inactive' }
    $count.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $(if (-not $Scope.Active) { 'R.Faint' } elseif ($full) { 'R.DangerText' } else { 'R.Muted' }))
    $percent = if ($Scope.Active) { $Scope.Percent } else { 0 }
    $Item.FindName('scope_fill').Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, $percent), 'Star')
    $Item.FindName('scope_rest').Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, 100 - $percent), 'Star')
    $Item.FindName('scope_bar').SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $(if ($full) { 'R.DangerText' } else { 'R.Accent' }))
    $Item.FindName('scope_track').Visibility = ConvertTo-Visibility $Scope.Active
    if ($Scope.Active) { $Item.ClearValue([System.Windows.Controls.Control]::ForegroundProperty) }
    else { $Item.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, 'R.Faint') }
}

function Get-DhcpViewRow {
    # What the grid shows for the mode: the scope's leases or reservations once read. Also the figures the title, the count and
    # the empty grid are made from (Scope, Read). Kept until something read or chosen changes (ReadVersion, which every change
    # of groups raises).
    $page = $script:DhcpPage
    $modelKey = "$($page.Mode)|$($page.Selected)|$($page.ReadVersion)"
    if ($page.ModelKey -eq $modelKey) { return $page.Model }
    $scope = Get-DhcpSelectedScope
    $read = if ($scope) { Get-DhcpScopeRead $scope }
    $rows = if ($read -and -not $read.Problem) { if ($page.Mode -eq 'Reservations') { $read.Reservations } else { $read.Leases } } else { @() }
    $page.Model = [pscustomobject]@{ Rows = @($rows); Scope = $scope; Read = $read }
    $page.ModelKey = $modelKey
    $page.Model
}

function Get-DhcpOptionText($Read) {
    # A scope's gateway and DNS servers in one line, or why they couldn't be read.
    if ($Read.Problem) { return (Tr 'Passerelle et DNS non lus : {0}') -f $Read.Problem }
    $gateway = if (@($Read.Gateway).Count) { $Read.Gateway -join ', ' } else { Tr 'aucune' }
    $dns = if (@($Read.Dns).Count) { $Read.Dns -join ', ' } else { Tr 'aucun' }
    (Tr 'Passerelle : {0} · DNS : {1}') -f $gateway, $dns
}

function Update-DhcpOption($Scope, $Read) {
    # The line under the scope's subtitle ($Scope, and $Read, its read): its gateway and DNS servers once a row was selected,
    # empty until then. A screen reader is told what was read, or why it wasn't, not « lecture… ».
    $said = ''
    $option = $null
    if ($Scope -and $Read -and -not $Read.Problem) {
        $option = Get-DhcpScopeOption $Scope
        if ($option) { $said = Get-DhcpOptionText $option }
        elseif ($script:DhcpPage.OptionAsked.Contains((Get-DhcpScopeKey $Scope))) { $said = Tr 'Passerelle et DNS : lecture…' }
    }
    $line = $script:DhcpPage.Root.FindName('dhcp_options')
    $line.Visibility = ConvertTo-Visibility ([bool]$Scope)
    if ($line.Text -cne $said) {
        $line.Text = $said
        $line.ToolTip = if ($said) { $said }
        if ($option -and $script:DhcpPage.Shown) { Send-DhcpAnswerEvent $line }
    }
}

function Show-DhcpOption([string]$Address) {
    # A lease, a reservation or a square was selected ($Address, its address): the gateway and DNS servers of the scope shown
    # are asked for, once for all its rows, then read again with it. Not for a row of the scope just left, still in the grid.
    $page = $script:DhcpPage
    $scope = Get-DhcpSelectedScope
    if (-not $scope -or $page.OptionAsked.Contains((Get-DhcpScopeKey $scope)) -or -not (Test-DhcpInScope $scope $Address)) { return }
    $null = $page.OptionAsked.Add((Get-DhcpScopeKey $scope))
    Request-DhcpOption $scope
    Invoke-DhcpQueue
    Update-DhcpOption $scope (Get-DhcpScopeRead $scope)
}

function Update-DhcpGrid {
    # The title, the figures, the toggle and the rows. The rows are replaced only when they changed (the mode, the scope, its
    # read): a read of another scope changes nothing here.
    $page = $script:DhcpPage
    $root = $page.Root
    $model = Get-DhcpViewRow
    $title = $root.FindName('dhcp_title')
    $subtitle = $root.FindName('dhcp_subtitle')
    if ($model.Scope) {
        $scope = $model.Scope
        $title.Text = $scope.Name
        $servers = if ($scope.Partner) { "$(Get-DhcpDistinctName $scope.Server $script:DhcpPage.Servers) ⇄ $(Get-DhcpDistinctName $scope.Partner $script:DhcpPage.Servers)" } else { Get-DhcpDistinctName $scope.Server $script:DhcpPage.Servers }
        # The description last, as it's the longest and the least needed: a narrow window trims it first.
        $description = "$($scope.Description)".Trim()
        $subtitle.Text = @($scope.Prefix, $scope.Range, ((Tr 'bail : {0}') -f $scope.DurationText), $servers, $description | Where-Object { $_ }) -join ' · '
        # The failover's state as the server the scope is listed from gave it when it was last read, unless it's Normal.
        # First: a narrow window trims the end of the line.
        $read = Get-DhcpServerCache $scope.Server
        $relation = if ($read) { @($read.Failover | Where-Object { $scope.ScopeId -in $_.ScopeIds }) | Select-Object -First 1 }
        $state = if ($relation) { Get-DhcpFailoverText $relation.State }
        if ($state) { $subtitle.Text = ((Tr 'basculement : {0}') -f $state) + ' · ' + $subtitle.Text }
    }
    else {
        $title.Text = 'DHCP'
        $subtitle.Text = ''
    }
    # Trimmed in a narrow window: the whole text is in the tooltip.
    $subtitle.ToolTip = if ($subtitle.Text) { $subtitle.Text }
    Update-DhcpOption $model.Scope $model.Read
    # How full the scope is: its figures and its bar, which a scope that's off, or without statistics, doesn't have.
    $usage = if ($model.Scope -and $model.Scope.Active) { Get-DhcpUsage $model.Scope }
    $shown = $usage -and $usage.Total -gt 0
    $root.FindName('dhcp_usage').Visibility = ConvertTo-Visibility ([bool]$shown)
    $root.FindName('dhcp_usage_bar').Visibility = ConvertTo-Visibility ([bool]$shown)
    if ($shown) {
        $root.FindName('dhcp_usage_text').Text = $usage.Text
        $root.FindName('dhcp_usage_free').Text = $usage.FreeText
        $root.FindName('dhcp_usage_fill').Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, $usage.Share), 'Star')
        $root.FindName('dhcp_usage_rest').Width = [System.Windows.GridLength]::new([Math]::Max(0.0001, 1 - $usage.Share), 'Star')
        $root.FindName('dhcp_usage_color').SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $(if ($usage.Full) { 'R.DangerText' } else { 'R.Accent' }))
    }
    # Baux (N) and Réservations (N): N is what the scope holds, once read.
    $leasesCount = $null
    $reservationsCount = $null
    if ($model.Read -and -not $model.Read.Problem) { $leasesCount = @($model.Read.Leases).Count; $reservationsCount = @($model.Read.Reservations).Count }
    $root.FindName('dhcp_mode_leases').Content = if ($null -ne $leasesCount) { (Tr 'Baux ({0})') -f $leasesCount.ToString('N0', (Get-TextCulture)) } else { Tr 'Baux' }
    $root.FindName('dhcp_mode_reservations').Content = if ($null -ne $reservationsCount) { (Tr 'Réservations ({0})') -f $reservationsCount.ToString('N0', (Get-TextCulture)) } else { Tr 'Réservations' }
    $root.FindName('dhcp_refresh_scope').IsEnabled = [bool]$model.Scope -and -not $page.Refreshing.ContainsKey("$($page.Selected)")
    if (-not (Test-DhcpSameRow $model.Rows (Get-DhcpPageActive).Rows)) {
        $drawn = [System.Diagnostics.Stopwatch]::StartNew()
        # Leases kept since they were read, a minute ago or more, say when they end as of then.
        if ($page.Mode -eq 'Leases' -and $model.Read -and ([datetime]::Now - $model.Read.ReadAt).TotalMinutes -ge 1) { $null = Update-DhcpExpiry $model.Rows }
        Set-DhcpRow $model.Rows
        # The tooltip's Grille: the last redraw before the timing is done.
        if ($page.Timing -and -not $page.Timing.Done) { $page.Timing.Grid = $drawn.ElapsedMilliseconds }
    }
    # A square chosen is the scope's: another scope has none.
    if ($page.MapScope -cne "$($page.Selected)") {
        $page.MapScope = "$($page.Selected)"
        $page.MapAt = $null
        $page.MapBlock = $null
        $page.MapTile = $null
    }
    Update-DhcpMap
    Update-DhcpCount (Get-DhcpPageActive)
    Complete-DhcpTiming $model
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

# ---- How long a scope took to show. ----
# As a search's time on the other pages, « en 1 234 ms » after the count, with where the time went in its tooltip: from when
# the scope was chosen until its leases are shown. The servers' reads queue one behind another, so the server's line says when
# its last read came in, counted from the start, rather than how long its reads took: what the user waited for.

function New-DhcpTiming([string]$Key) {
    # Key: the scope timed (Get-DhcpScopeKey's), '' when it's not known yet. Arrived: when each read came in, by its queue
    # key, in ms from the start. Total and Grid: the time, and the last redraw's. Servers: the tooltip's lines once it's done
    # (Get-DhcpTimingServer).
    @{
        Key = $Key; Start = [System.Diagnostics.Stopwatch]::GetTimestamp(); Arrived = @{}; Done = $false
        Total = [long]0; Grid = [long]0; Servers = @()
    }
}

function Get-DhcpTimingElapsed($Timing) {
    # The ms since the timing started.
    [long][System.Diagnostics.Stopwatch]::GetElapsedTime([long]$Timing.Start).TotalMilliseconds
}

function Start-DhcpTiming {
    # A new timing when another scope is shown, or when the work starts again (-Again: Tout actualiser, a server added). One whose
    # Key isn't known yet (the servers aren't read, no scope is chosen) takes the first it's given: the time a scope takes to
    # show after the tab opens counts the servers' reads.
    param([switch]$Again)
    $page = $script:DhcpPage
    $key = "$($page.Selected)"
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
    # The timing ends once the rows it waited for are shown: the scope's read is in. Not while F5 reads it again: the read
    # shown then is the old one. Update-DhcpGrid calls it last, after the redraw.
    $page = $script:DhcpPage
    $timing = $page.Timing
    if (-not $timing -or $timing.Done -or -not $timing.Key -or -not $Model.Read -or $page.Refreshing.ContainsKey("$($page.Selected)")) { return }
    $timing.Done = $true
    $timing.Total = Get-DhcpTimingElapsed $timing
    $timing.Servers = @(Get-DhcpTimingServer $page.Groups $page.Added $Model.Read $page.Selected $timing.Arrived)
    Show-DhcpTiming
}

function Get-DhcpTimingServer {
    # The tooltip's line: the group of the scope shown ($Selected, its key), by its rail label. At: when the last of the reads
    # the timing waited for came in (the scope's, its servers'), in ms from the start; nothing when everything was already read
    # (« en mémoire »). Scopes: one. Leases and Reservations: the rows of its read ($Read). Failed: it couldn't be read.
    param([object[]]$Groups = @(), [string[]]$Added = @(), $Read, [string]$Selected = '', [hashtable]$Arrived = @{})
    foreach ($group in Get-DhcpAddedGroup $Groups $Added) {
        if ((Get-DhcpGroupKey $group) -notcontains $Selected) { continue }
        $reads = @("scope|$Selected") + @($group.Servers | ForEach-Object { "server|$("$_".ToLowerInvariant())" })
        $times = @(foreach ($key in $reads) { if ($Arrived.ContainsKey($key)) { [long]$Arrived[$key] } })
        [pscustomobject]@{
            Name = $group.Label; At = $(if ($times.Count) { [long]($times | Measure-Object -Maximum).Maximum } else { $null })
            Scopes = 1; Leases = @($Read.Leases).Count; Reservations = @($Read.Reservations).Count; Failed = [bool]$Read.Problem
        }
    }
}

function Get-DhcpTimingTable($Timing, [string]$Mode) {
    # The tooltip's table, as Get-SearchTimingTable makes the other pages' (New-SearchTimingTip draws both): each group's
    # time, scopes and rows (Baux or Réservations, the grid shown's), then the grid's time. Lines: the same as sentences,
    # for screen readers.
    $culture = Get-TextCulture
    $leases = $Mode -ne 'Reservations'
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
    $rowsName = if ($leases) { Tr 'Baux' } else { Tr 'Réservations' }
    [pscustomobject]@{ Columns = @('DHCP', (Tr 'Étendues'), $rowsName); Domains = $domains.ToArray(); Grid = "$grid ms"; Lines = $lines.ToArray() }
}

function Get-DhcpTimingText($Timing) {
    # What follows the count: « · en 1 234 ms », as an export's « · 17 lignes exportées » does.
    '· ' + ((Tr 'en {0} ms') -f ([long]$Timing.Total).ToString('N0', (Get-TextCulture)))
}

function Show-DhcpTiming {
    # The time after the count of the grid shown, with its table in the tooltip, once the timing is done.
    $page = $script:DhcpPage
    $timing = $page.Timing
    if (-not $page.Root -or -not $timing -or -not $timing.Done) { return }
    $time = $page.Root.FindName("$((Get-DhcpPageActive).Prefix)_time")
    $time.Text = Get-DhcpTimingText $timing
    Set-SearchTimingTip $time (Get-DhcpTimingTable $timing $page.Mode)
}

function Test-DhcpSameRow([object[]]$Rows, $Current) {
    # Whether the grid already has exactly these rows (the same objects, in the same order): a read that changes nothing of
    # what's shown then leaves the grid, its selection and its scroll alone. Done by .NET, which takes 3 ms for 56,000 rows
    # where a PowerShell loop took 280 ms.
    if ($Rows.Count -ne $Current.Count) { return $false }
    [System.Linq.Enumerable]::SequenceEqual([object[]]$Rows, [System.Collections.Generic.IEnumerable[object]]$Current, [System.Collections.Generic.ReferenceEqualityComparer]::Instance)
}

function Test-DhcpGridKeys($Grid) {
    # Whether a grid has the keys, which the tests can't give it.
    $Grid.IsKeyboardFocusWithin
}

function Set-DhcpRow([object[]]$Rows) {
    # Gives the grid shown its rows, all at once (Set-PageRow), with what the user had selected still selected and the grid
    # scrolled where it was, so a read doesn't throw the user back to the top. The rows come from Dhcp.ps1's
    # builders with their Text and their Late and Never, so nothing is made for each row here.
    # A scope read again (F5) gives new objects: a row selected whose object is gone is found again by its ScopeId and
    # IPAddress, and the keys, if the grid had them, go to the first of those. Only in the same scope: another server's scope
    # can have the same addresses, and nothing is selected there that the user didn't choose.
    $page = $script:DhcpPage
    $active = Get-DhcpPageActive
    $grid = $page.Root.FindName("$($active.Prefix)_grid")
    Clear-DhcpTime
    $selected = @($grid.SelectedItems | ForEach-Object { $_ })
    $offset = Get-DhcpGridScroll $grid
    $same = $page.RowScope[$active.Prefix] -eq "$($page.Selected)"
    $page.RowScope[$active.Prefix] = "$($page.Selected)"
    $hadKeys = Test-DhcpGridKeys $grid
    $first = $null
    Set-PageRow $active $Rows
    # Rows read a while ago have the texts of then: the clock's next call works them out, a long list's too.
    $page.ClockTurn = 0
    if ($selected.Count -and $selected.Count -le 200) {
        # By reference: the rows' own hash codes are all the same, and a set of 65,000 would hold the window for 12 seconds.
        $kept = [System.Collections.Generic.HashSet[object]]::new($Rows, [System.Collections.Generic.ReferenceEqualityComparer]::Instance)
        # The rows gone, by address: an address is once in a scope.
        $gone = @{}
        foreach ($row in $selected) {
            if ($kept.Contains($row)) { $null = $grid.SelectedItems.Add($row) }
            elseif ($same) { $gone[$row.IPAddress] = $row.ScopeId }
        }
        # Over the rows as the grid shows them: one the filter hides isn't selected, and the first is the topmost.
        if ($gone.Count) {
            foreach ($row in $grid.Items) {
                if ($gone[$row.IPAddress] -ne $row.ScopeId) { continue }
                $null = $grid.SelectedItems.Add($row)
                if (-not $first) { $first = $row }
            }
        }
    }
    if ($offset) { Set-DhcpGridScroll $grid $offset }
    if ($hadKeys -and $same) { Set-GridFocus $grid $first }
    Update-DhcpAction
}

function Find-DhcpVisual($Element, [type]$Type) {
    # The first element of a type inside a grid (its scroll viewer, the panel of its rows), found by walking its visual tree.
    if ($Element -is $Type) { return $Element }
    for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Element); $i++) {
        $found = Find-DhcpVisual ([System.Windows.Media.VisualTreeHelper]::GetChild($Element, $i)) $Type
        if ($found) { return $found }
    }
}

function Get-DhcpGridScroll($Grid) {
    # How far a grid is scrolled (its vertical offset), or 0 before it has drawn.
    $viewer = Find-DhcpVisual $Grid ([System.Windows.Controls.ScrollViewer])
    if ($viewer) { $viewer.VerticalOffset } else { 0 }
}

function Set-DhcpGridScroll($Grid, [double]$Offset) {
    $viewer = Find-DhcpVisual $Grid ([System.Windows.Controls.ScrollViewer])
    if ($viewer) { $viewer.ScrollToVerticalOffset($Offset) }
}

function Get-DhcpReadTip([datetime]$At) {
    # The tooltip of « lu il y a 5 min »: the date and the time it stands for.
    $culture = Get-TextCulture
    (Tr 'Lu le {0} à {1}') -f $At.ToString('d', $culture), $At.ToString('t', $culture)
}

function Update-DhcpCount($Page, [datetime]$Now = [datetime]::Now) {
    # The count under the grid and why the grid is empty, from the rows shown (after the filter box and the column filters):
    # « 17 baux · Postes · lu il y a 5 min sur DHCP-01 », its date and time in the tooltip. The map counts no rows: its
    # line starts at the scope's name, and what's said in its place is why there's none. Called by the page's own
    # (Update-PageFilter's Count), by Update-DhcpGrid and by the clock.
    $dhcp = $script:DhcpPage
    $root = $dhcp.Root
    if (-not $root -or -not [object]::ReferenceEquals($Page, (Get-DhcpPageActive))) { return }
    $shown = $Page.View.Count
    $total = $Page.Rows.Count
    $map = $dhcp.Mode -eq 'Addresses'
    $text = if ($map) { '' }
            elseif ($dhcp.Mode -eq 'Leases') { Format-DhcpCount $shown (Tr '1 bail') (Tr '{0} baux') }
            else { Format-DhcpCount $shown (Tr '1 réservation') (Tr '{0} réservations') }
    if (-not $map -and $shown -ne $total) { $text = (Tr '{0} sur {1}') -f $text, $total.ToString('N0', (Get-TextCulture)) }
    $model = Get-DhcpViewRow
    $tip = $null
    if ($model.Scope) {
        # A scope still being read, or that couldn't be, has no count: « 0 baux » would say it's empty.
        $known = $model.Read -and -not $model.Read.Problem
        $text = if ($known -and -not $map) { "$text · $($model.Scope.Name)" } else { $model.Scope.Name }
        if ($known) {
            # The server that gave the rows: the failover partner's when the first couldn't (Complete-DhcpRead's From).
            $from = if ($model.Read.PSObject.Properties['From']) { $model.Read.From } else { $model.Read.Server }
            $text += ' · ' + ((Tr 'lu {0} sur {1}') -f (Format-DhcpAge $model.Read.ReadAt $Now), (Get-DhcpDistinctName $from $script:DhcpPage.Servers))
            $tip = Get-DhcpReadTip $model.Read.ReadAt
        }
    }
    else { $text = '' }
    $count = $root.FindName('dhcp_count')
    $count.Text = $text
    $count.ToolTip = $tip
    $root.FindName('dhcp_export').IsEnabled = $shown -gt 0
    $drawn = if ($map) { Test-DhcpMapDrawn } else { [bool]$shown }
    $empty = $root.FindName('dhcp_empty')
    $empty.Visibility = ConvertTo-Visibility (-not $drawn)
    if (-not $drawn) {
        # The list, or a server added, still to come: no scope chosen yet is no scope at all only once they're in.
        $state = [pscustomobject]@{
            Mode = $dhcp.Mode; Scope = $model.Scope; Read = $model.Read; Filtered = -not $map -and $total -gt 0; Map = Get-DhcpMapWhy
            Added = @(Get-DhcpAddedServer $dhcp.Servers $dhcp.Added).Count -gt 0; Reading = Test-DhcpReadPending
            Failed = [bool]@(Get-DhcpAddedGroup $dhcp.Groups $dhcp.Added | Where-Object { $_.Problem -or @($_.Failed).Count }).Count
        }
        $root.FindName('dhcp_empty_text').Text = Get-DhcpEmptyText $state
    }
}

function Update-DhcpFooter([datetime]$Now = [datetime]::Now) {
    # What the rail's foot says: what's being read, else how long ago the servers were read (the latest of those added that
    # could be: a read that failed gave nothing, so nothing is said when they all did), its date and time in the tooltip.
    $page = $script:DhcpPage
    $tip = $null
    # A server removed while it was read finishes into the cache without being said.
    $busy = @(Get-DhcpQueueBusy $page.Queue | Where-Object { Test-DhcpAdded $_ $page.Added } | ForEach-Object { Get-DhcpDistinctName $_ $script:DhcpPage.Servers })
    $text = if ($page.ListReading) { Tr 'Lecture de la liste des serveurs…' }
            elseif ($busy.Count) { (Tr 'Lecture de {0}…') -f (Join-DhcpName $busy) }
            elseif (-not @(Get-DhcpAddedServer $page.Servers $page.Added).Count) { Tr 'Aucun serveur ajouté' }
            else {
                $times = @(foreach ($server in Get-DhcpAddedServer $page.Servers $page.Added) { $read = Get-DhcpServerCache $server.Name; if ($read -and -not $read.Problem) { $read.ReadAt } })
                if ($times.Count) {
                    $latest = $times | Sort-Object | Select-Object -Last 1
                    $tip = Get-DhcpReadTip $latest
                    (Tr 'Lu {0}') -f (Format-DhcpAge $latest $Now)
                }
                else { '' }
            }
    $footer = $page.Root.FindName('dhcp_rail_footer')
    $footer.Text = $text
    $footer.ToolTip = $tip
}

function Update-DhcpExpiryCell([object[]]$Rows) {
    # The Expire cells in sight of the leases that changed ($Rows, what Update-DhcpExpiry gives back) drawn again: a lease's
    # row is a plain object, which doesn't tell the grid its text changed.
    # Over the rows the grid has drawn, not over the leases, where looking for each one's cell would take long; one scrolled
    # to later is drawn with its text of then. A cell whose text is being selected is left as it is: the keys in it, or
    # Initialize-GridText's box over it, and drawn by the next call (ClockLeft). What a screen reader calls a cell is bound
    # to the same text, and is read again.
    $page = $script:DhcpPage
    $changed = [System.Collections.Generic.HashSet[object]]::new($Rows, [System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    foreach ($row in $page.ClockLeft) { $null = $changed.Add($row) }
    $page.ClockLeft = @()
    if (-not $changed.Count) { return }
    $grid = $page.Root.FindName('dhcp_grid')
    $column = @($grid.Columns | Where-Object { $_.SortMemberPath -eq 'Expires' })[0]
    $panel = Find-DhcpVisual $grid ([System.Windows.Controls.Primitives.DataGridRowsPresenter])
    if (-not $panel) { return }
    $selecting = $script:GridTexts[$grid.Name].Block
    $spoken = [System.Windows.Automation.AutomationProperties]::NameProperty
    for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($panel); $i++) {
        $row = [System.Windows.Media.VisualTreeHelper]::GetChild($panel, $i)
        if ($row -isnot [System.Windows.Controls.DataGridRow] -or -not $changed.Contains($row.Item)) { continue }
        $content = $column.GetCellContent($row.Item)
        if (-not $content) { continue }
        $binding = [System.Windows.Data.BindingOperations]::GetBindingExpression($content.Parent, $spoken)
        if ($binding) { $binding.UpdateTarget() }
        if ($content.IsKeyboardFocusWithin -or ($selecting -and $content.IsAncestorOf($selecting))) { $page.ClockLeft += $row.Item; continue }
        $content.ContentTemplate = $null
        $content.ContentTemplate = $column.CellTemplate
    }
}

function Update-DhcpClock([datetime]$Now = [datetime]::Now) {
    # The times the page says, as of $Now: when the scope shown's leases end, and how long ago it and the servers were read,
    # and when the lease of the address answered ends.
    # Each minute (ClockTimer) and when the tab is chosen again; nothing while the page isn't in sight. It never reads. A
    # scope of more than 10,000 leases has them worked out on one call in five: 65,000 take 0.2 to 0.4 s of the window's
    # thread. Only while Baux shows, which works them out when it comes back (Set-DhcpMode).
    $page = $script:DhcpPage
    if (-not $page.Root -or -not $page.Shown -or $script:win.WindowState -eq 'Minimized') {
        # The first call once it's in sight again works out a long list's too.
        $page.ClockTurn = 0
        return
    }
    $model = Get-DhcpViewRow
    $leases = @(if ($model.Read) { $model.Read.Leases })
    if ($page.Mode -eq 'Leases' -and ($leases.Count -le 10000 -or $page.ClockTurn % 5 -eq 0)) {
        $changed = @(Update-DhcpExpiry $leases $Now)
        Update-DhcpExpiryCell $changed
        # A filter on Expire reads that text. The rows are filtered again only when it now keeps other ones, as doing so
        # draws every row of the grid anew, the one with the keys too, which are then given back.
        if ($changed.Count -and @($page.Leases.ColumnFilter.List | Where-Object { $_.Property -eq 'ExpiresText' }).Count) {
            $kept = Select-FilteredRow $page.Leases.Rows (Get-ColumnFilterQuery $page.Leases.ColumnFilter) $page.Leases.ColumnFilter.List
            $set = [System.Collections.Generic.HashSet[object]]::new([object[]]$kept, [System.Collections.Generic.ReferenceEqualityComparer]::Instance)
            if (-not $set.SetEquals([object[]]@($page.Leases.View))) {
                $grid = $page.Root.FindName('dhcp_grid')
                $hadKeys = Test-DhcpGridKeys $grid
                $current = $grid.CurrentCell.Item
                Update-PageFilter $page.Leases
                if ($hadKeys) { Set-GridFocus $grid $current }
            }
        }
    }
    $page.ClockTurn++
    Update-DhcpAnswer $Now
    Update-DhcpMapText $Now
    Update-DhcpCount (Get-DhcpPageActive) $Now
    Update-DhcpFooter $Now
}

function Update-DhcpAction {
    # What can be done to the rows selected, or to the square chosen (Get-DhcpPageSelection): Ouvrir l'ordinateur for one
    # with a name to look up in AD, the copies for any; and the selection said in the footer, with what a right click offers
    # when there is none.
    $page = $script:DhcpPage
    $root = $page.Root
    if (-not $root) { return }
    $selected = Get-DhcpPageSelection
    $open = $selected.Count -eq 1 -and [bool](Get-DhcpRowName $selected[0])
    foreach ($name in 'dhcp_open', 'dhcp_menu_open', 'dhcpr_menu_open', 'dhcp_map_menu_open') { $root.FindName($name).IsEnabled = $open }
    foreach ($name in 'dhcp_copy', 'dhcp_menu_group_copy', 'dhcpr_menu_group_copy', 'dhcp_map_menu_group_copy') { $root.FindName($name).IsEnabled = $selected.Count -gt 0 }
    # On a square, the menu has only what it has to copy: a free address has no MAC nor name. Only while the map shows: on a
    # grid, going over 65,000 rows selected for a menu that isn't there held the window 0.4 s at each change.
    if ($page.Mode -eq 'Addresses') {
        $root.FindName('dhcp_map_menu_copy_ip').IsEnabled = $selected.Count -gt 0
        foreach ($property in 'MAC', 'Name') {
            $root.FindName("dhcp_map_menu_copy_$($property.ToLowerInvariant())").IsEnabled = @($selected | Where-Object { "$($_.$property)" }).Count -gt 0
        }
    }
    $root.FindName('dhcp_selection').Text = switch ($selected.Count) {
        0 { if ($page.Mode -eq 'Addresses') { '' } else { Tr 'Clic droit sur une ligne : toutes les actions' } }
        1 { (Tr '{0} sélectionné') -f $(if ($selected[0].Name) { $selected[0].Name } else { $selected[0].IPAddress }) }
        default { (Tr '{0} lignes sélectionnées') -f $selected.Count.ToString('N0', (Get-TextCulture)) }
    }
    if ($selected.Count) { Show-DhcpOption "$($selected[0].IPAddress)" }
}

# ---- What the user does. ----

function Select-DhcpScope([string]$Key) {
    # A scope clicked in the rail: it shows, without the filter, which was for the one before. The search stays, with the
    # others it found, and an address's scope isn't looked for any more: one was chosen. The answer for an address goes to
    # it when it holds the address too (two servers that share a subnet: the lease may be on this one), with its row to
    # select there; else it closes.
    $page = $script:DhcpPage
    $page.Selected = $Key
    $page.FoundFor = $page.Query
    if ($page.Answer -and $Key -ne $page.AnswerScope) {
        $scope = Get-DhcpSelectedScope
        if ($scope -and (Test-DhcpInScope $scope $page.Answer)) {
            Set-DhcpAnswer $page.Answer $Key
            Clear-DhcpFilter
        }
        else { Clear-DhcpAnswer }
    }
    Start-DhcpTiming
    $filter = $page.Root.FindName('dhcp_filter')
    if ($filter.Text) { $filter.Clear() }
    $page.ReadVersion++
    Update-DhcpWork
    Update-DhcpView -Choice
}

function Set-DhcpChoice([string[]]$Saved) {
    # The servers added, changed: kept at once (Save-DhcpServerChoice) for the next time and for the Réseau card. A server
    # removed: its scopes go from the rail and nothing more is asked of it; a read under way ends into the cache, unshown.
    # A server added: read if it wasn't.
    $page = $script:DhcpPage
    $page.Saved = @($Saved)
    $null = Save-DhcpServerChoice $page.Saved
    # The scope is timed again: what it waits for changed.
    Start-DhcpTiming -Again
    # The answer of a scope that goes with its server closes at once, even while other servers are still read.
    $answered = $page.Answer -and (Get-DhcpAnswer).Scope
    Update-DhcpGroup
    if ($answered -and $page.Answer -and -not (Get-DhcpAnswer).Scope) { Clear-DhcpAnswer }
    Update-DhcpWork
    Update-DhcpView
}

function Set-DhcpPick([object[]]$Add = @(), [object[]]$Remove = @()) {
    # The entries ticked and unticked in Ajouter ou retirer des serveurs… (Get-DhcpPickGroup's): each one's servers, a pair
    # together, also when it's only known to be one since the dialog opened. Only what changed: the other servers kept stay
    # as they are, those no longer in AD's list included. A server that comes or goes is unfolded.
    $page = $script:DhcpPage
    if (-not $Add.Count -and -not $Remove.Count) { return }
    $saved = @($page.Saved)
    foreach ($entry in $Remove) {
        $pair = @($page.Groups | Where-Object { @($_.Servers | Where-Object { $_ -in $entry.Servers }).Count } | ForEach-Object { $_.Servers })
        $saved = @(Get-DhcpAddedAfter $saved (@($entry.Servers) + $pair) $false)
    }
    foreach ($entry in $Add) { $saved = @(Get-DhcpAddedAfter $saved @($entry.Servers) $true) }
    $changed = @(@($Add) + @($Remove) | ForEach-Object { $_.Servers })
    $folded = @($script:Appearance.FoldedDhcpServers)
    $left = @($folded | Where-Object { $_ -notin $changed })
    if ($left.Count -ne $folded.Count) {
        $script:Appearance.FoldedDhcpServers = $left
        Save-Appearance
    }
    Set-DhcpChoice $saved
}

function Get-DhcpPickGroup {
    # What Ajouter ou retirer des serveurs… lists: every group, with Added for those in the rail, which come first, then in
    # the rail's order. A pair read before is one entry; one never read is two, as nothing says yet that they're a pair. A
    # server added and not read yet has no group: it's an entry too.
    $page = $script:DhcpPage
    $known = @($page.Groups | ForEach-Object { $_.Servers })
    $unread = foreach ($server in Get-DhcpAddedServer $page.Servers $page.Added) {
        if ($server.Name -in $known) { continue }
        [pscustomobject]@{
            Label = Get-DhcpDistinctName $server.Name $page.Servers; Servers = @($server.Name)
            Sub = $(if ($server.Name.Contains('.')) { ($server.Name -split '\.', 2)[1] } else { '' })
        }
    }
    $listed = @($page.Groups) + @($unread | Where-Object { $_ })
    $inRail = [System.Collections.Generic.HashSet[object]]::new([object[]]@(Get-DhcpAddedGroup $listed $page.Added), [System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    $entries = foreach ($group in $listed) {
        [pscustomobject]@{
            Label = $group.Label; Sub = $group.Sub; Servers = @($group.Servers)
            Added = $inRail.Contains($group)
        }
    }
    @($entries | Sort-Object @{ Expression = 'Added'; Descending = $true }, @{ Expression = { $_.Servers[0] } })
}

function Get-DhcpPickXaml {
    # Ajouter ou retirer des serveurs…'s list: a box to filter it, then a row for each entry, ticked when it's to be in the
    # rail.
    $filter = ConvertTo-XamlValue (Tr 'Filtrer les serveurs')
    $list = ConvertTo-XamlValue (Tr 'Serveurs DHCP de l''AD')
    Expand-Icon @"
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Margin="0,12,0,0">
  <Border Style="{StaticResource Field}" Height="{DynamicResource R.BarHeight}" Margin="0,0,0,8">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border Margin="12,0,2,0" TextElement.Foreground="{DynamicResource R.Accent}">{{icon:search:15}}</Border>
      <TextBox x:Name="dhcp_servers_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="$filter" AutomationProperties.Name="$filter"/>
    </Grid>
  </Border>
  <Border Style="{StaticResource Card}" MaxHeight="320">
    <ListBox x:Name="dhcp_servers_list" Background="Transparent" BorderThickness="0" SelectionMode="Multiple" AutomationProperties.Name="$list">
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
  <StackPanel x:Name="dhcp_servers_nofqdn" Margin="2,8,0,0" Visibility="Collapsed">
    $(Get-DhcpNoFqdnXaml 'dhcp_servers_nofqdn')
  </StackPanel>
</StackPanel>
"@
}

function New-DhcpPick {
    # Ajouter ou retirer des serveurs…'s content and what's ticked in it ($pick: Content, List, Items, every row whatever
    # the filter, Picked, the rows ticked, kept apart from the list's selection, which the filter empties of the rows it
    # hides; Filtering while it does), those in the rail ticked to begin with. Under the list, the note of AD's entries
    # without a FQDN ($NoFqdn), which can't be added.
    param([object[]]$Groups = @(), [object[]]$NoFqdn = @())
    $content = [System.Windows.Markup.XamlReader]::Parse((Get-DhcpPickXaml))
    $note = $content.FindName('dhcp_servers_nofqdn')
    Register-DhcpNoFqdnMore $note
    Set-DhcpNoFqdnNote $note $NoFqdn
    $list = $content.FindName('dhcp_servers_list')
    foreach ($group in $Groups) { $null = $list.Items.Add([pscustomobject]@{ Name = $group.Label; Details = $group.Sub; Servers = @($group.Servers); Added = [bool]$group.Added }) }
    $pick = @{ Content = $content; List = $list; Items = @($list.Items); Picked = [System.Collections.Generic.List[object]]::new(); Filtering = $false }
    $list.Tag = $pick
    $list.Add_SelectionChanged({
            param($box, $change)
            $pick = $box.Tag
            if ($pick.Filtering) { return }
            foreach ($item in $change.AddedItems) { if (-not $pick.Picked.Contains($item)) { $pick.Picked.Add($item) } }
            foreach ($item in $change.RemovedItems) { $null = $pick.Picked.Remove($item) }
        })
    foreach ($item in $pick.Items) { if ($item.Added) { $null = $list.SelectedItems.Add($item) } }
    # The filter box's Tag is its placeholder (Text.Bare): it reaches $pick through the list's.
    $content.FindName('dhcp_servers_filter').Add_TextChanged({ param($box) Set-DhcpPickFilter $box.FindName('dhcp_servers_list').Tag $box.Text })
    $pick
}

function Set-DhcpPickFilter($Pick, [string]$Text) {
    # Ajouter ou retirer des serveurs…'s filter: the rows whose name, what's said under it or a server's DNS name has the text; those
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

function Save-DhcpPick($Pick) {
    # What was ticked and unticked in the dialog, done at once.
    $add = @($Pick.Items | Where-Object { -not $_.Added -and $Pick.Picked.Contains($_) })
    $remove = @($Pick.Items | Where-Object { $_.Added -and -not $Pick.Picked.Contains($_) })
    Set-DhcpPick $add $remove
}

function Show-DhcpPickDialog {
    # Ajouter ou retirer des serveurs…: AD's servers, ticked for those in the rail; Appliquer adds and removes what changed.
    # It doesn't wait for a tick, as the other lists' OK does (-PickFrom): unticking them all is a choice too.
    $groups = @(Get-DhcpPickGroup)
    if (-not $groups.Count) { return }
    $pick = New-DhcpPick $groups $script:DhcpPage.NoFqdn
    Show-Dialog -Title (Tr 'Serveurs DHCP') -Heading (Tr 'Serveurs DHCP') -Icon 'server' -Owner $script:win `
        -Message (Tr 'Cochez les serveurs à lire ici et dans la carte Réseau des Propriétés.') -Content $pick.Content -OkText (Tr 'Appliquer') `
        -State @{ Pick = $pick } -OnOk { param($dialog) Save-DhcpPick $dialog.Pick }
}

function Set-DhcpMode([string]$Mode) {
    # Baux or Réservations: a grid shows, with its own Colonnes and Filtres, and the rows it's now to show. Adresses: the map,
    # which has neither them nor Exporter and the filter box; the hidden grids keep their rows and filter.
    $page = $script:DhcpPage
    if ($page.Mode -eq $Mode) { return }
    $page.Mode = $Mode
    Clear-DhcpTime
    $leases = $Mode -eq 'Leases'
    $reservations = $Mode -eq 'Reservations'
    $map = $Mode -eq 'Addresses'
    $root = $page.Root
    $root.FindName('dhcp_grid').Visibility = ConvertTo-Visibility $leases
    $root.FindName('dhcpr_grid').Visibility = ConvertTo-Visibility $reservations
    $root.FindName('dhcp_columns').Visibility = ConvertTo-Visibility $leases
    $root.FindName('dhcpr_columns').Visibility = ConvertTo-Visibility $reservations
    $root.FindName('dhcp_column_filters').Visibility = ConvertTo-Visibility $leases
    $root.FindName('dhcpr_column_filters').Visibility = ConvertTo-Visibility $reservations
    $root.FindName('dhcp_export').Visibility = ConvertTo-Visibility (-not $map)
    $root.FindName('dhcp_filter_box').Visibility = ConvertTo-Visibility (-not $map)
    $root.FindName('dhcp_mode_leases').IsChecked = $leases
    $root.FindName('dhcp_mode_reservations').IsChecked = $reservations
    $root.FindName('dhcp_mode_addresses').IsChecked = $map
    # The map needs the scope's exclusions too, and nothing else does.
    if ($map) { Update-DhcpWork } else { Request-DhcpExclusion $null }
    Update-DhcpView
    Update-DhcpAction
    # The filter box set both pages' Filter, but only the one that was shown was refreshed: this one is now. Not for the map,
    # which shows no row.
    if (-not $map) { Update-PageFilter (Get-DhcpPageActive) }
    # The leases' grid may still have the rows it had when it was left: when they end is said as of now.
    if ($leases) { $page.ClockTurn = 0; Update-DhcpClock }
    # The same scope's time, with this grid's rows in its tooltip.
    Show-DhcpTiming
}

function Start-DhcpSearch {
    # The search box's text narrows the rail to the scopes and the servers that have it (Get-DhcpRailView), among what was
    # read of the servers added; a full address also shows the scope that holds it and answers for it, and any other text,
    # the empty one included, ends the answer of the one before. The rail starts at the first one found, and once the box is
    # empty it's back whole, at the scope shown.
    $page = $script:DhcpPage
    $page.SearchTimer.Stop()
    $text = "$($page.Root.FindName('dhcp_query').Text)".Trim()
    if ($text -ceq $page.Query) { return }
    $page.Query = $text
    $page.SearchFolded = @()
    $page.FoundFor = ''
    if ($page.LeaseOf -cne $text) { $page.LeaseOf = '' }
    $answered = [bool]$page.Answer
    Clear-DhcpAnswer
    $found = Set-DhcpAddressScope
    if ($found) {
        Start-DhcpTiming
        $page.ReadVersion++
    }
    # For an answer that ended too: its read may still wait in a line.
    if ($found -or $answered) { Update-DhcpWork }
    Update-DhcpView
    $scroll = $page.Root.FindName('dhcp_rail_scroll')
    if ($text) { $scroll.ScrollToTop() }
    elseif ($page.Selected -and $page.RailItems[$page.Selected] -and $page.RailItems[$page.Selected].Visibility -eq 'Visible') {
        # Laid out first: what the search hid has no place yet. (In a server folded, it has none.)
        $scroll.UpdateLayout()
        $page.RailItems[$page.Selected].BringIntoView()
    }
}

function Get-DhcpFoundScope {
    # The keys of the scopes in sight in the rail, in its order: with a search, those it found.
    $page = $script:DhcpPage
    foreach ($id in $page.RailOrder) {
        foreach ($key in $page.RailBlocks[$id].Scopes) { if ($page.RailItems[$key].Visibility -eq 'Visible') { $key } }
    }
}

function Open-DhcpFound {
    # Entrée in the search box: the first scope found shows, unless the one shown is among them, and the keys go to its rows:
    # for an address answered, to its row, selected; one whose card was closed is answered again. With nothing found, they
    # stay in the box, as they do while the rows aren't read.
    $page = $script:DhcpPage
    if (-not $page.Answer) {
        $page.FoundFor = ''
        if (Set-DhcpAddressScope) { $page.ReadVersion++; Update-DhcpWork; Update-DhcpView }
    }
    if ($page.Query) {
        $found = @(Get-DhcpFoundScope)
        if (-not $found.Count) { return }
        if ($page.Selected -notin $found) { Select-DhcpScope $found[0] }
    }
    if ($page.Answer -and $page.Mode -eq 'Addresses') {
        $number = ConvertTo-DhcpAddressNumber $page.Answer
        if (Test-DhcpMapAddress $number) { Set-DhcpMapAt $number -Focus; return }
    }
    elseif ($page.Answer) {
        $grid = $page.Root.FindName("$((Get-DhcpPageActive).Prefix)_grid")
        $row = Get-DhcpGridRow $grid $page.Answer
        # Not Set-DhcpResultFocus, which would unselect it.
        if ($row) {
            Set-DhcpGridSelected $grid $row
            Set-GridFocus $grid $row
            return
        }
    }
    Set-DhcpResultFocus
}

function Set-DhcpResultFocus {
    # The keys go from the search box to the grid shown, as they do after a search on the other pages (Set-ResultFocus,
    # which leaves them where they are when the box's text has changed since, or when the grid has no row yet: the reads
    # that come later don't take the keys from whoever is typing).
    $box = $script:DhcpPage.Root.FindName('dhcp_query')
    if ($script:DhcpPage.Mode -eq 'Addresses') { Set-DhcpMapResultFocus $box; return }
    $grid = $script:DhcpPage.Root.FindName("$((Get-DhcpPageActive).Prefix)_grid")
    Set-ResultFocus $grid @($box) $box.Text
}

function Clear-DhcpSearch {
    # × or Échap in the box: the whole rail again, and no answer.
    $page = $script:DhcpPage
    $box = $page.Root.FindName('dhcp_query')
    $box.Clear()
    Start-DhcpSearch
}

function Open-DhcpFindFilter {
    # The button under the search box: what the rail didn't find is looked for in the rows of the scope shown. The filter
    # gets the whole text searched, the search ends as with Échap, and the keys go to the filter box. Nothing is read.
    $page = $script:DhcpPage
    $text = $page.Query
    Clear-DhcpSearch
    # The map has no filter box: the text is looked for among the leases.
    if ($page.Mode -eq 'Addresses') { Set-DhcpMode 'Leases' }
    $filter = $page.Root.FindName('dhcp_filter')
    $filter.Text = $text
    $filter.CaretIndex = $filter.Text.Length
    $null = $filter.Focus()
}

function Invoke-DhcpRefresh {
    # Tout actualiser: everything is read again, in the order the page needs it: the list of servers, then the servers added,
    # then the scopes whose leases were read before (what was on show comes back, not every scope). What was kept is
    # forgotten first (Dhcp.ps1's cache), and the reads already under way are stopped, and dropped when they end.
    $page = $script:DhcpPage
    $plan = Get-DhcpRefreshPlan $page.Servers $page.Added $page.Groups
    # A second Tout actualiser before the first one's reads are back finds nothing in the cache: the scopes the first one still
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
    # A read still under way keeps its server busy in the new queue until it ends (Complete-DhcpRead lets it go): one read
    # at a time for a server, Tout actualiser or not. Its answer is dropped, so it's asked to stop: one that can't ends when
    # it does, or at its time limit.
    Stop-DhcpBackgroundRead -Tab
    # A scope to choose is waited for anew.
    if ($page.ScopeTimer) { $page.ScopeTimer.Stop() }
    $old = $page.Queue
    $page.Queue = New-DhcpQueue
    if ($old) {
        foreach ($slot in @($old.Servers.Values)) { if ($slot.Running) { (Get-DhcpQueueSlot $page.Queue $slot.Running.Target).Running = $slot.Running } }
    }
    $page.Plan = $plan
    # The gateway and DNS servers are read again for the scope shown only: another's, once one of its rows is selected again.
    $optionShown = $page.Selected -and $page.OptionAsked.Contains($page.Selected)
    $page.OptionAsked.Clear()
    if ($optionShown) { $null = $page.OptionAsked.Add($page.Selected) }
    # What F5 was reading again is dropped with the rest, when it ends.
    $page.Refreshing.Clear()
    # So is an address's answer: it's asked again once its scope is listed.
    $page.Find = $null
    $page.Groups = @()
    $page.Servers = @()
    $page.NoFqdn = @()
    $spare = Get-DhcpRailSpare
    $page.RailKey = ''
    # What's shown is the old model until the list comes back: the grid goes to its loading state, not the old rows that
    # copy and export would act on while the rail is empty.
    $page.ReadVersion++
    $page.ModelKey = ''
    Clear-DhcpTime
    Start-DhcpTiming -Again
    # Whoever just installed the DHCP tools can press Tout actualiser: the module is looked for again, not after the minute.
    Reset-DhcpModuleCheck
    Start-DhcpLoad
    # Once the rail is empty, and only if the servers may come back: not when their list can't be read.
    if ($page.ListReading) { $page.RailSpare = $spare }
}

function Invoke-DhcpScopeRefresh {
    # F5 and the scope's Actualiser: the scope shown is read again, its leases, reservations and figures, at the front of
    # its server's line: three calls to one server. What's on show stays until the answer is in. Everything is read instead
    # (Invoke-DhcpRefresh) when no scope is shown, as when no server could be read.
    $page = $script:DhcpPage
    $scope = Get-DhcpSelectedScope
    if (-not $scope) { Invoke-DhcpRefresh; return }
    $key = Get-DhcpScopeKey $scope
    if ($page.Refreshing.ContainsKey($key)) { return }
    $page.Refreshing[$key] = $scope
    # A read of it that waits (the scope just chosen, one Tout actualiser is still to read) brings the figures too: the request
    # below only moves it to the front.
    foreach ($slot in @($page.Queue.Servers.Values)) {
        foreach ($item in @($slot.Pending)) { if ($item.Key -eq "scope|$key") { $item['Figures'] = $true } }
    }
    Request-DhcpScope $scope 'Refresh' -Front -Figures
    Start-DhcpTiming -Again
    Invoke-DhcpQueue
    Update-DhcpView
}

function Open-DhcpComputer {
    # The Propriétés of the computer the row selected is for. Its name is looked up in AD now, that one only, and never with
    # the rows: a scope can have thousands of names, which would keep AD and the window busy for a column.
    $selected = Get-DhcpPageSelection
    if ($selected.Count -ne 1) { return }
    $name = Get-DhcpRowName $selected[0]
    if (-not $name) { return }
    Start-WindowRead -Kind 'DhcpComputer' -Target $name -Command 'Read-DhcpComputer' -Functions 'Get-DhcpLookupName' `
        -Arguments @($name, $script:domainList, $script:defaultDomain, (Get-Date).Date, $script:SpecsCollectorPath) -Context @{ Name = $selected[0].Name } -OnDone {
        param($context, $read, $problem)
        $title = Tr 'Ouvrir l''ordinateur'
        if ($problem -or -not $read) {
            $reason = if ($problem) { $problem } else { Tr 'AD n''a rien renvoyé' }
            Show-ActionReport @((Tr '✖ {0} : {1}') -f $context.Name, $reason) -Title $title
        }
        elseif (-not $read.Computer) { Show-ActionNotice $title ((Tr '✖ {0} : aucun ordinateur de ce nom dans l''AD') -f $context.Name) }
        else { Show-ComputerDetail $read.Computer $script:win $script:windowIcon }
    }
}

function Copy-DhcpText([string]$Property) {
    # The selected rows' address, MAC or name, one per line (the rows without one are left out), with the toast the other
    # pages' copies give. A name is the one the device gave itself: one Excel would read as a formula (« =HYPERLINK(…) »)
    # is copied behind an apostrophe, as Exporter writes it (Protect-SpreadsheetText). Each value on one line first, as
    # Format-RowLine does: a line break inside one would make its next line a cell of its own, unprotected. All of them at
    # once: Ctrl+A in a big scope has 65,000.
    $rows = Get-DhcpPageSelection
    $texts = @(foreach ($row in $rows) { $text = "$($row.$Property)"; if ($text) { $text } })
    if (-not $texts.Count) { return }
    $values = Protect-SpreadsheetText ($texts -replace '\s*[\r\n\t]+\s*', ' ')
    Set-Clipboard -Value ($values -join [Environment]::NewLine)
    $notice = if ($texts.Count -eq 1) { "✔ $($texts[0])" }
              else {
                  switch ($Property) {
                      'IPAddress' { (Tr '✔ {0} adresses IP copiées') -f $texts.Count }
                      'MAC' { (Tr '✔ {0} adresses MAC copiées') -f $texts.Count }
                      default { (Tr '✔ {0} noms copiés') -f $texts.Count }
                  }
              }
    Show-ActionNotice (Tr 'Copié dans le presse-papiers') $notice
}

function Export-DhcpRow {
    # Exporter: the rows shown, as the other pages do (Export-PageRow), the file named after the scope.
    $page = $script:DhcpPage
    $active = Get-DhcpPageActive
    $scope = Get-DhcpSelectedScope
    $part = if ($scope) { $scope.Name } else { '' }
    $part = ($part -replace '[^\p{L}\p{N}]+', '-').Trim('-')
    $leases = $page.Mode -eq 'Leases'
    $what = if ($leases) { Tr 'Exporter les baux' } else { Tr 'Exporter les réservations' }
    $active.Export.Title = if ($part) { (Tr '{0} : {1}') -f $what, $scope.Name } else { $what }
    $stem = if ($leases) { Tr 'Repere_dhcp_baux_{0:yyyy-MM-dd}.csv' } else { Tr 'Repere_dhcp_reservations_{0:yyyy-MM-dd}.csv' }
    $active.Export.FileName = if ($part) { $stem.Replace('{0:yyyy-MM-dd}', "$part`_{0:yyyy-MM-dd}") } else { $stem }
    Export-PageRow $active
}

function Get-DhcpKeyModifier {
    # The modifier keys held down, which the tests can't press.
    [System.Windows.Input.Keyboard]::Modifiers
}

function Invoke-DhcpKey($e) {
    # The window's keys while the tab shows: Ctrl+F the search box, F5 reads the scope shown again, Ctrl+F5 everything,
    # Échap goes back from an open /24 of the map that has the keys, else ends the search, then the filter, which goes first
    # when it's the box with the keys. (Ctrl+C and Ctrl+Maj+C are the grids'.)
    $page = $script:DhcpPage
    $root = $page.Root
    if ($e.Key -eq 'F' -and (Get-DhcpKeyModifier) -eq [System.Windows.Input.ModifierKeys]::Control) {
        $box = $root.FindName('dhcp_query')
        $null = $box.Focus()
        $box.SelectAll()
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'F5') {
        $modifiers = Get-DhcpKeyModifier
        if ($modifiers -eq [System.Windows.Input.ModifierKeys]::None) { Invoke-DhcpScopeRefresh; $e.Handled = $true }
        elseif ($modifiers -eq [System.Windows.Input.ModifierKeys]::Control) { Invoke-DhcpRefresh; $e.Handled = $true }
    }
    elseif ($e.Key -eq 'Escape') {
        # With the keys in the map, a /24 that's open goes back to the tiles first.
        if ($page.Mode -eq 'Addresses' -and (Test-DhcpMapOpen) -and (Test-DhcpMapWithin)) { Close-DhcpMapBlock; $e.Handled = $true; return }
        $filter = $root.FindName('dhcp_filter')
        $searching = $page.Query -or $root.FindName('dhcp_query').Text
        # Not the filter the map hides: that would clear what isn't seen.
        if ($page.Mode -ne 'Addresses' -and $filter.Text -and ($filter.IsKeyboardFocusWithin -or -not $searching)) { $filter.Clear(); $e.Handled = $true }
        elseif ($searching) { Clear-DhcpSearch; $e.Handled = $true }
    }
}

function Enter-DhcpPage {
    # The tab was chosen (Show-Page): the first time, the first read; after that, what's asked since (Tout actualiser, while it
    # was hidden) is worked out again, which asks for nothing that's already read, and the times are said as of now.
    $page = $script:DhcpPage
    if (-not $page.Started) {
        $page.Started = $true
        Start-DhcpLoad
        return
    }
    Update-DhcpWork
    Update-DhcpView
    $page.ClockTurn = 0
    Update-DhcpClock
}

function Show-DhcpSearch([string]$Address, [string]$Server = '') {
    # The DHCP tab with the lease of an address (the Propriétés card's « Voir dans DHCP »), which $Server has, when it's
    # known: the window comes to the front, and the address searched shows that server's scope, on Baux, answered and its row
    # selected (Set-DhcpAddressScope, once the server is read). The search starts anew even when it's the last one's address,
    # as another scope may have been chosen since.
    Show-Page 'dhcp'
    if ($script:win) { $null = $script:win.Activate() }
    $page = $script:DhcpPage
    Set-DhcpMode 'Leases'
    $box = $page.Root.FindName('dhcp_query')
    $box.Text = $Address
    $box.CaretIndex = $box.Text.Length
    $page.LeaseOf = $Address
    $page.LeaseAt = $Server
    $page.Query = ''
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

function Set-DhcpRailHeld([bool]$Held) {
    # While the rail's edge is dragged, the servers' blocks out of sight keep the width they had: with a thousand scopes, each
    # move of the mouse would lay every button out again. They follow it again (-Held $false) once it's let go, and as soon as
    # the rail is drawn again or scrolled, which may bring them in sight.
    $page = $script:DhcpPage
    if (-not $Held -and -not $page.RailHeld) { return }
    $page.RailHeld = $Held
    $scroll = $page.Root.FindName('dhcp_rail_scroll')
    # A screen more on each side: a server's name that takes a second line moves the scopes under it.
    $above = $scroll.VerticalOffset - $scroll.ViewportHeight
    $below = $scroll.VerticalOffset + 2 * $scroll.ViewportHeight
    foreach ($block in $page.Root.FindName('dhcp_rail').Children) {
        $block.ClearValue([System.Windows.FrameworkElement]::WidthProperty)
        if (-not $Held -or $block.Visibility -ne 'Visible') { continue }
        $top = [System.Windows.Media.VisualTreeHelper]::GetOffset($block).Y
        if ($top + $block.ActualHeight -lt $above -or $top -gt $below) { $block.Width = $block.ActualWidth }
    }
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
    # Completed even when the drag is cancelled (Échap, or the mouse taken by something else).
    $splitter.Add_DragStarted({ Set-DhcpRailHeld $true })
    $splitter.Add_DragCompleted({
        Set-DhcpRailHeld $false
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
    foreach ($id in 'dhcp_refresh', 'dhcp_refresh_scope', 'dhcp_message_refresh', 'dhcp_servers', 'dhcp_find_filter', 'dhcp_open', 'dhcp_export', 'dhcp_column_filters', 'dhcpr_column_filters') {
        $button = $Root.FindName($id)
        $text = @($button.Content.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] })[-1]
        $binding = [System.Windows.Data.Binding]::new('Text')
        $binding.Source = $text
        $null = $button.SetBinding([System.Windows.Automation.AutomationProperties]::NameProperty, $binding)
    }
}

function Initialize-DhcpPage($HostControl) {
    # Builds the page the first time its tab is chosen, and wires it: the grids as pages (their columns, filters and
    # selection), the rail's box and buttons, the keys. Nothing is read here: Enter-DhcpPage does, once the tab shows.
    $page = $script:DhcpPage
    $root = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:DhcpPageXaml.Replace('<!--@MAP@-->', $script:DhcpMapXaml)))
    $HostControl.Content = $root
    $page.Root = $root
    $page.Queue = New-DhcpQueue
    $page.ScopeTemplate = [System.Windows.Markup.XamlReader]::Parse($script:DhcpScopeItemXaml)
    $page.SearchTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.SearchTimer.Interval = [timespan]::FromMilliseconds(300)
    $page.SearchTimer.Add_Tick({ Start-DhcpSearch })
    $page.ViewTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.ViewTimer.Add_Tick({ Update-DhcpViewLate })
    $page.ScopeTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.ScopeTimer.Interval = [timespan]::FromSeconds(1)
    $page.ScopeTimer.Add_Tick({ Select-DhcpScopeLate })
    $script:win.Add_Closing({ $script:DhcpPage.ScopeTimer.Stop() })
    $page.FilterTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.FilterTimer.Interval = [timespan]::FromMilliseconds(200)
    $page.FilterTimer.Add_Tick({
        $script:DhcpPage.FilterTimer.Stop()
        Update-PageFilter (Get-DhcpPageActive)
    })
    $page.ClockTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $page.ClockTimer.Interval = [timespan]::FromMinutes(1)
    $page.ClockTimer.Add_Tick({ Update-DhcpClock })
    $page.ClockTimer.Start()
    foreach ($grid in $page.Leases, $page.Reservations) {
        $grid.Root = $root
        $grid.Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
        $control = $root.FindName("$($grid.Prefix)_grid")
        $control.ItemsSource = $grid.Rows
        $grid.View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($grid.Rows)
        $script:SearchPages[$grid.Prefix] = $grid
        $control.Add_SelectionChanged({ Update-DhcpAction })
        # A double-click on a row opens its computer (one on a header has no row behind it).
        $control.Add_MouseDoubleClick({
            $e = $args[1]
            $context = $e.OriginalSource.DataContext
            if ($context -and $context.PSObject.Properties['LookupName']) { Open-DhcpComputer }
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
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) { $e.Handled = $true; Start-DhcpSearch; Open-DhcpFound }
    })
    $query.Add_PreviewKeyDown({
        param($box, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Escape -and $box.Text) { $e.Handled = $true; Clear-DhcpSearch }
    })
    $root.FindName('dhcp_query_clear').Add_Click({ Clear-DhcpSearch })
    $root.FindName('dhcp_answer_close').Add_Click({ Close-DhcpAnswer })
    $root.FindName('dhcp_find_filter').Add_Click({ Open-DhcpFindFilter })
    # The filter box narrows both grids' rows (each has the text as its Filter). A long list waits for a pause in the typing:
    # from 3,000 rows on, sorted, they take more than about 60 ms to filter and to draw, which a key would wait for.
    $root.FindName('dhcp_filter').Add_TextChanged({
        param($box)
        $page = $script:DhcpPage
        $text = ConvertTo-DhcpFilterText $box.Text
        $page.Leases.Filter = $text
        $page.Reservations.Filter = $text
        $page.FilterTimer.Stop()
        if ((Get-DhcpPageActive).Rows.Count -ge 3000) { $page.FilterTimer.Start() } else { Update-PageFilter (Get-DhcpPageActive) }
    })
    # Checked, not Click: a screen reader or voice control chooses one without a click.
    $root.FindName('dhcp_mode_leases').Add_Checked({ Set-DhcpMode 'Leases' })
    $root.FindName('dhcp_mode_reservations').Add_Checked({ Set-DhcpMode 'Reservations' })
    $root.FindName('dhcp_mode_addresses').Add_Checked({ Set-DhcpMode 'Addresses' })
    Initialize-DhcpMap $root
    foreach ($name in 'dhcp_refresh', 'dhcp_message_refresh') { $root.FindName($name).Add_Click({ Invoke-DhcpRefresh }) }
    $root.FindName('dhcp_refresh_scope').Add_Click({ Invoke-DhcpScopeRefresh })
    $root.FindName('dhcp_servers').Add_Click({ Show-DhcpPickDialog })
    Initialize-DhcpRailSize $root
    Set-DhcpSpokenName $root
    Register-DhcpNoFqdnMore $root.FindName('dhcp_nofqdn')
    $root.FindName('dhcp_rail_scroll').Add_ScrollChanged({
        if ($args[1].VerticalChange) { Set-DhcpRailHeld $false }
        Update-DhcpRailPin
    })
    $root.FindName('dhcp_rail').Add_RequestBringIntoView({ param($panel, $e) Show-DhcpRailScope $panel $e })
    $root.FindName('dhcp_rail').AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, [System.Windows.RoutedEventHandler]{ Invoke-DhcpRailClick $args[1] })
    $root.FindName('dhcp_rail').Add_PreviewKeyDown({ param($panel, $e) Invoke-DhcpRailKey $panel $e })
    $root.FindName('dhcp_open').Add_Click({ Open-DhcpComputer })
    $root.FindName('dhcp_copy').Add_Click({ Copy-DhcpText 'IPAddress' })
    $root.FindName('dhcp_export').Add_Click({ Export-DhcpRow })
    Update-DhcpAction
}

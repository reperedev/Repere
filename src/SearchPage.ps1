# What the Utilisateurs and Groupes pages share. Each page is a hashtable ($script:UserPage, $script:GroupPage) with its
# state and what differs between the pages, as data:
#   Prefix        the start of its control names (user_query, group_grid…), which are UI Automation IDs too.
#   Types         its search types: Id (saved), the LDAP Clause, NeedsText and its Prompt, the Match its text adds ({0}:
#                 the text, escaped), the query box's Tag, and ScopeText. A list has List instead of Match: the function
#                 that reads its entries, ListMatch (the clauses of one entry) and TooMany.
#   SearchSetting its key in $PageSearchSettings.
#   Ldap          the filter every search makes ({0}: the type's clauses).
#   Script        the search runspace's script, given Domain, LdapFilter, RowBuilder, Limit, what Parameters returns and
#                 a list's Entries. Returns Domain, Rows, Error, Truncated and the entries its rows Matched.
#   Action, Detail   what follows the selection, and what opens Propriétés for a row, which has RowProperty.
#   Copy, Copied     the property Ctrl+C copies, and each property's words for several rows.
#   Export        Title, FileName, Fields and Last (Get-ExportField).
#   Setting, Hidden, Columns   its columns (Initialize-PageColumn).
#   FilterSpecs   what its columns' filters read (Initialize-ColumnFilter's Specs).

# Their controls' handlers find their page by name (Get-ControlPage).
$script:SearchPages = @{}
# The pages whose rows stay as they were given: their view gets the set of the rows that pass (New-RowSetFilter), which
# wouldn't follow a row changed in place. The leases' Expire does change with time: whatever changes it filters again
# (Update-DhcpClock). Not Utilisateurs: Déverrouiller, among others, changes its rows.
$script:FixedRowPages = 'dhcp', 'dhcpr', 'group'
# Per domain. Without a limit, a one-letter prefix would make a DC send a whole domain.
function Get-SearchLimit {
    [int]((Get-TestHook SEARCH_LIMIT) ?? 2000)
}
# Seconds a domain's search may go without AD sending anything back, from when it starts on a runspace. Once AD has
# answered, the search takes as long as it needs: Tout afficher on a big domain isn't cut short. 20 leave room for a
# filter AD has no index for (Nom contient), which scans until a page is full or the domain ends. The AD module's own
# wait is longer, and the other domains' rows would wait for it.
$script:SearchAnswerTimeout = 20

function New-SearchClock {
    # What a domain's search says of itself from its runspace, for its time limit.
    [hashtable]::Synchronized(@{ Started = $null; Answered = $false })
}

function Test-SearchTimedOut($Job, [datetime]$Now = [datetime]::UtcNow, [int]$Timeout = $script:SearchAnswerTimeout) {
    $clock = $Job['Clock']
    [bool]($clock -and $Job.Handle -and -not $Job.Handle.IsCompleted -and -not $Job['Cancelled'] -and -not $Job['TimedOut'] -and
           $clock.Started -and -not $clock.Answered -and ($Now - [datetime]$clock.Started).TotalSeconds -ge $Timeout)
}

function Stop-SilentSearch($Jobs) {
    # Stopped as Annuler stops them, not waited for (Remove-StoppedJob disposes of them once they end).
    foreach ($job in @($Jobs | Where-Object { Test-SearchTimedOut $_ })) {
        $job.TimedOut = $true
        $null = $job.Shell.BeginStop($null, $null)
        $script:search.Stopping.Add($job)
    }
}

function Get-SearchTimeoutText {
    (Tr 'pas de réponse après {0} secondes (contrôleur de domaine injoignable ?)') -f $script:SearchAnswerTimeout
}
# By page prefix. {0}: how many, or the text searched. Timing is the line screen readers read (Format-SearchTiming).
$script:PageCountTexts = @{
    user  = @{ One = Tr '1 utilisateur'; Many = Tr '{0} utilisateurs'; None = Tr 'Aucun utilisateur trouvé.'; NoneFor = Tr 'Aucun utilisateur trouvé pour « {0} ».'
               Filtered = Tr 'Aucun utilisateur ne correspond au filtre.'
               Timing = Tr '{0} : AD {1} ms, lignes {2} ms ({3} utilisateurs)'; Column = Tr 'Utilisateurs' }
    group = @{ One = Tr '1 groupe'; Many = Tr '{0} groupes'; None = Tr 'Aucun groupe trouvé.'; NoneFor = Tr 'Aucun groupe trouvé pour « {0} ».'
               Filtered = Tr 'Aucun groupe ne correspond au filtre.'
               Timing = Tr '{0} : AD {1} ms, lignes {2} ms ({3} groupes)'; Column = Tr 'Groupes' }
}
$script:ColumnPages = [System.Collections.Generic.List[object]]::new()
# By SearchSetting. Domain '*' is all of them, Type the type's Id. Kept in recherche.json (Save-SearchSetting).
$script:PageSearchSettings = @{ Users = $null; Groups = $null }
$script:MaxPageRecent = 10
# An LDAP filter's length is limited.
$script:MaxPageListEntries = 200

function Get-LdapText([string]$Text) {
    $Text.Replace('\', '\5c').Replace('*', '\2a').Replace('(', '\28').Replace(')', '\29').Replace([string][char]0, '\00')
}

function Get-ADFilterText([string]$Text, [switch]$Wildcard) {
    # For the value of a -like clause of AD's -Filter: * and \ as LDAP's escapes, which the filter passes on, and '
    # doubled. The filter escapes parentheses itself. -Wildcard: * stays any text, but \ is still escaped (DEMO\ORD-01
    # pasted: a raw \O would be an invalid LDAP escape).
    $Text = $Text.Replace('\', '\5c')
    if (-not $Wildcard) { $Text = $Text.Replace('*', '\2a') }
    $Text.Replace("'", "''")
}

function ConvertTo-ComputerNameList([string]$Text) {
    # Names as pasted from a ticket or a spreadsheet, each once, without a domain or the account's trailing $. An IP
    # address among them stays whole: cut at its first dot, 10.0.1.14 became « 10 ».
    $names = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($part in $Text -split '[\s,;]+') {
        $name = if ($part -match '^[\d.]+$') { $part } else { $part -replace '^.*\\', '' -replace '\..*$', '' -replace '\$$', '' }
        if ($name -and $seen.Add($name)) { $names.Add($name) }
    }
    $names
}

function ConvertTo-SearchAddress([string]$Text) {
    # IPv4 needs its four numbers: .NET reads « 10.0.1 » as 10.0.0.1, so a part of an address would quietly search
    # another one. A subnet or a range isn't searched either: each computer would have to be looked up in the DNS.
    # Problem is 'Incomplete' for those, 'Invalid' for anything else. Leading zeros are read as decimal (010 is 10).
    $value = "$Text".Trim()
    if ($value -match ':') {
        $parsed = $null
        if ([System.Net.IPAddress]::TryParse($value, [ref]$parsed) -and $parsed.AddressFamily -eq 'InterNetworkV6') { return @{ Address = $parsed.ToString(); Problem = $null } }
        return @{ Address = $null; Problem = 'Invalid' }
    }
    $parts = @($value -split '\.')
    $numbers = @($parts | Where-Object { $_ -match '^\d{1,3}$' -and [int]$_ -le 255 })
    if ($parts.Count -eq 4 -and $numbers.Count -eq 4) {
        return @{ Address = ([System.Net.IPAddress]::new([byte[]]@($parts | ForEach-Object { [int]$_ }))).ToString(); Problem = $null }
    }
    # The start of an address, or a range (with * / or -). Five numbers, an empty one or 300 are just not an address.
    $tooBig = @([regex]::Matches($value, '\d+') | Where-Object { $_.Value.Length -gt 3 -or [int]$_.Value -gt 255 })
    $partial = $value -match '[*/-]' -or $parts.Count -lt 4 -or ($parts.Count -eq 4 -and $value.EndsWith('.') -and $value -notmatch '\.\.')
    if ($value -match '^\d[\d.*/-]*$' -and -not $tooBig.Count -and $partial) { return @{ Address = $null; Problem = 'Incomplete' } }
    @{ Address = $null; Problem = 'Invalid' }
}

function Add-ListEntry($Entries, $Seen, [string]$Text) {
    # Without its quotes, a stray comma and its domain, and once whatever its case.
    $entry = $Text.Trim().Trim('"', "'", ',').Trim() -replace '^[^\\\s]+\\(?=\S)', ''
    if ($entry -and $Seen.Add($entry)) { $Entries.Add($entry) }
}

function ConvertTo-UserEntryList([string]$Text) {
    # As pasted from an email, a ticket or a spreadsheet, in the first way that fits: one per line or between
    # semicolons, whole (they may be display names); addresses as Outlook copies them, « Jean Bertrand <jdoe@demo.com>
    # »; between commas, whole; otherwise between spaces.
    $entries = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $address = '<([^<>\s]+@[^<>\s]+)>'
    $parts = if ($Text -match '[\r\n;]') { $Text -split '[\r\n;]+' }
             elseif ($Text -match $address) { @([regex]::Matches($Text, $address) | ForEach-Object { $_.Value }) }
             elseif ($Text.Contains(',')) { $Text -split ',' }
             else { $Text -split '\s+' }
    foreach ($part in $parts) { Add-ListEntry $entries $seen $(if ($part -match $address) { $Matches[1] } else { $part }) }
    $entries
}

function ConvertTo-GroupEntryList([string]$Text) {
    # Never between spaces: group names often have some.
    $entries = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($part in $Text -split $(if ($Text -match '[\r\n;]') { '[\r\n;]+' } else { ',' })) { Add-ListEntry $entries $seen $part }
    $entries
}

function Get-ListText([string[]]$Entries, [int]$Shown = 3) {
    (@($Entries | Select-Object -First $Shown) -join ', ') + $(if ($Entries.Count -gt $Shown) { " (+$($Entries.Count - $Shown))" })
}

function Get-ControlPage($Control) {
    $script:SearchPages[($Control.Name -split '_', 2)[0]]
}

function Show-SearchHint($Hint, [string]$Text, $Under, $Field, $Focus) {
    # What a search is missing, under $Under (a box or a button; the field's start without one), with $Field outlined in
    # red and $Focus ready to retype. It stays until the search changes (Hide-SearchHint).
    $canvas = $Hint.Parent
    $Hint.Child.Text = $Text
    $Hint.MaxWidth = [math]::Max(120, $canvas.ActualWidth)
    $Hint.Visibility = 'Visible'
    $Hint.Measure([System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
    $left = if ($Under) { $Under.TranslatePoint([System.Windows.Point]::new(0, 0), $canvas).X } else { 0 }
    [System.Windows.Controls.Canvas]::SetLeft($Hint, [math]::Max(0, [math]::Min($left, $canvas.ActualWidth - $Hint.DesiredSize.Width)))
    if ($Hint.Tag -and $Hint.Tag -ne $Field) { $Hint.Tag.ClearValue([System.Windows.Controls.Border]::BorderBrushProperty) }
    $Hint.Tag = $Field
    # A local value outranks the style's, the focused field's accent included.
    if ($Field) { $Field.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'R.DangerText') }
    if ($Focus -and $Focus.IsEnabled) {
        $null = $Focus.Focus()
        $Focus.SelectAll()
    }
}

function Hide-SearchHint($Hint) {
    if ($Hint.Visibility -ne 'Visible') { return }
    $Hint.Visibility = 'Collapsed'
    if ($Hint.Tag) { $Hint.Tag.ClearValue([System.Windows.Controls.Border]::BorderBrushProperty) }
    $Hint.Tag = $null
}

function Initialize-SearchPage($Page, $HostControl, [string]$Xaml) {
    # Built the first time its tab is chosen. The page's own buttons are wired by its Initialize-…Page.
    $root = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $Xaml))
    $HostControl.Content = $root
    $Page.Root = $root
    $prefix = $Page.Prefix
    $script:SearchPages[$prefix] = $Page

    $domainBox = $root.FindName("$($prefix)_domain")
    if ($script:showDomains) {
        foreach ($domain in @(Tr 'Tous les domaines') + $script:domainList) { $null = $domainBox.Items.Add($domain) }
        $domainBox.SelectedItem = $script:defaultDomain
    }
    else { $domainBox.Visibility = 'Collapsed' }
    $typeBox = $root.FindName("$($prefix)_search_type")
    foreach ($type in $Page.Types.Keys) { $null = $typeBox.Items.Add($type) }
    $typeBox.SelectedIndex = 0
    $typeBox.Add_SelectionChanged({
        param($box)
        $page = Get-ControlPage $box
        $type = $page.Types[[string]$box.SelectedItem]
        $query = $page.Root.FindName("$($page.Prefix)_query")
        $query.Tag = $type['Tag']
        $query.ToolTip = $type['Tip']
        Hide-SearchHint $page.Root.FindName("$($page.Prefix)_search_hint")
        Save-PageSearchChoice $page
    })
    $saved = Get-PageSearchSetting $Page
    Select-PageSearch $Page $saved.Domain $saved.Type
    $domainBox.Add_SelectionChanged({
        param($box)
        $page = Get-ControlPage $box
        Hide-SearchHint $page.Root.FindName("$($page.Prefix)_search_hint")
        Save-PageSearchChoice $page
    })
    $root.FindName("$($prefix)_query").Add_TextChanged({
        param($box)
        $page = Get-ControlPage $box
        Hide-SearchHint $page.Root.FindName("$($page.Prefix)_search_hint")
    })

    $Page.Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
    $grid = $root.FindName("$($prefix)_grid")
    $grid.ItemsSource = $Page.Rows
    $Page.View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($Page.Rows)
    $grid.Add_SelectionChanged({ param($grid) & (Get-ControlPage $grid).Action })

    $root.FindName("$($prefix)_search").Add_Click({ param($button) Invoke-PageSearch (Get-ControlPage $button) })
    $root.FindName("$($prefix)_cancel").Add_Click({ param($button) Stop-PageSearch (Get-ControlPage $button) })
    # The computers' Rechercher stays the window's default button.
    $root.FindName("$($prefix)_query").Add_KeyDown({
        param($box, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Enter) { $e.Handled = $true; Invoke-PageSearch (Get-ControlPage $box) }
    })
    $root.FindName("$($prefix)_query").Add_PreviewKeyDown({
        param($box, $e)
        if ($e.Key -eq 'Down' -and [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::None) {
            Open-PageRecentMenu (Get-ControlPage $box)
            $e.Handled = $true
        }
    })
    # Lines pasted in that one-line box stay apart: a semicolon between each keeps a name with spaces whole.
    [System.Windows.DataObject]::AddPastingHandler($root.FindName("$($prefix)_query"), [System.Windows.DataObjectPastingEventHandler]{
        param($box, $e)
        $page = Get-ControlPage $box
        if (-not $page.Types[[string]$page.Root.FindName("$($page.Prefix)_search_type").SelectedItem]['List']) { return }
        if (-not $e.DataObject.GetDataPresent([System.Windows.DataFormats]::UnicodeText)) { return }
        $text = [string]$e.DataObject.GetData([System.Windows.DataFormats]::UnicodeText)
        if ($text -notmatch '[\r\n\t]') { return }
        $joined = @($text -split '[\r\n\t]+' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join '; '
        if ($box.Text.Substring(0, $box.SelectionStart) -match '[^\s;,]\s*$') { $joined = "; $joined" }
        $data = [System.Windows.DataObject]::new()
        $data.SetData([System.Windows.DataFormats]::UnicodeText, $joined)
        $e.DataObject = $data
    })
    $root.FindName("$($prefix)_not_found_copy").Add_Click({ param($button) Copy-PageNotFound (Get-ControlPage $button) })
    $recentButton = $root.FindName("$($prefix)_recent")
    $recentButton.ContextMenu.Tag = $Page
    $recentButton.Add_Click({ param($button) Open-PageRecentMenu (Get-ControlPage $button) })
    $recentButton.Add_ContextMenuOpening({ param($button) Update-PageRecentMenu (Get-ControlPage $button) })
    # Each filter redraws the grid, slow with thousands of rows: it then waits for a pause in the typing.
    $Page.FilterTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $Page.FilterTimer.Interval = [timespan]::FromMilliseconds(200)
    $Page.FilterTimer.Tag = $Page
    $Page.FilterTimer.Add_Tick({
        param($timer)
        $timer.Stop()
        Update-PageFilter $timer.Tag
    })
    $root.FindName("$($prefix)_filter").Add_TextChanged({
        param($box)
        $page = Get-ControlPage $box
        $page.Filter = "$($box.Text)".Trim().ToLowerInvariant()
        $page.FilterTimer.Stop()
        if ($page.Rows.Count -ge 1000) { $page.FilterTimer.Start() } else { Update-PageFilter $page }
    })
    foreach ($name in "$($prefix)_details", "$($prefix)_menu_details") { $root.FindName($name).Add_Click({ param($control) Show-PageDetail (Get-ControlPage $control) }) }
    # A header has no row behind it.
    $grid.Add_MouseDoubleClick({
        param($grid, $e)
        $page = Get-ControlPage $grid
        $context = $e.OriginalSource.DataContext
        if ($context -and $context.PSObject.Properties[$page.RowProperty]) { Show-PageDetail $page }
    })
    foreach ($name in "$($prefix)_copy", "$($prefix)_menu_copy") {
        $root.FindName($name).Add_Click({ param($control) $page = Get-ControlPage $control; Copy-PageText $page $page.Copy })
    }
    $root.FindName("$($prefix)_menu_copy_rows").Add_Click({ param($control) Copy-PageRow (Get-ControlPage $control) })
    $root.FindName("$($prefix)_export").Add_Click({ param($button) Export-PageRow (Get-ControlPage $button) })
    $root.FindName("$($prefix)_show_all").Add_Click({ param($button) Show-PageAll (Get-ControlPage $button) })
    $grid.Add_PreviewKeyDown({
        param($grid, $e)
        if (Enter-GridByKey $grid $e) { return }
        if ($e.Key -eq [System.Windows.Input.Key]::C -and [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control) {
            $e.Handled = $true
            $page = Get-ControlPage $grid
            Copy-PageText $page $page.Copy
        }
        elseif ($e.Key -eq [System.Windows.Input.Key]::C -and [System.Windows.Input.Keyboard]::Modifiers -eq ([System.Windows.Input.ModifierKeys]::Control -bor [System.Windows.Input.ModifierKeys]::Shift)) {
            $e.Handled = $true
            Copy-PageRow (Get-ControlPage $grid)
        }
    })
    Initialize-GridText $grid

    $Page.Timer = [System.Windows.Threading.DispatcherTimer]::new()
    $Page.Timer.Interval = [timespan]::FromMilliseconds(40)
    $Page.Timer.Tag = $Page
    $Page.Timer.Add_Tick({ param($timer) Update-PageSearch $timer.Tag })
    Initialize-PageColumn $Page
    & $Page.Action
}

function Get-TypedSearch($Controls) {
    # To know whether someone went on typing while the search ran.
    @($Controls | Where-Object { $_ -is [System.Windows.Controls.TextBox] } | ForEach-Object { $_.Text }) -join "`n"
}

function Set-ResultFocus($Grid, $SearchControls, [string]$Typed, [switch]$SelectOnly) {
    # Nothing is selected, so no action is ready to act on a row nobody chose, but the keys go to the grid. No row stays
    # current: ↓ would go on from one out of sight. The focus stays put when the user has moved on: typing the next
    # search, or in another control, page or window. The search's button, disabled while the search runs, leaves the
    # focus nowhere. -SelectOnly: a lone result is selected.
    $Grid.UnselectAll()
    # The struct has no parameterless constructor PowerShell can call.
    $Grid.CurrentCell = [Activator]::CreateInstance([System.Windows.Controls.DataGridCellInfo])
    if (-not $Grid.Items.Count -or -not $Grid.IsVisible -or -not [System.Windows.Window]::GetWindow($Grid).IsActive) { return }
    $focus = [System.Windows.Input.Keyboard]::FocusedElement
    $inSearch = -not $focus -or $focus -is [System.Windows.Window] -or $focus -in $SearchControls -or $Grid.IsKeyboardFocusWithin
    if (-not $inSearch -or (Get-TypedSearch $SearchControls) -ne $Typed) { return }
    if ($SelectOnly -and $Grid.Items.Count -eq 1) {
        $Grid.SelectedItem = $Grid.Items[0]
        $Grid.ScrollIntoView($Grid.Items[0])
        Set-GridFocus $Grid $Grid.Items[0]
        return
    }
    $Grid.ScrollIntoView($Grid.Items[0])
    $null = $Grid.Focus()
}

function Enter-GridByKey($Grid, $e) {
    # A grid with no current cell ignores these keys: they start from the first row, or the last for ↑, Page précédente
    # and Fin. Returns whether it was one.
    if ($e.Key -notin 'Down', 'Up', 'PageDown', 'PageUp', 'Home', 'End' -or [System.Windows.Input.Keyboard]::Modifiers -ne [System.Windows.Input.ModifierKeys]::None) { return $false }
    if ($Grid.SelectedItems.Count -or -not $Grid.Items.Count) { return $false }
    if ($null -ne $Grid.CurrentItem -and $Grid.Items.Contains($Grid.CurrentItem)) { return $false }
    $item = if ($e.Key -in 'Down', 'PageDown', 'Home') { $Grid.Items[0] } else { $Grid.Items[$Grid.Items.Count - 1] }
    $Grid.SelectedItem = $item
    $Grid.ScrollIntoView($item)
    Set-GridFocus $Grid $item
    $e.Handled = $true
    $true
}

function Set-GridFocus($Grid, $Item) {
    # A grid's keys start from its current cell: on the grid itself, ↓ has nowhere to go from. A row scrolled out of
    # sight has no cell: the grid then takes the focus.
    $column = @($Grid.Columns | Where-Object { $_.Visibility -eq 'Visible' } | Sort-Object DisplayIndex)[0]
    if (-not $Item -or -not $column -or -not $Grid.Items.Contains($Item)) { $null = $Grid.Focus(); return }
    $Grid.CurrentCell = [System.Windows.Controls.DataGridCellInfo]::new($Item, $column)
    $Grid.UpdateLayout()
    $row = $Grid.ItemContainerGenerator.ContainerFromItem($Item)
    $cell = if ($row) { $column.GetCellContent($row).Parent }
    $null = if ($cell) { $cell.Focus() } else { $Grid.Focus() }
}

function Get-PageSearchControl($Page) { $Page.Root.FindName("$($Page.Prefix)_query"), $Page.Root.FindName("$($Page.Prefix)_search") }

function Invoke-PageKey($Page, $e) {
    $root = $Page.Root
    if ($e.Key -eq 'Escape' -and $Page.Search) {
        Stop-PageSearch $Page
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'F' -and [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::Control) {
        $box = $root.FindName("$($Page.Prefix)_query")
        $null = $box.Focus()
        $box.SelectAll()
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'F5' -and -not $Page.Search) {
        Invoke-PageSearch $Page
        $e.Handled = $true
    }
}

function Get-PageFilter($Page, $Type, [string]$Text, [string[]]$Entries) {
    # tests\Test-RepereAD.ps1 sends a real domain the same.
    $clause = $Type.Clause
    if ($Type['List']) { $clause += "(|$(-join @(foreach ($entry in $Entries) { & $Type.ListMatch (Get-LdapText $entry) })))" }
    elseif ($Text) { $clause += $Type.Match -f (Get-LdapText $Text) }
    $Page.Ldap -f $clause
}

function Invoke-PageSearch($Page) {
    $root = $Page.Root
    $prefix = $Page.Prefix
    $typeName = [string]$root.FindName("$($prefix)_search_type").SelectedItem
    $type = $Page.Types[$typeName]
    $queryBox = $root.FindName("$($prefix)_query")
    $text = "$($queryBox.Text)".Trim()
    $count = $root.FindName("$($prefix)_count")
    $hint = $root.FindName("$($prefix)_search_hint")
    Hide-SearchHint $hint
    $entries = @()
    $problem = if ($type.NeedsText -and -not $text) { $type.Prompt }
    if (-not $problem -and $type['List']) {
        $entries = @(& $type.List $text)
        $problem = if (-not $entries.Count) { $type.Prompt } elseif ($entries.Count -gt $script:MaxPageListEntries) { $type.TooMany -f $script:MaxPageListEntries, $entries.Count }
    }
    if ($problem) {
        Show-SearchHint $hint $problem $queryBox $root.FindName("$($prefix)_search_field") $queryBox
        return
    }
    $count.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Muted')
    $filter = Get-PageFilter $Page $type $text $entries
    $domain = if ($script:showDomains) { [string]$root.FindName("$($prefix)_domain").SelectedItem } else { $script:defaultDomain }
    $domains = @(if ($domain -eq (Tr 'Tous les domaines')) { $script:domainList } else { $domain })
    # This one replaces the one under way.
    if ($Page.Search) { Stop-PageSearch $Page }
    $state = Get-PageSearchState $Page
    Add-PageRecent $Page @{ Domain = $state.Domain; Type = $state.Type; Text = $text }

    $extra = if ($Page.Parameters) { & $Page.Parameters $type } else { @{} }
    if ($type['List']) { $extra.Entries = [string[]]$entries }
    # Kept as it was asked, for Tout afficher: the boxes may have changed by then.
    Start-PageSearch $Page @{ Filter = $filter; Domains = $domains; Extra = $extra; Type = $typeName; Text = $text; Limit = Get-SearchLimit }
}

function ConvertFrom-SavedPageSearch($Saved) {
    # $null when there's none.
    if (-not $Saved) { return }
    $Saved = $Saved | Select-Object Domain, Type, Recent
    $setting = @{ Domain = [string]$Saved.Domain; Type = [string]$Saved.Type; Recent = [System.Collections.Generic.List[object]]::new() }
    foreach ($entry in @($Saved.Recent | Where-Object { $_ } | Select-Object Domain, Type, Text)) {
        if ($setting.Recent.Count -ge $script:MaxPageRecent) { break }
        $setting.Recent.Add([ordered]@{ Domain = [string]$entry.Domain; Type = [string]$entry.Type; Text = [string]$entry.Text })
    }
    $setting
}

function Get-PageSearchSetting($Page) {
    $key = $Page.SearchSetting
    if (-not $script:PageSearchSettings[$key]) {
        $script:PageSearchSettings[$key] = @{ Domain = ''; Type = ''; Recent = [System.Collections.Generic.List[object]]::new() }
    }
    $script:PageSearchSettings[$key]
}

function Get-PageSearchState($Page) {
    # As they're saved: '*' for all the domains, the type's Id.
    $root = $Page.Root
    $domain = if ($script:showDomains) { [string]$root.FindName("$($Page.Prefix)_domain").SelectedItem } else { $script:defaultDomain }
    $type = $Page.Types[[string]$root.FindName("$($Page.Prefix)_search_type").SelectedItem]
    @{ Domain = $(if ($domain -eq (Tr 'Tous les domaines')) { '*' } else { $domain }); Type = $(if ($type) { $type.Id } else { '' }) }
}

function Save-PageSearchChoice($Page) {
    $saved = Get-PageSearchSetting $Page
    $state = Get-PageSearchState $Page
    $saved.Domain = $state.Domain
    $saved.Type = $state.Type
}

function Select-PageSearch($Page, [string]$Domain, [string]$Type) {
    # One no longer offered leaves the box as it is.
    $root = $Page.Root
    if ($script:showDomains -and $Domain) {
        $name = if ($Domain -eq '*') { Tr 'Tous les domaines' } else { $Domain }
        $box = $root.FindName("$($Page.Prefix)_domain")
        if ($box.Items.Contains($name)) { $box.SelectedItem = $name }
    }
    foreach ($key in $Page.Types.Keys) {
        if ($Type -and $Page.Types[$key].Id -eq $Type) { $root.FindName("$($Page.Prefix)_search_type").SelectedItem = $key }
    }
}

function Add-PageRecent($Page, $Entry) {
    # The same search earlier in the list is removed.
    $saved = Get-PageSearchSetting $Page
    $saved.Domain = $Entry.Domain
    $saved.Type = $Entry.Type
    $key = "$($Entry.Domain)|$($Entry.Type)|$($Entry.Text)"
    foreach ($old in @($saved.Recent)) {
        if ("$($old.Domain)|$($old.Type)|$($old.Text)" -eq $key) { $null = $saved.Recent.Remove($old) }
    }
    $saved.Recent.Insert(0, [ordered]@{ Domain = $Entry.Domain; Type = $Entry.Type; Text = $Entry.Text })
    while ($saved.Recent.Count -gt $script:MaxPageRecent) { $saved.Recent.RemoveAt($saved.Recent.Count - 1) }
    Save-SearchSetting
}

function Format-RecentPart([string]$Label, [string]$Text) {
    (Tr '{0} « {1} »') -f $Label, $Text
}

function Join-RecentSearch([object[]]$Parts, [string]$Domain) {
    # As the three pages' menus say it: Nom contient « ORD » · Description commence par « acc » — Tous les domaines.
    $text = @($Parts | Where-Object { $_ }) -join ' · '
    if ($script:showDomains) { $text += "  —  $Domain" }
    $text
}

function Set-RecentHeader($Item, [string]$Text) {
    # A text block, so an underscore in a name isn't taken for an access key. Its tooltip only opens when the text is
    # cut.
    $header = [System.Windows.Controls.TextBlock]::new()
    $header.Text = $Text
    $header.MaxWidth = 560
    $header.TextTrimming = 'CharacterEllipsis'
    $Item.Header = $header
    $Item.ToolTip = $Text
    $Item.Add_ToolTipOpening({
        param($item, $e)
        $block = $item.Header
        $typeface = [System.Windows.Media.Typeface]::new($block.FontFamily, $block.FontStyle, $block.FontWeight, $block.FontStretch)
        $formatted = [System.Windows.Media.FormattedText]::new($block.Text, [System.Globalization.CultureInfo]::CurrentUICulture, $block.FlowDirection,
                                                                $typeface, $block.FontSize, [System.Windows.Media.Brushes]::Black,
                                                                [System.Windows.Media.VisualTreeHelper]::GetDpi($block).PixelsPerDip)
        if ($formatted.WidthIncludingTrailingWhitespace -le $block.ActualWidth + 1) { $e.Handled = $true }
    })
}

function Format-PageRecent($Page, $Entry) {
    # $null for a type this version doesn't have.
    $typeName = @($Page.Types.Keys | Where-Object { $Page.Types[$_].Id -eq $Entry.Type })
    if (-not $typeName) { return }
    $type = $Page.Types[$typeName[0]]
    $parts = @(
        if ($type['List']) { (Tr 'Liste : {0}') -f (Get-ListText @(& $type['List'] $Entry.Text)) }
        elseif ($type.NeedsText -and $Entry.Text) { Format-RecentPart $typeName[0] $Entry.Text }
        else {
            # Verrouillés, Désactivés, Sans membres: their box only narrows them down, by name.
            $typeName[0]
            if ($Entry.Text) { Format-RecentPart (Tr 'Nom') $Entry.Text }
        }
    )
    Join-RecentSearch $parts $(if ($Entry.Domain -eq '*') { Tr 'Tous les domaines' } else { $Entry.Domain })
}

function Update-PageRecentMenu($Page) {
    $menu = $Page.Root.FindName("$($Page.Prefix)_recent_menu")
    $menu.Items.Clear()
    $entries = @((Get-PageSearchSetting $Page).Recent | Where-Object { Format-PageRecent $Page $_ })
    if (-not $entries.Count) {
        $empty = [System.Windows.Controls.MenuItem]::new()
        $empty.Header = Tr 'Aucune recherche récente'
        $empty.IsEnabled = $false
        $null = $menu.Items.Add($empty)
        return
    }
    foreach ($entry in $entries) {
        $item = [System.Windows.Controls.MenuItem]::new()
        Set-RecentHeader $item (Format-PageRecent $Page $entry)
        $item.Tag = $entry
        $item.Add_Click({ param($item) Use-PageRecent $item.Parent.Tag $item.Tag })
        $null = $menu.Items.Add($item)
    }
    $null = $menu.Items.Add([System.Windows.Controls.Separator]::new())
    $clear = [System.Windows.Controls.MenuItem]::new()
    $clear.Header = Tr 'Effacer les recherches récentes'
    $clear.Name = "$($Page.Prefix)_recent_clear"
    $clear.Add_Click({
        param($item)
        (Get-PageSearchSetting $item.Parent.Tag).Recent.Clear()
        Save-SearchSetting
    })
    $null = $menu.Items.Add($clear)
}

function Open-PageRecentMenu($Page) {
    Update-PageRecentMenu $Page
    $menu = $Page.Root.FindName("$($Page.Prefix)_recent_menu")
    $menu.PlacementTarget = $Page.Root.FindName("$($Page.Prefix)_search_field")
    $menu.Placement = 'Bottom'
    $menu.IsOpen = $true
}

function Use-PageRecent($Page, $Entry) {
    Select-PageSearch $Page $Entry.Domain $Entry.Type
    $Page.Root.FindName("$($Page.Prefix)_query").Text = $Entry.Text
    Invoke-PageSearch $Page
}

function Show-PageAll($Page) {
    # Tout afficher: as it was asked, without the limit.
    if ($Page.Search -or -not $Page.LastRequest) { return }
    $request = $Page.LastRequest.Clone()
    $request.Limit = 0
    $request.KeepFilters = $true
    Start-PageSearch $Page $request
}

function Start-PageSearch($Page, $Request) {
    $root = $Page.Root
    $prefix = $Page.Prefix
    $root.FindName("$($prefix)_count").SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Muted')
    $Page.Search = @{ Typed = Get-TypedSearch (Get-PageSearchControl $Page); Jobs = @(); Request = $Request; Domains = $Request.Domains; Watch = [System.Diagnostics.Stopwatch]::StartNew(); Type = $Request.Type; Text = $Request.Text; Limit = $Request.Limit; KeepFilters = [bool]$Request['KeepFilters']
                      Entries = @(if ($Request.Extra['Entries']) { $Request.Extra['Entries'] }) }
    Start-PageJob $Page
    Set-PageSearching $Page $true
    $root.FindName("$($prefix)_show_all").Visibility = 'Collapsed'
    $root.FindName("$($prefix)_not_found").Visibility = 'Collapsed'
    $root.FindName("$($prefix)_count").Text = Tr 'Recherche…'
    $root.FindName("$($prefix)_time").Text = ''
    Set-SearchTimingTip $root.FindName("$($prefix)_time") $null
    $Page.Timer.Start()
}

function Start-PageJob($Page) {
    # The runspaces may still be loading the AD module right after start.
    $current = $Page.Search
    if ($current.Jobs.Count -or $script:searchPool.RunspacePoolStateInfo.State -ne 'Opened') { return }
    $request = $current.Request
    $current.Jobs = @(foreach ($searched in $request.Domains) {
        $shell = [powershell]::Create()
        $shell.RunspacePool = $script:searchPool
        $clock = New-SearchClock
        $null = $shell.AddScript($Page.Script).AddParameters(@{ Domain = $searched; LdapFilter = $request.Filter; RowBuilder = $script:rowBuilderScript; Limit = $request.Limit; Clock = $clock } + $request.Extra)
        @{ Domain = $searched; Shell = $shell; Handle = $shell.BeginInvoke(); Cancelled = $false; TimedOut = $false; Clock = $clock }
    })
}

function Set-PageSearching($Page, [bool]$Searching) {
    $Page.Root.FindName("$($Page.Prefix)_search").IsEnabled = -not $Searching
    $Page.Root.FindName("$($Page.Prefix)_cancel").Visibility = ConvertTo-Visibility $Searching
}

function Update-PageSearch($Page) {
    # On each tick of the page's timer.
    Remove-StoppedJob
    $search = $Page.Search
    # The timer goes on only to dispose of the cancelled jobs still ending.
    if (-not $search) {
        if (-not $script:search.Stopping.Count) { $Page.Timer.Stop() }
        return
    }
    if ($script:searchPool.RunspacePoolStateInfo.State -eq 'Broken') {
        $Page.Timer.Stop()
        $Page.Search = $null
        Set-PageSearching $Page $false
        $count = $Page.Root.FindName("$($Page.Prefix)_count")
        $count.Text = (Tr 'Erreur : recherche impossible ({0})') -f $script:searchPool.RunspacePoolStateInfo.Reason.Message
        $count.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.DangerText')
        return
    }
    Start-PageJob $Page
    # The others' rows don't wait for it.
    Stop-SilentSearch $search.Jobs
    if (-not $search.Jobs.Count -or @($search.Jobs | Where-Object { -not $_.Handle.IsCompleted -and -not $_['TimedOut'] }).Count) { return }
    Complete-PageSearch $Page
    if ($script:search.Stopping.Count) { $Page.Timer.Start() }
}

function Stop-PageSearch($Page) {
    # Those that have answered are shown.
    $search = $Page.Search
    if (-not $search) { return }
    foreach ($job in $search.Jobs) {
        if (-not $job.Handle.IsCompleted -and -not $job['TimedOut']) {
            $job.Cancelled = $true
            # Not waited for: a query stuck on an unreachable DC may only end on its own.
            $null = $job.Shell.BeginStop($null, $null)
            $script:search.Stopping.Add($job)
        }
    }
    Complete-PageSearch $Page
    if ($script:search.Stopping.Count) { $Page.Timer.Start() }
}

function Format-SearchTiming([string]$Domain, $Timing, [string]$Format) {
    # One line of the search time's tooltip, for screen readers.
    $culture = Get-TextCulture
    if (-not $Format) { $Format = Tr '{0} : AD {1} ms, lignes {2} ms ({3} ordinateurs)' }
    $Format -f $Domain, ([long]$Timing.Query).ToString('N0', $culture), ([long]$Timing.Rows).ToString('N0', $culture), ([int]$Timing.Count).ToString('N0', $culture)
}

function Get-SearchTimingTable([System.Collections.IDictionary]$Timings, [long]$GridTime, $Words) {
    # Where the time went, as a table: one sentence per domain read poorly with long domain names (#334). $Words: the
    # page's PageCountTexts, $null for the computers. Lines: the same as sentences, for screen readers.
    $culture = Get-TextCulture
    $format = if ($Words) { $Words.Timing }
    $column = if ($Words) { $Words.Column } else { Tr 'Ordinateurs' }
    $domains = [System.Collections.Generic.List[object]]::new()
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($domain in $Timings.Keys) {
        $timing = $Timings[$domain]
        $domains.Add([pscustomobject]@{
            Name  = $domain
            Cells = @("$(([long]$timing.Query).ToString('N0', $culture)) ms", "$(([long]$timing.Rows).ToString('N0', $culture)) ms", ([int]$timing.Count).ToString('N0', $culture))
        })
        $lines.Add((Format-SearchTiming $domain $timing $format))
    }
    $grid = "$($GridTime.ToString('N0', $culture)) ms"
    $lines.Add(((Tr 'Grille : {0} ms') -f $GridTime.ToString('N0', $culture)))
    [pscustomobject]@{ Columns = @('AD', (Tr 'Lignes'), $column); Domains = $domains.ToArray(); Grid = $grid; Lines = $lines.ToArray() }
}

function Add-SearchTimingCell($Table, [string]$Text, [int]$Row, [int]$Column) {
    $cell = [System.Windows.Controls.TextBlock]::new()
    $cell.Text = $Text
    $cell.Margin = if ($Column) { '16,1,0,1' } else { '0,1,0,1' }
    if ($Column) { $cell.HorizontalAlignment = 'Right' }
    [System.Windows.Controls.Grid]::SetRow($cell, $Row)
    [System.Windows.Controls.Grid]::SetColumn($cell, $Column)
    $null = $Table.Children.Add($cell)
    $cell
}

function New-SearchTimingTip($Table) {
    # Wider than Fluent's 320 at most: the columns would leave the names hardly any room.
    $grid = [System.Windows.Controls.Grid]::new()
    $columns = 1 + $Table.Columns.Count
    for ($i = 0; $i -lt $columns; $i++) { $grid.ColumnDefinitions.Add([System.Windows.Controls.ColumnDefinition]@{ Width = [System.Windows.GridLength]::Auto }) }
    for ($i = 0; $i -lt $Table.Domains.Count + 3; $i++) { $grid.RowDefinitions.Add([System.Windows.Controls.RowDefinition]@{ Height = [System.Windows.GridLength]::Auto }) }
    for ($i = 0; $i -lt $Table.Columns.Count; $i++) {
        $header = Add-SearchTimingCell $grid $Table.Columns[$i] 0 ($i + 1)
        $header.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Muted')
    }
    $row = 1
    foreach ($domain in $Table.Domains) {
        # A zero-width space after each dot, where a long name may wrap.
        $name = Add-SearchTimingCell $grid ($domain.Name -replace '\.', ".$([char]0x200B)") $row 0
        $name.MaxWidth = 300
        $name.TextWrapping = 'Wrap'
        for ($i = 0; $i -lt $domain.Cells.Count; $i++) { $null = Add-SearchTimingCell $grid $domain.Cells[$i] $row ($i + 1) }
        $row++
    }
    $line = [System.Windows.Controls.Border]::new()
    $line.Height = 1
    $line.Margin = '0,4,0,4'
    $line.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'R.Border')
    [System.Windows.Controls.Grid]::SetRow($line, $row)
    [System.Windows.Controls.Grid]::SetColumnSpan($line, $columns)
    $null = $grid.Children.Add($line)
    $null = Add-SearchTimingCell $grid (Tr 'Grille') ($row + 1) 0
    $null = Add-SearchTimingCell $grid $Table.Grid ($row + 1) 1
    $tip = [System.Windows.Controls.ToolTip]::new()
    $tip.MaxWidth = 640
    $tip.Content = $grid
    $tip
}

function Set-SearchTimingTip($Target, $Table) {
    # Screen readers (and the UI tests) can't read a table: its lines are given as the help text.
    $Target.ToolTip = if ($Table) { New-SearchTimingTip $Table } else { $null }
    if ($Table) { [System.Windows.Automation.AutomationProperties]::SetHelpText($Target, ($Table.Lines -join "`n")) }
    else { $Target.ClearValue([System.Windows.Automation.AutomationProperties]::HelpTextProperty) }
}

function Complete-PageSearch($Page) {
    $search = $Page.Search
    $Page.Timer.Stop()
    $Page.Search = $null
    $search.Watch.Stop()
    $found = [System.Collections.Generic.List[object]]::new()
    $errors = [ordered]@{}
    $truncated = [System.Collections.Generic.List[string]]::new()
    $words = $script:PageCountTexts[$Page.Prefix]
    $timings = [ordered]@{}
    # A list's entries that some domain's rows matched.
    $matched = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $timedOut = [System.Collections.Generic.List[string]]::new()
    foreach ($job in $search.Jobs) {
        if ($job['TimedOut']) {
            $errors[$job.Domain] = Get-SearchTimeoutText
            $timedOut.Add($job.Domain)
            continue
        }
        if ($job.Cancelled) {
            $errors[$job.Domain] = Tr 'recherche annulée'
            continue
        }
        try {
            $answer = @($job.Shell.EndInvoke($job.Handle))[0]
            if ($answer.Error) { $errors[$job.Domain] = $answer.Error } else { foreach ($row in $answer.Rows) { $found.Add($row) } }
            foreach ($entry in @($answer.Matched)) { if ($entry) { $null = $matched.Add($entry) } }
            if ($answer.Truncated) { $truncated.Add($job.Domain) }
            if ($answer.Timing) { $timings[$job.Domain] = $answer.Timing }
        }
        catch { $errors[$job.Domain] = $_.Exception.Message }
        finally { $job.Shell.Dispose() }
    }
    $shownIn = [System.Diagnostics.Stopwatch]::StartNew()
    $root = $Page.Root
    $prefix = $Page.Prefix
    Set-PageSearching $Page $false
    # Stopped before any domain answered: the previous rows stay, with the search Tout afficher runs again (#235).
    if (-not @($search.Jobs | Where-Object { -not $_.Cancelled }).Count) {
        $root.FindName("$($prefix)_time").Text = Tr 'recherche annulée'
        if ($Page.Truncated) {
            Update-PageNotFound $Page
            Update-PageCount $Page
        }
        else { $root.FindName("$($prefix)_count").Text = '' }
        return
    }
    $Page.LastRequest = $search.Request
    if (-not $search.KeepFilters -and $Page.ColumnFilter.Active.Count) { Clear-ColumnFilter $Page.ColumnFilter }
    # A domain may have answered before their delete (Remove-UserPageRow).
    if ($search['Removed']) { $found = @($found | Where-Object { -not $search.Removed.Contains("$($_.Domain)|$($_.DistinguishedName)") }) }
    # What was changed meanwhile (Sync-PageRow) wins over what was read.
    if ($search['Changes']) {
        foreach ($row in $found) {
            $changes = $search.Changes["$($row.Domain)|$($row.DistinguishedName)"]
            if ($changes) { foreach ($name in $changes.Keys) { $row.$name = $changes[$name] } }
        }
    }
    Set-PageRow $Page @($found | Sort-Object Name)
    $Page.MultiDomain = $search.Domains.Count -gt 1
    Update-PageColumn $Page
    $scope = if ($search.Domains.Count -gt 1) { (Tr 'dans {0} domaines') -f $search.Domains.Count } else { (Tr 'dans {0}') -f $search.Domains[0] }
    $scopeText = $Page.Types[$search.Type]['ScopeText']
    if ($scopeText) { $scope += ", $scopeText" }
    $root.FindName("$($prefix)_scope").Text = $scope
    $Page.Errors = $errors
    $Page.TimedOut = @($timedOut)
    $Page.Truncated = @{ Domains = @($truncated); Limit = $search.Limit; MultiDomain = $search.Domains.Count -gt 1 }
    # A list says its entries not found above the grid instead.
    $Page.EmptyText = if ($search.Text -and -not $search.Entries.Count) { $words.NoneFor -f $search.Text } else { $words.None }
    $Page.NotFound = @($search.Entries | Where-Object { -not $matched.Contains($_) })
    # Those entries may be in a domain that failed or was stopped: the banner says so (#236).
    $Page.Unanswered = @($errors.Keys)
    Update-PageNotFound $Page
    Update-PageCount $Page
    Set-ResultFocus $root.FindName("$($prefix)_grid") (Get-PageSearchControl $Page) $search.Typed -SelectOnly:([bool]$Page['SelectSingle'])
    & $Page.Action
    $time = $root.FindName("$($prefix)_time")
    $time.Text = (Tr 'en {0} ms') -f $search.Watch.ElapsedMilliseconds.ToString('N0', (Get-TextCulture))
    Set-SearchTimingTip $time (Get-SearchTimingTable $timings $shownIn.ElapsedMilliseconds $words)
}

function Set-PageRow($Page, [object[]]$Rows) {
    # All at once: added one by one, the view would filter and sort at each. The grid forgets its filter and sort when
    # it gets new rows.
    $grid = $Page.Root.FindName("$($Page.Prefix)_grid")
    $old = $Page.View
    # Taken now: the grid empties the old view's sorts as soon as it has other rows.
    $sorts = @($old.SortDescriptions)
    $Page.Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new([object[]]$Rows)
    $grid.ItemsSource = $Page.Rows
    $Page.View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($Page.Rows)
    # The old filter may be a set of the old rows (Set-PageViewFilter).
    if ($Page.Prefix -in $script:FixedRowPages) { $null = Set-PageViewFilter $Page } else { $Page.View.Filter = $old.Filter }
    foreach ($sort in $sorts) {
        $Page.View.SortDescriptions.Add($sort)
        foreach ($column in $grid.Columns) {
            if ($column.SortMemberPath -eq $sort.PropertyName) { $column.SortDirection = $sort.Direction }
        }
    }
}

function Sync-PageRow($Page, $Row, [string[]]$Properties) {
    # A change made to a copy of a row, on the page's rows of the same object, whichever search showed them, and on
    # those of a search under way, which may have read it before the change.
    $key = "$($Row.Domain)|$($Row.DistinguishedName)"
    $same = @(if ($Page['Rows']) { foreach ($other in $Page.Rows) { if ("$($other.Domain)|$($other.DistinguishedName)" -eq $key) { $other } } })
    $search = $Page['Search']
    # The copy may lack some values the page's rows have: not read when nobody needs them.
    if (-not $same.Count -and -not $search) { return }
    $values = [ordered]@{}
    foreach ($name in $Properties) { $values[$name] = $Row.$name }
    foreach ($shown in $same) { foreach ($name in $values.Keys) { $shown.$name = $values[$name] } }
    if (-not $search) { return }
    if (-not $search['Changes']) { $search.Changes = @{} }
    if (-not $search.Changes[$key]) { $search.Changes[$key] = [ordered]@{} }
    foreach ($name in $values.Keys) { $search.Changes[$key][$name] = $values[$name] }
}

function Get-SearchLimitText($Truncated) {
    # « limite de 2 000 atteinte », or $null.
    if (-not $Truncated -or -not @($Truncated.Domains).Count) { return }
    $limit = ([int]$Truncated.Limit).ToString('N0', (Get-TextCulture))
    $text = (Tr 'limite de {0} atteinte') -f $limit
    if ($Truncated.MultiDomain) { $text += " ($(@($Truncated.Domains) -join ', '))" }
    (Tr '{0} : précisez la recherche pour les voir tous') -f $text
}

function Update-PageCount($Page) {
    $root = $Page.Root
    $shown = @($Page.View).Count
    $total = $Page.Rows.Count
    $words = $script:PageCountTexts[$Page.Prefix]
    $text = if ($total -eq 1) { $words.One } else { $words.Many -f $total }
    if ($shown -ne $total) { $text = (Tr '{0} sur {1}') -f $shown, $text }
    $errors = $Page.Errors
    $count = $root.FindName("$($Page.Prefix)_count")
    $limited = Get-SearchLimitText $Page.Truncated
    if ($limited) { $text += " · $limited" }
    if ($errors -and $errors.Count) {
        # Apart from those that failed: they may answer if searched again.
        $late = @($Page['TimedOut'] | Where-Object { $_ })
        $failed = @($errors.Keys | Where-Object { $late -notcontains $_ })
        $parts = @(
            if ($failed.Count) { (Tr '(erreur : {0})') -f ($failed -join ', ') }
            if ($late.Count) { (Tr '(sans réponse : {0})') -f ($late -join ', ') }
        )
        $text += ' ' + ($parts -join ' ')
        $count.ToolTip = ConvertTo-FrenchError (@($errors.Keys | ForEach-Object { (Tr '{0} : {1}') -f $_, $errors[$_] }) -join "`n")
        $count.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.DangerText')
    }
    else {
        $count.ToolTip = $null
        $count.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $(if ($limited) { 'R.WarnText' } else { 'R.Muted' }))
    }
    $root.FindName("$($Page.Prefix)_show_all").Visibility = if ($limited) { 'Visible' } else { 'Collapsed' }
    $count.Text = $text
    $root.FindName("$($Page.Prefix)_empty").Visibility = if ($shown) { 'Collapsed' } else { 'Visible' }
    if (-not $shown -and ($total -or $Page['EmptyText'])) {
        $root.FindName("$($Page.Prefix)_empty_text").Text = if ($total) { $words.Filtered } else { $Page.EmptyText }
    }
    $root.FindName("$($Page.Prefix)_export").IsEnabled = $shown -gt 0
}

function Update-PageNotFound($Page) {
    # The entries no domain had, as many as fit on the banner's line, then how many more (Copier copies them all).
    # Unanswered: the domains where they may be after all.
    $notFound = @($Page.NotFound)
    $root = $Page.Root
    $root.FindName("$($Page.Prefix)_not_found").Visibility = if ($notFound.Count) { 'Visible' } else { 'Collapsed' }
    if (-not $notFound.Count) { return }
    $block = $root.FindName("$($Page.Prefix)_not_found_text")
    # Fitted again whenever the banner's width changes.
    if ($null -eq $block.Tag) { $block.Add_SizeChanged({ param($sender, $e) if ($e.WidthChanged) { Set-NotFoundText $sender } }) }
    $block.Tag = @{ NotFound = $notFound; Unanswered = @($Page.Unanswered | Where-Object { $_ }) }
    Set-NotFoundText $block
}

function Get-NotFoundText([string[]]$NotFound, [string[]]$Unanswered, [int]$Shown) {
    # « 3 introuvables : a, b (+1) · sans réponse de nord.demo.local ».
    $listed = Get-ListText $NotFound $Shown
    $text = if ($NotFound.Count -eq 1) { (Tr '1 introuvable : {0}') -f $listed } else { (Tr '{0} introuvables : {1}') -f $NotFound.Count, $listed }
    if ($Unanswered.Count) { $text += ' · ' + ((Tr 'sans réponse de {0}') -f ($Unanswered -join ', ')) }
    $text
}

function Set-NotFoundText($Block) {
    # At least one, trimmed with an ellipsis in a very narrow window. Not laid out yet: every entry, until its width is
    # known.
    $notFound = @($Block.Tag.NotFound)
    $unanswered = @($Block.Tag.Unanswered)
    $width = $Block.ActualWidth
    if ($width -le 0) {
        $Block.Text = Get-NotFoundText $notFound $unanswered $notFound.Count
        return
    }
    $typeface = [System.Windows.Media.Typeface]::new($Block.FontFamily, $Block.FontStyle, $Block.FontWeight, $Block.FontStretch)
    $pixelsPerDip = [System.Windows.Media.VisualTreeHelper]::GetDpi($Block).PixelsPerDip
    $culture = [System.Globalization.CultureInfo]::CurrentUICulture
    $fits = {
        param([int]$Shown)
        $formatted = [System.Windows.Media.FormattedText]::new((Get-NotFoundText $notFound $unanswered $Shown), $culture, $Block.FlowDirection, $typeface,
                                                                $Block.FontSize, [System.Windows.Media.Brushes]::Black, $pixelsPerDip)
        $formatted.WidthIncludingTrailingWhitespace -le $width - 1
    }
    # The most that fit, by halves: one more entry always makes the text longer.
    $low = 1
    $high = $notFound.Count
    while ($low -lt $high) {
        $middle = [int][math]::Ceiling(($low + $high) / 2)
        if (& $fits $middle) { $low = $middle } else { $high = $middle - 1 }
    }
    $Block.Text = Get-NotFoundText $notFound $unanswered $low
}

function Show-CopyFailure {
    # Set-ClipboardText said $false.
    Show-ActionNotice (Tr 'Copie impossible') (Tr '✖ le presse-papiers est occupé par un autre programme')
}

function Copy-PageNotFound($Page) {
    $notFound = @($Page.NotFound)
    if (-not $notFound.Count) { return }
    if (-not (Set-ClipboardText ($notFound -join [Environment]::NewLine))) { Show-CopyFailure; return }
    Show-ActionNotice (Tr 'Copié dans le presse-papiers') $(if ($notFound.Count -eq 1) { "✔ $($notFound[0])" } else { (Tr '✔ {0} {1} copiés') -f $notFound.Count, (Tr 'introuvables') })
}

function Protect-SpreadsheetText([object[]]$Values) {
    # A value Excel would read as a formula stays text, behind an apostrophe: AD's data can start with =, and Excel
    # evaluates pasted text as if it were typed. The others keep their type, as Exporter writes the dates in the
    # culture's way. One array, by index: sent down the pipeline, a $null or a list would shift the others.
    $protected = [object[]]::new($Values.Count)
    for ($i = 0; $i -lt $Values.Count; $i++) {
        $protected[$i] = $Values[$i]
        if ("$($Values[$i])" -match '^[=+\-@\t\r\n]') { $protected[$i] = "'$($Values[$i])" }
    }
    , $protected
}

function ConvertTo-CellText([object[]]$Values) {
    # Values on their way to the clipboard, for Excel, as text: a line break or a tab in one would make it two rows or two
    # columns once pasted, and a formula would be evaluated (behind an apostrophe, as Protect-SpreadsheetText puts it).
    # The operators take all the values at once: a row's (Format-RowLine) or a whole column's (Get-RowClipboardText).
    , ([string[]]@(foreach ($value in $Values) { "$value" }) -replace '^(?=[=+\-@\t\r\n])', "'" -replace '\s*[\r\n\t]+\s*', ' ')
}

function Format-RowLine([object[]]$Values) {
    (ConvertTo-CellText $Values) -join "`t"
}

filter Protect-CsvValue {
    $properties = @($_.PSObject.Properties)
    $values = [object[]]::new($properties.Count)
    for ($i = 0; $i -lt $properties.Count; $i++) { $values[$i] = $properties[$i].Value }
    $values = Protect-SpreadsheetText $values
    for ($i = 0; $i -lt $properties.Count; $i++) { $properties[$i].Value = $values[$i] }
    $_
}

function Get-ExportField($Columns, [System.Collections.IDictionary]$Fields = @{}, [object[]]$Last = @()) {
    # What Exporter writes and Copier les lignes copies, on every page: the columns shown, in the order shown, under
    # their headers. A column writes the property it sorts by, except those in $Fields (by key), whose grid text isn't
    # the whole value: each gives the fields it writes instead (Header; Value: a property or a script block given the
    # row; and, where a long list needs it, Values: a script block given all the rows, for the same values at once).
    # $Last: written after them whatever is shown, for what tells a row apart.
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($column in @($Columns | Where-Object { "$($_.Visibility)" -eq 'Visible' } | Sort-Object { [int]$_.DisplayIndex })) {
        $key = [string]$column.SortMemberPath
        $specs = if ($null -ne $Fields -and $Fields.Contains($key)) { $Fields[$key] } else { @{ Value = $key } }
        foreach ($spec in @($specs)) { $list.Add(@{ Header = $(if ($spec['Header']) { [string]$spec['Header'] } else { [string]$column.Header }); Value = $spec['Value']; Values = $spec['Values'] }) }
    }
    foreach ($spec in @($Last)) {
        if ($spec -and -not @($list | Where-Object { $_.Header -eq $spec['Header'] }).Count) { $list.Add(@{ Header = [string]$spec['Header']; Value = $spec['Value'] }) }
    }
    , $list.ToArray()
}

function ConvertTo-ExportRow($Rows, [object[]]$Fields) {
    foreach ($row in @($Rows)) {
        $line = [ordered]@{}
        foreach ($field in $Fields) { $line[$field.Header] = if ($field.Value -is [scriptblock]) { & $field.Value $row } else { $row.($field.Value) } }
        [pscustomobject]$line
    }
}

function Get-RowColumn($Rows, [object[]]$Fields) {
    # What ConvertTo-ExportRow writes, as columns: each header with an array of its values, one a row. With no object made
    # and no function called for each row: 10,000 leases took a second.
    $list = @($Rows)
    # A header given twice is one column, with the last one's value, as in a row of the export.
    $byHeader = [ordered]@{}
    foreach ($field in $Fields) { $byHeader[$field.Header] = $field }
    foreach ($entry in $byHeader.GetEnumerator()) {
        $value = $entry.Value.Value
        $all = $entry.Value['Values']
        $values = [object[]]::new($list.Count)
        $i = 0
        if ($all) { foreach ($each in & $all $list) { $values[$i++] = $each } }
        elseif ($value -is [scriptblock]) { foreach ($row in $list) { $values[$i++] = & $value $row } }
        else { foreach ($row in $list) { $values[$i++] = $row.$value } }
        [pscustomobject]@{ Header = $entry.Key; Values = $values }
    }
}

function Join-RowColumn([object[]]$Columns, [int]$Count, [string]$Separator) {
    # The lines of $Count rows from the texts of their columns, an array each. All the texts, each with what follows it, are
    # joined once, not a line at a time.
    $width = 2 * $Columns.Count
    if (-not $Count -or -not $width) { return '' }
    $parts = [string[]]::new($width * $Count)
    for ($c = 0; $c -lt $Columns.Count; $c++) {
        $after = if ($c -lt $Columns.Count - 1) { $Separator } else { [Environment]::NewLine }
        $at = 2 * $c
        foreach ($text in $Columns[$c]) {
            $parts[$at] = $text
            $parts[$at + 1] = $after
            $at += $width
        }
    }
    # No line break after the last one.
    $parts[-1] = ''
    [string]::Concat($parts)
}

function Get-RowClipboardText($Rows, [object[]]$Fields) {
    # Without the header: a paste goes under the rows already there.
    $list = @($Rows)
    $columns = @(foreach ($column in Get-RowColumn $list $Fields) { , (ConvertTo-CellText $column.Values) })
    Join-RowColumn $columns $list.Count "`t"
}

function ConvertTo-CsvText([string[]]$Texts, [char]$Delimiter) {
    # Texts as ConvertTo-Csv -UseQuotes AsNeeded writes them: in quotes when they hold a quote, the delimiter or a line feed.
    $special = '["\n]|' + [regex]::Escape($Delimiter)
    if (@($Texts -match $special).Count) {
        for ($i = 0; $i -lt $Texts.Count; $i++) {
            if ($Texts[$i] -match $special) { $Texts[$i] = '"' + $Texts[$i].Replace('"', '""') + '"' }
        }
    }
    , $Texts
}

function ConvertTo-RowCsv($Rows, [object[]]$Fields, [char]$Delimiter) {
    # Exporter's file for one row or more, as one text: what ConvertTo-ExportRow | Protect-CsvValue | ConvertTo-Csv -UseQuotes
    # AsNeeded gives, a column at a time. $null when a value isn't a text, which ConvertTo-Csv writes in ways of its own.
    $list = @($Rows)
    $columns = @(Get-RowColumn $list $Fields)
    foreach ($column in $columns) {
        foreach ($value in $column.Values) { if ($null -ne $value -and $value -isnot [string]) { return $null } }
    }
    $texts = @(foreach ($column in $columns) {
            # Never a formula, as Protect-SpreadsheetText has it.
            , (ConvertTo-CsvText ([string[]]$column.Values -replace '^(?=[=+\-@\t\r\n])', "'") $Delimiter)
        })
    $header = (ConvertTo-CsvText @($columns | ForEach-Object Header) $Delimiter) -join $Delimiter
    $count = $list.Count
    if ($texts.Count -eq 1) {
        # ConvertTo-Csv writes no line with nothing on it: an empty value's, when it's alone.
        $filled = [string[]]@($texts[0] -ne '')
        $texts = @(, $filled)
        $count = $filled.Count
    }
    if (-not $count) { return $header }
    $header + [Environment]::NewLine + (Join-RowColumn $texts $count $Delimiter)
}

function ConvertTo-ExportCsv($Rows, [object[]]$Fields) {
    # What Exporter writes on every page, with the culture's list separator.
    $delimiter = (Get-Culture).TextInfo.ListSeparator
    $text = ConvertTo-RowCsv $Rows $Fields $delimiter
    if ($null -ne $text) { return $text }
    ConvertTo-ExportRow $Rows $Fields | Protect-CsvValue | ConvertTo-Csv -Delimiter $delimiter -UseQuotes AsNeeded
}

function Get-PageExportField($Page) {
    Get-ExportField $Page.Root.FindName("$($Page.Prefix)_grid").Columns $Page.Export.Fields $Page.Export.Last
}

function Copy-PageRow($Page) {
    $selected = Get-PageSelection $Page
    if (-not $selected.Count) { return }
    if (-not (Set-ClipboardText (Get-RowClipboardText $selected (Get-PageExportField $Page)))) { Show-CopyFailure; return }
    Show-ActionNotice (Tr 'Copié dans le presse-papiers') $(if ($selected.Count -eq 1) { Tr '✔ 1 ligne copiée' } else { (Tr '✔ {0} lignes copiées') -f $selected.Count })
}

function Export-PageRow($Page) {
    # As CSV for French Excel: UTF-8 with a BOM, the culture's list separator, exact dates.
    $rows = @(foreach ($row in $Page.View) { $row })
    if (-not $rows.Count) { return }
    $export = $Page.Export
    $path = Get-TestHook EXPORT_PATH
    if (-not $path) {
        $dialog = [Microsoft.Win32.SaveFileDialog]::new()
        $dialog.Title = $export.Title
        $dialog.Filter = Tr 'Fichiers CSV (*.csv)|*.csv'
        # In the Gregorian calendar whatever the culture's (-f would write 2569 in th-TH), so exports sort by name.
        $dialog.FileName = [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $export.FileName, (Get-Date))
        $dialog.InitialDirectory = [Environment]::GetFolderPath('MyDocuments')
        if (-not $dialog.ShowDialog($script:win)) { return }
        $path = $dialog.FileName
    }
    $time = $Page.Root.FindName("$($Page.Prefix)_time")
    try {
        Set-Content -LiteralPath $path -Value (ConvertTo-ExportCsv $rows (Get-PageExportField $Page)) -Encoding utf8BOM -ErrorAction Stop
        $time.Text = if ($rows.Count -eq 1) { Tr '· 1 ligne exportée' } else { (Tr '· {0} lignes exportées') -f $rows.Count }
        Set-SearchTimingTip $time $null
        $time.ToolTip = $path
    }
    catch {
        Show-Dialog -Title $export.Title -Icon 'xcircle' -Tone 'danger' -Message ((Tr "Impossible d'enregistrer {0} : {1}") -f $path, $_.Exception.Message)
    }
}

function Get-PageSelection($Page) {
    # A copy: actions change the rows. Copied at once: Ctrl+A in a DHCP scope selects 65,000.
    $items = $Page.Root.FindName("$($Page.Prefix)_grid").SelectedItems
    $rows = [object[]]::new($items.Count)
    $items.CopyTo($rows, 0)
    , $rows
}

function Show-PageDetail($Page) {
    $selected = Get-PageSelection $Page
    if ($selected.Count -ne 1) { return }
    & $Page.Detail $selected[0] $script:win $script:windowIcon
}

function Copy-PageText($Page, [string]$Property) {
    # The rows without one are left out. The selection held first: piped as it comes, the list would go through as one
    # object.
    $selected = Get-PageSelection $Page
    $selected = @($selected | Where-Object { "$($_.$Property)" })
    if (-not $selected.Count) { return }
    if (-not (Set-ClipboardText (@($selected | ForEach-Object { $_.$Property }) -join [Environment]::NewLine))) { Show-CopyFailure; return }
    Show-ActionNotice (Tr 'Copié dans le presse-papiers') $(if ($selected.Count -eq 1) { "✔ $($selected[0].$Property)" } else { (Tr '✔ {0} {1} copiés') -f $selected.Count, $Page.Copied[$Property] })
}

function Initialize-PageColumn($Page) {
    # Kept in apparence.json ($Page.Setting). A column's key is its SortMemberPath. Nom is always shown; Domaine only
    # after a search of several domains.
    $columns = $Page.Columns
    $prefix = $Page.Prefix
    $grid = $Page.Root.FindName("$($prefix)_grid")
    $grid.CanUserReorderColumns = $true
    Register-ColumnResize $grid
    $columns.Menu = [System.Windows.Controls.ContextMenu]::new()
    $columns.Menu.Tag = $Page
    foreach ($column in $grid.Columns) {
        $columns.ByKey[$column.SortMemberPath] = $column
        $columns.Shown[$column.SortMemberPath] = $column.SortMemberPath -notin $Page.Hidden
    }
    foreach ($key in $columns.ByKey.Keys) {
        if ($key -eq 'Name' -or ($key -eq 'Domain' -and -not $script:showDomains)) { continue }
        $item = [System.Windows.Controls.MenuItem]::new()
        $item.Header = [string]$columns.ByKey[$key].Header
        $item.Name = "$($prefix)_column_$key"
        $item.Tag = $key
        $item.IsCheckable = $true
        $item.StaysOpenOnClick = $true
        $toggled = {
            param($item)
            $page = $item.Parent.Tag
            if ($page.Columns.Updating) { return }
            $page.Columns.Shown[$item.Tag] = $item.IsChecked
            Update-PageColumn $page
        }
        $item.Add_Checked($toggled)
        $item.Add_Unchecked($toggled)
        $columns.Items[$key] = $item
        $null = $columns.Menu.Items.Add($item)
    }
    $null = $columns.Menu.Items.Add([System.Windows.Controls.Separator]::new())
    $reset = [System.Windows.Controls.MenuItem]::new()
    $reset.Header = Tr 'Réinitialiser les colonnes'
    $reset.Name = "$($prefix)_column_reset"
    $reset.Add_Click({ param($item) Set-PageColumnLayout $item.Parent.Tag $item.Parent.Tag.Columns.Default })
    $null = $columns.Menu.Items.Add($reset)
    $headerStyle = [System.Windows.Style]::new([System.Windows.Controls.Primitives.DataGridColumnHeader], $grid.ColumnHeaderStyle)
    $headerStyle.Setters.Add([System.Windows.Setter]::new([System.Windows.FrameworkElement]::ContextMenuProperty, $columns.Menu))
    $grid.ColumnHeaderStyle = $headerStyle
    $Page.ColumnFilter = Initialize-ColumnFilter -Grid $grid -Prefix "$($prefix)_" -Specs (& $Page.FilterSpecs) -Toggle $Page.Root.FindName("$($prefix)_column_filters") `
        -Menu $columns.Menu -Setting $Page.SearchSetting -Holder $Page -QueryKey 'Filter' -OnChange { param($state) Update-PageFilter $state.Holder }
    $Page.RowFilter = New-RowFilter $Page.ColumnFilter
    $null = Set-PageViewFilter $Page
    $button = $Page.Root.FindName("$($prefix)_columns")
    $button.ContextMenu = $columns.Menu
    $button.Add_Click({ param($control) Open-ButtonMenu $control })
    $columns.Menu.Add_Closed({
        param($menu)
        $menu.ClearValue([System.Windows.Controls.ContextMenu]::PlacementTargetProperty)
        $menu.ClearValue([System.Windows.Controls.ContextMenu]::PlacementProperty)
    })
    $columns.Default = Get-PageColumnLayout $Page
    $saved = $script:Appearance[$Page.Setting]
    if ($saved) {
        try { Set-PageColumnLayout $Page $saved }
        catch {
            Write-Host ((Tr 'Colonnes ignorées ({0}) : {1}') -f $Page.Setting, $_)
            Set-PageColumnLayout $Page $columns.Default
        }
    }
    else { Update-PageColumn $Page }
    $columns.Loaded = Get-PageColumnLayout $Page | ConvertTo-Json -Compress
    $script:ColumnPages.Add($Page)
    if ($script:ColumnPages.Count -eq 1) { $script:win.Add_Closing({ Save-PageColumn }) }
}

function Save-PageColumn {
    $changed = $false
    foreach ($page in $script:ColumnPages) {
        $layout = Get-PageColumnLayout $page
        if (($layout | ConvertTo-Json -Compress) -ne $page.Columns.Loaded) {
            $script:Appearance[$page.Setting] = $layout
            $changed = $true
        }
    }
    if ($changed) { Save-Appearance }
}

function Get-PageColumnLayout($Page) {
    $columns = $Page.Columns
    @(foreach ($key in $columns.ByKey.Keys) {
        $column = $columns.ByKey[$key]
        $width = Get-SavedColumnWidth $column
        [ordered]@{ Key = $key; Visible = [bool]$columns.Shown[$key]; Width = $width.Width; Unit = $width.Unit; Index = $column.DisplayIndex }
    })
}

function Get-SavedColumnWidth($Column) {
    # A column fitted to its content by a double-click is Auto, which a saved layout doesn't restore: it's saved as wide
    # as it shows (#277).
    $width = $Column.Width
    if ($width.IsStar -or $width.IsAbsolute) { return @{ Width = [Math]::Round($width.Value, 2); Unit = [string]$width.UnitType } }
    @{ Width = [Math]::Round($Column.ActualWidth, 2); Unit = 'Pixel' }
}

function Register-ColumnResize($Grid) {
    # WPF leaves a resized star column a share of the room, so its width would change again with the window: once its
    # header's edge is let go, it's that many pixels (#277). The header marks the event handled, hence $true below.
    $Grid.AddHandler([System.Windows.Controls.Primitives.Thumb]::DragCompletedEvent, [System.Windows.Controls.Primitives.DragCompletedEventHandler]{
        param($grid, $e)
        Set-ResizedColumnPixel $grid $e.OriginalSource
    }, $true)
}

function Set-ResizedColumnPixel($Grid, $Gripper) {
    # The left edge resizes the column shown before. The grid's other thumbs (its scroll bars) are left alone.
    $header = $Gripper.TemplatedParent
    if ($header -isnot [System.Windows.Controls.Primitives.DataGridColumnHeader] -or -not $header.Column) { return }
    $column = $header.Column
    if ($Gripper.Name -eq 'PART_LeftHeaderGripper') {
        $column = $Grid.Columns | Where-Object { $_.Visibility -eq 'Visible' -and $_.DisplayIndex -lt $header.Column.DisplayIndex } |
            Sort-Object DisplayIndex | Select-Object -Last 1
    }
    if ($column -and $column.Width.IsStar -and $column.ActualWidth -gt 0) {
        $column.Width = [System.Windows.Controls.DataGridLength]::new($column.ActualWidth, 'Pixel')
    }
}

function Set-PageColumnLayout($Page, $Layout) {
    # What doesn't make sense in a saved layout is left out.
    $columns = $Page.Columns
    $known = @($Layout | Where-Object { $_ -and $columns.ByKey.Contains([string]$_.Key) } | Sort-Object { [int]$_.Index })
    $knownKeys = @($known | ForEach-Object { [string]$_.Key })
    $order = @($knownKeys) + @($columns.ByKey.Keys | Where-Object { $_ -notin $knownKeys })
    for ($i = 0; $i -lt $order.Count; $i++) { $columns.ByKey[$order[$i]].DisplayIndex = $i }
    foreach ($entry in $known) {
        $key = [string]$entry.Key
        if ($key -ne 'Name') { $columns.Shown[$key] = [bool]$entry.Visible }
        $width = 0.0
        if ([double]::TryParse("$($entry.Width)", [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$width)) {
            if ($entry.Unit -eq 'Pixel' -and $width -ge 30) { $columns.ByKey[$key].Width = [System.Windows.Controls.DataGridLength]::new($width, 'Pixel') }
            elseif ($entry.Unit -eq 'Star' -and $width -gt 0) { $columns.ByKey[$key].Width = [System.Windows.Controls.DataGridLength]::new($width, 'Star') }
        }
    }
    Update-PageColumn $Page
}

function Update-PageColumn($Page) {
    $columns = $Page.Columns
    $columns.Updating = $true
    try {
        foreach ($key in $columns.ByKey.Keys) {
            $shown = $key -eq 'Name' -or ($columns.Shown[$key] -and ($key -ne 'Domain' -or $Page.MultiDomain))
            $columns.ByKey[$key].Visibility = if ($shown) { 'Visible' } else { 'Collapsed' }
            if ($columns.Items.Contains($key)) { $columns.Items[$key].IsChecked = [bool]$columns.Shown[$key] }
        }
    }
    finally { $columns.Updating = $false }
    if (Sync-ColumnFilter $Page.ColumnFilter) { Update-PageFilter $Page }
}

function Set-PageViewFilter($Page) {
    # Only while something filters: a view with a predicate runs it on every row at each refresh, 70 ms at 56,000 rows
    # (a DHCP scope). On a page whose rows stay as they were given ($FixedRowPages), the rows that pass are found now;
    # on another, each time. $true when it changed: the view has filtered its rows again then.
    $state = $Page['ColumnFilter']
    if (-not $state -or -not $Page['RowFilter']) { return $false }
    $wanted = if ($state.Holder[$state.QueryKey] -or @($state.List).Count) {
        if ($Page.Prefix -in $script:FixedRowPages) { New-RowSetFilter $state $Page.Rows } else { $Page.RowFilter }
    }
    if ([object]::ReferenceEquals($Page.View.Filter, $wanted)) { return $false }
    $Page.View.Filter = $wanted
    $true
}

function Update-PageFilter($Page) {
    # A page with a Count function gives its own count.
    if (-not (Set-PageViewFilter $Page)) { $Page.View.Refresh() }
    if ($Page['Count']) { & $Page.Count $Page } else { Update-PageCount $Page }
}

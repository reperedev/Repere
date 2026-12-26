# Ordinateurs, the main window's first page: its search, the row builder (whose Format-Age and Get-OUPath the other
# pages use too), the results grid, its filter, columns and Exporter. What's done to the selected computers is in
# ComputerActions.ps1. Dot-sourced once the window is built: it wires the page as it loads.

$dataGrid      = $root.FindName('data_grid')
$resultsCount  = $root.FindName('results_count')
$searchTime    = $root.FindName('search_time')
$showAllButton = $root.FindName('results_show_all')
$showAllButton.Add_Click({ Show-AllResult })
$exportButton  = $root.FindName('export')
$resultsScope  = $root.FindName('results_scope')
$root.FindName('results_not_found_copy').Add_Click({ Copy-PageNotFound @{ NotFound = $script:results.NotFound } })
$gridEmpty     = $root.FindName('grid_empty')
$gridEmptyText = $root.FindName('grid_empty_text')
$gridEmptyCriteria = $root.FindName('grid_empty_criteria')
$gridEmptyLinks = @{ AllDomains = $root.FindName('grid_empty_all_domains'); NoAdvanced = $root.FindName('grid_empty_no_advanced'); ClearFilter = $root.FindName('grid_empty_clear_filter') }
$root.FindName('grid_empty_all_domains_link').Add_Click({ Search-EmptyAgain -AllDomains })
$root.FindName('grid_empty_no_advanced_link').Add_Click({ Search-EmptyAgain -NoAdvanced })
$root.FindName('grid_empty_clear_filter_link').Add_Click({ Clear-ResultFilter })
$filterBox     = $root.FindName('filter')
$searchButton  = $root.FindName('button')
$cancelSearchButton = $root.FindName('cancel_search')
$textBoxPrefix = $root.FindName('prefix')
$textBoxSearchTerm = $root.FindName('search_term')
$comboBoxSearch = $root.FindName('search_type')
$searchField   = $root.FindName('search_field')
$searchHint    = $root.FindName('search_hint')
$textBoxPrefix, $textBoxSearchTerm | ForEach-Object { $_.Add_TextChanged({ Hide-SearchHint $script:searchHint }) }
$root.FindName('domain').Add_SelectionChanged({ Hide-SearchHint $script:searchHint })
$root.FindName('advanced_popup').Add_Opened({ Hide-SearchHint $script:searchHint })
function Set-SearchBoxShown([bool]$Prefix, [bool]$SearchTerm) {
    # A box hidden keeps what was typed in it.
    $columns = $script:textBoxPrefix.Parent.ColumnDefinitions
    $columns[1].Width = if ($Prefix) { [System.Windows.GridLength]::new(2, 'Star') } else { [System.Windows.GridLength]::new(0) }
    $columns[3].Width = if ($SearchTerm) { [System.Windows.GridLength]::new(3, 'Star') } else { [System.Windows.GridLength]::new(0) }
    $script:textBoxPrefix.Visibility = ConvertTo-Visibility $Prefix
    $script:textBoxSearchTerm.Visibility = ConvertTo-Visibility $SearchTerm
    $script:root.FindName('search_divider').Visibility = ConvertTo-Visibility ($Prefix -and $SearchTerm)
}

function Get-SearchBox {
    # The name's, unless the search type hides it (Liste de noms).
    if ($script:textBoxPrefix.Visibility -eq 'Visible') { $script:textBoxPrefix } else { $script:textBoxSearchTerm }
}

function Get-ListChoice($ComboBox, $Choices) {
    $shown = [string]$ComboBox.SelectedItem
    foreach ($id in $Choices.Keys) { if ($Choices[$id] -ceq $shown) { return $id } }
    $shown
}

function Select-ListChoice($ComboBox, $Choices, [string]$Id) {
    # $false when the list doesn't offer it (a value from another version).
    $shown = if ($Choices.Contains($Id)) { $Choices[$Id] } else { $Id }
    if (-not $ComboBox.Items.Contains($shown)) { return $false }
    $ComboBox.SelectedItem = $shown
    $true
}

function Get-ChoiceText($Choices, [string]$Id) {
    if ($Choices.Contains($Id)) { $Choices[$Id] } else { $Id }
}

$comboBoxDomain = $root.FindName('domain')

# The lists show their choices in the run's language, while the code and recherche.json know each by its id, its French
# text: a search saved in one language comes back in the other.
$searchTermHints = [ordered]@{
    'Description contient' = (Tr 'Description (ex. accueil)'); 'Description commence par' = (Tr 'Description (ex. accueil)')
    'Description termine par' = (Tr 'Description (ex. accueil)'); 'Sans description' = (Tr 'Description (ex. accueil)')
    'Liste de noms' = (Tr 'Noms séparés par des espaces ou des virgules (ex. ORD-01, ORD-04)')
    'Adresse IP' = (Tr 'Adresse IP (ex. 10.0.1.14)')
    'ID de clé BitLocker' = (Tr 'ID de la clé, au moins 8 caractères (ex. 6F1C2E7A)')
}
$searchTermTips = [ordered]@{
    'Description contient' = (Tr 'Une partie de la description'); 'Description commence par' = (Tr 'Le début de la description')
    'Description termine par' = (Tr 'La fin de la description'); 'Sans description' = $null
    'Liste de noms' = (Tr 'Noms entiers, séparés par des espaces ou des virgules (Ctrl+F)')
    'Adresse IP' = (Tr "L'adresse IP entière, IPv4 ou IPv6")
    'ID de clé BitLocker' = (Tr "Le début de l'ID de la clé, au moins 8 caractères")
}
$searchChoices = [ordered]@{
    'Description contient' = (Tr 'Description contient'); 'Description commence par' = (Tr 'Description commence par')
    'Description termine par' = (Tr 'Description termine par'); 'Sans description' = (Tr 'Sans description')
    'Liste de noms' = (Tr 'Liste de noms'); 'Adresse IP' = (Tr 'Adresse IP')
    'ID de clé BitLocker' = (Tr 'ID de clé BitLocker')
}
# An AD filter's length is limited.
$maxListNames = 200
# The key ID the last search looked for, which Clés BitLocker… points out; $null after any other.
$script:BitLockerKeySought = $null
foreach ($searchType in $searchChoices.Values) {
    $comboBoxSearch.Items.Add($searchType) | Out-Null
}
$null = Select-ListChoice $comboBoxSearch $searchChoices 'Description contient'
$comboBoxSearch.Add_SelectionChanged({
    Hide-SearchHint $script:searchHint
    $type = Get-ListChoice $comboBoxSearch $searchChoices
    Set-SearchBoxShown -Prefix ($type -ne 'Liste de noms') -SearchTerm ($type -ne 'Sans description')
    $textBoxSearchTerm.Tag = $searchTermHints[$type]
    $textBoxSearchTerm.ToolTip = $searchTermTips[$type]
    # These need only the second box: the name's only narrows them down.
    $textBoxPrefix.Tag = if ($type -in 'Adresse IP', 'ID de clé BitLocker') { Tr 'Nom contient… (facultatif)' } else { Tr 'Nom contient…' }
})
# Lines pasted in that one-line box stay apart.
[System.Windows.DataObject]::AddPastingHandler($textBoxSearchTerm, [System.Windows.DataObjectPastingEventHandler]{
    param($box, $e)
    if (-not $e.DataObject.GetDataPresent([System.Windows.DataFormats]::UnicodeText)) { return }
    $text = [string]$e.DataObject.GetData([System.Windows.DataFormats]::UnicodeText)
    if ($text -notmatch '[\r\n\t]') { return }
    $data = [System.Windows.DataObject]::new()
    $data.SetData([System.Windows.DataFormats]::UnicodeText, (@($text -split '[\r\n\t]+' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join ', '))
    $e.DataObject = $data
})

$domainChoices = [ordered]@{ 'Tous les domaines' = (Tr 'Tous les domaines') }
$comboBoxDomain.Items.Add($domainChoices['Tous les domaines']) | Out-Null
foreach ($domain in $domainList) {
    $comboBoxDomain.Items.Add($domain) | Out-Null
}
$comboBoxDomain.SelectedItem = $defaultDomain
if (-not $showDomains) {
    $root.FindName('scope_panel').Children.Remove($comboBoxDomain)
}

# recherche.json also holds the Utilisateurs and Groupes pages' searches, as Users and Groups. A file saved before the
# advanced search has Inactifs depuis instead (Inactive, with its search type): it's read as a criterion.
$searchSettingsPath = Get-SettingPath 'recherche.json'
$recentSearches = [System.Collections.Generic.List[object]]::new()
$maxRecentSearches = 10

function Read-SearchSetting {
    # Values that no longer exist are left out.
    $saved = Read-JsonSetting $searchSettingsPath Domain, SearchType, Advanced, Inactive, Recent, Users, Groups
    if (-not $saved) { return }
    # Applied when each page is built.
    foreach ($key in 'Users', 'Groups') { $script:PageSearchSettings[$key] = ConvertFrom-SavedPageSearch $saved.$key }
    if ($showDomains) { $null = Select-ListChoice $comboBoxDomain $domainChoices ([string]$saved.Domain) }
    $null = Select-ListChoice $comboBoxSearch $searchChoices ([string]$saved.SearchType)
    $inactive = if ($saved.SearchType -eq 'Inactifs depuis') { [string]$saved.Inactive }
    Set-AdvancedSearch (ConvertFrom-SavedAdvancedSearch $saved.Advanced $inactive)
    foreach ($entry in @($saved.Recent | Where-Object { $_ } | Select-Object Domain, Type, Prefix, Term, Advanced, Inactive)) {
        # Search types of older versions: Inactifs depuis is now a criterion, Nom contient the name's box.
        $type = [string]$entry.Type
        $prefix = [string]$entry.Prefix
        $term = [string]$entry.Term
        $inactive = $null
        if ($type -eq 'Inactifs depuis') { $inactive = [string]$entry.Inactive; $type = 'Description contient' }
        elseif ($type -eq 'Nom contient') { $prefix = @($prefix, $term | Where-Object { $_ }) -join '*'; $term = ''; $type = 'Description contient' }
        if (-not $searchChoices.Contains($type) -or $recentSearches.Count -ge $maxRecentSearches) { continue }
        $criteria = ConvertFrom-SavedAdvancedSearch $entry.Advanced $inactive
        $recentSearches.Add([ordered]@{
            Domain = [string]$entry.Domain; Type = $type; Prefix = $prefix; Term = $term
            Advanced = ConvertTo-SavedAdvancedSearch $criteria
        })
    }
}

function Save-SearchSetting {
    $settings = [ordered]@{
        Domain = Get-ListChoice $comboBoxDomain $domainChoices; SearchType = Get-ListChoice $comboBoxSearch $searchChoices
        Advanced = ConvertTo-SavedAdvancedSearch $script:AdvancedSearch -Always; Recent = @($recentSearches)
    }
    foreach ($key in 'Users', 'Groups') {
        $page = $script:PageSearchSettings[$key]
        if ($page) { $settings[$key] = [ordered]@{ Domain = $page.Domain; Type = $page.Type; Recent = @($page.Recent) } }
    }
    Save-JsonSetting $searchSettingsPath $settings -Depth 5
}

function Add-RecentSearch($Entry) {
    # The same search earlier in the list is removed.
    $key = $Entry | ConvertTo-Json -Compress
    foreach ($old in @($recentSearches)) { if (($old | ConvertTo-Json -Compress) -eq $key) { $recentSearches.Remove($old) | Out-Null } }
    $recentSearches.Insert(0, $Entry)
    while ($recentSearches.Count -gt $maxRecentSearches) { $recentSearches.RemoveAt($recentSearches.Count - 1) }
    Save-SearchSetting
}

function Get-ComputerSearchPart($Entry, [switch]$WithDomain) {
    # In words, for the recent searches and the empty grid (#193). -WithDomain: an OU chosen says its domain.
    $type = [string]$Entry.Type
    $parts = @(if ($Entry.Prefix) { Format-RecentPart (Tr 'Nom contient') $Entry.Prefix })
    $parts += switch ($type) {
        'Sans description' { $searchChoices[$type] }
        'Liste de noms' { (Tr 'Liste : {0}') -f (Get-ListText @(ConvertTo-ComputerNameList $Entry.Term)) }
        'Adresse IP' { "IP $($Entry.Term)" }
        default { if ($Entry.Term) { Format-RecentPart $searchChoices[$type] $Entry.Term } }
    }
    if ($Entry.Advanced) { $parts += @(Format-AdvancedSearch (ConvertFrom-SavedAdvancedSearch $Entry.Advanced) -WithDomain:$WithDomain) }
    $parts | Where-Object { $_ }
}

function Format-RecentSearch($Entry) {
    # $null for a type this version doesn't have.
    if (-not $searchChoices.Contains([string]$Entry.Type)) { return }
    Join-RecentSearch @(Get-ComputerSearchPart $Entry -WithDomain:$showDomains) (Get-ChoiceText $domainChoices $Entry.Domain)
}

function Update-RecentMenu {
    $menu = $script:recentMenu
    $menu.Items.Clear()
    $entries = @($script:recentSearches | Where-Object { Format-RecentSearch $_ })
    if (-not $entries.Count) {
        $empty = [System.Windows.Controls.MenuItem]::new()
        $empty.Header = Tr 'Aucune recherche récente'
        $empty.IsEnabled = $false
        $menu.Items.Add($empty) | Out-Null
        return
    }
    foreach ($entry in $entries) {
        $item = [System.Windows.Controls.MenuItem]::new()
        Set-RecentHeader $item (Format-RecentSearch $entry)
        $item.Tag = $entry
        $item.Add_Click({ param($item) Use-RecentSearch $item.Tag })
        $menu.Items.Add($item) | Out-Null
    }
    $menu.Items.Add([System.Windows.Controls.Separator]::new()) | Out-Null
    $clear = [System.Windows.Controls.MenuItem]::new()
    $clear.Header = Tr 'Effacer les recherches récentes'
    $clear.Name = 'recent_clear'
    $clear.Add_Click({
        $script:recentSearches.Clear()
        Save-SearchSetting
    })
    $menu.Items.Add($clear) | Out-Null
}

function Use-RecentSearch($Entry) {
    # A domain that's no longer offered leaves the current one.
    if ($showDomains) { $null = Select-ListChoice $comboBoxDomain $domainChoices $Entry.Domain }
    $null = Select-ListChoice $comboBoxSearch $searchChoices $Entry.Type
    Set-AdvancedSearch (ConvertFrom-SavedAdvancedSearch $Entry.Advanced)
    $textBoxPrefix.Text = $Entry.Prefix
    $textBoxSearchTerm.Text = $Entry.Term
    Invoke-Search
}

$recentButton = $root.FindName('recent_searches')
$recentMenu = $root.FindName('recent_menu')
function Open-RecentMenu {
    Update-RecentMenu
    $script:recentMenu.PlacementTarget = $script:root.FindName('search_field')
    $script:recentMenu.Placement = 'Bottom'
    $script:recentMenu.IsOpen = $true
}
$recentButton.Add_Click({ Open-RecentMenu })
$recentButton.Add_ContextMenuOpening({ Update-RecentMenu })
foreach ($box in $textBoxPrefix, $textBoxSearchTerm) {
    $box.Add_PreviewKeyDown({
        $e = $args[1]
        if ($e.Key -eq 'Down' -and [System.Windows.Input.Keyboard]::Modifiers -eq [System.Windows.Input.ModifierKeys]::None) {
            Open-RecentMenu
            $e.Handled = $true
        }
    })
}
Read-SearchSetting
$win.Add_Closing({ Save-SearchSetting })

# Failed: every domain failed. ErrorText and ErrorDetails: the domains that failed, kept so filtering doesn't hide them.
$results = @{
    Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new(); View = $null; Query = ''
    Searched = $false; Failed = $false; ErrorText = ''; ErrorDetails = ''; Today = (Get-Date).Date
    # The rows' text no longer matches the columns shown.
    TextStale = $false
    # For Tout afficher. Set once a domain has answered: a search cancelled before leaves the rows of the one before,
    # which Tout afficher must run again (#235).
    LastSearch = $null; Truncated = $null
    Shown = $null; Answered = @()
    NotFound = @(); Unanswered = @()
    Need = $null
}
$computerFilter = $null
$rowFilter = $null

# The search runspaces load this too, so each builds its domain's rows in the background: thousands take a second or
# more. $Today: the same date for a whole search.
$rowBuilderScript = {
    function Format-Age($Date, [datetime]$Today) {
        if (-not $Date) { return Tr 'Jamais' }
        $days = [int][Math]::Floor(($Today - $Date.Date).TotalDays)
        $months = [int][Math]::Floor($days / 30)
        if ($days -le 0) { Tr "aujourd'hui" }
        elseif ($days -eq 1) { Tr 'hier' }
        elseif ($days -lt 30) { (Tr 'il y a {0} jours') -f $days }
        # « mois » is the same for one or more in French, not in English.
        elseif ($days -lt 60) { Tr 'il y a 1 mois' }
        elseif ($days -lt 365) { (Tr 'il y a {0} mois') -f $months }
        elseif ($days -lt 730) { Tr 'il y a 1 an' }
        else { (Tr 'il y a {0} ans') -f [int][Math]::Floor($days / 365) }
    }

    function Get-ShortPath([string]$DistinguishedName) {
        # CN=ORD-05,OU=Communs,OU=Postes,DC=demo,DC=local -> demo.local/Postes/Communs. Containers such as CN=Computers
        # are kept. A plain loop: it runs for every row.
        $parts = $DistinguishedName -split '(?<!\\),'
        $domain = [System.Collections.Generic.List[string]]::new()
        $path = [System.Collections.Generic.List[string]]::new()
        for ($i = $parts.Count - 1; $i -ge 1; $i--) {
            $part = $parts[$i]
            if ($part.StartsWith('DC=', [System.StringComparison]::OrdinalIgnoreCase)) { $domain.Insert(0, $part.Substring(3)) }
            else { $path.Add(($part.Substring($part.IndexOf('=') + 1) -replace '\\([,+"\\<>;=#])', '$1')) }
        }
        $path.Insert(0, $domain -join '.')
        $path -join '/'
    }

    function Get-OUPath([string]$DistinguishedName) {
        # CN=ORD-05,OU=Communs,OU=Postes,DC=demo,DC=local -> Postes › Communs.
        $parts = $DistinguishedName -split '(?<!\\),'
        $path = [System.Collections.Generic.List[string]]::new()
        for ($i = $parts.Count - 1; $i -ge 1; $i--) {
            $part = $parts[$i]
            if (-not $part.StartsWith('DC=', [System.StringComparison]::OrdinalIgnoreCase)) { $path.Add(($part.Substring($part.IndexOf('=') + 1) -replace '\\([,+"\\<>;=#])', '$1')) }
        }
        $path -join ' › '
    }

    function Get-SystemInfo([string]$OperatingSystem, [string]$Version, [datetime]$Today) {
        # All empty when AD doesn't know.
        if (-not $OperatingSystem) { return @{ Short = $null; Full = $null; Tip = $null; Build = $null; Outdated = $false } }
        $build = if ($Version -match '\((\d+)\)') { [int]$Matches[1] } else { 0 }
        $full = "$OperatingSystem $Version".Trim()
        if ($OperatingSystem -match 'Server (\d{4}(?: R2)?)') {
            return @{ Short = "Server $($Matches[1])"; Full = $full; Tip = $full; Build = $build; Outdated = $false }
        }
        $major = if ($build -ge 22000) { '11' } elseif ($OperatingSystem -match 'Windows (\d+)') { $Matches[1] } else { '' }
        $release = Get-WindowsRelease $build $OperatingSystem
        $short = if ($release -and $release.Name -match ' (\d{2}H\d)$') { "Win $major $($Matches[1])" }
                 elseif ($build) { "Win $major (build $build)" }
                 else { $OperatingSystem }
        $tip = @($full, (Get-WindowsSupportText $release $build $Today), $(if ($release) { $release.Note }) | Where-Object { $_ }) -join "`n"
        @{ Short = $short; Full = $full; Tip = $tip; Build = $build; Outdated = [bool]($release -and $release.End -and $release.End -lt $Today) }
    }

    function Get-WindowsSupportText($Release, [int]$Build, [datetime]$Today) {
        # « Pour cette édition » when the editions end on different dates. A build older than those the table names only
        # has the date by which all of them had ended: « au plus tard ». $null without a date (an unknown release, LTSC,
        # a server): no date is made up.
        if (-not $Release -or -not $Release.End) { return $null }
        $date = Format-TextDate $Release.End -Day
        $ended = $Release.End -lt $Today
        if ($ended -and $Release.Name -match '\(build \d+\)$') { return (Tr 'Support terminé au plus tard le {0} pour cette version.') -f $date }
        $byEdition = (Get-WindowsRelease $Build 'Windows').End -ne (Get-WindowsRelease $Build 'Windows Enterprise').End
        $format = if ($ended -and $byEdition) { Tr 'Support terminé le {0} pour cette édition.' }
                  elseif ($ended) { Tr 'Support terminé le {0} pour cette version.' }
                  elseif ($byEdition) { Tr 'Fin de support le {0} pour cette édition.' }
                  else { Tr 'Fin de support le {0} pour cette version.' }
        $format -f $date
    }

    function Get-LogonStaleText($Date) {
        if (-not $Date) { return Tr 'Jamais connecté : pas encore mis en service, ou inutilisé.' }
        (Tr 'Aucune connexion depuis {0} jours ou plus : probablement inutilisé.') -f 90
    }

    function New-ResultRow($Computer, [string]$Domain, [datetime]$Today, [string[]]$TextProperties, [hashtable]$Cache = @{}) {
        # $Cache: what many computers of a search share (a handful of Windows versions, a few dozen OUs).
        $description = if ($Computer.Description) { [string]$Computer.Description } else { $null }
        $enabled = [bool]$Computer.Enabled
        $lastLogonDate = $Computer.LastLogonDate
        $systemKey = "os|$($Computer.OperatingSystem)|$($Computer.OperatingSystemVersion)"
        $system = $Cache[$systemKey]
        if (-not $system) { $system = $Cache[$systemKey] = Get-SystemInfo $Computer.OperatingSystem $Computer.OperatingSystemVersion $Today }
        $dn = [string]$Computer.DistinguishedName
        $pathKey = "ou|$(($dn -split '(?<!\\),', 2)[-1])"
        $shortPath = $Cache[$pathKey]
        if ($null -eq $shortPath) { $shortPath = $Cache[$pathKey] = Get-ShortPath $dn }
        $ouPath = $Cache["path|$pathKey"]
        if ($null -eq $ouPath) { $ouPath = $Cache["path|$pathKey"] = Get-OUPath $dn }
        # 3 months or more, or never: probably unused.
        $stale = -not $lastLogonDate -or ($Today - $lastLogonDate.Date).TotalDays -ge 90
        $row = [pscustomobject]@{
            ComputerName = [string]$Computer.Name
            Domain       = $Domain
            DistinguishedName = $dn
            ShortPath    = $shortPath
            OUPath       = $ouPath
            # Sorts in date order. Null when it never logged on: sorted with the oldest.
            LastLogon    = if ($lastLogonDate) { $lastLogonDate.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) } else { $null }
            LastLogonAgo = Format-Age $lastLogonDate $Today
            LastLogonTip = if ($stale) { @((Format-TextDate $lastLogonDate), (Get-LogonStaleText $lastLogonDate) | Where-Object { $_ }) -join "`n" } else { Format-TextDate $lastLogonDate }
            IsStale      = $stale
            # Null sorts first, shown as « Aucune description ».
            Description  = $description
            # Null when enabled, sorted first.
            Disabled     = if ($enabled) { $null } else { Tr 'Désactivé' }
            IsOn         = $enabled
            # The DNS name already includes the domain.
            HostName     = if ($Computer.DNSHostName) { [string]$Computer.DNSHostName } else { [string]$Computer.Name }
            # Null when AD doesn't know, shown as « Inconnu ».
            OSShort      = $system.Short
            OSFull       = $system.Full
            OSTip        = $system.Tip
            OSBuild      = $system.Build
            IsOutdated   = $system.Outdated
            Online       = $null
            OnlineTip    = $null
            IsOnline     = $null
            OnlineLabel  = $null
            OnlineAddress = $null
            Text         = ''
        }
        $row.Text = "$(foreach ($property in $TextProperties) { $row.$property })".ToLowerInvariant()
        $row
    }
}.ToString()
$rowBuilderScript = $script:LanguageScript + [Environment]::NewLine + $rowBuilderScript
. ([scriptblock]::Create($rowBuilderScript))
# Once Get-OUPath is there.
Initialize-AdvancedSearch $root

# Only the visible columns: a row never matches on text that can't be seen.
$searchedColumns = [ordered]@{ ComputerName = , 'ComputerName'; Description = , 'Description'; OSBuild = 'OSShort', 'OSFull'; ShortPath = , 'ShortPath' }

function Get-TextProperty {
    foreach ($key in $searchedColumns.Keys) {
        if ($key -eq 'ComputerName' -or $gridColumns.Shown[$key]) { $searchedColumns[$key] }
    }
}

function Update-RowText($Row) {
    $Row.Text = "$(foreach ($property in Get-TextProperty) { $Row.$property })".ToLowerInvariant()
}

function Update-AllRowText {
    $properties = @(Get-TextProperty)
    foreach ($row in $results.Rows) { $row.Text = "$(foreach ($property in $properties) { $row.$property })".ToLowerInvariant() }
    $results.TextStale = $false
}

# The rows don't tell the grid when they change: call Update-ChangedRow after changing some.
function Set-RowDescription($Row, [string]$Description) {
    $Row.Description = if ($Description) { $Description } else { $null }
    Save-RowChange $Row.DistinguishedName 'Description' $Row.Description
    Update-RowText $Row
}

function Set-RowState($Row, [bool]$Enabled) {
    $Row.Disabled = if ($Enabled) { $null } else { Tr 'Désactivé' }
    $Row.IsOn = $Enabled
    Save-RowChange $Row.DistinguishedName 'Enabled' $Enabled
}

function Update-ChangedRow {
    # Redrawing makes new rows: the keys would go with the old ones, and the arrows stop working.
    $hadKeys = $dataGrid.IsKeyboardFocusWithin
    if ($results.View) { $results.View.Refresh() }
    if ($results.Searched -and -not $results.Failed -and -not $search.Current) { Set-ResultCount $results.Rows.Count }
    Update-EmptyState
    Update-MenuItem
    if ($hadKeys) { Set-GridFocus $dataGrid $(if ($dataGrid.CurrentItem) { $dataGrid.CurrentItem } else { $dataGrid.SelectedItem }) }
}

function Get-ShownCount {
    if ($results.View) { $results.View.Count } else { 0 }
}

function Update-ShownResult {
    $results.Query = "$($filterBox.Text)".Trim().ToLowerInvariant()
    if ($results.Query -and $results.TextStale) { Update-AllRowText }
    if ($results.View) {
        $results.View.Filter = if ($results.Query -or $computerFilter.List.Count) { $rowFilter } else { $null }
    }
    Update-EmptyState
    Update-MenuItem
}

function Show-ResultRow([System.Collections.ObjectModel.ObservableCollection[object]]$Rows, [switch]$KeepFilters) {
    # The grid forgets its sort when it gets new rows. With no sort chosen, only the header's arrow is set: a sort of
    # the view would be kept as if it had been chosen. A new search clears the column filters; Tout afficher keeps them.
    if (-not $KeepFilters -and $computerFilter.Active.Count) { Clear-ColumnFilter $computerFilter }
    $sorts = @($dataGrid.Items.SortDescriptions)
    $results.Rows = $Rows
    $dataGrid.ItemsSource = $Rows
    $results.View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($Rows)
    foreach ($sort in $sorts) { $results.View.SortDescriptions.Add($sort) }
    $sortedBy = if ($sorts.Count) { $sorts[0].PropertyName } elseif ($results.LastSearch) { @($results.LastSearch['SortBy'])[0] }
    foreach ($column in $dataGrid.Columns) {
        # Not @(…)[0]: in strict mode, an empty array has no [0].
        $sort = $sorts | Where-Object PropertyName -eq $column.SortMemberPath | Select-Object -First 1
        $column.SortDirection = if ($sort) { $sort.Direction }
                                elseif (-not $sorts.Count -and $sortedBy -and $column.SortMemberPath -eq $sortedBy) { [System.ComponentModel.ListSortDirection]::Ascending }
                                else { $null }
    }
    Update-ShownResult
}

function Update-EmptyState {
    # Why the grid is empty, and the searches to try next (#193). Of the search shown, not one under way.
    $shownCount = Get-ShownCount
    $gridEmpty.Visibility = ConvertTo-Visibility ($shownCount -eq 0)
    $shown = $results.Shown
    $found = $results.Searched -and $shown -and -not ($results.Rows.Count -or $results.Failed -or $results.Need -or $shown['ForUser'])
    $gridEmptyText.Text = if ($results.Rows.Count) { Tr 'Aucun ordinateur ne correspond au filtre.' }
                          elseif ($results.Failed) { Tr 'La recherche a échoué : voir le message en bas.' }
                          elseif ($results.Need) { (Tr 'Aucun nom DNS pour {0}.') -f $results.Need.Address }
                          elseif ($results.Searched -and $shown -and $shown['ForUser']) { (Tr 'Aucun ordinateur dont la description contient « {0} ».') -f $shown.ForUser }
                          elseif ($found) {
                              # The domains that answered: one that didn't is named in the count.
                              $answered = @($results.Answered)
                              if ($answered.Count -gt 1 -and $answered.Count -eq @($shown.Domains).Count) { Tr 'Aucun ordinateur trouvé dans tous les domaines.' }
                              else { (Tr 'Aucun ordinateur trouvé dans {0}.') -f ($answered -join ', ') }
                          }
                          elseif ($results.Searched) { Tr 'Aucun ordinateur trouvé.' }
                          else { Tr "Entrez une partie d'un nom ou une description, puis Rechercher." }
    $criteria = if ($found -and $shown.Entry) { @(Get-ComputerSearchPart $shown.Entry) -join ' · ' }
    $gridEmptyCriteria.Text = $criteria
    $gridEmptyCriteria.Visibility = ConvertTo-Visibility ([bool]$criteria)
    # Not in an OU, which is of one domain only.
    $entry = if ($found) { $shown.Entry }
    $gridEmptyLinks.AllDomains.Visibility = ConvertTo-Visibility ([bool]$entry -and $showDomains -and $domainList.Count -gt 1 -and
                                                                  @($shown.Domains).Count -eq 1 -and $shown.Advanced.Scope -ne 'OU')
    # When the boxes are enough to search on their own.
    $gridEmptyLinks.NoAdvanced.Visibility = ConvertTo-Visibility ([bool]$entry -and (Get-AdvancedSearchCount $shown.Advanced) -gt 0 -and
                                                                  ($entry.Prefix -or ($entry.Type -ne 'Sans description' -and $entry.Term)))
    $gridEmptyLinks.ClearFilter.Visibility = ConvertTo-Visibility ($results.Rows.Count -gt 0 -and $shownCount -eq 0)
    $script:exportButton.IsEnabled = $shownCount -gt 0
}

function Search-EmptyAgain([switch]$AllDomains, [switch]$NoAdvanced) {
    # The boxes are filled in as the search was, whatever was typed since.
    $entry = $results.Shown.Entry
    if (-not $entry) { return }
    $again = [ordered]@{}
    foreach ($key in $entry.Keys) { $again[$key] = $entry[$key] }
    if ($AllDomains) { $again.Domain = 'Tous les domaines' }
    if ($NoAdvanced) { $again.Advanced = $null }
    Use-RecentSearch $again
}

function Clear-ResultFilter {
    if ($computerFilter) { Clear-ColumnFilter $computerFilter }
    $filterBox.Text = ''
    $script:filterTimer.Stop()
    Invoke-FilterChange
}

function Set-CountError([bool]$IsError) {
    if ($IsError) { $resultsCount.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.DangerText') }
    else { $resultsCount.ClearValue([System.Windows.Controls.TextBlock]::ForegroundProperty) }
}

function Set-ResultCount([int]$Count) {
    # French uses the singular for 0 and 1, English for 1 only.
    if ($Count -eq 1 -or ($Count -eq 0 -and (Get-TextCulture).TwoLetterISOLanguageName -eq 'fr')) {
        $text = (Tr '{0} ordinateur') -f $Count
    }
    else {
        $text = (Tr '{0} ordinateurs') -f $Count
    }
    $shown = Get-ShownCount
    if ($results.View -and $shown -ne $Count) {
        $text += ' · ' + $(if ($shown -le 1) { (Tr '{0} affiché') -f $shown } else { (Tr '{0} affichés') -f $shown })
    }
    $limited = Get-SearchLimitText $results.Truncated
    if ($limited) { $text += " · $limited" }
    if ($results.ErrorText) {
        $text += " $(ConvertTo-FrenchError $results.ErrorText)"
        $resultsCount.ToolTip = ConvertTo-FrenchError $results.ErrorDetails
    }
    else {
        $resultsCount.ToolTip = $null
    }
    $resultsCount.Text = $text
    Set-CountError ([bool]$results.ErrorText)
    if ($limited -and -not $results.ErrorText) { $resultsCount.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.WarnText') }
    $script:showAllButton.Visibility = if ($limited) { 'Visible' } else { 'Collapsed' }
}

function Update-ComputerNotFound {
    Update-PageNotFound @{ Root = $script:root; Prefix = 'results'; NotFound = $script:results.NotFound; Unanswered = $script:results.Unanswered }
}

function Show-SearchTime($Watch, $Details) {
    Set-SearchTimingTip $searchTime $Details
    $searchTime.Text = (Tr 'en {0} ms') -f $Watch.ElapsedMilliseconds.ToString('N0', (Get-TextCulture))
}

function Show-AddressNeed($Need) {
    # Not an error, but what the search needs to look the address up among the computers the name finds.
    $text = if ($Need.Kind -eq 'NarrowerName') { (Tr 'Plus de 300 ordinateurs contiennent « {0} » : précisez le nom pour y chercher {1}') -f $Need.Prefix, $Need.Address }
            else { (Tr "Aucun nom DNS pour {0} : entrez une partie du nom, l'adresse sera cherchée parmi ces ordinateurs") -f $Need.Address }
    Show-SearchHint $script:searchHint $text $script:textBoxPrefix $script:searchField $script:textBoxPrefix
}

function Show-SearchError([string]$Text, [string]$Details) {
    $resultsCount.Text = ConvertTo-FrenchError $Text
    $resultsCount.ToolTip = if ($Details) { ConvertTo-FrenchError $Details } else { $null }
    Set-CountError $true
}

# Searches one domain, in a background runspace. Returns what it found, or its error, as one object. $OUName: only the
# OUs whose name starts so, with theirs; $NamedOUs are those when already known (Tout afficher). $Address: the computer
# the DNS names for it; without such a name, each computer the name's box finds is looked up, 300 at most, and Need says
# what the name's box lacks for that (Name, NarrowerName). $DnsTimeout: seconds for all these lookups. $KeyId: the
# computers holding a BitLocker key whose ID starts so.
$domainSearchScript = {
    param([string]$Domain, [string]$Filter, [string]$SearchBase, [string]$OUName, $NamedOUs, $CreatedBefore, [string]$Address, [string]$KeyId, [bool]$HasPrefix,
          [string]$RowBuilder, [string]$SpecsPath, [datetime]$Today, [string[]]$TextProperties, [int]$Limit, [string[]]$SortBy, $Clock, [int]$DnsTimeout = 60)
    try {
        # Loaded once per runspace. The row builder first: its Tr says the errors below.
        if (-not (Get-Command New-ResultRow -ErrorAction SilentlyContinue)) { . ([scriptblock]::Create($RowBuilder)) }
        if (-not (Get-Command Get-WindowsRelease -ErrorAction SilentlyContinue)) { . $SpecsPath }
        $heard = { process { if ($Clock -and -not $Clock.Answered) { $Clock.Answered = $true }; $_ } end { if ($Clock) { $Clock.Answered = $true } } }
        $hostNames = @()
        $hasAddress = {
            param($name)
            $records = if ($name) { @(try { Resolve-DnsName -Name $name -Type A_AAAA -QuickTimeout -ErrorAction Stop } catch { Write-Verbose "$name : $_" }) }
            @($records | Where-Object { $_.PSObject.Properties['IPAddress'] -and $_.IPAddress -eq $Address }).Count -gt 0
        }
        if ($Address) {
            $hostNames = @(try {
                Resolve-DnsName -Name $Address -Type PTR -QuickTimeout -ErrorAction Stop |
                    Where-Object { $_.PSObject.Properties['NameHost'] -and $_.NameHost } | ForEach-Object { [string]$_.NameHost }
            }
            catch { Write-Verbose "No DNS name for ${Address}: $_" })
            # A PTR record can be old: only a name that still gives the address counts.
            $hostNames = @($hostNames | Where-Object { & $hasAddress $_ })
            $plainFilter = $Filter
            if ($hostNames.Count) {
                $Filter += " -and ($(@($hostNames | ForEach-Object { "dNSHostName -eq '$($_ -replace "'", "''")'" }) -join ' -or '))"
            }
            elseif (-not $HasPrefix) {
                return [pscustomobject]@{ Domain = $Domain; NamedOUs = $NamedOUs; Rows = @(); Error = $null; Need = 'Name'; Truncated = $false; Timing = $null }
            }
        }
        # The time limit counts from here, until AD's first object, or the end of a query that found none: not from before
        # the DNS lookups, or a slow DNS would read as a silent domain controller.
        if ($Clock) { $Clock.Started = [datetime]::UtcNow }
        if ($KeyId) {
            # A recovery key is an object under its computer, named "<date>{<key ID>}".
            $keys = @(Get-ADObject -Server $Domain -LDAPFilter "(&(objectClass=msFVE-RecoveryInformation)(name=*{$KeyId*))" -ErrorAction Stop | & $heard)
            $owners = @($keys | ForEach-Object { $_.DistinguishedName -replace '^CN=(?:\\.|[^,\\])+,', '' } | Select-Object -Unique)
            if (-not $owners.Count) { return [pscustomobject]@{ Domain = $Domain; NamedOUs = $NamedOUs; Rows = @(); Error = $null; Truncated = $false; Timing = $null } }
            $Filter += " -and ($(@($owners | ForEach-Object { "DistinguishedName -eq '$($_ -replace "'", "''")'" }) -join ' -or '))"
        }
        # One more than $Limit, to tell there are others.
        $dnsEach = $Address -and -not $hostNames.Count
        $bounded = if ($dnsEach) { @{ ResultSetSize = 301 } } elseif ($Limit -gt 0) { @{ ResultSetSize = $Limit + 1 } } else { @{} }
        # AD can't filter on the DN.
        $bases = $null
        if ($SearchBase) { $bases = @($SearchBase) }
        elseif ($OUName) {
            # With no such OU there are no results: never fall back to a domain-wide search.
            if ($null -eq $NamedOUs) {
                # Escaped as Get-ADFilterText -Wildcard does: this runspace has none of Repère's functions.
                $ouDNs = @(Get-ADOrganizationalUnit -Server $Domain -Filter "Name -like '$($OUName.Replace('\', '\5c').Replace("'", "''"))*'" -ErrorAction Stop | & $heard | ForEach-Object DistinguishedName)
                # An OU's subtree search already covers those inside it.
                $NamedOUs = @($ouDNs | Where-Object {
                    $dn = $_
                    -not ($ouDNs | Where-Object { $dn.EndsWith(",$_", [System.StringComparison]::OrdinalIgnoreCase) })
                })
            }
            $bases = $NamedOUs
        }
        # Only what the rows read: some properties (whenCreated, PrimaryGroupID) cost AD's module some 20 ms per
        # computer. CreatedBefore is compared by AD itself, in the filter, which reads the variable of that name here.
        $properties = 'Description', 'DistinguishedName', 'LastLogonDate', 'OperatingSystem', 'OperatingSystemVersion'
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $find = {
            param($With)
            if ($null -ne $bases) {
                # Each OU is asked only for what the OUs before it left: asked for the whole bound, 12 OUs of 1,500
                # computers sent 18,000 to show 2,000.
                $left = if ($bounded.Count) { [int]$bounded.ResultSetSize } else { -1 }
                foreach ($ou in $bases) {
                    if ($left -eq 0) { break }
                    $each = if ($left -gt 0) { @{ ResultSetSize = $left } } else { @{} }
                    $inOU = @(Get-ADComputer -Server $Domain -Filter $With -SearchBase $ou -Properties $properties @each -ErrorAction Stop | & $heard)
                    if ($left -gt 0) { $left = [Math]::Max(0, $left - $inOU.Count) }
                    $inOU
                }
            }
            else { Get-ADComputer -Server $Domain -Filter $With -Properties $properties @bounded -ErrorAction Stop | & $heard }
        }
        $computers = & $find $Filter
        # The computer the DNS names isn't in this domain, or not in AD: each one is looked up, as without a name.
        if ($hostNames.Count -and $HasPrefix -and -not @($computers).Count) {
            $hostNames = @()
            $dnsEach = $true
            $bounded = @{ ResultSetSize = 301 }
            $computers = & $find $plainFilter
        }
        $truncated = -not $dnsEach -and $Limit -gt 0 -and @($computers).Count -gt $Limit
        if ($truncated) { $computers = @($computers | Select-Object -First $Limit) }
        $slow = $null
        if ($dnsEach) {
            if (@($computers).Count -gt 300) {
                return [pscustomobject]@{ Domain = $Domain; NamedOUs = $NamedOUs; Rows = @(); Error = $null; Need = 'NarrowerName'; Truncated = $false; Timing = $null }
            }
            # One after the other: a runspace each would take longer than the lookups, but for a DNS that doesn't answer.
            $lookups = [System.Diagnostics.Stopwatch]::StartNew()
            $asked = @($computers)
            $done = 0
            $computers = @(foreach ($computer in $asked) {
                if ($lookups.Elapsed.TotalSeconds -ge $DnsTimeout) { break }
                if (& $hasAddress $computer.DNSHostName) { $computer }
                $done++
            })
            if ($done -lt $asked.Count) {
                $slow = (Tr 'DNS trop lent : {0} ordinateurs vérifiés sur {1} en {2} secondes. Précisez le nom.') -f $done, $asked.Count, $DnsTimeout
                if (-not $computers.Count) { throw $slow }
            }
        }
        $queryTime = $watch.ElapsedMilliseconds
        $cache = @{}
        $rows = foreach ($computer in @($computers)) { New-ResultRow $computer $Domain $Today $TextProperties $cache }
        $rows = @($rows | Sort-Object $SortBy)
        [pscustomobject]@{
            Domain    = $Domain
            NamedOUs  = $NamedOUs
            Rows      = $rows
            Error     = $null
            SlowDns   = $slow
            Truncated = $truncated
            Timing    = @{ Query = $queryTime; Rows = $watch.ElapsedMilliseconds - $queryTime; Count = $rows.Count }
        }
    }
    catch {
        [pscustomobject]@{ Domain = $Domain; NamedOUs = $null; Rows = @(); Error = $_.Exception.Message; Truncated = $false; Timing = $null }
    }
}.ToString()

# Current: the search under way, with one job per domain, and Changes, the changes made to rows while it runs, by DN.
# Stopping: cancelled jobs, disposed once they end. Dialogs: how many are open (the results wait for them to close).
# Script-scoped names below: event handlers run in the scope active when they fire.
$search = @{ Current = $null; Stopping = [System.Collections.Generic.List[object]]::new(); Dialogs = 0 }
$searchTimer = [System.Windows.Threading.DispatcherTimer]::new()
$searchTimer.Interval = [timespan]::FromMilliseconds(20)

function Set-Searching([bool]$Searching) {
    $script:searchButton.IsEnabled = -not $Searching
    $script:cancelSearchButton.Visibility = ConvertTo-Visibility $Searching
}

function Save-RowChange([string]$DistinguishedName, [string]$Property, $Value) {
    # A search under way gets the change too, as it may have read that computer before.
    if ($script:search.Current) { $script:search.Current.Changes["$DistinguishedName|$Property"] = $Value }
    Sync-ShownRow $DistinguishedName $Property $Value
}

function Sync-ShownRow([string]$DistinguishedName, [string]$Property, $Value) {
    # On the rows shown of that computer, whichever search read them: after Échap or a new search, they aren't the
    # objects the action changes. Not with Set-RowState and the others, which come back to this function. $Property
    # 'Removed': deleted from AD.
    $same = @(foreach ($row in $script:results.Rows) { if ($row.DistinguishedName -eq $DistinguishedName) { $row } })
    foreach ($row in $same) {
        switch ($Property) {
            'Description' { $row.Description = $Value; Update-RowText $row }
            'Enabled' {
                $row.Disabled = if ($Value) { $null } else { Tr 'Désactivé' }
                $row.IsOn = [bool]$Value
            }
            'DistinguishedName' {
                $row.DistinguishedName = $Value
                $row.ShortPath = Get-ShortPath $Value
                $row.OUPath = Get-OUPath $Value
                Update-RowText $row
            }
            'Removed' { $null = $script:results.Rows.Remove($row) }
        }
    }
}

function Invoke-Search([string]$ForUser) {
    # $ForUser: named when none of their computers is found.
    $searchTime.Text = ''
    Set-SearchTimingTip $searchTime $null
    Hide-SearchHint $searchHint

    $searchType    = Get-ListChoice $comboBoxSearch $searchChoices
    $noDescription = $searchType -eq 'Sans description'
    $byAddress     = $searchType -eq 'Adresse IP'
    $byKey         = $searchType -eq 'ID de clé BitLocker'
    $byList        = $searchType -eq 'Liste de noms'
    # Its box is hidden, and may still hold old text.
    $prefixText    = if ($byList) { '' } else { "$($textBoxPrefix.Text)" }
    # Trimmed once: the filter, the saved search and the sort all use this text.
    $termText      = "$($textBoxSearchTerm.Text)".Trim()
    $hasPrefix     = -not [string]::IsNullOrWhiteSpace($prefixText)
    $hasSearchTerm = -not [string]::IsNullOrWhiteSpace($termText)

    $missing = {
        param([string]$Text, $Box)
        Show-SearchHint $script:searchHint $Text $Box $script:searchField $(if ($Box) { $Box } else { $script:textBoxPrefix })
    }

    $names = @()
    if ($byList) {
        $names = @(ConvertTo-ComputerNameList $termText)
        if (-not $names.Count) {
            & $missing (Tr 'Entrez les noms des ordinateurs (ex. ORD-01, ORD-04)') $textBoxSearchTerm
            return
        }
        if ($names.Count -gt $maxListNames) {
            & $missing ((Tr 'Au plus {0} noms à la fois ({1} entrés)') -f $maxListNames, $names.Count) $textBoxSearchTerm
            return
        }
    }
    # Not a subnet or a range: each computer would be looked up in the DNS, which looks like a scan of the network.
    $address = $null
    if ($byAddress) {
        $parsed = ConvertTo-SearchAddress $termText
        if (-not $parsed.Address) {
            $text = if ($parsed.Problem -eq 'Incomplete') { Tr "Entrez l'adresse entière, ses quatre nombres (ex. 10.0.1.14) : pas un sous-réseau ni une plage" }
                    else { Tr 'Entrez une adresse IP (ex. 10.0.1.14)' }
            & $missing $text $textBoxSearchTerm
            return
        }
        $address = $parsed.Address
    }
    $keyId = $null
    if ($byKey) {
        $keyId = ConvertTo-BitLockerKeyId $termText
        if (-not $keyId) {
            & $missing (Tr "Entrez au moins les 8 premiers caractères de l'ID de la clé (ex. 6F1C2E7A)") $textBoxSearchTerm
            return
        }
    }

    $advanced = $script:AdvancedSearch
    $problem = Get-AdvancedSearchProblem $advanced
    if ($problem) {
        Show-SearchHint $searchHint $problem $script:AdvancedSearchUi.Parts.Button
        return
    }
    $narrowed = (Get-AdvancedSearchCount $advanced) -gt 0

    # Without a name or a criterion, the search would cover every computer in the domain.
    if ($noDescription -and -not ($hasPrefix -or $narrowed)) {
        & $missing (Tr 'Entrez une partie du nom') $textBoxPrefix
        return
    }
    if (-not ($hasPrefix -or $hasSearchTerm -or $narrowed)) {
        & $missing (Tr 'Entrez une partie du nom ou une description') $null
        return
    }
    $script:BitLockerKeySought = $keyId

    $prefix     = Get-ADFilterText $prefixText.Trim() -Wildcard
    $searchTerm = Get-ADFilterText $termText

    # Both boxes have to match.
    $filter = if ($hasPrefix) { "Name -like '*$prefix*'" } else { "Name -like '*'" }
    if ($noDescription) {
        $filter += " -and -not (Description -like '*')"
    }
    elseif ($byList) {
        $filter += ' -and (' + (@($names | ForEach-Object { "Name -eq '$($_ -replace "'", "''")'" }) -join ' -or ') + ')'
    }
    elseif ($byAddress -or $byKey) {
        # Each domain's search looks the address or the key up itself.
    }
    elseif ($hasSearchTerm) {
        $descFilterPart = switch ($searchType) {
            'Description commence par' { "$searchTerm*" }
            'Description termine par'  { "*$searchTerm" }
            default                    { "*$searchTerm*" }
        }
        $filter += " -and Description -like '$descFilterPart'"
    }
    # Without a description typed, computers that have none are included.
    $criteria = Get-AdvancedSearchFilter $advanced (Get-Date)
    $filter += $criteria.Filter

    # Each domain on its own (-Server), so one that can't be reached doesn't hide the others' results.
    $selectedDomain = if ($showDomains) { Get-ListChoice $comboBoxDomain $domainChoices } else { $defaultDomain }
    [string[]]$searchedDomains = @(if ($advanced.Scope -eq 'OU') { $advanced.OUDomain }
                                   elseif ($selectedDomain -eq 'Tous les domaines') { $domainList } else { $selectedDomain })

    if ($script:search.Current) { Stop-Search }

    # A description left in its hidden box isn't part of the search.
    $entry = [ordered]@{
        Domain = $selectedDomain; Type = $searchType; Prefix = $prefixText.Trim()
        Term = if ($noDescription) { '' } else { $termText }
        Advanced = ConvertTo-SavedAdvancedSearch $advanced
    }
    Add-RecentSearch $entry

    Start-ComputerSearch @{
        Filter = $filter; Domains = $searchedDomains; CreatedBefore = $criteria.CreatedBefore
        SearchBase = if ($advanced.Scope -eq 'OU') { $advanced.OU } else { '' }; OUName = if ($advanced.Scope -eq 'OUName') { $advanced.OUName } else { '' }
        Advanced = $advanced.Clone(); Address = $address; KeyId = $keyId; HasPrefix = $hasPrefix; Prefix = $prefixText.Trim(); Limit = Get-SearchLimit
        Names = $names; ForUser = $ForUser; Entry = $entry
        # By domain, filled by this search for Tout afficher. A new search looks them up again: one created or renamed
        # since is found.
        NamedOUs = @{}
        SortBy = Get-SearchSort $(if (-not ($noDescription -or $byList -or $byAddress -or $byKey) -and $hasSearchTerm) { $termText })
    }
}

function Get-SearchSort([string]$Description) {
    # By description when one was searched for, otherwise by name. The domain last, so the same name in two domains
    # keeps one order.
    if ($Description) { 'Description', 'ComputerName', 'Domain' } else { 'ComputerName', 'Domain' }
}

function Find-UserComputer([string]$Name) {
    # Every domain's computers whose description holds a user's name. The page's other criteria are cleared, so none
    # hides one of them.
    if ($script:search.Current) { Stop-Search }
    Show-Page 'computers'
    if ($showDomains) { $null = Select-ListChoice $comboBoxDomain $domainChoices 'Tous les domaines' }
    $null = Select-ListChoice $comboBoxSearch $searchChoices 'Description contient'
    Set-AdvancedSearch (New-AdvancedSearch)
    $textBoxPrefix.Text = ''
    $textBoxSearchTerm.Text = $Name
    $filterBox.Text = ''
    Invoke-Search -ForUser $Name
}

function Show-AllResult {
    # Tout afficher: as it was asked, without the limit.
    $last = $script:results.LastSearch
    if ($script:search.Current -or -not $last) { return }
    $request = $last.Clone()
    $request.Limit = 0
    $request.KeepFilters = $true
    Start-ComputerSearch $request
}

function Get-ComputerSearchControl { $textBoxPrefix, $textBoxSearchTerm, $script:searchButton }

function Start-ComputerSearch($Request) {
    # The previous rows stay until every domain has answered.
    $script:showAllButton.Visibility = 'Collapsed'
    $search.Current = $Request.Clone()
    $search.Current.Request = $Request
    $search.Current.Watch = [System.Diagnostics.Stopwatch]::StartNew()
    $search.Current.Typed = Get-TypedSearch (Get-ComputerSearchControl)
    $search.Current.Jobs = @()
    $search.Current.Changes = @{}
    $search.Current.Today = (Get-Date).Date
    $search.Current.TextProperties = @(Get-TextProperty)
    $search.Current.Before = @{
        Text = $resultsCount.Text; ToolTip = $resultsCount.ToolTip
        IsError = $resultsCount.ReadLocalValue([System.Windows.Controls.TextBlock]::ForegroundProperty) -ne [System.Windows.DependencyProperty]::UnsetValue
    }
    $resultsCount.Text = Tr 'Recherche…'
    $resultsCount.ToolTip = $null
    Set-CountError $false
    $root.FindName('results_not_found').Visibility = 'Collapsed'
    Set-Searching $true
    Start-DomainSearch
    $searchTimer.Start()
}

function Start-DomainSearch {
    # The runspaces may still be loading the AD module right after start.
    $current = $script:search.Current
    if ($current.Jobs.Count -or $script:searchPool.RunspacePoolStateInfo.State -ne 'Opened') { return }
    $current.Jobs = @(foreach ($domain in $current.Domains) {
        $shell = [powershell]::Create()
        $shell.RunspacePool = $script:searchPool
        $knownOUs = if ($current.OUName -and $current.NamedOUs.ContainsKey($domain)) { , $current.NamedOUs[$domain] } else { $null }
        $clock = New-SearchClock
        $null = $shell.AddScript($script:domainSearchScript).AddParameters(@{
            Domain = $domain; Filter = $current.Filter; SearchBase = $current.SearchBase; OUName = $current.OUName; NamedOUs = $knownOUs; CreatedBefore = $current.CreatedBefore
            Address = $current.Address; KeyId = $current.KeyId; HasPrefix = $current.HasPrefix
            RowBuilder = $script:rowBuilderScript; SpecsPath = $script:SpecsCollectorPath; Today = $current.Today; TextProperties = $current.TextProperties
            Limit = $current.Limit; SortBy = $current.SortBy; Clock = $clock
        })
        @{ Domain = $domain; Shell = $shell; Handle = $shell.BeginInvoke(); Cancelled = $false; TimedOut = $false; Clock = $clock }
    })
}

function Remove-StoppedJob {
    foreach ($job in @($script:search.Stopping)) {
        if ($job.Handle.IsCompleted) {
            $job.Shell.Dispose()
            $script:search.Stopping.Remove($job) | Out-Null
        }
    }
}

function Update-Search {
    Remove-StoppedJob
    $current = $script:search.Current
    if (-not $current) { $script:searchTimer.Stop(); return }
    if ($script:searchPool.RunspacePoolStateInfo.State -eq 'Broken') {
        $script:searchTimer.Stop()
        $script:search.Current = $null
        Set-Searching $false
        Show-SearchError ((Tr 'Erreur : recherche impossible ({0})') -f $script:searchPool.RunspacePoolStateInfo.Reason.Message)
        return
    }
    Start-DomainSearch
    if (-not $current.Jobs.Count) { return }
    Stop-SilentSearch $current.Jobs
    $pending = @($current.Jobs | Where-Object { -not $_.Handle.IsCompleted -and -not $_.TimedOut })
    if ($pending.Count) {
        if ($current.Watch.ElapsedMilliseconds -ge 1000) {
            $script:resultsCount.Text = (Tr 'Recherche… (en attente : {0})') -f (@($pending | ForEach-Object { $_.Domain }) -join ', ')
        }
        return
    }
    # A dialog acts on the rows shown: they're replaced once it's closed.
    $current.Watch.Stop()
    if ($script:search.Dialogs -gt 0) {
        $script:resultsCount.Text = Tr 'Recherche…'
        return
    }
    Complete-Search
}

function Stop-Search {
    # Those that have answered are shown.
    $current = $script:search.Current
    if (-not $current) { return }
    foreach ($job in $current.Jobs) {
        if (-not $job.Handle.IsCompleted -and -not $job.TimedOut) {
            $job.Cancelled = $true
            # Not waited for: a query stuck on an unreachable DC may only end on its own.
            $null = $job.Shell.BeginStop($null, $null)
            $script:search.Stopping.Add($job)
        }
    }
    Complete-Search
}

function Restore-ResultCount($Before) {
    if ($script:results.Searched -and -not $script:results.Failed) {
        Set-ResultCount $script:results.Rows.Count
        Update-ComputerNotFound
        return
    }
    $script:resultsCount.Text = $Before.Text
    $script:resultsCount.ToolTip = $Before.ToolTip
    Set-CountError $Before.IsError
}

$script:OnlineForLoneResult = $false
function Show-SearchResult($Typed) {
    # A lone result is probably the computer sought, so it's checked online. The En ligne column goes with it if this is
    # what showed it. The keys last: changing the columns would lose them.
    if ((Get-ShownCount) -eq 1) {
        if (-not $gridColumns.Shown['Online']) { $script:OnlineForLoneResult = $true }
        Start-OnlineCheck @($dataGrid.Items[0]) -Quiet
    }
    elseif ($script:OnlineForLoneResult) {
        $script:OnlineForLoneResult = $false
        $gridColumns.Shown['Online'] = $false
        Update-ColumnVisibility
    }
    Set-ResultFocus $dataGrid (Get-ComputerSearchControl) $Typed
}

function Merge-RowChange($Changes, $Found) {
    # The rows a search read may be from before the changes made meanwhile. A computer moved is followed to each DN it
    # had: what was changed before a move is under its DN of then.
    foreach ($domainRows in @($Found)) {
        foreach ($row in @($domainRows)) {
            $dn = $row.DistinguishedName
            # Each DN once: moved back where it was, it would go round.
            $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            while ($seen.Add($dn)) {
                if ($Changes.ContainsKey("$dn|Removed")) { $row | Add-Member Removed $true -Force; break }
                if ($Changes.ContainsKey("$dn|Description")) { Set-RowDescription $row $Changes["$dn|Description"] }
                if ($Changes.ContainsKey("$dn|Enabled")) { Set-RowState $row ([bool]$Changes["$dn|Enabled"]) }
                if (-not $Changes.ContainsKey("$dn|DistinguishedName")) { break }
                $dn = $Changes["$dn|DistinguishedName"]
                Set-RowLocation $row $dn
            }
        }
    }
}

function Complete-Search {
    $current = $script:search.Current
    $script:searchTimer.Stop()
    $script:search.Current = $null
    Set-Searching $false

    $found = [System.Collections.Generic.List[object]]::new()
    $timings = [ordered]@{}
    $errors = [ordered]@{}
    $cancelled = [System.Collections.Generic.List[string]]::new()
    $truncated = [System.Collections.Generic.List[string]]::new()
    $slowDns = [ordered]@{}
    $needs = [System.Collections.Generic.List[string]]::new()
    $timedOut = [System.Collections.Generic.List[string]]::new()
    foreach ($job in $current.Jobs) {
        if ($job.TimedOut) {
            $errors[$job.Domain] = Get-SearchTimeoutText
            $timedOut.Add($job.Domain)
            continue
        }
        if ($job.Cancelled) {
            $cancelled.Add($job.Domain)
            continue
        }
        try {
            $answer = @($job.Shell.EndInvoke($job.Handle))[0]
        }
        catch {
            $answer = [pscustomobject]@{ Domain = $job.Domain; NamedOUs = $null; Rows = @(); Error = $_.Exception.Message; Truncated = $false }
        }
        finally {
            $job.Shell.Dispose()
        }
        if ($answer.Error) {
            Write-Host ((Tr 'Erreur de recherche AD ({0}) : {1}') -f $job.Domain, $answer.Error)
            $errors[$job.Domain] = $answer.Error
            # The OUs may have been renamed or deleted since: Tout afficher looks them up again.
            if ($current.OUName) { $current.NamedOUs.Remove($job.Domain) }
            continue
        }
        if ($current.OUName -and $null -ne $answer.NamedOUs) { $current.NamedOUs[$job.Domain] = @($answer.NamedOUs) }
        if ($answer.Truncated) { $truncated.Add($job.Domain) }
        if ($answer.PSObject.Properties['SlowDns'] -and $answer.SlowDns) { $slowDns[$job.Domain] = $answer.SlowDns }
        if ($answer.PSObject.Properties['Need'] -and $answer.Need) { $needs.Add($answer.Need) }
        if ($answer.PSObject.Properties['Timing'] -and $answer.Timing) { $timings[$job.Domain] = $answer.Timing }
        $found.Add($answer.Rows)
    }

    # What was changed meanwhile wins over what was read.
    if ($current.Changes.Count) { Merge-RowChange $current.Changes $found }

    # No domain answered: the previous results stay, with the search Tout afficher runs again.
    $succeeded = $current.Jobs.Count - $cancelled.Count - $errors.Count
    if ($succeeded -le 0 -and -not $errors.Count) {
        Restore-ResultCount $current.Before
        $script:searchTime.Text = Tr 'recherche annulée'
        return
    }

    # An empty grid and the error rather than the previous rows.
    try {
        $searchedDomains = $current.Domains
        $script:results.Searched = $true
        $script:results.Shown = $current
        $script:results.LastSearch = $current.Request
        $script:results.Answered = @($current.Domains | Where-Object { -not $errors.Contains($_) -and -not $cancelled.Contains($_) })
        $script:results.Failed = $false
        $script:results.ErrorText = ''
        $script:results.ErrorDetails = ''
        $script:results.NotFound = @()
        $script:results.Unanswered = @()
        $script:results.Need = $null
        $script:results.Truncated = @{ Domains = @($truncated); Limit = $current.Limit; MultiDomain = $current.Domains.Count -gt 1 }
        $script:results.Today = $current.Today
        $script:resultsScope.Text = if ($searchedDomains.Count -gt 1) { (Tr 'dans {0} domaines') -f $searchedDomains.Count } else { (Tr 'dans {0}') -f $searchedDomains[0] }
        # An OU chosen already says its domain.
        foreach ($part in @(Format-AdvancedSearch $current.Advanced)) { $script:resultsScope.Text += ", $part" }
        if ($current.Address) { $script:resultsScope.Text += ', ' + ((Tr 'adresse {0}') -f $current.Address) }
        if (@($current.Names).Count) { $script:resultsScope.Text += ', ' + ((Tr 'liste de noms ({0})') -f @($current.Names).Count) }
        $rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
        $details = @(@($errors.Keys | ForEach-Object { (Tr '{0} : {1}') -f $_, $errors[$_] }) + @($cancelled | ForEach-Object { (Tr '{0} : recherche annulée') -f $_ }) + @($slowDns.Keys | ForEach-Object { (Tr '{0} : {1}') -f $_, $slowDns[$_] })) -join "`n"

        if ($succeeded -le 0) {
            $script:results.Failed = $true
            Show-ResultRow $rows
            Update-ComputerNotFound
            $message = if ($errors.Count -eq 1) { (Tr 'Erreur : {0}') -f @($errors.Values)[0] } else { Tr 'Erreur dans tous les domaines' }
            if ($cancelled.Count) { $message += ' ' + ((Tr '(annulé : {0})') -f ($cancelled -join ', ')) }
            Show-SearchError $message $(if ($errors.Count -gt 1 -or $cancelled.Count) { $details })
            Show-SearchTime $current.Watch
            return
        }

        $missing = @()
        $failed = @($errors.Keys | Where-Object { -not $timedOut.Contains($_) })
        if ($failed.Count) { $missing += (Tr 'erreur : {0}') -f ($failed -join ', ') }
        if ($timedOut.Count) { $missing += (Tr 'sans réponse : {0}') -f ($timedOut -join ', ') }
        if ($cancelled.Count) { $missing += (Tr 'annulé : {0}') -f ($cancelled -join ', ') }
        if ($slowDns.Count) { $missing += (Tr 'DNS trop lent, liste incomplète : {0}') -f (@($slowDns.Keys) -join ', ') }
        if ($missing.Count) {
            $script:results.ErrorText = "($($missing -join (Tr ' ; ')))"
            $script:results.ErrorDetails = $details
        }
        # @(): an empty result stays an empty list rather than becoming $null.
        $all = @(if ($found.Count -eq 1 -and -not $current.Changes.Count) { $found[0] }
                 else { foreach ($domainRows in $found) { foreach ($row in $domainRows) { if (-not $row.PSObject.Properties['Removed']) { $row } } } })
        if ($found.Count -gt 1) { $all = @($all | Sort-Object $current.SortBy) }
        # Adding thousands of rows one by one takes a while.
        $rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new([object[]]$all)
        $script:results.TextStale = (@(Get-TextProperty) -join ',') -ne ($current.TextProperties -join ',')
        $foundNames = [System.Collections.Generic.HashSet[string]]::new([string[]]@($all | ForEach-Object { [string]$_.ComputerName }), [System.StringComparer]::OrdinalIgnoreCase)
        $script:results.NotFound = @($current.Names | Where-Object { -not $foundNames.Contains($_) })
        $script:results.Unanswered = @(@($errors.Keys) + @($cancelled))
        # Asked for only when no domain found the computer. A search has a name or not, so its domains need the same
        # thing.
        if ($needs.Count -and -not $all.Count) { $script:results.Need = @{ Kind = $needs[0]; Address = $current.Address; Prefix = $current.Prefix } }
        $shownIn = [System.Diagnostics.Stopwatch]::StartNew()
        Show-ResultRow $rows -KeepFilters:([bool]$current['KeepFilters'])
        Set-ResultCount $rows.Count
        Update-ComputerNotFound
        $table = Get-SearchTimingTable $timings $shownIn.ElapsedMilliseconds
        Show-SearchResult $current.Typed
        Show-SearchTime $current.Watch $table
        if ($script:results.Need) { Show-AddressNeed $script:results.Need }
    }
    catch {
        Write-Host ((Tr 'Erreur de recherche : {0}') -f $_)
        $script:results.Failed = $true
        $script:results.NotFound = @()
        Show-ResultRow ([System.Collections.ObjectModel.ObservableCollection[object]]::new())
        Update-ComputerNotFound
        Show-SearchError ((Tr 'Erreur : {0}') -f $_.Exception.Message)
        Show-SearchTime $current.Watch
    }
}

$searchTimer.Add_Tick({ Update-Search })
$searchButton.Add_Click({ Invoke-Search })
$cancelSearchButton.Add_Click({ Stop-Search })

# The runspaces aren't waited for: a query stuck on an unreachable DC would keep the process alive.
$win.Add_Closed({
    if ($script:search.Current) { Stop-Search }
})

function Invoke-FilterChange {
    Update-ShownResult
    if ($results.Searched -and $results.Rows.Count -and -not $search.Current) { Set-ResultCount $results.Rows.Count }
}
# Each filter redraws the grid, about 0.15 s with thousands of rows: it then waits for a pause in the typing.
$filterTimer = [System.Windows.Threading.DispatcherTimer]::new()
$filterTimer.Interval = [timespan]::FromMilliseconds(200)
$filterTimer.Add_Tick({
    $script:filterTimer.Stop()
    Invoke-FilterChange
})
$filterBox.Add_TextChanged({
    $script:filterTimer.Stop()
    if ($results.Rows.Count -ge 1000) { $script:filterTimer.Start() } else { Invoke-FilterChange }
})

# Kept in apparence.json. A column's key is its SortMemberPath. Default: the layout before any change. Loaded: the
# layout at start, so it's only saved when it changed.
$gridColumns = @{ ByKey = [ordered]@{}; Shown = @{}; Items = @{}; Default = $null; Loaded = ''; Updating = $false; Menu = [System.Windows.Controls.ContextMenu]::new() }
foreach ($column in $dataGrid.Columns) {
    $gridColumns.ByKey[$column.SortMemberPath] = $column
    $gridColumns.Shown[$column.SortMemberPath] = $column.SortMemberPath -ne 'Online'
}

function Get-ColumnLayout {
    # En ligne is saved hidden: it only has something to show after Vérifier en ligne.
    @(foreach ($key in $gridColumns.ByKey.Keys) {
        $column = $gridColumns.ByKey[$key]
        $width = Get-SavedColumnWidth $column
        [ordered]@{ Key = $key; Visible = [bool]$gridColumns.Shown[$key] -and $key -ne 'Online'; Width = $width.Width; Unit = $width.Unit; Index = $column.DisplayIndex }
    })
}
Register-ColumnResize $dataGrid

function Update-ColumnVisibility {
    # The filter box searches the visible columns only, so the rows are filtered again.
    $gridColumns.Updating = $true
    try {
        foreach ($key in $gridColumns.ByKey.Keys) {
            $shown = $key -eq 'ComputerName' -or ($gridColumns.Shown[$key] -and ($key -ne 'Domain' -or $showDomains))
            $gridColumns.ByKey[$key].Visibility = ConvertTo-Visibility $shown
            if ($gridColumns.Items.Contains($key)) { $gridColumns.Items[$key].IsChecked = [bool]$gridColumns.Shown[$key] }
        }
    }
    finally { $gridColumns.Updating = $false }
    $unfiltered = Sync-ColumnFilter $computerFilter
    # Rebuilt now only when something is filtered: thousands of rows take a moment.
    if ($results.Query) {
        Update-AllRowText
        if ($results.View) { $results.View.Refresh() }
    }
    else { $results.TextStale = $true }
    if ($unfiltered) { Update-ShownResult }
    Update-EmptyState
    if ($results.Searched -and $results.Rows.Count -and -not $search.Current) { Set-ResultCount $results.Rows.Count }
}

function Set-ColumnLayout($Layout) {
    # The columns a layout doesn't know keep their default place after the others. Values that don't make sense are left
    # out.
    $known = @($Layout | Where-Object { $_ -and $gridColumns.ByKey.Contains([string]$_.Key) } | Sort-Object { [int]$_.Index })
    $knownKeys = @($known | ForEach-Object { [string]$_.Key })
    $order = @($knownKeys) + @($gridColumns.ByKey.Keys | Where-Object { $_ -notin $knownKeys })
    for ($i = 0; $i -lt $order.Count; $i++) { $gridColumns.ByKey[$order[$i]].DisplayIndex = $i }
    foreach ($entry in $known) {
        $key = [string]$entry.Key
        if ($key -ne 'ComputerName') { $gridColumns.Shown[$key] = [bool]$entry.Visible }
        $width = 0.0
        if ([double]::TryParse("$($entry.Width)", [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$width)) {
            if ($entry.Unit -eq 'Pixel' -and $width -ge 30) { $gridColumns.ByKey[$key].Width = [System.Windows.Controls.DataGridLength]::new($width, 'Pixel') }
            elseif ($entry.Unit -eq 'Star' -and $width -gt 0) { $gridColumns.ByKey[$key].Width = [System.Windows.Controls.DataGridLength]::new($width, 'Star') }
        }
    }
    Update-ColumnVisibility
}

foreach ($key in $gridColumns.ByKey.Keys) {
    if ($key -eq 'ComputerName' -or ($key -eq 'Domain' -and -not $showDomains)) { continue }
    $item = [System.Windows.Controls.MenuItem]::new()
    $item.Header = [string]$gridColumns.ByKey[$key].Header
    $item.Name = "column_$key"
    $item.Tag = $key
    $item.IsCheckable = $true
    $item.StaysOpenOnClick = $true
    # By a click or a screen reader, not by Update-ColumnVisibility.
    $toggled = {
        param($item)
        if ($script:gridColumns.Updating) { return }
        $script:gridColumns.Shown[$item.Tag] = $item.IsChecked
        Update-ColumnVisibility
    }
    $item.Add_Checked($toggled)
    $item.Add_Unchecked($toggled)
    $gridColumns.Items[$key] = $item
    $gridColumns.Menu.Items.Add($item) | Out-Null
}
$gridColumns.Menu.Items.Add([System.Windows.Controls.Separator]::new()) | Out-Null
$resetColumns = [System.Windows.Controls.MenuItem]::new()
$resetColumns.Header = Tr 'Réinitialiser les colonnes'
$resetColumns.Name = 'column_reset'
$resetColumns.Add_Click({ Set-ColumnLayout $script:gridColumns.Default })
$gridColumns.Menu.Items.Add($resetColumns) | Out-Null

# A header with its own style gets it too.
$headerStyle = [System.Windows.Style]::new([System.Windows.Controls.Primitives.DataGridColumnHeader], $dataGrid.ColumnHeaderStyle)
$headerStyle.Setters.Add([System.Windows.Setter]::new([System.Windows.FrameworkElement]::ContextMenuProperty, $gridColumns.Menu))
$dataGrid.ColumnHeaderStyle = $headerStyle
foreach ($column in $dataGrid.Columns) {
    if ($column.HeaderStyle) {
        $style = [System.Windows.Style]::new([System.Windows.Controls.Primitives.DataGridColumnHeader], $column.HeaderStyle)
        $style.Setters.Add([System.Windows.Setter]::new([System.Windows.FrameworkElement]::ContextMenuProperty, $gridColumns.Menu))
        $column.HeaderStyle = $style
    }
}
$columnsButton = $root.FindName('columns')
$columnsButton.ContextMenu = $gridColumns.Menu
$columnsButton.Add_Click({ Open-ButtonMenu $columnsButton })
# Once closed, it goes back to opening where it's right-clicked.
$gridColumns.Menu.Add_Closed({
    param($menu)
    $menu.ClearValue([System.Windows.Controls.ContextMenu]::PlacementTargetProperty)
    $menu.ClearValue([System.Windows.Controls.ContextMenu]::PlacementProperty)
})

$computerFilter = Initialize-ColumnFilter -Grid $dataGrid -Prefix '' -Toggle $root.FindName('column_filters') -Menu $gridColumns.Menu -Setting 'Computers' `
    -Holder $results -QueryKey 'Query' -OnChange { Invoke-FilterChange } -Specs @{
        Disabled     = @{ Empty = (Tr 'Activé') }
        ComputerName = @{ Mode = 'Text' }
        Description  = @{ Empty = (Tr 'Aucune description') }
        LastLogon    = @{ Mode = 'Age' }
        OSBuild      = @{ Property = 'OSShort'; Empty = (Tr 'Inconnu') }
        ShortPath    = @{ Property = 'OUPath' }
        Online       = @{ Property = 'OnlineLabel'; Empty = (Tr 'Non vérifié') }
    }
$rowFilter = New-RowFilter $computerFilter

$gridColumns.Default = Get-ColumnLayout
if ($script:Appearance.Columns) {
    try { Set-ColumnLayout $script:Appearance.Columns }
    catch {
        # A hand-edited settings file shouldn't keep Repère from starting.
        Write-Host ((Tr 'Colonnes ignorées : {0}') -f $_)
        Set-ColumnLayout $gridColumns.Default
    }
}
else {
    Update-ColumnVisibility
}
# Taken once the grid is shown, when its columns have their final order.
$win.Add_ContentRendered({ if (-not $script:gridColumns.Loaded) { $script:gridColumns.Loaded = Get-ColumnLayout | ConvertTo-Json -Compress } })

$win.Add_Closing({
    $layout = Get-ColumnLayout
    if ($script:gridColumns.Loaded -and ($layout | ConvertTo-Json -Compress) -ne $script:gridColumns.Loaded) {
        $script:Appearance.Columns = $layout
        Save-Appearance
    }
})

function Get-ComputerExportField($Columns) {
    # The columns whose grid text isn't the whole value: Compte is an icon, Système a short name, En ligne a badge and
    # an address. Dernière connexion writes its date rather than the age shown, only true today.
    $enabled = Tr 'Activé'
    $fields = @{
        Disabled  = @{ Value = { param($Row) if ($Row.Disabled) { $Row.Disabled } else { $enabled } }.GetNewClosure() }
        OSBuild   = @{ Value = 'OSShort' }, @{ Header = (Tr 'Version de Windows'); Value = 'OSFull' }
        ShortPath = @{ Value = 'OUPath' }
        Online    = @{ Value = 'OnlineLabel' }, @{ Header = (Tr 'Adresse IP'); Value = 'OnlineAddress' }
    }
    Get-ExportField $Columns $fields @(@{ Header = (Tr 'Nom distinctif'); Value = 'DistinguishedName' })
}

function Get-ComputerExportName([datetime]$Date) {
    # The domain of the search whose rows are shown, none for several. The date in the Gregorian calendar whatever the
    # culture's (-f would write 2569 in th-TH), so exports sort by name.
    $searched = @(if ($results.LastSearch) { $results.LastSearch.Domains })
    $scope = if ($searched.Count -eq 1) { '_' + ([string]$searched[0] -replace '[^\w\.\-]+', '-').ToLowerInvariant() } else { '' }
    [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, (Tr 'Repere_ordinateurs{0}_{1:yyyy-MM-dd}.csv'), $scope, $Date)
}

function Export-ShownRow {
    # As CSV for French Excel: UTF-8 with a BOM, the culture's list separator.
    $rows = @(if ($results.View) { foreach ($row in $results.View) { $row } })
    if (-not $rows.Count) { return }
    $path = Get-TestHook EXPORT_PATH
    if (-not $path) {
        $dialog = [Microsoft.Win32.SaveFileDialog]::new()
        $dialog.Title = Tr 'Exporter les ordinateurs'
        $dialog.Filter = Tr 'Fichiers CSV (*.csv)|*.csv'
        $dialog.FileName = Get-ComputerExportName (Get-Date)
        $dialog.InitialDirectory = [Environment]::GetFolderPath('MyDocuments')
        if (-not $dialog.ShowDialog($win)) { return }
        $path = $dialog.FileName
    }
    try {
        Set-Content -LiteralPath $path -Value (ConvertTo-ExportCsv $rows (Get-ComputerExportField $dataGrid.Columns)) -Encoding utf8BOM -ErrorAction Stop
        $searchTime.Text = if ($rows.Count -eq 1) { Tr '· 1 ligne exportée' } else { (Tr '· {0} lignes exportées') -f $rows.Count }
        Set-SearchTimingTip $searchTime $null
        $searchTime.ToolTip = $path
    }
    catch {
        Show-Dialog -Title (Tr 'Exporter les ordinateurs') -Icon 'xcircle' -Tone 'danger' -Message ((Tr "Impossible d'enregistrer {0} : {1}") -f $path, $_.Exception.Message)
    }
}
$exportButton.Add_Click({ Export-ShownRow })

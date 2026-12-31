# The Utilisateurs and Groupes pages' search (SearchPage.ps1), on the users' page with only the controls a search reads:
# what Tout afficher runs again after a search cancelled before any domain answered (#235), a search asked for while
# another runs (#237), the cancelled jobs the page's timer disposes of (#237), the width a column resized keeps
# (#277), and a change's result on the rows shown, whichever search read them (the computers' too).

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    # ComputerPage.ps1 loads only with the window: Remove-StoppedJob alone, from its source.
    $computerPage = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerPage.ps1')
    $definition = $computerPage.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Remove-StoppedJob' }, $true)
    . ([scriptblock]::Create($definition.Extent.Text))
    # What the main script and ComputerPage.ps1 (not loaded without the window) give every page: the cancelled jobs
    # still ending, the row builder the search runspaces are passed (unused by the scripts here), the domains offered,
    # ConvertTo-Visibility, and Save-SearchSetting (nothing saved here).
    $script:search = @{ Current = $null; Stopping = [System.Collections.Generic.List[object]]::new(); Dialogs = 0 }
    $script:rowBuilderScript = ''
    $script:showDomains = $true
    $script:defaultDomain = 'demo.local'
    function ConvertTo-Visibility([bool]$Visible) {
        if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    }
    function Save-SearchSetting {}

    function New-TestPage([string]$Script) {
        # The users' page, its rows those of a search for « bert » in demo.local that found more than the limit, and
        # $Script as its search runspaces' script.
        $root = [System.Windows.Markup.XamlReader]::Parse(@'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <ComboBox x:Name="user_domain"/>
  <ComboBox x:Name="user_search_type"/>
  <TextBox x:Name="user_query"/>
  <Border x:Name="user_search_hint"><TextBlock/></Border>
  <Button x:Name="user_search"/>
  <Button x:Name="user_cancel"/>
  <Button x:Name="user_show_all"/>
  <Button x:Name="user_export"/>
  <TextBlock x:Name="user_count"/>
  <TextBlock x:Name="user_time"/>
  <Border x:Name="user_not_found"/>
  <Border x:Name="user_empty"/>
  <TextBlock x:Name="user_empty_text"/>
  <TextBlock x:Name="user_scope"/>
  <DataGrid x:Name="user_grid"/>
</StackPanel>
'@)
        foreach ($domain in @(Tr 'Tous les domaines') + $script:domainList) { $null = $root.FindName('user_domain').Items.Add($domain) }
        foreach ($type in $script:UserPage.Types.Keys) { $null = $root.FindName('user_search_type').Items.Add($type) }
        $root.FindName('user_search_type').SelectedItem = Tr 'Nom, identifiant ou courriel'
        $page = $script:UserPage.Clone()
        $rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new([object[]]@([pscustomobject]@{ Name = 'Bertrand' }))
        $page.Root = $root; $page.Script = $Script; $page.Search = $null; $page.Timer = [System.Windows.Threading.DispatcherTimer]::new()
        $page.Rows = $rows; $page.View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($rows); $page.Errors = [ordered]@{}; $page.NotFound = @()
        $page.Truncated = @{ Domains = @('demo.local'); Limit = 1; MultiDomain = $false }
        $page.LastRequest = @{ Filter = '(anr=bert)'; Domains = @('demo.local'); Extra = @{}; Type = (Tr 'Nom, identifiant ou courriel'); Text = 'bert'; Limit = 1 }
        $page
    }

    function Start-WiderSearch($Page) {
        # Rechercher, for « a » in every domain.
        $Page.Root.FindName('user_domain').SelectedItem = Tr 'Tous les domaines'
        $Page.Root.FindName('user_query').Text = 'a'
        Invoke-PageSearch $Page
    }

    function Wait-StoppedJob {
        foreach ($job in @($script:search.Stopping)) {
            $null = $job.Handle.AsyncWaitHandle.WaitOne(10000)
            $job.Shell.Dispose()
        }
        $script:search.Stopping.Clear()
    }
}

Describe 'Tout afficher after a search cancelled before any domain answered (#235)' {
    BeforeEach { $script:SavedPageSearchSettings = $script:PageSearchSettings.Clone() }
    AfterEach {
        Wait-StoppedJob
        if ($script:searchPool) { $script:searchPool.Dispose(); $script:searchPool = $null }
        $script:PageSearchSettings = $script:SavedPageSearchSettings
    }

    It 'Runs the search shown again, when the runspaces were not ready yet' {
        # A pool not opened: the search has no job yet when it's cancelled.
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2)
        $page = New-TestPage ''
        $shown = $page.LastRequest
        Start-WiderSearch $page
        $page.Search.Request.Text | Should -BeExactly 'a'
        Stop-PageSearch $page
        $page.Search | Should -BeNullOrEmpty
        $page.LastRequest.Text | Should -BeExactly 'bert'
        [object]::ReferenceEquals($page.LastRequest, $shown) | Should -BeTrue
        $page.Root.FindName('user_show_all').Visibility | Should -Be 'Visible'
        Show-PageAll $page
        $page.Search.Request.Filter | Should -BeExactly '(anr=bert)'
        @($page.Search.Request.Domains) | Should -Be @('demo.local')
        $page.Search.Request.Limit | Should -Be 0
        $page.Search.Request.KeepFilters | Should -BeTrue
        Stop-PageSearch $page
    }

    It 'Runs the search shown again, when every domain was stopped before it answered' {
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2)
        $script:searchPool.Open()
        # Each domain takes long enough to be stopped first.
        $page = New-TestPage 'param($Domain, $LdapFilter, $RowBuilder, $Limit, $LockedOnly, $Today, $Clock) Start-Sleep -Seconds 30'
        $shown = $page.LastRequest
        Start-WiderSearch $page
        @($page.Search.Jobs).Count | Should -Be 2
        Stop-PageSearch $page
        $page.LastRequest.Text | Should -BeExactly 'bert'
        [object]::ReferenceEquals($page.LastRequest, $shown) | Should -BeTrue
        $page.Root.FindName('user_count').Text | Should -BeLike '1 utilisateur · limite de 1 atteinte*'
        $page.Root.FindName('user_show_all').Visibility | Should -Be 'Visible'
        Show-PageAll $page
        $page.Search.Request.Filter | Should -BeExactly '(anr=bert)'
        $page.Search.Request.Limit | Should -Be 0
        Stop-PageSearch $page
    }
}

Describe 'A column resized keeps its width (#277)' {
    BeforeAll {
        function New-TestGrid {
            # A window with a grid like the users' page: pixel columns and star ones, Domaine among them to hide.
            $window = [System.Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Width="1000" Height="300" Left="-3000" Top="0" ShowActivated="False" ShowInTaskbar="False">
  <DataGrid AutoGenerateColumns="False" CanUserResizeColumns="True">
    <DataGrid.Columns>
      <DataGridTextColumn Header="État" Width="105"/>
      <DataGridTextColumn Header="Nom" Width="1.5*" MinWidth="130"/>
      <DataGridTextColumn Header="Identifiant" Width="*" MinWidth="95"/>
      <DataGridTextColumn Header="Domaine" Width="125"/>
      <DataGridTextColumn Header="Emplacement" Width="*" MinWidth="105"/>
    </DataGrid.Columns>
  </DataGrid>
</Window>
'@)
            $window.Show()
            $window.UpdateLayout()
            # The grid works out its columns' room once the dispatcher has run what the layout queued.
            $window.Dispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
            Register-ColumnResize $window.Content
            $window
        }

        function Get-Gripper($Grid, [string]$Header, [string]$Edge) {
            # A column header's left or right edge, the thumb a drag or a double-click resizes the column with.
            $found = [System.Collections.Generic.Stack[object]]::new()
            $found.Push($Grid)
            while ($found.Count) {
                $element = $found.Pop()
                if ($element -is [System.Windows.Controls.Primitives.DataGridColumnHeader] -and $element.Column -and "$($element.Column.Header)" -eq $Header) {
                    return $element.Template.FindName("PART_$($Edge)HeaderGripper", $element)
                }
                for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($element); $i++) { $found.Push([System.Windows.Media.VisualTreeHelper]::GetChild($element, $i)) }
            }
        }

        function Invoke-HeaderDrag($Grid, [string]$Header, [string]$Edge, [double]$By) {
            # What a drag of the header's edge does: WPF's own resizing, step by step, then the edge let go.
            $gripper = Get-Gripper $Grid $Header $Edge
            $gripper.RaiseEvent([System.Windows.Controls.Primitives.DragStartedEventArgs]::new(0, 0))
            for ($i = 0; $i -lt 5; $i++) {
                $gripper.RaiseEvent([System.Windows.Controls.Primitives.DragDeltaEventArgs]::new($By / 5, 0))
                $Grid.UpdateLayout()
            }
            $gripper.RaiseEvent([System.Windows.Controls.Primitives.DragCompletedEventArgs]::new($By, 0, $false))
            $Grid.UpdateLayout()
        }

        function Get-TestColumn($Grid, [string]$Header) { @($Grid.Columns | Where-Object { "$($_.Header)" -eq $Header })[0] }
    }

    It 'Keeps the width a star column was dragged to when another column is hidden or the window narrows' {
        $window = New-TestGrid
        try {
            $grid = $window.Content
            $name = Get-TestColumn $grid 'Nom'
            Invoke-HeaderDrag $grid 'Nom' 'Right' 80
            $chosen = $name.ActualWidth
            $name.Width.UnitType | Should -Be 'Pixel'
            (Get-SavedColumnWidth $name).Unit | Should -BeExactly 'Pixel'
            (Get-SavedColumnWidth $name).Width | Should -Be ([Math]::Round($chosen, 2))
            # Domaine hidden (a search of one domain), then a narrower window: Nom stays as wide, the stars share the rest.
            (Get-TestColumn $grid 'Domaine').Visibility = 'Collapsed'
            $window.Width = 900
            $window.UpdateLayout()
            $name.ActualWidth | Should -Be $chosen
            (Get-TestColumn $grid 'Identifiant').Width.IsStar | Should -BeTrue
        }
        finally { $window.Close() }
    }

    It 'Resizes the column shown before a header from its left edge' {
        $window = New-TestGrid
        try {
            $grid = $window.Content
            Invoke-HeaderDrag $grid 'Identifiant' 'Left' 60
            (Get-TestColumn $grid 'Nom').Width.UnitType | Should -Be 'Pixel'
            (Get-TestColumn $grid 'Identifiant').Width.IsStar | Should -BeTrue
        }
        finally { $window.Close() }
    }

    It 'Saves a column fitted to its content as wide as it shows' {
        $window = New-TestGrid
        try {
            $grid = $window.Content
            $gripper = Get-Gripper $grid 'Nom' 'Right'
            $click = [System.Windows.Input.MouseButtonEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0, 'Left')
            $click.RoutedEvent = [System.Windows.Controls.Control]::MouseDoubleClickEvent
            $gripper.RaiseEvent($click)
            $grid.UpdateLayout()
            $name = Get-TestColumn $grid 'Nom'
            $name.Width.IsAuto | Should -BeTrue
            $saved = Get-SavedColumnWidth $name
            $saved.Unit | Should -BeExactly 'Pixel'
            $saved.Width | Should -Be ([Math]::Round($name.ActualWidth, 2))
            $saved.Width | Should -BeGreaterOrEqual 30
        }
        finally { $window.Close() }
    }
}

Describe 'A search asked for while another runs (#237)' {
    BeforeEach {
        $script:SavedPageSearchSettings = $script:PageSearchSettings.Clone()
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 4)
        $script:searchPool.Open()
    }
    AfterEach {
        Wait-StoppedJob
        if ($script:searchPool) { $script:searchPool.Dispose(); $script:searchPool = $null }
        $script:PageSearchSettings = $script:SavedPageSearchSettings
    }

    It 'Replaces it, from Entrée or Rechercher, and is the recent search first' {
        $page = New-TestPage 'param($Domain, $LdapFilter, $RowBuilder, $Limit, $LockedOnly, $Today, $Clock) Start-Sleep -Seconds 30'
        Start-WiderSearch $page
        $running = @($page.Search.Jobs)
        $page.Root.FindName('user_domain').SelectedItem = 'demo.local'
        $page.Root.FindName('user_query').Text = 'durand'
        Invoke-PageSearch $page
        $page.Search.Request.Text | Should -BeExactly 'durand'
        @($page.Search.Request.Domains) | Should -Be @('demo.local')
        # The one replaced was stopped, its jobs left to Remove-StoppedJob.
        foreach ($job in $running) {
            $job.Cancelled | Should -BeTrue
            $script:search.Stopping.Contains($job) | Should -BeTrue
        }
        (Get-PageSearchSetting $page).Recent[0].Text | Should -BeExactly 'durand'
        Stop-PageSearch $page
    }

    It 'Replaces it with a recent search' {
        $page = New-TestPage 'param($Domain, $LdapFilter, $RowBuilder, $Limit, $LockedOnly, $Today, $Clock) Start-Sleep -Seconds 30'
        Start-WiderSearch $page
        $type = $script:UserPage.Types[(Tr 'Nom, identifiant ou courriel')].Id
        Use-PageRecent $page @{ Domain = 'demo.local'; Type = $type; Text = 'bert' }
        $page.Search.Request.Text | Should -BeExactly 'bert'
        @($page.Search.Request.Domains) | Should -Be @('demo.local')
        $recent = (Get-PageSearchSetting $page).Recent[0]
        "$($recent.Domain)|$($recent.Type)|$($recent.Text)" | Should -BeExactly "demo.local|$type|bert"
        Stop-PageSearch $page
    }

    It 'Disposes of the jobs it stopped on its own timer, which then stops' {
        # Stopped, the jobs end a moment later, as a query does once its DC lets go: they're waited for, then a tick.
        $page = New-TestPage 'param($Domain, $LdapFilter, $RowBuilder, $Limit, $LockedOnly, $Today, $Clock) Start-Sleep -Seconds 30'
        Start-WiderSearch $page
        Stop-PageSearch $page
        $stopped = @($script:search.Stopping)
        $stopped.Count | Should -Be 2
        $page.Timer.IsEnabled | Should -BeTrue
        foreach ($job in $stopped) { $job.Handle.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue }
        Update-PageSearch $page
        $script:search.Stopping.Count | Should -Be 0
        $page.Timer.IsEnabled | Should -BeFalse
    }
}

Describe 'A change made during a search, or after it was stopped early, on the rows shown' {
    BeforeAll {
        # ComputerPage.ps1 and ComputerActions.ps1 load only with the window: what a change does to the computers' rows,
        # alone, from their source. Update-RowText needs the grid's columns: a row's text isn't what's tested here.
        $sources = @{
            (Join-Path $script:RepereSource 'ComputerPage.ps1') = 'Save-RowChange', 'Sync-ShownRow', 'Set-RowDescription', 'Set-RowState', 'Merge-RowChange'
            (Join-Path $script:RepereSource 'ComputerActions.ps1') = , 'Set-RowLocation'
        }
        foreach ($path in $sources.Keys) {
            $ast = Get-RepereScriptAst $path
            foreach ($name in $sources[$path]) {
                $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
                . ([scriptblock]::Create($definition.Extent.Text))
            }
        }
        function Update-RowText($Row) {}
        # What the main script gives the users' page (not loaded here): the bar and the report, kept, not shown. The
        # page's buttons aren't built: the actions have nothing to follow.
        $script:Reported = [System.Collections.Generic.List[string]]::new()
        function Hide-ActionNotice {}
        function Show-ActionReport { param([string[]]$Lines, [string]$Title, $Owner, [string]$Many, [string[]]$Outcome) $script:Reported.Add("$Title | $($Lines -join ' | ')") }
        function Update-UserAction {}

        function New-ComputerTestRow([string]$Name, [string]$Description = 'Accueil') {
            # A row of the Ordinateurs page, enabled, in OU=Postes of demo.local.
            [pscustomobject]@{
                ComputerName = $Name; Domain = 'demo.local'; DistinguishedName = "CN=$Name,OU=Postes,DC=demo,DC=local"; Description = $Description
                Disabled = $null; IsOn = $true; ShortPath = 'demo.local/Postes'; OUPath = 'Postes'; Text = ''
            }
        }

        function New-UserTestRow {
            # A row of the Utilisateurs page: Marc Durand, locked.
            [pscustomobject]@{ Name = 'Marc Durand'; Login = 'mdurand'; Domain = 'demo.local'; DistinguishedName = 'CN=Marc Durand,OU=Utilisateurs,DC=demo,DC=local'
                               IsLocked = $true; IsEnabled = $true; IsExpired = $false; State = 'Verrouillé' }
        }

        function Complete-TestUnlock($Row) {
            # Déverrouiller's result for $Row, unlocked, as Start-ADWrite gives it to Complete-UserAccountWrite.
            Complete-UserAccountWrite @{ Action = 'Unlock'; Rows = @($Row); Title = 'Déverrouiller'; Owner = 'test' } @{ Progress = @{ 0 = @{ Problem = $null } }; TimedOut = $false; Problem = $null; Timeout = 5 }
        }
    }

    BeforeEach {
        $script:Reported.Clear()
        $script:searchPool = $null
        $script:search.Current = $null
        $script:results = @{ Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new() }
        $script:SavedUserPage = $script:UserPage
        $script:SavedPageSearchSettings = $script:PageSearchSettings.Clone()
    }

    AfterEach {
        Wait-StoppedJob
        if ($script:searchPool) { $script:searchPool.Dispose(); $script:searchPool = $null }
        $script:UserPage = $script:SavedUserPage
        $script:PageSearchSettings = $script:SavedPageSearchSettings
    }

    It 'Ordinateurs › Désactiver after Échap: the rows shown, read before the change, show those computers disabled' {
        # The change holds the rows it was asked from; the grid shows those of the search stopped meanwhile, read before.
        $asked = New-ComputerTestRow 'ORD-01'
        $shown = New-ComputerTestRow 'ORD-01'
        $other = New-ComputerTestRow 'ORD-02'
        $script:results.Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new([object[]]@($shown, $other))
        Set-RowState $asked $false
        "$($shown.IsOn) $($shown.Disabled)" | Should -BeExactly 'False Désactivé'
        $other.IsOn | Should -BeTrue
        Set-RowState $asked $true
        "$($shown.IsOn) $($shown.Disabled)" | Should -BeExactly 'True '
    }

    It 'Ordinateurs › a description changed, a move and a delete: the rows shown of those computers follow' {
        $asked = New-ComputerTestRow 'ORD-01'
        $shown = New-ComputerTestRow 'ORD-01'
        $gone = New-ComputerTestRow 'ORD-03'
        $script:results.Rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new([object[]]@($shown, (New-ComputerTestRow 'ORD-02'), $gone))
        Set-RowDescription $asked 'Salle de réunion'
        $shown.Description | Should -BeExactly 'Salle de réunion'
        Set-RowDescription $asked ''
        $shown.Description | Should -BeNullOrEmpty
        Set-RowLocation $asked 'CN=ORD-01,OU=Communs,OU=Postes,DC=demo,DC=local'
        "$($shown.DistinguishedName) | $($shown.OUPath)" | Should -BeExactly 'CN=ORD-01,OU=Communs,OU=Postes,DC=demo,DC=local | Postes › Communs'
        # Supprimer de l'AD: its Done removes the row it holds (no longer shown), then says so.
        $deleted = New-ComputerTestRow 'ORD-03'
        $null = $script:results.Rows.Remove($deleted)
        Save-RowChange $deleted.DistinguishedName 'Removed' $true
        @($script:results.Rows.ComputerName) | Should -Be @('ORD-01', 'ORD-02')
    }

    It 'Ordinateurs › a search under way gets the change too, for the rows it read before' {
        $script:search.Current = @{ Changes = @{} }
        Set-RowState (New-ComputerTestRow 'ORD-01') $false
        $script:search.Current.Changes['CN=ORD-01,OU=Postes,DC=demo,DC=local|Enabled'] | Should -BeFalse
    }

    It 'Ordinateurs › a search under way: its rows get the changes made meanwhile, through each move (<Case>)' -ForEach @(
        @{ Case = 'edited, then moved'; Steps = 'Description', 'Communs'; Expected = 'CN=ORD-01,OU=Communs,OU=Postes,DC=demo,DC=local | Salle de réunion | True' }
        @{ Case = 'moved, then edited'; Steps = 'Communs', 'Description'; Expected = 'CN=ORD-01,OU=Communs,OU=Postes,DC=demo,DC=local | Salle de réunion | True' }
        @{ Case = 'disabled, moved twice'; Steps = 'Disable', 'Communs', 'Ateliers'; Expected = 'CN=ORD-01,OU=Ateliers,OU=Postes,DC=demo,DC=local | Accueil | False' }
        @{ Case = 'moved, then back'; Steps = 'Communs', 'Postes', 'Description'; Expected = 'CN=ORD-01,OU=Postes,DC=demo,DC=local | Salle de réunion | True' }
        @{ Case = 'moved, then deleted'; Steps = 'Communs', 'Remove'; Expected = 'Removed' }
    ) {
        # The changes as the actions make them on the rows they hold while the search runs; then the rows it read
        # before, as Complete-Search gets them (each domain's), once it's no longer under way.
        $script:search.Current = @{ Changes = @{} }
        $asked = New-ComputerTestRow 'ORD-01'
        $places = @{ Postes = 'OU=Postes,DC=demo,DC=local'; Communs = 'OU=Communs,OU=Postes,DC=demo,DC=local'; Ateliers = 'OU=Ateliers,OU=Postes,DC=demo,DC=local' }
        foreach ($step in $Steps) {
            switch ($step) {
                'Description' { Set-RowDescription $asked 'Salle de réunion' }
                'Disable' { Set-RowState $asked $false }
                'Remove' { Save-RowChange $asked.DistinguishedName 'Removed' $true }
                default { Set-RowLocation $asked "CN=ORD-01,$($places[$step])" }
            }
        }
        $changes = $script:search.Current.Changes
        $script:search.Current = $null
        $read = New-ComputerTestRow 'ORD-01'
        $found = [System.Collections.Generic.List[object]]::new()
        $found.Add(@($read))
        $found.Add(@(New-ComputerTestRow 'ORD-02'))
        Merge-RowChange $changes $found
        $result = if ($read.PSObject.Properties['Removed']) { 'Removed' } else { "$($read.DistinguishedName) | $($read.Description) | $($read.IsOn)" }
        $result | Should -BeExactly $Expected
        $found[1][0].PSObject.Properties['Removed'] | Should -BeNullOrEmpty
    }

    It 'Utilisateurs › Déverrouiller after Échap or F5: the rows shown since show the account unlocked' {
        $page = New-TestPage ''
        $asked = New-UserTestRow
        $shown = New-UserTestRow
        $page.Rows[0] = $shown
        $page.Action = {}
        $script:UserPage = $page
        Complete-TestUnlock $asked
        "$($shown.IsLocked) $($shown.State)" | Should -BeExactly 'False Actif'
        $script:Reported[-1] | Should -BeExactly 'Déverrouiller | ✔ mdurand'
    }

    It 'Utilisateurs › F5 during Déverrouiller: the rows the search shows, read before the unlock, show the account unlocked' {
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2)
        $script:searchPool.Open()
        # The search reads the account still locked: it answers before the unlock is done.
        $page = New-TestPage @'
param($Domain, $LdapFilter, $RowBuilder, $Limit, $LockedOnly, $Today, $Clock)
[pscustomobject]@{ Domain = $Domain; Error = $null; Truncated = $false; Matched = @(); Timing = $null
                   Rows = @([pscustomobject]@{ Name = 'Marc Durand'; Login = 'mdurand'; Domain = $Domain; DistinguishedName = 'CN=Marc Durand,OU=Utilisateurs,DC=demo,DC=local'
                                               IsLocked = $true; IsEnabled = $true; IsExpired = $false; State = 'Verrouillé' }) }
'@
        $page.Action = {}
        $page.ColumnFilter = @{ Active = @{} }
        $script:UserPage = $page
        $asked = New-UserTestRow
        $page.Rows[0] = $asked
        $page.Root.FindName('user_domain').SelectedItem = 'demo.local'
        $page.Root.FindName('user_query').Text = 'marc'
        Invoke-PageSearch $page
        foreach ($job in $page.Search.Jobs) { $job.Handle.AsyncWaitHandle.WaitOne(10000) | Should -BeTrue }
        Complete-TestUnlock $asked
        Update-PageSearch $page
        $page.Search | Should -BeNullOrEmpty
        $page.Rows | Should -HaveCount 1
        [object]::ReferenceEquals($page.Rows[0], $asked) | Should -BeFalse
        "$($page.Rows[0].IsLocked) $($page.Rows[0].State)" | Should -BeExactly 'False Actif'
    }
}

Describe 'Ordinateurs › OU dont le nom commence par: the OUs each search looks up' {
    BeforeAll {
        Import-RepereFakeAD
        # ComputerPage.ps1 loads only with the window: its per-domain search script and Start-DomainSearch alone, from
        # its source.
        $computerPage = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerPage.ps1')
        $assignment = $computerPage.Find({
            param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Left.VariablePath.UserPath -eq 'domainSearchScript'
        }, $true)
        $script:DomainSearch = $assignment.Right.Find({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }, $true).ScriptBlock.GetScriptBlock()
        $definition = $computerPage.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Start-DomainSearch' }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
        $script:SpecsCollectorPath = Join-Path $script:RepereSource 'PCSpecs.ps1'

        function Search-NamedOU($NamedOUs) {
            # demo.local's computers in the OUs named Postes…, those OUs given ($NamedOUs) or looked up ($null).
            & $script:DomainSearch -Domain 'demo.local' -Filter "Name -like '*'" -SearchBase '' -OUName 'Postes' -NamedOUs $NamedOUs -CreatedBefore $null -Address '' -KeyId '' `
                -HasPrefix $false -RowBuilder '' -SpecsPath $script:SpecsCollectorPath -Today (Get-Date) -TextProperties @() -Limit 0 -SortBy 'ComputerName' -Clock $null
        }
    }

    BeforeEach { $script:searchPool = $null }
    AfterEach {
        $script:search.Current = $null
        if ($script:searchPool) { $script:searchPool.Dispose(); $script:searchPool = $null }
    }

    It 'Finds the OUs when it looks them up; the OUs found earlier, one renamed since, make the domain fail' {
        $looked = Search-NamedOU $null
        $looked.Error | Should -BeNullOrEmpty
        @($looked.NamedOUs) | Should -Be @('OU=Postes,DC=demo,DC=local')
        @($looked.Rows).Count | Should -BeGreaterThan 0
        # Kept for the session, they made every later search for that name fail until Repère was restarted.
        (Search-NamedOU @('OU=Postes-avant,DC=demo,DC=local')).Error | Should -BeLike '*not found*'
    }

    It 'Gives a new search no OUs, so it looks them up; Tout afficher, the same search, those it found' {
        # Each job says the OUs it was given.
        $script:rowBuilderScript = ''
        $script:domainSearchScript = 'param($Domain, $Filter, $SearchBase, $OUName, $NamedOUs, $CreatedBefore, $Address, $KeyId, $HasPrefix, $RowBuilder, $SpecsPath, $Today, $TextProperties, $Limit, $SortBy, $Clock) "$Domain=$(@($NamedOUs) -join ";")"'
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2)
        $script:searchPool.Open()
        $given = {
            param($Request)
            # As Start-ComputerSearch starts it, then what each domain's job was given.
            $script:search.Current = $Request.Clone()
            $script:search.Current.Jobs = @()
            Start-DomainSearch
            @(foreach ($job in $script:search.Current.Jobs) { try { @($job.Shell.EndInvoke($job.Handle))[0] } finally { $job.Shell.Dispose() } }) -join ' | '
        }
        $request = @{ Domains = @('demo.local', 'nord.demo.local'); Filter = "Name -like '*'"; SearchBase = ''; OUName = 'Postes'; NamedOUs = @{}; CreatedBefore = $null
                      Address = $null; KeyId = $null; HasPrefix = $false; Today = (Get-Date).Date; TextProperties = @(); Limit = 1; SortBy = 'ComputerName' }
        & $given $request | Should -BeExactly 'demo.local= | nord.demo.local='
        # What Complete-Search keeps of the domains that answered: Tout afficher runs a copy of the request shown.
        $request.NamedOUs['demo.local'] = @('OU=Postes,DC=demo,DC=local')
        & $given $request.Clone() | Should -BeExactly 'demo.local=OU=Postes,DC=demo,DC=local | nord.demo.local='
    }

    Context 'How many computers AD is asked for' {
        BeforeAll {
            function Search-Communs([int]$Limit, [string]$Address = '', [string]$Filter = "Name -like '*'") {
                # demo.local's OUs named Communs…: OU=Communs,OU=Postes (ORD-05, and ORD-11 in its Communs-Entree), then
                # OU=Communs-Kiosques,OU=Kiosques (ORD-04). Returns the search's answer and the ResultSetSize of each
                # Get-ADComputer it sent, in order ('all' when unbounded).
                Clear-FakeADLog
                $answer = & $script:DomainSearch -Domain 'demo.local' -Filter $Filter -SearchBase '' -OUName 'Communs' -NamedOUs $null -CreatedBefore $null -Address $Address -KeyId '' `
                    -HasPrefix ([bool]$Address) -RowBuilder '' -SpecsPath $script:SpecsCollectorPath -Today (Get-Date) -TextProperties @() -Limit $Limit -SortBy 'ComputerName' -Clock $null
                $asked = @(Read-FakeADLog | Where-Object Command -eq 'Get-ADComputer' | ForEach-Object { if ($null -eq $_.ResultSetSize) { 'all' } else { $_.ResultSetSize } }) -join ','
                @{ Answer = $answer; Asked = $asked }
            }
        }
        BeforeEach {
            $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'fakead.log'
        }
        AfterEach { $env:REPERE_FAKEAD_LOG = $null }

        It 'Limit <Limit>: the OUs share Limit + 1, the next OUs not asked once it is reached (<Asked>)' -ForEach @(
            # Each OU was asked for Limit + 1: 12 OUs of 1,500 computers sent 18,000 for 2,000 rows.
            @{ Limit = 1; Asked = '2'; Rows = 'ORD-05'; Truncated = $true }
            @{ Limit = 2; Asked = '3,1'; Rows = 'ORD-05,ORD-11'; Truncated = $true }
            @{ Limit = 3; Asked = '4,2'; Rows = 'ORD-04,ORD-05,ORD-11'; Truncated = $false }
            # Tout afficher: no bound.
            @{ Limit = 0; Asked = 'all,all'; Rows = 'ORD-04,ORD-05,ORD-11'; Truncated = $false }
        ) {
            $search = Search-Communs $Limit
            $search.Answer.Error | Should -BeNullOrEmpty
            $search.Asked | Should -BeExactly $Asked
            @($search.Answer.Rows.ComputerName) -join ',' | Should -BeExactly $Rows
            $search.Answer.Truncated | Should -Be $Truncated
        }

        It 'Adresse IP without a PTR record: the OUs share the 301 computers looked up in the DNS, and the address is found in the last' {
            # ORD-04's address, 10.0.1.14, has no PTR record: each computer the name finds is looked up instead, 300 at most.
            $search = Search-Communs 1 '10.0.1.14' "Name -like 'ORD*'"
            $search.Answer.Error | Should -BeNullOrEmpty
            $search.Asked | Should -BeExactly '301,299'
            @($search.Answer.Rows.ComputerName) -join ',' | Should -BeExactly 'ORD-04'
        }
    }

    Context 'Adresse IP with a slow DNS' {
        BeforeAll {
            function Search-SlowDns([int]$Seconds) {
                # The three computers of the OUs named Communs…, looked up one by one: 10.0.1.14 has no PTR record.
                $script:DnsClock = New-SearchClock
                & $script:DomainSearch -Domain 'demo.local' -Filter "Name -like 'ORD*'" -SearchBase '' -OUName 'Communs' -NamedOUs $null -CreatedBefore $null -Address '10.0.1.14' -KeyId '' `
                    -HasPrefix $true -RowBuilder '' -SpecsPath $script:SpecsCollectorPath -Today (Get-Date) -TextProperties @() -Limit 0 -SortBy 'ComputerName' -Clock $script:DnsClock -DnsTimeout $Seconds
            }
        }

        It 'Counts the domain controller''s time from after the DNS lookups' {
            $script:StartedByDns = $null
            # The computers' own names, which it looks up next, stay the fake AD's.
            $script:FakeResolve = Get-Command Resolve-DnsName -Module FakeAD
            Mock Resolve-DnsName { & $script:FakeResolve @PesterBoundParameters }
            Mock Resolve-DnsName { $script:StartedByDns = [bool]$script:DnsClock.Started; throw 'no answer' } -ParameterFilter { $Type -eq 'PTR' }
            $null = Search-SlowDns 60
            $script:StartedByDns | Should -BeFalse
            $script:DnsClock.Started | Should -Not -BeNullOrEmpty
        }

        It 'Stops the lookups at their time limit, and says the DNS is slow' {
            Mock Resolve-DnsName { if ($Type -ne 'PTR') { Start-Sleep -Milliseconds 1100 }; throw 'no answer' }
            $answer = Search-SlowDns 1
            $answer.Error | Should -BeExactly 'DNS trop lent : 1 ordinateurs vérifiés sur 3 en 1 secondes. Précisez le nom.'
            $answer.Rows | Should -HaveCount 0
        }

        It 'Says the list is incomplete when a computer was found before the time limit' {
            Mock Resolve-DnsName {
                if ($Type -eq 'PTR') { throw 'no answer' }
                Start-Sleep -Milliseconds 1100
                [pscustomobject]@{ IPAddress = '10.0.1.14' }
            }
            $answer = Search-SlowDns 1
            $answer.Error | Should -BeNullOrEmpty
            $answer.Rows | Should -HaveCount 1

            # Complete-Search alone, from its source, with what it calls of the window left out.
            $definition = $computerPage.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Complete-Search' }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
            foreach ($name in 'Set-Searching', 'Show-ResultRow', 'Set-ResultCount', 'Update-ComputerNotFound', 'Get-SearchTimingTable', 'Show-SearchResult', 'Show-SearchTime', 'Show-SearchError', 'Format-AdvancedSearch', 'Get-TextProperty') {
                . ([scriptblock]::Create("function $name {}"))
            }
            $script:searchTimer = [pscustomobject]@{} | Add-Member ScriptMethod Stop {} -PassThru
            $script:resultsScope = [pscustomobject]@{ Text = '' }
            $script:results = @{ Rows = @() }
            $shell = [powershell]::Create().AddScript({ param($answer) $answer }).AddArgument($answer)
            $script:search.Current = @{
                Jobs = @(@{ Domain = 'demo.local'; Shell = $shell; Handle = $shell.BeginInvoke(); Cancelled = $false; TimedOut = $false })
                Domains = @('demo.local'); Request = @{}; OUName = ''; Changes = @{}; Limit = 0; Today = (Get-Date).Date; Advanced = $null; Address = '10.0.1.14'
                Names = @(); TextProperties = @(); SortBy = 'ComputerName'; Prefix = 'ORD'; Typed = $null; Watch = [System.Diagnostics.Stopwatch]::StartNew()
            }
            Complete-Search
            $script:results.Failed | Should -BeFalse
            $script:results.ErrorText | Should -BeExactly '(DNS trop lent, liste incomplète : demo.local)'
            $script:results.ErrorDetails | Should -BeExactly 'demo.local : DNS trop lent : 1 ordinateurs vérifiés sur 3 en 1 secondes. Précisez le nom.'
        }
    }
}

Describe 'The empty grid says why it is empty' {
    BeforeAll {
        function New-CountPage([string]$Prefix, [object[]]$Rows) {
            # A page with only what its count reads, its empty grid saying what to type, as before the first search.
            $root = [System.Windows.Markup.XamlReader]::Parse((@'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Button x:Name="p_show_all"/><Button x:Name="p_export"/><TextBlock x:Name="p_count"/><Border x:Name="p_empty"/>
  <TextBlock x:Name="p_empty_text" Text="Entrez un nom, puis Rechercher."/>
</StackPanel>
'@).Replace('"p_', """$($Prefix)_"))
            $list = [System.Collections.ObjectModel.ObservableCollection[object]]::new([object[]]$Rows)
            @{ Root = $root; Prefix = $Prefix; Rows = $list; View = [System.Windows.Data.CollectionViewSource]::GetDefaultView($list); Truncated = $null; Errors = [ordered]@{} }
        }
    }

    It 'Says the filters hide every row (<Prefix>), as Ordinateurs does, then the rows once they show again' -ForEach @(
        @{ Prefix = 'user'; Expected = 'Aucun utilisateur ne correspond au filtre.' }
        @{ Prefix = 'group'; Expected = 'Aucun groupe ne correspond au filtre.' }
    ) {
        $page = New-CountPage $Prefix @([pscustomobject]@{ Name = 'Bertrand' }, [pscustomobject]@{ Name = 'Durand' })
        $page.EmptyText = $script:PageCountTexts[$Prefix].None
        $page.View.Filter = [Predicate[object]]{ param($row) $false }
        Update-PageCount $page
        $page.Root.FindName("$($Prefix)_empty").Visibility | Should -Be 'Visible'
        $page.Root.FindName("$($Prefix)_empty_text").Text | Should -BeExactly $Expected
        $page.View.Filter = $null
        Update-PageCount $page
        $page.Root.FindName("$($Prefix)_empty").Visibility | Should -Be 'Collapsed'
    }

    It 'Puts the filters'' predicate on the view only while the filter box or a column filter narrows the rows' {
        $rows = @([pscustomobject]@{ Name = 'Bertrand'; Text = 'bertrand' }, [pscustomobject]@{ Name = 'Durand'; Text = 'durand' })
        $page = New-CountPage 'user' $rows
        $page.EmptyText = $script:PageCountTexts['user'].None
        $page.Filter = ''
        $page.ColumnFilter = @{ Holder = $page; QueryKey = 'Filter'; List = @(); Active = [ordered]@{} }
        $page.RowFilter = New-RowFilter $page.ColumnFilter
        Update-PageFilter $page
        $page.View.Filter | Should -BeNullOrEmpty -Because 'nothing filters: no predicate run on every row at each refresh'
        $page.Filter = 'dur'
        Update-PageFilter $page
        [object]::ReferenceEquals($page.View.Filter, $page.RowFilter) | Should -BeTrue
        @($page.View).Count | Should -Be 1
        # The box emptied, a column filter on: still filtered.
        $page.Filter = ''
        $page.ColumnFilter.List = @(@{ Kind = 'Contains'; Property = 'Name'; Text = 'bert'; Empty = '' })
        Update-PageFilter $page
        @($page.View | ForEach-Object Name) | Should -Be 'Bertrand'
        $page.ColumnFilter.List = @()
        Update-PageFilter $page
        $page.View.Filter | Should -BeNullOrEmpty
        @($page.View).Count | Should -Be 2
    }

    It 'Filters again the rows of a page that get others (<Prefix>): the ones found before are of no use then' -ForEach @(
        @{ Prefix = 'group' }, @{ Prefix = 'user' }
    ) {
        $page = New-CountPage $Prefix @([pscustomobject]@{ Name = 'Bertrand'; Text = 'bertrand' }, [pscustomobject]@{ Name = 'Durand'; Text = 'durand' })
        $grid = [System.Windows.Controls.DataGrid]@{ Name = "$($Prefix)_grid"; CanUserAddRows = $false; ItemsSource = $page.Rows }
        $page.Root.RegisterName($grid.Name, $grid)
        $page.Filter = 'dur'
        $page.ColumnFilter = @{ Holder = $page; QueryKey = 'Filter'; List = @(); Active = [ordered]@{} }
        $page.RowFilter = New-RowFilter $page.ColumnFilter
        Update-PageFilter $page
        @($page.View | ForEach-Object Name) | Should -Be 'Durand'
        Set-PageRow $page @([pscustomobject]@{ Name = 'Dupont'; Text = 'dupont' }, [pscustomobject]@{ Name = 'Dury'; Text = 'dury' }, [pscustomobject]@{ Name = 'Durand'; Text = 'durand' })
        @($page.View | ForEach-Object Name) | Should -Be 'Dury', 'Durand'
        # The box emptied before the rows came, then the rows without a filter.
        $page.Filter = ''
        Set-PageRow $page @([pscustomobject]@{ Name = 'Dupont'; Text = 'dupont' }, [pscustomobject]@{ Name = 'Dury'; Text = 'dury' })
        @($page.View | ForEach-Object Name) | Should -Be 'Dupont', 'Dury'
        Update-PageFilter $page
        $page.View.Filter | Should -BeNullOrEmpty
    }

    It 'Follows a user changed in place once the view is refreshed, as Déverrouiller does' {
        $page = New-CountPage 'user' @([pscustomobject]@{ Name = 'Bertrand'; State = 'Verrouillé' }, [pscustomobject]@{ Name = 'Durand'; State = 'Verrouillé' })
        $page.Filter = ''
        $page.ColumnFilter = @{ Holder = $page; QueryKey = 'Filter'; Active = [ordered]@{}; List = @(@{ Kind = 'Contains'; Property = 'State'; Text = 'verrou'; Empty = '' }) }
        $page.RowFilter = New-RowFilter $page.ColumnFilter
        Update-PageFilter $page
        @($page.View).Count | Should -Be 2
        $page.Rows[0].State = 'Actif'
        $page.View.Refresh()
        @($page.View | ForEach-Object Name) | Should -Be 'Durand'
    }

    It 'Finds the rows once only for pages that exist, and never for the users, whose rows change in place' {
        foreach ($prefix in $script:FixedRowPages) { $prefix | Should -BeIn @($script:DhcpLeasePage.Prefix, $script:DhcpReservationPage.Prefix, $script:GroupPage.Prefix) }
        $script:FixedRowPages | Should -Not -Contain $script:UserPage.Prefix
    }

    It 'Keeps the sort chosen by a header, and its arrow, when the page gets new rows' {
        $page = New-CountPage 'user' @([pscustomobject]@{ Name = 'Bertrand' }, [pscustomobject]@{ Name = 'Durand' })
        $grid = [System.Windows.Controls.DataGrid]@{ Name = 'user_grid'; CanUserAddRows = $false; AutoGenerateColumns = $false }
        $column = [System.Windows.Controls.DataGridTextColumn]@{ SortMemberPath = 'Name' }
        $grid.Columns.Add($column)
        $grid.ItemsSource = $page.Rows
        $page.Root.RegisterName($grid.Name, $grid)
        # As a click on the header does: the grid sorts its own items, which are the view's.
        $grid.Items.SortDescriptions.Add([System.ComponentModel.SortDescription]::new('Name', 'Descending'))
        @($page.View | ForEach-Object Name) | Should -Be 'Durand', 'Bertrand'
        Set-PageRow $page @([pscustomobject]@{ Name = 'Dupont' }, [pscustomobject]@{ Name = 'Dury' }, [pscustomobject]@{ Name = 'Abel' })
        @($page.View | ForEach-Object Name) | Should -Be 'Dury', 'Dupont', 'Abel'
        $column.SortDirection | Should -Be 'Descending'
        # And with no sort, the order given.
        $grid.Items.SortDescriptions.Clear()
        Set-PageRow $page @([pscustomobject]@{ Name = 'Dury' }, [pscustomobject]@{ Name = 'Abel' })
        @($page.View | ForEach-Object Name) | Should -Be 'Dury', 'Abel'
    }
    It 'Gives the rows selected in the order they were, as a copy; an empty list for none' {
        $rows = @(foreach ($name in 'a', 'b', 'c') { [pscustomobject]@{ Name = $name } })
        $page = New-CountPage 'user' $rows
        $grid = [System.Windows.Controls.DataGrid]@{ Name = 'user_grid'; CanUserAddRows = $false; ItemsSource = $page.Rows }
        $page.Root.RegisterName($grid.Name, $grid)
        $selected = Get-PageSelection $page
        , $selected | Should -BeOfType [object[]]
        $selected.Count | Should -Be 0
        $null = $grid.SelectedItems.Add($rows[2])
        $selected = Get-PageSelection $page
        , $selected | Should -BeOfType [object[]]
        $selected.Count | Should -Be 1
        $null = $grid.SelectedItems.Add($rows[0])
        $selected = Get-PageSelection $page
        $grid.UnselectAll()
        @($selected | ForEach-Object Name) | Should -Be 'c', 'a'
        [object]::ReferenceEquals($selected[0], $rows[2]) | Should -BeTrue
    }

    It 'Says the search found nothing when it did, and what to type before the first search' {
        $page = New-CountPage 'user' @()
        Update-PageCount $page
        $page.Root.FindName('user_empty_text').Text | Should -BeExactly 'Entrez un nom, puis Rechercher.'
        $page.EmptyText = (Tr 'Aucun utilisateur trouvé pour « {0} ».') -f 'zz'
        Update-PageCount $page
        $page.Root.FindName('user_empty_text').Text | Should -BeExactly 'Aucun utilisateur trouvé pour « zz ».'
    }
}

Describe "The search time's tooltip, a table (#334)" {
    BeforeAll {
        # Two domains, one with a long name, as the search runspaces time them; and a number as the page writes it.
        $script:timings = [ordered]@{
            'demo.local'                                 = @{ Query = 1234; Rows = 56; Count = 2 }
            'succursale-europe.filiale.entreprise.local' = @{ Query = 7; Rows = 0; Count = 1500 }
        }
        function Format-TestNumber([long]$Number) { $Number.ToString('N0', (Get-TextCulture)) }
    }

    It 'Puts each domain on a row, its times and count under their column, then the grid' {
        $table = Get-SearchTimingTable $script:timings 89 $script:PageCountTexts['user']
        @($table.Columns) | Should -Be @('AD', 'Lignes', 'Utilisateurs')
        @($table.Domains.Name) | Should -Be @('demo.local', 'succursale-europe.filiale.entreprise.local')
        @($table.Domains[0].Cells) | Should -Be @("$(Format-TestNumber 1234) ms", '56 ms', '2')
        @($table.Domains[1].Cells) | Should -Be @('7 ms', '0 ms', (Format-TestNumber 1500))
        $table.Grid | Should -BeExactly '89 ms'
    }

    It 'Keeps the sentences for screen readers, the computers'' by default' {
        $table = Get-SearchTimingTable $script:timings 89 $null
        $table.Columns[2] | Should -BeExactly 'Ordinateurs'
        @($table.Lines) | Should -Be @("demo.local : AD $(Format-TestNumber 1234) ms, lignes 56 ms (2 ordinateurs)",
                                       "succursale-europe.filiale.entreprise.local : AD 7 ms, lignes 0 ms ($(Format-TestNumber 1500) ordinateurs)",
                                       'Grille : 89 ms')
        (Get-SearchTimingTable ([ordered]@{}) 3 $script:PageCountTexts['group']).Lines | Should -Be @('Grille : 3 ms')
    }

    It 'Draws the table, a long name wrapping at its dots, and gives its lines as the help text; $null clears both' {
        $target = [System.Windows.Controls.TextBlock]::new()
        $table = Get-SearchTimingTable $script:timings 89 $script:PageCountTexts['group']
        Set-SearchTimingTip $target $table
        $target.ToolTip | Should -BeOfType [System.Windows.Controls.ToolTip]
        $grid = $target.ToolTip.Content
        $grid.ColumnDefinitions.Count | Should -Be 4
        $cell = { param($Row, $Column) @($grid.Children | Where-Object { [System.Windows.Controls.Grid]::GetRow($_) -eq $Row -and [System.Windows.Controls.Grid]::GetColumn($_) -eq $Column -and $_ -is [System.Windows.Controls.TextBlock] })[0] }
        (& $cell 0 3).Text | Should -BeExactly 'Groupes'
        $long = & $cell 2 0
        $long.Text | Should -BeExactly "succursale-europe.$([char]0x200B)filiale.$([char]0x200B)entreprise.$([char]0x200B)local"
        $long.TextWrapping | Should -Be 'Wrap'
        (& $cell 2 3).Text | Should -BeExactly (Format-TestNumber 1500)
        (& $cell 2 3).HorizontalAlignment | Should -Be 'Right'
        # The line, then the grid's time under the AD column.
        @($grid.Children | Where-Object { $_ -is [System.Windows.Controls.Border] -and [System.Windows.Controls.Grid]::GetRow($_) -eq 3 }).Count | Should -Be 1
        "$((& $cell 4 0).Text) | $((& $cell 4 1).Text)" | Should -BeExactly 'Grille | 89 ms'
        [System.Windows.Automation.AutomationProperties]::GetHelpText($target) | Should -BeExactly ($table.Lines -join "`n")
        Set-SearchTimingTip $target $null
        $target.ToolTip | Should -BeNullOrEmpty
        [System.Windows.Automation.AutomationProperties]::GetHelpText($target) | Should -BeNullOrEmpty
    }
}

Describe 'Get-ADFilterText: a text typed, in a -like clause of -Filter' {
    It '<Text>' -ForEach @(
        @{ Text = 'accueil'; Expected = 'accueil' }
        @{ Text = 'a*b'; Expected = 'a\2ab' }
        @{ Text = 'DEMO\jbertrand'; Expected = 'DEMO\5cjbertrand' }
        # The backslash first: an escape typed is that text, not the star.
        @{ Text = '\2a'; Expected = '\5c2a' }
        @{ Text = "salle d'accueil (2e)"; Expected = "salle d''accueil (2e)" }
    ) {
        Get-ADFilterText $Text | Should -BeExactly $Expected
    }

    It 'Finds that text only, in the fake AD' {
        $all = @(Get-ADComputer -Server demo.local -Filter "Description -like '*'" -Properties Description)
        $all.Count | Should -BeGreaterThan 0
        @(Get-ADComputer -Server demo.local -Filter "Description -like '*$(Get-ADFilterText '*')*'").Count | Should -Be @($all | Where-Object { "$($_.Description)".Contains('*') }).Count
    }
}

Describe 'Copies when another program holds the clipboard' {
    It 'Say « Copie impossible », never what was to be copied' {
        function Show-ActionNotice([string]$Title, [string]$Text) { $script:Said.Add("$Title : $Text") }
        $script:Said = [System.Collections.Generic.List[string]]::new()
        Mock Set-ClipboardText { $false }
        Mock Get-PageSelection { , @([pscustomobject]@{ Name = 'Julie Bertrand' }) }
        Copy-PageNotFound @{ NotFound = @('lperrin') }
        Copy-PageText @{ Copied = @{ Name = 'noms' } } 'Name'
        $script:Said | Should -BeExactly (@('Copie impossible : ✖ le presse-papiers est occupé par un autre programme') * 2)
        Mock Set-ClipboardText { $true }
        Copy-PageText @{ Copied = @{ Name = 'noms' } } 'Name'
        $script:Said[-1] | Should -BeExactly 'Copié dans le presse-papiers : ✔ Julie Bertrand'
    }
}

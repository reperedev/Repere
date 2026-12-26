# What a screen reader gets from the main window and its pages: the pages' tabs as it toggles them, and the names of the
# rows, the cells and the buttons, read from WPF's automation peers. No window is shown.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    # The main script opens the window: its XAML and its functions alone, from their source.
    $main = Get-RepereScriptAst $script:RepereMainScript
    $script:MainXaml = $main.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and "$($node.Left)" -eq '$windowXaml' }, $true).Right.Expression.Value
    foreach ($name in 'Show-Page', 'Register-PageTab') {
        $definition = $main.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    function ConvertTo-Visibility([bool]$Visible) { if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed } }

    function Read-TestPage([string]$Xaml) {
        # The page laid out, not shown, in an element that holds the styles: an Application would hold them for the test
        # files run after this one too.
        $holder = '<ContentControl xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"><ContentControl.Resources>{0}</ContentControl.Resources>{1}</ContentControl>'
        $page = [System.Windows.Markup.XamlReader]::Parse($holder.Replace('{0}', $script:SharedResources).Replace('{1}', (Expand-Icon $Xaml)))
        $page.Measure([System.Windows.Size]::new(2400, 800))
        $page.Arrange([System.Windows.Rect]::new(0, 0, 2400, 800))
        $page.UpdateLayout()
        $page
    }

    function Get-SpokenName($Element) {
        [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($Element).GetName()
    }

    function Get-SpokenRow([string]$Xaml, [string]$Grid, $Row) {
        # The row's name, and its template columns' cells' by header.
        $page = Read-TestPage $Xaml
        $data = $page.FindName($Grid)
        foreach ($column in $data.Columns) { $column.Visibility = 'Visible' }
        $data.ItemsSource = [object[]]@($Row)
        $page.UpdateLayout()
        $container = $data.ItemContainerGenerator.ContainerFromIndex(0)
        $said = @{ Row = Get-SpokenName $container; Cells = [ordered]@{}; Text = [ordered]@{} }
        foreach ($column in $data.Columns) {
            $cell = $column.GetCellContent($container).Parent
            $name = Get-SpokenName $cell
            if ($column -is [System.Windows.Controls.DataGridTemplateColumn]) { $said.Cells["$($column.Header)"] = $name } else { $said.Text["$($column.Header)"] = $name }
        }
        $said
    }
}

Describe 'The pages'' tabs' {
    BeforeEach {
        $script:root = Read-TestPage $script:MainXaml
        $script:searchButton = [System.Windows.Controls.Button]::new()
        $script:textBoxPrefix = [System.Windows.Controls.TextBox]::new()
        $script:pageChanging = $false
        $empty = [System.Windows.Markup.XamlReader]::Parse('<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"><TextBox x:Name="user_query"/><TextBox x:Name="group_query"/><TextBox x:Name="dhcp_query"/></StackPanel>')
        $script:UserPage = @{ Root = $empty; Shown = $false }
        $script:GroupPage = @{ Root = $empty; Shown = $false }
        $script:DhcpPage = @{ Root = $empty; Shown = $false }
        $script:Entered = 0
        function Enter-DhcpPage { $script:Entered++ }
        Register-PageTab $script:root
        function Switch-TestTab([string]$Id) {
            # As a screen reader does: its toggle raises no Click.
            [System.Windows.Automation.Peers.ToggleButtonAutomationPeer]::new($script:root.FindName($Id)).GetPattern('Toggle').Toggle()
        }
        function Get-TickedTab { 'tab_computers', 'tab_users', 'tab_groups', 'tab_dhcp' | Where-Object { $script:root.FindName($_).IsChecked } }
    }

    It 'Changes the page when a screen reader toggles one, once' {
        Switch-TestTab 'tab_dhcp'
        $script:root.FindName('dhcp_page').Visibility | Should -Be 'Visible'
        $script:root.FindName('computers_page').Visibility | Should -Be 'Collapsed'
        Get-TickedTab | Should -Be 'tab_dhcp'
        $script:Entered | Should -Be 1
    }

    It 'Keeps the tab of the page shown ticked when it''s toggled again' {
        Switch-TestTab 'tab_users'
        Switch-TestTab 'tab_users'
        Get-TickedTab | Should -Be 'tab_users'
        $script:root.FindName('users_page').Visibility | Should -Be 'Visible'
    }

    It 'Changes the page once when the code does (Ctrl+4)' {
        Show-Page 'dhcp'
        Get-TickedTab | Should -Be 'tab_dhcp'
        $script:Entered | Should -Be 1
    }
}

Describe 'What a screen reader says' {
    It 'Says a computer''s name for its row, and the text of its cells' {
        $row = [pscustomobject]@{ ComputerName = 'ORD-01'; Domain = 'demo.local'; DistinguishedName = 'CN=ORD-01'; ShortPath = 'demo.local'; OUPath = ''; LastLogon = $null; LastLogonAgo = 'Jamais'; LastLogonTip = ''
            IsStale = $true; Description = $null; Disabled = $null; IsOn = $true; OSShort = $null; OSTip = $null; OSBuild = $null; IsOutdated = $false; Online = $null; OnlineTip = $null; IsOnline = $null; OnlineLabel = $null }
        $said = Get-SpokenRow $script:MainXaml 'data_grid' $row
        $said.Row | Should -BeExactly 'ORD-01'
        @($said.Cells.Values) | Should -Be @('Activé', 'Aucune description', 'Jamais', 'Inconnu', '—', '—')
        $said.Text.Values | Should -Not -Match 'ComputerName='
    }

    It 'Says a user''s name for its row, and the text of its cells' {
        $row = [pscustomobject]@{ State = 'Verrouillé'; IsLocked = $true; IsExpired = $false; IsEnabled = $true; Name = 'Julie Tremblay'; Login = 'jtremblay'; Mail = ''; Title = ''; Department = ''; Description = ''
            LastLogon = $null; LastLogonAgo = 'Hier'; LastLogonTip = ''; IsStale = $false; Password = 'Expiré'; PasswordTip = ''; PasswordTone = ''; PasswordSort = 0; Domain = 'demo.local'; OUPath = 'Ventes'; DistinguishedName = 'CN=Julie' }
        $said = Get-SpokenRow $script:UserPageXaml 'user_grid' $row
        $said.Row | Should -BeExactly 'Julie Tremblay'
        @($said.Cells.Values) | Should -Be @('Verrouillé', 'Hier', 'Expiré', 'Ventes')
        $said.Text.Values | Should -Not -Match 'Login='
    }

    It 'Says a group''s name for its row, and the text of its cells' {
        $row = [pscustomobject]@{ Name = 'GRP-Ventes'; SamAccountName = 'GRP-Ventes'; Type = ''; Scope = ''; Members = 1; Mail = ''; Description = ''; ManagedBy = ''; Domain = 'demo.local'; OUPath = 'Groupes'; DistinguishedName = 'CN=GRP-Ventes' }
        $said = Get-SpokenRow $script:GroupPageXaml 'group_grid' $row
        $said.Row | Should -BeExactly 'GRP-Ventes'
        @($said.Cells.Values) | Should -Be @('Groupes')
        $said.Text.Values | Should -Not -Match 'SamAccountName='
    }

    It 'Says what each button of <Page> does' -ForEach @(
        @{ Page = 'Ordinateurs'; Prefix = '' }, @{ Page = 'Utilisateurs'; Prefix = 'User' }, @{ Page = 'Groupes'; Prefix = 'Group' }
    ) {
        $page = Read-TestPage $(if ($Prefix) { Get-Variable "$($Prefix)PageXaml" -Scope Script -ValueOnly } else { $script:MainXaml })
        $queue = [System.Collections.Generic.Queue[object]]::new()
        $queue.Enqueue($page)
        $silent = while ($queue.Count) {
            $element = $queue.Dequeue()
            if ($element -is [System.Windows.Controls.Primitives.ButtonBase] -and $element.Name -and -not (Get-SpokenName $element)) { $element.Name }
            foreach ($child in [System.Windows.LogicalTreeHelper]::GetChildren($element)) { if ($child -is [System.Windows.DependencyObject]) { $queue.Enqueue($child) } }
        }
        $silent | Should -BeNullOrEmpty
    }

    It 'Follows a button''s text as it changes' {
        $page = Read-TestPage $script:MainXaml
        $page.FindName('act_ping_label').Text = 'Arrêter'
        $page.UpdateLayout()
        Get-SpokenName $page.FindName('act_ping') | Should -BeExactly 'Arrêter'
        $page.FindName('act_toggle_text').Text = 'Activer'
        $page.UpdateLayout()
        Get-SpokenName $page.FindName('act_toggle') | Should -BeExactly 'Activer'
        Get-SpokenName $page.FindName('act_copy') | Should -BeExactly 'Copier le nom'
    }
}

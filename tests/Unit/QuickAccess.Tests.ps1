# Accès rapide (QuickAccess.ps1) without its window: the list of pinned actions as accesrapide.json keeps it (the
# default until the user changes it, unknown or repeated names left out), pinning, unpinning and moving, and the section
# a menu gets at its top: copies of its items, enabled as they are, that run their handlers. The menu itself, a right
# click, the keyboard and a restart are tested by Test-RepereUI.ps1's Actions session (Test-QuickAccess); a drag only
# through Move-QuickAccessCopy, here.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $script:SavedQuickAccessPath = $script:QuickAccessPath
    $script:Known = 'menu_properties', 'menu_specs', 'menu_rdp', 'menu_copy', 'menu_laps'
    $script:Default = 'menu_properties', 'menu_specs', 'menu_rdp', 'menu_copy'

    function New-TestMenu {
        # A right-click menu as the Ordinateurs page's: submenus of named items, a separator, one in bold, icons or not.
        $icon = Get-IconXaml 'monitor'
        $xaml = @"
<ContextMenu xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <MenuItem x:Name="menu_group_ad" Header="Active Directory">
    <MenuItem x:Name="menu_properties" Header="Propriétés…" InputGestureText="Alt+Entrée" FontWeight="Bold"><MenuItem.Icon>$icon</MenuItem.Icon></MenuItem>
    <Separator />
    <MenuItem x:Name="menu_edit_description" Header="Modifier la description…" InputGestureText="F2"/>
  </MenuItem>
  <MenuItem x:Name="menu_group_remote" Header="Outils à distance">
    <MenuItem x:Name="menu_rdp" Header="Bureau à distance"><MenuItem.Icon>$icon</MenuItem.Icon></MenuItem>
    <MenuItem x:Name="menu_specs" Header="Caractéristiques…"/>
  </MenuItem>
  <MenuItem x:Name="menu_group_copy" Header="Copier">
    <MenuItem x:Name="menu_copy" Header="Copier le nom" InputGestureText="Ctrl+C"/>
  </MenuItem>
</ContextMenu>
"@
        [System.Windows.Markup.XamlReader]::Parse($xaml)
    }

    function Get-MenuText($Menu) {
        # The menu's items as shown, from the top: a copy by its item's name, the header and separators by what they are.
        @(foreach ($entry in $Menu.Items) {
            if ($entry -is [System.Windows.Controls.Separator]) {
                if ($entry.Visibility -ne 'Visible') { continue }
                if ($entry.Name -eq 'quick_access_header') { 'header' } else { '-' }
            }
            elseif ("$($entry.Name)" -like 'quick_*') { "$($entry.Tag)" }
            else { "[$($entry.Name)]" }
        }) -join ' '
    }
}

AfterAll { $script:QuickAccessPath = $script:SavedQuickAccessPath }

# A list the functions give back is compared as text: they give it as one object (so that one name, or none, stays a
# list), which Should would take as a list of one.

Describe 'Resolve-QuickAccessList: the names pinned, from what accesrapide.json holds' {
    It 'The default list when nothing was saved for the menu' {
        (Resolve-QuickAccessList $null $Known $Default) -join ', ' | Should -BeExactly (@($Default) -join ', ')
    }

    It 'The list saved, in its order, rather than the default' {
        (Resolve-QuickAccessList @('menu_laps', 'menu_properties') $Known $Default) -join ', ' | Should -BeExactly (@('menu_laps', 'menu_properties') -join ', ')
    }

    It 'An emptied list stays empty, not the default' {
        $names = Resolve-QuickAccessList @() $Known $Default
        $names.GetType() | Should -Be ([string[]])
        $names.Count | Should -Be 0
    }

    It 'Leaves out <Case>' -ForEach @(
        @{ Case = 'a name the menu has no action for'; Saved = @('menu_rdp', 'menu_gone', 'menu_copy'); Expected = @('menu_rdp', 'menu_copy') }
        @{ Case = 'a name a second time'; Saved = @('menu_rdp', 'menu_copy', 'menu_rdp'); Expected = @('menu_rdp', 'menu_copy') }
        @{ Case = 'a name in another case'; Saved = @('Menu_Rdp', 'menu_copy'); Expected = @('menu_copy') }
        @{ Case = 'what is not a name'; Saved = @(3, $null, [pscustomobject]@{ Name = 'menu_rdp' }, 'menu_specs'); Expected = @('menu_specs') }
    ) {
        (Resolve-QuickAccessList $Saved $Known $Default) -join ', ' | Should -BeExactly (@($Expected) -join ', ')
    }

    It 'Takes a single name as a list of one' {
        (Resolve-QuickAccessList 'menu_laps' $Known $Default) -join ', ' | Should -BeExactly (@('menu_laps') -join ', ')
    }
}

Describe 'Read-QuickAccess and Save-QuickAccess: accesrapide.json' {
    BeforeEach { $script:QuickAccessPath = Join-Path $TestDrive "$([guid]::NewGuid())\accesrapide.json" }

    It 'Without the file, the default list' {
        (Read-QuickAccess 'Computers' $Known $Default) -join ', ' | Should -BeExactly (@($Default) -join ', ')
    }

    It 'Reads back the list saved, in its order' {
        Save-QuickAccess 'Computers' @('menu_laps', 'menu_rdp')
        (Read-QuickAccess 'Computers' $Known $Default) -join ', ' | Should -BeExactly (@('menu_laps', 'menu_rdp') -join ', ')
        (Get-Content $script:QuickAccessPath -Raw | ConvertFrom-Json).Computers | Should -BeExactly 'menu_laps', 'menu_rdp'
    }

    It 'Reads back an emptied list as empty: the section is gone, not back to the default' {
        Save-QuickAccess 'Computers' @()
        (Read-QuickAccess 'Computers' $Known $Default).Count | Should -Be 0
    }

    It 'Reads back a list of one' {
        Save-QuickAccess 'Computers' @('menu_specs')
        (Read-QuickAccess 'Computers' $Known $Default) -join ', ' | Should -BeExactly (@('menu_specs') -join ', ')
    }

    It 'Keeps the other menus'' lists as it saves one' {
        Save-QuickAccess 'Users' @('user_menu_unlock')
        Save-QuickAccess 'Computers' @('menu_rdp')
        $saved = Get-Content $script:QuickAccessPath -Raw | ConvertFrom-Json
        $saved.Users | Should -BeExactly 'user_menu_unlock'
        $saved.Computers | Should -BeExactly 'menu_rdp'
    }

    It 'The default list for a menu the file has nothing for' {
        Save-QuickAccess 'Users' @('user_menu_unlock')
        (Read-QuickAccess 'Computers' $Known $Default) -join ', ' | Should -BeExactly (@($Default) -join ', ')
    }

    It 'A file that can''t be read: the default list' {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $script:QuickAccessPath)
        Set-Content -LiteralPath $script:QuickAccessPath -Value '{ "Computers": [' -Encoding utf8
        (Read-QuickAccess 'Computers' $Known $Default 6>$null) -join ', ' | Should -BeExactly (@($Default) -join ', ')
    }
}

Describe 'Pinning, unpinning and moving a name' {
    It 'Add-QuickAccessName pins last, and only once' {
        (Add-QuickAccessName @('menu_rdp') 'menu_laps') -join ', ' | Should -BeExactly (@('menu_rdp', 'menu_laps') -join ', ')
        (Add-QuickAccessName @('menu_rdp', 'menu_laps') 'menu_rdp') -join ', ' | Should -BeExactly (@('menu_rdp', 'menu_laps') -join ', ')
        (Add-QuickAccessName @() 'menu_laps') -join ', ' | Should -BeExactly (@('menu_laps') -join ', ')
    }

    It 'Remove-QuickAccessName unpins, the others in their order' {
        (Remove-QuickAccessName @('menu_rdp', 'menu_laps', 'menu_copy') 'menu_laps') -join ', ' | Should -BeExactly (@('menu_rdp', 'menu_copy') -join ', ')
        (Remove-QuickAccessName @('menu_rdp') 'menu_rdp').Count | Should -Be 0
        (Remove-QuickAccessName @('menu_rdp') 'menu_laps') -join ', ' | Should -BeExactly (@('menu_rdp') -join ', ')
    }

    It 'Move-QuickAccessName: <Case>' -ForEach @(
        @{ Case = 'up a place'; Name = 'menu_copy'; To = 1; Expected = @('menu_rdp', 'menu_copy', 'menu_laps') }
        @{ Case = 'to the top'; Name = 'menu_laps'; To = 0; Expected = @('menu_laps', 'menu_rdp', 'menu_copy') }
        @{ Case = 'to the end'; Name = 'menu_rdp'; To = 2; Expected = @('menu_laps', 'menu_copy', 'menu_rdp') }
        @{ Case = 'past the end, kept last'; Name = 'menu_rdp'; To = 9; Expected = @('menu_laps', 'menu_copy', 'menu_rdp') }
        @{ Case = 'above the top, kept first'; Name = 'menu_copy'; To = -1; Expected = @('menu_copy', 'menu_rdp', 'menu_laps') }
        @{ Case = 'a name not pinned, nothing'; Name = 'menu_specs'; To = 0; Expected = @('menu_rdp', 'menu_laps', 'menu_copy') }
    ) {
        (Move-QuickAccessName @('menu_rdp', 'menu_laps', 'menu_copy') $Name $To) -join ', ' | Should -BeExactly (@($Expected) -join ', ')
    }
}

Describe 'Initialize-QuickAccess: the section at the top of a menu' {
    BeforeEach { $script:QuickAccessPath = Join-Path $TestDrive "$([guid]::NewGuid())\accesrapide.json" }

    It 'Offers every named item of the submenus, in their order, not the submenus' {
        @((Get-QuickAccessAction (New-TestMenu)).Keys) | Should -BeExactly 'menu_properties', 'menu_edit_description', 'menu_rdp', 'menu_specs', 'menu_copy'
    }

    It 'Shows the default list under its header, then a separator, then the submenus' {
        $menu = New-TestMenu
        $null = Initialize-QuickAccess $menu 'Computers' $Default
        Get-MenuText $menu | Should -BeExactly 'header menu_properties menu_specs menu_rdp menu_copy - [menu_group_ad] [menu_group_remote] [menu_group_copy]'
        [System.Windows.Automation.AutomationProperties]::GetName($menu.Items[0]) | Should -BeExactly 'Accès rapide'
        $menu.Items[0].ToolTip | Should -Match 'Alt\+↑'
    }

    It 'With nothing pinned, neither the header nor its separator' {
        Save-QuickAccess 'Computers' @()
        $menu = New-TestMenu
        $null = Initialize-QuickAccess $menu 'Computers' $Default
        Get-MenuText $menu | Should -BeExactly '[menu_group_ad] [menu_group_remote] [menu_group_copy]'
    }

    It 'Shows the list saved, without the names the menu has no action for' {
        Save-QuickAccess 'Computers' @('menu_copy', 'menu_gone', 'menu_edit_description', 'menu_copy')
        $menu = New-TestMenu
        $null = Initialize-QuickAccess $menu 'Computers' $Default
        Get-MenuText $menu | Should -BeExactly 'header menu_copy menu_edit_description - [menu_group_ad] [menu_group_remote] [menu_group_copy]'
    }

    It 'A copy has its item''s header, gesture text, icon and weight, and its UI Automation id is quick_ and the item''s' {
        $menu = New-TestMenu
        $state = Initialize-QuickAccess $menu 'Computers' $Default
        $copy = $state.Copies[0]
        $copy.Name | Should -BeExactly 'quick_menu_properties'
        $copy.Header | Should -BeExactly 'Propriétés…'
        $copy.InputGestureText | Should -BeExactly 'Alt+Entrée'
        $copy.FontWeight | Should -Be ([System.Windows.FontWeights]::Bold)
        $copy.Icon | Should -BeOfType ([System.Windows.Controls.Viewbox])
        [object]::ReferenceEquals($copy.Icon, $state.Items['menu_properties'].Icon) | Should -BeFalse
        $copy.Icon.Child.Children[0].Data | Should -Be $state.Items['menu_properties'].Icon.Child.Children[0].Data
        [System.Windows.Automation.AutomationProperties]::GetHelpText($copy) | Should -Match 'Alt\+↑'
        # Caractéristiques… has neither icon nor weight of its own.
        $state.Copies[1].Icon | Should -BeNullOrEmpty
        [System.Windows.DependencyPropertyHelper]::GetValueSource($state.Copies[1], [System.Windows.Controls.Control]::FontWeightProperty).BaseValueSource | Should -Not -Be 'Local'
    }

    It 'A copy is enabled while its item is, as the selection changes' {
        $menu = New-TestMenu
        $state = Initialize-QuickAccess $menu 'Computers' $Default
        $state.Items['menu_rdp'].IsEnabled = $false
        $state.Copies[2].IsEnabled | Should -BeFalse
        $state.Items['menu_rdp'].IsEnabled = $true
        $state.Copies[2].IsEnabled | Should -BeTrue
    }

    It 'A click on a copy runs its item''s handler, the same one' {
        $menu = New-TestMenu
        $state = Initialize-QuickAccess $menu 'Computers' $Default
        $clicks = [System.Collections.Generic.List[string]]::new()
        $state.Items['menu_rdp'].Add_Click({ param($item) $clicks.Add($item.Name) }.GetNewClosure())
        $copy = $state.Copies[2]
        $copy.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.MenuItem]::ClickEvent, $copy))
        $clicks | Should -BeExactly 'menu_rdp'
    }

    It 'Pinning adds the copy last and saves the list; unpinning the last one hides the section' {
        $menu = New-TestMenu
        $state = Initialize-QuickAccess $menu 'Computers' @('menu_rdp')
        Set-QuickAccessList $state (Add-QuickAccessName $state.Pinned 'menu_edit_description')
        Get-MenuText $menu | Should -BeExactly 'header menu_rdp menu_edit_description - [menu_group_ad] [menu_group_remote] [menu_group_copy]'
        (Read-QuickAccess 'Computers' @($state.Items.Keys) @('menu_rdp')) -join ', ' | Should -BeExactly (@('menu_rdp', 'menu_edit_description') -join ', ')
        Set-QuickAccessList $state (Remove-QuickAccessName $state.Pinned 'menu_rdp')
        Set-QuickAccessList $state (Remove-QuickAccessName $state.Pinned 'menu_edit_description')
        Get-MenuText $menu | Should -BeExactly '[menu_group_ad] [menu_group_remote] [menu_group_copy]'
        (Get-Content $script:QuickAccessPath -Raw | ConvertFrom-Json).Computers.Count | Should -Be 0
    }

    It 'Pinning or unpinning one keeps the others'' copies as they are (the keyboard on one stays there)' {
        $menu = New-TestMenu
        $state = Initialize-QuickAccess $menu 'Computers' $Default
        $specs, $copy = $state.Copies[1], $state.Copies[3]
        Set-QuickAccessList $state (Remove-QuickAccessName $state.Pinned 'menu_properties')
        Set-QuickAccessList $state (Add-QuickAccessName $state.Pinned 'menu_edit_description')
        Get-MenuText $menu | Should -BeExactly 'header menu_specs menu_rdp menu_copy menu_edit_description - [menu_group_ad] [menu_group_remote] [menu_group_copy]'
        [object]::ReferenceEquals($state.Copies[0], $specs) | Should -BeTrue
        [object]::ReferenceEquals($state.Copies[2], $copy) | Should -BeTrue
        # Another order: followed.
        $state.Pinned = 'menu_copy', 'menu_specs'
        Update-QuickAccess $state
        Get-MenuText $menu | Should -BeExactly 'header menu_copy menu_specs - [menu_group_ad] [menu_group_remote] [menu_group_copy]'
        $state.Copies.Count | Should -Be 2
    }

    It 'Get-QuickAccessSubmenu: the submenus, which stay open while the pin menu is' {
        (@(Get-QuickAccessSubmenu (New-TestMenu)) | ForEach-Object Name) -join ' ' | Should -BeExactly 'menu_group_ad menu_group_remote menu_group_copy'
    }

    It 'Move-QuickAccessCopy (a drag, Alt+↑ and Alt+↓) moves the copy itself among the others, and the list with it' {
        $menu = New-TestMenu
        $state = Initialize-QuickAccess $menu 'Computers' $Default
        $copy = $state.Copies[3]
        Move-QuickAccessCopy $state $copy 0 | Should -BeTrue
        Get-MenuText $menu | Should -BeExactly 'header menu_copy menu_properties menu_specs menu_rdp - [menu_group_ad] [menu_group_remote] [menu_group_copy]'
        $state.Pinned | Should -BeExactly 'menu_copy', 'menu_properties', 'menu_specs', 'menu_rdp'
        [object]::ReferenceEquals($state.Copies[0], $copy) | Should -BeTrue
        Move-QuickAccessCopy $state $copy 1 | Should -BeTrue
        $state.Pinned | Should -BeExactly 'menu_properties', 'menu_copy', 'menu_specs', 'menu_rdp'
        # Kept within the copies; already there, nothing.
        Move-QuickAccessCopy $state $copy 7 | Should -BeTrue
        Get-MenuText $menu | Should -BeExactly 'header menu_properties menu_specs menu_rdp menu_copy - [menu_group_ad] [menu_group_remote] [menu_group_copy]'
        Move-QuickAccessCopy $state $copy 3 | Should -BeFalse
    }

    It 'Get-QuickAccessTarget: an item of the submenus or a copy; nothing for a submenu or the header' {
        $menu = New-TestMenu
        $state = Initialize-QuickAccess $menu 'Computers' $Default
        $source = Get-QuickAccessTarget $state $state.Items['menu_rdp']
        "$($source.Name) $($source.Copy)" | Should -BeExactly 'menu_rdp False'
        $copy = Get-QuickAccessTarget $state $state.Copies[0]
        "$($copy.Name) $($copy.Copy)" | Should -BeExactly 'menu_properties True'
        Get-QuickAccessTarget $state $menu.Items[0] | Should -BeNullOrEmpty
        Get-QuickAccessTarget $state ($menu.Items | Where-Object Name -eq 'menu_group_ad') | Should -BeNullOrEmpty
    }
}

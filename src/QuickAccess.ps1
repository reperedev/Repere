# Accès rapide: the actions a user pins at the top of a results grid's right-click menu. A right click on an action (or
# Maj+F10, or the menu key) pins or unpins it, and never runs it. A pinned action is a copy of the submenu's item:
# enabled while the item is, and a click on it raises the item's own Click. The list is in accesrapide.json: the names
# (x:Name) of each menu's pinned items, in order, under the menu's key. Written for any results grid's menu; only the
# Ordinateurs page's has it so far.

$script:QuickAccessPath = Get-SettingPath 'accesrapide.json'
# By menu, and by pin menu.
$script:QuickAccessMenus = @{}
# A separator rather than an item: neither the keyboard nor a click stops on it. Its text is its UI Automation name.
$script:QuickAccessHeaderTemplate = @'
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="Separator">
  <Border Background="Transparent" Padding="11,6,12,3">
    <TextBlock Text="{Binding (AutomationProperties.Name), RelativeSource={RelativeSource TemplatedParent}}" FontSize="11.5"
               FontWeight="{DynamicResource R.FontWeightStrong}" Foreground="{DynamicResource R.Muted}"/>
  </Border>
</ControlTemplate>
'@

function Resolve-QuickAccessList($Saved, [string[]]$Known, [string[]]$Default) {
    # $Saved is $null when the list was never changed: $Default then. A list emptied by the user stays empty.
    if ($null -eq $Saved) { $Saved = $Default }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $names = foreach ($name in @($Saved)) {
        if ($name -is [string] -and $Known -ccontains $name -and $seen.Add($name)) { $name }
    }
    , [string[]]@($names)
}

function Read-QuickAccess([string]$Key, [string[]]$Known, [string[]]$Default) {
    $saved = Read-JsonSetting $script:QuickAccessPath $Key
    # Assigned, not output: an emptied list would come out of an if as nothing at all, the default's $null.
    $list = $null
    if ($saved) { $list = $saved.$Key }
    Resolve-QuickAccessList $list $Known $Default
}

function Save-QuickAccess([string]$Key, [string[]]$Names) {
    Save-JsonSetting $script:QuickAccessPath ([ordered]@{ $Key = @($Names) }) -Merge
}

function Add-QuickAccessName([string[]]$List, [string]$Name) {
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $List) { $names.Add($entry) }
    if (-not $names.Contains($Name)) { $names.Add($Name) }
    , $names.ToArray()
}

function Remove-QuickAccessName([string[]]$List, [string]$Name) {
    $names = foreach ($entry in $List) { if ($entry -cne $Name) { $entry } }
    , [string[]]@($names)
}

function Move-QuickAccessName([string[]]$List, [string]$Name, [int]$To) {
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $List) { $names.Add($entry) }
    if (-not $names.Remove($Name)) { return , $names.ToArray() }
    $names.Insert([Math]::Max(0, [Math]::Min($To, $names.Count)), $Name)
    , $names.ToArray()
}

function Get-QuickAccessAction($Menu) {
    # Each item that has a name and no items of its own, in a submenu or not.
    $actions = [ordered]@{}
    foreach ($entry in $Menu.Items) {
        if ($entry -isnot [System.Windows.Controls.MenuItem]) { continue }
        if ($entry.Items.Count) { foreach ($inner in (Get-QuickAccessAction $entry).GetEnumerator()) { $actions[$inner.Key] = $inner.Value } }
        elseif ($entry.Name) { $actions[$entry.Name] = $entry }
    }
    $actions
}

function Get-QuickAccessSubmenu($Menu) {
    foreach ($entry in $Menu.Items) {
        if ($entry -is [System.Windows.Controls.MenuItem] -and $entry.Items.Count) { $entry; Get-QuickAccessSubmenu $entry }
    }
}

function New-QuickAccessIcon([string]$Name, [int]$Size = 16) {
    [System.Windows.Markup.XamlReader]::Parse(((Get-IconXaml $Name $Size) -replace '^<Viewbox', '<Viewbox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"'))
}

function Copy-QuickAccessIcon($Icon) {
    # An element is shown in one place only, so the icon is made again, with the same geometry.
    if ($Icon -isnot [System.Windows.Controls.Viewbox] -or $Icon.Child -isnot [System.Windows.Controls.Canvas] -or
        $Icon.Child.Children.Count -ne 1 -or $Icon.Child.Children[0] -isnot [System.Windows.Shapes.Path]) { return $null }
    $copy = New-QuickAccessIcon 'monitor' ([int]$Icon.Width)
    $copy.Child.Children[0].Data = $Icon.Child.Children[0].Data
    $copy
}

function New-QuickAccessBinding($Source, [string]$Property) {
    $binding = [System.Windows.Data.Binding]::new($Property)
    $binding.Source = $Source
    $binding.Mode = [System.Windows.Data.BindingMode]::OneWay
    $binding
}

function New-QuickAccessItem($State, [string]$Name) {
    $source = $State.Items[$Name]
    $copy = [System.Windows.Controls.MenuItem]::new()
    $copy.Name = "quick_$Name"
    $copy.Tag = $Name
    $copy.Header = $source.Header
    $copy.InputGestureText = $source.InputGestureText
    $copy.Icon = Copy-QuickAccessIcon $source.Icon
    $null = $copy.SetBinding([System.Windows.UIElement]::IsEnabledProperty, (New-QuickAccessBinding $source 'IsEnabled'))
    # Followed, so it changes with the theme's.
    if ([System.Windows.DependencyPropertyHelper]::GetValueSource($source, [System.Windows.Controls.Control]::FontWeightProperty).BaseValueSource -eq 'Local') {
        $null = $copy.SetBinding([System.Windows.Controls.Control]::FontWeightProperty, (New-QuickAccessBinding $source 'FontWeight'))
    }
    [System.Windows.Automation.AutomationProperties]::SetHelpText($copy, (Tr 'Accès rapide : Alt+↑ et Alt+↓ pour la déplacer, Maj+F10 pour la retirer'))
    $copy.Add_Click({
        param($item)
        $state = $script:QuickAccessMenus[$item.Parent]
        $source = $state.Items[[string]$item.Tag]
        $source.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.MenuItem]::ClickEvent, $source))
    })
    $copy
}

function Update-QuickAccess($State) {
    # The copies of the actions still pinned stay as they are, with the focus. When the one that had it goes, the focus
    # goes to a neighbor: left on nothing, it would leave the menu, which closes then.
    $focused = -1
    for ($index = $State.Copies.Count - 1; $index -ge 0; $index--) {
        $copy = $State.Copies[$index]
        if ($State.Pinned -ccontains [string]$copy.Tag) { continue }
        if ($copy.IsKeyboardFocusWithin) { $focused = $index }
        $State.Menu.Items.Remove($copy)
        $State.Copies.RemoveAt($index)
    }
    $names = @($State.Pinned)
    for ($index = 0; $index -lt $names.Count; $index++) {
        if ($index -lt $State.Copies.Count -and [string]$State.Copies[$index].Tag -ceq $names[$index]) { continue }
        $copy = $null
        foreach ($other in $State.Copies) { if ([string]$other.Tag -ceq $names[$index]) { $copy = $other } }
        if ($copy) { $State.Menu.Items.Remove($copy); $null = $State.Copies.Remove($copy) }
        else { $copy = New-QuickAccessItem $State $names[$index] }
        $State.Menu.Items.Insert(1 + $index, $copy)
        $State.Copies.Insert($index, $copy)
    }
    $visibility = if ($State.Copies.Count) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    $State.Header.Visibility = $visibility
    $State.Separator.Visibility = $visibility
    if ($focused -lt 0) { return }
    if ($State.Copies.Count) { $null = $State.Copies[[Math]::Min($focused, $State.Copies.Count - 1)].Focus() }
    else { $null = $State.Menu.MoveFocus([System.Windows.Input.TraversalRequest]::new([System.Windows.Input.FocusNavigationDirection]::First)) }
}

function Set-QuickAccessList($State, [string[]]$Names) {
    $State.Pinned = @($Names)
    Save-QuickAccess $State.Key $Names
    Update-QuickAccess $State
}

function Move-QuickAccessCopy($State, $Copy, [int]$To) {
    # Its neighbors are moved around $Copy, rather than it, so that it keeps its focus, or the mouse button pressed on
    # it. Not saved: a drag saves as it ends. Returns whether it moved.
    $from = $State.Copies.IndexOf($Copy)
    $To = [Math]::Max(0, [Math]::Min($To, $State.Copies.Count - 1))
    if ($from -lt 0 -or $from -eq $To) { return $false }
    while ($from -ne $To) {
        $step = if ($To -gt $from) { 1 } else { -1 }
        $neighbor = $State.Copies[$from + $step]
        $State.Menu.Items.Remove($neighbor)
        $State.Menu.Items.Insert($State.Menu.Items.IndexOf($Copy) + [int]($step -lt 0), $neighbor)
        $State.Copies[$from] = $neighbor
        $State.Copies[$from + $step] = $Copy
        $from += $step
    }
    $State.Pinned = @($State.Copies | ForEach-Object { [string]$_.Tag })
    $true
}

function Get-QuickAccessTarget($State, $Element) {
    # $null for anything that isn't an action. Copy: whether it's Accès rapide's.
    while ($Element -is [System.Windows.DependencyObject] -and $Element -isnot [System.Windows.Controls.MenuItem]) {
        $parent = if ($Element -is [System.Windows.Media.Visual]) { [System.Windows.Media.VisualTreeHelper]::GetParent($Element) }
        $Element = if ($parent) { $parent } else { [System.Windows.LogicalTreeHelper]::GetParent($Element) }
    }
    if ($Element -isnot [System.Windows.Controls.MenuItem]) { return $null }
    if ($State.Copies.Contains($Element)) { return @{ Name = [string]$Element.Tag; Item = $Element; Copy = $true } }
    $name = [string]$Element.Name
    if ($name -and $State.Items.Contains($name) -and [object]::ReferenceEquals($State.Items[$name], $Element)) { return @{ Name = $name; Item = $Element; Copy = $false } }
    $null
}

function Get-QuickAccessPointed($State, $MouseEvent) {
    # The mouse's events go to a disabled item's first enabled parent, so the item is looked for under the pointer.
    $target = Get-QuickAccessTarget $State $MouseEvent.OriginalSource
    if ($target) { return $target }
    $root = $MouseEvent.OriginalSource
    while ($root -is [System.Windows.Media.Visual]) {
        $parent = [System.Windows.Media.VisualTreeHelper]::GetParent($root)
        if (-not $parent) { break }
        $root = $parent
    }
    if ($root -isnot [System.Windows.UIElement]) { return $null }
    $hit = [System.Windows.Media.VisualTreeHelper]::HitTest($root, $MouseEvent.GetPosition($root))
    if ($hit) { Get-QuickAccessTarget $State $hit.VisualHit }
}

function Open-QuickAccessPinMenu($State, $Target, [switch]$ByKeyboard) {
    $State.Target = $Target
    $entry = $State.PinMenu.Items[0]
    $pinned = $State.Pinned -ccontains $Target.Name
    $entry.Header = if ($pinned) { Tr 'Retirer de l''accès rapide' } else { Tr 'Épingler à l''accès rapide' }
    [System.Windows.Automation.AutomationProperties]::SetName($entry, $entry.Header)
    $entry.Icon = New-QuickAccessIcon $(if ($pinned) { 'pinoff' } else { 'pin' })
    $State.PinMenu.PlacementTarget = $Target.Item
    $State.PinMenu.Placement = if ($ByKeyboard) { [System.Windows.Controls.Primitives.PlacementMode]::Right } else { [System.Windows.Controls.Primitives.PlacementMode]::MousePoint }
    $State.PinMenu.IsOpen = $true
    if ($ByKeyboard) {
        $null = $State.PinMenu.Dispatcher.BeginInvoke([Action]{ $null = $entry.Focus() }.GetNewClosure(), [System.Windows.Threading.DispatcherPriority]::Input)
    }
}

function Initialize-QuickAccess($Menu, [string]$Key, [string[]]$Default) {
    # $Default: its list until the user changes it. Returns the menu's state.
    $state = @{
        Menu = $Menu; Key = $Key; Items = Get-QuickAccessAction $Menu; Copies = [System.Collections.Generic.List[object]]::new()
        Target = $null; Drag = $null
    }
    # It's a list already: in @() it would be a list of one, the list.
    $state.Pinned = Read-QuickAccess $Key @($state.Items.Keys) $Default

    $state.Header = [System.Windows.Controls.Separator]::new()
    $state.Header.Template = [System.Windows.Markup.XamlReader]::Parse($script:QuickAccessHeaderTemplate)
    $state.Header.Name = 'quick_access_header'
    $state.Header.Margin = [System.Windows.Thickness]::new(0)
    [System.Windows.Automation.AutomationProperties]::SetName($state.Header, (Tr 'Accès rapide'))
    $state.Header.ToolTip = Tr 'Vos actions épinglées. Clic droit sur une action, ou Maj+F10, pour l''épingler ici ou l''en retirer ; glissez-la, ou Alt+↑ et Alt+↓, pour changer sa place.'
    $state.Separator = [System.Windows.Controls.Separator]::new()
    $Menu.Items.Insert(0, $state.Header)
    $Menu.Items.Insert(1, $state.Separator)

    $state.PinMenu = [System.Windows.Controls.ContextMenu]::new()
    $entry = [System.Windows.Controls.MenuItem]::new()
    $entry.Name = 'quick_access_pin'
    $null = $state.PinMenu.Items.Add($entry)
    $entry.Add_Click({
        param($item)
        $state = $script:QuickAccessMenus[$item.Parent]
        if (-not $state.Target) { return }
        $name = $state.Target.Name
        $list = if ($state.Pinned -ccontains $name) { Remove-QuickAccessName $state.Pinned $name } else { Add-QuickAccessName $state.Pinned $name }
        Set-QuickAccessList $state $list
    })
    $state.PinMenu.Add_Closed({
        param($pinMenu)
        # The right-click menu gets back the mouse capture, which the pin menu took, and the focus. Once the entry's
        # Click has run, which a menu raises after it has closed: $state.Target stays until then.
        $state = $script:QuickAccessMenus[$pinMenu]
        $target = $state.Target
        if (-not $state.Menu.IsOpen) { return }
        $null = $state.Menu.Dispatcher.BeginInvoke([Action]{
            if (-not $state.Menu.IsOpen) { return }
            if (-not [System.Windows.Input.Mouse]::Captured) { $null = [System.Windows.Input.Mouse]::Capture($state.Menu, [System.Windows.Input.CaptureMode]::SubTree) }
            if ($state.Menu.IsKeyboardFocusWithin) { return }
            $focus = if ($target -and $target.Item.IsVisible) { $target.Item } elseif ($state.Copies.Count) { $state.Copies[0] }
            if ($focus) { $null = $focus.Focus() }
            else { $state.Menu.MoveFocus([System.Windows.Input.TraversalRequest]::new([System.Windows.Input.FocusNavigationDirection]::First)) }
        }.GetNewClosure(), [System.Windows.Threading.DispatcherPriority]::Input)
    })

    # The pin menu takes the mouse, so WPF would close the submenu around the action a moment later (MenuShowDelay), and
    # the pin menu with it. Told the pointer is back, the submenu stays open.
    $pinMenu = $state.PinMenu
    foreach ($submenu in @(Get-QuickAccessSubmenu $Menu)) {
        $submenu.Add_MouseLeave({
            param($submenu)
            if (-not ($pinMenu.IsOpen -and $submenu.IsSubmenuOpen)) { return }
            $back = [System.Windows.Input.MouseEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0)
            $back.RoutedEvent = [System.Windows.Input.Mouse]::MouseEnterEvent
            $submenu.RaiseEvent($back)
        }.GetNewClosure())
    }

    # Handled from the press, or the menu would click the item as the button comes up.
    $Menu.Add_PreviewMouseRightButtonDown({
        param($menu, $e)
        if (Get-QuickAccessPointed $script:QuickAccessMenus[$menu] $e) { $e.Handled = $true }
    })
    $Menu.Add_PreviewMouseRightButtonUp({
        param($menu, $e)
        $state = $script:QuickAccessMenus[$menu]
        $target = Get-QuickAccessPointed $state $e
        if (-not $target) { return }
        $e.Handled = $true
        Open-QuickAccessPinMenu $state $target
    })

    $Menu.Add_PreviewMouseLeftButtonDown({
        param($menu, $e)
        $state = $script:QuickAccessMenus[$menu]
        $target = Get-QuickAccessPointed $state $e
        $state.Drag = if ($target -and $target.Copy) { @{ Copy = $target.Item; Start = $e.GetPosition($menu); Moved = $false } }
    })
    $Menu.Add_PreviewMouseMove({
        param($menu, $e)
        $state = $script:QuickAccessMenus[$menu]
        $drag = $state.Drag
        if (-not $drag) { return }
        if ($e.LeftButton -ne [System.Windows.Input.MouseButtonState]::Pressed) { $state.Drag = $null; return }
        $point = $e.GetPosition($menu)
        if (-not $drag.Moved -and [Math]::Abs($point.Y - $drag.Start.Y) -lt [System.Windows.SystemParameters]::MinimumVerticalDragDistance) { return }
        $drag.Moved = $true
        $to = 0
        for ($index = 0; $index -lt $state.Copies.Count; $index++) {
            $top = $state.Copies[$index].TranslatePoint([System.Windows.Point]::new(0, 0), $menu).Y
            if ($point.Y -ge $top) { $to = $index }
        }
        # The next move reads where the copies are now.
        if (Move-QuickAccessCopy $state $drag.Copy $to) { $menu.UpdateLayout() }
    })
    $Menu.Add_PreviewMouseLeftButtonUp({
        param($menu, $e)
        $state = $script:QuickAccessMenus[$menu]
        $drag = $state.Drag
        $state.Drag = $null
        if (-not $drag -or -not $drag.Moved) { return }
        $e.Handled = $true
        Save-QuickAccess $state.Key $state.Pinned
    })

    # The menu would close on F10. Alt alone on a pinned action is kept for Alt+↑ and Alt+↓, rather than closing the
    # menu.
    $Menu.Add_PreviewKeyDown({
        param($menu, $e)
        $state = $script:QuickAccessMenus[$menu]
        $target = Get-QuickAccessTarget $state $e.OriginalSource
        if (-not $target) { return }
        $key = if ($e.Key -eq [System.Windows.Input.Key]::System) { $e.SystemKey } else { $e.Key }
        $modifiers = [System.Windows.Input.Keyboard]::Modifiers
        $alt = $e.Key -eq [System.Windows.Input.Key]::System -or ($modifiers -band [System.Windows.Input.ModifierKeys]::Alt)
        $shiftOnly = ($modifiers -band ([System.Windows.Input.ModifierKeys]::Shift -bor [System.Windows.Input.ModifierKeys]::Control)) -eq [System.Windows.Input.ModifierKeys]::Shift
        if ($key -eq [System.Windows.Input.Key]::F10 -and $shiftOnly) {
            $e.Handled = $true
            Open-QuickAccessPinMenu $state $target -ByKeyboard
        }
        # On its release, as for the grid's right-click menu.
        elseif ($key -eq [System.Windows.Input.Key]::Apps) { $e.Handled = $true }
        elseif ($target.Copy -and $alt -and $key -in [System.Windows.Input.Key]::Up, [System.Windows.Input.Key]::Down) {
            $e.Handled = $true
            $to = $state.Copies.IndexOf($target.Item) + $(if ($key -eq [System.Windows.Input.Key]::Up) { -1 } else { 1 })
            if (Move-QuickAccessCopy $state $target.Item $to) { Save-QuickAccess $state.Key $state.Pinned }
        }
        elseif ($target.Copy -and $key -in [System.Windows.Input.Key]::LeftAlt, [System.Windows.Input.Key]::RightAlt) { $e.Handled = $true }
    })
    $Menu.Add_PreviewKeyUp({
        param($menu, $e)
        $state = $script:QuickAccessMenus[$menu]
        $target = Get-QuickAccessTarget $state $e.OriginalSource
        if (-not $target) { return }
        $key = if ($e.Key -eq [System.Windows.Input.Key]::System) { $e.SystemKey } else { $e.Key }
        if ($key -eq [System.Windows.Input.Key]::Apps) {
            $e.Handled = $true
            Open-QuickAccessPinMenu $state $target -ByKeyboard
        }
        # Kept from Windows too, which would go to the window's menu.
        elseif ($target.Copy -and $key -in [System.Windows.Input.Key]::LeftAlt, [System.Windows.Input.Key]::RightAlt) { $e.Handled = $true }
    })
    $Menu.Add_Closed({ param($menu) $script:QuickAccessMenus[$menu].Drag = $null })

    $script:QuickAccessMenus[$Menu] = $state
    $script:QuickAccessMenus[$state.PinMenu] = $state
    Update-QuickAccess $state
    $state
}

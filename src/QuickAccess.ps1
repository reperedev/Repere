# Accès rapide: the actions a user pins at the top of a results grid's right-click menu, above its submenus, which keep
# every action where it was. A right click on an action, in a submenu or in Accès rapide (or Maj+F10, or the menu key,
# on it) opens a small menu that pins it (last) or unpins it: never the action itself, and the right-click menu stays
# open, so that another can be pinned. A pinned action is dragged to another place within Accès rapide, or moved there
# with Alt+↑ and Alt+↓.
# A pinned action is a copy of the submenu's item: its header, icon, gesture text and weight, enabled while the item is
# (bound to it: Update-MenuItem's changes show in both), and a click on it raises the item's own Click, so the same
# handler runs. The list is the user's own, in %APPDATA%\Repere\accesrapide.json: the names (x:Name) of each menu's
# pinned items, in order, under the menu's key (Computers for the Ordinateurs page's). Until the user pins, unpins or
# moves one, the menu's default list. Written for any results grid's menu, the Utilisateurs and Groupes pages' too;
# only the Ordinateurs page's has it so far (ComputerActions.ps1). Dot-sourced by the main script before its window: it
# only defines what's below as it loads.

$script:QuickAccessPath = Get-SettingPath 'accesrapide.json'
# Each menu that has an Accès rapide, and its pin menu, to its state (Initialize-QuickAccess): what its event handlers
# find it by.
$script:QuickAccessMenus = @{}
# Accès rapide's header: its name, muted and small, as a section's, in place of a separator's line. A separator rather
# than an item: neither the keyboard nor a click stops on it. Its text is its UI Automation name.
$script:QuickAccessHeaderTemplate = @'
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="Separator">
  <Border Background="Transparent" Padding="11,6,12,3">
    <TextBlock Text="{Binding (AutomationProperties.Name), RelativeSource={RelativeSource TemplatedParent}}" FontSize="11.5"
               FontWeight="{DynamicResource R.FontWeightStrong}" Foreground="{DynamicResource R.Muted}"/>
  </Border>
</ControlTemplate>
'@

function Resolve-QuickAccessList($Saved, [string[]]$Known, [string[]]$Default) {
    # The names to pin, from what accesrapide.json holds for a menu ($Saved): $Default when it holds nothing for it
    # ($null: never changed), and only names of the menu's actions ($Known), each once, in their order. A list emptied
    # by the user stays empty.
    if ($null -eq $Saved) { $Saved = $Default }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $names = foreach ($name in @($Saved)) {
        if ($name -is [string] -and $Known -ccontains $name -and $seen.Add($name)) { $name }
    }
    , [string[]]@($names)
}

function Read-QuickAccess([string]$Key, [string[]]$Known, [string[]]$Default) {
    # A menu's pinned names, from accesrapide.json (Resolve-QuickAccessList). A file missing or unreadable: $Default.
    $saved = Read-JsonSetting $script:QuickAccessPath $Key
    # Assigned, not output: an emptied list would come out of an if as nothing at all, the default's $null.
    $list = $null
    if ($saved) { $list = $saved.$Key }
    Resolve-QuickAccessList $list $Known $Default
}

function Save-QuickAccess([string]$Key, [string[]]$Names) {
    # A menu's pinned names, the other menus' kept as they are.
    Save-JsonSetting $script:QuickAccessPath ([ordered]@{ $Key = @($Names) }) -Merge
}

function Add-QuickAccessName([string[]]$List, [string]$Name) {
    # $List with $Name last, unless it's there already.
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
    # $List with $Name at index $To, kept within the list; the others in their order.
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $List) { $names.Add($entry) }
    if (-not $names.Remove($Name)) { return , $names.ToArray() }
    $names.Insert([Math]::Max(0, [Math]::Min($To, $names.Count)), $Name)
    , $names.ToArray()
}

function Get-QuickAccessAction($Menu) {
    # The actions a menu (or a submenu) offers to pin, by name, in its order: each item that has a name and no items of
    # its own, in a submenu or not.
    $actions = [ordered]@{}
    foreach ($entry in $Menu.Items) {
        if ($entry -isnot [System.Windows.Controls.MenuItem]) { continue }
        if ($entry.Items.Count) { foreach ($inner in (Get-QuickAccessAction $entry).GetEnumerator()) { $actions[$inner.Key] = $inner.Value } }
        elseif ($entry.Name) { $actions[$entry.Name] = $entry }
    }
    $actions
}

function Get-QuickAccessSubmenu($Menu) {
    # A menu's submenus (the items that have items), and theirs.
    foreach ($entry in $Menu.Items) {
        if ($entry -is [System.Windows.Controls.MenuItem] -and $entry.Items.Count) { $entry; Get-QuickAccessSubmenu $entry }
    }
}

function New-QuickAccessIcon([string]$Name, [int]$Size = 16) {
    # Icon $Name (Theme.ps1's), in the text color around it.
    [System.Windows.Markup.XamlReader]::Parse(((Get-IconXaml $Name $Size) -replace '^<Viewbox', '<Viewbox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"'))
}

function Copy-QuickAccessIcon($Icon) {
    # An item's icon (Get-IconXaml's: a Viewbox, a Canvas, a Path) made again for its copy, as large and with the same
    # geometry: an element is shown in one place only. Its stroke follows the text color, as the item's does. None for
    # an item without one.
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
    # The copy of action $Name shown in Accès rapide. Its UI Automation id is quick_ and the item's.
    $source = $State.Items[$Name]
    $copy = [System.Windows.Controls.MenuItem]::new()
    $copy.Name = "quick_$Name"
    $copy.Tag = $Name
    $copy.Header = $source.Header
    $copy.InputGestureText = $source.InputGestureText
    $copy.Icon = Copy-QuickAccessIcon $source.Icon
    # Enabled while the item is, as the selection changes (Update-MenuItem sets the item's).
    $null = $copy.SetBinding([System.Windows.UIElement]::IsEnabledProperty, (New-QuickAccessBinding $source 'IsEnabled'))
    # A weight of its own (Propriétés…, in bold): followed, so it changes with the theme's.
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
    # Accès rapide as $State.Pinned has it: a copy of each action under its header, then its separator; neither without
    # a copy. The copies of the actions still pinned stay as they are, the keyboard on one too. When the one it was on
    # goes, it goes to the copy that takes its place, or the one above, or the menu's first item: left on nothing, it
    # would leave the menu, which closes then.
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
    # The user's list from now on: saved, and shown.
    $State.Pinned = @($Names)
    Save-QuickAccess $State.Key $Names
    Update-QuickAccess $State
}

function Move-QuickAccessCopy($State, $Copy, [int]$To) {
    # $Copy to place $To among the copies (kept within them): its neighbors are moved around it, rather than it, so that
    # it stays in the menu with its focus, or the mouse button pressed on it. $State.Pinned follows; not saved (a drag
    # saves as it ends). Whether it moved.
    $from = $State.Copies.IndexOf($Copy)
    $To = [Math]::Max(0, [Math]::Min($To, $State.Copies.Count - 1))
    if ($from -lt 0 -or $from -eq $To) { return $false }
    while ($from -ne $To) {
        $step = if ($To -gt $from) { 1 } else { -1 }
        $neighbor = $State.Copies[$from + $step]
        $State.Menu.Items.Remove($neighbor)
        # Moving down, the neighbor goes before it; up, after it.
        $State.Menu.Items.Insert($State.Menu.Items.IndexOf($Copy) + [int]($step -lt 0), $neighbor)
        $State.Copies[$from] = $neighbor
        $State.Copies[$from + $step] = $Copy
        $from += $step
    }
    $State.Pinned = @($State.Copies | ForEach-Object { [string]$_.Tag })
    $true
}

function Get-QuickAccessTarget($State, $Element) {
    # The action an element of the menu is part of (its header's text, its icon), as Name, Item, and Copy: whether it's
    # Accès rapide's copy. $null for anything else (a submenu, a separator, the header).
    while ($Element -is [System.Windows.DependencyObject] -and $Element -isnot [System.Windows.Controls.MenuItem]) {
        $parent = if ($Element -is [System.Windows.Media.Visual]) { [System.Windows.Media.VisualTreeHelper]::GetParent($Element) }
        # Above a popup's root, or an element not shown yet: its logical parent.
        $Element = if ($parent) { $parent } else { [System.Windows.LogicalTreeHelper]::GetParent($Element) }
    }
    if ($Element -isnot [System.Windows.Controls.MenuItem]) { return $null }
    if ($State.Copies.Contains($Element)) { return @{ Name = [string]$Element.Tag; Item = $Element; Copy = $true } }
    $name = [string]$Element.Name
    if ($name -and $State.Items.Contains($name) -and [object]::ReferenceEquals($State.Items[$name], $Element)) { return @{ Name = $name; Item = $Element; Copy = $false } }
    $null
}

function Get-QuickAccessPointed($State, $MouseEvent) {
    # The action under the mouse pointer (Get-QuickAccessTarget), disabled or not: the mouse's events go to a disabled
    # item's first enabled parent, so it's looked for under the pointer, in the menu or the submenu the event comes from.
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
    # The small menu of an action: Épingler à l'accès rapide, or Retirer de l'accès rapide once pinned. At the mouse
    # pointer, or beside the action from the keyboard, its item focused.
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
    # Gives a results grid's right-click menu its Accès rapide, at its top: the actions of its submenus ($Menu's items
    # that have a name) can be pinned there, $Key being its list's name in accesrapide.json, $Default its list until the
    # user changes it. Returns its state.
    $state = @{
        Menu = $Menu; Key = $Key; Items = Get-QuickAccessAction $Menu; Copies = [System.Collections.Generic.List[object]]::new()
        # The action the pin menu is open for, and the drag under way (the copy, where it started, whether it moved).
        Target = $null; Drag = $null
    }
    # As it comes: a list, already (in @() it would be a list of one, the list).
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
        # Back in the right-click menu, still open: its mouse capture, which the pin menu took (a click outside it closes
        # it again), and, unless the keyboard is back in it already, the keyboard on the action, or, when it left Accès
        # rapide, on Accès rapide's first one, or the menu's first item. Once the entry's Click has run: a menu raises it
        # after it has closed. $state.Target stays until then.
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

    # The pin menu takes the mouse: the submenu around the action sees the pointer leave it for the menu's other items,
    # and WPF would close it a moment later (MenuShowDelay), the pin menu with it. Told the pointer is back, it stays
    # open while the pin menu is (the only submenus open then are the action's).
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

    # A right click on an action, disabled or not, opens its pin menu: handled from the press, or the menu would click
    # the item as the button comes up, as it does for the left one.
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

    # A pinned action, disabled or not, dragged up or down takes the place of the one under the pointer, and keeps it as
    # the button comes up, instead of being clicked.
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
        # The copy under the pointer, or the first or the last above or below them all.
        $to = 0
        for ($index = 0; $index -lt $state.Copies.Count; $index++) {
            $top = $state.Copies[$index].TranslatePoint([System.Windows.Point]::new(0, 0), $menu).Y
            if ($point.Y -ge $top) { $to = $index }
        }
        # Laid out again at once: the next move reads where the copies are now.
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

    # The keyboard: Maj+F10 or the menu key on an action, its pin menu (the menu would close on F10); Alt+↑ and Alt+↓ on
    # a pinned one, a place up or down. Alt alone there is kept for them, rather than closing the menu.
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
        # Alt let go on a pinned action, as it was pressed: kept from Windows too, which would go to the window's menu.
        elseif ($target.Copy -and $key -in [System.Windows.Input.Key]::LeftAlt, [System.Windows.Input.Key]::RightAlt) { $e.Handled = $true }
    })
    $Menu.Add_Closed({ param($menu) $script:QuickAccessMenus[$menu].Drag = $null })

    $script:QuickAccessMenus[$Menu] = $state
    $script:QuickAccessMenus[$state.PinMenu] = $state
    Update-QuickAccess $state
    $state
}

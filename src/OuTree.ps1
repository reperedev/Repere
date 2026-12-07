# The OU trees: Déplacer vers… and Chercher dans une OU (ComputerActions.ps1's Show-MoveDialog and Show-OuPicker), and
# Paramètres › Déplacer vers (SettingsWindow.ps1). A domain's OUs are read in the background (Start-BackgroundRead), within
# a time limit, and kept for the session: a tree shows them at once from there, and reads them again meanwhile, so that
# an OU made since appears without restarting Repère. A tree that closes, or shows another domain, stops its read. Their
# filter boxes narrow the tree as the typing pauses. Dot-sourced by the main script, after Background.ps1.

# Each domain's OUs, as last read (Read-DomainOU): DomainDN, Computers (its default computers container), OUs (Name,
# DistinguishedName), and Key, what a tree shows of them as one string (Get-OuListKey).
$script:ouCache = @{}

# How long a domain's OUs may take, in seconds: a read's time (Background.ps1's $ReadTimeout: a DC found down, and the
# one asked in its place), and as long again for a large domain's thousands of OUs, which come in pages.
$script:OuReadTimeout = 2 * $script:ReadTimeout

# How long a filter box waits for the typing to pause before it narrows the tree again.
$script:OuFilterDelay = [timespan]::FromMilliseconds(250)

# Whether each OU was open before a filter opened or closed it. Weak: a tree built again leaves nothing behind.
$script:ouOpenBeforeFilter = [System.Runtime.CompilerServices.ConditionalWeakTable[object, object]]::new()

function Read-DomainOU([string]$Domain) {
    # On a search runspace (Start-OuLoad): the domain's OUs and its default computers container. AD's error is thrown.
    $domainInfo = Get-ADDomain -Server $Domain -ErrorAction Stop
    [pscustomobject]@{
        DomainDN  = [string]$domainInfo.DistinguishedName
        Computers = [string]$domainInfo.ComputersContainer
        OUs       = @(Get-ADOrganizationalUnit -Server $Domain -Filter * -ErrorAction Stop | Select-Object Name, DistinguishedName)
    }
}

function Get-OuListKey($Info) {
    # What a tree shows of a domain's OUs, as one string: two reads that give the same one need no new tree.
    $ous = @($Info.OUs | ForEach-Object { "$($_.DistinguishedName)|$($_.Name)" } | Sort-Object)
    (@([string]$Info.DomainDN, [string]$Info.Computers) + $ous) -join "`n"
}

function Start-OuLoad($Tree, [string]$Domain, [scriptblock]$OnDone, [int]$Timeout = $script:OuReadTimeout) {
    # Reads $Domain's OUs for $Tree (a tree's state: a hashtable, whose OuLoad is the read under way and OuKey the Key of
    # the OUs it shows), stopping the read it had under way. Then, on the window's thread, & $OnDone $Tree $Domain
    # $Problem $Changed. $Problem: why they couldn't be read (AD's error, in French when it has a translation, or no
    # answer in time), else $null, and the OUs are in $script:ouCache[$Domain]. $Changed: whether they differ from those
    # the tree shows (OuKey). A read stopped since (Stop-OuLoad, or a new one) calls nothing.
    Stop-OuLoad $Tree
    $load = @{ Tree = $Tree; Domain = $Domain; OnDone = $OnDone }
    $Tree.OuLoad = $load
    Start-BackgroundRead -Command 'Read-DomainOU' -Arguments @($Domain) -Timeout $Timeout -Context $load -OnDone {
        param($load, $info, $problem)
        if (-not $problem -and -not $info) { $problem = Tr 'AD n''a rien renvoyé' }
        # Kept whichever tree asked for them, even one that no longer wants them: the newest OUs of the domain.
        if (-not $problem) {
            $info | Add-Member -NotePropertyName Key -NotePropertyValue (Get-OuListKey $info) -Force
            $script:ouCache[$load.Domain] = $info
        }
        $tree = $load.Tree
        if (-not [object]::ReferenceEquals($tree.OuLoad, $load)) { return }
        $tree.OuLoad = $null
        $changed = -not $problem -and $info.Key -cne [string]$tree['OuKey']
        & $load.OnDone $tree $load.Domain $(if ($problem) { ConvertTo-FrenchError $problem }) $changed
    }
}

function Stop-OuLoad($Tree) {
    # The read of OUs $Tree has under way, no longer wanted (the tree closed, or shows another domain): stopped, so a DC
    # that doesn't answer doesn't keep a search runspace until its time limit. Its OnDone isn't called.
    $load = $Tree['OuLoad']
    $Tree.OuLoad = $null
    if ($load) { Stop-BackgroundRead $load }
}

function Test-OuSelectedWithin($Item) {
    foreach ($child in $Item.Items) { if ($child.IsSelected -or (Test-OuSelectedWithin $child)) { return $true } }
    $false
}

function Set-OuFilter($Items, [string]$Text) {
    # Shows the OUs whose name contains the text, and their parents, opened. Returns whether any of them matched. By the
    # name each item reads as: the header of Paramètres' tree is a check box. Each item remembers whether it was open, for
    # when the text is erased. The OU selected is the destination, and closing a branch around it selects the branch: an
    # OU the filter hides is unselected first (children before parents), and erasing the text leaves its parents open.
    $any = $false
    foreach ($item in $Items) {
        $childMatch = Set-OuFilter $item.Items $Text
        $match = -not $Text -or ([System.Windows.Automation.AutomationProperties]::GetName($item)).IndexOf($Text, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
        $item.Visibility = if ($match -or $childMatch) { 'Visible' } else { 'Collapsed' }
        if ($item.IsSelected -and -not ($match -or $childMatch)) { $item.IsSelected = $false }
        $open = $null
        $remembered = $script:ouOpenBeforeFilter.TryGetValue($item, [ref]$open)
        if ($Text) {
            if (-not $remembered) { $script:ouOpenBeforeFilter.Add($item, $item.IsExpanded) }
            $item.IsExpanded = $childMatch
        }
        elseif ($remembered) {
            $item.IsExpanded = $open -or (Test-OuSelectedWithin $item)
            $null = $script:ouOpenBeforeFilter.Remove($item)
        }
        if ($match -or $childMatch) { $any = $true }
    }
    $any
}

function Get-OuOpened([hashtable]$Items) {
    # The DNs of the OUs a tree has opened ($Items: its items by DN), as the user left them: before a filter opened or
    # closed them. A tree built again with OUs read since opens them again.
    @(foreach ($dn in $Items.Keys) {
        $item = $Items[$dn]
        $open = $null
        if ($script:ouOpenBeforeFilter.TryGetValue($item, [ref]$open)) { if ($open) { $dn } }
        elseif ($item.IsExpanded) { $dn }
    })
}

function Register-OuFilter([System.Windows.Controls.TextBox]$Box, [scriptblock]$OnFilter) {
    # A tree's filter box: & $OnFilter narrows the tree to its text. The first key does at once; those typed right after
    # it, once the typing pauses for $OuFilterDelay: each pass goes through every OU of the tree, thousands in a large
    # domain, and every key made the window wait for one.
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = $script:OuFilterDelay
    $timer.Tag = @{ OnFilter = $OnFilter; Pending = $false }
    $timer.Add_Tick({
        param($timer)
        $timer.Stop()
        if (-not $timer.Tag.Pending) { return }
        $timer.Tag.Pending = $false
        & $timer.Tag.OnFilter
    })
    $Box.Resources['Repere.OuFilter'] = $timer
    $Box.Add_TextChanged({
        param($box)
        $timer = $box.Resources['Repere.OuFilter']
        # Typing goes on: the pause counts from this key.
        if ($timer.IsEnabled) {
            $timer.Tag.Pending = $true
            $timer.Stop()
            $timer.Start()
            return
        }
        $timer.Start()
        & $timer.Tag.OnFilter
    })
}

function Sync-OuFilter([System.Windows.Controls.TextBox]$Box) {
    # The filter box's text, applied now when it's still waiting for the typing to pause: before the OU chosen is used,
    # as the filter may hide it.
    $timer = $Box.Resources['Repere.OuFilter']
    if (-not $timer -or -not $timer.Tag.Pending) { return }
    $timer.Stop()
    $timer.Tag.Pending = $false
    & $timer.Tag.OnFilter
}

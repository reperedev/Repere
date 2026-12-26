# What the OU trees share (Déplacer vers…, Chercher dans une OU, Paramètres › Déplacer vers). A domain's OUs are read in
# the background and kept for the session: a tree shows them at once from there, and reads them again meanwhile, so that
# an OU made since appears without restarting Repère.

# Per domain: DomainDN, Computers (its default computers container), OUs, and Key (Get-OuListKey).
$script:ouCache = @{}

# A read's time, and as long again for a large domain's thousands of OUs, which come in pages.
$script:OuReadTimeout = 2 * $script:ReadTimeout

$script:OuFilterDelay = [timespan]::FromMilliseconds(250)

# Weak: a tree built again leaves nothing behind.
$script:ouOpenBeforeFilter = [System.Runtime.CompilerServices.ConditionalWeakTable[object, object]]::new()

function Read-DomainOU([string]$Domain) {
    # Runs on a search runspace.
    $domainInfo = Get-ADDomain -Server $Domain -ErrorAction Stop
    [pscustomobject]@{
        DomainDN  = [string]$domainInfo.DistinguishedName
        Computers = [string]$domainInfo.ComputersContainer
        OUs       = @(Get-ADOrganizationalUnit -Server $Domain -Filter * -ErrorAction Stop | Select-Object Name, DistinguishedName)
    }
}

function Get-OuListKey($Info) {
    # Two reads that give the same key need no new tree.
    $ous = @($Info.OUs | ForEach-Object { "$($_.DistinguishedName)|$($_.Name)" } | Sort-Object)
    (@([string]$Info.DomainDN, [string]$Info.Computers) + $ous) -join "`n"
}

function Start-OuLoad($Tree, [string]$Domain, [scriptblock]$OnDone, [int]$Timeout = $script:OuReadTimeout) {
    # Reads $Domain's OUs for $Tree (a hashtable: OuLoad is the read under way, OuKey the Key of the OUs it shows), then
    # calls & $OnDone $Tree $Domain $Problem $Changed, with the OUs in $script:ouCache[$Domain]. $Changed: whether they
    # differ from those the tree shows. A read stopped since calls nothing.
    Stop-OuLoad $Tree
    $load = @{ Tree = $Tree; Domain = $Domain; OnDone = $OnDone }
    $Tree.OuLoad = $load
    Start-BackgroundRead -Command 'Read-DomainOU' -Arguments @($Domain) -Timeout $Timeout -Context $load -OnDone {
        param($load, $info, $problem)
        if (-not $problem -and -not $info) { $problem = Tr 'AD n''a rien renvoyé' }
        # Kept even when the tree no longer wants them: the newest OUs of the domain.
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
    # Stopped, so a DC that doesn't answer doesn't keep a search runspace until its time limit.
    $load = $Tree['OuLoad']
    $Tree.OuLoad = $null
    if ($load) { Stop-BackgroundRead $load }
}

function Test-OuSelectedWithin($Item) {
    foreach ($child in $Item.Items) { if ($child.IsSelected -or (Test-OuSelectedWithin $child)) { return $true } }
    $false
}

function Set-OuFilter($Items, [string]$Text) {
    # Shows the OUs whose name contains the text, and their parents, opened. Returns whether any matched. By the name
    # each item reads as: the header of Paramètres' tree is a check box. The selected OU is the destination, and closing
    # a branch around it selects the branch: an OU the filter hides is unselected first, and erasing the text leaves its
    # parents open.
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
    # The DNs of the OUs opened, as the user left them before a filter.
    @(foreach ($dn in $Items.Keys) {
        $item = $Items[$dn]
        $open = $null
        if ($script:ouOpenBeforeFilter.TryGetValue($item, [ref]$open)) { if ($open) { $dn } }
        elseif ($item.IsExpanded) { $dn }
    })
}

function Register-OuFilter([System.Windows.Controls.TextBox]$Box, [scriptblock]$OnFilter) {
    # The first key filters at once, those typed right after it once the typing pauses: each pass goes through every OU
    # of the tree, thousands in a large domain.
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
    # To call before the OU chosen is used: the filter may hide it.
    $timer = $Box.Resources['Repere.OuFilter']
    if (-not $timer -or -not $timer.Tag.Pending) { return }
    $timer.Stop()
    $timer.Tag.Pending = $false
    & $timer.Tag.OnFilter
}

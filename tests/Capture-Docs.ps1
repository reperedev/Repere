# Takes the documentation's screenshots again, on the sample data, all in the same look: the dark Repère theme, the
# « ORD » search in demo.local with ORD-01 selected; in French for docs\fr, in English (-Language en) for docs\en.
# Reuses Test-RepereUI.ps1's helpers (its functions only), so it drives the window the same way: don't use the mouse
# or keyboard meanwhile. A picture can be cropped to the part it explains, and have numbered markers beside controls
# (Save-DocImage): both follow from where UI Automation says the controls are, so no image is ever edited by hand.
#
#   .\tests\Capture-Docs.ps1                      (every screenshot, in French, into docs\fr\images)
#   .\tests\Capture-Docs.ps1 -Language en         (in English, into docs\en\images)
#   .\tests\Capture-Docs.ps1 -Only menu, groupes  (only these)
[CmdletBinding()]
param(
    # Where the screenshots go, each <name>.png: docs\<language>\images by default.
    [string]$OutDir,
    # Repère's language in the screenshots.
    [ValidateSet('fr', 'en')]
    [string]$Language = 'fr',
    # Only these (the names in $script:Captures, below).
    [string[]]$Only
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $OutDir) { $OutDir = Join-Path $repo "docs\$Language\images" }

# In English, every name the window is driven by is Language.en.psd1's English for it: T in the captures below, and
# the helpers' own names translated as they're loaded. Case and accents count, as in Repère.
$script:English = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
if ($Language -eq 'en') {
    foreach ($pair in (Import-PowerShellDataFile (Join-Path $repo 'src\Language.en.psd1') -SkipLimitCheck).Text) { $script:English[$pair[0]] = $pair[1] }
}
function T([string]$Text) {
    if ($Language -ne 'en') { return $Text }
    if (-not $script:English.ContainsKey($Text)) { throw "No English for '$Text' in Language.en.psd1." }
    $script:English[$Text]
}
function Get-EnglishString([System.Management.Automation.Language.Ast]$String) {
    # A string's text in English, quoted, or $null when Language.en.psd1 has none: a constant as it is, and a string
    # with variables ("$Name sélectionné") as Tr is given it ('{0} sélectionné'), its variables put back in its English.
    if ($String -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
        if ($String.StringConstantType -notin 'SingleQuoted', 'DoubleQuoted' -or -not $script:English.ContainsKey($String.Value)) { return $null }
        return "'" + ($script:English[$String.Value] -replace "'", "''") + "'"
    }
    if ($String.StringConstantType -ne 'DoubleQuoted') { return $null }
    $inner = $String.Extent.Text.Substring(1, $String.Extent.Text.Length - 2)
    $parts = @($String.NestedExpressions | Sort-Object { $_.Extent.StartOffset })
    for ($index = $parts.Count - 1; $index -ge 0; $index--) {
        $start = $parts[$index].Extent.StartOffset - $String.Extent.StartOffset - 1
        $inner = $inner.Remove($start, $parts[$index].Extent.Text.Length).Insert($start, "{$index}")
    }
    if (-not $script:English.ContainsKey($inner)) { return $null }
    $english = $script:English[$inner] -replace '`', '``' -replace '"', '`"' -replace '\$', '`$'
    for ($index = 0; $index -lt $parts.Count; $index++) { $english = $english.Replace("{$index}", $parts[$index].Extent.Text) }
    '"' + $english + '"'
}

function Get-HelperText([System.Management.Automation.Language.Ast]$Node) {
    # The helper's text, in English: each string Language.en.psd1 has an English text for replaced by it.
    $text = $Node.Extent.Text
    if ($Language -ne 'en') { return $text }
    $strings = $Node.FindAll({ param($part) $part -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                                            $part -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true)
    # Outermost first in each place, from the end, so that an offset never moves before it's used.
    $done = -1
    foreach ($string in @($strings | Sort-Object { $_.Extent.StartOffset }, { -$_.Extent.Text.Length } -Descending)) {
        if ($done -ge 0 -and $string.Extent.EndOffset -gt $done) { continue }
        $english = Get-EnglishString $string
        if ($null -eq $english) { continue }
        $start = $string.Extent.StartOffset - $Node.Extent.StartOffset
        $text = $text.Remove($start, $string.Extent.Text.Length).Insert($start, $english)
        $done = $string.Extent.StartOffset
    }
    # What a helper doesn't build as Tr does: the language Repère starts in, and the end of a reading, by pattern.
    $patterns = [ordered]@{
        '-Language fr'                     = '-Language en'
        "'^(Lu en|Échec|Lecture annulée|Inventaire SCCM)'" = "'^(Read in|Reading failed|Failed|Reading canceled|SCCM inventory|Undated SCCM inventory)'"
    }
    foreach ($french in $patterns.Keys) { $text = $text.Replace($french, $patterns[$french]) }
    $text
}

$testFile = Join-Path $repo 'tests\Test-RepereUI.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($testFile, [ref]$null, [ref]$null)
$functions = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Parent -eq $ast.EndBlock }, $false)
$helpers = ($functions | ForEach-Object { Get-HelperText $_ }) -join "`n`n"
# Each name these helpers build or match by pattern must still be there, or the English screenshots would wait in vain.
if ($Language -eq 'en') {
    foreach ($french in '-Language fr', "'^(Lu en|Échec|Lecture annulée|Inventaire SCCM)'") {
        if (-not ($functions.Extent.Text -match [regex]::Escape($french))) { throw "Test-RepereUI.ps1 no longer has $($french): update Get-HelperText." }
    }
}
. ([scriptblock]::Create($helpers))
# The menu helpers know the submenus by name.
foreach ($statement in $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$menuGroups' }) {
    . ([scriptblock]::Create((Get-HelperText $statement)))
}

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
if (-not ('RepereWindows' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class RepereWindows {
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr hWnd);
}
'@
}
$AE = [System.Windows.Automation.AutomationElement]
$Descendants = [System.Windows.Automation.TreeScope]::Descendants
# What Test-RepereUI.ps1's helpers read: the app, its window's name, the pwsh to start it with, where screenshots go.
$script:appScript = Join-Path $repo 'src\Repere - Recherche PC AD par description.ps1'
$script:windowName = "$(T 'Repère') ($(T 'AD fictif'))"
$script:pwsh = (Get-Process -Id $PID).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$script:ScreenshotDirectory = (Resolve-Path $OutDir).Path

# The DHCP servers Start-App adds to the DHCP page: not dhcp-03, which refuses the read.
$script:FakeDhcpServers = @('dhcp-01.demo.local', 'dhcp-02.demo.local', 'dhcp-nord.nord.demo.local')

function Get-NestedWindow {
    # Every window under the main one: a submenu's popup belongs to its menu's. A capture that opens one defines
    # Get-AppWindow as this, for Save-Screenshot to draw them all.
    $isWindow = [System.Windows.Automation.PropertyCondition]::new($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Window)
    @($window.FindAll($Descendants, $isWindow))
}

function Get-Popup { @(Get-AppWindow | Where-Object { $_.Current.ClassName -eq 'Popup' }) }

function Get-DocRect($Element, $Origin, [string]$What) {
    # Where an element is in its window's picture.
    if (-not $Element) { throw "$What isn't there." }
    $box = $Element.Current.BoundingRectangle
    if ($box.IsEmpty) { throw "$What isn't shown: '$($Element.Current.Name)' ($($Element.Current.AutomationId))." }
    [System.Drawing.RectangleF]::new($box.Left - $Origin.Left, $box.Top - $Origin.Top, $box.Width, $box.Height)
}

function Save-DocImage([string]$Name, $Target = $window, [object[]]$Crop = @(), [int]$Pad = 14, [object[]]$Mark = @()) {
    # Save-Screenshot's picture, cropped to what holds the elements $Crop and $Pad pixels around them (whole without
    # any), with the numbered markers $Mark, in order. A marker is a hashtable: Of, the element it's for, and At:
    #   corner  on the element's top left corner (the default), moved by Dx and Dy;
    #   below   under the picture, in a strip added for them, with a line up to the element: for a row of small buttons
    #           that a marker would hide.
    Save-Screenshot $Name $Target
    $path = Join-Path $ScreenshotDirectory "$Name.png"
    $origin = [ReperePrintWindow+RECT]::new()
    [ReperePrintWindow]::GetWindowRect([IntPtr]$Target.Current.NativeWindowHandle, [ref]$origin) | Out-Null
    # From memory: the file is written over.
    $stream = [System.IO.MemoryStream]::new([System.IO.File]::ReadAllBytes($path))
    $full = [System.Drawing.Bitmap]::new($stream)
    $part = [System.Drawing.RectangleF]::new(0, 0, $full.Width, $full.Height)
    if ($Crop.Count) {
        $boxes = @($Crop | ForEach-Object { Get-DocRect $_ $origin "$($Name): an element to crop to" })
        $around = $boxes[0]
        foreach ($box in $boxes) { $around = [System.Drawing.RectangleF]::Union($around, $box) }
        $around.Inflate($Pad, $Pad)
        $part.Intersect($around)
    }
    $part = [System.Drawing.Rectangle]::Round($part)
    $radius = 11
    $strip = if (@($Mark | Where-Object { $_['At'] -eq 'below' }).Count) { 2 * $radius + 16 } else { 0 }
    $image = [System.Drawing.Bitmap]::new($part.Width, $part.Height + $strip)
    $graphics = [System.Drawing.Graphics]::FromImage($image)
    # The strip goes on in the picture's own background.
    if ($strip) { $graphics.Clear($full.GetPixel($part.Left + 2, $part.Bottom - 2)) }
    $graphics.DrawImage($full, [System.Drawing.Rectangle]::new(0, 0, $part.Width, $part.Height), $part, [System.Drawing.GraphicsUnit]::Pixel)
    $graphics.SmoothingMode = 'AntiAlias'
    $graphics.TextRenderingHint = 'AntiAliasGridFit'
    $ink = [System.Drawing.ColorTranslator]::FromHtml('#1B1626')
    $fill = [System.Drawing.SolidBrush]::new([System.Drawing.ColorTranslator]::FromHtml('#FFC83D'))
    $text = [System.Drawing.SolidBrush]::new($ink)
    $line = [System.Drawing.Pen]::new($fill.Color, 1.5)
    $font = [System.Drawing.Font]::new('Segoe UI', 13, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $center = [System.Drawing.StringFormat]::new()
    $center.Alignment = 'Center'
    $center.LineAlignment = 'Center'
    for ($i = 0; $i -lt $Mark.Count; $i++) {
        $box = Get-DocRect $Mark[$i].Of $origin "$($Name): marker $($i + 1)'s element"
        if ($Mark[$i]['At'] -eq 'below') {
            $x = [Math]::Round($box.Left + $box.Width / 2 - $part.Left)
            $y = $image.Height - $radius - 4
            $graphics.DrawLine($line, $x, [float]($box.Bottom - $part.Top + 3), $x, [float]($y - $radius))
        }
        else {
            $x = [Math]::Round($box.Left - $part.Left + [int]$Mark[$i]['Dx'])
            $y = [Math]::Round($box.Top - $part.Top + [int]$Mark[$i]['Dy'])
            # Whole in the picture, even for a control at its edge.
            $x = [Math]::Min([Math]::Max($x, $radius + 2), $image.Width - $radius - 2)
            $y = [Math]::Min([Math]::Max($y, $radius + 2), $image.Height - $radius - 2)
        }
        # A dark ring around it, so that it stands out from a button in the accent too.
        $graphics.FillEllipse($text, $x - $radius - 2, $y - $radius - 2, 2 * $radius + 4, 2 * $radius + 4)
        $graphics.FillEllipse($fill, $x - $radius, $y - $radius, 2 * $radius, 2 * $radius)
        $graphics.DrawString("$($i + 1)", $font, $text, [System.Drawing.RectangleF]::new($x - $radius, $y - $radius + 1, 2 * $radius, 2 * $radius), $center)
    }
    foreach ($used in $graphics, $fill, $text, $line, $font, $center, $full, $stream) { $used.Dispose() }
    $image.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $image.Dispose()
}

function Close-Window($Window) {
    $Window.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    Wait-DialogsClosed
    Start-Sleep -Milliseconds 300
}

function Test-Wanted([string]$Name) { -not $Only -or $Only -contains $Name }

function Invoke-Capture([string[]]$Names) {
    # Starts Repère on the sample data with settings of its own (the dark Repère theme), takes these screenshots and
    # closes it.
    $Names = @($Names | Where-Object { Test-Wanted $_ })
    if (-not $Names) { return }
    $previousAppData = $env:APPDATA
    # Repère shows this folder's path (where a deleted user's record goes): one that names nobody.
    $appDataRoot = Join-Path $env:PUBLIC 'AppData'
    if (Test-Path -LiteralPath $appDataRoot) { throw "$appDataRoot is there already: a capture that was stopped, or another program's. Check it, then delete it." }
    $appData = Join-Path $appDataRoot 'Roaming'
    New-Item -ItemType Directory -Force -Path (Join-Path $appData 'Repere') | Out-Null
    '{"Theme":"Sombre","Scheme":"Repere"}' | Set-Content (Join-Path $appData 'Repere\apparence.json') -Encoding utf8
    $env:APPDATA = $appData
    # The mouse out of the window, or what's under it shows as hovered.
    Add-Type -AssemblyName System.Windows.Forms
    $pointer = [System.Windows.Forms.Cursor]::Position
    $screen = [System.Windows.Forms.Screen]::FromPoint($pointer).Bounds
    [System.Windows.Forms.Cursor]::Position = [System.Drawing.Point]::new($screen.Right - 1, $screen.Bottom - 1)
    $env:REPERE_FAKEAD_LOG = Join-Path ([IO.Path]::GetTempPath()) "repere-capture-$PID.log"
    try {
        # The settings a session starts from, and the language saved too, so that Paramètres shows the pictures' own.
        Set-DhcpAddedSetting
        $settingsFile = Join-Path $appData 'Repere\parametres.json'
        $settings = Get-Content $settingsFile -Raw -Encoding utf8 | ConvertFrom-Json
        $settings | Add-Member -NotePropertyName Language -NotePropertyValue $Language -Force
        $settings | ConvertTo-Json -Depth 5 | Set-Content $settingsFile -Encoding utf8
        Start-App -KeepSettings
        Start-Sleep -Seconds 2
        Select-Domain 'demo.local'
        Invoke-PrefixSearch 'ORD'
        Select-ResultRow 'ORD-01'
        Start-Sleep -Milliseconds 500
        foreach ($name in $Names) {
            & $script:Captures[$name]
            Write-Host $name
        }
    }
    finally {
        Stop-App
        [System.Windows.Forms.Cursor]::Position = $pointer
        $env:APPDATA = $previousAppData
        Remove-Item $env:REPERE_FAKEAD_LOG -ErrorAction SilentlyContinue
        Remove-Item Env:REPERE_FAKEAD_LOG -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $appDataRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Each screenshot, in this order: the computer page's with ORD-01 selected, then Paramètres', Utilisateurs', Groupes'
# and DHCP's. Each leaves the page as the next expects it.
$script:Captures = [ordered]@{
    'apercu'           = { Save-Screenshot 'apercu' }
    'fenetre'          = {
        # The same window, its parts numbered as the guide's legend has them.
        Save-DocImage 'fenetre' -Mark @(
            @{ Of = Find-Control 'tab_computers' }, @{ Of = Find-Control 'act_rdp' }, @{ Of = Find-Control 'domain' }, @{ Of = Find-Control 'search_type' }
            @{ Of = Find-Control 'prefix'; Dx = -38 }, @{ Of = Find-Control 'button' }, @{ Of = Find-Control 'export' }, @{ Of = Find-Control 'filter'; Dx = -36 }
            @{ Of = Find-Control 'data_grid' }, @{ Of = Find-Control 'settings' })
    }
    'barre-ordinateurs' = {
        # The action bar's buttons, numbered below: most have only an icon.
        $buttons = 'act_rdp', 'act_remote_more', 'act_ping', 'act_specs', 'act_toggle', 'act_edit', 'act_move', 'act_groups', 'act_next_name', 'act_bitlocker', 'act_laps', 'act_copy', 'act_remove' |
            ForEach-Object { Find-Control $_ }
        Save-DocImage 'barre-ordinateurs' -Crop $buttons -Pad 8 -Mark @($buttons | ForEach-Object { @{ Of = $_; At = 'below' } })
    }
    'bureau-a-distance' = {
        # The arrow beside Bureau à distance.
        Invoke-Element (Find-Control 'act_remote_more')
        if (-not (Wait-Until { @(Get-OpenMenuItem) } 3 150)) { throw "The remote tools' menu didn't open." }
        Start-Sleep -Milliseconds 600
        Save-DocImage 'bureau-a-distance' -Crop (@(Get-Popup) + (Find-Control 'act_rdp') + (Find-Control 'act_specs'))
        Close-Menu
    }
    'recherches-recentes' = {
        # The searches made before, by the clock in the box.
        Invoke-PrefixSearch 'ORD' 'salle'
        Invoke-PrefixSearch 'SRV'
        Invoke-PrefixSearch 'ORD'
        $null = Get-RecentMenuItem
        Start-Sleep -Milliseconds 600
        Save-DocImage 'recherches-recentes' -Crop (@(Get-Popup) + (Find-Control 'prefix') + (Find-Control 'button'))
        Close-Menu
        Select-ResultRow 'ORD-01'
    }
    'filtre-colonne'   = {
        # The filter of the column Système.
        Open-ColumnFilterList 'OSBuild'
        Start-Sleep -Milliseconds 600
        Save-DocImage 'filtre-colonne' -Crop (@(Get-Popup) + (Find-Control 'export') + (Find-Control 'filter'))
        Close-ColumnFilterList 'cancel'
    }
    'colonnes'         = {
        $null = Open-ColumnMenu
        Start-Sleep -Milliseconds 600
        Save-DocImage 'colonnes' -Crop (@(Get-Popup) + (Find-Control 'export') + (Find-Control 'filter'))
        Close-Menu
    }
    'avancee'          = {
        # Avancée's popup: OUs named Communs, disabled, logged on less than 2 weeks ago. Its criteria are taken
        # back off after, for the next screenshots.
        Open-AdvancedSearch
        Select-AdvancedButton 'scope_name'
        Set-Text 'advanced_ou_name' 'Communs'
        Select-AdvancedButton 'state_disabled'
        Select-AdvancedButton 'logon_less'
        Set-Text 'advanced_logon_number' '2'
        Select-AdvancedButton 'logon_unit1'
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'avancee'
        Invoke-Element (Find-Control 'advanced_reset')
        Close-AdvancedSearch
        Start-Sleep -Milliseconds 300
    }
    'menu'             = {
        # The right-click menu with Outils à distance open.
        $null = Open-ResultMenu
        $null = Open-MenuGroup (T 'Outils à distance')
        function Get-AppWindow { Get-NestedWindow }
        Start-Sleep -Milliseconds 1200
        Save-Screenshot 'menu'
        Close-Menu
    }
    'epingler'         = {
        # Mot de passe LAPS… about to be pinned to Accès rapide.
        $null = Open-ResultMenu
        $laps = @(Open-MenuGroup (T 'Clés et mots de passe')) | Where-Object { $_.Current.AutomationId -eq 'menu_laps' } | Select-Object -First 1
        $laps.SetFocus()
        Send-Key 0x5D
        if (-not (Find-OpenMenuItem 'quick_access_pin')) { throw "The pin menu didn't open." }
        function Get-AppWindow { Get-NestedWindow }
        Start-Sleep -Milliseconds 1000
        Save-DocImage 'epingler' -Crop (Get-Popup) -Pad 20
        Close-Menu
    }
    'proprietes-ordinateur' = {
        $details = Open-ComputerDetail 'ORD-01'
        Start-Sleep -Milliseconds 800
        Save-Screenshot 'proprietes-ordinateur' $details
        Close-UserDetail $details
    }
    'deplacer'         = {
        # ORD-06, from Postes to Kiosques.
        Select-ResultRow 'ORD-06'
        Invoke-Element (Find-Control 'act_move')
        $dialog = Wait-Dialog (T 'Déplacer vers…')
        $null = Wait-Until { -not (Get-DialogPart $dialog 'move_status') } 10 250
        $null = Select-MoveTarget $dialog 'Kiosques'
        Start-Sleep -Milliseconds 400
        Save-Screenshot 'deplacer' $dialog
        Close-Dialog $dialog 'move_cancel'
        Select-ResultRow 'ORD-01'
    }
    'redemarrer'       = {
        Invoke-ResultMenuItem (T 'Redémarrer…')
        $dialog = Wait-Dialog ((T 'Redémarrer {0}') -f 'ORD-01')
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'redemarrer' $dialog
        Close-Dialog $dialog 'restart_cancel'
    }
    'bitlocker'        = {
        # ORD-09's keys: two disks, one with an old key.
        Select-ResultRow 'ORD-09'
        Invoke-ResultMenuItem (T 'Clés BitLocker…')
        $dialog = Wait-Dialog (T 'Clés BitLocker')
        Start-Sleep -Milliseconds 600
        Save-Screenshot 'bitlocker' $dialog
        $dialog.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
        Wait-DialogsClosed
    }
    'laps'             = {
        # The LAPS passwords of ORD-01 (Windows LAPS) and ORD-04 (legacy LAPS).
        Select-ResultRow 'ORD-01'
        Add-ResultRow 'ORD-04'
        Invoke-ResultMenuItem (T 'Mot de passe LAPS…')
        $dialog = Wait-Dialog (T 'Mot de passe LAPS')
        Start-Sleep -Milliseconds 600
        Save-Screenshot 'laps' $dialog
        $dialog.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
        Wait-DialogsClosed
        # ORD-01 alone can't be selected while it's one of two: another row first.
        Select-ResultRow 'ORD-09'
    }
    'prochain-nom'     = {
        # The next ORD-## names, the series offered and the blocks shown.
        $dialog = Open-NextName
        Set-DialogText $dialog 'next_format' 'ORD-##'
        $null = Wait-NextName $dialog 'ORD-13'
        Start-Sleep -Milliseconds 600
        Save-Screenshot 'prochain-nom' $dialog
        Close-Dialog $dialog 'dialog_cancel'
    }
    'caracteristiques' = {
        # ORD-01's Caractéristiques: every section closed to its summary, but Écrans.
        Select-ResultRow 'ORD-01'
        Invoke-Element (Find-Control 'act_specs')
        $specsWindow = Wait-SpecsWindow 'ORD-01'
        Invoke-Element (Get-DialogPart $specsWindow 'spec_collapse_all')
        Start-Sleep -Milliseconds 300
        Invoke-Element (Get-DialogPart $specsWindow 'toggle_Monitor')
        Start-Sleep -Milliseconds 800
        Save-Screenshot 'caracteristiques' $specsWindow
        Close-SpecsWindow $specsWindow
    }
    'prendre-la-main'  = {
        Select-ResultRow 'ORD-01'
        Invoke-ResultMenuItem (T 'Prendre la main…')
        $dialog = Wait-Dialog (T 'Prendre la main')
        Start-Sleep -Milliseconds 600
        Save-Screenshot 'prendre-la-main' $dialog
        Close-Dialog $dialog 'dialog_cancel'
    }
    'utilisateurs-connectes' = {
        # Utilisateurs connectés… on four computers: two with sessions, one with nobody, one that refuses.
        Select-ResultRow 'ORD-01'
        foreach ($name in 'ORD-04', 'ORD-06', 'ORD-08') { Add-ResultRow $name }
        Invoke-ResultMenuItem (T 'Utilisateurs connectés…')
        $dialog = Wait-Dialog (T 'Utilisateurs connectés')
        if (-not (Wait-Until { (Get-DialogText $dialog) -notlike "*$(T 'en attente de sa réponse…')*" } 15 250)) { throw "The computers didn't all answer." }
        Start-Sleep -Milliseconds 600
        Save-Screenshot 'utilisateurs-connectes' $dialog
        Close-Dialog $dialog 'dialog_cancel'
        # ORD-01 alone can't be selected while it's one of several: another row first.
        Select-ResultRow 'ORD-09'
        Select-ResultRow 'ORD-01'
    }
    'apparence'        = {
        # Paramètres › Apparence: the mode and the list of themes.
        $null = Find-PopupControl 'theme_list' 'settings'
        $settings = Wait-Dialog (T 'Paramètres')
        Start-Sleep -Milliseconds 800
        Save-Screenshot 'apparence' $settings
        $settings.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
        Start-Sleep -Milliseconds 500
    }
    'editeur-theme'    = {
        Open-Editor 'create_theme'
        $settings = Wait-Dialog (T 'Paramètres')
        Start-Sleep -Milliseconds 800
        Save-Screenshot 'editeur-theme' $settings
        Invoke-PopupControl 'editor_cancel'
        Close-Window $settings
    }
    'couleurs-theme'   = {
        # Personnaliser les couleurs, once the tab Ordinateurs was clicked: the colors of that part.
        Open-Editor 'create_theme'
        Open-ColorPanel
        Invoke-Element (Find-Control 'tab_computers')
        Start-Sleep -Milliseconds 800
        Save-Screenshot 'couleurs-theme' (Wait-Dialog (T 'Couleurs du thème'))
        Invoke-Element (Wait-ShownPopupControl 'color_cancel')
        if (-not (Wait-ShownPopupControl 'editor_cancel')) { throw "Annuler didn't go back to the editor." }
        Invoke-PopupControl 'editor_cancel'
        Close-Window (Wait-Dialog (T 'Paramètres'))
    }
    'mots-de-passe'    = {
        $settings = Open-SettingsSection 'passwords'
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'mots-de-passe' $settings
        Close-Window $settings
    }
    'utilisateurs'     = {
        # The Bertrand of both domains, Julie selected.
        Show-UserPage
        Start-Sleep -Milliseconds 400
        $null = Invoke-UserSearch (T 'Tous les domaines') (T 'Nom, identifiant ou courriel') 'bert'
        Select-UserRow 'Julie Bertrand'
        Start-Sleep -Milliseconds 400
        Save-Screenshot 'utilisateurs'
    }
    'barre-utilisateurs' = {
        # The action bar, numbered below, with Julie Bertrand and Jean Bertrand selected: the comparison takes two.
        Show-UserPage
        $null = Invoke-UserSearch 'demo.local' (T 'Nom, identifiant ou courriel') 'bert'
        Select-UserRow 'Julie Bertrand'
        Select-UserRow 'Jean Bertrand' -Add
        Start-Sleep -Milliseconds 400
        $buttons = 'user_details', 'user_unlock', 'user_reset', 'user_toggle', 'user_compare', 'user_groups_add', 'user_groups_remove', 'user_copy', 'user_remove' | ForEach-Object { Find-Control $_ }
        Save-DocImage 'barre-utilisateurs' -Crop $buttons -Pad 8 -Mark @($buttons | ForEach-Object { @{ Of = $_; At = 'below' } })
    }
    'comparer'         = {
        # Julie Bertrand's groups beside Jean Bertrand's.
        Show-UserPage
        $null = Invoke-UserSearch 'demo.local' (T 'Nom, identifiant ou courriel') 'bert'
        Select-UserRow 'Julie Bertrand'
        Select-UserRow 'Jean Bertrand' -Add
        Invoke-Element (Find-Control 'user_compare')
        $compare = Wait-Dialog ((T 'Groupes de {0} et de {1}') -f 'Julie Bertrand', 'Jean Bertrand')
        Start-Sleep -Milliseconds 800
        Save-Screenshot 'comparer' $compare
        Close-Window $compare
    }
    'supprimer-utilisateur' = {
        # The confirmation for Julie Bertrand, who has a mailbox and is synced with Entra ID. Canceled.
        Show-UserPage
        $null = Invoke-UserSearch 'demo.local' (T 'Nom, identifiant ou courriel') 'jbertrand'
        Select-UserRow 'Julie Bertrand'
        Invoke-Element (Find-Control 'user_remove')
        $dialog = Wait-Dialog (T "Supprimer de l'AD")
        Start-Sleep -Milliseconds 600
        Save-Screenshot 'supprimer-utilisateur' $dialog
        Close-Dialog $dialog 'dialog_cancel'
    }
    'reinitialiser'    = {
        # Luc Lefebvre's new password, a generated one.
        Show-UserPage
        $null = Invoke-UserSearch 'demo.local' (T 'Nom, identifiant ou courriel') 'lefebvre'
        Select-UserRow 'Luc Lefebvre'
        Invoke-Element (Find-Control 'user_reset')
        $dialog = Wait-Dialog (T 'Nouveau mot de passe')
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'reinitialiser' $dialog
        Close-Dialog $dialog 'dialog_cancel'
    }
    'proprietes'       = {
        # Marc Durand's Propriétés: a locked account.
        Show-UserPage
        $details = Open-UserDetail (T 'Nom, identifiant ou courriel') 'durand' 'Marc Durand'
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'proprietes' $details
        Close-UserDetail $details
    }
    'page-groupes'     = {
        Show-GroupPage
        $null = Invoke-GroupSearch 'demo.local' (T 'Nom contient') 'GG'
        Select-GroupRow 'GG-Accueil'
        Start-Sleep -Milliseconds 400
        Save-Screenshot 'page-groupes'
    }
    'groupes'          = {
        # GG-Accueil's Propriétés: its members, the group it's in, who manages it.
        Show-GroupPage
        $details = Open-GroupDetail (T 'Nom contient') 'accueil' 'GG-Accueil'
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'groupes' $details
        Close-UserDetail $details
    }
    'dhcp-carte'       = {
        # The Réseau (DHCP) card alone, in ORD-01's Propriétés once its lease is read: the cards above Connexion are folded
        # so that it shows whole.
        Invoke-Element (Find-Control 'tab_computers')
        $details = Open-ComputerDetail 'ORD-01'
        Invoke-Element (Get-DialogPart $details 'computer_detail_dhcp_read')
        $null = Wait-Until { [string](Get-DialogPart $details 'computer_detail_dhcp_ip').Current.Name } 15 200
        foreach ($section in 'ordinateur', 'gestion', 'systeme') { Invoke-Element (Get-DialogPart $details "user_section_$section") }
        Start-Sleep -Milliseconds 800
        Save-DocImage 'dhcp-carte' $details -Pad 8 -Crop @((Get-DialogPart $details 'user_section_reseau'), (Get-DialogPart $details 'computer_detail_dhcp_open'), (Get-DialogPart $details 'computer_detail_dhcp_reservation'))
        # Repère keeps what's folded for the next window: unfolded again for the other captures.
        Invoke-Element (Get-DialogPart $details 'computer_detail_expand_all')
        Close-UserDetail $details
    }
    'dhcp'             = {
        # The DHCP page: the scope Postes, its leases, ORD-01's selected, its parts numbered.
        Invoke-Element (Find-Control 'tab_dhcp')
        $null = Wait-Until { Find-DhcpRailItem 'Nord – Postes' 'Button' } 20 200
        Select-DhcpScopeButton 'Postes'
        $null = Wait-Until { (Find-Control 'dhcp_count').Current.Name -match ' · Postes · ' } 15 200
        Select-DhcpRow 'ORD-01'
        Start-Sleep -Milliseconds 400
        Save-DocImage 'dhcp' -Mark @(
            @{ Of = Find-Control 'dhcp_query'; Dx = -38 }, @{ Of = Find-Control 'dhcp_servers' }, @{ Of = Find-DhcpRailItem 'DHCP-01 ⇄ DHCP-02' 'Button' }
            @{ Of = Find-DhcpRailItem 'Postes' 'Button' }, @{ Of = Find-Control 'dhcp_refresh' }, @{ Of = Find-Control 'dhcp_refresh_scope' }
            @{ Of = Find-Control 'dhcp_open' }, @{ Of = Find-Control 'dhcp_mode_leases' }, @{ Of = Find-Control 'dhcp_filter'; Dx = -36 })
    }
    'dhcp-adresses'    = {
        # Adresses: the map of Postes, its first free address chosen.
        if (-not (Find-ShownControl 'dhcp_query')) { Invoke-Element (Find-Control 'tab_dhcp') }
        $null = Wait-Until { Find-DhcpRailItem 'Nord – Postes' 'Button' } 20 200
        Select-DhcpScopeButton 'Postes'
        Select-DhcpMode 'addresses'
        if (-not (Wait-Until { Find-ShownControl 'dhcp_map_cells' } 15 200)) { throw "The map of Postes didn't show." }
        Invoke-Element (Find-Control 'dhcp_map_free')
        # The line starts with the address in both languages.
        if ((Wait-DhcpMapText '^10\.0\.1\.10\s?:') -notmatch '^10\.0\.1\.10\s?:') { throw "The first free address wasn't chosen." }
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'dhcp-adresses'
        # Baux again, as the next captures have it.
        Select-DhcpMode 'leases'
    }
    'dhcp-adresse'     = {
        # 10.0.1.14 searched on the left: the answer above its scope, its row selected. Down to the row after it.
        if (-not (Find-ShownControl 'dhcp_query')) { Invoke-Element (Find-Control 'tab_dhcp') }
        $null = Wait-Until { Find-DhcpRailItem 'Nord – Postes' 'Button' } 20 200
        Set-Text 'dhcp_query' '10.0.1.14'
        (Find-Control 'dhcp_query').SetFocus()
        Send-Key 0x0D
        $answer = Wait-Until { $title = Find-ShownControl 'dhcp_answer_title'; if ($title -and $title.Current.Name -match 'ORD-04') { $title } } 15 200
        if (-not $answer) { throw "The address wasn't answered." }
        Select-DhcpRow 'ORD-04'
        Start-Sleep -Milliseconds 600
        $isRow = [System.Windows.Automation.PropertyCondition]::new($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::DataItem)
        $rows = @((Find-Control 'dhcp_grid').FindAll($Descendants, $isRow))
        $row = @($rows | Where-Object { $_.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected })[0]
        Save-DocImage 'dhcp-adresse' -Pad 18 -Crop @((Find-Control 'dhcp_query'), (Find-Control 'dhcp_servers'), $answer, (Find-Control 'dhcp_answer_close'), $rows[[array]::IndexOf($rows, $row) + 1]) -Mark @(
            @{ Of = Find-Control 'dhcp_query'; Dx = -38 }, @{ Of = $answer; Dx = -14; Dy = -8 }, @{ Of = $row }, @{ Of = Find-Control 'dhcp_answer_close'; Dx = -12; Dy = 11 })
        Set-Text 'dhcp_query' ''
        Start-Sleep -Milliseconds 500
    }
    'dhcp-serveurs'    = {
        if (-not (Find-ShownControl 'dhcp_servers')) { Invoke-Element (Find-Control 'tab_dhcp') }
        $null = Wait-Until { Find-DhcpRailItem 'Nord – Postes' 'Button' } 20 200
        Invoke-Element (Find-ShownControl 'dhcp_servers')
        $dialog = Wait-Dialog (T 'Serveurs DHCP')
        Start-Sleep -Milliseconds 500
        Save-Screenshot 'dhcp-serveurs' $dialog
        Close-Dialog $dialog 'dialog_cancel'
    }
}
$unknown = @($Only | Where-Object { $_ -and -not $script:Captures.Contains($_) })
if ($unknown) { throw "Unknown screenshot: $($unknown -join ', '). Known: $($script:Captures.Keys -join ', ')." }

$script:app = $null
$script:window = $null
Invoke-Capture @($script:Captures.Keys)

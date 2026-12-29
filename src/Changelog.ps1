# Nouveautés: what this version brought, as the headlines of its CHANGELOG.md entry (in the zip, beside src), in a
# window of its own, with the entry's pictures (src\changelog), the first time a newer Repère starts (#9). « Voir le
# détail » opens the version's release on GitHub, which is that whole entry. Paramètres' « Nouveautés » opens it
# whenever.

$script:ChangelogPath = Join-Path (Split-Path $PSScriptRoot) 'CHANGELOG.md'
# In English, from 0.15.1 on: the same versions, sections and points (tests\Unit\Changelog.Tests.ps1 counts them).
$script:ChangelogEnglishPath = Join-Path (Split-Path $PSScriptRoot) 'CHANGELOG.en.md'
$script:ChangelogSettingPath = Get-SettingPath 'parametres.json'
$script:ChangelogReleaseUrl = 'https://github.com/reperedev/Repere/releases/tag/v{0}'
# In English: the release's notes are in French only.
$script:ChangelogEnglishUrl = 'https://github.com/reperedev/Repere/blob/v{0}/CHANGELOG.en.md'
# ChangelogJump: a section chosen is scrolling, which leaves it chosen. ChangelogSync: the scroll is choosing the
# section read, which doesn't scroll.
$script:ChangelogWindow = $null
$script:ChangelogScroll = $null
$script:ChangelogNav = $null
$script:ChangelogSections = [System.Collections.Generic.List[object]]::new()
$script:ChangelogJump = $false
$script:ChangelogSync = $false
# A section's icon: its area's in the main window.
$script:ChangelogAreaIcons = [ordered]@{ '^(Ordinateurs|Computers)$' = 'monitor'; '^(Utilisateurs|Users)$' = 'user'; '^(Groupes|Groups)$' = 'users'; '^DHCP$' = 'network'; '^(Param.tres|Settings)$' = 'settings' }

$script:ChangelogXaml = @'
<DockPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
           Background="{DynamicResource R.Bg}" TextElement.Foreground="{DynamicResource R.Text}">
  <Border x:Name="title_bar" DockPanel.Dock="Top" Background="{DynamicResource R.Chrome}" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,0,0,1" Padding="16,12,0,12">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <DockPanel VerticalAlignment="Center">
        <Border DockPanel.Dock="Left" Width="38" Height="38" CornerRadius="8" Background="{DynamicResource R.Selection}" TextElement.Foreground="{DynamicResource R.AccentText}">
          <Grid HorizontalAlignment="Center" VerticalAlignment="Center">{{icon:info:20}}</Grid>
        </Border>
        <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
          <TextBlock FontSize="17" FontWeight="{DynamicResource R.FontWeightTitle}" TextTrimming="CharacterEllipsis" Text="Nouveautés"/>
          <TextBlock x:Name="changelog_subtitle" Style="{StaticResource Txt.Muted}" FontSize="12" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
        </StackPanel>
      </DockPanel>
      <StackPanel x:Name="caption_buttons" Grid.Column="1" Orientation="Horizontal" Margin="12,-12,0,-12"/>
    </Grid>
  </Border>
  <Border DockPanel.Dock="Bottom" Background="{DynamicResource R.Chrome}" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,1,0,0" Padding="16,12">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <TextBlock VerticalAlignment="Center" Margin="0,0,14,0"><Hyperlink x:Name="changelog_detail" AutomationProperties.AutomationId="changelog_detail">Voir le détail</Hyperlink></TextBlock>
      <Button x:Name="dialog_cancel" Grid.Column="2" Style="{StaticResource Btn.Primary}" MinWidth="90" IsDefault="True" IsCancel="True" Content="Fermer"/>
    </Grid>
  </Border>
  <!-- The column of sections shows with 2 of them or more (Add-ChangelogNav). -->
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
    <Border x:Name="changelog_nav_column" Width="210" Visibility="Collapsed" Background="{DynamicResource R.Chrome}" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,0,1,0" Padding="10,12">
      <ListBox x:Name="changelog_nav" Background="Transparent" BorderThickness="0" AutomationProperties.Name="Sections" ItemContainerStyle="{StaticResource Nav.Item}"
               ScrollViewer.HorizontalScrollBarVisibility="Disabled"/>
    </Border>
    <ScrollViewer x:Name="changelog_scroll" Grid.Column="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
      <StackPanel x:Name="changelog_body" Margin="20,16,20,8"/>
    </ScrollViewer>
  </Grid>
</DockPanel>
'@

function Read-ChangelogEntry([string]$Path) {
    # The versions the file describes, newest first. Not « À venir », which isn't out yet. None when the file can't be
    # read (a copy of src without it).
    $lines = try { [System.IO.File]::ReadAllLines($Path) } catch { @() }
    $entry = $null
    foreach ($line in $lines) {
        if ($line -match '^## ') {
            $entry = $null
            if ($line -match '^## (\d+\.\d+\.\d+)\b') {
                $entry = [pscustomobject]@{ Version = [version]$Matches[1]; Heading = $line.Substring(3).Trim(); Lines = [System.Collections.Generic.List[string]]::new() }
                $entry
            }
        }
        elseif ($entry) { $entry.Lines.Add($line) }
    }
}

function Get-ChangelogEntry([string]$Path, [string]$Version) {
    # $null when it has none (a build between releases). Read whole first: Read-ChangelogEntry gives an entry at its
    # heading, and fills its Lines after.
    @(Read-ChangelogEntry $Path) | Where-Object Version -EQ ([version]$Version) | Select-Object -First 1
}

function Get-ShownChangelogEntry([string]$Version) {
    # In this run's language; CHANGELOG.md's when CHANGELOG.en.md has none (an older version, a file left out), which
    # InEnglish says.
    $english = if ($script:UILanguage -eq 'en') { Get-ChangelogEntry $script:ChangelogEnglishPath $Version }
    $entry = if ($english) { $english } else { Get-ChangelogEntry $script:ChangelogPath $Version }
    if ($entry) { $entry | Add-Member InEnglish ([bool]$english) -PassThru -Force }
}

function Get-ChangelogSeen($Saved) {
    # $null without one, or with one that doesn't read as x.y.z (edited by hand, too big for a version).
    $seen = $null
    if ($Saved -and "$($Saved.SeenVersion)" -match '^\d+\.\d+\.\d+$' -and [version]::TryParse($Saved.SeenVersion, [ref]$seen)) { return $seen }
    $null
}

function Test-ChangelogStart($Saved, [bool]$HadSettings, [string]$Current) {
    # The first start of a version newer than the one seen ($Saved), or of this one after a Repère that saved none
    # (0.15.0 and earlier). Not a new install (no $HadSettings).
    $seen = Get-ChangelogSeen $Saved
    if ($seen) { return $seen -lt [version]$Current }
    $HadSettings
}

# The first comma after these doesn't end a headline: what comes before it only sets the scene (« Après une action
# réussie sur plusieurs utilisateurs, la notification… »).
$script:ChangelogSceneWord = '^(Apr\u00e8s|Avant|Quand|Lorsque|Si|D\u00e8s|Depuis|Pendant|Sans|Avec|Dans|Pour|Hors|Au|Aux|En|Sur|Sous|After|Before|When|If|Once|Since|During|Without|With|In|For|Outside|On|At)\b'

function Get-ChangelogWordCount([string]$Text) { @(($Text -replace '\*\*|`') -split '\s+' | Where-Object { $_ }).Count }

function Test-ChangelogLabel([string]$Head) {
    # Whether $Head only names what the point is about, so a « : » after it doesn't end the headline: a name in bold of
    # 3 words at most, names in bold one after the other, or 2 words at most. In French or in English.
    $bolds = [regex]::Matches($Head, '\*\*[^*]+\*\*').Count
    $rest = $Head -replace '\*\*[^*]+\*\*'
    if ($bolds -ge 2) { return $rest -match '^(\s*(,|et|and)\s*)*$' }
    if ($bolds -eq 1) { return -not $rest.Trim() -and (Get-ChangelogWordCount $Head) -le 3 }
    (Get-ChangelogWordCount $Head) -le 2
}

function Get-ChangelogHeadline([string]$Text) {
    # The sentence in bold that starts the point (6 words or more), else its first sentence, up to « . », « : » or « ;
    # », or a comma once it has 8 words; never inside bold, « », " ", ( ) or `code`. A « : » past a name that starts it
    # (Test-ChangelogLabel) doesn't end it: « **Propriétés** : au-delà de 10 groupes… ». Without its asides in ( ),
    # unless they're all it says of its name (« **Utilisateurs connectés…** (clic droit) »).
    if ($Text -match '^\*\*([^*]+)\*\*' -and @($Matches[1].Trim() -split '\s+').Count -ge 6) { return $Matches[0] }
    $quote = 0
    $straight = $false
    $paren = 0
    $code = $false
    $bold = $false
    # Where each aside starts and ends: ( ) outside bold, « » and code.
    $asides = [System.Collections.Generic.List[int[]]]::new()
    $aside = -1
    $commas = 0
    $cut = $Text.Length
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $char = $Text[$i]
        $next = if ($i + 1 -lt $Text.Length) { $Text[$i + 1] } else { '' }
        if ($char -eq '`') { $code = -not $code; continue }
        if ($code) { continue }
        if ($char -eq '*' -and $next -eq '*') { $bold = -not $bold; $i++; continue }
        if ($char -eq [char]0xAB) { $quote++; continue }  # «
        if ($char -eq [char]0xBB) { $quote--; continue }  # »
        if ($char -eq '"') { if ($straight) { $quote-- } else { $quote++ }; $straight = -not $straight; continue }
        if ($char -eq '(') {
            if ($paren -eq 0 -and -not $bold -and $quote -le 0) { $aside = $i }
            $paren++
            continue
        }
        if ($char -eq ')' -and $paren -gt 0) {
            $paren--
            if ($paren -eq 0 -and $aside -ge 0) { $asides.Add(@($aside, $i)); $aside = -1 }
            continue
        }
        if ($bold -or $quote -gt 0 -or $paren -gt 0 -or $next -ne ' ') { continue }
        $end = $char -in '.', ':', ';'
        if (-not $end -and $char -ne ',') { continue }
        $head = Remove-ChangelogAside $Text.Substring(0, $i).TrimEnd() $asides
        if ($end -and -not ($char -eq ':' -and (Test-ChangelogLabel $head))) { $cut = $i; break }
        if ($end) { continue }
        $commas++
        if ((Get-ChangelogWordCount $head) -ge 8 -and ($commas -gt 1 -or ($head -replace '\*\*') -notmatch $script:ChangelogSceneWord)) { $cut = $i; break }
    }
    $head = $Text.Substring(0, $cut).Trim()
    $short = Remove-ChangelogAside $head $asides
    if (Test-ChangelogLabel $short.TrimEnd('.', ':', ' ')) { $short = $head }
    # A name and its « : » alone, its list below (« **Caractéristiques** : »): the name.
    $short.TrimEnd('.', ':', ';', ' ')
}

function Remove-ChangelogAside([string]$Head, $Asides) {
    # $Asides: where each starts and ends.
    $whole = @($Asides | Where-Object { $_[1] -lt $Head.Length })
    if (-not $whole) { return $Head }
    $text = [System.Text.StringBuilder]::new()
    $from = 0
    foreach ($aside in $whole) {
        $before = $Head.Substring($from, $aside[0] - $from)
        # English's colon or semicolon, right after the aside, then follows the word before it.
        if ($aside[1] + 1 -lt $Head.Length -and $Head[$aside[1] + 1] -in ':', ';') { $before = $before.TrimEnd() }
        $null = $text.Append($before)
        $from = $aside[1] + 1
    }
    $null = $text.Append($Head, $from, $Head.Length - $from)
    ($text.ToString() -replace '  +', ' ' -replace ' ([,.])', '$1').Trim()
}

function Get-ChangelogSummary($Entry) {
    # Each section (###) with its Items, in the order they're written: a subtitle (####), a picture, a point's
    # headline. Not the sub-points nor the paragraphs, but a point that's only a name and « : » has its first
    # sub-point's headline after it. Pictures have a line each: only those of src/changelog,
    # ![what it shows](src/changelog/name.png). Headlines and Images are the section's, whatever their subtitle.
    $sections = [System.Collections.Generic.List[object]]::new()
    $named = $null
    $colon = ' :'
    foreach ($line in $Entry.Lines) {
        if ($line -match '^###\s+(.+)$') {
            $sections.Add([pscustomobject]@{ Name = $Matches[1].Trim(); Items = [System.Collections.Generic.List[object]]::new() })
            $named = $null
        }
        elseif ($line -match '^####\s+(.+)$') {
            if ($sections.Count) { $sections[-1].Items.Add([pscustomobject]@{ Kind = 'Subtitle'; Value = $Matches[1].Trim() }) }
            $named = $null
        }
        elseif ($line -match '^[-*]\s+(.+)$') {
            $text = $Matches[1]
            if (-not $sections.Count) { $sections.Add([pscustomobject]@{ Name = ''; Items = [System.Collections.Generic.List[object]]::new() }) }
            $point = [pscustomobject]@{ Kind = 'Headline'; Value = Get-ChangelogHeadline $text }
            $sections[-1].Items.Add($point)
            $named = if ($text -match '(\s?:)\s*$' -and (Test-ChangelogLabel $point.Value)) { $point }
            # « : » as it's written: with a space before it in French, without in English.
            if ($named) { $colon = $Matches[1] }
        }
        elseif ($named -and $line -match '^\s+[-*]\s+(.+)$') {
            $named.Value = "$($named.Value)$colon $(Get-ChangelogHeadline $Matches[1])"
            $named = $null
        }
        elseif ($sections.Count -and $line -match '^!\[([^\]]+)\]\((src/changelog/[\w.-]+\.png)\)\s*$') {
            $sections[-1].Items.Add([pscustomobject]@{ Kind = 'Image'; Value = [pscustomobject]@{ Shows = $Matches[1]; Path = $Matches[2] } })
        }
    }
    foreach ($section in $sections) {
        [pscustomobject]@{
            Name      = $section.Name
            Items     = $section.Items
            Headlines = @($section.Items | Where-Object Kind -EQ 'Headline' | ForEach-Object Value)
            Images    = @($section.Items | Where-Object Kind -EQ 'Image' | ForEach-Object Value)
        }
    }
}

function Get-ChangelogArea([string]$Name) {
    # The parts of a name such as « Ordinateurs, Utilisateurs et Groupes », each with its area's Icon, $null when it
    # isn't one.
    foreach ($part in @(($Name -replace '\*\*|`') -split ',\s*|\s+(?:et|and)\s+' | Where-Object { $_ })) {
        $icon = $null
        foreach ($area in $script:ChangelogAreaIcons.Keys) { if ($part -match $area) { $icon = $script:ChangelogAreaIcons[$area]; break } }
        [pscustomobject]@{ Part = $part; Icon = $icon }
    }
}

function Get-ChangelogSectionName([string]$Name) {
    # « Général » for one about 3 areas or more, whose long name would wrap in the column.
    $parts = @(Get-ChangelogArea $Name)
    if ($parts.Count -ge 3 -and -not ($parts | Where-Object { -not $_.Icon })) { return Tr 'Général' }
    $Name
}

function ConvertFrom-ChangelogInline([string]$Text, [bool]$Bold = $false) {
    # A line's Markdown as parts. Bold can hold code: « **Un `parametres.json` illisible** ».
    foreach ($part in [regex]::Split($Text, '(\*\*.+?\*\*|`[^`]+`|\*[^*\s][^*]*\*)')) {
        if (-not $part) { continue }
        if (-not $Bold -and $part.Length -gt 4 -and $part.StartsWith('**') -and $part.EndsWith('**')) {
            ConvertFrom-ChangelogInline $part.Substring(2, $part.Length - 4) $true
            continue
        }
        $kind = 'Plain'
        if ($part.Length -gt 2 -and $part.StartsWith('`') -and $part.EndsWith('`')) { $kind = 'Code' }
        elseif ($part.Length -gt 2 -and $part.StartsWith('*') -and $part.EndsWith('*')) { $kind = 'Italic' }
        [pscustomobject]@{ Kind = $kind; Bold = $Bold; Text = $(if ($kind -eq 'Plain') { $part } else { $part.Substring(1, $part.Length - 2) }) }
    }
}

function New-ChangelogText([string]$Text) {
    $block = [System.Windows.Controls.TextBlock]::new()
    $block.TextWrapping = 'Wrap'
    foreach ($part in ConvertFrom-ChangelogInline $Text) {
        $run = [System.Windows.Documents.Run]::new($part.Text)
        if ($part.Bold) { $run.SetResourceReference([System.Windows.Documents.TextElement]::FontWeightProperty, 'R.FontWeightStrong') }
        if ($part.Kind -eq 'Italic') { $run.FontStyle = 'Italic' }
        if ($part.Kind -eq 'Code') { $run.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas') }
        $block.Inlines.Add($run)
    }
    $block
}

function New-ChangelogRow([string]$Headline) {
    # The bullet is a shape: Narrator doesn't read it.
    $row = [System.Windows.Controls.DockPanel]::new()
    $row.Margin = [System.Windows.Thickness]::new(0, 6, 0, 0)
    $bullet = [System.Windows.Shapes.Ellipse]::new()
    $bullet.Width = 5
    $bullet.Height = 5
    $bullet.VerticalAlignment = 'Top'
    $bullet.Margin = [System.Windows.Thickness]::new(2, 7, 9, 0)
    $bullet.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, 'R.AccentText')
    [System.Windows.Controls.DockPanel]::SetDock($bullet, 'Left')
    $null = $row.Children.Add($bullet)
    $null = $row.Children.Add((New-ChangelogText $Headline))
    $row
}

function New-ChangelogImage($Image) {
    # Drawn at twice its size, to stay sharp on a scaled screen. $null when it can't be read: the points say it all.
    try {
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path (Split-Path $script:ChangelogPath) $Image.Path))
        $source = [System.Windows.Media.Imaging.BitmapImage]::new()
        $source.BeginInit()
        $source.CacheOption = 'OnLoad'
        $source.StreamSource = [System.IO.MemoryStream]::new($bytes)
        $source.EndInit()
        $source.Freeze()
    }
    catch { return $null }
    $picture = [System.Windows.Controls.Image]@{ Source = $source; MaxWidth = $source.PixelWidth / 2; HorizontalAlignment = 'Left'; Margin = [System.Windows.Thickness]::new(0, 8, 0, 6) }
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($picture, 'HighQuality')
    [System.Windows.Automation.AutomationProperties]::SetName($picture, $Image.Shows)
    $picture
}

function Get-ChangelogIcon([string]$Name) {
    # Its area's, layers for several areas, the first area's when it names other things too (« Fenêtre et Paramètres »);
    # else one for what it's about.
    $parts = @(Get-ChangelogArea $Name)
    $known = @($parts | ForEach-Object Icon | Where-Object { $_ })
    if ($known.Count -gt 1 -and $known.Count -eq $parts.Count) { return 'layers' }
    if ($known) { return $known[0] }
    if ($Name -match 'curit') { return 'lock' }
    if ($Name -match '^(Correction|Fix)') { return 'check' }
    if ($Name -match 'contr.leurs|controllers') { return 'server' }
    if ($Name -match '^Documentation$') { return 'file' }
    'list'
}

function New-ChangelogIcon([string]$Name, [int]$Size = 16) {
    [System.Windows.Markup.XamlReader]::Parse(((Get-IconXaml $Name $Size) -replace '^<Viewbox', '<Viewbox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"'))
}

function New-ChangelogSubtitle([string]$Name) {
    $subtitle = New-ChangelogText (Get-ChangelogSectionName $Name)
    $subtitle.Margin = [System.Windows.Thickness]::new(0, 10, 0, 2)
    $subtitle.SetResourceReference([System.Windows.Controls.TextBlock]::FontWeightProperty, 'R.FontWeightStrong')
    $subtitle.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.AccentText')
    $subtitle
}

function New-ChangelogBody($Summary) {
    # Each block's Tag is its section.
    $panel = [System.Windows.Controls.StackPanel]::new()
    $index = 0
    foreach ($section in $Summary) {
        $block = [System.Windows.Controls.Border]::new()
        $block.Tag = $section
        if ($index) {
            $block.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'R.Border')
            $block.BorderThickness = [System.Windows.Thickness]::new(0, 1, 0, 0)
            $block.Padding = [System.Windows.Thickness]::new(0, 14, 0, 14)
        }
        else { $block.Padding = [System.Windows.Thickness]::new(0, 0, 0, 14) }
        $stack = [System.Windows.Controls.StackPanel]::new()
        $block.Child = $stack
        if ($section.Name) {
            $head = [System.Windows.Controls.DockPanel]::new()
            $head.Margin = [System.Windows.Thickness]::new(0, 0, 0, 2)
            $icon = New-ChangelogIcon (Get-ChangelogIcon $section.Name)
            $icon.VerticalAlignment = 'Top'
            $icon.Margin = [System.Windows.Thickness]::new(0, 2, 8, 0)
            $icon.SetResourceReference([System.Windows.Documents.TextElement]::ForegroundProperty, 'R.AccentText')
            [System.Windows.Controls.DockPanel]::SetDock($icon, 'Left')
            $null = $head.Children.Add($icon)
            $name = New-ChangelogText (Get-ChangelogSectionName $section.Name)
            $name.FontSize = 14
            $name.SetResourceReference([System.Windows.Controls.TextBlock]::FontWeightProperty, 'R.FontWeightStrong')
            $null = $head.Children.Add($name)
            $null = $stack.Children.Add($head)
        }
        foreach ($item in $section.Items) {
            $part = switch ($item.Kind) {
                'Subtitle' { New-ChangelogSubtitle $item.Value }
                'Image' { New-ChangelogImage $item.Value }
                default { New-ChangelogRow $item.Value }
            }
            if ($part) { $null = $stack.Children.Add($part) }
        }
        $null = $panel.Children.Add($block)
        $index++
    }
    $panel
}

function Add-ChangelogNav($Root, $Body) {
    # With 2 named sections or more. Returns whether it's shown.
    $script:ChangelogSections = [System.Collections.Generic.List[object]]::new()
    $script:ChangelogNav = $Root.FindName('changelog_nav')
    $blocks = @($Body.Children | Where-Object { $_.Tag.Name })
    if ($blocks.Count -lt 2) { return $false }
    $Root.FindName('changelog_nav_column').Visibility = 'Visible'
    foreach ($block in $blocks) {
        $name = (Get-ChangelogSectionName $block.Tag.Name) -replace '\*\*|`'
        $count = $block.Tag.Headlines.Count
        $item = [System.Windows.Controls.ListBoxItem]::new()
        $item.Padding = [System.Windows.Thickness]::new(10, 7, 10, 7)
        $row = [System.Windows.Controls.DockPanel]::new()
        $icon = New-ChangelogIcon (Get-ChangelogIcon $block.Tag.Name)
        $icon.VerticalAlignment = 'Top'
        $icon.Margin = [System.Windows.Thickness]::new(0, 1, 10, 0)
        [System.Windows.Controls.DockPanel]::SetDock($icon, 'Left')
        $null = $row.Children.Add($icon)
        $number = [System.Windows.Controls.TextBlock]@{ Text = "$count"; Margin = [System.Windows.Thickness]::new(8, 0, 0, 0); VerticalAlignment = 'Top' }
        $number.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'R.Muted')
        [System.Windows.Controls.DockPanel]::SetDock($number, 'Right')
        $null = $row.Children.Add($number)
        $text = [System.Windows.Controls.TextBlock]@{ Text = $name; TextWrapping = 'Wrap' }
        $text.SetResourceReference([System.Windows.Controls.TextBlock]::FontWeightProperty, 'R.FontWeightStrong')
        $null = $row.Children.Add($text)
        $item.Content = $row
        [System.Windows.Automation.AutomationProperties]::SetAutomationId($item, "changelog_nav_$($script:ChangelogSections.Count)")
        [System.Windows.Automation.AutomationProperties]::SetName($item, "$name ($count)")
        $null = $script:ChangelogNav.Items.Add($item)
        $script:ChangelogSections.Add($block)
    }
    Set-ChangelogNav 0
    $script:ChangelogNav.Add_SelectionChanged({
        param($nav)
        if ($script:ChangelogSync -or $nav.SelectedIndex -lt 0) { return }
        Select-ChangelogSection $nav.SelectedIndex
    })
    $true
}

function Set-ChangelogNav([int]$Index) {
    if ($script:ChangelogNav.SelectedIndex -eq $Index) { return }
    $script:ChangelogSync = $true
    try { $script:ChangelogNav.SelectedIndex = $Index } finally { $script:ChangelogSync = $false }
}

function Select-ChangelogSection([int]$Index) {
    # Its line at the top, or as far as the list goes.
    Set-ChangelogNav $Index
    $scroll = $script:ChangelogScroll
    $top = $script:ChangelogSections[$Index].TranslatePoint([System.Windows.Point]::new(0, 0), $scroll).Y
    $target = [Math]::Max(0, [Math]::Min($scroll.ScrollableHeight, $scroll.VerticalOffset + $top))
    if ([Math]::Abs($target - $scroll.VerticalOffset) -lt 0.5) { return }
    # It stays chosen, though the scroll ends in the section after (the last ones can't reach the top).
    $script:ChangelogJump = $true
    $scroll.ScrollToVerticalOffset($target)
}

function Update-ChangelogNav($Scroll) {
    # As the list scrolls: the last section that has reached the top, or the last one at the end.
    if (-not $script:ChangelogSections.Count) { return }
    $active = 0
    if ($Scroll.ScrollableHeight -gt 0 -and $Scroll.VerticalOffset -ge $Scroll.ScrollableHeight - 1) { $active = $script:ChangelogSections.Count - 1 }
    else {
        for ($i = 0; $i -lt $script:ChangelogSections.Count; $i++) {
            if ($script:ChangelogSections[$i].TranslatePoint([System.Windows.Point]::new(0, 0), $Scroll).Y -le 24) { $active = $i }
        }
    }
    Set-ChangelogNav $active
}

function Show-ChangelogWindow($Entry) {
    # One at a time: opening it again replaces the one open. Over the main window, not Paramètres, which only hides when
    # it closes.
    if ($script:ChangelogWindow -and $script:ChangelogWindow.IsVisible) { $script:ChangelogWindow.Close() }
    $root = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:ChangelogXaml))
    $window = [System.Windows.Window]::new()
    $script:ChangelogWindow = $window
    $window.Title = Tr 'Nouveautés'
    $window.Icon = $script:windowIcon
    $window.Owner = $script:win
    $window.Width = 560
    $window.MinWidth = 460
    $window.SizeToContent = 'Height'
    $window.ShowInTaskbar = $false
    $window.WindowStartupLocation = 'CenterOwner'
    $window.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
    $window.Content = $root
    $summary = @(Get-ChangelogSummary $Entry)
    $body = New-ChangelogBody $summary
    $null = $root.FindName('changelog_body').Children.Add($body)
    if (Add-ChangelogNav $root $body) { $window.Width = 760; $window.MinWidth = 620 }
    # Room for the pictures at their full width.
    if ($summary | Where-Object { $_.Images.Count }) { $window.Width = 890 }
    $script:ChangelogScroll = $root.FindName('changelog_scroll')
    $script:ChangelogJump = $false
    $script:ChangelogScroll.Add_ScrollChanged({
        param($scroll, $change)
        if (-not $change.VerticalChange) { return }
        if ($script:ChangelogJump) { $script:ChangelogJump = $false; return }
        Update-ChangelogNav $scroll
    })
    Set-WindowChrome $window -TitleBar $root.FindName('title_bar') -ButtonHost $root.FindName('caption_buttons')
    Register-WindowHeightCap $window
    Register-OwnerFocus $window
    # In English, an older version's notes are in French only.
    $root.FindName('changelog_subtitle').Text = if ($script:UILanguage -eq 'en' -and -not $Entry.InEnglish) { (Tr 'Repère {0}, journal en français') -f $Entry.Heading } else { (Tr 'Repère {0}') -f $Entry.Heading }
    $script:ChangelogDetailUrl = $(if ($Entry.InEnglish) { $script:ChangelogEnglishUrl } else { $script:ChangelogReleaseUrl }) -f $Entry.Version
    $root.FindName('changelog_detail').Add_Click({ Start-Process $script:ChangelogDetailUrl })
    # Fermer and Échap close it as its X does: a window that isn't modal has no DialogResult to close it.
    $root.FindName('dialog_cancel').Add_Click({ param($button) [System.Windows.Window]::GetWindow($button).Close() })
    $window.Show()
}

function Start-Changelog {
    # This version's headlines when Test-ChangelogStart says so, and this version saved as seen, unless a newer one was
    # (else that one would open again). A new install has no fenetre.json, which every close saves. Not when
    # parametres.json is there but can't be read: left as it is (#243). Not with the fake AD, unless
    # $env:REPERE_CHANGELOG_SEEN gives the version seen before (the UI tests'). Whatever goes wrong here, Repère starts.
    try {
        $unreadable = $false
        $saved = Read-JsonSetting $script:ChangelogSettingPath SeenVersion ([ref]$unreadable)
        if ($unreadable) { return }
        $hadSettings = [bool]$script:windowSetting
        if ($script:useFakeAD) {
            $seenHook = Get-TestHook CHANGELOG_SEEN
            if (-not $seenHook) { return }
            $saved = [pscustomobject]@{ SeenVersion = $seenHook }
            $hadSettings = $true
        }
        $show = Test-ChangelogStart $saved $hadSettings $script:RepereVersion
        $seen = Get-ChangelogSeen $saved
        if (-not $seen -or $seen -lt [version]$script:RepereVersion) {
            Save-JsonSetting $script:ChangelogSettingPath ([ordered]@{ SeenVersion = $script:RepereVersion }) -Merge
        }
        if (-not $show) { return }
        $script:ChangelogStartEntry = Get-ShownChangelogEntry $script:RepereVersion
        if (-not $script:ChangelogStartEntry) { return }
        $script:win.Add_ContentRendered({
            $null = $script:win.Dispatcher.BeginInvoke([Action]{ Show-ChangelogWindow $script:ChangelogStartEntry },
                [System.Windows.Threading.DispatcherPriority]::ApplicationIdle)
        })
    }
    catch { Write-Host ((Tr 'Nouveautés non affichées : {0}') -f $_) }
}

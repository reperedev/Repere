# The colors of a theme, without a window (Get-ThemeBrush): its quick accent made visible in each mode, the colors of
# one's own used as they're set (a mode's accent too, for a theme saved by the editor since 0.13), and those mixed from
# them following unless set; then a theme of one's own read back from apparence.json (Read-Appearance).

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')

    function New-TestTheme([string]$Accent = '#0B7A68', [hashtable]$Light = @{}, [hashtable]$Dark = @{}, [switch]$Exact) {
        # A theme of one's own as apparence.json holds it once read: its quick accent, its colors per mode.
        $theme = @{ Id = 'c1'; Name = 'Test'; Accent = $Accent; Tint = 'Neutre' }
        $colors = @{}
        if ($Light.Count) { $colors.Light = $Light }
        if ($Dark.Count) { $colors.Dark = $Dark }
        if ($colors.Count) { $theme.Colors = $colors }
        if ($Exact) { $theme.Exact = $true }
        $theme
    }
}

Describe 'Get-ThemeBrush: the quick accent and the colors of one''s own' {
    It 'Makes the quick accent visible in each mode, as before' {
        # #FFE600, pale yellow: about 1.3:1 on the light theme's lists.
        $theme = New-TestTheme '#FFE600' -Exact
        $light = (Get-ThemeBrush 'Light' $theme)['R.Accent']
        $light | Should -BeExactly (Get-ThemeAccent '#FFE600' (Get-SchemePalette $theme 'Light') $false)
        Get-Contrast $light (Get-SchemePalette $theme 'Light').Surface | Should -BeGreaterOrEqual 3
    }

    It "Uses a mode's own accent as it's set, even one hard to see, and leaves the other mode to the quick accent" {
        $theme = New-TestTheme '#0B7A68' -Light @{ Accent = '#FFE600' } -Exact
        (Get-ThemeBrush 'Light' $theme)['R.Accent'] | Should -BeExactly '#FFE600'
        (Get-ThemeBrush 'Dark' $theme)['R.Accent'] | Should -BeExactly (Get-ThemeAccent '#0B7A68' (Get-SchemePalette $theme 'Dark') $true)
    }

    It "Still makes a mode's own accent visible for a theme saved before 0.13, so it looks as it did" {
        $theme = New-TestTheme -Light @{ Accent = '#FFE600' }
        (Get-ThemeBrush 'Light' $theme)['R.Accent'] | Should -BeExactly (Get-ThemeAccent '#FFE600' (Get-SchemePalette $theme 'Light') $false)
    }

    It "Keeps a preset's accents as they were: each mode's, made visible" {
        foreach ($variant in 'Light', 'Dark') {
            $preset = $script:Presets.Lagon
            $expected = Get-ThemeAccent $preset.Accents[$variant] (Get-SchemePalette $preset $variant) ($variant -eq 'Dark')
            (Get-ThemeBrush $variant $preset)['R.Accent'] | Should -BeExactly $expected
        }
    }

    It 'Uses every color set as it is, the shades mixed from the accent included' {
        $set = @{ Accent = '#FFE600'; OnAccent = '#FFFFFF'; AccentHover = '#112233'; AccentPressed = '#223344'; AccentText = '#FFE600'
                  Selection = '#334455'; SelectionHover = '#445566'; Chrome = '#556677'; ControlHover = '#667788'; WarnText = '#778899' }
        $c = Get-ThemeBrush 'Light' (New-TestTheme -Light $set -Exact)
        foreach ($key in $set.Keys) { $c["R.$key"] | Should -BeExactly $set[$key] -Because $key }
    }

    It 'Mixes a shade again from a color set, unless the shade is set too' {
        $mixed = Get-ThemeBrush 'Dark' (New-TestTheme -Dark @{ Bg = '#000000'; Surface = '#202020' } -Exact)
        $mixed['R.Chrome'] | Should -BeExactly (Merge-Color '#000000' '#202020' 0.5)
        $kept = Get-ThemeBrush 'Dark' (New-TestTheme -Dark @{ Bg = '#000000'; Surface = '#202020'; Chrome = '#ABCDEF' } -Exact)
        $kept['R.Chrome'] | Should -BeExactly '#ABCDEF'
    }

    It 'Has a box in the editor for every color it draws with' {
        $drawn = @((Get-ThemeBrush 'Light' $script:Presets.Repere).Keys | ForEach-Object { $_.Substring(2) } | Sort-Object)
        @($script:ThemeColors.Keys | Sort-Object) | Should -Be $drawn
        @($script:ThemeColorGroups.Values | ForEach-Object { $_ } | Sort-Object) | Should -Be $drawn
    }
}

Describe 'Repère''s own themes' {
    It 'Read well in <_> mode: texts on every surface and the selected row, the accent, and the text on it' -ForEach 'Light', 'Dark' {
        $problems = foreach ($key in $script:Presets.Keys) {
            $c = Get-ThemeBrush $_ $script:Presets[$key]
            foreach ($pair in @(@('Text', 4.5, @('Surface', 'Bg', 'Chrome', 'Control', 'Selection', 'SelectionHover')), @('Muted', 4.5, @('Surface', 'Bg', 'Chrome', 'Control', 'Selection')),
                                @('Faint', 3, @('Surface', 'Bg', 'Input')), @('Accent', 3, @('Surface', 'Bg')), @('OnAccent', 4.5, @('Accent', 'AccentHover', 'AccentPressed')),
                                @('AccentText', 4.5, @('Surface')), @('AccentText', 3, @('Selection')))) {
                foreach ($on in $pair[2]) {
                    $ratio = Get-Contrast $c["R.$($pair[0])"] $c["R.$on"]
                    if ($ratio -lt $pair[1]) { "$key $($pair[0]) on ${on}: $([Math]::Round($ratio, 2))" }
                }
            }
        }
        $problems | Should -BeNullOrEmpty
    }

    It 'Have a palette of their own in each mode, and an accent no other has' {
        $specs = $script:Presets.Values
        @($specs.Accent | Sort-Object -Unique).Count | Should -Be $specs.Count
        foreach ($variant in 'Light', 'Dark') { @($specs | ForEach-Object { $script:Palettes[$_.Palettes[$variant]].Border } | Sort-Object -Unique).Count | Should -Be $specs.Count }
    }
}
Describe 'Get-ThemeAdvice: what the editor says under the accent and about contrast' {
    BeforeAll {
        function Get-TestAdvice($Theme) {
            Get-ThemeAdvice $Theme @{ Light = Get-ThemeBrush 'Light' $Theme; Dark = Get-ThemeBrush 'Dark' $Theme }
        }
    }

    It 'Warns of nothing for a theme left to its automatic colors, whatever its accent and background' {
        $warned = foreach ($tint in 'Neutre', 'Teinté', 'Intense') {
            foreach ($hue in 0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330) {
                # Dark, vivid and pale.
                foreach ($shade in @(@(92, 46), @(92, 93), @(44, 96))) {
                    $theme = New-TestTheme (ConvertFrom-Hsv $hue $shade[0] $shade[1]) -Exact
                    $theme.Tint = $tint
                    (Get-TestAdvice $theme).Warnings | ForEach-Object { "$tint $($theme.Accent): $_" }
                }
            }
        }
        $warned | Should -BeNullOrEmpty
    }

    It 'Says nothing of an accent shown as typed in both modes, and how it was adjusted in a mode where it was not' {
        (Get-TestAdvice (New-TestTheme '#6A48F2' -Exact)).Notes | Should -BeNullOrEmpty
        $theme = New-TestTheme '#1C50BE' -Exact
        $dark = (Get-ThemeBrush 'Dark' $theme)['R.Accent']
        $dark | Should -Not -Be '#1C50BE'
        (Get-TestAdvice $theme).Notes | Should -Be @("Sombre : éclairci en $dark pour rester visible.")
        $light = (Get-ThemeBrush 'Light' (New-TestTheme '#FFE600' -Exact))['R.Accent']
        (Get-TestAdvice (New-TestTheme '#FFE600' -Exact)).Notes | Should -Be @("Clair : assombri en $light pour rester visible.")
    }

    It "Names a mode's own accent, and warns when it barely stands out from the background" {
        $advice = Get-TestAdvice (New-TestTheme '#1C50BE' -Dark @{ Accent = '#2a3f80' } -Exact)
        $advice.Notes | Should -Be @('Sombre : son propre accent, #2A3F80, défini dans les couleurs personnalisées. Une couleur choisie ici le remplace.')
        $advice.Warnings.Count | Should -Be 1
        $advice.Warnings[0] | Should -BeLike 'Sombre : l''accent ressort peu (1,?:1, 3:1 conseillé) ; la sélection et le focus se verront mal.'
    }

    It 'Warns of the text that reads worst, and of the text on the accent, in its mode' {
        $advice = Get-TestAdvice (New-TestTheme -Dark @{ Text = '#444444'; OnAccent = '#0B7A68' } -Exact)
        $advice.Warnings.Count | Should -Be 2
        $advice.Warnings[0] | Should -BeLike 'Sombre : « Texte » se lit mal sur « * » (*:1, 4,5:1 conseillé).'
        $advice.Warnings[1] | Should -BeLike 'Sombre : le texte des boutons d''accent se lit mal (*:1, 4,5:1 conseillé).'
    }
}

Describe 'Read-Appearance: the width of the DHCP page''s list of servers' {
    BeforeEach {
        $script:SavedPath = $script:AppearancePath
        $script:AppearancePath = Join-Path $TestDrive 'apparence.json'
        $script:Appearance.DhcpRailWidth = 0.0
    }
    AfterEach {
        $script:AppearancePath = $script:SavedPath
        $script:Appearance.DhcpRailWidth = 0.0
    }

    It 'Reads <Json> as <Expected>' -ForEach @(
        @{ Json = '{"DhcpRailWidth":380.5}'; Expected = 380.5 }
        @{ Json = '{}'; Expected = 0 }
        @{ Json = '{"DhcpRailWidth":-40}'; Expected = 0 }
        @{ Json = '{"DhcpRailWidth":"large"}'; Expected = 0 }
        @{ Json = '{"DhcpRailWidth":"NaN"}'; Expected = 0 }
        @{ Json = '{"DhcpRailWidth":[1,2]}'; Expected = 0 }
    ) {
        Set-Content -LiteralPath $script:AppearancePath -Encoding utf8 -Value $Json
        Read-Appearance
        $script:Appearance.DhcpRailWidth | Should -Be $Expected
    }

    It 'Is written when it was changed, and read back' {
        $script:Appearance.DhcpRailWidth = 412.0
        Save-Appearance
        $script:Appearance.DhcpRailWidth = 0.0
        Read-Appearance
        $script:Appearance.DhcpRailWidth | Should -Be 412
        $script:Appearance.DhcpRailWidth = 0.0
        Save-Appearance
        Get-Content -LiteralPath $script:AppearancePath -Raw | Should -Not -Match 'DhcpRailWidth'
    }

    It 'Keeps the servers folded in it, and writes none once they''re all unfolded' {
        $script:Appearance.FoldedDhcpServers = @('dhcp-01.demo.local')
        Save-Appearance
        $script:Appearance.FoldedDhcpServers = @()
        Read-Appearance
        $script:Appearance.FoldedDhcpServers | Should -Be 'dhcp-01.demo.local'
        $script:Appearance.FoldedDhcpServers = @()
        Save-Appearance
        Get-Content -LiteralPath $script:AppearancePath -Raw | Should -Not -Match 'FoldedDhcpServers'
    }
}

Describe 'Save-Appearance: what a newer Repère saved' {
    It 'Is kept, while a setting back to its default goes' {
        $saved = $script:AppearancePath
        $script:AppearancePath = Join-Path $TestDrive 'plus-recent.json'
        try {
            Set-Content -LiteralPath $script:AppearancePath -Encoding utf8 -Value '{"Theme":"Clair","Density":"Compacte","DhcpRailWidth":380,"Accent":"Bleu","Contrast":{"Level":2}}'
            Save-Appearance
            $file = Get-Content -LiteralPath $script:AppearancePath -Raw | ConvertFrom-Json
            $file.Contrast.Level | Should -Be 2
            $file.Theme | Should -BeExactly $script:Appearance.Theme
            foreach ($name in 'Density', 'DhcpRailWidth', 'Accent') { $file.PSObject.Properties[$name] | Should -BeNullOrEmpty -Because $name }
        }
        finally { $script:AppearancePath = $saved }
    }
}

Describe 'Read-Appearance: the themes of one''s own' {
    BeforeEach {
        $script:Appearance.CustomThemes.Clear()
        $script:SavedPath = $script:AppearancePath
        $script:AppearancePath = Join-Path $TestDrive 'apparence.json'
    }
    AfterEach {
        $script:AppearancePath = $script:SavedPath
        $script:Appearance.CustomThemes.Clear()
        $script:Appearance.Scheme = 'Repere'
    }

    It 'Opens a theme saved by 0.12.0 as it was: its dark accent kept and made visible' {
        Set-Content -LiteralPath $script:AppearancePath -Encoding utf8 -Value '{"Theme":"Clair","Scheme":"c1","CustomThemes":[{"Id":"c1","Name":"Lagon (copie)","Accent":"#0B7A68","Tint":"Teinté","Colors":{"Dark":{"Accent":"#3DC4A9","Bg":"#0E1A18","Nope":"#000000"}}}]}'
        Read-Appearance
        $theme = $script:Appearance.CustomThemes[0]
        $theme.Contains('Exact') | Should -BeFalse
        $theme.Colors.Dark.Accent | Should -BeExactly '#3DC4A9'
        $theme.Colors.Dark.Contains('Nope') | Should -BeFalse
        (Get-ThemeBrush 'Dark' $theme)['R.Accent'] | Should -BeExactly (Get-ThemeAccent '#3DC4A9' (Get-SchemePalette $theme 'Dark') $true)
    }

    It 'Reads its Contraste élevé and the preset it was made from, when that one exists' {
        Set-Content -LiteralPath $script:AppearancePath -Encoding utf8 -Value '{"CustomThemes":[{"Id":"c1","Name":"A","Accent":"#0B7A68","Tint":"Neutre","Exact":true,"HighContrast":true,"Base":"Lagon"},{"Id":"c2","Name":"B","Accent":"#0B7A68","Tint":"Neutre","Base":"Nope"}]}'
        Read-Appearance
        $first, $second = $script:Appearance.CustomThemes
        (Get-ThemeBrush 'Dark' $first)['R.Bg'] | Should -Be '#000000'
        $first.Base | Should -Be 'Lagon'
        $second.Contains('Base') | Should -BeFalse
        $second.Contains('HighContrast') | Should -BeFalse
    }

    It 'Reads a theme saved by the editor back with its colors, as typed' {
        Set-Content -LiteralPath $script:AppearancePath -Encoding utf8 -Value '{"Scheme":"c1","CustomThemes":[{"Id":"c1","Name":"Soleil","Accent":"#0B7A68","Tint":"Intense","Exact":true,"Colors":{"Light":{"Accent":"#FFE600","Chrome":"#FFF8C0"}}}]}'
        Read-Appearance
        $theme = $script:Appearance.CustomThemes[0]
        $theme.Exact | Should -BeTrue
        $c = Get-ThemeBrush 'Light' $theme
        $c['R.Accent'] | Should -BeExactly '#FFE600'
        $c['R.Chrome'] | Should -BeExactly '#FFF8C0'
    }
}

Describe 'Get-HighContrastBrush: Windows'' own colors in high contrast' {
    BeforeAll {
        $script:system = @{ Window = '#000000'; WindowText = '#FFFFFF'; GrayText = '#3FF23F'; Highlight = '#1AEBFF'; HighlightText = '#000000'; HotTrack = '#FFFF00' }
        $script:theme = @{ Id = 'c1'; Name = 'Test'; Accent = '#0B7A68'; Tint = 'Neutre' }
        $script:brushes = Get-ThemeBrush 'Light' $script:theme
        $script:contrast = Get-HighContrastBrush $script:brushes $script:system
    }

    It 'Has every color of the theme, so no resource is left in the theme''s own' {
        @($script:contrast.Keys) | Should -Be @($script:brushes.Keys)
    }

    It 'Uses only Windows'' colors, whatever the theme' {
        foreach ($key in $script:contrast.Keys) { $script:system.Values | Should -Contain $script:contrast[$key] }
    }

    It 'Draws surfaces in the window color and text and edges in its text color' {
        $script:contrast['R.Surface'] | Should -BeExactly '#000000'
        $script:contrast['R.Bg'] | Should -BeExactly '#000000'
        $script:contrast['R.Text'] | Should -BeExactly '#FFFFFF'
        $script:contrast['R.Border'] | Should -BeExactly '#FFFFFF'
        $script:contrast['R.DangerText'] | Should -BeExactly '#FFFFFF'
    }

    It 'Draws the accent in the highlight color, with the highlight text on it' {
        $script:contrast['R.Accent'] | Should -BeExactly '#1AEBFF'
        $script:contrast['R.OnAccent'] | Should -BeExactly '#000000'
        $script:contrast['R.AccentText'] | Should -BeExactly '#FFFF00'
    }

    It 'Keeps every text readable on the surfaces it is drawn on' {
        Get-Contrast $script:contrast['R.Text'] $script:contrast['R.Surface'] | Should -BeGreaterOrEqual 7
        Get-Contrast $script:contrast['R.OnAccent'] $script:contrast['R.Accent'] | Should -BeGreaterOrEqual 7
        Get-Contrast $script:contrast['R.AccentText'] $script:contrast['R.Surface'] | Should -BeGreaterOrEqual 7
    }
}

Describe 'Corriger: the colors changed so that a theme reads' {
    BeforeAll {
        function Get-FixedConflict($Theme, [string]$Variant) {
            $colors = @{ Light = @{}; Dark = @{} }
            foreach ($key in $Theme.Colors[$Variant].Keys) { $colors[$Variant][$key] = $Theme.Colors[$Variant][$key] }
            $fixes = Get-ColorFix $Theme $Variant
            foreach ($key in $fixes.Keys) { if ($fixes[$key]) { $colors[$Variant][$key] = $fixes[$key] } else { $colors[$Variant].Remove($key) } }
            Get-ColorConflict (Get-ThemeBrush $Variant @{ Accent = $Theme.Accent; Tint = $Theme.Tint; Exact = $true; Colors = $colors }) $Variant
        }
        function New-FixTheme([string]$Variant, $Colors) {
            $theme = @{ Accent = '#6A48F2'; Tint = 'Teinté'; Exact = $true; Colors = @{ Light = @{}; Dark = @{} } }
            $theme.Colors[$Variant] = $Colors
            $theme
        }
    }

    It 'Leaves nothing hard to read in <Variant> with <Name>' -ForEach @(
        @{ Name = 'a green selected row'; Variant = 'Dark'; Colors = @{ Selection = '#0B7A68' } }
        @{ Name = 'a mid grey selected row'; Variant = 'Light'; Colors = @{ Selection = '#808080' } }
        @{ Name = 'a dark text'; Variant = 'Dark'; Colors = @{ Text = '#444444' } }
        @{ Name = 'pale texts'; Variant = 'Light'; Colors = @{ Text = '#CCCCCC'; Muted = '#DDDDDD' } }
        @{ Name = 'an accent lost in the background and its text'; Variant = 'Dark'; Colors = @{ Accent = '#2A3F80'; OnAccent = '#0B7A68' } }
        @{ Name = 'pale buttons'; Variant = 'Dark'; Colors = @{ Control = '#E0E0E0' } }
    ) {
        $theme = New-FixTheme $Variant $Colors
        Get-ColorConflict (Get-ThemeBrush $Variant $theme) $Variant | Should -Not -BeNullOrEmpty
        Get-FixedConflict $theme $Variant | Should -BeNullOrEmpty
    }

    It 'Changes the selected row rather than the text, and only a little' {
        $fixes = Get-ColorFix (New-FixTheme 'Dark' @{ Selection = '#0B7A68' }) 'Dark'
        $fixes.Keys | Should -Not -Contain 'Text'
        Get-Contrast $fixes.Selection '#0B7A68' | Should -BeLessThan 1.2
    }

    It 'Has nothing to change in a theme left as it is' {
        foreach ($accent in '#6A48F2', '#FFE600', '#808080', '#0B7A68') {
            foreach ($tint in 'Neutre', 'Teinté', 'Intense') {
                foreach ($variant in 'Light', 'Dark') {
                    (Get-ColorFix @{ Accent = $accent; Tint = $tint; Colors = @{ Light = @{}; Dark = @{} } } $variant).Count | Should -Be 0 -Because "$accent $tint $variant"
                }
            }
        }
    }

    It 'Ends when no text can read on both the lists and the window' {
        { Get-ColorFix (New-FixTheme 'Dark' @{ Bg = '#FFFFFF'; Surface = '#000000' }) 'Dark' } | Should -Not -Throw
    }
}

Describe 'Get-PlaceBeside: where the Couleurs window opens' {
    It 'Goes <Where>' -ForEach @(
        @{ Where = 'right of Repère when there is room'; Main = 100, 50, 1000, 700; Expected = '1104 50' }
        @{ Where = 'left of it when there is room only there'; Main = 800, 50, 1000, 700; Expected = '436 50' }
        @{ Where = 'over it, top right, otherwise'; Main = 0, 0, 1920, 1040; Expected = '1536 60' }
    ) {
        $spot = Get-PlaceBeside ([System.Windows.Rect]::new($Main[0], $Main[1], $Main[2], $Main[3])) ([System.Windows.Rect]::new(0, 0, 1920, 1040)) 360
        "$($spot.X) $($spot.Y)" | Should -BeExactly $Expected
    }
}

Describe 'Set-ThemeDictionary: a theme''s brushes, put in the resources at once' {
    BeforeEach {
        $script:KeptDictionary = $script:ThemeDictionary
        $script:ThemeDictionary = $null
        $script:Shared = [System.Windows.ResourceDictionary]::new()
        # Fluent's, which the theme's brushes win over.
        $fluent = [System.Windows.ResourceDictionary]::new()
        $fluent['CheckBoxFill'] = [System.Windows.Media.Brushes]::Red
        $script:Shared.MergedDictionaries.Add($fluent)
    }
    AfterEach { $script:ThemeDictionary = $script:KeptDictionary }

    It 'Replaces the theme before in a single change, and leaves none of its brushes' {
        Set-ThemeDictionary $script:Shared ([ordered]@{ 'R.Bg' = '#111111'; CheckBoxFill = '#222222' })
        $changes = [System.Collections.Generic.List[string]]::new()
        $script:Shared.MergedDictionaries.add_CollectionChanged({ $changes.Add("$($args[1].Action)") }.GetNewClosure())
        Set-ThemeDictionary $script:Shared ([ordered]@{ 'R.Bg' = '#333333' })
        $changes | Should -Be 'Replace'
        "$($script:Shared['R.Bg'])" | Should -BeExactly '#FF333333'
        "$($script:Shared['CheckBoxFill'])" | Should -BeExactly "$([System.Windows.Media.Brushes]::Red)"
        # Nothing set one by one.
        $script:Shared.Keys.Count | Should -Be 0
    }

    It 'Stays after a dictionary added since, so that its brushes win' {
        Set-ThemeDictionary $script:Shared ([ordered]@{ CheckBoxFill = '#222222' })
        $later = [System.Windows.ResourceDictionary]::new()
        $later['CheckBoxFill'] = [System.Windows.Media.Brushes]::Blue
        $script:Shared.MergedDictionaries.Add($later)
        Set-ThemeDictionary $script:Shared ([ordered]@{ CheckBoxFill = '#444444' })
        $script:Shared.MergedDictionaries.Count | Should -Be 3
        "$($script:Shared['CheckBoxFill'])" | Should -BeExactly '#FF444444'
    }
}

Describe 'The theme being edited, shown by Repère itself' {
    BeforeEach {
        $script:KeptAppearance = $script:Appearance.Theme, $script:Appearance.Scheme
        $script:Appearance.Theme = 'Sombre'
        $script:Appearance.Scheme = 'Repere'
        $script:Editor.Accent = '#0B7A68'
        $script:Editor.Tint = 'Neutre'
        $script:Editor.PreviewVariant = 'Light'
        $script:Editor.Colors = @{ Light = @{ Bg = '#FFF8C0' }; Dark = @{} }
        $script:Editing = $true
        $script:Drawn = 0
        Mock Test-ThemeEditing { $script:Editing }
        Mock Update-ThemeResource { $script:Drawn++; $script:CurrentVariant = Get-ThemeVariant }
        Mock Update-AppearancePanel { }
    }
    AfterEach {
        $script:Appearance.Theme, $script:Appearance.Scheme = $script:KeptAppearance
        $script:ThemeTrial.Spec = $null
        $script:Settings.Exiting = $false
        $script:CurrentVariant = $null
    }

    It 'Is the editor''s, in the mode chosen there, and changes nothing of the theme chosen' {
        Update-ThemeTrial
        $script:ThemeTrial.Spec.Accent | Should -BeExactly '#0B7A68'
        (Get-ThemeBrush 'Light' $script:ThemeTrial.Spec)['R.Bg'] | Should -BeExactly '#FFF8C0'
        Get-ThemeVariant | Should -BeExactly 'Light'
        Get-ThemeVariant -Chosen | Should -BeExactly 'Dark'
        "$($script:Appearance.Theme) $($script:Appearance.Scheme)" | Should -BeExactly 'Sombre Repere'
    }

    It 'Gives way to the theme chosen once the editor closes, drawn once' {
        Update-ThemeTrial
        $script:Editing = $false
        Update-ThemeTrial
        Update-ThemeTrial
        $script:ThemeTrial.Spec | Should -BeNullOrEmpty
        Get-ThemeVariant | Should -BeExactly 'Dark'
        $script:Drawn | Should -Be 2
    }

    It 'Draws nothing without an editor open, nor while Repère closes' {
        $script:Editing = $false
        Update-ThemeTrial
        $script:Editing = $true
        $script:Settings.Exiting = $true
        Update-ThemeTrial
        $script:Drawn | Should -Be 0
    }

    It 'Has a short name for each group of colors' {
        $script:ThemeColorTabs.Count | Should -Be $script:ThemeColorGroups.Count
    }
}

Describe 'The Couleurs window' {
    BeforeAll {
        # Its content alone, laid out in an element that holds the styles: no window, no Application.
        $holder = '<ContentControl xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"><ContentControl.Resources>{0}</ContentControl.Resources>{1}</ContentControl>'
        $script:ColorPanel.Root = [System.Windows.Markup.XamlReader]::Parse($holder.Replace('{0}', $script:SharedResources).Replace('{1}', (Get-ColorPanelXaml)))
        function ConvertTo-Visibility([bool]$Visible) { if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed } }
        function Get-ShownRow {
            foreach ($index in 0..4) { foreach ($mode in 'light', 'dark') { if ($script:ColorPanel.Root.FindName("color_rows_${index}_$mode").Visibility -eq 'Visible') { "$index $mode" } } }
        }
    }
    BeforeEach {
        $script:Editor.Colors = @{ Light = @{}; Dark = @{ Bg = '#112233' } }
        $script:ColorPanel.Start = @{ Light = @{}; Dark = @{ Bg = '#112233' } }
        $script:Editor.PreviewVariant = 'Dark'
        Mock Update-EditorPreview { Show-ColorGroup $script:ColorPanel.Group }
        Mock Hide-ColorPanel { }
        foreach ($variant in 'light', 'dark') { foreach ($key in $script:ThemeColors.Keys) { $script:ColorPanel.Root.FindName("editor_color_${key}_$variant").Text = '' } }
    }
    AfterAll { $script:ColorPanel.Root = $null; $script:ColorPanel.Group = 0; $script:ColorPanel.Part = $null }

    It 'Has a box and a square for every color, in both modes' {
        foreach ($key in $script:ThemeColors.Keys) {
            foreach ($mode in 'light', 'dark') { foreach ($name in 'editor_color', 'editor_swatch', 'pick') { $script:ColorPanel.Root.FindName("${name}_${key}_$mode") | Should -Not -BeNullOrEmpty -Because "$name $key $mode" } }
        }
    }

    It 'Shows one group, in the mode shown, and the states'' samples with theirs only' {
        Show-ColorGroup 1
        Get-ShownRow | Should -Be '1 dark'
        $script:ColorPanel.Root.FindName('color_samples').Visibility | Should -Be 'Collapsed'
        $script:Editor.PreviewVariant = 'Light'
        Show-ColorGroup 4
        Get-ShownRow | Should -Be '4 light'
        $script:ColorPanel.Root.FindName('color_samples').Visibility | Should -Be 'Visible'
    }

    It 'Terminé stays on a box that isn''t a color, brings it in view and names it' {
        Show-ColorGroup 0
        $script:ColorPanel.Root.FindName('editor_color_WarnBg_light').Text = 'zz'
        Complete-ColorPanel
        Should -Invoke Hide-ColorPanel -Times 0
        Get-ShownRow | Should -Be '4 light'
        $script:ColorPanel.Root.FindName('color_error').Text | Should -BeExactly 'Couleur invalide pour « Avertissement : fond » (clair). Exemple : #1E1E1E, ou vide pour la couleur automatique.'
    }

    It 'Terminé goes back to the editor when every box is a color or empty' {
        $script:ColorPanel.Root.FindName('editor_color_Bg_dark').Text = '112233'
        Complete-ColorPanel
        Should -Invoke Hide-ColorPanel -Times 1 -Exactly
    }

    It 'Closed otherwise, a box that isn''t a color goes back to the last one it held' {
        $script:ColorPanel.Root.FindName('editor_color_Bg_dark').Text = '11'
        $script:ColorPanel.Root.FindName('editor_color_Text_light').Text = 'zz'
        Reset-InvalidColor
        $script:ColorPanel.Root.FindName('editor_color_Bg_dark').Text | Should -BeExactly '112233'
        $script:ColorPanel.Root.FindName('editor_color_Text_light').Text | Should -BeExactly ''
    }

    It 'Shows the colors of the part of Repère clicked instead of a group, until a group is chosen' {
        $script:ColorPanel.Part = 'Selection', 'Text'
        Update-ColorRow
        Get-ShownRow | Should -Be '0 dark', '1 dark'
        $shown = foreach ($key in $script:ThemeColors.Keys) { if ($script:ColorPanel.Root.FindName("color_row_${key}_dark").Visibility -eq 'Visible') { $key } }
        $shown | Should -Be 'Selection', 'Text'
        $script:ColorPanel.Root.FindName('color_part').Visibility | Should -Be 'Visible'
        foreach ($index in 0..4) { $script:ColorPanel.Root.FindName("color_group_$index").IsChecked | Should -BeFalse }
        Show-ColorGroup 0
        $script:ColorPanel.Part | Should -BeNullOrEmpty
        $script:ColorPanel.Root.FindName('color_row_Bg_dark').Visibility | Should -Be 'Visible'
    }

    It 'Corriger changes the boxes, then shows the colors it changed, in the mode they are in' {
        Mock Update-EditorPreview { Update-ColorRow }
        $script:Editor.Accent = '#6A48F2'
        $script:Editor.Tint = 'Teinté'
        $script:Editor.Colors = @{ Light = @{ Selection = '#0B7A68'; Text = '#EEEEEE' }; Dark = @{} }
        Repair-ColorContrast
        $script:Editor.PreviewVariant | Should -BeExactly 'Light'
        $script:ColorPanel.Part | Should -Contain 'Text'
        $script:ColorPanel.Root.FindName('color_part').Text | Should -BeExactly 'Couleurs corrigées'
        $script:ColorPanel.Root.FindName('editor_color_Text_light').Text | Should -Not -BeNullOrEmpty
    }

    It 'Offers to undo only the colors that changed since it opened, one emptied included' {
        $script:ColorPanel.Root.FindName('editor_color_Text_light').Text = 'ABCDEF'
        Update-ColorUndo
        $script:ColorPanel.Root.FindName('color_undo_Text_light').Visibility | Should -Be 'Visible'
        $script:ColorPanel.Root.FindName('color_undo_Bg_dark').Visibility | Should -Be 'Visible'
        $script:ColorPanel.Root.FindName('color_undo_Bg_light').Visibility | Should -Be 'Hidden'
        $script:ColorPanel.Root.FindName('editor_color_Bg_dark').Text = '112233'
        Update-ColorUndo
        $script:ColorPanel.Root.FindName('color_undo_Bg_dark').Visibility | Should -Be 'Hidden'
    }
}

Describe 'The theme a new one starts from' {
    BeforeEach {
        Mock Update-ColorBox { }
        # Only the editor's state is looked at.
        Mock Set-EditorColor { $script:Editor.Accent = $Hex }
        Mock Update-EditorPreview { }
        $script:KeptEditor = $script:Editor.Clone()
    }
    AfterEach { $script:Editor = $script:KeptEditor }

    It 'Looks the same in the editor, whichever preset it is' {
        foreach ($preset in $script:Presets.Keys) {
            Set-EditorBase $script:Presets[$preset]
            foreach ($variant in 'Light', 'Dark') {
                $made = Get-ThemeBrush $variant (Get-EditorSpec)
                $expected = Get-ThemeBrush $variant $script:Presets[$preset]
                foreach ($key in $expected.Keys) { $made[$key] | Should -Be $expected[$key] -Because "$preset $variant $key" }
            }
        }
    }

    It 'Gives way to another Fond, keeps the colors the user set, and comes back with its own Fond' {
        Set-EditorBase $script:Presets.Repere
        $script:Editor.Colors.Dark.Text = '#ABCDEF'
        Set-EditorTint 'Neutre'
        (Get-ThemeBrush 'Dark' (Get-EditorSpec))['R.Bg'] | Should -Be $script:Palettes.DarkGrey.Bg
        $script:Editor.Colors.Dark.Keys | Should -Be 'Text'
        Set-EditorTint 'Teinté'
        $script:Editor.Colors.Dark.Bg | Should -Be $script:Palettes.RepereDark.Bg
        $script:Editor.Colors.Dark.Text | Should -Be '#ABCDEF'
    }

    It 'Gives way to another accent, whose tints the backgrounds then take' {
        Set-EditorBase $script:Presets.Marine
        $script:Editor.Accent = '#FFE600'
        Update-CopiedColor
        $script:Editor.Colors.Light.Count + $script:Editor.Colors.Dark.Count | Should -Be 0
    }

    It 'Gives way to Contraste élevé, with the accent chosen' {
        Set-EditorBase $script:Presets.Lagon
        $script:Editor.HighContrast = $true
        Update-CopiedColor
        $brushes = Get-ThemeBrush 'Dark' (Get-EditorSpec)
        $brushes['R.Bg'] | Should -Be '#000000'
        $brushes['R.Text'] | Should -Be '#FFFFFF'
        # Its accent-colored text reads on the selected row too.
        Get-Contrast $brushes['R.Accent'] '#000000' | Should -BeGreaterOrEqual 7
        Get-Contrast $brushes['R.AccentText'] $brushes['R.Selection'] | Should -BeGreaterOrEqual 4.5
    }

    It 'Keeps every color of a theme of the user''s, and still knows its preset once saved' {
        $theme = @{ Id = 'c1'; Name = 'A'; Accent = '#6A48F2'; Tint = 'Teinté'; Exact = $true; Base = 'Repere'; Colors = @{ Dark = @{ Bg = $script:Palettes.RepereDark.Bg; Text = '#ABCDEF' } } }
        Set-EditorBase $theme
        $script:Editor.Colors.Dark.Count | Should -Be 2
        Set-EditorTint 'Intense'
        $script:Editor.Colors.Dark.Keys | Should -Be 'Text'
        $theme.Colors.Dark.Count | Should -Be 2
    }
}
Describe 'The colors of a part of Repère' {
    BeforeAll {
        # A list with a selected row and a button, drawn with a theme's brushes. Two of its colors are the same.
        $script:Resources = [System.Windows.ResourceDictionary]::new()
        $brushes = Get-ThemeBrush 'Light' $script:Presets.Repere
        $brushes['R.Chrome'] = $brushes['R.Surface']
        Set-BrushResource $script:Resources $brushes
        $script:Names = Get-BrushName $script:Resources
        $script:Page = [System.Windows.Markup.XamlReader]::Parse(@"
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Border x:Name="card" BorderThickness="1"><StackPanel>
    <TextBlock x:Name="note" Text="a"/>
    <Border x:Name="row"><TextBlock x:Name="name" Text="b"/></Border>
    <Border x:Name="button"><TextBlock x:Name="label" Text="c"/></Border>
  </StackPanel></Border>
</Border>
"@)
        foreach ($set in @(@('card', 'Background', 'Surface'), @('card', 'BorderBrush', 'Border'), @('note', 'Foreground', 'Muted'), @('row', 'Background', 'Selection'),
                           @('name', 'Foreground', 'Text'), @('button', 'Background', 'AccentHover'), @('label', 'Foreground', 'OnAccent'))) {
            $script:Page.FindName($set[0]).($set[1]) = $script:Resources["R.$($set[2])"]
        }
        $script:Page.Measure([System.Windows.Size]::new(200, 200))
        $script:Page.Arrange([System.Windows.Rect]::new(0, 0, 200, 200))
    }

    It 'Are found from <From>: those of the nearest background around it, and the ones that go with them' -ForEach @(
        @{ From = 'note'; Part = 'card'; Expected = 'Surface', 'RowHover', 'Muted', 'Border' }
        @{ From = 'name'; Part = 'row'; Expected = 'Selection', 'SelectionHover', 'Text' }
        @{ From = 'label'; Part = 'button'; Expected = 'Accent', 'AccentHover', 'AccentPressed', 'OnAccent' }
    ) {
        $found = Find-ColorPart $script:Page.FindName($From) $script:Names
        $found.Name | Should -BeExactly $Part
        Get-PartColor $found $script:Names | Should -Be $Expected
    }

    It 'Are found the other way too: every place that uses a color' {
        $places = @(Get-ColorUse $script:Page 'Text' $script:Names)
        $places.Count | Should -Be 1
        $places[0].Top | Should -Be $script:Page.FindName('name').TranslatePoint([System.Windows.Point]::new(0, 0), $script:Page).Y
        Get-ColorUse $script:Page 'WarnBg' $script:Names | Should -BeNullOrEmpty
    }

    It 'Are those of the page shown, not of a collapsed one over it' {
        $pages = [System.Windows.Markup.XamlReader]::Parse(@"
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Grid x:Name="first"><Border x:Name="first_card" Background="White"/></Grid>
  <Grid x:Name="second"><Border x:Name="second_card" Background="White"/></Grid>
</Grid>
"@)
        $size = [System.Windows.Size]::new(200, 200)
        $middle = [System.Windows.Point]::new(100, 100)
        $pages.Measure($size)
        $pages.Arrange([System.Windows.Rect]::new($size))
        (Find-ElementAt $pages $middle).Name | Should -BeExactly 'second_card'
        $pages.FindName('second').Visibility = 'Collapsed'
        $pages.Measure($size)
        $pages.Arrange([System.Windows.Rect]::new($size))
        # What the plain hit test finds, and why it isn't used.
        [System.Windows.Media.VisualTreeHelper]::HitTest($pages, $middle).VisualHit.Name | Should -BeExactly 'second_card'
        (Find-ElementAt $pages $middle).Name | Should -BeExactly 'first_card'
        Find-ElementAt $pages ([System.Windows.Point]::new(500, 500)) | Should -BeNullOrEmpty
    }

    It 'Are none outside of any background of the theme''s' {
        Find-ColorPart $script:Page $script:Names | Should -BeNullOrEmpty
    }
}

Describe 'A tab of the main window, with the Couleurs window open' {
    BeforeAll {
        # The main window's own content and its page functions, from the main script's source. No window is shown.
        $main = Get-RepereScriptAst $script:RepereMainScript
        $xaml = $main.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and "$($node.Left)" -eq '$windowXaml' }, $true).Right.Expression.Value
        $holder = '<ContentControl xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"><ContentControl.Resources>{0}</ContentControl.Resources>{1}</ContentControl>'
        $script:HolderXaml = $holder
        $script:Holder = [System.Windows.Markup.XamlReader]::Parse($holder.Replace('{0}', $script:SharedResources).Replace('{1}', (Expand-Icon $xaml)))
        Set-BrushResource $script:Holder.Resources (Get-ThemeBrush 'Dark' $script:Presets.Repere)
        $script:TabNames = Get-BrushName $script:Holder.Resources
        $script:Holder.Measure([System.Windows.Size]::new(1200, 800))
        $script:Holder.Arrange([System.Windows.Rect]::new(0, 0, 1200, 800))
        $script:Holder.UpdateLayout()
        $script:win = [pscustomobject]@{ Content = $script:Holder.Content }
        $script:ColorPanel.Root = [System.Windows.Markup.XamlReader]::Parse($holder.Replace('{0}', $script:SharedResources).Replace('{1}', (Get-ColorPanelXaml)))
        function ConvertTo-Visibility([bool]$Visible) { if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed } }
        Mock Get-BrushName { , $script:TabNames }
        Add-ColorPickLayer
        $script:Tab = $script:Holder.FindName('tab_computers')
        function Invoke-TabEvent([string]$Name) {
            $routed = if ($Name -eq 'Click') { [System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent) }
                      else { $move = [System.Windows.Input.MouseEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0); $move.RoutedEvent = [System.Windows.Input.Mouse]::"${Name}Event"; $move }
            $script:Tab.RaiseEvent($routed)
        }
    }
    BeforeEach { $script:ColorPanel.Part = $null; $script:ColorPick.Layer.Visibility = 'Visible'; Clear-ColorPart }
    AfterAll {
        Remove-Variable win -Scope Script
        $script:ColorPanel.Root = $null
        $script:ColorPanel.Part = $null
        foreach ($key in @($script:ColorPick.Keys)) { $script:ColorPick[$key] = $null }
    }

    It 'Is outlined under the pointer, above the page' {
        Invoke-TabEvent 'MouseEnter'
        $script:ColorPick.Element.TemplatedParent | Should -Be $script:Tab
        $script:ColorPick.Outline.Visibility | Should -Be 'Visible'
        $script:ColorPick.Outline.Width | Should -Be $script:Tab.ActualWidth
        $script:ColorPick.Layer.ClipToBounds | Should -BeFalse
        Invoke-TabEvent 'MouseLeave'
        $script:ColorPick.Outline.Visibility | Should -Be 'Collapsed'
    }

    It 'Brings its colors up once clicked' {
        Invoke-TabEvent 'Click'
        $script:ColorPanel.Part | Should -Contain 'Selection'
        $script:ColorPanel.Part | Should -Contain 'AccentText'
    }

    It 'Is not the only button without a background to be a part: a choice not made is one, with what shows through it' {
        $page = [System.Windows.Markup.XamlReader]::Parse($script:HolderXaml.Replace('{0}', $script:SharedResources).Replace('{1}', @"
<Border xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" x:Name="behind" Background="{DynamicResource R.Bg}"><StackPanel Orientation="Horizontal">
  <RadioButton x:Name="chosen" Style="{StaticResource Toggle.Seg}" IsChecked="True" Content="a"/><RadioButton x:Name="other" Style="{StaticResource Toggle.Seg}" Content="b"/>
</StackPanel></Border>
"@))
        Set-BrushResource $page.Resources (Get-ThemeBrush 'Dark' $script:Presets.Repere)
        $names = [System.Collections.Generic.Dictionary[object, string]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
        foreach ($key in $script:ThemeColors.Keys) { $names[$page.Resources["R.$key"]] = $key }
        $page.Measure([System.Windows.Size]::new(400, 100))
        $page.Arrange([System.Windows.Rect]::new(0, 0, 400, 100))
        $page.UpdateLayout()
        foreach ($case in @(@('chosen', 'Accent', 'OnAccent'), @('other', 'Bg', 'Text'))) {
            $button = $page.FindName($case[0])
            $spot = $button.TranslatePoint([System.Windows.Point]::new($button.ActualWidth / 2, $button.ActualHeight / 2), $page)
            $part = Find-ColorPart (Find-ElementAt $page $spot) $names
            $part.TemplatedParent | Should -Be $button
            $colors = Get-PartColor $part $names
            $colors | Should -Contain $case[1]
            $colors | Should -Contain $case[2]
        }
    }

    It 'Leaves the whole window its outline, all of it below the title bar' {
        $bar = $script:Holder.FindName('title_bar').ActualHeight
        $script:ColorPick.Layer.Margin = [System.Windows.Thickness]::new(0, $bar, 0, 0)
        $script:Holder.UpdateLayout()
        Set-ColorPart $script:win.Content
        [System.Windows.Controls.Canvas]::GetTop($script:ColorPick.Outline) | Should -Be 0
        $script:ColorPick.Outline.Height | Should -Be (800 - $bar)
        $script:ColorPick.Outline.Width | Should -Be 1200
    }

    It 'Leaves the window to be chosen between the controls, where the hit test finds nothing' {
        $gap = [System.Windows.Point]::new(5, 400)
        Find-ElementAt $script:ColorPick.Content $gap | Should -BeNullOrEmpty
        Show-ColorPart $gap
        [object]::ReferenceEquals($script:ColorPick.Element, $script:win.Content) | Should -BeTrue
        $script:ColorPick.Outline.Visibility | Should -Be 'Visible'
        Select-ColorPart
        $script:ColorPanel.Part | Should -Contain 'Bg'
    }

    It 'Leaves the window''s background its marks, around the whole window' {
        Show-ColorUse 'Bg'
        try {
            $places = $script:ColorPick.Marks.Children[0].Data.Children
            $places.Count | Should -Be 1
            $places[0].Rect.Width | Should -Be 1196
            $places[0].Rect.Height | Should -Be 796
        }
        finally { Clear-ColorUse }
    }

    It 'Has no border''s color, its border having no width; a field has its text''s' {
        Get-ElementColor $script:Tab $script:TabNames | Should -Not -Contain 'Border'
        Get-ElementColor $script:Tab $script:TabNames | Should -Not -Contain 'Accent'
        Get-ElementColor $script:Holder.FindName('search_field') $script:TabNames | Should -Contain 'Border'
        Get-ElementColor $script:Holder.FindName('prefix') $script:TabNames | Should -Contain 'Text'
    }

    It 'Is only a tab when choosing by clicking is off' {
        $script:ColorPick.Layer.Visibility = 'Collapsed'
        Invoke-TabEvent 'MouseEnter'
        Invoke-TabEvent 'Click'
        $script:ColorPick.Element | Should -BeNullOrEmpty
        $script:ColorPanel.Part | Should -BeNullOrEmpty
    }
}

# Repère's look: the palettes, the themes (presets and the user's own), the icons, the shared styles and Paramètres'
# Apparence section (saved in %APPDATA%\Repere\apparence.json). A theme has an accent color and a light and a dark
# palette. Each preset has its own hand-tuned palettes and an accent for each of them; a theme of one's own starts from
# the neutral LightGrey and DarkGrey palettes, tinted toward its accent (Get-SchemePalette). WPF's Fluent theme
# (Application.ThemeMode) draws the controls left as they are: combo boxes, menus, scroll bars and tooltips. Its styles
# read its own colors directly, so they can't be recolored: the controls that show the palette or the accent get
# Repère's own styles instead, from the application's resources, which win over Fluent's and also reach the dialogs and
# menus.

# DarkGrey and LightGrey: neutral, for the themes of one's own. Every text color is at least 4.5:1 on Surface, Bg,
# Control and a selected row, and the status colors on their own backgrounds too (Faint, for placeholders and hints, is
# 3:1 or more). The presets' other palettes keep Repère's own steps from dark to light, each in its hue: Orque a step
# darker, Fjord a step lighter. Hover, press, BorderStrong and RowHover are mixed from the others the way the neutral palettes' are.
$script:Palettes = @{
    DarkGrey = [ordered]@{
        Bg = '#121212'; Chrome = '#181818'; Surface = '#1E1E1E'; Input = '#161616'
        Control = '#2A2A2A'; ControlHover = '#333333'; ControlPressed = '#242424'
        Border = '#383838'; BorderStrong = '#4D4D4D'
        Text = '#EDEDED'; Muted = '#A6A6A6'; Faint = '#7A7A7A'; RowHover = '#262626'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    LightGrey = [ordered]@{
        Bg = '#F4F4F5'; Chrome = '#FFFFFF'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#F2F2F3'; ControlPressed = '#E8E8EA'
        Border = '#DADADD'; BorderStrong = '#C2C2C7'
        Text = '#222225'; Muted = '#66666D'; Faint = '#8E8E95'; RowHover = '#F5F5F6'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    RepereDark = [ordered]@{
        Bg = '#16121C'; Chrome = '#1D1824'; Surface = '#241E2C'; Input = '#1A1520'
        Control = '#2E2738'; ControlHover = '#362E42'; ControlPressed = '#292232'
        Border = '#3B3247'; BorderStrong = '#50485C'
        Text = '#EEEAF3'; Muted = '#A69BB3'; Faint = '#7D7289'; RowHover = '#2A2333'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    RepereLight = [ordered]@{
        Bg = '#F6F4FA'; Chrome = '#FFFFFF'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#F2EFF6'; ControlPressed = '#EAE5F0'
        Border = '#DED7E8'; BorderStrong = '#C2BBCC'
        Text = '#241D2D'; Muted = '#685D76'; Faint = '#938A9F'; RowHover = '#F9F7FC'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    GraphiteDark = [ordered]@{
        Bg = '#141415'; Chrome = '#1A1A1C'; Surface = '#212123'; Input = '#171819'
        Control = '#2A2B2D'; ControlHover = '#323335'; ControlPressed = '#262628'
        Border = '#363739'; BorderStrong = '#4C4D4F'
        Text = '#EBECED'; Muted = '#A4A5A7'; Faint = '#7D7D7F'; RowHover = '#262729'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    GraphiteLight = [ordered]@{
        Bg = '#F4F4F5'; Chrome = '#E7E8E9'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#F0F0F1'; ControlPressed = '#E7E7E9'
        Border = '#DADADD'; BorderStrong = '#BEBEC1'
        Text = '#202123'; Muted = '#5D5F62'; Faint = '#888A8C'; RowHover = '#F7F7F8'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    OrqueDark = [ordered]@{
        Bg = '#05080A'; Chrome = '#0A0E11'; Surface = '#0F1418'; Input = '#070B0E'
        Control = '#171E22'; ControlHover = '#1E252A'; ControlPressed = '#13191D'
        Border = '#21292E'; BorderStrong = '#394145'
        Text = '#E9EDEF'; Muted = '#8D979D'; Faint = '#677075'; RowHover = '#141A1E'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    OrqueLight = [ordered]@{
        Bg = '#FFFFFF'; Chrome = '#FFFFFF'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#E2E5E7'; ControlPressed = '#D0D5D9'
        Border = '#B7BFC4'; BorderStrong = '#A0A7AC'
        Text = '#1D2124'; Muted = '#5D6468'; Faint = '#8E9295'; RowHover = '#FFFFFF'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    MarineDark = [ordered]@{
        Bg = '#0D1421'; Chrome = '#121A2A'; Surface = '#172133'; Input = '#101826'
        Control = '#1F2B40'; ControlHover = '#25334B'; ControlPressed = '#1B263A'
        Border = '#283751'; BorderStrong = '#3F4D65'
        Text = '#E6ECF8'; Muted = '#90A1C0'; Faint = '#6C7B96'; RowHover = '#1C273B'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    MarineLight = [ordered]@{
        Bg = '#F2F6FC'; Chrome = '#E6EDFB'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#ECF1F9'; ControlPressed = '#E0E8F5'
        Border = '#D0DBEF'; BorderStrong = '#B4BFD3'
        Text = '#162134'; Muted = '#4F5F7C'; Faint = '#7E8A9D'; RowHover = '#F6F9FD'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    FjordDark = [ordered]@{
        Bg = '#181F28'; Chrome = '#1E2630'; Surface = '#232D39'; Input = '#1B232C'
        Control = '#2B3746'; ControlHover = '#323F50'; ControlPressed = '#273240'
        Border = '#354456'; BorderStrong = '#4A5869'
        Text = '#E6EDF4'; Muted = '#9FAFC2'; Faint = '#7A8899'; RowHover = '#283341'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    FjordLight = [ordered]@{
        Bg = '#E5EAF0'; Chrome = '#D3DDE8'; Surface = '#F8FAFD'; Input = '#F8FAFD'
        Control = '#F8FAFD'; ControlHover = '#E7EEF7'; ControlPressed = '#DCE6F3'
        Border = '#CDDCEE'; BorderStrong = '#B1C0D2'
        Text = '#132232'; Muted = '#475D76'; Faint = '#728294'; RowHover = '#EBEFF4'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    LagonDark = [ordered]@{
        Bg = '#091718'; Chrome = '#0D1E20'; Surface = '#112527'; Input = '#0B1B1C'
        Control = '#172F32'; ControlHover = '#1C373B'; ControlPressed = '#142A2C'
        Border = '#1E3C40'; BorderStrong = '#365155'
        Text = '#E3EFF0'; Muted = '#88A7AB'; Faint = '#648083'; RowHover = '#152B2E'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    LagonLight = [ordered]@{
        Bg = '#F0F8F7'; Chrome = '#E1F1EE'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#E9F3F4'; ControlPressed = '#DBEBED'
        Border = '#C8E0E3'; BorderStrong = '#ACC4C7'
        Text = '#0A2528'; Muted = '#446A6E'; Faint = '#769194'; RowHover = '#F4FAF9'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    MousseDark = [ordered]@{
        Bg = '#101612'; Chrome = '#161D18'; Surface = '#1B241E'; Input = '#131A15'
        Control = '#232E27'; ControlHover = '#2A362E'; ControlPressed = '#1F2922'
        Border = '#2E3A32'; BorderStrong = '#445048'
        Text = '#E8EEEA'; Muted = '#96A59B'; Faint = '#717E76'; RowHover = '#202A23'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    MousseLight = [ordered]@{
        Bg = '#F3F7F3'; Chrome = '#E6F0E7'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#ECF2EE'; ControlPressed = '#E0EAE3'
        Border = '#CFDFD4'; BorderStrong = '#B3C3B8'
        Text = '#15251A'; Muted = '#516A59'; Faint = '#7F9185'; RowHover = '#F7F9F7'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    SableDark = [ordered]@{
        Bg = '#161410'; Chrome = '#1D1A16'; Surface = '#24211B'; Input = '#1A1713'
        Control = '#2E2A23'; ControlHover = '#36322A'; ControlPressed = '#29261F'
        Border = '#3B362E'; BorderStrong = '#504C44'
        Text = '#EEECE8'; Muted = '#A9A59B'; Faint = '#817D75'; RowHover = '#2A2620'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    SableLight = [ordered]@{
        Bg = '#F6F1E6'; Chrome = '#EFE7D6'; Surface = '#FEFCF7'; Input = '#FEFCF7'
        Control = '#FEFCF7'; ControlHover = '#F4EEE1'; ControlPressed = '#EEE5D4'
        Border = '#E5D9C1'; BorderStrong = '#C9BDA5'
        Text = '#2B1F04'; Muted = '#6E5C37'; Faint = '#94876C'; RowHover = '#F8F4EB'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    TerracottaDark = [ordered]@{
        Bg = '#181311'; Chrome = '#1F1916'; Surface = '#261F1C'; Input = '#1C1614'
        Control = '#312925'; ControlHover = '#3A302C'; ControlPressed = '#2C2420'
        Border = '#3F3430'; BorderStrong = '#544A46'
        Text = '#F0EBE9'; Muted = '#AA9E98'; Faint = '#827873'; RowHover = '#2D2521'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    TerracottaLight = [ordered]@{
        Bg = '#F9F4F1'; Chrome = '#F6E9E3'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#F6EFEB'; ControlPressed = '#F1E4DF'
        Border = '#E9D6CE'; BorderStrong = '#CDBAB2'
        Text = '#2D1C14'; Muted = '#775C4F'; Faint = '#9A877E'; RowHover = '#FBF7F5'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    FramboiseDark = [ordered]@{
        Bg = '#1A1115'; Chrome = '#22171C'; Surface = '#2A1D23'; Input = '#1E1419'
        Control = '#35262D'; ControlHover = '#3E2C35'; ControlPressed = '#302228'
        Border = '#433039'; BorderStrong = '#58464F'
        Text = '#F2E9ED'; Muted = '#B099A3'; Faint = '#88747D'; RowHover = '#312229'
        SuccessBg = '#17301F'; SuccessText = '#7ED9A8'; SuccessBorder = '#25543A'
        DangerBg = '#3D1E22'; DangerText = '#F59A9A'; DangerBorder = '#6A2E36'
        WarnBg = '#33280F'; WarnText = '#F2C46B'; WarnBorder = '#634B1C'
    }
    FramboiseLight = [ordered]@{
        Bg = '#F9F3F6'; Chrome = '#F6E7ED'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#F6EEF1'; ControlPressed = '#F0E4E9'
        Border = '#E8D5DD'; BorderStrong = '#CCB9C1'
        Text = '#2C1B23'; Muted = '#715562'; Faint = '#96838C'; RowHover = '#FBF7F9'
        SuccessBg = '#E2F4EA'; SuccessText = '#1F6E43'; SuccessBorder = '#B8E0C9'
        DangerBg = '#FCE6E8'; DangerText = '#A3262E'; DangerBorder = '#F2BFC4'
        WarnBg = '#FFF1D6'; WarnText = '#9A5B00'; WarnBorder = '#F0D49A'
    }
    ContrasteDark = [ordered]@{
        Bg = '#000000'; Chrome = '#000000'; Surface = '#0A0A0A'; Input = '#000000'
        Control = '#141414'; ControlHover = '#616161'; ControlPressed = '#0F0F0F'
        Border = '#8A8A8A'; BorderStrong = '#FFFFFF'
        Text = '#FFFFFF'; Muted = '#D6D6D6'; Faint = '#B0B0B0'; RowHover = '#101010'
        SuccessBg = '#002B12'; SuccessText = '#7CFFB2'; SuccessBorder = '#7CFFB2'
        DangerBg = '#330000'; DangerText = '#FF8A8A'; DangerBorder = '#FF8A8A'
        WarnBg = '#332200'; WarnText = '#FFB347'; WarnBorder = '#FFB347'
    }
    ContrasteLight = [ordered]@{
        Bg = '#FFFFFF'; Chrome = '#FFFFFF'; Surface = '#FFFFFF'; Input = '#FFFFFF'
        Control = '#FFFFFF'; ControlHover = '#B7B7B7'; ControlPressed = '#898989'
        Border = '#4A4A4A'; BorderStrong = '#000000'
        Text = '#000000'; Muted = '#2E2E2E'; Faint = '#555555'; RowHover = '#FFFFFF'
        SuccessBg = '#FFFFFF'; SuccessText = '#0B5D2A'; SuccessBorder = '#0B5D2A'
        DangerBg = '#FFFFFF'; DangerText = '#A00000'; DangerBorder = '#A00000'
        WarnBg = '#FFFFFF'; WarnText = '#8A4B00'; WarnBorder = '#8A4B00'
    }
}

# How much of the accent goes into each color of the neutral palettes, for a « Teinté » background (Intense: 1.8 times
# as much, Neutre: none). Colors not listed (the white surfaces of the light theme, the status colors) stay as they are.
$script:TintAmounts = @{
    Dark  = @{ Bg = 0.07; Chrome = 0.07; Surface = 0.08; Input = 0.07; Control = 0.09; ControlHover = 0.1; ControlPressed = 0.08
               Border = 0.12; BorderStrong = 0.13; RowHover = 0.09; Text = 0.03; Muted = 0.08; Faint = 0.1 }
    Light = @{ Bg = 0.05; ControlHover = 0.05; ControlPressed = 0.08; Border = 0.12; BorderStrong = 0.14; RowHover = 0.04
               Text = 0.08; Muted = 0.12; Faint = 0.12 }
}
$script:Tints = [ordered]@{ Neutre = 0; 'Teinté' = 1; Intense = 1.8 }

# The presets, in the order shown. Accents: one per variant, each 3:1 or more against its background and 4.5:1 or more
# with the text on it (white, or dark on the lighter dark-theme accents). Accent, the light one, is the color a copy of
# the preset starts from in the editor. Selections: the selected row, by mode, where the accent mixed in would be dull.
$script:Presets = [ordered]@{
    Repere     = @{ Name = 'Repère'; Accent = '#6A48F2'; Tint = 'Teinté'; Accents = @{ Light = '#6A48F2'; Dark = '#7553FF' }; Palettes = @{ Light = 'RepereLight'; Dark = 'RepereDark' } }
    Graphite   = @{ Name = 'Graphite'; Accent = '#2C2E33'; Tint = 'Neutre'; Accents = @{ Light = '#2C2E33'; Dark = '#E4E5E9' }; Palettes = @{ Light = 'GraphiteLight'; Dark = 'GraphiteDark' }; Selections = @{ Light = '#DADBDD'; Dark = '#38393C' } }
    Orque      = @{ Name = (Tr 'Orque'); Accent = '#0A6A96'; Tint = 'Neutre'; Accents = @{ Light = '#0A6A96'; Dark = '#0E78A8' }; Palettes = @{ Light = 'OrqueLight'; Dark = 'OrqueDark' }; Selections = @{ Light = '#CBE8F5' } }
    Marine     = @{ Name = (Tr 'Marine'); Accent = '#1F5CCC'; Tint = 'Intense'; Accents = @{ Light = '#1F5CCC'; Dark = '#2F6BE8' }; Palettes = @{ Light = 'MarineLight'; Dark = 'MarineDark' }; Selections = @{ Light = '#CFDFFB' } }
    Fjord      = @{ Name = 'Fjord'; Accent = '#3F6592'; Tint = 'Teinté'; Accents = @{ Light = '#3F6592'; Dark = '#4E79AD' }; Palettes = @{ Light = 'FjordLight'; Dark = 'FjordDark' }; Selections = @{ Light = '#C4D6EB' } }
    Lagon      = @{ Name = (Tr 'Lagon'); Accent = '#0B7A68'; Tint = 'Teinté'; Accents = @{ Light = '#0B7A68'; Dark = '#0C8272' }; Palettes = @{ Light = 'LagonLight'; Dark = 'LagonDark' }; Selections = @{ Light = '#C8E8E0' } }
    Mousse     = @{ Name = (Tr 'Mousse'); Accent = '#2F7A3E'; Tint = 'Teinté'; Accents = @{ Light = '#2F7A3E'; Dark = '#34834A' }; Palettes = @{ Light = 'MousseLight'; Dark = 'MousseDark' }; Selections = @{ Light = '#D1E8D5' } }
    Sable      = @{ Name = (Tr 'Sable'); Accent = '#8F5E0B'; Tint = 'Teinté'; Accents = @{ Light = '#8F5E0B'; Dark = '#E2A93F' }; Palettes = @{ Light = 'SableLight'; Dark = 'SableDark' }; Selections = @{ Light = '#EADDC1'; Dark = '#463819' } }
    Terracotta = @{ Name = 'Terracotta'; Accent = '#BC4718'; Tint = 'Teinté'; Accents = @{ Light = '#BC4718'; Dark = '#C54A1A' }; Palettes = @{ Light = 'TerracottaLight'; Dark = 'TerracottaDark' }; Selections = @{ Light = '#F3DACE' } }
    Framboise  = @{ Name = (Tr 'Framboise'); Accent = '#BE1F63'; Tint = 'Teinté'; Accents = @{ Light = '#BE1F63'; Dark = '#D4316F' }; Palettes = @{ Light = 'FramboiseLight'; Dark = 'FramboiseDark' }; Selections = @{ Light = '#F2D5DF' } }
    Contraste  = @{ Name = (Tr 'Contraste élevé'); Accent = '#0037A8'; Tint = 'Neutre'; Accents = @{ Light = '#0037A8'; Dark = '#5CC8FF' }; Palettes = @{ Light = 'ContrasteLight'; Dark = 'ContrasteDark' } }
}
# Presets that were renamed or removed, and the one a saved choice of them now opens on.
$script:RenamedPresets = @{ Ocean = 'Marine'; Foret = 'Mousse'; Braise = 'Terracotta'; Rose = 'Framboise'; Iris = 'Repere' }
# The colors a theme of one's own can set in each mode (its Colors.Light and Colors.Dark, by key), in the groups of the
# editor's Couleurs table. One left out comes from the quick settings, the accent and the Fond; one set is used as it
# is, and those mixed from it follow unless they're set too (Set-ThemeColor, Get-ThemeBrush).
$script:ThemeColorGroups = [ordered]@{
    (Tr 'Fenêtre et listes')           = 'Bg', 'Chrome', 'Surface', 'RowHover', 'Selection', 'SelectionHover'
    (Tr 'Texte')                       = 'Text', 'Muted', 'Faint'
    (Tr 'Boutons, champs et bordures') = 'Control', 'ControlHover', 'ControlPressed', 'Input', 'Border', 'BorderStrong'
    'Accent'                           = 'Accent', 'AccentHover', 'AccentPressed', 'AccentText', 'OnAccent'
    (Tr 'États')                       = 'SuccessBg', 'SuccessText', 'SuccessBorder', 'WarnBg', 'WarnText', 'WarnBorder', 'DangerBg', 'DangerText', 'DangerBorder'
}
# The groups' names in the Couleurs window, in the same order: short, for the five to fit on one line.
$script:ThemeColorTabs = (Tr 'Fenêtre'), (Tr 'Texte'), (Tr 'Boutons'), 'Accent', (Tr 'États')
$script:ThemeColors = [ordered]@{
    Bg = (Tr 'Fond de la fenêtre'); Chrome = (Tr 'Barre de titre'); Surface = (Tr 'Listes et cartes'); RowHover = (Tr 'Ligne survolée')
    Selection = (Tr 'Ligne sélectionnée'); SelectionHover = (Tr 'Ligne sélectionnée survolée')
    Text = (Tr 'Texte'); Muted = (Tr 'Texte secondaire'); Faint = (Tr 'Texte discret')
    Control = (Tr 'Boutons'); ControlHover = (Tr 'Boutons survolés'); ControlPressed = (Tr 'Boutons enfoncés'); Input = (Tr 'Champs de saisie')
    Border = (Tr 'Bordures'); BorderStrong = (Tr 'Bordures marquées')
    Accent = 'Accent'; AccentHover = (Tr 'Accent survolé'); AccentPressed = (Tr 'Accent enfoncé'); AccentText = (Tr "Texte couleur d'accent"); OnAccent = (Tr "Texte sur l'accent")
    SuccessBg = (Tr 'Succès : fond'); SuccessText = (Tr 'Succès : texte'); SuccessBorder = (Tr 'Succès : bordure')
    WarnBg = (Tr 'Avertissement : fond'); WarnText = (Tr 'Avertissement : texte'); WarnBorder = (Tr 'Avertissement : bordure')
    DangerBg = (Tr 'Erreur : fond'); DangerText = (Tr 'Erreur : texte'); DangerBorder = (Tr 'Erreur : bordure')
}
# How many themes of their own a user can keep (two rows of the gallery).
$script:MaxCustomThemes = 8

# Outline icons on a 24-unit grid, drawn with a 2-unit round stroke in the text color around them.
$script:Icons = @{
    search = 'M4,11 A7,7 0 1 1 18,11 A7,7 0 1 1 4,11 Z M20,20 L16,16'
    monitor = 'M5,4 H19 A2,2 0 0 1 21,6 V14 A2,2 0 0 1 19,16 H5 A2,2 0 0 1 3,14 V6 A2,2 0 0 1 5,4 Z M8,20 H16 M12,16 V20'
    activity = 'M3,12 H7 L10,5 L14,19 L17,12 H21'
    ban = 'M3,12 A9,9 0 1 1 21,12 A9,9 0 1 1 3,12 Z M5.7,5.7 L18.3,18.3'
    checkcircle = 'M3,12 A9,9 0 1 1 21,12 A9,9 0 1 1 3,12 Z M8,12.5 L11,15.5 L16.5,9'
    check = 'M5,12.5 L10,17.5 L19,7.5'
    pencil = 'M4,20 H8 L19,9 A2.83,2.83 0 0 0 15,5 L4,16 Z M13.5,6.5 L17.5,10.5'
    lock = 'M6,11 H18 A2,2 0 0 1 20,13 V19 A2,2 0 0 1 18,21 H6 A2,2 0 0 1 4,19 V13 A2,2 0 0 1 6,11 Z M8,11 V7 A4,4 0 0 1 16,7 V11 M12,15 V17'
    key = 'M3,15.5 A4.5,4.5 0 1 1 12,15.5 A4.5,4.5 0 1 1 3,15.5 Z M10.7,12.3 L20,3 M15.5,7.5 L18.5,10.5 M18,5 L21,8'
    copy = 'M11,8 H18 A2,2 0 0 1 20,10 V18 A2,2 0 0 1 18,20 H11 A2,2 0 0 1 9,18 V10 A2,2 0 0 1 11,8 Z M15,8 V6 A2,2 0 0 0 13,4 H6 A2,2 0 0 0 4,6 V13 A2,2 0 0 0 6,15 H9'
    trash = 'M4,7 H20 M10,11 V17 M14,11 V17 M6,7 L7,19 A2,2 0 0 0 9,21 H15 A2,2 0 0 0 17,19 L18,7 M9,7 V4 A1,1 0 0 1 10,3 H14 A1,1 0 0 1 15,4 V7'
    chevron = 'M6,9 L12,15 L18,9'
    filter = 'M4,5 H20 L14,12.5 V19 L10,17 V12.5 Z'
    palette = 'M12,3 A9,9 0 1 0 12,21 A1.8,1.8 0 0 0 13.5,18.2 A1.8,1.8 0 0 1 15,15.5 H17 A4,4 0 0 0 21,11.5 C21,6.8 17,3 12,3 Z M7.5,11 L7.51,11 M10,7 L10.01,7 M15,7 L15.01,7'
    user = 'M8,7 A4,4 0 1 1 16,7 A4,4 0 1 1 8,7 Z M4,21 V20 A6,6 0 0 1 10,14 H14 A6,6 0 0 1 20,20 V21'
    userplus = 'M5,7 A4,4 0 1 1 13,7 A4,4 0 1 1 5,7 Z M2,21 V19 A4,4 0 0 1 6,15 H12 A4,4 0 0 1 16,19 V21 M19,8 V14 M22,11 H16'
    userminus = 'M5,7 A4,4 0 1 1 13,7 A4,4 0 1 1 5,7 Z M2,21 V19 A4,4 0 0 1 6,15 H12 A4,4 0 0 1 16,19 V21 M22,11 H16'
    folder = 'M3,7 A2,2 0 0 1 5,5 H9 L11,7 H19 A2,2 0 0 1 21,9 V17 A2,2 0 0 1 19,19 H5 A2,2 0 0 1 3,17 Z'
    file = 'M14,3 V7 A1,1 0 0 0 15,8 H19 M17,21 H7 A2,2 0 0 1 5,19 V5 A2,2 0 0 1 7,3 H14 L19,8 V19 A2,2 0 0 1 17,21 Z M9,13 H15 M9,17 H15'
    sliders = 'M4,6 H13 M17,6 H20 M15,4 V8 M4,12 H7 M11,12 H20 M9,10 V14 M4,18 H11 M15,18 H20 M13,16 V20'
    sun = 'M8,12 A4,4 0 1 1 16,12 A4,4 0 1 1 8,12 Z M12,2.5 V4.5 M12,19.5 V21.5 M2.5,12 H4.5 M19.5,12 H21.5 M5.3,5.3 L6.7,6.7 M17.3,17.3 L18.7,18.7 M5.3,18.7 L6.7,17.3 M17.3,6.7 L18.7,5.3'
    contrast = 'M3,12 A9,9 0 1 1 21,12 A9,9 0 1 1 3,12 Z M12,3 V21 M12,7.5 H19.5 M12,12 H21 M12,16.5 H19.5'
    moon = 'M20,14.5 A8.5,8.5 0 1 1 9.5,4 A6.5,6.5 0 0 0 20,14.5 Z'
    plus = 'M12,5 V19 M5,12 H19'
    plusminus = 'M12,3 V13 M7,8 H17 M7,19 H17'
    back = 'M19,12 H5 M11,6 L5,12 L11,18'
    monitorcheck = 'M12,16 H4 A1,1 0 0 1 3,15 V5 A1,1 0 0 1 4,4 H20 A1,1 0 0 1 21,5 V12.5 M7,20 H11 M9,16 V20 M15,19 L17,21 L21,17'
    monitoroff = 'M8,4 H20 A1,1 0 0 1 21,5 V15 A1,1 0 0 1 20,16 M16,16 H4 A1,1 0 0 1 3,15 V5 A1,1 0 0 1 4,4 M7,20 H17 M9,16 V20 M15,16 V20 M3,3 L21,21'
    users ='M15,20 V18.5 A3.5,3.5 0 0 0 11.5,15 H5.5 A3.5,3.5 0 0 0 2,18.5 V20 M5,8 A3.5,3.5 0 1 1 12,8 A3.5,3.5 0 1 1 5,8 Z M17,15.3 A3.5,3.5 0 0 1 22,18.5 V20 M15.5,4.7 A3.5,3.5 0 0 1 15.5,11.3'
    power = 'M12,3 V12 M17.66,6.34 A8,8 0 1 1 6.34,6.34'
    terminal = 'M4,7 L9,12 L4,17 M12,18 H20'
    network = 'M17,16 H21 A1,1 0 0 1 22,17 V21 A1,1 0 0 1 21,22 H17 A1,1 0 0 1 16,21 V17 A1,1 0 0 1 17,16 Z M3,16 H7 A1,1 0 0 1 8,17 V21 A1,1 0 0 1 7,22 H3 A1,1 0 0 1 2,21 V17 A1,1 0 0 1 3,16 Z M10,2 H14 A1,1 0 0 1 15,3 V7 A1,1 0 0 1 14,8 H10 A1,1 0 0 1 9,7 V3 A1,1 0 0 1 10,2 Z M5,16 V13 A1,1 0 0 1 6,12 H18 A1,1 0 0 1 19,13 V16 M12,12 V8'
    server = 'M5,4 H19 A1,1 0 0 1 20,5 V9 A1,1 0 0 1 19,10 H5 A1,1 0 0 1 4,9 V5 A1,1 0 0 1 5,4 Z M5,14 H19 A1,1 0 0 1 20,15 V19 A1,1 0 0 1 19,20 H5 A1,1 0 0 1 4,19 V15 A1,1 0 0 1 5,14 Z M8,7 H8.01 M8,17 H8.01'
    list = 'M9,6 H20 M9,12 H20 M9,18 H20 M4.5,6 H4.51 M4.5,12 H4.51 M4.5,18 H4.51'
    xcircle = 'M3,12 A9,9 0 1 1 21,12 A9,9 0 1 1 3,12 Z M15,9 L9,15 M9,9 L15,15'
    columns ='M5,4 H19 A1,1 0 0 1 20,5 V19 A1,1 0 0 1 19,20 H5 A1,1 0 0 1 4,19 V5 A1,1 0 0 1 5,4 Z M9.5,4 V20 M14.5,4 V20'
    move = 'M3,7 A2,2 0 0 1 5,5 H9 L11,7 H19 A2,2 0 0 1 21,9 V17 A2,2 0 0 1 19,19 H5 A2,2 0 0 1 3,17 Z M8.5,13 H15.5 M13,10.5 L15.5,13 L13,15.5'
    cpu = 'M7,5 H17 A2,2 0 0 1 19,7 V17 A2,2 0 0 1 17,19 H7 A2,2 0 0 1 5,17 V7 A2,2 0 0 1 7,5 Z M9,9 H15 V15 H9 Z M9,2 V5 M15,2 V5 M9,19 V22 M15,19 V22 M2,9 H5 M2,15 H5 M19,9 H22 M19,15 H22'
    undo = 'M9,14 L5,10 L9,6 M5,10 H16 A4,4 0 1 1 16,18 H15'
    refresh = 'M21,12 A9,9 0 1 1 18.36,5.64 L21,8 M21,3 V8 H16'
    download = 'M21,15 V19 A2,2 0 0 1 19,21 H5 A2,2 0 0 1 3,19 V15 M7,10 L12,15 L17,10 M12,15 V3'
    settings = 'M10.325,4.317 c.426,-1.756 2.924,-1.756 3.35,0 a1.724,1.724 0 0 0 2.573,1.066 c1.543,-.94 3.31,.826 2.37,2.37 a1.724,1.724 0 0 0 1.065,2.572 c1.756,.426 1.756,2.924 0,3.35 a1.724,1.724 0 0 0 -1.066,2.573 c.94,1.543 -.826,3.31 -2.37,2.37 a1.724,1.724 0 0 0 -2.572,1.065 c-.426,1.756 -2.924,1.756 -3.35,0 a1.724,1.724 0 0 0 -2.573,-1.066 c-1.543,.94 -3.31,-.826 -2.37,-2.37 a1.724,1.724 0 0 0 -1.065,-2.572 c-1.756,-.426 -1.756,-2.924 0,-3.35 a1.724,1.724 0 0 0 1.066,-2.573 c-.94,-1.543 .826,-3.31 2.37,-2.37 c1,.608 2.296,.07 2.572,-1.065 Z M9,12 A3,3 0 1 0 15,12 A3,3 0 1 0 9,12 Z'
    keyboard = 'M4,6 H20 A2,2 0 0 1 22,8 V16 A2,2 0 0 1 20,18 H4 A2,2 0 0 1 2,16 V8 A2,2 0 0 1 4,6 Z M6,10 H6.01 M10,10 H10.01 M14,10 H14.01 M18,10 H18.01 M6,14 H6.01 M18,14 H18.01 M10,14 H14'
    history = 'M12,8 V12 L14,14 M3.05,11 A9,9 0 1 1 3.55,15 M3.05,20 V15 H8.05'
    screenshare = 'M21,12 V15 A1,1 0 0 1 20,16 H4 A1,1 0 0 1 3,15 V5 A1,1 0 0 1 4,4 H13 M7,20 H17 M9,16 V20 M15,16 V20 M17,4 H21 V8 M16,9 L21,4'
    harddrive = 'M22,12 H2 M5.45,5.11 L2,12 V18 A2,2 0 0 0 4,20 H20 A2,2 0 0 0 22,18 V12 L18.55,5.11 A2,2 0 0 0 16.76,4 H7.24 A2,2 0 0 0 5.45,5.11 Z M6,16 H6.01 M10,16 H10.01'
    drivelock = 'M10,15 H4 A2,2 0 0 1 2,13 V6 A2,2 0 0 1 4,4 H20 A2,2 0 0 1 22,6 V8 M6,9.5 H6.01 M13,15 H21 A1,1 0 0 1 22,16 V21 A1,1 0 0 1 21,22 H13 A1,1 0 0 1 12,21 V16 A1,1 0 0 1 13,15 Z M14.5,15 V13 A2.5,2.5 0 0 1 19.5,13 V15'
    info = 'M3,12 A9,9 0 1 1 21,12 A9,9 0 1 1 3,12 Z M12,16 V12 M12,8 H12.01'
    x = 'M18,6 L6,18 M6,6 L18,18'
    warning = 'M10.27,4 L2.27,18 A2,2 0 0 0 4,21 H20 A2,2 0 0 0 21.73,18 L13.73,4 A2,2 0 0 0 10.27,4 Z M12,9 V13 M12,17 H12.01'
    calendar = 'M8,2 V6 M16,2 V6 M3,10 H21 M5,4 H19 A2,2 0 0 1 21,6 V20 A2,2 0 0 1 19,22 H5 A2,2 0 0 1 3,20 V6 A2,2 0 0 1 5,4 Z'
    unlock = 'M5,11 H19 A2,2 0 0 1 21,13 V20 A2,2 0 0 1 19,22 H5 A2,2 0 0 1 3,20 V13 A2,2 0 0 1 5,11 Z M7,11 V7 A5,5 0 0 1 16.9,6'
    password = 'M4,7 H20 A2,2 0 0 1 22,9 V15 A2,2 0 0 1 20,17 H4 A2,2 0 0 1 2,15 V9 A2,2 0 0 1 4,7 Z M12,12 H12.01 M17,12 H17.01 M7,12 H7.01'
    eye = 'M2,12 C4.5,7 8,5 12,5 C16,5 19.5,7 22,12 C19.5,17 16,19 12,19 C8,19 4.5,17 2,12 Z M9,12 A3,3 0 1 0 15,12 A3,3 0 1 0 9,12 Z'
    eyeoff = 'M2,12 C4.5,7 8,5 12,5 C16,5 19.5,7 22,12 C19.5,17 16,19 12,19 C8,19 4.5,17 2,12 Z M9,12 A3,3 0 1 0 15,12 A3,3 0 1 0 9,12 Z M3,3 L21,21'
    layers = 'M12,4 L4,8 L12,12 L20,8 Z M4,12 L12,16 L20,12 M4,16 L12,20 L20,16'
    open = 'M14,4 H20 V10 M20,4 L11,13 M18,14 V19 A1,1 0 0 1 17,20 H5 A1,1 0 0 1 4,19 V7 A1,1 0 0 1 5,6 H10'
    pin = 'M12,17 V22 M5,17 H19 V15.24 A2,2 0 0 0 17.89,13.45 L16.11,12.55 A2,2 0 0 1 15,10.76 V6 H16 A2,2 0 0 0 16,2 H8 A2,2 0 0 0 8,6 H9 V10.76 A2,2 0 0 1 7.89,12.55 L6.11,13.45 A2,2 0 0 0 5,15.24 Z'
    pinoff = 'M2,2 L22,22 M12,17 V22 M9,9 V10.76 A2,2 0 0 1 7.89,12.55 L6.11,13.45 A2,2 0 0 0 5,15.24 V17 H17 M15,9.34 V6 H16 A2,2 0 0 0 16,2 H7.89'
}

$script:AppearancePath = Get-SettingPath 'apparence.json'
# Scheme: the theme's key, a preset's or one of CustomThemes' Id (c1, c2…). Columns and the other …Columns: a grid's
# columns as the user left them (each a Key, Visible, Width, Unit and Index), $null until they're changed.
# DhcpRailWidth: 0 until it's changed. FoldedDhcpServers: by DNS name, lower case. FoldedSections: the cards folded in a
# Propriétés window, by key. HiddenColumnFilters: the pages whose Filtres button is off.
$script:Appearance = @{ Theme = 'Système'; Scheme = 'Repere'; CustomThemes = [System.Collections.Generic.List[object]]::new(); Columns = $null
                        UserColumns = $null; GroupColumns = $null; DhcpLeaseColumns = $null; DhcpReservationColumns = $null; DhcpRailWidth = 0.0; FoldedDhcpServers = @(); FoldedSections = @(); HiddenColumnFilters = @()
                        FontFamily = 'Segoe UI'; TextScale = 1.0; FontWeight = 'SemiBold'; Density = 'Normale' }
# Ordinary text is semi-bold by default, Windows' regular weight being thin on screen. Names and labels (Strong) and
# titles (Title) go one step further, so they keep standing out.
$script:FontWeights = [ordered]@{
    SemiBold = @{ Label = 'Normale'; Text = 'SemiBold'; Strong = 'Bold'; Title = 'Bold' }
    Bold     = @{ Label = 'Grasse'; Text = 'Bold'; Strong = 'Black'; Title = 'Black' }
}
# Each its name and its family: Windows' own, then those shipped in fonts\ (OFL licences beside them), loaded from there
# so that nothing has to be installed. One this computer doesn't have (Segoe UI Variable before Windows 11) isn't
# offered.
$script:FontChoices = [ordered]@{
    'Segoe UI' = 'Segoe UI'; 'Segoe UI Variable' = 'Segoe UI Variable Text'; Calibri = 'Calibri'; Verdana = 'Verdana'
    Tahoma = 'Tahoma'; Bahnschrift = 'Bahnschrift'; Consolas = 'Consolas'; 'Atkinson Hyperlegible Next' = 'Atkinson Hyperlegible Next'
    Inter = 'Inter'; 'JetBrains Mono' = 'JetBrains Mono'; 'Cascadia Mono' = 'Cascadia Mono'
}
$script:FontFolder = Join-Path $PSScriptRoot 'fonts'
$script:FontFamilies = $null
# A scale of every window's content: its text, icons and spacing.
$script:TextScales = [ordered]@{ Normale = 1.0; Grande = 1.15; 'Très grande' = 1.3 }
# The height of the grids' rows (Row) and headers (Header), of the search row's fields and buttons (Bar) and of the
# other buttons and fields (Control), the vertical padding of buttons (Button) and list items (Item), and the gaps above
# the action bar, the search row and the results' bar (Gaps) and around the status line (Status). Widths stay as they
# are, so the action bar's labels fit; the text keeps its size (TextScales). Id names its toggle (density_<Id>).
$script:Densities = [ordered]@{
    Compacte = @{ Id = 'compact'; Note = (Tr 'Lignes de 32 px'); Row = 32; Header = 32; Bar = 32; Control = 30; Button = 3; Item = 4; Gaps = 10, 8, 12, 6; Status = 5 }
    Normale  = @{ Id = 'normal'; Note = (Tr 'Lignes de 40 px'); Row = 40; Header = 38; Bar = 38; Control = 34; Button = 6; Item = 7; Gaps = 14, 12, 16, 8; Status = 8 }
    'Aérée'  = @{ Id = 'airy'; Note = (Tr 'Lignes de 48 px'); Row = 48; Header = 44; Bar = 44; Control = 40; Button = 9; Item = 10; Gaps = 18, 16, 20, 10; Status = 11 }
}
# Each by its own name, in every language, then the choice saved in parametres.json, '' for Windows's. It applies at the
# next launch.
$script:LanguageChoices = [ordered]@{ (Tr 'Langue de Windows') = ''; (Tr 'Français') = 'fr'; English = 'en' }
# One scale shared by every window, menu and tooltip, so a new size applies to all of them at once.
$script:UiScale = [System.Windows.Media.ScaleTransform]::new(1, 1)
# The variant the colors were last built for, so Système can follow Windows when the window is activated.
$script:CurrentVariant = $null
# What the text boxes' bitmap was last made for (Set-TextCache): its scale, '' for none.
$script:TextCacheKey = $null

#region Colors

function ConvertFrom-HexColor([string]$Hex) {
    $h = $Hex.TrimStart('#')
    [int[]]@([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
}

function Merge-Color([string]$From, [string]$To, [double]$Amount) {
    # $Amount of $To mixed into $From.
    $a = ConvertFrom-HexColor $From
    $b = ConvertFrom-HexColor $To
    '#' + ((0..2 | ForEach-Object { '{0:X2}' -f [int][Math]::Round($a[$_] + ($b[$_] - $a[$_]) * $Amount) }) -join '')
}

function Get-Contrast([string]$A, [string]$B) {
    # WCAG contrast ratio, from 1 to 21.
    $luminance = foreach ($hex in $A, $B) {
        $c = ConvertFrom-HexColor $hex | ForEach-Object {
            $v = $_ / 255
            if ($v -le 0.03928) { $v / 12.92 } else { [Math]::Pow(($v + 0.055) / 1.055, 2.4) }
        }
        0.2126 * $c[0] + 0.7152 * $c[1] + 0.0722 * $c[2]
    }
    ([Math]::Max($luminance[0], $luminance[1]) + 0.05) / ([Math]::Min($luminance[0], $luminance[1]) + 0.05)
}

function Get-ThemeAccent([string]$Accent, $Palette, [bool]$IsDark, [double]$Minimum = 3) {
    # Darkened on the light background, lightened on a dark one, just enough to stand out at 3:1, so selected rows and
    # focus borders don't vanish (7:1 in Contraste élevé).
    $against = if ($IsDark) { $Palette.Bg } else { $Palette.Surface }
    $toward = if ($IsDark) { '#FFFFFF' } else { '#000000' }
    $adjusted = $Accent
    for ($i = 1; $i -le 20 -and (Get-Contrast $adjusted $against) -lt $Minimum; $i++) { $adjusted = Merge-Color $Accent $toward ($i / 20) }
    $adjusted
}

function Get-ThemeColor($Spec, [string]$Variant) {
    # By key; empty for a preset, which has no Colors.
    $colors = if ($Spec -is [System.Collections.IDictionary]) { $Spec['Colors'] } elseif ($Spec.PSObject.Properties['Colors']) { $Spec.Colors }
    if ($colors -and $colors[$Variant]) { $colors[$Variant] } else { @{} }
}

function Set-ThemeColor($Palette, $Colors, [bool]$IsDark) {
    # A copy of the palette with a theme's own colors, and the shades mixed from them redone the way the presets' are.
    $p = [ordered]@{}
    foreach ($key in $Palette.Keys) { $p[$key] = $Palette[$key] }
    foreach ($key in $Colors.Keys) { if ($p.Contains($key)) { $p[$key] = $Colors[$key] } }
    # A shade is mixed again from a color it comes from that the theme sets, unless the theme sets the shade itself.
    $derive = { param([string]$Key, [string[]]$From) -not $Colors.Contains($Key) -and @($From | Where-Object { $Colors.Contains($_) }).Count -gt 0 }
    if (& $derive 'Chrome' 'Bg', 'Surface') { $p.Chrome = if ($IsDark) { Merge-Color $p.Bg $p.Surface 0.5 } else { $p.Surface } }
    if (& $derive 'ControlHover' 'Control', 'Border', 'Surface') { $p.ControlHover = Merge-Color $p.Control $p.Border $(if ($IsDark) { 0.65 } else { 0.4 }) }
    if (& $derive 'ControlPressed' 'Control', 'Border', 'Surface') {
        $p.ControlPressed = if ($IsDark) { Merge-Color $p.Control $p.Surface 0.5 } else { Merge-Color $p.Control $p.Border 0.65 }
    }
    if (& $derive 'BorderStrong' 'Border', 'Text') { $p.BorderStrong = Merge-Color $p.Border $p.Text $(if ($IsDark) { 0.12 } else { 0.15 }) }
    if (& $derive 'Faint' 'Muted', 'Surface') { $p.Faint = Merge-Color $p.Muted $p.Surface 0.3 }
    if (& $derive 'RowHover' 'Surface', 'Control', 'Bg') { $p.RowHover = if ($IsDark) { Merge-Color $p.Surface $p.Control 0.6 } else { Merge-Color $p.Surface $p.Bg 0.7 } }
    $p
}

function Get-SchemePalette($Spec, [string]$Variant) {
    # A preset's own, or the neutral one tinted toward the theme's accent, with the colors a theme of one's own sets.
    $colors = Get-ThemeColor $Spec $Variant
    # By key: a theme of one's own has no Palettes, nor Accents (Get-ThemeBrush).
    if ($Spec['Palettes']) { return $script:Palettes[$Spec['Palettes'][$Variant]] }
    # Contraste élevé: the preset's palette of that name, untinted, whatever the Fond.
    $base = if ($Spec['HighContrast']) { $script:Palettes["Contraste$Variant"] } elseif ($Variant -eq 'Dark') { $script:Palettes.DarkGrey } else { $script:Palettes.LightGrey }
    $strength = if ($Spec['HighContrast']) { 0 } else { $script:Tints[[string]$Spec.Tint] }
    $amounts = $script:TintAmounts[$Variant]
    $p = [ordered]@{}
    foreach ($key in $base.Keys) {
        $amount = [double]$amounts[$key] * $strength
        $p[$key] = if ($amount -gt 0) { Merge-Color $base[$key] $Spec.Accent $amount } else { $base[$key] }
    }
    # A tinted text that reads less well than 4.5:1 on the lists or the window's background goes back to the neutral
    # one; the secondary text is mixed toward the text until it reads, keeping its tint.
    $reads = { param([string]$Color) [Math]::Min((Get-Contrast $Color $p.Surface), (Get-Contrast $Color $p.Bg)) -ge 4.5 }
    if (-not (& $reads $p.Text)) { $p.Text = $base.Text }
    $muted = $p.Muted
    for ($i = 1; $i -le 10 -and -not (& $reads $p.Muted); $i++) { $p.Muted = Merge-Color $muted $p.Text ($i / 10) }
    if ($colors.Count) { $p = Set-ThemeColor $p $colors ($Variant -eq 'Dark') }
    $p
}

function Get-ThemeBrush([string]$Variant, $Spec) {
    # Palette and accent shades included, as R.<name> => hex.
    $isDark = $Variant -eq 'Dark'
    $p = Get-SchemePalette $Spec $Variant
    $own = Get-ThemeColor $Spec $Variant
    $source = if ($own.Contains('Accent')) { $own.Accent } elseif ($Spec['Accents']) { $Spec['Accents'][$Variant] } else { $Spec.Accent }
    # A mode's own accent, set in the editor's Couleurs, is used as typed by a theme saved since 0.13 (Exact), which
    # warns instead when it's hard to see. Any other is made visible in each mode.
    $Accent = if ($own.Contains('Accent') -and $Spec['Exact']) { $own.Accent } else { Get-ThemeAccent $source $p $isDark $(if ($Spec['HighContrast']) { 7 } else { 3 }) }
    $c = [ordered]@{}
    foreach ($key in $p.Keys) { $c[$key] = $p[$key] }
    $c.Accent = $Accent
    # The text on the accent: white, or dark when that reads better (a light custom accent), black when neither reads at
    # 4.5:1 (a mid-tone one; one of white and black always does).
    $c.OnAccent = if ($own.Contains('OnAccent')) { $own.OnAccent }
                  elseif ((Get-Contrast $Accent '#FFFFFF') -ge 4.5) { '#FFFFFF' }
                  elseif ((Get-Contrast $Accent '#17121C') -ge 4.5) { '#17121C' }
                  elseif ((Get-Contrast $Accent '#FFFFFF') -ge (Get-Contrast $Accent '#000000')) { '#FFFFFF' } else { '#000000' }
    # Hover and press darken the accent, or lighten it when darkening would make its text hard to read.
    foreach ($state in @{ Key = 'AccentHover'; Amount = 0.12 }, @{ Key = 'AccentPressed'; Amount = 0.18 }) {
        if ($own.Contains($state.Key)) { $c[$state.Key] = $own[$state.Key]; continue }
        $shade = Merge-Color $Accent '#000000' $state.Amount
        if ((Get-Contrast $shade $c.OnAccent) -lt 4.5) { $shade = Merge-Color $Accent '#FFFFFF' $state.Amount }
        $c[$state.Key] = $shade
    }
    # Accent-colored text is lightened or darkened until it reads on the surface.
    $text = $Accent
    $toward = if ($isDark) { '#FFFFFF' } else { '#000000' }
    for ($i = 1; $i -le 10 -and (Get-Contrast $text $p.Surface) -lt 4.5; $i++) { $text = Merge-Color $Accent $toward ($i / 10) }
    $c.AccentText = if ($own.Contains('AccentText')) { $own.AccentText } else { $text }
    # The selected row: the accent mixed into the surface, less of it when the text would read less than 4.5:1 there (a
    # light accent in the dark mode), down to 6 %. Not for a text that doesn't read on the surface itself (the theme's
    # own, which the editor warns of): the selection would only vanish.
    $start = if ($isDark) { 0.26 } else { 0.13 }
    $amount = $start
    if ((Get-Contrast $p.Text $p.Surface) -ge 4.5) {
        $steps = [Math]::Floor(($start - 0.06) / 0.04 + 1e-9)
        for ($step = 1; $step -le $steps -and (Get-Contrast $p.Text (Merge-Color $p.Surface $Accent $amount)) -lt 4.5; $step++) { $amount = $start - 0.04 * $step }
    }
    # A preset may set its own (Selections), where the mix would be dull.
    $set = if ($own.Contains('Selection')) { $own.Selection } elseif ($Spec['Selections']) { $Spec['Selections'][$Variant] }
    $c.Selection = if ($set) { $set } else { Merge-Color $p.Surface $Accent $amount }
    $c.SelectionHover = if ($own.Contains('SelectionHover')) { $own.SelectionHover }
                        elseif ($set) { Merge-Color $set $Accent 0.12 }
                        else { Merge-Color $p.Surface $Accent ($amount + $(if ($isDark) { 0.08 } else { 0.06 })) }

    $brushes = [ordered]@{}
    foreach ($key in $c.Keys) { $brushes["R.$key"] = $c[$key] }
    $brushes
}

function Get-SystemColorHex {
    # As #RRGGBB, for Get-HighContrastBrush.
    $sc = [System.Windows.SystemColors]
    $hex = { param($Color) '#{0:X2}{1:X2}{2:X2}' -f $Color.R, $Color.G, $Color.B }
    @{ Window = & $hex $sc::WindowColor; WindowText = & $hex $sc::WindowTextColor; GrayText = & $hex $sc::GrayTextColor
       Highlight = & $hex $sc::HighlightColor; HighlightText = & $hex $sc::HighlightTextColor; HotTrack = & $hex $sc::HotTrackColor }
}

function Get-HighContrastBrush($Brushes, [hashtable]$System) {
    # Each color replaced by Windows' own, by its role, when Windows' high contrast is on: whatever theme is chosen, the
    # user's contrast theme is what they asked to see. A state is told by its border and its text, as the contrast
    # themes do.
    $surface = $System.Window
    $text = $System.WindowText
    $role = @{ Accent = $System.Highlight; AccentHover = $System.Highlight; AccentPressed = $System.Highlight; OnAccent = $System.HighlightText
               AccentText = $System.HotTrack; Faint = $System.GrayText }
    $result = [ordered]@{}
    foreach ($key in $Brushes.Keys) {
        $name = $key -replace '^R\.', ''
        $result[$key] = if ($role.ContainsKey($name)) { $role[$name] }
                        elseif ($name -match '(Border|BorderStrong|Text|Muted)$') { $text }
                        else { $surface }
    }
    $result
}

# The theme being edited, which every window shows until the editor closes (Update-ThemeTrial). Spec: $null when none is.
# Variant: the mode it's edited in. Timer: keeps a slider's run from recoloring the windows at each step.
$script:ThemeTrial = @{ Spec = $null; Variant = $null; Timer = $null }

function Get-ShownBrush([string]$Variant, $Spec) {
    # In Windows' high contrast, the colors are Windows', whatever the theme.
    $brushes = Get-ThemeBrush $Variant $Spec
    if ([System.Windows.SystemParameters]::HighContrast) { $brushes = Get-HighContrastBrush $brushes (Get-SystemColorHex) }
    $brushes
}

function Set-BrushResource($Resources, $Brushes) {
    foreach ($key in $Brushes.Keys) {
        $brush = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($Brushes[$key]))
        $brush.Freeze()
        $Resources[$key] = $brush
    }
}

function Update-ThemeResource([string]$Scheme) {
    # -Scheme: a theme to show rather than the one chosen (Show-ThemePreview). Without it, the theme being edited goes
    # first.
    $variant = Get-ThemeVariant
    $spec = if ($Scheme) { Get-SchemeSpec $Scheme } elseif ($script:ThemeTrial.Spec) { $script:ThemeTrial.Spec } else { Get-SchemeSpec $script:Appearance.Scheme }
    $brushes = Get-ShownBrush $variant $spec
    $app = [System.Windows.Application]::Current
    $mode = if ($variant -eq 'Dark') { [System.Windows.ThemeMode]::Dark } else { [System.Windows.ThemeMode]::Light }
    if ($app.ThemeMode -ne $mode) { $app.ThemeMode = $mode }
    $fluent = Get-FluentAccent $brushes
    foreach ($key in $fluent.Keys) { $brushes[$key] = $fluent[$key] }
    Set-ThemeDictionary $app.Resources $brushes
    $script:CurrentVariant = $variant
}

# The theme's brushes, a dictionary merged into the application's resources.
$script:ThemeDictionary = $null

function Set-ThemeDictionary($Resources, $Brushes) {
    # All the brushes at once: WPF goes through every element of every window at each change of the application's
    # resources, so setting them one by one froze Repère for as many passes. Last, so that they win over Fluent's.
    $dictionary = [System.Windows.ResourceDictionary]::new()
    Set-BrushResource $dictionary $Brushes
    $merged = $Resources.MergedDictionaries
    $index = if ($script:ThemeDictionary) { $merged.IndexOf($script:ThemeDictionary) } else { -1 }
    if ($index -ge 0 -and $index -eq $merged.Count - 1) { $merged[$index] = $dictionary }
    else {
        if ($index -ge 0) { $merged.RemoveAt($index) }
        $merged.Add($dictionary)
    }
    $script:ThemeDictionary = $dictionary
}

function Get-FluentAccent($Brushes) {
    # Fluent's own controls (check boxes, radio buttons, sliders, toggles, the focused text box's border, list
    # selections, links) take Windows' accent color, not the theme's: their brushes are replaced at the application's
    # level, each by the theme's color for its role: brush => hex. They're found by their color in Fluent's dictionary,
    # which the replacements don't change: Windows' accent itself, or one of its shades.
    $app = [System.Windows.Application]::Current
    $replacements = [ordered]@{}
    $sc = [System.Windows.SystemColors]
    $shades = @($sc::AccentColor, $sc::AccentColorLight1, $sc::AccentColorLight2, $sc::AccentColorLight3, $sc::AccentColorDark1, $sc::AccentColorDark2, $sc::AccentColorDark3)
    # What's drawn on the accent: the tick of a check box, the dot of a radio button, a toggle's knob, an accent button's text.
    $onAccent = '^(CheckBoxCheckGlyphForeground(Pressed)?|RadioButtonCheckGlyphFill|ToggleSwitchKnobFillOn(PointerOver|Pressed)?|TextOnAccentFillColorPrimaryBrush|AccentButtonForeground(PointerOver|Pressed)?)$'
    $dictionaries = foreach ($dictionary in $app.Resources.MergedDictionaries) {
        if (-not [object]::ReferenceEquals($dictionary, $script:ThemeDictionary)) { $dictionary; $dictionary.MergedDictionaries }
    }
    foreach ($dictionary in $dictionaries) {
        foreach ($key in @($dictionary.Keys)) {
            # Reading a resource builds it: only a named one can be one of these brushes, so the styles, templates and
            # menus (keyed by type, or named so) aren't built just to be skipped, a tenth of a second at each change.
            if ($key -isnot [string] -or $key -match '(Style|Template|ContextMenu|FocusVisual)$') { continue }
            $brush = $dictionary[$key]
            if ($brush -isnot [System.Windows.Media.SolidColorBrush]) { continue }
            $name = "$key"
            $role = if ($name -match $onAccent) { 'R.OnAccent' }
                    elseif ($shades -notcontains $brush.Color) { continue }
                    elseif ($name -match 'ListBoxItem|DataGridRow') { 'R.Selection' }
                    elseif ($name -match '^AccentTextFill|Hyperlink') { 'R.AccentText' }
                    else { 'R.Accent' }
            $replacements[$key] = $Brushes[$role]
        }
    }
    $replacements
}

#endregion

#region Appearance settings

function Test-AccentColor([string]$Accent) {
    # Any #RRGGBB: one that's hard to see is made visible (Get-ThemeAccent), or the editor warns of it
    # (Update-EditorColor).
    $Accent -match '^#[0-9A-Fa-f]{6}\z'
}

function Get-SchemeSpec([string]$Key) {
    # Repère's when it no longer exists.
    if ($script:Presets.Contains($Key)) { return $script:Presets[$Key] }
    foreach ($theme in $script:Appearance.CustomThemes) {
        if ($theme.Id -eq $Key) { return $theme }
    }
    $script:Presets.Repere
}

# Every setting of apparence.json this version knows, those older ones wrote included (Accent, DarkStyle).
$script:AppearanceSettings = 'Theme', 'Scheme', 'CustomThemes', 'Columns', 'UserColumns', 'GroupColumns', 'DhcpLeaseColumns', 'DhcpReservationColumns', 'DhcpRailWidth', 'FoldedDhcpServers',
                             'FoldedSections', 'HiddenColumnFilters', 'FontFamily', 'FontWeight', 'TextScale', 'Density', 'Accent', 'DarkStyle'

function Read-Appearance {
    try {
        # Each $null when the file doesn't have it (an older or newer Repère wrote it).
        $saved = Read-JsonSetting $script:AppearancePath $script:AppearanceSettings
        if (-not $saved) { return }
        if ($saved.Theme -in 'Système', 'Clair', 'Sombre') { $script:Appearance.Theme = $saved.Theme }
        foreach ($theme in @($saved.CustomThemes | Where-Object { $_ } | Select-Object Id, Name, Accent, Tint, Colors, Exact, HighContrast, Base)) {
            if ("$($theme.Id)" -notmatch '^c\d+$' -or -not (Test-AccentColor $theme.Accent)) { continue }
            $entry = @{
                Id     = [string]$theme.Id
                Name   = if ("$($theme.Name)".Trim()) { "$($theme.Name)".Trim() } else { Tr 'Mon thème' }
                Accent = ([string]$theme.Accent).ToUpperInvariant()
                Tint   = if ($script:Tints.Contains([string]$theme.Tint)) { [string]$theme.Tint } else { 'Teinté' }
            }
            $colors = ConvertFrom-SavedThemeColor $theme.Colors
            if ($colors) { $entry.Colors = $colors }
            # Saved by the editor since 0.13: a mode's own accent is used as typed (Get-ThemeBrush).
            if ($theme.Exact -eq $true) { $entry.Exact = $true }
            if ($theme.HighContrast -eq $true) { $entry.HighContrast = $true }
            # The preset it was made from (Set-EditorBase).
            if ($script:Presets.Contains("$($theme.Base)")) { $entry.Base = "$($theme.Base)" }
            $script:Appearance.CustomThemes.Add($entry)
        }
        if ($saved.Columns) { $script:Appearance.Columns = @($saved.Columns) }
        if ($saved.UserColumns) { $script:Appearance.UserColumns = @($saved.UserColumns) }
        if ($saved.GroupColumns) { $script:Appearance.GroupColumns = @($saved.GroupColumns) }
        if ($saved.DhcpLeaseColumns) { $script:Appearance.DhcpLeaseColumns = @($saved.DhcpLeaseColumns) }
        if ($saved.DhcpReservationColumns) { $script:Appearance.DhcpReservationColumns = @($saved.DhcpReservationColumns) }
        $railWidth = 0.0
        if ([double]::TryParse("$($saved.DhcpRailWidth)", [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$railWidth) -and
            [double]::IsFinite($railWidth) -and $railWidth -gt 0) { $script:Appearance.DhcpRailWidth = $railWidth }
        if ($saved.FoldedDhcpServers) { $script:Appearance.FoldedDhcpServers = @($saved.FoldedDhcpServers | ForEach-Object { ([string]$_).ToLowerInvariant() }) }
        if ($saved.FoldedSections) { $script:Appearance.FoldedSections = @($saved.FoldedSections | ForEach-Object { [string]$_ }) }
        if ($saved.HiddenColumnFilters) { $script:Appearance.HiddenColumnFilters = @($saved.HiddenColumnFilters | ForEach-Object { [string]$_ }) }
        # A font that isn't offered stays Segoe UI; one no longer found is drawn in Segoe UI (Set-UiText).
        if ($script:FontChoices.Contains("$($saved.FontFamily)".Trim())) { $script:Appearance.FontFamily = "$($saved.FontFamily)".Trim() }
        if ($script:FontWeights.Contains([string]$saved.FontWeight)) { $script:Appearance.FontWeight = [string]$saved.FontWeight }
        $scale = 0.0
        if ([double]::TryParse("$($saved.TextScale)", [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$scale) -and
            @($script:TextScales.Values | Where-Object { [Math]::Abs($_ - $scale) -lt 0.001 }).Count) { $script:Appearance.TextScale = $scale }
        $density = @($script:Densities.Keys | Where-Object { $_ -eq "$($saved.Density)".Trim() })
        if ($density.Count) { $script:Appearance.Density = $density[0] }
        if ($saved.Scheme) {
            # A renamed preset opens on its new name; a theme that no longer exists falls back to Repère's.
            $key = [string]$saved.Scheme
            if ($script:RenamedPresets.Contains($key)) { $key = $script:RenamedPresets[$key] }
            if ($script:Presets.Contains($key) -or @($script:Appearance.CustomThemes | Where-Object { $_.Id -eq $key }).Count) {
                $script:Appearance.Scheme = $key
            }
        }
        elseif ($saved.Accent) {
            # Settings from before the themes: an accent (a preset's name or #RRGGBB) and a dark style (Violet or Gris).
            $presetOf = @{ Violet = 'Repere'; Bleu = 'Marine'; Sarcelle = 'Lagon'; Vert = 'Mousse'; Orange = 'Terracotta'; Rose = 'Framboise'; Graphite = 'Graphite' }
            $accent = [string]$saved.Accent
            $hex = if ($presetOf.Contains($accent)) { $script:Presets[$presetOf[$accent]].Accent } elseif (Test-AccentColor $accent) { $accent.ToUpperInvariant() }
            if ($saved.DarkStyle -eq 'Gris' -and $accent -ne 'Graphite' -and $hex) {
                $script:Appearance.Scheme = Add-CustomTheme (Tr 'Gris') $hex 'Neutre'
            }
            elseif ($presetOf.Contains($accent)) {
                $script:Appearance.Scheme = $presetOf[$accent]
            }
            elseif ($hex) {
                $script:Appearance.Scheme = Add-CustomTheme (Tr 'Personnalisé') $hex 'Teinté'
            }
        }
    }
    catch {
        # A value that isn't what this version expects: keep the defaults from there.
        Write-Verbose "Default appearance: $_"
    }
}

function ConvertFrom-SavedThemeColor($Saved) {
    # Per mode, only the colors known, each a #RRGGBB. $null when none is left.
    $colors = @{}
    if ($Saved) { $Saved = $Saved | Select-Object Light, Dark }
    foreach ($variant in 'Light', 'Dark') {
        $set = @{}
        if ($Saved -and $Saved.$variant) {
            foreach ($property in $Saved.$variant.PSObject.Properties) {
                if ($script:ThemeColors.Contains($property.Name) -and (Test-AccentColor "$($property.Value)")) { $set[$property.Name] = "$($property.Value)".ToUpperInvariant() }
            }
        }
        if ($set.Count) { $colors[$variant] = $set }
    }
    if ($colors.Count) { $colors }
}

function Add-CustomTheme([string]$Name, [string]$Accent, [string]$Tint, $Colors, [switch]$Exact) {
    # Returns its Id. -Exact: saved by the editor, whose colors of one's own are used as typed.
    $numbers = @($script:Appearance.CustomThemes | ForEach-Object { [int]$_.Id.Substring(1) })
    $id = 'c' + ((@($numbers + 0) | Measure-Object -Maximum).Maximum + 1)
    $theme = @{ Id = $id; Name = $Name; Accent = $Accent; Tint = $Tint }
    if ($Colors -and $Colors.Count) { $theme.Colors = $Colors }
    if ($Exact) { $theme.Exact = $true }
    $script:Appearance.CustomThemes.Add($theme)
    $id
}

function Save-Appearance {
    $settings = [ordered]@{
        Theme = $script:Appearance.Theme; Scheme = $script:Appearance.Scheme; CustomThemes = @($script:Appearance.CustomThemes)
    }
    if ($script:Appearance.Columns) { $settings.Columns = @($script:Appearance.Columns) }
    if ($script:Appearance.UserColumns) { $settings.UserColumns = @($script:Appearance.UserColumns) }
    if ($script:Appearance.GroupColumns) { $settings.GroupColumns = @($script:Appearance.GroupColumns) }
    if ($script:Appearance.DhcpLeaseColumns) { $settings.DhcpLeaseColumns = @($script:Appearance.DhcpLeaseColumns) }
    if ($script:Appearance.DhcpReservationColumns) { $settings.DhcpReservationColumns = @($script:Appearance.DhcpReservationColumns) }
    if ($script:Appearance.DhcpRailWidth) { $settings.DhcpRailWidth = $script:Appearance.DhcpRailWidth }
    if (@($script:Appearance.FoldedDhcpServers).Count) { $settings.FoldedDhcpServers = @($script:Appearance.FoldedDhcpServers) }
    if (@($script:Appearance.FoldedSections).Count) { $settings.FoldedSections = @($script:Appearance.FoldedSections) }
    if (@($script:Appearance.HiddenColumnFilters).Count) { $settings.HiddenColumnFilters = @($script:Appearance.HiddenColumnFilters) }
    # Only when changed: settings saved with the defaults stay as they were.
    if ($script:Appearance.FontFamily -ne 'Segoe UI') { $settings.FontFamily = $script:Appearance.FontFamily }
    if ($script:Appearance.TextScale -ne 1.0) { $settings.TextScale = $script:Appearance.TextScale }
    if ($script:Appearance.FontWeight -ne 'SemiBold') { $settings.FontWeight = $script:Appearance.FontWeight }
    if ($script:Appearance.Density -ne 'Normale') { $settings.Density = $script:Appearance.Density }
    # Deep enough for a theme's own colors: CustomThemes, a theme, Colors, a mode, a color. What a newer Repère saved is
    # kept; a setting back to its default goes.
    Save-JsonSetting $script:AppearancePath $settings -Depth 6 -Merge -Known $script:AppearanceSettings
}

function Get-ThemeVariant([switch]$Chosen) {
    # 'Light' or 'Dark'. Système reads Windows' setting for apps. In high contrast, the variant of Windows' window color.
    # While a theme is edited, the mode it's edited in, unless -Chosen.
    if ([System.Windows.SystemParameters]::HighContrast) {
        $window = Get-SystemColorHex
        return $(if ((Get-Contrast $window.Window '#FFFFFF') -gt (Get-Contrast $window.Window '#000000')) { 'Dark' } else { 'Light' })
    }
    if ($script:ThemeTrial.Spec -and -not $Chosen) { return $script:ThemeTrial.Variant }
    switch ($script:Appearance.Theme) {
        'Clair' { 'Light' }
        'Sombre' { 'Dark' }
        default {
            $light = Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction SilentlyContinue
            if ($light -eq 0) { 'Dark' } else { 'Light' }
        }
    }
}

#endregion

#region Styles and icons

function Get-IconXaml([string]$Name, [int]$Size = 16) {
    # The stroke follows the inherited text color, so an icon in a button follows its hover, disabled and accent states.
    "<Viewbox Width=`"$Size`" Height=`"$Size`" VerticalAlignment=`"Center`"><Canvas Width=`"24`" Height=`"24`"><Path Data=`"$($script:Icons[$Name])`" Stroke=`"{Binding (TextElement.Foreground), RelativeSource={RelativeSource Self}}`" StrokeThickness=`"2`" StrokeStartLineCap=`"Round`" StrokeEndLineCap=`"Round`" StrokeLineJoin=`"Round`"/></Canvas></Viewbox>"
}

function Expand-Icon([string]$Xaml) {
    # {{icon:name}} or {{icon:name:size}} -> the icon's XAML; and the text in this run's language (Language.ps1).
    ConvertTo-LocalXaml ($Xaml -replace '\{\{icon:(\w+)(?::(\d+))?\}\}', {
            $size = if ($_.Groups[2].Success) { [int]$_.Groups[2].Value } else { 16 }
            Get-IconXaml $_.Groups[1].Value $size
        })
}

function Set-TextBoxUse([System.Windows.Controls.Control]$Box, [bool]$Used, [string]$Why) {
    # A box that a choice makes useless, or useful again (#183). Unused, it's disabled, what's typed kept and shown
    # faint, and $Why is its tooltip, shown even though it's disabled, and what Narrator reads. Used again, its own
    # tooltip is back.
    if (-not $Box.Resources.Contains('Repere.OwnToolTip')) { $Box.Resources['Repere.OwnToolTip'] = [string]$Box.ToolTip }
    [System.Windows.Controls.ToolTipService]::SetShowOnDisabled($Box, $true)
    $Box.IsEnabled = $Used
    $own = $Box.Resources['Repere.OwnToolTip']
    $Box.ToolTip = if (-not $Used) { $Why } elseif ($own) { $own } else { $null }
    [System.Windows.Automation.AutomationProperties]::SetHelpText($Box, $(if ($Used) { '' } else { $Why }))
}

function Register-PasswordEye([System.Windows.Controls.PasswordBox]$Box, [System.Windows.Controls.TextBox]$Text, [System.Windows.Controls.Button]$Show, [System.Windows.Controls.Button]$Hide) {
    # $Show puts the password in $Text, in plain text, to check its spelling, and what's typed there goes to $Box, the
    # one read; $Hide hides it again. $Text sits over $Box.
    $parts = @{ Box = $Box; Text = $Text; Show = $Show; Hide = $Hide }
    $Show.CommandParameter = $parts
    $Hide.CommandParameter = $parts
    $Text.Resources['Repere.PasswordEye'] = $parts
    # Shown, the password is in a text box: copied from there, it's a secret, as the other passwords Repère copies.
    Register-SecretCopy $Text
    $Show.Add_Click({ param($button) Set-PasswordShown $button.CommandParameter $true })
    $Hide.Add_Click({ param($button) Set-PasswordShown $button.CommandParameter $false })
    $Text.Add_TextChanged({
        param($text)
        $box = $text.Resources['Repere.PasswordEye'].Box
        if ($text.Visibility -eq 'Visible' -and $box.Password -ne $text.Text) { $box.Password = $text.Text }
    })
    $parts
}

function Set-EyeButton([System.Windows.Controls.Button]$Show, [System.Windows.Controls.Button]$Hide, [bool]$Shown) {
    $Show.Visibility = ConvertTo-Visibility (-not $Shown)
    $Hide.Visibility = ConvertTo-Visibility $Shown
}

function Set-PasswordShown($Parts, [bool]$Shown) {
    # Hidden again, $Text is emptied: the password stays only in the PasswordBox.
    if ($Shown) { $Parts.Text.Text = $Parts.Box.Password }
    $Parts.Text.Visibility = ConvertTo-Visibility $Shown
    $Parts.Box.Visibility = ConvertTo-Visibility (-not $Shown)
    if (-not $Shown) { $Parts.Text.Text = '' }
    Set-EyeButton $Parts.Show $Parts.Hide $Shown
    if ($Shown) {
        $null = $Parts.Text.Focus()
        $Parts.Text.CaretIndex = $Parts.Text.Text.Length
    }
}

# The copy button showing what its copy did, and what it looked like before.
$script:CopyFeedback = @{ Button = $null; Content = $null; ToolTip = $null; Name = $null; MinWidth = 0; Timer = [System.Windows.Threading.DispatcherTimer]::new() }
$script:CopyFeedback.Timer.Interval = [timespan]::FromMilliseconds(1500)
$script:CopyFeedback.Timer.Add_Tick({ Reset-CopyFeedback })

function Show-CopyFeedback([System.Windows.Controls.Button]$Button, [bool]$Copied) {
    # On the button clicked (#200), for 1.5 seconds: a ✔, or a ✖ when another program held the clipboard; its text,
    # tooltip and name say so, which Narrator reads. Only the last button shows it. It stays the same button, so the
    # focus stays on it, and it keeps its width.
    Reset-CopyFeedback
    $feedback = $script:CopyFeedback
    $label = if ($Copied) { Tr 'Copié' } else { Tr 'Copie impossible' }
    $content = $Button.Content
    $icon = if ($content -is [System.Windows.Controls.Viewbox]) { $content }
            elseif ($content -is [System.Windows.Controls.Panel]) { $content.Children | Where-Object { $_ -is [System.Windows.Controls.Viewbox] } | Select-Object -First 1 }
    $size = if ($icon) { [int]$icon.Width } else { 14 }
    $markXaml = Get-IconXaml $(if ($Copied) { 'check' } else { 'x' }) $size
    $mark = [System.Windows.Markup.XamlReader]::Parse($markXaml.Replace('<Viewbox ', '<Viewbox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" '))
    $feedback.Button = $Button
    $feedback.Content = $content
    $feedback.ToolTip = $Button.ToolTip
    $feedback.Name = [System.Windows.Automation.AutomationProperties]::GetName($Button)
    $feedback.MinWidth = $Button.MinWidth
    $Button.MinWidth = $Button.ActualWidth
    if ($content -is [System.Windows.Controls.Panel]) {
        $panel = [System.Windows.Controls.StackPanel]::new()
        $panel.Orientation = 'Horizontal'
        $text = [System.Windows.Controls.TextBlock]::new()
        $text.Text = $label
        $text.Margin = '8,0,0,0'
        $null = $panel.Children.Add($mark)
        $null = $panel.Children.Add($text)
        $Button.Content = $panel
    }
    else { $Button.Content = $mark }
    $Button.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, $(if ($Copied) { 'R.SuccessText' } else { 'R.DangerText' }))
    $Button.ToolTip = $label
    [System.Windows.Automation.AutomationProperties]::SetName($Button, $label)
    [System.Windows.Automation.AutomationProperties]::SetLiveSetting($Button, [System.Windows.Automation.AutomationLiveSetting]::Polite)
    $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($Button)
    if ($peer) { $peer.RaiseAutomationEvent([System.Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) }
    $feedback.Timer.Start()
}

function Reset-CopyFeedback {
    # Unless its window closed or its list was built again.
    $feedback = $script:CopyFeedback
    $feedback.Timer.Stop()
    $button = $feedback.Button
    $content = $feedback.Content
    $feedback.Button = $null
    $feedback.Content = $null
    if (-not $button -or -not [System.Windows.PresentationSource]::FromVisual($button)) { return }
    $button.Content = $content
    $button.ClearValue([System.Windows.Controls.Control]::ForegroundProperty)
    $button.ToolTip = $feedback.ToolTip
    $button.MinWidth = $feedback.MinWidth
    if ($feedback.Name) { [System.Windows.Automation.AutomationProperties]::SetName($button, $feedback.Name) }
    else { $button.ClearValue([System.Windows.Automation.AutomationProperties]::NameProperty) }
    $button.ClearValue([System.Windows.Automation.AutomationProperties]::LiveSettingProperty)
}

# The application's resources; Update-ThemeResource adds the R.* colors. Buttons and toggles share one template whose
# corner radius is the Tag (« 6 », or « 6,0,0,6 » for the left half of a split button), so what a button's click needs
# goes in its CommandParameter, never its Tag (a Tag that isn't a radius falls back to 6); a text box's Tag is its
# placeholder.
$script:SharedResources = @'
<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">

<!-- A submenu's name in a right-click menu, kept clear of its arrow, which Fluent puts right after the longest name
     (#275). The header stays a string, its UI Automation name. -->
<DataTemplate x:Key="Menu.GroupHeader"><TextBlock Text="{Binding}" Margin="0,0,16,0"/></DataTemplate>

<Style x:Key="FocusRing">
  <Setter Property="Control.Template">
    <Setter.Value>
      <ControlTemplate><Rectangle Margin="-3" RadiusX="8" RadiusY="8" Stroke="{DynamicResource R.Accent}" StrokeThickness="2" SnapsToDevicePixels="True"/></ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<ControlTemplate x:Key="ButtonTemplate" TargetType="ButtonBase">
  <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}"
          CornerRadius="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}, FallbackValue=6}" SnapsToDevicePixels="True">
    <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"
                      VerticalAlignment="{TemplateBinding VerticalContentAlignment}" RecognizesAccessKey="True"/>
  </Border>
</ControlTemplate>

<Style TargetType="Button">
  <Setter Property="Template" Value="{StaticResource ButtonTemplate}"/>
  <Setter Property="Background" Value="{DynamicResource R.Control}"/>
  <Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Padding" Value="{DynamicResource R.ButtonPadding}"/>
  <Setter Property="MinHeight" Value="{DynamicResource R.ControlHeight}"/>
  <Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/>
  <Setter Property="Tag" Value="6"/>
  <Setter Property="HorizontalContentAlignment" Value="Center"/>
  <Setter Property="VerticalContentAlignment" Value="Center"/>
  <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlPressed}"/></Trigger>
    <Trigger Property="IsEnabled" Value="False"><Setter Property="Background" Value="{DynamicResource R.Control}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Btn.Primary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Background" Value="{DynamicResource R.Accent}"/>
  <Setter Property="BorderBrush" Value="{DynamicResource R.Accent}"/>
  <Setter Property="Foreground" Value="{DynamicResource R.OnAccent}"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.AccentHover}"/><Setter Property="BorderBrush" Value="{DynamicResource R.AccentHover}"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter Property="Background" Value="{DynamicResource R.AccentPressed}"/><Setter Property="BorderBrush" Value="{DynamicResource R.AccentPressed}"/></Trigger>
    <Trigger Property="IsEnabled" Value="False"><Setter Property="Background" Value="{DynamicResource R.Control}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Btn.Danger" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Foreground" Value="{DynamicResource R.DangerText}"/>
  <Setter Property="BorderBrush" Value="{DynamicResource R.DangerBorder}"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.DangerBg}"/><Setter Property="BorderBrush" Value="{DynamicResource R.DangerBorder}"/></Trigger>
    <Trigger Property="IsEnabled" Value="False"><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Btn.Ghost" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="BorderBrush" Value="Transparent"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="BorderBrush" Value="Transparent"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Btn.Warn" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="BorderBrush" Value="{DynamicResource R.WarnBorder}"/>
  <Setter Property="Foreground" Value="{DynamicResource R.WarnText}"/>
  <Setter Property="Padding" Value="10,3"/><Setter Property="MinHeight" Value="0"/><Setter Property="FontSize" Value="12"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.WarnBorder}"/><Setter Property="BorderBrush" Value="{DynamicResource R.WarnBorder}"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter Property="Background" Value="{DynamicResource R.WarnBorder}"/><Setter Property="BorderBrush" Value="{DynamicResource R.WarnText}"/></Trigger>
  </Style.Triggers>
</Style>

<!-- As wide whatever the density, so the action bar's labels fit as before. -->
<Style x:Key="Btn.Icon" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Width" Value="34"/><Setter Property="Height" Value="{DynamicResource R.ControlHeight}"/><Setter Property="Padding" Value="0"/>
</Style>

<Style x:Key="Btn.IconDanger" TargetType="Button" BasedOn="{StaticResource Btn.Danger}">
  <Setter Property="Width" Value="34"/><Setter Property="Height" Value="{DynamicResource R.ControlHeight}"/><Setter Property="Padding" Value="0"/>
</Style>

<Style x:Key="Btn.Swatch" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Padding" Value="3"/><Setter Property="MinHeight" Value="0"/><Setter Property="Tag" Value="15"/>
  <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Margin" Value="0,0,2,0"/>
</Style>

<Style TargetType="ToggleButton">
  <Setter Property="Template" Value="{StaticResource ButtonTemplate}"/>
  <Setter Property="Background" Value="{DynamicResource R.Control}"/>
  <Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Padding" Value="{DynamicResource R.ButtonPadding}"/>
  <Setter Property="MinHeight" Value="{DynamicResource R.ControlHeight}"/>
  <Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/>
  <Setter Property="Tag" Value="6"/>
  <Setter Property="HorizontalContentAlignment" Value="Center"/>
  <Setter Property="VerticalContentAlignment" Value="Center"/>
  <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/></Trigger>
    <!-- On (Filtres, Options): a state, in the selection's colors with an accent border like the page tabs, not the
         accent fill of the window's main button (#184). -->
    <Trigger Property="IsChecked" Value="True"><Setter Property="Background" Value="{DynamicResource R.Selection}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Accent}"/><Setter Property="Foreground" Value="{DynamicResource R.AccentText}"/></Trigger>
    <MultiTrigger>
      <MultiTrigger.Conditions><Condition Property="IsChecked" Value="True"/><Condition Property="IsMouseOver" Value="True"/></MultiTrigger.Conditions>
      <Setter Property="Background" Value="{DynamicResource R.SelectionHover}"/><Setter Property="BorderBrush" Value="{DynamicResource R.AccentHover}"/>
    </MultiTrigger>
    <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Toggle.Tab" TargetType="ToggleButton" BasedOn="{StaticResource {x:Type ToggleButton}}">
  <Setter Property="Tag" Value="6"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Background" Value="Transparent"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Muted}"/><Setter Property="Padding" Value="12,6"/><Setter Property="MinHeight" Value="0"/>
  <Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="Foreground" Value="{DynamicResource R.Text}"/></Trigger>
    <Trigger Property="IsChecked" Value="True"><Setter Property="Background" Value="{DynamicResource R.Selection}"/><Setter Property="Foreground" Value="{DynamicResource R.AccentText}"/></Trigger>
  </Style.Triggers>
</Style>

<!-- In the theme's colors: Windows' own list style uses Windows' accent color. -->
<Style x:Key="Nav.Item" TargetType="ListBoxItem">
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ListBoxItem">
        <Grid Margin="0,1">
          <Border x:Name="Back" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter/></Border>
          <Border x:Name="Bar" Width="3" Height="16" CornerRadius="1.5" HorizontalAlignment="Left" Background="{DynamicResource R.Accent}" Visibility="Hidden"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Back" Property="Background" Value="{DynamicResource R.ControlHover}"/></Trigger>
          <Trigger Property="IsSelected" Value="True">
            <Setter TargetName="Back" Property="Background" Value="{DynamicResource R.Selection}"/>
            <Setter TargetName="Bar" Property="Visibility" Value="Visible"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<Style x:Key="Toggle.Seg" TargetType="ToggleButton" BasedOn="{StaticResource {x:Type ToggleButton}}">
  <Setter Property="Tag" Value="0"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Background" Value="Transparent"/>
  <Setter Property="Padding" Value="0,6"/><Setter Property="MinHeight" Value="0"/><Setter Property="HorizontalAlignment" Value="Stretch"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/></Trigger>
    <Trigger Property="IsChecked" Value="True"><Setter Property="Background" Value="{DynamicResource R.Accent}"/><Setter Property="Foreground" Value="{DynamicResource R.OnAccent}"/></Trigger>
    <MultiTrigger>
      <MultiTrigger.Conditions><Condition Property="IsChecked" Value="True"/><Condition Property="IsMouseOver" Value="True"/></MultiTrigger.Conditions>
      <Setter Property="Background" Value="{DynamicResource R.AccentHover}"/>
    </MultiTrigger>
    <!-- Disabled (#274): the choice kept shows, muted, not in the accent. -->
    <MultiTrigger>
      <MultiTrigger.Conditions><Condition Property="IsChecked" Value="True"/><Condition Property="IsEnabled" Value="False"/></MultiTrigger.Conditions>
      <Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/>
    </MultiTrigger>
  </Style.Triggers>
</Style>

<!-- The one chosen is outlined in the accent rather than filled, so a page of them doesn't compete with the accent of
     the theme being looked at. -->
<Style x:Key="Pick.Track" TargetType="Border">
  <Setter Property="Background" Value="{DynamicResource R.Bg}"/><Setter Property="CornerRadius" Value="6"/><Setter Property="Padding" Value="2"/>
  <Setter Property="Height" Value="{DynamicResource R.ControlHeight}"/>
</Style>
<Style x:Key="Toggle.Pick" TargetType="ToggleButton">
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/><Setter Property="Background" Value="Transparent"/>
  <Setter Property="BorderBrush" Value="Transparent"/><Setter Property="FontWeight" Value="{DynamicResource R.FontWeight}"/>
  <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ToggleButton">
        <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1.5" CornerRadius="4">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/></Trigger>
    <Trigger Property="IsChecked" Value="True">
      <Setter Property="Background" Value="{DynamicResource R.Control}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Accent}"/>
      <Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/>
    </Trigger>
  </Style.Triggers>
</Style>

<!-- Clair and Sombre in the theme editor: its content brings its own colors, the outline says which is shown. -->
<Style x:Key="Toggle.Mode" TargetType="ToggleButton">
  <Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/><Setter Property="Margin" Value="4,0"/><Setter Property="Cursor" Value="Hand"/>
  <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ToggleButton">
        <Border Background="Transparent" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="2" CornerRadius="8"><ContentPresenter/></Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/></Trigger>
    <Trigger Property="IsChecked" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource R.Accent}"/></Trigger>
  </Style.Triggers>
</Style>

<Style TargetType="TextBox">
  <!-- The hint drawn from Tag is the name a screen reader reads; a box's own AutomationProperties.Name wins. -->
  <Setter Property="AutomationProperties.Name" Value="{Binding Tag, RelativeSource={RelativeSource Self}}"/>
  <Setter Property="Background" Value="{DynamicResource R.Input}"/>
  <Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="CaretBrush" Value="{DynamicResource R.Text}"/>
  <Setter Property="SelectionBrush" Value="{DynamicResource R.Accent}"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Padding" Value="8,0"/>
  <Setter Property="MinHeight" Value="{DynamicResource R.ControlHeight}"/>
  <Setter Property="VerticalContentAlignment" Value="Center"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="TextBox">
        <Border x:Name="Frame" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" SnapsToDevicePixels="True">
          <!-- R.TextCache: the text drawn the same way at every key over Remote Desktop (Set-TextCache). -->
          <Grid Margin="{TemplateBinding Padding}" CacheMode="{DynamicResource R.TextCache}">
            <ScrollViewer x:Name="PART_ContentHost" Focusable="False" VerticalAlignment="{TemplateBinding VerticalContentAlignment}"
                          HorizontalScrollBarVisibility="Hidden" VerticalScrollBarVisibility="{TemplateBinding VerticalScrollBarVisibility}"/>
            <!-- The hint, a little after where the text starts: the caret, drawn there, stays clear of its first letter. -->
            <TextBlock x:Name="Placeholder" Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Foreground="{DynamicResource R.Faint}"
                       Margin="8,0,0,0" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" IsHitTestVisible="False" Visibility="Collapsed"/>
          </Grid>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="Text" Value=""><Setter TargetName="Placeholder" Property="Visibility" Value="Visible"/></Trigger>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="{DynamicResource R.Accent}"/></Trigger>
          <!-- A box that a choice makes useless (#183): its tooltip says why (Set-TextBoxUse). -->
          <Trigger Property="IsEnabled" Value="False">
            <Setter TargetName="Frame" Property="Background" Value="{DynamicResource R.Control}"/>
            <Setter TargetName="Frame" Property="BorderBrush" Value="{DynamicResource R.Border}"/>
            <Setter Property="Foreground" Value="{DynamicResource R.Faint}"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<!-- Without a hint: a PasswordBox doesn't say whether it's empty. -->
<Style TargetType="PasswordBox">
  <Setter Property="Background" Value="{DynamicResource R.Input}"/>
  <Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="CaretBrush" Value="{DynamicResource R.Text}"/>
  <Setter Property="SelectionBrush" Value="{DynamicResource R.Accent}"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Padding" Value="8,0"/>
  <Setter Property="MinHeight" Value="{DynamicResource R.ControlHeight}"/>
  <Setter Property="VerticalContentAlignment" Value="Center"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="PasswordBox">
        <Border x:Name="Frame" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" SnapsToDevicePixels="True">
          <Grid Margin="{TemplateBinding Padding}" CacheMode="{DynamicResource R.TextCache}">
            <ScrollViewer x:Name="PART_ContentHost" Focusable="False" VerticalAlignment="{TemplateBinding VerticalContentAlignment}"
                          HorizontalScrollBarVisibility="Hidden" VerticalScrollBarVisibility="Hidden"/>
          </Grid>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="{DynamicResource R.Accent}"/></Trigger>
          <Trigger Property="IsEnabled" Value="False">
            <Setter TargetName="Frame" Property="Background" Value="{DynamicResource R.Control}"/>
            <Setter TargetName="Frame" Property="BorderBrush" Value="{DynamicResource R.Border}"/>
            <Setter Property="Foreground" Value="{DynamicResource R.Faint}"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<!-- A text box drawn by the Field border around it. -->
<Style x:Key="Text.Bare" TargetType="TextBox" BasedOn="{StaticResource {x:Type TextBox}}">
  <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/>
  <Setter Property="MinHeight" Value="0"/><Setter Property="Padding" Value="4,0"/>
</Style>

<Style x:Key="Combo.Item" TargetType="ComboBoxItem">
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="Padding" Value="{DynamicResource R.ItemPadding}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ComboBoxItem">
        <Border Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}" Margin="4,1" CornerRadius="4"><ContentPresenter/></Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="IsHighlighted" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/></Trigger>
    <Trigger Property="IsSelected" Value="True"><Setter Property="Background" Value="{DynamicResource R.Selection}"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Txt.Muted" TargetType="TextBlock"><Setter Property="Foreground" Value="{DynamicResource R.Muted}"/></Style>
<Style x:Key="Txt.Faint" TargetType="TextBlock"><Setter Property="Foreground" Value="{DynamicResource R.Faint}"/></Style>
<Style x:Key="Txt.Label" TargetType="TextBlock"><Setter Property="FontSize" Value="12"/><Setter Property="Foreground" Value="{DynamicResource R.Muted}"/></Style>

<Style x:Key="Card" TargetType="Border">
  <Setter Property="Background" Value="{DynamicResource R.Surface}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Setter Property="BorderThickness" Value="1"/><Setter Property="CornerRadius" Value="8"/>
</Style>
<Style x:Key="Field" TargetType="Border">
  <Setter Property="Background" Value="{DynamicResource R.Input}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Setter Property="BorderThickness" Value="1"/><Setter Property="CornerRadius" Value="6"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource R.BorderStrong}"/></Trigger>
    <Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource R.Accent}"/></Trigger>
  </Style.Triggers>
</Style>
<Style x:Key="Pill.Key" TargetType="Border">
  <Setter Property="CornerRadius" Value="5"/><Setter Property="Padding" Value="8,2"/><Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Background" Value="{DynamicResource R.Control}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Style.Resources>
    <Style TargetType="TextBlock"><Setter Property="FontSize" Value="12"/><Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/></Style>
  </Style.Resources>
</Style>

<Style x:Key="Pill.Warn" TargetType="Border">
  <Setter Property="CornerRadius" Value="5"/><Setter Property="Padding" Value="7,1"/><Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Background" Value="{DynamicResource R.WarnBg}"/><Setter Property="BorderBrush" Value="{DynamicResource R.WarnBorder}"/>
  <Style.Resources>
    <Style TargetType="TextBlock"><Setter Property="FontSize" Value="11.5"/><Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/><Setter Property="Foreground" Value="{DynamicResource R.WarnText}"/></Style>
  </Style.Resources>
</Style>

<!-- A label on a row (#199). Small corners, no bold and no accent, so it doesn't read as a button. Both pairs of colors
     are checked by the theme editor. -->
<Style x:Key="Badge" TargetType="Border">
  <Setter Property="CornerRadius" Value="4"/><Setter Property="Padding" Value="6,1"/><Setter Property="BorderThickness" Value="1"/>
  <Setter Property="VerticalAlignment" Value="Center"/>
  <Setter Property="Background" Value="{DynamicResource R.Control}"/><Setter Property="BorderBrush" Value="{DynamicResource R.Border}"/>
  <Setter Property="TextElement.Foreground" Value="{DynamicResource R.Text}"/><Setter Property="TextElement.FontSize" Value="11.5"/>
  <Setter Property="TextElement.FontWeight" Value="{DynamicResource R.FontWeight}"/>
</Style>
<Style x:Key="Badge.Quiet" TargetType="Border" BasedOn="{StaticResource Badge}">
  <Setter Property="Background" Value="Transparent"/><Setter Property="TextElement.Foreground" Value="{DynamicResource R.Muted}"/>
</Style>

<!-- A column's filter, in its header (ColumnFilter.ps1): a funnel, filled once the column is filtered (BorderBrush).
     Its tooltip is set by the code, in the run's language. -->
<Style x:Key="Grid.FilterButton" TargetType="Button">
  <Setter Property="Width" Value="22"/><Setter Property="Height" Value="22"/><Setter Property="Margin" Value="4,0,-4,0"/>
  <Setter Property="Focusable" Value="False"/><Setter Property="VerticalAlignment" Value="Center"/>
  <Setter Property="Background" Value="Transparent"/><Setter Property="BorderBrush" Value="Transparent"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Faint}"/>
  <Setter Property="ToolTip" Value="{DynamicResource R.FilterTip}"/>
  <Setter Property="AutomationProperties.Name" Value="{DynamicResource R.FilterTip}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border Background="{TemplateBinding Background}" CornerRadius="4">
          <Viewbox Width="12" Height="12">
            <Canvas Width="24" Height="24">
              <Path Data="M4,5 H20 L14,12.5 V19 L10,17 V12.5 Z" Fill="{TemplateBinding BorderBrush}" Stroke="{TemplateBinding Foreground}" StrokeThickness="2.2" StrokeLineJoin="Round"/>
            </Canvas>
          </Viewbox>
        </Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="Foreground" Value="{DynamicResource R.Text}"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Grid.Header" TargetType="DataGridColumnHeader">
  <Setter Property="Background" Value="{DynamicResource R.Surface}"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Muted}"/>
  <Setter Property="FontSize" Value="12"/>
  <Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/>
  <Setter Property="MinHeight" Value="{DynamicResource R.HeaderHeight}"/>
  <Setter Property="Padding" Value="12,0"/>
  <Setter Property="HorizontalContentAlignment" Value="Left"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="DataGridColumnHeader">
        <Grid>
          <Border Background="{TemplateBinding Background}" BorderBrush="{DynamicResource R.Border}" BorderThickness="0,0,0,1">
            <Grid Margin="{TemplateBinding Padding}">
              <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"/>
              <Path x:Name="SortArrow" Grid.Column="1" Margin="6,1,0,0" Width="8" Height="5" Stretch="Fill" VerticalAlignment="Center" HorizontalAlignment="Left"
                    Data="M0,0 L4,5 L8,0" Stroke="{TemplateBinding Foreground}" StrokeThickness="1.5" Visibility="Collapsed"/>
              <!-- The column's filter, by the header's Tag (ColumnFilter.ps1): Filter shows it, Active fills it. -->
              <Button x:Name="FilterButton" Grid.Column="2" Style="{StaticResource Grid.FilterButton}" Visibility="Collapsed"
                      AutomationProperties.AutomationId="{Binding Column.SortMemberPath, RelativeSource={RelativeSource TemplatedParent}, StringFormat=colfilter_{0}}"/>
            </Grid>
          </Border>
          <!-- Where the column ends, in the accent under the pointer where it can be dragged. The left grip resizes the
               previous column, so it lights up this header's left edge. -->
          <Border x:Name="RightEdge" HorizontalAlignment="Right" Width="1" Margin="0,10" Background="{DynamicResource R.Border}" IsHitTestVisible="False"/>
          <Border x:Name="LeftEdge" HorizontalAlignment="Left" Width="2" Margin="0,6" Background="Transparent" IsHitTestVisible="False"/>
          <Thumb x:Name="PART_LeftHeaderGripper" HorizontalAlignment="Left" Width="6" Opacity="0" Cursor="SizeWE"/>
          <Thumb x:Name="PART_RightHeaderGripper" HorizontalAlignment="Right" Width="6" Opacity="0" Cursor="SizeWE"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger SourceName="PART_RightHeaderGripper" Property="IsMouseOver" Value="True">
            <Setter TargetName="RightEdge" Property="Background" Value="{DynamicResource R.Accent}"/><Setter TargetName="RightEdge" Property="Width" Value="2"/><Setter TargetName="RightEdge" Property="Margin" Value="0,6"/>
          </Trigger>
          <Trigger SourceName="PART_LeftHeaderGripper" Property="IsMouseOver" Value="True"><Setter TargetName="LeftEdge" Property="Background" Value="{DynamicResource R.Accent}"/></Trigger>
          <Trigger Property="SortDirection" Value="Ascending"><Setter TargetName="SortArrow" Property="Visibility" Value="Visible"/><Setter TargetName="SortArrow" Property="Data" Value="M0,5 L4,0 L8,5"/></Trigger>
          <Trigger Property="SortDirection" Value="Descending"><Setter TargetName="SortArrow" Property="Visibility" Value="Visible"/></Trigger>
          <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="{DynamicResource R.Text}"/></Trigger>
          <Trigger Property="Tag" Value="Filter"><Setter TargetName="FilterButton" Property="Visibility" Value="Visible"/></Trigger>
          <Trigger Property="Tag" Value="Active">
            <Setter TargetName="FilterButton" Property="Visibility" Value="Visible"/>
            <Setter TargetName="FilterButton" Property="Foreground" Value="{DynamicResource R.AccentText}"/><Setter TargetName="FilterButton" Property="BorderBrush" Value="{DynamicResource R.AccentText}"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<!-- The grid resets a row's Background to its own RowBackground, so hover and selection are drawn by the template. -->
<Style x:Key="Grid.Row" TargetType="DataGridRow">
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="DataGridRow">
        <Border x:Name="RowBorder" Background="Transparent" SnapsToDevicePixels="True">
          <DataGridCellsPresenter ItemsPanel="{TemplateBinding ItemsPanel}" SnapsToDevicePixels="{TemplateBinding SnapsToDevicePixels}"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RowBorder" Property="Background" Value="{DynamicResource R.RowHover}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="RowBorder" Property="Background" Value="{DynamicResource R.Selection}"/></Trigger>
          <MultiTrigger>
            <MultiTrigger.Conditions><Condition Property="IsSelected" Value="True"/><Condition Property="IsMouseOver" Value="True"/></MultiTrigger.Conditions>
            <Setter TargetName="RowBorder" Property="Background" Value="{DynamicResource R.SelectionHover}"/>
          </MultiTrigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<!-- The row draws the selection; cells stay transparent, with no focus box. -->
<Style x:Key="Grid.Cell" TargetType="DataGridCell">
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="BorderThickness" Value="0"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="DataGridCell">
        <Border Background="{TemplateBinding Background}"><ContentPresenter VerticalAlignment="Center"/></Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<!-- Every cell's text is named CellTextBlock, for the UI tests. -->
<Style x:Key="Grid.Text" TargetType="TextBlock">
  <Setter Property="Margin" Value="12,0"/>
  <Setter Property="VerticalAlignment" Value="Center"/>
  <Setter Property="TextTrimming" Value="CharacterEllipsis"/>
  <Setter Property="AutomationProperties.AutomationId" Value="CellTextBlock"/>
</Style>

<Style x:Key="Grid.Text.Strong" TargetType="TextBlock" BasedOn="{StaticResource Grid.Text}">
  <Setter Property="FontWeight" Value="{DynamicResource R.FontWeightStrong}"/>
</Style>

<!-- Drawn like Windows 11's: Segoe Fluent Icons' glyphs (Segoe MDL2 Assets on Windows 10), red for Fermer. -->
<Style x:Key="Btn.Caption" TargetType="Button">
  <Setter Property="Width" Value="46"/><Setter Property="Focusable" Value="False"/><Setter Property="IsTabStop" Value="False"/>
  <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/><Setter Property="FontSize" Value="10"/>
  <Setter Property="FontWeight" Value="Normal"/><Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border Background="{TemplateBinding Background}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter Property="Background" Value="{DynamicResource R.Control}"/></Trigger>
  </Style.Triggers>
</Style>
<Style x:Key="Btn.CaptionClose" TargetType="Button" BasedOn="{StaticResource Btn.Caption}">
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#C42B1C"/><Setter Property="Foreground" Value="White"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter Property="Background" Value="#B22A1D"/><Setter Property="Foreground" Value="White"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Btn.Mini" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Width" Value="26"/><Setter Property="Height" Value="26"/><Setter Property="MinHeight" Value="0"/>
  <Setter Property="Padding" Value="0"/><Setter Property="Background" Value="Transparent"/><Setter Property="BorderBrush" Value="Transparent"/>
  <Setter Property="Foreground" Value="{DynamicResource R.Muted}"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource R.ControlHover}"/><Setter Property="BorderBrush" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource R.Text}"/></Trigger>
  </Style.Triggers>
</Style>

<Style x:Key="Tree.Item" TargetType="TreeViewItem">
  <Setter Property="Foreground" Value="{DynamicResource R.Text}"/>
  <Setter Property="Padding" Value="2,3"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="HeaderTemplate">
    <Setter.Value>
      <DataTemplate>
        <StackPanel Orientation="Horizontal">
          <Viewbox Width="15" Height="15" VerticalAlignment="Center">
            <Canvas Width="24" Height="24">
              <Path Data="M3,7 A2,2 0 0 1 5,5 H9 L11,7 H19 A2,2 0 0 1 21,9 V17 A2,2 0 0 1 19,19 H5 A2,2 0 0 1 3,17 Z" Stroke="{DynamicResource R.Muted}"
                    StrokeThickness="2" StrokeLineJoin="Round"/>
            </Canvas>
          </Viewbox>
          <TextBlock Text="{Binding}" Margin="7,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
      </DataTemplate>
    </Setter.Value>
  </Setter>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="TreeViewItem">
        <StackPanel>
          <Border x:Name="Row" Background="Transparent" CornerRadius="4" Padding="{TemplateBinding Padding}">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="20"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <!-- MinHeight: the app's toggle style would make every row 34 high. -->
              <ToggleButton x:Name="Expander" Focusable="False" ClickMode="Press" MinHeight="0" Padding="0"
                            IsChecked="{Binding IsExpanded, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border Background="Transparent" Width="20" Height="20">
                      <Path x:Name="Arrow" Data="M5,3 L9,7 L5,11" Stroke="{DynamicResource R.Muted}" StrokeThickness="1.5" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsChecked" Value="True"><Setter TargetName="Arrow" Property="Data" Value="M3,5 L7,9 L11,5"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter Grid.Column="1" ContentSource="Header" VerticalAlignment="Center"/>
            </Grid>
          </Border>
          <ItemsPresenter x:Name="ItemsHost" Margin="18,0,0,0"/>
        </StackPanel>
        <ControlTemplate.Triggers>
          <Trigger Property="IsExpanded" Value="False"><Setter TargetName="ItemsHost" Property="Visibility" Value="Collapsed"/></Trigger>
          <Trigger Property="HasItems" Value="False"><Setter TargetName="Expander" Property="Visibility" Value="Hidden"/></Trigger>
          <Trigger SourceName="Row" Property="IsMouseOver" Value="True"><Setter TargetName="Row" Property="Background" Value="{DynamicResource R.RowHover}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="Row" Property="Background" Value="{DynamicResource R.Selection}"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

<!-- The gradient is the Background. -->
<Style x:Key="Slider.Color" TargetType="Slider">
  <Setter Property="Height" Value="22"/>
  <Setter Property="IsMoveToPointEnabled" Value="True"/>
  <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Slider">
        <Grid Background="Transparent">
          <Border Height="10" CornerRadius="5" Background="{TemplateBinding Background}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1" VerticalAlignment="Center"/>
          <Track x:Name="PART_Track">
            <Track.DecreaseRepeatButton><RepeatButton Command="Slider.DecreaseLarge" Opacity="0" Focusable="False"/></Track.DecreaseRepeatButton>
            <Track.IncreaseRepeatButton><RepeatButton Command="Slider.IncreaseLarge" Opacity="0" Focusable="False"/></Track.IncreaseRepeatButton>
            <Track.Thumb>
              <Thumb>
                <Thumb.Template>
                  <ControlTemplate TargetType="Thumb">
                    <Ellipse x:Name="Knob" Width="18" Height="18" Fill="White" Stroke="#59000000" StrokeThickness="1.5"/>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Knob" Property="Stroke" Value="{DynamicResource R.Accent}"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Thumb.Template>
              </Thumb>
            </Track.Thumb>
          </Track>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="PART_Track" Property="Opacity" Value="0.85"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>

</ResourceDictionary>
'@

# Each open window's minimum size at the normal text size, by window, as it was built. ContentMinWidth: the width its
# content was measured to need, in the font and text size shown (Set-WindowContentWidth), when it says so.
$script:BaseMinSize = @{}
$script:ContentMinWidth = @{}

function Get-OfferedFont {
    # Installed ones as they are, the others from fonts\. Looked for once.
    if ($null -ne $script:FontFamilies) { return $script:FontFamilies }
    $installed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($family in [System.Windows.Media.Fonts]::SystemFontFamilies) { $null = $installed.Add($family.Source) }
    $shipped = @{}
    if (Test-Path -LiteralPath $script:FontFolder) {
        $folder = [Uri]::new((Join-Path $script:FontFolder ''))
        foreach ($family in [System.Windows.Media.Fonts]::GetFontFamilies($folder)) {
            foreach ($name in $family.FamilyNames.Values) { $shipped[$name] = [System.Windows.Media.FontFamily]::new($folder, "./#$name") }
        }
    }
    $script:FontFamilies = [ordered]@{}
    foreach ($choice in $script:FontChoices.GetEnumerator()) {
        if ($installed.Contains($choice.Value)) { $script:FontFamilies[$choice.Key] = [System.Windows.Media.FontFamily]::new($choice.Value) }
        elseif ($shipped.ContainsKey($choice.Value)) { $script:FontFamilies[$choice.Key] = $shipped[$choice.Value] }
    }
    $script:FontFamilies
}

function Set-UiText {
    # The font through R.FontFamily, the size through the shared scale. Segoe UI, always there, isn't looked for.
    $resources = [System.Windows.Application]::Current.Resources
    $family = if ($script:Appearance.FontFamily -ne 'Segoe UI') { (Get-OfferedFont)[$script:Appearance.FontFamily] }
    if (-not $family) { $family = [System.Windows.Media.FontFamily]::new('Segoe UI') }
    $resources['R.FontFamily'] = $family
    # Each level takes the font's nearest weight, the lighter one when two are as near: WPF would take the heavier, and a
    # font without semi-bold (JetBrains Mono) would draw Normale and Grasse alike.
    $weights = $script:FontWeights[$script:Appearance.FontWeight]
    $converter = [System.Windows.FontWeightConverter]::new()
    $available = @($family.GetTypefaces() | Where-Object Style -eq 'Normal' | ForEach-Object { $_.Weight.ToOpenTypeWeight() } | Sort-Object -Unique)
    foreach ($level in 'Text', 'Strong', 'Title') {
        $key = if ($level -eq 'Text') { 'R.FontWeight' } else { "R.FontWeight$level" }
        $wanted = ([System.Windows.FontWeight]$converter.ConvertFromString($weights[$level])).ToOpenTypeWeight()
        $nearest = $available | Sort-Object { [Math]::Abs($_ - $wanted) }, { $_ } | Select-Object -First 1
        $resources[$key] = [System.Windows.FontWeight]::FromOpenTypeWeight($(if ($nearest) { $nearest } else { $wanted }))
    }
    $script:UiScale.ScaleX = $script:Appearance.TextScale
    $script:UiScale.ScaleY = $script:Appearance.TextScale
    foreach ($window in @($script:BaseMinSize.Keys)) { Set-WindowMinSize $window }
    foreach ($window in @($script:WindowChromes.Keys)) { Update-WindowCaption $window }
    Set-TextCache
}

function Set-TextCache {
    # Over Remote Desktop, WPF draws in software and redraws only what changed. Text that doesn't fall on a whole pixel
    # (Inter, Bahnschrift, Verdana, Tahoma) then comes out half a pixel higher or lower from one key to the next, and
    # the text being typed jumps (#313). Drawn into a bitmap of its own (R.TextCache), at the text size and the screen's
    # scale so it stays as sharp, it comes out the same each time. Only then: the graphics card doesn't do it. Checked
    # again as the main window is activated (Register-ThemeFollow): a Repère started at the desk can be reached over
    # Remote Desktop later.
    $software = ([System.Windows.Media.RenderCapability]::Tier -shr 16) -eq 0 -or [System.Windows.SystemParameters]::IsRemoteSession -or
        [System.Windows.Media.RenderOptions]::ProcessRenderMode -eq 'SoftwareOnly'
    $dpi = 1.0
    $main = [System.Windows.Application]::Current.MainWindow
    if ($main -and [System.Windows.PresentationSource]::FromVisual($main)) { $dpi = [System.Windows.Media.VisualTreeHelper]::GetDpi($main).DpiScaleY }
    $scale = $script:Appearance.TextScale * $dpi
    $key = if ($software) { "$scale" } else { '' }
    if ($key -eq $script:TextCacheKey) { return }
    $script:TextCacheKey = $key
    $cache = $null
    if ($software) {
        $cache = [System.Windows.Media.BitmapCache]::new($scale)
        $cache.SnapsToDevicePixels = $true
        $cache.Freeze()
    }
    [System.Windows.Application]::Current.Resources['R.TextCache'] = $cache
}

function Set-UiDensity {
    $resources = [System.Windows.Application]::Current.Resources
    $density = $script:Densities[$script:Appearance.Density]
    $resources['R.RowHeight'] = [double]$density.Row
    $resources['R.HeaderHeight'] = [double]$density.Header
    $resources['R.BarHeight'] = [double]$density.Bar
    $resources['R.ControlHeight'] = [double]$density.Control
    $resources['R.ButtonPadding'] = [System.Windows.Thickness]::new(12, $density.Button, 12, $density.Button)
    $resources['R.ItemPadding'] = [System.Windows.Thickness]::new(10, $density.Item, 10, $density.Item)
    $actionGap, $searchGap, $resultsGap, $gridGap = $density.Gaps
    $resources['R.ActionRowMargin'] = [System.Windows.Thickness]::new(16, $actionGap, 16, 0)
    $resources['R.SearchRowMargin'] = [System.Windows.Thickness]::new(16, $searchGap, 16, 0)
    $resources['R.ResultsBarMargin'] = [System.Windows.Thickness]::new(16, $resultsGap, 16, $gridGap)
    $resources['R.StatusPadding'] = [System.Windows.Thickness]::new(16, $density.Status, 16, $density.Status)
}

function Set-WindowMinSize($Window) {
    # A larger text or a wider font needs a larger window: its minimum size grows with them, within the work area of the
    # screen it's on, so the action bar or a dialog's buttons aren't cut off. A window that grows past that screen's
    # right or bottom edge is moved back in first.
    $base = $script:BaseMinSize[$Window]
    if (-not $base) { return }
    $width = if ($Window.ActualWidth -gt 0) { $Window.ActualWidth } else { $Window.Width }
    $height = if ($Window.ActualHeight -gt 0) { $Window.ActualHeight } else { $Window.Height }
    $placed = -not ([double]::IsNaN($Window.Left) -or [double]::IsNaN($Window.Top) -or [double]::IsNaN($width) -or [double]::IsNaN($height))
    $place = if ($placed) { [System.Windows.Rect]::new($Window.Left, $Window.Top, $width, $height) } else { [System.Windows.Rect]::Empty }
    $area = Get-ScreenWorkArea $place
    $minWidth = $base.Width * $script:Appearance.TextScale
    if ($script:ContentMinWidth.ContainsKey($Window)) { $minWidth = [Math]::Max($minWidth, $script:ContentMinWidth[$Window]) }
    $minWidth = [Math]::Min($minWidth, $area.Width)
    $minHeight = [Math]::Min($base.Height * $script:Appearance.TextScale, $area.Height)
    # Only when it grows: one moved off its screen's edge by hand stays there otherwise. Maximized or minimized, Windows
    # places it.
    if ($placed -and $Window.WindowState -eq 'Normal' -and ($minWidth -gt $width -or $minHeight -gt $height)) {
        $grown = [System.Windows.Rect]::new($Window.Left, $Window.Top, [Math]::Max($width, $minWidth), [Math]::Max($height, $minHeight))
        $fit = Get-RectInArea $grown $area
        if ($fit.Left -ne $Window.Left) { $Window.Left = $fit.Left }
        if ($fit.Top -ne $Window.Top) { $Window.Top = $fit.Top }
    }
    $Window.MinWidth = $minWidth
    $Window.MinHeight = $minHeight
}

function Set-WindowContentWidth($Window, [double]$Width) {
    # As measured in the font and text size shown (the main window's action bar, Update-ActionLabel).
    if ($script:ContentMinWidth[$Window] -eq $Width) { return }
    $script:ContentMinWidth[$Window] = $Width
    Set-WindowMinSize $Window
}

function Get-WindowPlacement($Saved, [System.Windows.Rect]$Area, [double]$Width, [double]$Height, [double]$MinWidth, [double]$MinHeight) {
    # The main window always opens centered on $Area, the work area of the screen Repère was launched on
    # (Get-CursorWorkArea), wherever it was closed. Its size as saved (fenetre.json), or $Width by $Height without a
    # usable one; at most $Area's, even when the minimum is larger.
    $size = @{ Width = $Width; Height = $Height }
    if ($Saved) {
        $Saved = $Saved | Select-Object Width, Height, Maximized
        $read = @{}
        foreach ($name in 'Width', 'Height') {
            $value = 0.0
            if ([double]::TryParse("$($Saved.$name)", [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$value) -and
                -not [double]::IsNaN($value) -and -not [double]::IsInfinity($value) -and $value -gt 0) { $read[$name] = $value }
        }
        if ($read.Count -eq 2) { $size = $read }
    }
    $placement = @{
        Width = [Math]::Min($Area.Width, [Math]::Max($MinWidth, $size.Width))
        Height = [Math]::Min($Area.Height, [Math]::Max($MinHeight, $size.Height))
        Maximized = [bool]($Saved -and $Saved.Maximized -eq $true)
    }
    $placement.Left = $Area.Left + ($Area.Width - $placement.Width) / 2
    $placement.Top = $Area.Top + ($Area.Height - $placement.Height) / 2
    $placement
}

#region Title bar

# Each window draws its own title bar, in the theme's colors, instead of Windows' (Set-WindowChrome). By window.
$script:WindowChromes = @{}
$script:MaximizedPadding = 4

# For a window without a header of its own.
$script:TitleBarXaml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Height="32">
  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
  <StackPanel x:Name="title_caption" Orientation="Horizontal" VerticalAlignment="Center" Margin="12,0,0,0">
    <Image x:Name="title_icon" Width="16" Height="16" Margin="0,0,10,0"/>
    <TextBlock x:Name="title_text" FontSize="12" Foreground="{DynamicResource R.Muted}" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
  </StackPanel>
  <StackPanel x:Name="caption_buttons" Grid.Column="1" Orientation="Horizontal"/>
</Grid>
'@

function Set-WindowChrome {
    # $TitleBar: the header at the top of the window's content, its buttons added to $ButtonHost; without one, a slim
    # title bar is added above the content. Call once its content and ResizeMode are set.
    param(
        [Parameter(Mandatory)] [System.Windows.Window]$Window,
        [System.Windows.FrameworkElement]$TitleBar,
        [System.Windows.Controls.Panel]$ButtonHost
    )
    $caption = $null
    if (-not $TitleBar) {
        $TitleBar = [System.Windows.Markup.XamlReader]::Parse($script:TitleBarXaml)
        $ButtonHost = $TitleBar.FindName('caption_buttons')
        $caption = $TitleBar.FindName('title_caption')
        $icon = $TitleBar.FindName('title_icon')
        if ($Window.Icon) { $icon.Source = $Window.Icon } else { $icon.Visibility = 'Collapsed' }
        $title = [System.Windows.Data.Binding]::new('Title')
        $title.Source = $Window
        $null = $TitleBar.FindName('title_text').SetBinding([System.Windows.Controls.TextBlock]::TextProperty, $title)
        $content = $Window.Content
        $Window.Content = $null
        $dock = [System.Windows.Controls.DockPanel]::new()
        [System.Windows.Controls.DockPanel]::SetDock($TitleBar, 'Top')
        $null = $dock.Children.Add($TitleBar)
        $null = $dock.Children.Add($content)
        $Window.Content = $dock
    }
    # Réduire only for a window in the taskbar: a dialog reduced on its own would leave the main window blocked.
    $resizable = $Window.ResizeMode -in 'CanResize', 'CanResizeWithGrip'
    $buttons = [ordered]@{}
    if ($Window.ResizeMode -ne 'NoResize' -and $Window.ShowInTaskbar) { $buttons.caption_minimize = @{ Glyph = 0xE921; Tip = (Tr 'Réduire') } }
    if ($resizable) { $buttons.caption_maximize = @{ Glyph = 0xE922; Tip = (Tr 'Agrandir') } }
    $buttons.caption_close = @{ Glyph = 0xE8BB; Tip = (Tr 'Fermer') }
    $maximize = $null
    foreach ($name in $buttons.Keys) {
        $button = [System.Windows.Controls.Button]::new()
        $button.Name = $name
        $button.Content = [string][char]$buttons[$name].Glyph
        $button.ToolTip = $buttons[$name].Tip
        [System.Windows.Automation.AutomationProperties]::SetName($button, $buttons[$name].Tip)
        $button.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, $(if ($name -eq 'caption_close') { 'Btn.CaptionClose' } else { 'Btn.Caption' }))
        $button.Add_Click({
            param($control)
            $window = [System.Windows.Window]::GetWindow($control)
            switch ($control.Name) {
                'caption_minimize' { [System.Windows.SystemCommands]::MinimizeWindow($window) }
                'caption_maximize' {
                    if ($window.WindowState -eq 'Maximized') { [System.Windows.SystemCommands]::RestoreWindow($window) }
                    else { [System.Windows.SystemCommands]::MaximizeWindow($window) }
                }
                'caption_close' { [System.Windows.SystemCommands]::CloseWindow($window) }
            }
        })
        $null = $ButtonHost.Children.Add($button)
        if ($name -eq 'caption_maximize') { $maximize = $button }
    }
    # What's clickable in the title bar stays so; the rest of it moves the window.
    $clickable = {
        param($element)
        if ($element -is [System.Windows.Controls.Control]) { [System.Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome($element, $true) }
        foreach ($child in [System.Windows.LogicalTreeHelper]::GetChildren($element)) {
            if ($child -is [System.Windows.DependencyObject]) { & $clickable $child }
        }
    }
    & $clickable $TitleBar

    $chrome = [System.Windows.Shell.WindowChrome]::new()
    $chrome.CaptionHeight = 32
    $chrome.CornerRadius = [System.Windows.CornerRadius]::new(0)
    $chrome.GlassFrameThickness = [System.Windows.Thickness]::new(0, 0, 0, 1)
    $chrome.UseAeroCaptionButtons = $false
    $chrome.ResizeBorderThickness = if ($resizable) { [System.Windows.SystemParameters]::WindowResizeBorderThickness } else { [System.Windows.Thickness]::new(0) }
    [System.Windows.Shell.WindowChrome]::SetWindowChrome($Window, $chrome)
    $script:WindowChromes[$Window] = @{ Chrome = $chrome; TitleBar = $TitleBar; Buttons = $ButtonHost; Caption = $caption; Maximize = $maximize }

    $TitleBar.Add_SizeChanged({ param($bar) Update-WindowCaption ([System.Windows.Window]::GetWindow($bar)) })
    $Window.Add_StateChanged({ param($window) Update-WindowCaption $window })
    $Window.Add_Activated({ param($window) Set-WindowCaptionFade $window $false })
    $Window.Add_Deactivated({ param($window) Set-WindowCaptionFade $window $true })
    $Window.Add_Closed({ param($window) $script:WindowChromes.Remove($window) })
    # A window sized to its content counts Windows' own title bar and frame the first time: measured again once shown,
    # it loses that room (which would stay black, bottom and right).
    if ($Window.SizeToContent -ne 'Manual') {
        $Window.Add_ContentRendered({
            param($window)
            $sizing = $window.SizeToContent
            $window.SizeToContent = 'Manual'
            $window.SizeToContent = $sizing
        })
    }
    # A window opened over another stays within the work area of its screen, before it's drawn. WPF already keeps a
    # window centered over its owner on the owner's screen, but neither shrinks one taller than that screen nor checks a
    # place set by hand.
    $Window.Add_SourceInitialized({ param($window) if ($window.Owner) { Set-WindowInWorkArea $window } })
    Update-WindowCaption $Window
}

#region Screens

$script:FormsScreen = $false

function Get-ScreenWorkArea([System.Windows.Rect]$Rect = [System.Windows.Rect]::Empty) {
    # The work area of the screen that holds most of $Rect, or the nearest one, as Windows picks a window's screen, in
    # WPF's units; the main screen's without $Rect, or before a window has a place. Repère runs aware of the system's
    # DPI (pwsh), not of each screen's: one scale for every screen.
    $main = [System.Windows.SystemParameters]::WorkArea
    if ($Rect.IsEmpty -or [double]::IsNaN($Rect.X) -or [double]::IsNaN($Rect.Y) -or [double]::IsNaN($Rect.Width) -or [double]::IsNaN($Rect.Height)) { return $main }
    if (-not $script:FormsScreen) {
        Add-Type -AssemblyName System.Windows.Forms
        $script:FormsScreen = $true
    }
    $scale = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth
    $pixels = [System.Drawing.Rectangle]::new([int]($Rect.X * $scale), [int]($Rect.Y * $scale),
                                              [Math]::Max(1, [int]($Rect.Width * $scale)), [Math]::Max(1, [int]($Rect.Height * $scale)))
    $area = [System.Windows.Forms.Screen]::FromRectangle($pixels).WorkingArea
    [System.Windows.Rect]::new($area.X / $scale, $area.Y / $scale, $area.Width / $scale, $area.Height / $scale)
}

function Get-CursorWorkArea([int[]]$Pixel) {
    # In WPF's units. $Pixel: where the pointer was as Repère was launched (Get-RepereLaunchCursor), else where it is
    # now.
    if (-not $script:FormsScreen) {
        Add-Type -AssemblyName System.Windows.Forms
        $script:FormsScreen = $true
    }
    $point = if ($Pixel -and $Pixel.Count -eq 2) { [System.Drawing.Point]::new($Pixel[0], $Pixel[1]) } else { [System.Windows.Forms.Cursor]::Position }
    $scale = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth
    $area = [System.Windows.Forms.Screen]::FromPoint($point).WorkingArea
    [System.Windows.Rect]::new($area.X / $scale, $area.Y / $scale, $area.Width / $scale, $area.Height / $scale)
}

function Get-RectInArea([System.Windows.Rect]$Rect, [System.Windows.Rect]$Area) {
    # Moved the least it can be: up or left until its bottom and right are in, then down or right until its top and left
    # are, so its title bar can always be reached. Larger than $Area, it's shrunk to it.
    $width = [Math]::Min($Rect.Width, $Area.Width)
    $height = [Math]::Min($Rect.Height, $Area.Height)
    $left = [Math]::Max($Area.Left, [Math]::Min($Rect.Left, $Area.Right - $width))
    $top = [Math]::Max($Area.Top, [Math]::Min($Rect.Top, $Area.Bottom - $height))
    [System.Windows.Rect]::new($left, $top, $width, $height)
}

function Set-WindowInWorkArea([System.Windows.Window]$Window) {
    # Moved first, then shrunk if it's still too large, its minimum size with it (a large text on a small screen). A
    # window that sizes itself to its content isn't shrunk: Update-WindowHeightCap keeps it shorter than the screen.
    # Maximized or minimized, Windows places it.
    if ($Window.WindowState -ne 'Normal') { return }
    $width = if ($Window.ActualWidth -gt 0) { $Window.ActualWidth } else { $Window.Width }
    $height = if ($Window.ActualHeight -gt 0) { $Window.ActualHeight } else { $Window.Height }
    if ([double]::IsNaN($Window.Left) -or [double]::IsNaN($Window.Top) -or [double]::IsNaN($width) -or [double]::IsNaN($height)) { return }
    $place = [System.Windows.Rect]::new($Window.Left, $Window.Top, $width, $height)
    $fit = Get-RectInArea $place (Get-ScreenWorkArea $place)
    if ($fit.Width -lt $width -and $Window.SizeToContent -notin 'Width', 'WidthAndHeight') {
        $Window.MinWidth = [Math]::Min($Window.MinWidth, $fit.Width)
        $Window.Width = $fit.Width
    }
    if ($fit.Height -lt $height -and $Window.SizeToContent -notin 'Height', 'WidthAndHeight') {
        $Window.MinHeight = [Math]::Min($Window.MinHeight, $fit.Height)
        $Window.Height = $fit.Height
    }
    if ($fit.Left -ne $Window.Left) { $Window.Left = $fit.Left }
    if ($fit.Top -ne $Window.Top) { $Window.Top = $fit.Top }
}

#endregion

function Update-WindowHeightCap([System.Windows.Window]$Window) {
    # Sized to its content, the window stays shorter than its screen, and its content scrolls. Sized by hand or
    # maximized, the content has all the window's room: a fixed MaxHeight would leave a band above and below it, WPF
    # centring an element in a larger slot.
    $place = if ($Window.IsLoaded) { [System.Windows.Rect]::new($Window.Left, $Window.Top, $Window.ActualWidth, $Window.ActualHeight) } else { [System.Windows.Rect]::Empty }
    $area = Get-ScreenWorkArea $place
    $sizing = $Window.WindowState -eq 'Normal' -and $Window.SizeToContent -ne 'Manual'
    $Window.Content.MaxHeight = if ($sizing) { ($area.Height - 40) / $script:UiScale.ScaleY } else { [double]::PositiveInfinity }
    if ($sizing -and $Window.IsLoaded) { Set-WindowInWorkArea $Window }
}

function Register-WindowHeightCap([System.Windows.Window]$Window) {
    # For a window with SizeToContent whose content scrolls.
    Update-WindowHeightCap $Window
    $Window.Add_SizeChanged({ param($window) Update-WindowHeightCap $window })
    $Window.Add_StateChanged({ param($window) Update-WindowHeightCap $window })
}

function Register-OwnerFocus([System.Windows.Window]$Window) {
    # For a window that leaves its owner usable: when it closes while it's the active one, Windows gives the focus to
    # the next window in its own order, which can be another application's, and Repère goes behind it, as if minimized.
    # So the window it was opened from is activated first: its Tag's ReturnTo (a group's Propriétés opened from Comparer
    # les groupes is owned by the main window, so it outlives the comparison), while that's shown, otherwise its owner.
    $Window.Add_Closing({ param($window) Set-OwnerFocus $window })
}

function Set-OwnerFocus($Window) {
    # For a window that may refuse to close (Paramètres): called once it's sure to close or hide, just before.
    if (-not $Window.IsActive -or $script:Settings.Exiting) { return }
    $back = if ($Window.Tag -is [hashtable] -and $Window.Tag['ReturnTo'] -is [System.Windows.Window]) { $Window.Tag['ReturnTo'] }
    if (-not $back -or -not $back.IsVisible) { $back = $Window.Owner }
    if ($back -and $back.IsVisible -and $back.WindowState -ne 'Minimized') { $null = $back.Activate() }
}

function Update-WindowCaption($Window) {
    # The text size scales the title bar, so the part that moves the window follows. Maximized, Windows puts the
    # window's edges off the screen: the content keeps clear of them.
    $entry = $script:WindowChromes[$Window]
    if (-not $entry) { return }
    $height = if ($entry.TitleBar.ActualHeight) { $entry.TitleBar.ActualHeight } elseif ($entry.TitleBar.Height -gt 0) { $entry.TitleBar.Height } else { 32 }
    $entry.Chrome.CaptionHeight = $height * $script:UiScale.ScaleY
    $maximized = $Window.WindowState -eq 'Maximized'
    if ($Window.Content -is [System.Windows.FrameworkElement]) {
        # The edge Windows hides: its resize border and the padding around it (4 pixels at 100 %).
        $edge = [System.Windows.SystemParameters]::WindowResizeBorderThickness.Left + $script:MaximizedPadding
        $Window.Content.Margin = [System.Windows.Thickness]::new($(if ($maximized) { $edge } else { 0 }))
    }
    if ($entry.Maximize) {
        $entry.Maximize.Content = [string][char]$(if ($maximized) { 0xE923 } else { 0xE922 })
        $entry.Maximize.ToolTip = if ($maximized) { Tr 'Restaurer' } else { Tr 'Agrandir' }
        [System.Windows.Automation.AutomationProperties]::SetName($entry.Maximize, $entry.Maximize.ToolTip)
    }
}

function Set-WindowCaptionFade($Window, [bool]$Faded) {
    $entry = $script:WindowChromes[$Window]
    if (-not $entry) { return }
    $opacity = if ($Faded) { 0.55 } else { 1.0 }
    $entry.Buttons.Opacity = $opacity
    if ($entry.Caption) { $entry.Caption.Opacity = $opacity }
}

#endregion

function Register-UiText {
    # Every window, right-click menu and tooltip takes the font, the weight and the scale as it opens: registered once
    # for the whole application, so windows built anywhere follow. Text set to another font on purpose (Consolas for
    # BitLocker keys and LAPS passwords) keeps it.
    $follow = {
        param($element)
        $element.SetResourceReference([System.Windows.Controls.Control]::FontFamilyProperty, 'R.FontFamily')
        $element.SetResourceReference([System.Windows.Controls.Control]::FontWeightProperty, 'R.FontWeight')
        $content = if ($element -is [System.Windows.Window]) { $element.Content } else { $element }
        if ($content -is [System.Windows.FrameworkElement]) { $content.LayoutTransform = $script:UiScale }
        # A menu and its submenus on whole pixels: an icon at a fractional place could come out a pixel taller on one
        # redraw than on the next, as the pointer went over the items (#275). Not a ContextMenu style: one in the
        # application's resources would replace Fluent's.
        if ($element -is [System.Windows.Controls.ContextMenu]) { $element.UseLayoutRounding = $true }
        if ($element -is [System.Windows.Window] -and -not $script:BaseMinSize.ContainsKey($element)) {
            $script:BaseMinSize[$element] = @{ Width = $element.MinWidth; Height = $element.MinHeight }
            Set-WindowMinSize $element
            $element.Add_Closed({ param($window) $script:BaseMinSize.Remove($window); $script:ContentMinWidth.Remove($window) })
        }
    }
    [System.Windows.EventManager]::RegisterClassHandler([System.Windows.Window], [System.Windows.FrameworkElement]::LoadedEvent, [System.Windows.RoutedEventHandler]$follow)
    [System.Windows.EventManager]::RegisterClassHandler([System.Windows.Controls.ContextMenu], [System.Windows.Controls.ContextMenu]::OpenedEvent, [System.Windows.RoutedEventHandler]$follow)
    [System.Windows.EventManager]::RegisterClassHandler([System.Windows.Controls.ToolTip], [System.Windows.Controls.ToolTip]::OpenedEvent, [System.Windows.RoutedEventHandler]$follow)
}

function Initialize-Theme {
    # Call once, before any window.
    Read-Appearance
    $app = [System.Windows.Application]::Current
    if (-not $app) { $app = [System.Windows.Application]::new() }
    $app.Resources = [System.Windows.Markup.XamlReader]::Parse($script:SharedResources)
    Set-UiText
    Set-UiDensity
    Register-UiText
    try {
        Update-ThemeResource
    }
    catch {
        # A hand-edited settings file shouldn't keep Repère from starting.
        Write-Host ((Tr 'Thème ignoré : {0}') -f $_)
        $script:Appearance.Scheme = 'Repere'
        Update-ThemeResource
    }
    # Windows' high contrast switched on or off while Repère runs: followed once the system colors have changed.
    [System.Windows.SystemParameters]::add_StaticPropertyChanged([System.ComponentModel.PropertyChangedEventHandler]{
        param($Sender, $Event)
        if ($Event.PropertyName -ne 'HighContrast') { return }
        $null = [System.Windows.Application]::Current.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action]{
            try { Update-ThemeResource; Update-AppearancePanel } catch { Write-Verbose "High contrast not followed: $_" }
        })
    })
}

#endregion

#region Apparence menu

# Id: the theme being edited, $null for a new one. PreviewVariant: the mode the windows show it in. Updating: the color
# controls are being set from code, so that their change events don't loop. Base: the preset the theme
# was made from, $null for none. Copied: the colors that came from it, by mode, and what makes them give way
# (Set-EditorBase, Update-CopiedColor). HighContrast: Contraste élevé.
$script:Editor = @{ Id = $null; Accent = '#6A48F2'; Tint = 'Teinté'; PreviewVariant = 'Light'; Updating = $false; Colors = @{ Light = @{}; Dark = @{} }; Copied = $null; HighContrast = $false; Base = $null }
# Personnaliser les couleurs: a small window over the main one, so that Repère itself shows the colors. Root: its
# content, made with Paramètres'. Window: made the first time it opens, then hidden rather than closed. Group: the index
# of the group of colors shown. Part: the keys of those of the part of Repère clicked, shown instead ($null for none).
# Start: the theme's own colors by mode, as they were when the window opened, for Annuler. Direct: it was opened from the
# list of themes, where Annuler goes back.
$script:ColorPanel = @{ Root = $null; Window = $null; Group = 0; Part = $null; Direct = $false; Start = @{ Light = @{}; Dark = @{} } }
# Clicking a part of the main window to bring its colors up. Layer: over the main window's page, it takes the clicks; the
# tabs above it take their own.
# Content: that page. Outline: around Element, the part under the pointer.
# Marks: around every place that uses the color pointed at in the Couleurs window, over the whole window.
$script:ColorPick = @{ Layer = $null; Content = $null; Outline = $null; Element = $null; Marks = $null }
# The colors that go together: with one of them in the part clicked, the others are offered too, for they only show under
# the pointer, or once pressed.
$script:ColorFamilies = @(
    ,@('Control', 'ControlHover', 'ControlPressed')
    ,@('Accent', 'AccentHover', 'AccentPressed', 'OnAccent')
    ,@('Surface', 'RowHover')
    ,@('Selection', 'SelectionHover')
    ,@('SuccessBg', 'SuccessText', 'SuccessBorder')
    ,@('WarnBg', 'WarnText', 'WarnBorder')
    ,@('DangerBg', 'DangerText', 'DangerBorder')
)
$script:ThemeModes = [ordered]@{ theme_system = 'Système'; theme_light = 'Clair'; theme_dark = 'Sombre' }
# Variant: the one the list's colors were drawn for. Updating: it's being filled from code, so its selection picks
# nothing.
$script:ThemeList = @{ Variant = $null; Updating = $false }
# The theme tried while the list is open: the one to try once the highlight settles (Key) and the one showing (Shown,
# $null when it's the chosen one). The timer between the two keeps a run down the list from recoloring every row.
$script:ThemePreview = @{ Key = $null; Shown = $null; Timer = $null }

function New-Color([string]$Hex, [byte]$Alpha = 255) {
    $rgb = ConvertFrom-HexColor $Hex
    [System.Windows.Media.Color]::FromArgb($Alpha, $rgb[0], $rgb[1], $rgb[2])
}

function New-ThemeListItem([string]$Key, $Spec, [string]$Variant) {
    $c = Get-ThemeBrush $Variant $Spec
    [pscustomobject]@{ Key = $Key; Name = $Spec.Name; Border = $c['R.BorderStrong']; Bg = $c['R.Bg']; Accent = $c['R.Accent'] }
}

function Add-ThemeListItem($List, [string]$Variant) {
    # The presets, then the user's themes under their heading.
    foreach ($key in $script:Presets.Keys) { $List.Items.Add((New-ThemeListItem $key $script:Presets[$key] $Variant)) | Out-Null }
    if ($script:Appearance.CustomThemes.Count) {
        $heading = [System.Windows.Controls.ComboBoxItem]::new()
        $heading.Content = [System.Windows.Markup.XamlReader]::Parse("<StackPanel xmlns=`"http://schemas.microsoft.com/winfx/2006/xaml/presentation`"><Border Height=`"1`" Margin=`"-8,0,-8,6`" Background=`"{DynamicResource R.Border}`"/><TextBlock Text=`"$(ConvertTo-XamlValue (Tr 'Mes thèmes'))`" FontSize=`"12`" Foreground=`"{DynamicResource R.Muted}`"/></StackPanel>")
        $heading.IsEnabled = $false
        [System.Windows.Automation.AutomationProperties]::SetName($heading, (Tr 'Mes thèmes'))
        $List.Items.Add($heading) | Out-Null
    }
    foreach ($theme in $script:Appearance.CustomThemes) { $List.Items.Add((New-ThemeListItem $theme.Id $theme $Variant)) | Out-Null }
}

function Update-ThemeList {
    # The theme chosen is selected by Update-AppearancePanel.
    $list = $script:AppearanceRoot.FindName('theme_list')
    $variant = if ($script:CurrentVariant -eq 'Dark') { 'Dark' } else { 'Light' }
    $script:ThemeList.Variant = $script:CurrentVariant
    $script:ThemeList.Updating = $true
    try {
        $list.Items.Clear()
        Add-ThemeListItem $list $variant
    }
    finally { $script:ThemeList.Updating = $false }
}

function Get-HexBoxXaml([string]$Name, [string]$ReadAs, [string]$ToolTip) {
    # Its # is drawn before it, so only the six digits are typed (Repair-HexBox drops a # typed or pasted).
    $tip = if ($ToolTip) { " ToolTip=`"$ToolTip`"" }
    "<Grid><Grid.ColumnDefinitions><ColumnDefinition Width=`"Auto`"/><ColumnDefinition Width=`"*`"/></Grid.ColumnDefinitions>" +
    "<TextBlock Text=`"#`" Foreground=`"{DynamicResource R.Muted}`" Margin=`"8,0,0,0`" VerticalAlignment=`"Center`"/>" +
    "<TextBox x:Name=`"$Name`" Grid.Column=`"1`" Style=`"{StaticResource Text.Bare}`" Padding=`"2,0,4,0`" VerticalAlignment=`"Center`" AutomationProperties.Name=`"$ReadAs`"$tip/></Grid>"
}

function Get-PickXaml($Choices) {
    # Each choice: its name, its text and, if any, its tooltip.
    $toggles = foreach ($choice in $Choices) {
        $tip = if ($choice.Count -gt 2) { " ToolTip=`"$($choice[2])`"" }
        "<ToggleButton x:Name=`"$($choice[0])`" Style=`"{StaticResource Toggle.Pick}`" Content=`"$($choice[1])`"$tip/>"
    }
    "<Border Style=`"{StaticResource Pick.Track}`"><UniformGrid Rows=`"1`">$($toggles -join '')</UniformGrid></Border>"
}

function Get-SettingRowXaml([string]$Title, [string]$Note, [string]$Control, [string]$NoteName, [switch]$First, [switch]$Tall) {
    # -NoteName: the note is set in code, and hides when it's ''. Rows after the first have a line above them. -Tall: a
    # control of several lines, whose title is level with the first.
    $line = if (-not $First) { '<Border Height="1" Background="{DynamicResource R.Border}"/>' }
    $name = if ($NoteName) { " x:Name=`"$NoteName`"" }
    $place = if ($Tall) { 'VerticalAlignment="Top" Margin="0,14,0,8"' } else { 'VerticalAlignment="Center"' }
    $inside = if ($Tall) { ' Margin="0,6"' }
    $text = if ($Note) { " Text=`"$Note`"" }
    $noteXaml = if ($Note -or $NoteName) {
        @"
    <TextBlock$name$text FontSize="12" TextWrapping="Wrap">
      <TextBlock.Style>
        <Style TargetType="TextBlock" BasedOn="{StaticResource Txt.Muted}">
          <Style.Triggers><Trigger Property="Text" Value=""><Setter Property="Visibility" Value="Collapsed"/></Trigger></Style.Triggers>
        </Style>
      </TextBlock.Style>
    </TextBlock>
"@
    }
    @"
$line<Grid MinHeight="56" Margin="16,6">
  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="24"/><ColumnDefinition Width="340"/></Grid.ColumnDefinitions>
  <StackPanel $place>
    <TextBlock Text="$Title" FontWeight="{DynamicResource R.FontWeightStrong}"/>
$noteXaml
  </StackPanel>
  <Border Grid.Column="2" VerticalAlignment="Center"$inside>$Control</Border>
</Grid>
"@
}

function Get-ColorEntryXaml([string]$Name, [string]$NoteName, [switch]$First) {
    # The row that opens the Couleurs window, the same in the list of themes and in the editor.
    $button = "<Button x:Name=`"$Name`" AutomationProperties.Name=`"$(Tr 'Personnaliser les couleurs')`" ToolTipService.ShowOnDisabled=`"True`"><StackPanel Orientation=`"Horizontal`">{{icon:palette:14}}<TextBlock Text=`"$(Tr 'Personnaliser les couleurs')`" Margin=`"6,0,0,0`"/></StackPanel></Button>"
    Get-SettingRowXaml (Tr 'Couleurs du thème') (Tr 'Cliquez une partie de Repère pour changer ses couleurs') $button $NoteName -First:$First
}

function Get-AppearanceXaml {
    $picks = foreach ($key in $script:Presets.Keys) {
        $preset = $script:Presets[$key]
        "<Button x:Name=`"editor_pick_$key`" Style=`"{StaticResource Btn.Swatch}`" Padding=`"1`" Margin=`"0`" ToolTip=`"$($preset.Name)`" AutomationProperties.Name=`"$($preset.Name)`"><Border x:Name=`"editor_ring_$key`" Width=`"26`" Height=`"26`" CornerRadius=`"13`" BorderThickness=`"2`" Padding=`"2`"><Border CornerRadius=`"9`" BorderBrush=`"{DynamicResource R.BorderStrong}`" BorderThickness=`"1`" Background=`"$($preset.Accent)`"/></Border></Button>"
    }
    # Each mode in the theme's colors there (Update-EditorColor), its state in words as well as by its outline.
    $modes = foreach ($mode in @(@('light', (Tr 'Clair'), (Tr 'Voir le thème en mode clair'), 'sun'), @('dark', (Tr 'Sombre'), (Tr 'Voir le thème en mode sombre'), 'moon'))) {
        $v = $mode[0]
        @"
<ToggleButton x:Name="editor_preview_$v" Style="{StaticResource Toggle.Mode}" ToolTip="$($mode[2])" AutomationProperties.Name="$($mode[1])">
  <Border x:Name="editor_mode_$v" CornerRadius="6" Padding="14,10">
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <ContentControl x:Name="editor_mode_icon_$v" Focusable="False" VerticalAlignment="Center">{{icon:$($mode[3]):20}}</ContentControl>
      <StackPanel Grid.Column="1" Margin="12,0" VerticalAlignment="Center">
        <TextBlock x:Name="editor_mode_name_$v" Text="$($mode[1])" FontSize="14" FontWeight="{DynamicResource R.FontWeightStrong}"/>
        <TextBlock x:Name="editor_mode_state_$v" FontSize="12" TextWrapping="Wrap"/>
      </StackPanel>
      <Border x:Name="editor_mode_accent_$v" Grid.Column="2" CornerRadius="5" Padding="10,4" VerticalAlignment="Center"><TextBlock x:Name="editor_mode_on_$v" Text="$($script:ThemeColors.Accent)" FontSize="12" FontWeight="{DynamicResource R.FontWeightStrong}"/></Border>
    </Grid>
  </Border>
</ToggleButton>
"@
    }
    $nameBox = '<TextBox x:Name="editor_name" MaxLength="30" Tag="Mon thème" AutomationProperties.Name="Nom"/>'
    $accentControl = @"
<StackPanel>
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
    <Button x:Name="pick_accent" Style="{StaticResource Btn.Swatch}" Padding="0" Margin="0" ToolTip="Choisir la couleur" AutomationProperties.Name="Choisir la couleur">
      <Border x:Name="editor_swatch" Width="34" Height="34" CornerRadius="6" BorderBrush="{DynamicResource R.Border}" BorderThickness="1"/>
    </Button>
    <Border Grid.Column="1" Style="{StaticResource Field}" Margin="8,0,0,0" Height="34">$(Get-HexBoxXaml 'editor_accent' "Couleur d'accent")</Border>
  </Grid>
  <UniformGrid Rows="1" Margin="-2,8">$($picks -join '')</UniformGrid>
  <ToggleButton x:Name="editor_high_contrast" ToolTip="Du noir, du blanc et des bordures marquées, avec votre accent, dans les deux modes" AutomationProperties.Name="Contraste élevé">
    <StackPanel Orientation="Horizontal">{{icon:contrast:14}}<TextBlock Text="Contraste élevé" Margin="6,0,0,0"/></StackPanel>
  </ToggleButton>
</StackPanel>
"@
    # Going through the open list tries each theme (Show-ThemePreview); only picking one keeps it.
    # The editor's Partir de lists the same themes.
    $themeList, $baseList = foreach ($list in @(@('theme_list', (Tr 'Thème')), @('editor_base', (Tr 'Partir de')))) {
        @"
<ComboBox x:Name="$($list[0])" Height="{DynamicResource R.ControlHeight}" FontFamily="Segoe UI" AutomationProperties.Name="$($list[1])"
          IsTextSearchEnabled="True" TextSearch.TextPath="Name" MaxDropDownHeight="420">
  <ComboBox.ItemContainerStyle>
    <Style TargetType="ComboBoxItem" BasedOn="{StaticResource Combo.Item}">
      <Setter Property="AutomationProperties.Name" Value="{Binding Name}"/>
    </Style>
  </ComboBox.ItemContainerStyle>
  <ComboBox.ItemTemplate>
    <DataTemplate>
      <StackPanel Orientation="Horizontal">
        <Grid Width="27" Height="16" VerticalAlignment="Center">
          <Ellipse Width="16" Height="16" HorizontalAlignment="Left" Fill="{Binding Bg}" Stroke="{Binding Border}"/>
          <Ellipse Width="16" Height="16" HorizontalAlignment="Right" Fill="{Binding Accent}" Stroke="{Binding Border}"/>
        </Grid>
        <TextBlock Text="{Binding Name}" VerticalAlignment="Center" Margin="10,0,0,0"/>
      </StackPanel>
    </DataTemplate>
  </ComboBox.ItemTemplate>
</ComboBox>
"@
    }
    # For a preset, Créer and Copier take half the row each. For one of the user's, Créer takes its text's width and
    # Modifier and Supprimer share the rest (Update-AppearancePanel sets the columns).
    $themeActions = @"
<Grid x:Name="theme_actions">
  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
  <Button x:Name="create_theme" Content="Créer un thème" ToolTipService.ShowOnDisabled="True"/>
  <Button x:Name="theme_copy" Grid.Column="1" Content="Copier celui-ci" Margin="8,0,0,0" ToolTip="Créer un thème à partir de celui-ci"/>
  <Button x:Name="theme_edit" Grid.Column="1" Content="Modifier" Margin="8,0,0,0" ToolTip="Modifier ce thème"/>
  <Button x:Name="theme_delete" Grid.Column="2" Content="Supprimer" Margin="8,0,0,0" ToolTip="Supprimer ce thème"/>
</Grid>
"@
    $fontList = @"
<ComboBox x:Name="text_font" Height="{DynamicResource R.ControlHeight}" FontFamily="Segoe UI" AutomationProperties.Name="Police"
          IsTextSearchEnabled="True" TextSearch.TextPath="Name" MaxDropDownHeight="420">
  <ComboBox.ItemContainerStyle>
    <Style TargetType="ComboBoxItem" BasedOn="{StaticResource Combo.Item}">
      <Setter Property="AutomationProperties.Name" Value="{Binding Name}"/>
    </Style>
  </ComboBox.ItemContainerStyle>
  <ComboBox.ItemTemplate>
    <DataTemplate><TextBlock Text="{Binding Name}" FontFamily="{Binding Family}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/></DataTemplate>
  </ComboBox.ItemTemplate>
</ComboBox>
"@
    # The restart button shows once the language chosen isn't the one this run is in (Update-LanguageRestart).
    $languageList = "<StackPanel><ComboBox x:Name=`"language_list`" Height=`"{DynamicResource R.ControlHeight}`" FontFamily=`"Segoe UI`" ItemContainerStyle=`"{StaticResource Combo.Item}`" AutomationProperties.Name=`"Langue`"/><Button x:Name=`"language_restart`" Content=`"Redémarrer Repère`" HorizontalAlignment=`"Left`" Margin=`"0,6,0,0`" Padding=`"10,3`" Visibility=`"Collapsed`"/></StackPanel>"
    Expand-Icon @"
<Grid>
  <!-- All of it in Segoe UI whatever font is chosen: a font that can't be read must not hide the way back. Each list is
       given it too, for its popup. -->
  <StackPanel x:Name="gallery_page" TextElement.FontFamily="Segoe UI">
    <TextBlock Text="Apparence" FontSize="15" FontWeight="{DynamicResource R.FontWeightTitle}"/>

    <TextBlock Text="Couleurs" FontSize="13" FontWeight="{DynamicResource R.FontWeightStrong}" Foreground="{DynamicResource R.Muted}" Margin="0,14,0,6"/>
    <Border Style="{StaticResource Card}">
      <StackPanel>
        $(Get-SettingRowXaml (Tr 'Mode') '' (Get-PickXaml @(@('theme_system', (Tr 'Selon le système')), @('theme_light', (Tr 'Clair')), @('theme_dark', (Tr 'Sombre')))) -First)
        $(Get-SettingRowXaml (Tr 'Thème') '' $themeList)
        $(Get-ColorEntryXaml 'customize_colors')
        $(Get-SettingRowXaml (Tr 'Mes thèmes') '' $themeActions 'theme_own_note')
      </StackPanel>
    </Border>

    <Grid Margin="0,14,0,6">
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <TextBlock Text="Texte" FontSize="13" FontWeight="{DynamicResource R.FontWeightStrong}" Foreground="{DynamicResource R.Muted}" VerticalAlignment="Bottom"/>
      <!-- Outlined, so it reads as a button beside the heading (#186). -->
      <Button x:Name="text_reset" Grid.Column="1" Padding="10,3" MinHeight="0" Content="Par défaut" ToolTip="Segoe UI, taille et épaisseur normales"
              ToolTipService.ShowOnDisabled="True"/>
    </Grid>
    <Border Style="{StaticResource Card}">
      <StackPanel>
        $(Get-SettingRowXaml (Tr 'Police') '' $fontList -First)
        $(Get-SettingRowXaml (Tr 'Taille') (Tr 'Texte et icônes') (Get-PickXaml @(@('text_size_normal', (Tr 'Normale'), '100 %'), @('text_size_large', (Tr 'Grande'), '115 %'), @('text_size_larger', (Tr 'Très grande'), '130 %'))))
        $(Get-SettingRowXaml (Tr 'Épaisseur') '' (Get-PickXaml @(@('text_weight_SemiBold', (Tr 'Normale'), (Tr 'Texte semi-gras, titres et noms en gras')), @('text_weight_Bold', (Tr 'Grasse'), (Tr 'Texte en gras, titres et noms plus gras encore')))))
      </StackPanel>
    </Border>

    <TextBlock Text="Affichage et langue" FontSize="13" FontWeight="{DynamicResource R.FontWeightStrong}" Foreground="{DynamicResource R.Muted}" Margin="0,14,0,6"/>
    <Border Style="{StaticResource Card}">
      <StackPanel>
        $(Get-SettingRowXaml (Tr 'Densité') '' (Get-PickXaml @(@('density_compact', (Tr 'Compacte')), @('density_normal', (Tr 'Normale')), @('density_airy', (Tr 'Aérée')))) 'density_note' -First)
        $(Get-SettingRowXaml (Tr 'Langue') (Tr 'Au prochain lancement') $languageList)
      </StackPanel>
    </Border>
  </StackPanel>

  <!-- No mock-up: while it's open, every window of Repère has the theme's colors (Update-ThemeTrial). -->
  <StackPanel x:Name="editor_page" Visibility="Collapsed">
    <Grid Margin="0,0,0,14">
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Button x:Name="editor_back" Style="{StaticResource Btn.Mini}" Width="30" Height="30" VerticalAlignment="Top" ToolTip="Retour aux thèmes" AutomationProperties.Name="Retour aux thèmes">{{icon:back:16}}</Button>
      <StackPanel Grid.Column="1" Margin="8,4,0,0">
        <TextBlock x:Name="editor_title" Text="Nouveau thème" FontSize="15" FontWeight="{DynamicResource R.FontWeightTitle}"/>
        <TextBlock Style="{StaticResource Txt.Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,2,0,0"
                   Text="Repère prend ces couleurs pendant que vous les changez. Rien n'est gardé avant Enregistrer."/>
      </StackPanel>
    </Grid>

    <StackPanel>
      <UniformGrid Rows="1" Margin="-4,0,-4,12">$($modes -join '')</UniformGrid>
      <Border Style="{StaticResource Card}">
        <StackPanel>
          $(Get-SettingRowXaml (Tr 'Nom') '' $nameBox -First)
          <StackPanel x:Name="editor_base_row">$(Get-SettingRowXaml (Tr 'Partir de') (Tr 'Reprend toutes les couleurs de ce thème') $baseList)</StackPanel>
          $(Get-SettingRowXaml (Tr "Couleur d'accent") '' $accentControl 'editor_accent_note' -Tall)
          $(Get-SettingRowXaml (Tr 'Fond') '' (Get-PickXaml @(@('editor_tint_neutre', (Tr 'Neutre'), (Tr 'Gris neutres')), @('editor_tint_teinte', (Tr 'Teinté'), (Tr "Gris teintés de la couleur d'accent")), @('editor_tint_intense', (Tr 'Intense'), (Tr 'Fonds nettement colorés')))) 'editor_tint_note')
          $(Get-ColorEntryXaml 'editor_colors_toggle' 'editor_colors_note')
        </StackPanel>
      </Border>
      $(Get-ColorAdviceXaml 'editor')
      <TextBlock x:Name="editor_error" Foreground="{DynamicResource R.DangerText}" FontSize="12" TextWrapping="Wrap" Margin="0,8,0,0" Visibility="Collapsed"/>
    </StackPanel>

    <Grid Margin="0,14,0,0">
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
      <Button x:Name="editor_delete" Style="{StaticResource Btn.Danger}" Content="Supprimer" Visibility="Collapsed"/>
      <StackPanel Grid.Column="2" Orientation="Horizontal">
        <Button x:Name="editor_cancel" Content="Annuler" MinWidth="90"/>
        <Button x:Name="editor_save" Style="{StaticResource Btn.Primary}" Content="Enregistrer" MinWidth="110" Margin="8,0,0,0"/>
      </StackPanel>
    </Grid>
  </StackPanel>

  $(Get-ColorPickerXaml)
</Grid>
"@
}

function Get-ColorPickerXaml {
    # It writes in the box of the square clicked (Open-ColorPicker). One in Paramètres, for the accent, outside the
    # editor's page so that its keys don't reach the page's (Entrée saves the theme); one in the Couleurs window.
    @"
  <Popup x:Name="color_popup" StaysOpen="False" Placement="Bottom" AllowsTransparency="True" PopupAnimation="Fade" VerticalOffset="4">
    <Border x:Name="picker_panel" Background="{DynamicResource R.Surface}" BorderBrush="{DynamicResource R.Border}" BorderThickness="1" CornerRadius="8" Padding="12" Margin="0,0,10,10">
      <Border.Effect><DropShadowEffect BlurRadius="12" ShadowDepth="2" Opacity="0.25"/></Border.Effect>
      <StackPanel Width="240">
        <Grid x:Name="picker_area" Height="150" Background="Transparent" Cursor="Cross" AutomationProperties.Name="Saturation et luminosité">
          <!-- The three layers square, rounded once together: each rounded on its own, the hue showed at the corners. -->
          <Grid>
            <Grid.Clip><RectangleGeometry Rect="0,0,240,150" RadiusX="6" RadiusY="6"/></Grid.Clip>
            <Border x:Name="picker_hue_fill"/>
            <Border>
              <Border.Background><LinearGradientBrush StartPoint="0,0.5" EndPoint="1,0.5"><GradientStop Color="#FFFFFFFF" Offset="0"/><GradientStop Color="#00FFFFFF" Offset="1"/></LinearGradientBrush></Border.Background>
            </Border>
            <Border>
              <Border.Background><LinearGradientBrush StartPoint="0.5,0" EndPoint="0.5,1"><GradientStop Color="#00000000" Offset="0"/><GradientStop Color="#FF000000" Offset="1"/></LinearGradientBrush></Border.Background>
            </Border>
          </Grid>
          <Border CornerRadius="6" BorderBrush="{DynamicResource R.Border}" BorderThickness="1"/>
          <Canvas IsHitTestVisible="False">
            <Ellipse x:Name="picker_thumb" Width="14" Height="14" Stroke="White" StrokeThickness="2">
              <Ellipse.Effect><DropShadowEffect BlurRadius="3" ShadowDepth="0" Opacity="0.6"/></Ellipse.Effect>
            </Ellipse>
          </Canvas>
        </Grid>
        <Slider x:Name="picker_hue" Style="{StaticResource Slider.Color}" Minimum="0" Maximum="360" SmallChange="1" LargeChange="10" Margin="0,10,0,0" AutomationProperties.Name="Teinte">
          <Slider.Background>
            <LinearGradientBrush StartPoint="0,0.5" EndPoint="1,0.5">
              <GradientStop Color="#FF0000" Offset="0"/><GradientStop Color="#FFFF00" Offset="0.1667"/><GradientStop Color="#00FF00" Offset="0.3333"/>
              <GradientStop Color="#00FFFF" Offset="0.5"/><GradientStop Color="#0000FF" Offset="0.6667"/><GradientStop Color="#FF00FF" Offset="0.8333"/>
              <GradientStop Color="#FF0000" Offset="1"/>
            </LinearGradientBrush>
          </Slider.Background>
        </Slider>
        <Grid Margin="0,10,0,0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <Border x:Name="picker_preview" Width="24" Height="24" CornerRadius="12" BorderBrush="{DynamicResource R.Border}" BorderThickness="1" VerticalAlignment="Center"/>
          <Border Grid.Column="1" Style="{StaticResource Field}" Margin="8,0,0,0" Height="30">$(Get-HexBoxXaml 'picker_hex' 'Code de la couleur')</Border>
          <Button x:Name="picker_auto" Grid.Column="2" Style="{StaticResource Btn.Ghost}" Margin="6,0,0,0" Padding="8,3" MinHeight="0" Content="Automatique" ToolTip="Vider la case : la couleur tirée de l'accent et du fond"/>
        </Grid>
      </StackPanel>
    </Border>
  </Popup>
"@
}

function Get-ColorAdviceXaml([string]$Prefix, [switch]$Fix) {
    # In the editor and in the Couleurs window, each by its $Prefix. Neither stops the theme from being saved. -Fix: with
    # Corriger, in the Couleurs window, whose arrows undo it.
    $button = if ($Fix) { "<Button x:Name=`"${Prefix}_fix`" Grid.Row=`"1`" Grid.Column=`"1`" Content=`"Corriger`" ToolTip=`"Changer juste assez les couleurs en cause pour qu'elles se lisent`" VerticalAlignment=`"Center`" Margin=`"12,6,0,0`"/>" }
    @"
<TextBlock x:Name="${Prefix}_system" Style="{StaticResource Txt.Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,10,0,0" Visibility="Collapsed"
           Text="Le contraste élevé de Windows est activé : Repère garde ses couleurs, et celles du thème ne se voient pas."/>
<Border x:Name="${Prefix}_contrast_panel" Visibility="Collapsed" Background="{DynamicResource R.WarnBg}" BorderBrush="{DynamicResource R.WarnBorder}" BorderThickness="1" CornerRadius="8" Padding="12,8" Margin="0,10,0,0">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <StackPanel Grid.ColumnSpan="2">
      <TextBlock Text="Contraste faible" Foreground="{DynamicResource R.WarnText}" FontSize="12" FontWeight="{DynamicResource R.FontWeightStrong}"/>
      <TextBlock x:Name="${Prefix}_contrast" Foreground="{DynamicResource R.WarnText}" FontSize="12" TextWrapping="Wrap" LineHeight="18" Margin="0,2,0,0"/>
    </StackPanel>
    <TextBlock Grid.Row="1" Text="Le thème peut quand même être enregistré." Foreground="{DynamicResource R.WarnText}" FontSize="11.5" Opacity="0.8" TextWrapping="Wrap" VerticalAlignment="Center" Margin="0,4,0,0"/>
    $button
  </Grid>
</Border>
"@
}

function Get-ColorPanelXaml {
    # One group of colors in one mode at a time (Show-ColorGroup). An empty box shows, in grey, the color it gets from the
    # accent and the Fond (Update-EditorColor).
    $index = 0
    $tabs = foreach ($tab in $script:ThemeColorTabs) { , @("color_group_$index", $tab, @($script:ThemeColorGroups.Keys)[$index]); $index++ }
    $index = 0
    $groups = foreach ($group in $script:ThemeColorGroups.Keys) {
        foreach ($variant in @(@('light', (Tr 'clair')), @('dark', (Tr 'sombre')))) {
            $rows = foreach ($key in $script:ThemeColorGroups[$group]) {
                $label = $script:ThemeColors[$key]
                "<Grid x:Name=`"color_row_${key}_$($variant[0])`" Background=`"Transparent`" Margin=`"0,6,0,0`"><Grid.ColumnDefinitions><ColumnDefinition Width=`"*`"/><ColumnDefinition Width=`"Auto`"/><ColumnDefinition Width=`"96`"/><ColumnDefinition Width=`"Auto`"/></Grid.ColumnDefinitions>" +
                "<TextBlock Text=`"$label`" VerticalAlignment=`"Center`" TextWrapping=`"Wrap`" Margin=`"0,0,8,0`"/>" +
                "<Button x:Name=`"pick_${key}_$($variant[0])`" Grid.Column=`"1`" Style=`"{StaticResource Btn.Swatch}`" Padding=`"0`" Margin=`"0`" VerticalAlignment=`"Center`" ToolTip=`"Choisir la couleur`" AutomationProperties.Name=`"$label, $($variant[1])`">" +
                "<Border x:Name=`"editor_swatch_${key}_$($variant[0])`" Width=`"26`" Height=`"26`" CornerRadius=`"5`" BorderBrush=`"{DynamicResource R.BorderStrong}`" BorderThickness=`"1`"/></Button>" +
                "<Border Grid.Column=`"2`" Style=`"{StaticResource Field}`" Margin=`"6,0,0,0`" Height=`"30`">$(Get-HexBoxXaml "editor_color_${key}_$($variant[0])" "$label, $($variant[1])" 'Vide : couleur automatique')</Border>" +
                "<Button x:Name=`"color_undo_${key}_$($variant[0])`" Grid.Column=`"3`" Style=`"{StaticResource Btn.Mini}`" Margin=`"4,0,0,0`" VerticalAlignment=`"Center`" Visibility=`"Hidden`" ToolTip=`"Annuler ce changement`" AutomationProperties.Name=`"$(ConvertTo-XamlValue ((Tr 'Annuler le changement : {0}') -f $label))`">{{icon:undo:16}}</Button></Grid>"
            }
            "<StackPanel x:Name=`"color_rows_${index}_$($variant[0])`" Visibility=`"Collapsed`">$($rows -join '')</StackPanel>"
        }
        $index++
    }
    $samples = foreach ($sample in @(@('Success', (Tr 'Succès')), @('Warn', (Tr 'Avertissement')), @('Danger', (Tr 'Erreur')))) {
        "<Border x:Name=`"color_sample_$($sample[0])`" BorderThickness=`"1`" CornerRadius=`"5`" Padding=`"8,3`" Margin=`"0,0,6,0`"><TextBlock x:Name=`"color_sample_text_$($sample[0])`" Text=`"$($sample[1])`" FontSize=`"12`"/></Border>"
    }
    Expand-Icon @"
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      Background="{DynamicResource R.Bg}" TextElement.Foreground="{DynamicResource R.Text}" TextElement.FontFamily="Segoe UI">
  <DockPanel Margin="16,6,16,16">
    <StackPanel DockPanel.Dock="Top">
      $(Get-PickXaml @(@('color_mode_light', (Tr 'Clair'), (Tr 'Voir le thème en mode clair')), @('color_mode_dark', (Tr 'Sombre'), (Tr 'Voir le thème en mode sombre'))))
      <CheckBox x:Name="color_pick" IsChecked="True" VerticalContentAlignment="Center" Margin="2,6,0,6" Content="Choisir en cliquant dans Repère" ToolTip="Cliquez une partie de Repère pour voir ses couleurs ici"/>
      $(Get-PickXaml $tabs)
      <TextBlock x:Name="color_part" Text="Couleurs de la partie cliquée" FontWeight="{DynamicResource R.FontWeightStrong}" Margin="0,10,0,0" Visibility="Collapsed"/>
    </StackPanel>
    <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
      <Button x:Name="color_cancel" Content="Annuler" ToolTip="Revenir au thème, sans les changements faits ici" MinWidth="90"/>
      <Button x:Name="color_done" Style="{StaticResource Btn.Primary}" Content="Terminé" ToolTip="Revenir au thème, ces couleurs gardées" MinWidth="110" Margin="8,0,0,0"/>
    </StackPanel>
    <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Margin="0,6,0,0">
      <StackPanel>
        $($groups -join '')
        <!-- States are seldom on screen while a theme is edited: shown here, in its colors. -->
        <StackPanel x:Name="color_samples" Orientation="Horizontal" Margin="0,12,0,0" Visibility="Collapsed">$($samples -join '')</StackPanel>
        <TextBlock Style="{StaticResource Txt.Muted}" FontSize="12" TextWrapping="Wrap" Margin="0,10,0,0"
                   Text="Une case vide suit l'accent et le fond (en gris). Pointez une couleur pour voir où elle sert."/>
        $(Get-ColorAdviceXaml 'color' -Fix)
        <TextBlock x:Name="color_error" Foreground="{DynamicResource R.DangerText}" FontSize="12" TextWrapping="Wrap" Margin="0,8,0,0" Visibility="Collapsed"/>
      </StackPanel>
    </ScrollViewer>
  </DockPanel>
  $(Get-ColorPickerXaml)
</Grid>
"@
}

function Select-FontItem($FontBox) {
    $items = @($FontBox.Items)
    $FontBox.SelectedItem = @(@($items | Where-Object Name -eq $script:Appearance.FontFamily) + @($items | Where-Object Name -eq 'Segoe UI'))[0]
}

function Connect-AppearancePanel($Root) {
    # Changes apply at once and are saved. Each handler finds what to apply from the name of the control clicked.
    $script:AppearanceRoot = $Root
    foreach ($name in $script:ThemeModes.Keys) {
        $Root.FindName($name).Add_Click({ param($control) Set-ThemeMode $script:ThemeModes[$control.Name] })
    }
    Connect-ThemeList $Root
    $Root.FindName('create_theme').Add_Click({ Open-ThemeEditor })
    $Root.FindName('theme_copy').Add_Click({ Open-ThemeEditor -FromPreset $script:AppearanceRoot.FindName('theme_list').SelectedItem.Key })
    $Root.FindName('theme_edit').Add_Click({ Open-ThemeEditor -Id $script:AppearanceRoot.FindName('theme_list').SelectedItem.Key })
    $Root.FindName('customize_colors').Add_Click({ Open-ThemeColor })
    $Root.FindName('theme_delete').Add_Click({ Remove-CustomTheme $script:AppearanceRoot.FindName('theme_list').SelectedItem.Key })

    $Root.FindName('editor_accent').Add_TextChanged({
        param($box)
        if ((Repair-HexBox $box) -or $script:Editor.Updating) { return }
        $hex = ConvertTo-HexInput $box.Text
        if ($hex) { Set-EditorColor $hex -FromText }
    })
    $Root.FindName('pick_accent').Add_Click({ param($button) Open-ColorPicker $button })
    Connect-ColorPicker $Root
    foreach ($key in $script:Presets.Keys) {
        $Root.FindName("editor_pick_$key").Add_Click({
            param($button)
            Set-EditorColor $script:Presets[$button.Name.Substring('editor_pick_'.Length)].Accent
        })
    }
    $Root.FindName('editor_colors_toggle').Add_Click({ Show-ColorPanel })
    Connect-ColorPanel
    # Everything that shows or hides the editor goes through here: its page, another section, Paramètres itself.
    # By the timer: a change of mode rebuilds the window, which hides its page for an instant.
    $Root.FindName('editor_page').Add_IsVisibleChanged({ $script:ThemeTrial.Timer.Start() })
    $timer = [System.Windows.Threading.DispatcherTimer]::new([System.Windows.Threading.DispatcherPriority]::Render)
    $timer.Interval = [timespan]::FromMilliseconds(40)
    $timer.Add_Tick({ Update-ThemeTrial })
    $script:ThemeTrial.Timer = $timer
    foreach ($name in 'editor_tint_neutre', 'editor_tint_teinte', 'editor_tint_intense') {
        $Root.FindName($name).Add_Click({
            param($control)
            Set-EditorTint @{ editor_tint_neutre = 'Neutre'; editor_tint_teinte = 'Teinté'; editor_tint_intense = 'Intense' }[$control.Name]
        })
    }
    foreach ($name in 'editor_preview_light', 'editor_preview_dark') {
        $Root.FindName($name).Add_Click({
            param($control)
            $script:Editor.PreviewVariant = if ($control.Name -eq 'editor_preview_dark') { 'Dark' } else { 'Light' }
            Update-EditorPreview
        })
    }
    $Root.FindName('editor_high_contrast').Add_Click({
        $script:Editor.HighContrast = -not $script:Editor.HighContrast
        Update-CopiedColor
        Update-EditorPreview
    })
    $Root.FindName('editor_base').Add_SelectionChanged({
        param($box)
        if (-not $script:Editor.Updating -and $box.SelectedItem) { Select-EditorBase $box.SelectedItem.Key }
    })
    $fontBox = $Root.FindName('text_font')
    foreach ($font in (Get-OfferedFont).GetEnumerator()) { $fontBox.Items.Add([pscustomobject]@{ Name = $font.Key; Family = $font.Value }) | Out-Null }
    Select-FontItem $fontBox
    $fontBox.Add_SelectionChanged({
        $font = $script:AppearanceRoot.FindName('text_font').SelectedItem.Name
        if (-not $font -or $font -eq $script:Appearance.FontFamily) { return }
        $script:Appearance.FontFamily = $font
        Update-TextSetting
        Set-UiText
        Save-Appearance
    })
    foreach ($name in 'text_size_normal', 'text_size_large', 'text_size_larger') {
        $Root.FindName($name).Add_Click({
            param($control)
            $script:Appearance.TextScale = @{ text_size_normal = 1.0; text_size_large = 1.15; text_size_larger = 1.3 }[$control.Name]
            Update-TextSetting
            Set-UiText
            Save-Appearance
        })
    }
    foreach ($weight in $script:FontWeights.Keys) {
        $Root.FindName("text_weight_$weight").Add_Click({
            param($control)
            $script:Appearance.FontWeight = $control.Name.Substring('text_weight_'.Length)
            Update-TextSetting
            Set-UiText
            Save-Appearance
        })
    }
    foreach ($density in $script:Densities.Values) {
        $Root.FindName("density_$($density.Id)").Add_Click({
            param($control)
            $script:Appearance.Density = @($script:Densities.Keys | Where-Object { "density_$($script:Densities[$_].Id)" -eq $control.Name })[0]
            Update-TextSetting
            Set-UiDensity
            Save-Appearance
        })
    }
    # For the next launch. Only the language is saved: the rest of the file stays as another Repère open meanwhile may
    # have saved it.
    $languageBox = $Root.FindName('language_list')
    foreach ($name in $script:LanguageChoices.Keys) { $languageBox.Items.Add($name) | Out-Null }
    $languageBox.Add_SelectionChanged({
        param($box)
        if (-not $box.SelectedItem) { return }
        $choice = $script:LanguageChoices[[string]$box.SelectedItem]
        if ($choice -eq $script:LanguageChoice) { return }
        $script:LanguageChoice = $choice
        Save-LanguageChoice $choice
        Update-LanguageRestart
    })
    $Root.FindName('language_restart').Add_Click({ Request-RepereRestart })
    $Root.FindName('text_reset').Add_Click({
        $script:Appearance.FontFamily = 'Segoe UI'
        $script:Appearance.TextScale = 1.0
        $script:Appearance.FontWeight = 'SemiBold'
        Select-FontItem $script:AppearanceRoot.FindName('text_font')
        Update-TextSetting
        Set-UiText
        Save-Appearance
    })
    Update-TextSetting
    $Root.FindName('editor_save').Add_Click({ Save-ThemeEditor })
    $Root.FindName('editor_delete').Add_Click({ Remove-EditedTheme })
    $Root.FindName('editor_cancel').Add_Click({ Show-ThemeGallery })
    $Root.FindName('editor_back').Add_Click({ Show-ThemeGallery })
    # Entrée saves the theme, instead of reaching the window's default button (Rechercher).
    $Root.FindName('editor_page').Add_PreviewKeyDown({
        $e = $args[1]
        if ($e.Key -eq 'Return') {
            Save-ThemeEditor
            $e.Handled = $true
        }
    })
    Update-AppearancePanel
}

function Connect-ColorPicker($Root) {
    $area = $Root.FindName('picker_area')

    $area.Add_MouseLeftButtonDown({
        param($control, $e)
        $null = $control.CaptureMouse()
        Set-PickerPoint $control ($e.GetPosition($control))
    })
    $area.Add_MouseMove({
        param($control, $e)
        if ($control.IsMouseCaptured) { Set-PickerPoint $control ($e.GetPosition($control)) }
    })
    $area.Add_MouseLeftButtonUp({ param($control) $control.ReleaseMouseCapture() })
    $Root.FindName('picker_hue').Add_ValueChanged({
        param($slider)
        if ($script:ColorPicker.Updating) { return }
        $script:ColorPicker.H = $slider.Value
        Set-PickerColor (ConvertFrom-Hsv $script:ColorPicker.H $script:ColorPicker.S $script:ColorPicker.V) -Keep -Write
    })
    $Root.FindName('picker_hex').Add_TextChanged({
        param($box)
        if ((Repair-HexBox $box) -or $script:ColorPicker.Updating) { return }
        $hex = ConvertTo-HexInput $box.Text
        if ($hex) { Set-PickerColor $hex -FromText -Write }
    })
    $Root.FindName('picker_auto').Add_Click({
        $script:ColorPicker.Box.Text = ''
        $script:ColorPicker.Root.FindName('color_popup').IsOpen = $false
    })
    # Échap and Entrée close it, its color kept.
    $Root.FindName('picker_panel').Add_PreviewKeyDown({
        $e = $args[1]
        if ($e.Key -in 'Escape', 'Return') {
            $script:ColorPicker.Root.FindName('color_popup').IsOpen = $false
            $e.Handled = $true
        }
    })
}

function Connect-ColorPanel {
    $root = [System.Windows.Markup.XamlReader]::Parse((Get-ColorPanelXaml))
    $script:ColorPanel.Root = $root
    Connect-ColorPicker $root
    foreach ($key in $script:ThemeColors.Keys) {
        foreach ($variant in 'light', 'dark') {
            $root.FindName("pick_${key}_$variant").Add_Click({ param($button) Open-ColorPicker $button })
            # What isn't a color yet waits until it's one (Get-InvalidColorBox).
            $root.FindName("editor_color_${key}_$variant").Add_TextChanged({
                param($box)
                if ((Repair-HexBox $box) -or $script:Editor.Updating) { return }
                Update-ColorUndo
                $null, $null, $colorKey, $mode = $box.Name -split '_'
                $own = $script:Editor.Colors[$(if ($mode -eq 'light') { 'Light' } else { 'Dark' })]
                if (-not $box.Text) { $own.Remove($colorKey) }
                elseif (ConvertTo-HexInput $box.Text) { $own[$colorKey] = ConvertTo-HexInput $box.Text }
                else { return }
                $script:ColorPanel.Root.FindName('color_error').Visibility = 'Collapsed'
                Update-EditorPreview
            })
            $root.FindName("color_undo_${key}_$variant").Add_Click({
                param($button)
                $null, $null, $colorKey, $mode = $button.Name -split '_'
                $box = $script:ColorPanel.Root.FindName("editor_color_${colorKey}_$mode")
                # The button hides once there's nothing left to undo: the box takes its focus.
                $null = $box.Focus()
                $box.Text = ConvertTo-HexDigit $script:ColorPanel.Start[$(if ($mode -eq 'light') { 'Light' } else { 'Dark' })][$colorKey]
            })
            $row = $root.FindName("color_row_${key}_$variant")
            $row.Add_MouseEnter({ param($row) Show-ColorUse ($row.Name -split '_')[2] })
            $row.Add_MouseLeave({ Clear-ColorUse })
        }
    }
    for ($index = 0; $index -lt $script:ThemeColorTabs.Count; $index++) {
        $root.FindName("color_group_$index").Add_Click({ param($control) Show-ColorGroup ([int]$control.Name.Substring('color_group_'.Length)) })
    }
    foreach ($name in 'color_mode_light', 'color_mode_dark') {
        $root.FindName($name).Add_Click({
            param($control)
            $script:Editor.PreviewVariant = if ($control.Name -eq 'color_mode_dark') { 'Dark' } else { 'Light' }
            Update-EditorPreview
        })
    }
    $root.FindName('color_pick').Add_Click({ Update-ColorPick })
    $root.FindName('color_fix').Add_Click({ Repair-ColorContrast })
    $root.FindName('color_cancel').Add_Click({ Hide-ColorPanel -Cancel })
    $root.FindName('color_done').Add_Click({ Complete-ColorPanel })
}

function Connect-ThemeList($Root) {
    # Picking one keeps it; going through the open list, with the mouse or the arrows, tries each one until the list
    # closes.
    $list = $Root.FindName('theme_list')
    Update-ThemeList
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(120)
    $timer.Add_Tick({ Show-ThemePreview })
    $script:ThemePreview.Timer = $timer
    $list.Add_SelectionChanged({
        param($box)
        if ($script:ThemeList.Updating -or -not $box.SelectedItem) { return }
        Stop-ThemePreview -Keep
        Set-Scheme $box.SelectedItem.Key
    })
    # The open list moves the focus to the row highlighted, by the mouse or the arrows.
    $list.Add_GotFocus({
        param($box, $e)
        $row = $e.OriginalSource
        if (-not $box.IsDropDownOpen -or $row -isnot [System.Windows.Controls.ComboBoxItem]) { return }
        $script:ThemePreview.Key = $row.DataContext.Key
        $script:ThemePreview.Timer.Stop()
        $script:ThemePreview.Timer.Start()
    })
    $list.Add_DropDownClosed({ Stop-ThemePreview })
}

function Show-ThemePreview {
    # On every window, unsaved.
    $preview = $script:ThemePreview
    $preview.Timer.Stop()
    $key = $preview.Key
    $shown = if ($preview.Shown) { $preview.Shown } else { $script:Appearance.Scheme }
    if (-not $key -or $key -eq $shown) { return }
    Update-ThemeResource $key
    $preview.Shown = if ($key -ne $script:Appearance.Scheme) { $key }
    # Only drawn: screen readers (and the UI tests) read this instead.
    $status = if ($preview.Shown) { (Tr 'Aperçu : {0}') -f (Get-SchemeSpec $key).Name } else { '' }
    [System.Windows.Automation.AutomationProperties]::SetItemStatus($script:AppearanceRoot.FindName('theme_list'), $status)
}

function Stop-ThemePreview([switch]$Keep) {
    # -Keep: what's about to be chosen follows, so the theme chosen before needn't come back.
    $preview = $script:ThemePreview
    $preview.Timer.Stop()
    $preview.Key = $null
    if ($preview.Shown -and -not $Keep) { Update-ThemeResource }
    $preview.Shown = $null
    [System.Windows.Automation.AutomationProperties]::SetItemStatus($script:AppearanceRoot.FindName('theme_list'), '')
}

function Register-ThemeFollow($Window) {
    # Système follows Windows: when it changed while Repère was in the background, the colors follow on return. So does
    # the text boxes' bitmap, for a session reached since over Remote Desktop (Set-TextCache).
    $Window.Add_Activated({
        if ($script:Appearance.Theme -eq 'Système' -and (Get-ThemeVariant) -ne $script:CurrentVariant) {
            Update-ThemeResource
            Update-AppearancePanel
        }
        Set-TextCache
    })
}

function Update-TextSetting {
    $root = $script:AppearanceRoot
    $scales = @{ text_size_normal = 1.0; text_size_large = 1.15; text_size_larger = 1.3 }
    foreach ($name in $scales.Keys) { $root.FindName($name).IsChecked = [Math]::Abs($scales[$name] - $script:Appearance.TextScale) -lt 0.001 }
    foreach ($weight in $script:FontWeights.Keys) { $root.FindName("text_weight_$weight").IsChecked = $weight -eq $script:Appearance.FontWeight }
    foreach ($density in $script:Densities.Keys) { $root.FindName("density_$($script:Densities[$density].Id)").IsChecked = $density -eq $script:Appearance.Density }
    $root.FindName('density_note').Text = $script:Densities[$script:Appearance.Density].Note
    # Par défaut has nothing to do once the font, size and weight are the defaults: its state says so (#186).
    $root.FindName('text_reset').IsEnabled = $script:Appearance.FontFamily -ne 'Segoe UI' -or $script:Appearance.TextScale -ne 1.0 -or $script:Appearance.FontWeight -ne 'SemiBold'
    $root.FindName('language_list').SelectedItem = @($script:LanguageChoices.Keys | Where-Object { $script:LanguageChoices[$_] -eq $script:LanguageChoice })[0]
    Update-LanguageRestart
}

function Update-LanguageRestart {
    # Langue de Windows may be the one this run is in already.
    $script:AppearanceRoot.FindName('language_restart').Visibility = if ((Resolve-Language $script:LanguageChoice) -ne $script:UILanguage) { 'Visible' } else { 'Collapsed' }
}

function ConvertTo-HexInput([string]$Text) {
    # With or without its #; nothing if it isn't one.
    $hex = "$Text".Trim()
    if ($hex -notmatch '^#') { $hex = "#$hex" }
    if (Test-AccentColor $hex) { $hex.ToUpperInvariant() }
}

function Repair-HexBox($Box) {
    # The box's # is drawn before it: a # (or a space) typed or pasted is dropped, and so is what's past the sixth
    # character. $true when the box was changed: its TextChanged then runs again, with what's left.
    $clean = "$($Box.Text)" -replace '[#\s]', ''
    if ($clean.Length -gt 6) { $clean = $clean.Substring(0, 6) }
    if ($clean -ceq $Box.Text) { return $false }
    $Box.Text = $clean
    $Box.CaretIndex = $clean.Length
    $true
}

function ConvertTo-HexDigit([string]$Hex) {
    "$Hex".TrimStart('#')
}

function ConvertTo-Hsv([string]$Hex) {
    # Hue (0-360), saturation and value (0-100).
    $r, $g, $b = ConvertFrom-HexColor $Hex | ForEach-Object { $_ / 255 }
    $max = [Math]::Max($r, [Math]::Max($g, $b))
    $d = $max - [Math]::Min($r, [Math]::Min($g, $b))
    $h = 0
    if ($d -gt 0) {
        $h = if ($max -eq $r) { (($g - $b) / $d) % 6 } elseif ($max -eq $g) { ($b - $r) / $d + 2 } else { ($r - $g) / $d + 4 }
        $h = ($h * 60 + 360) % 360
    }
    @{ H = $h; S = $(if ($max -gt 0) { $d / $max * 100 } else { 0 }); V = $max * 100 }
}

function ConvertFrom-Hsv([double]$H, [double]$S, [double]$V) {
    $S = $S / 100
    $V = $V / 100
    $c = $V * $S
    $x = $c * (1 - [Math]::Abs((($H / 60) % 2) - 1))
    $m = $V - $c
    $r, $g, $b = switch ([int][Math]::Floor(($H % 360) / 60)) {
        0 { $c, $x, 0 } 1 { $x, $c, 0 } 2 { 0, $c, $x } 3 { 0, $x, $c } 4 { $x, 0, $c } default { $c, 0, $x }
    }
    '#' + ((($r, $g, $b) | ForEach-Object { '{0:X2}' -f [int][Math]::Round(($_ + $m) * 255) }) -join '')
}

# Box: the one the picker writes in. Updating: it's being drawn, so its controls' events do nothing.
# Root: the content of the window it's in, Paramètres' or Couleurs'.
$script:ColorPicker = @{ Root = $null; Box = $null; H = 0.0; S = 0.0; V = 0.0; Updating = $false }

function Open-ColorPicker($Button) {
    # An empty box opens on the automatic color it shows in grey.
    $isAccent = $Button.Name -eq 'pick_accent'
    $root = if ($isAccent) { $script:AppearanceRoot } else { $script:ColorPanel.Root }
    $script:ColorPicker.Root = $root
    $box = $root.FindName($(if ($isAccent) { 'editor_accent' } else { 'editor_color_' + $Button.Name.Substring('pick_'.Length) }))
    $hex = ConvertTo-HexInput $box.Text
    if (-not $hex) { $hex = ConvertTo-HexInput "$($box.Tag)" }
    if (-not $hex) { $hex = $script:Editor.Accent }
    $script:ColorPicker.Box = $box
    $root.FindName('picker_auto').Visibility = if ($isAccent) { 'Collapsed' } else { 'Visible' }
    Set-PickerColor $hex
    $popup = $root.FindName('color_popup')
    $popup.PlacementTarget = $Button
    $popup.IsOpen = $true
    $hexBox = $root.FindName('picker_hex')
    $null = $hexBox.Focus()
    $hexBox.SelectAll()
}

function Set-PickerColor([string]$Hex, [switch]$FromText, [switch]$Keep, [switch]$Write) {
    # -FromText: the code was typed, and stays as it is. -Keep: the hue, saturation and value are already set, rather
    # than read back from $Hex, which would lose the hue of a grey. -Write: also in the box it was opened for.
    $picker = $script:ColorPicker
    $root = $picker.Root
    if (-not $Keep) {
        $hsv = ConvertTo-Hsv $Hex
        # A grey has no hue: the square keeps the one it had.
        if ($hsv.S -gt 0) { $picker.H = $hsv.H }
        $picker.S = $hsv.S
        $picker.V = $hsv.V
    }
    $picker.Updating = $true
    try {
        $root.FindName('picker_hue').Value = $picker.H
        if (-not $FromText) { $root.FindName('picker_hex').Text = ConvertTo-HexDigit $Hex }
    }
    finally { $picker.Updating = $false }
    $root.FindName('picker_hue_fill').Background = [System.Windows.Media.SolidColorBrush]::new((New-Color (ConvertFrom-Hsv $picker.H 100 100)))
    $root.FindName('picker_preview').Background = [System.Windows.Media.SolidColorBrush]::new((New-Color $Hex))
    $area = $root.FindName('picker_area')
    $width = if ($area.ActualWidth -gt 0) { $area.ActualWidth } else { 240 }
    $height = if ($area.ActualHeight -gt 0) { $area.ActualHeight } else { 150 }
    $thumb = $root.FindName('picker_thumb')
    [System.Windows.Controls.Canvas]::SetLeft($thumb, $picker.S / 100 * $width - $thumb.Width / 2)
    [System.Windows.Controls.Canvas]::SetTop($thumb, (1 - $picker.V / 100) * $height - $thumb.Height / 2)
    if ($Write) { $picker.Box.Text = ConvertTo-HexDigit $Hex }
}

function Set-PickerPoint($Area, $Point) {
    $picker = $script:ColorPicker
    $picker.S = [Math]::Min([Math]::Max($Point.X / $Area.ActualWidth, 0), 1) * 100
    $picker.V = (1 - [Math]::Min([Math]::Max($Point.Y / $Area.ActualHeight, 0), 1)) * 100
    Set-PickerColor (ConvertFrom-Hsv $picker.H $picker.S $picker.V) -Keep -Write
}

function Set-Scheme([string]$Key) {
    $script:Appearance.Scheme = $Key
    Update-ThemeResource
    Update-AppearancePanel
    Save-Appearance
}

function Set-ThemeMode([string]$Mode) {
    $script:Appearance.Theme = $Mode
    Update-ThemeResource
    Update-AppearancePanel
    Save-Appearance
}

function Update-AppearancePanel {
    # Nothing to do until Paramètres is built.
    $root = $script:AppearanceRoot
    if (-not $root) { return }
    foreach ($name in $script:ThemeModes.Keys) { $root.FindName($name).IsChecked = $script:ThemeModes[$name] -eq $script:Appearance.Theme }
    if ($script:ThemeList.Variant -ne $script:CurrentVariant) { Update-ThemeList }
    $list = $root.FindName('theme_list')
    $rows = @($list.Items | Where-Object { $_ -isnot [System.Windows.Controls.ComboBoxItem] })
    $chosen = @(@($rows | Where-Object Key -eq $script:Appearance.Scheme) + @($rows | Where-Object Key -eq 'Repere'))[0]
    $script:ThemeList.Updating = $true
    try { $list.SelectedItem = $chosen }
    finally { $script:ThemeList.Updating = $false }
    $isCustom = -not $script:Presets.Contains($chosen.Key)
    $root.FindName('theme_copy').Visibility = ConvertTo-Visibility (-not $isCustom)
    foreach ($name in 'theme_edit', 'theme_delete') { $root.FindName($name).Visibility = ConvertTo-Visibility $isCustom }
    $columns = $root.FindName('theme_actions').ColumnDefinitions
    $columns[0].Width = if ($isCustom) { [System.Windows.GridLength]::Auto } else { [System.Windows.GridLength]::new(1, 'Star') }
    $columns[2].Width = if ($isCustom) { [System.Windows.GridLength]::new(1, 'Star') } else { [System.Windows.GridLength]::Auto }
    foreach ($action in @(@('theme_copy', 'Copier {0}'), @('theme_edit', 'Modifier {0}'), @('theme_delete', 'Supprimer {0}'))) {
        [System.Windows.Automation.AutomationProperties]::SetName($root.FindName($action[0]), (Tr $action[1]) -f $chosen.Name)
    }
    # The buttons say what can be done: the note only says what just happened (a theme deleted), until the next change.
    $root.FindName('theme_own_note').Text = ''
    $count = $script:Appearance.CustomThemes.Count
    $create = $root.FindName('create_theme')
    $create.IsEnabled = $count -lt $script:MaxCustomThemes
    $create.ToolTip = if ($create.IsEnabled) { $null } else { (Tr '{0} thèmes au plus : supprimez-en un pour en créer un autre.') -f $script:MaxCustomThemes }
    # One of Repère's themes isn't changed itself: its colors are those of a copy.
    $customize = $root.FindName('customize_colors')
    $customize.IsEnabled = $isCustom -or $create.IsEnabled
    $customize.ToolTip = if (-not $customize.IsEnabled) { $create.ToolTip } elseif ($isCustom) { Tr 'Modifier ce thème' } else { Tr 'Créer un thème à partir de celui-ci' }
}

function Show-ThemeGallery {
    $root = $script:AppearanceRoot
    $root.FindName('editor_page').Visibility = 'Collapsed'
    $root.FindName('gallery_page').Visibility = 'Visible'
    # At once, not by the timer: what follows draws the list for the mode chosen.
    Update-ThemeTrial
}

function Set-EditorBase($Spec) {
    # The colors the editor starts from: a theme of the user's, or one of Repère's with its palettes, so that it looks the
    # same.
    $editor = $script:Editor
    $isPreset = [bool]$Spec['Palettes']
    $editor.Base = if ($isPreset) { $script:Presets.Keys | Where-Object { $script:Presets[$_] -eq $Spec } | Select-Object -First 1 } else { $Spec['Base'] }
    $editor.Tint = [string]$Spec.Tint
    $editor.HighContrast = $editor.Base -eq 'Contraste' -and $isPreset -or [bool]$Spec['HighContrast']
    $editor.Colors = @{ Light = @{}; Dark = @{} }
    $editor.Copied = if ($editor.Base) { Get-CopiedColor $editor.Base }
    foreach ($variant in 'Light', 'Dark') {
        $own = if ($isPreset) { $editor.Copied[$variant] } else { Get-ThemeColor $Spec $variant }
        foreach ($key in $own.Keys) { $editor.Colors[$variant][$key] = $own[$key] }
        # A theme saved before 0.13 made its own accent visible: it's filled in as it showed, so that saved as typed it
        # looks the same.
        if (-not $isPreset -and -not $Spec['Exact'] -and $own.Contains('Accent')) { $editor.Colors[$variant].Accent = (Get-ThemeBrush $variant $Spec)['R.Accent'] }
    }
    $script:ColorPanel.Group = 0
    $script:ColorPanel.Part = $null
    Set-EditorColor $Spec.Accent -Initial
    # Whether the theme still has its preset's colors: they give way, or come back, when that changes.
    if ($editor.Copied) { $editor.Copied.Used = Test-CopiedColor }
    Update-ColorBox
}

function Get-CopiedColor([string]$Preset) {
    # A preset's colors as a theme's own, by mode, with what they go with. Contraste élevé's come from its button.
    $spec = $script:Presets[$Preset]
    $copied = @{ Accent = $spec.Accent; Tint = [string]$spec.Tint; HighContrast = $Preset -eq 'Contraste'; Used = $true; Light = @{}; Dark = @{} }
    foreach ($variant in 'Light', 'Dark') {
        $palette = $script:Palettes[$spec.Palettes[$variant]]
        if (-not $copied.HighContrast) {
            foreach ($key in $script:ThemeColors.Keys) { if ($palette.Contains($key)) { $copied[$variant][$key] = $palette[$key] } }
        }
        if ($spec['Selections'] -and $spec.Selections[$variant]) { $copied[$variant].Selection = $spec.Selections[$variant] }
        if ($spec.Accents[$variant] -ne $spec.Accent) { $copied[$variant].Accent = (Get-ThemeBrush $variant $spec)['R.Accent'] }
    }
    $copied
}

function Test-CopiedColor {
    $copied = $script:Editor.Copied
    $script:Editor.Accent -eq $copied.Accent -and $script:Editor.Tint -eq $copied.Tint -and $script:Editor.HighContrast -eq $copied.HighContrast
}

function Update-CopiedColor {
    # A preset's colors would hide another accent's tints, any other Fond and Contraste élevé: those still as copied give
    # way to them, and come back with the preset's own choices. The colors the user set stay.
    $copied = $script:Editor.Copied
    if (-not $copied) { return }
    $used = Test-CopiedColor
    if ($used -eq $copied.Used) { return }
    $copied.Used = $used
    foreach ($variant in 'Light', 'Dark') {
        $own = $script:Editor.Colors[$variant]
        foreach ($key in $copied[$variant].Keys) {
            if ($used) { if (-not $own.Contains($key)) { $own[$key] = $copied[$variant][$key] } }
            elseif ($own[$key] -eq $copied[$variant][$key]) { $own.Remove($key) }
        }
    }
    Update-ColorBox
}

function Select-EditorBase([string]$Key) {
    # Partir de: the name follows only while it's the one a copy was given.
    $box = $script:AppearanceRoot.FindName('editor_name')
    $names = @($script:Presets.Values.Name) + @($script:Appearance.CustomThemes | ForEach-Object { $_.Name }) | ForEach-Object { (Tr '{0} (copie)') -f $_ }
    $spec = Get-SchemeSpec $Key
    if ($names -contains $box.Text) { $box.Text = (Tr '{0} (copie)') -f $spec.Name }
    Set-EditorBase $spec
}

function Open-ThemeEditor([string]$Id, [string]$FromPreset) {
    # -Id: one of the user's themes. -FromPreset: a new one from a preset. Without either, a new one from the current
    # theme.
    $root = $script:AppearanceRoot
    if ($Id) {
        $spec = Get-SchemeSpec $Id
        $title = Tr 'Modifier le thème'
        $name = $spec.Name
    }
    elseif ($FromPreset) {
        $spec = $script:Presets[$FromPreset]
        $title = Tr 'Nouveau thème'
        $name = (Tr '{0} (copie)') -f $spec.Name
    }
    else {
        $spec = Get-SchemeSpec $script:Appearance.Scheme
        $title = Tr 'Nouveau thème'
        $name = ''
    }
    $script:Editor.Id = $Id
    $script:Editor.PreviewVariant = if ($script:CurrentVariant -eq 'Dark') { 'Dark' } else { 'Light' }
    # A theme being edited keeps its colors: only a new one has a theme to start from.
    $root.FindName('editor_base_row').Visibility = ConvertTo-Visibility (-not $Id)
    $script:Editor.Updating = $true
    try {
        $list = $root.FindName('editor_base')
        $list.Items.Clear()
        Add-ThemeListItem $list $script:Editor.PreviewVariant
        $key = if ($FromPreset) { $FromPreset } elseif ($script:Presets.Contains($script:Appearance.Scheme) -or $spec['Id']) { $script:Appearance.Scheme } else { 'Repere' }
        $list.SelectedItem = $list.Items | Where-Object { $_ -isnot [System.Windows.Controls.ComboBoxItem] -and $_.Key -eq $key } | Select-Object -First 1
    }
    finally { $script:Editor.Updating = $false }
    Set-EditorBase $spec
    $root.FindName('editor_title').Text = $title
    $root.FindName('editor_name').Text = $name
    $root.FindName('editor_delete').Visibility = if ($Id) { 'Visible' } else { 'Collapsed' }
    $root.FindName('editor_error').Visibility = 'Collapsed'
    Update-EditorPreview
    $root.FindName('gallery_page').Visibility = 'Collapsed'
    $root.FindName('editor_page').Visibility = 'Visible'
    $null = $root.FindName('editor_name').Focus()
}

function Open-ThemeColor {
    # From the list of themes straight to the Couleurs window: the chosen theme's if it's one of the user's, a copy's if
    # it's one of Repère's. Terminé then goes to the editor, to name it and save it.
    $key = $script:AppearanceRoot.FindName('theme_list').SelectedItem.Key
    if ($script:Presets.Contains($key)) { Open-ThemeEditor -FromPreset $key } else { Open-ThemeEditor -Id $key }
    Show-ColorPanel -Direct
}

function Set-EditorColor([string]$Hex, [switch]$FromText, [switch]$Initial) {
    # The accent of both modes: a color chosen replaces a mode's own accent, whose box in Couleurs is emptied. -Initial:
    # the theme's, as the editor opens, which keeps them.
    $root = $script:AppearanceRoot
    $script:Editor.Updating = $true
    try {
        if (-not $Initial) {
            foreach ($variant in 'Light', 'Dark') {
                if ($script:Editor.Colors[$variant].Contains('Accent')) {
                    $script:Editor.Colors[$variant].Remove('Accent')
                    $script:ColorPanel.Root.FindName("editor_color_Accent_$($variant.ToLowerInvariant())").Text = ''
                }
            }
        }
        if (-not $FromText) { $root.FindName('editor_accent').Text = ConvertTo-HexDigit $Hex }
    }
    finally {
        $script:Editor.Updating = $false
    }
    $script:Editor.Accent = $Hex
    if (-not $Initial) { Update-CopiedColor }
    $root.FindName('editor_swatch').Background = [System.Windows.Media.SolidColorBrush]::new((New-Color $Hex))
    Update-EditorPreview
}

function Set-EditorTint([string]$Tint) {
    $script:Editor.Tint = $Tint
    Update-CopiedColor
    Update-EditorPreview
}

function Update-EditorPreview {
    $root = $script:AppearanceRoot
    foreach ($name in 'editor_tint_neutre', 'editor_tint_teinte', 'editor_tint_intense') {
        $root.FindName($name).IsChecked = @{ editor_tint_neutre = 'Neutre'; editor_tint_teinte = 'Teinté'; editor_tint_intense = 'Intense' }[$name] -eq $script:Editor.Tint
    }
    $panel = $script:ColorPanel.Root
    foreach ($variant in 'Light', 'Dark') {
        $shown = $script:Editor.PreviewVariant -eq $variant
        $root.FindName("editor_preview_$($variant.ToLowerInvariant())").IsChecked = $shown
        $panel.FindName("color_mode_$($variant.ToLowerInvariant())").IsChecked = $shown
    }
    Update-ColorRow
    # Each mode's colors worked out once, for the boxes and the advice.
    $spec = Get-EditorSpec
    Update-EditorColor $spec @{ Light = Get-ThemeBrush 'Light' $spec; Dark = Get-ThemeBrush 'Dark' $spec }
    # The windows follow within the timer's interval, already running when a slider moves: not started over, so that they
    # follow during the move too.
    if ($script:ThemeTrial.Spec -and $script:ThemeTrial.Timer) { $script:ThemeTrial.Timer.Start() }
}

function Get-EditorSpec {
    # The theme as the editor has it, unsaved.
    @{ Accent = $script:Editor.Accent; Tint = $script:Editor.Tint; Colors = $script:Editor.Colors; Exact = $true; HighContrast = $script:Editor.HighContrast; Copied = $script:Editor.Copied }
}

function Test-ThemeEditing {
    # Whether the editor is in view, or its Couleurs window, which hides Paramètres.
    $window = $script:ColorPanel.Window
    ($window -and $window.IsVisible) -or ($script:AppearanceRoot -and $script:AppearanceRoot.FindName('editor_page').IsVisible)
}

function Update-ThemeTrial {
    # While a theme is edited, every window shows it as it is in the editor; then the theme chosen comes back.
    $trial = $script:ThemeTrial
    if ($trial.Timer) { $trial.Timer.Stop() }
    if ($script:Settings.Exiting) { return }
    $editing = Test-ThemeEditing
    if (-not $editing -and -not $trial.Spec) { return }
    $trial.Spec = if ($editing) { Get-EditorSpec }
    $trial.Variant = $script:Editor.PreviewVariant
    Update-ThemeResource
    # The gallery's list is drawn for a mode, which Windows may have changed meanwhile.
    if (-not $editing -and $script:ThemeList.Variant -ne $script:CurrentVariant) { Update-AppearancePanel }
}

function Show-ColorGroup([int]$Index) {
    $script:ColorPanel.Group = $Index
    $script:ColorPanel.Part = $null
    Update-ColorRow
}

function Update-ColorRow {
    # The colors of the group chosen, or of the part of Repère clicked, in the mode shown.
    $root = $script:ColorPanel.Root
    $part = $script:ColorPanel.Part
    $index = 0
    foreach ($keys in $script:ThemeColorGroups.Values) {
        $chosen = -not $part -and $index -eq $script:ColorPanel.Group
        $root.FindName("color_group_$index").IsChecked = $chosen
        $wanted = @($keys | Where-Object { $chosen -or $part -contains $_ })
        foreach ($variant in 'Light', 'Dark') {
            $mode = $variant.ToLowerInvariant()
            $root.FindName("color_rows_${index}_$mode").Visibility = ConvertTo-Visibility ($wanted.Count -and $variant -eq $script:Editor.PreviewVariant)
            foreach ($key in $keys) { $root.FindName("color_row_${key}_$mode").Visibility = ConvertTo-Visibility ($wanted -contains $key) }
        }
        $index++
    }
    $root.FindName('color_part').Visibility = ConvertTo-Visibility ([bool]$part)
    $root.FindName('color_samples').Visibility = ConvertTo-Visibility (-not $part -and $script:ColorPanel.Group -eq $script:ThemeColorTabs.Count - 1)
}

function Update-ColorBox {
    # Every box as the editor's colors are, without their change events.
    $script:Editor.Updating = $true
    try {
        foreach ($variant in 'Light', 'Dark') {
            foreach ($key in $script:ThemeColors.Keys) {
                $script:ColorPanel.Root.FindName("editor_color_${key}_$($variant.ToLowerInvariant())").Text = ConvertTo-HexDigit $script:Editor.Colors[$variant][$key]
            }
        }
    }
    finally {
        $script:Editor.Updating = $false
    }
}

function Update-ColorUndo {
    # Beside each color that isn't as it was when the window opened. Hidden, not collapsed: the boxes stay in line.
    foreach ($variant in 'Light', 'Dark') {
        $mode = $variant.ToLowerInvariant()
        foreach ($key in $script:ThemeColors.Keys) {
            $changed = $script:ColorPanel.Root.FindName("editor_color_${key}_$mode").Text -ne (ConvertTo-HexDigit $script:ColorPanel.Start[$variant][$key])
            $script:ColorPanel.Root.FindName("color_undo_${key}_$mode").Visibility = if ($changed) { 'Visible' } else { 'Hidden' }
        }
    }
}

#region Choosing a color by clicking Repère

function Get-BrushName($Resources = [System.Windows.Application]::Current.Resources) {
    # The theme's brushes to their colors' keys, told apart as objects: two colors can be the same.
    $names = [System.Collections.Generic.Dictionary[object, string]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance)
    foreach ($key in $script:ThemeColors.Keys) { if ($Resources["R.$key"]) { $names[$Resources["R.$key"]] = $key } }
    # A comma, so that the dictionary comes out whole.
    , $names
}

function Get-ElementColor($Element, $Names, [switch]$Fill) {
    # The keys of the theme's colors an element draws with: a field's text too, but not a border without a width.
    # -Fill: only its background's.
    $class = $Element.GetType()
    $properties = if ($Fill) { @('Background') }
                  elseif ($Element -is [System.Windows.Controls.TextBlock]) { 'Background', 'Foreground' }
                  elseif ($Element -is [System.Windows.Shapes.Shape]) { 'Fill', 'Stroke' }
                  else {
                      'Background'
                      if ($class.GetProperty('BorderThickness') -and $Element.BorderThickness -ne [System.Windows.Thickness]::new(0)) { 'BorderBrush' }
                      if ($Element -is [System.Windows.Controls.Primitives.TextBoxBase] -or $Element -is [System.Windows.Controls.PasswordBox]) { 'Foreground' }
                  }
    foreach ($property in $properties) {
        $brush = if ($class.GetProperty($property)) { $Element.$property }
        if ($brush -and $Names.ContainsKey($brush)) { $Names[$brush] }
    }
}

function Find-ColorPart($Element, $Names) {
    # The part an element belongs to: the nearest one, itself or around it, with a background of the theme's, or that a
    # button draws, even without one (the choices not made of a group). Not a scroll bar's own buttons, which can't be seen.
    while ($Element) {
        if (Get-ElementColor $Element $Names -Fill) { return $Element }
        $parent = [System.Windows.Media.VisualTreeHelper]::GetParent($Element)
        if ($parent -is [System.Windows.Controls.Primitives.ButtonBase] -and $parent -isnot [System.Windows.Controls.Primitives.RepeatButton]) { return $Element }
        $Element = $parent
    }
}

function Find-ElementAt($Root, $Point) {
    # The element drawn at that point of $Root. The hit test alone also finds what's in a collapsed page: Repère's four
    # are one over the other.
    $found = @{ Element = $null }
    [System.Windows.Media.VisualTreeHelper]::HitTest($Root,
        [System.Windows.Media.HitTestFilterCallback]{
            param($element)
            if ($element -is [System.Windows.UIElement] -and $element.Visibility -ne 'Visible') { [System.Windows.Media.HitTestFilterBehavior]::ContinueSkipSelfAndChildren }
            else { [System.Windows.Media.HitTestFilterBehavior]::Continue }
        },
        [System.Windows.Media.HitTestResultCallback]{
            param($result)
            $found.Element = $result.VisualHit
            [System.Windows.Media.HitTestResultBehavior]::Stop
        },
        [System.Windows.Media.PointHitTestParameters]::new($Point))
    $found.Element
}

function Get-PartColor($Part, $Names) {
    # The part's colors, in the list's order: its own, those of what's in it up to the parts it holds, and the ones that
    # go with them. Without a background, also the one seen through it. Not past a few hundred elements: a page's text is
    # all one color.
    $found = [System.Collections.Generic.HashSet[string]]::new()
    for ($behind = $Part; $behind; $behind = [System.Windows.Media.VisualTreeHelper]::GetParent($behind)) {
        $fill = Get-ElementColor $behind $Names -Fill
        if ($fill) { $null = $found.Add($fill); break }
    }
    $queue = [System.Collections.Generic.Queue[object]]::new()
    $queue.Enqueue($Part)
    for ($seen = 0; $queue.Count -and $seen -lt 300; $seen++) {
        $element = $queue.Dequeue()
        foreach ($key in Get-ElementColor $element $Names) { $null = $found.Add($key) }
        for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($element); $i++) {
            $child = [System.Windows.Media.VisualTreeHelper]::GetChild($element, $i)
            if ($child -is [System.Windows.UIElement] -and $child.Visibility -eq 'Visible' -and -not (Get-ElementColor $child $Names -Fill)) { $queue.Enqueue($child) }
        }
    }
    foreach ($family in $script:ColorFamilies) { if ($family | Where-Object { $found.Contains($_) }) { foreach ($key in $family) { $null = $found.Add($key) } } }
    @($script:ThemeColors.Keys | Where-Object { $found.Contains($_) })
}

function Add-ColorPickLayer {
    # Over the main window's page, below its title bar: the tabs still change the page and Paramètres still opens. A tab
    # clicked brings its colors up too.
    $pick = $script:ColorPick
    $grid = $script:win.Content.Child
    $pick.Content = $grid.Children[0]
    $layer = [System.Windows.Controls.Canvas]::new()
    $layer.Background = [System.Windows.Media.Brushes]::Transparent
    $layer.Cursor = [System.Windows.Input.Cursors]::Cross
    $layer.ClipToBounds = $true
    # Yellow within black: seen on any theme.
    $pick.Outline = [System.Windows.Markup.XamlReader]::Parse('<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" BorderBrush="Black" BorderThickness="1" CornerRadius="4" IsHitTestVisible="False" Visibility="Collapsed"><Border BorderBrush="#FFC83D" BorderThickness="2" CornerRadius="3"/></Border>')
    $null = $layer.Children.Add($pick.Outline)
    $layer.Add_MouseMove({ Show-ColorPart ($args[1].GetPosition($script:ColorPick.Content)) })
    $layer.Add_MouseLeave({ Clear-ColorPart })
    $layer.Add_MouseLeftButtonDown({
        $e = $args[1]
        $e.Handled = $true
        Show-ColorPart ($e.GetPosition($script:ColorPick.Content))
        Select-ColorPart
    })
    $pick.Layer = $layer
    $null = $grid.Children.Add($layer)
    # The part is what the tab's template draws, its text within: the tab itself has the same background around it.
    foreach ($name in 'tab_computers', 'tab_users', 'tab_groups', 'tab_dhcp') {
        $tab = $script:win.Content.FindName($name)
        $tab.Add_MouseEnter({ param($control) if ($script:ColorPick.Layer.Visibility -eq 'Visible') { Set-ColorPart ([System.Windows.Media.VisualTreeHelper]::GetChild($control, 0)) -Tab } })
        $tab.Add_MouseLeave({ Clear-ColorPart })
        # After its page shows (Register-PageTab), which clears the outline: its colors are then the active tab's.
        $tab.Add_Click({
            param($control)
            if ($script:ColorPick.Layer.Visibility -ne 'Visible') { return }
            Set-ColorPart ([System.Windows.Media.VisualTreeHelper]::GetChild($control, 0)) -Tab
            Select-ColorPart
        })
    }
    # Its title bar too, where the active tab is. Never in the way of the pointer.
    $pick.Marks = [System.Windows.Markup.XamlReader]::Parse('<Canvas xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" IsHitTestVisible="False" ClipToBounds="True"><Path Stroke="Black" StrokeThickness="4"/><Path Stroke="#FFC83D" StrokeThickness="2"/></Canvas>')
    $null = $grid.Children.Add($pick.Marks)
}

function Get-ColorUse($Root, [string]$Key, $Names) {
    # Where a color shows in $Root: the bounds of each visible element that draws with it. Once each: a button and the
    # border that draws it have the same.
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $queue = [System.Collections.Generic.Queue[object]]::new()
    $queue.Enqueue($Root)
    while ($queue.Count) {
        $element = $queue.Dequeue()
        if ((Get-ElementColor $element $Names) -contains $Key) {
            $place = $element.TransformToAncestor($Root).TransformBounds([System.Windows.Rect]::new($element.RenderSize))
            if ($seen.Add(('{0:N0} {1:N0} {2:N0} {3:N0}' -f $place.X, $place.Y, $place.Width, $place.Height))) { $place }
        }
        for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($element); $i++) {
            $child = [System.Windows.Media.VisualTreeHelper]::GetChild($element, $i)
            if ($child -isnot [System.Windows.UIElement] -or ($child.Visibility -eq 'Visible' -and $child.RenderSize.Width -gt 0 -and $child.RenderSize.Height -gt 0)) { $queue.Enqueue($child) }
        }
    }
}

function Show-ColorUse([string]$Key) {
    # Outlines every place of the main window that uses it, while its row is pointed at. From the window's content, not
    # the page: its background is the window's.
    $pick = $script:ColorPick
    if (-not $pick.Marks) { return }
    $places = [System.Windows.Media.GeometryGroup]::new()
    $places.FillRule = 'Nonzero'
    foreach ($place in Get-ColorUse $script:win.Content $Key (Get-BrushName)) {
        # Within the element: its neighbor's outline stays apart, and the window's own isn't cut off.
        if ($place.Width -gt 6 -and $place.Height -gt 6) { $place.Inflate(-2, -2) }
        $places.Children.Add([System.Windows.Media.RectangleGeometry]::new($place, 3, 3))
    }
    foreach ($path in $pick.Marks.Children) { $path.Data = $places }
}

function Clear-ColorUse {
    if ($script:ColorPick.Marks) { foreach ($path in $script:ColorPick.Marks.Children) { $path.Data = $null } }
}

function Update-ColorPick {
    # The layer is there while the Couleurs window is open and its button on.
    $on = $script:ColorPanel.Window.IsVisible -and $script:ColorPanel.Root.FindName('color_pick').IsChecked
    if ($on -and -not $script:ColorPick.Layer) { Add-ColorPickLayer }
    if (-not $script:ColorPick.Layer) { return }
    $script:ColorPick.Layer.Margin = [System.Windows.Thickness]::new(0, $script:win.Content.FindName('title_bar').ActualHeight, 0, 0)
    $script:ColorPick.Layer.Visibility = ConvertTo-Visibility $on
    Clear-ColorPart
    Clear-ColorUse
}

function Clear-ColorPart {
    if (-not $script:ColorPick.Layer) { return }
    $script:ColorPick.Element = $null
    $script:ColorPick.Outline.Visibility = 'Collapsed'
}

function Show-ColorPart($Point) {
    # Outlines the part at that point of the page. Between the controls, the hit test finds nothing: the window's
    # background is around the page, which has none of its own.
    $pick = $script:ColorPick
    $element = Find-ElementAt $pick.Content $Point
    if (-not $element) { $element = $pick.Content }
    $part = Find-ColorPart $element (Get-BrushName)
    if (-not $part) { Clear-ColorPart; return }
    if ([object]::ReferenceEquals($part, $pick.Element)) { return }
    Set-ColorPart $part
}

function Set-ColorPart($Part, [switch]$Tab) {
    # The part outlined, which a click chooses. -Tab: above the layer. A part of the page is outlined within
    # it: the window's own background goes on under the title bar, which would hide the top of its outline.
    $pick = $script:ColorPick
    $pick.Element = $Part
    $pick.Layer.ClipToBounds = -not $Tab
    $place = $Part.TransformToVisual($pick.Layer).TransformBounds([System.Windows.Rect]::new(0, 0, $Part.ActualWidth, $Part.ActualHeight))
    if (-not $Tab) { $place.Intersect([System.Windows.Rect]::new($pick.Layer.RenderSize)) }
    [System.Windows.Controls.Canvas]::SetLeft($pick.Outline, $place.X)
    [System.Windows.Controls.Canvas]::SetTop($pick.Outline, $place.Y)
    $pick.Outline.Width = $place.Width
    $pick.Outline.Height = $place.Height
    $pick.Outline.Visibility = 'Visible'
}

function Select-ColorPart {
    # The colors of the part outlined, in the Couleurs window.
    if (-not $script:ColorPick.Element) { return }
    $keys = @(Get-PartColor $script:ColorPick.Element (Get-BrushName))
    if (-not $keys.Count) { return }
    $script:ColorPanel.Part = $keys
    $script:ColorPanel.Root.FindName('color_part').Text = Tr 'Couleurs de la partie cliquée'
    Update-ColorRow
}

#endregion

function Get-PlaceBeside([System.Windows.Rect]$Main, [System.Windows.Rect]$Area, [double]$Width) {
    # Where a window of that width goes: right of the main one, or left of it, where the screen has room. Otherwise over
    # it, top right, below its title bar.
    if ($Main.Right + 4 + $Width -le $Area.Right) { return [System.Windows.Point]::new($Main.Right + 4, $Main.Top) }
    if ($Main.Left - 4 - $Width -ge $Area.Left) { return [System.Windows.Point]::new($Main.Left - 4 - $Width, $Main.Top) }
    [System.Windows.Point]::new($Main.Right - $Width - 24, $Main.Top + 60)
}

function Show-ColorPanel([switch]$Direct) {
    # Beside the main window, or over it (Get-PlaceBeside), Paramètres hidden so that Repère is in view. Its own colors stay those of the theme
    # chosen: a color that makes the rest unreadable can still be changed back.
    # -Direct: from the list of themes, where Annuler goes back.
    $panel = $script:ColorPanel
    $panel.Direct = [bool]$Direct
    if (-not $panel.Window) {
        $window = [System.Windows.Window]::new()
        $panel.Window = $window
        $window.Title = Tr 'Couleurs du thème'
        $window.Icon = $script:windowIcon
        $window.Owner = $script:win
        $window.Width = 360
        $window.MinWidth = 360
        $window.SizeToContent = 'Height'
        $window.ResizeMode = 'NoResize'
        $window.ShowInTaskbar = $false
        $window.WindowStartupLocation = 'Manual'
        $window.SetResourceReference([System.Windows.Window]::BackgroundProperty, 'R.Bg')
        $window.Content = $panel.Root
        Set-WindowChrome $window
        Register-WindowHeightCap $window
        # Its X and Échap are Annuler, as in the other dialogs.
        $window.Add_Closing({
            $e = $args[1]
            if ($script:Settings.Exiting) { return }
            $e.Cancel = $true
            Hide-ColorPanel -Cancel
        })
        $window.Add_KeyDown({
            $e = $args[1]
            if ($e.Key -eq 'Escape') { Hide-ColorPanel -Cancel; $e.Handled = $true }
            elseif ($e.Key -eq 'Return') { Complete-ColorPanel; $e.Handled = $true }
        })
        $window.Add_IsVisibleChanged({ $script:ThemeTrial.Timer.Start() })
    }
    $window = $panel.Window
    Set-BrushResource $window.Resources (Get-ShownBrush (Get-ThemeVariant -Chosen) (Get-SchemeSpec $script:Appearance.Scheme))
    $panel.Root.FindName('color_error').Visibility = 'Collapsed'
    $panel.Start = @{ Light = $script:Editor.Colors.Light.Clone(); Dark = $script:Editor.Colors.Dark.Clone() }
    $panel.Root.FindName('color_pick').IsChecked = $true
    Show-ColorGroup $panel.Group
    Update-ColorUndo
    $main = $script:win
    $toUnits = [System.Windows.PresentationSource]::FromVisual($main).CompositionTarget.TransformFromDevice
    $corners = foreach ($point in [System.Windows.Point]::new(0, 0), [System.Windows.Point]::new($main.ActualWidth, $main.ActualHeight)) { $toUnits.Transform($main.PointToScreen($point)) }
    $place = [System.Windows.Rect]::new($corners[0], $corners[1])
    $spot = Get-PlaceBeside $place (Get-ScreenWorkArea $place) ($window.Width * $script:UiScale.ScaleX)
    $window.Left = $spot.X
    $window.Top = $spot.Y
    # Shown before Paramètres hides, and hidden after it shows: the theme edited stays on the windows in between.
    $window.Show()
    Set-WindowInWorkArea $window
    $script:Settings.Window.Hide()
    Update-ColorPick
    $null = $window.Activate()
    $null = $panel.Root.FindName("color_group_$($panel.Group)").Focus()
}

function Get-InvalidColorBox {
    # What was typed in a box and isn't a color: its box, its color's key and its mode.
    foreach ($variant in 'Light', 'Dark') {
        foreach ($key in $script:ThemeColors.Keys) {
            $box = $script:ColorPanel.Root.FindName("editor_color_${key}_$($variant.ToLowerInvariant())")
            if ($box.Text -and -not (ConvertTo-HexInput $box.Text)) { [pscustomobject]@{ Box = $box; Key = $key; Variant = $variant } }
        }
    }
}

function Complete-ColorPanel {
    # Not on a box that isn't a color: it's shown, and named.
    $invalid = Get-InvalidColorBox | Select-Object -First 1
    if (-not $invalid) { Hide-ColorPanel; return }
    $script:Editor.PreviewVariant = $invalid.Variant
    $script:ColorPanel.Group = [array]::IndexOf(@($script:ThemeColorGroups.Values | ForEach-Object { $_ -contains $invalid.Key }), $true)
    $script:ColorPanel.Part = $null
    Update-EditorPreview
    $errorText = $script:ColorPanel.Root.FindName('color_error')
    $name = (Tr '« {0} » ({1})') -f $script:ThemeColors[$invalid.Key], $(if ($invalid.Variant -eq 'Light') { Tr 'clair' } else { Tr 'sombre' })
    $errorText.Text = (Tr 'Couleur invalide pour {0}. Exemple : #1E1E1E, ou vide pour la couleur automatique.') -f $name
    $errorText.Visibility = 'Visible'
    $null = $invalid.Box.Focus()
}

function Reset-InvalidColor {
    # A box that isn't a color goes back to the last one it held, which is the one Repère shows.
    $script:Editor.Updating = $true
    try { foreach ($invalid in @(Get-InvalidColorBox)) { $invalid.Box.Text = ConvertTo-HexDigit $script:Editor.Colors[$invalid.Variant][$invalid.Key] } }
    finally { $script:Editor.Updating = $false }
}

function Hide-ColorPanel([switch]$Cancel) {
    # Back to the editor, the colors kept: only Enregistrer saves them. -Cancel: as they were when the window opened, and
    # back to the list of themes if it was opened from there.
    $window = $script:ColorPanel.Window
    if (-not $window -or -not $window.IsVisible) { return }
    if ($Cancel) {
        $script:Editor.Colors = $script:ColorPanel.Start
        Update-ColorBox
        Update-EditorPreview
    }
    else { Reset-InvalidColor }
    $script:ColorPanel.Root.FindName('color_popup').IsOpen = $false
    $toGallery = $Cancel -and $script:ColorPanel.Direct
    if ($toGallery) { Show-ThemeGallery }
    $script:Settings.Window.Show()
    $null = $script:Settings.Window.Activate()
    $window.Hide()
    Update-ColorPick
    $null = $script:AppearanceRoot.FindName($(if ($toGallery) { 'customize_colors' } else { 'editor_colors_toggle' })).Focus()
}

function Get-ReadableColor([string]$Color, [string[]]$Against, [double]$Minimum) {
    # Moved toward white or black, whichever gets there first, just enough for that contrast with each of $Against. The
    # best there is when nothing does.
    $best = $Color
    $bestRatio = 0
    for ($step = 0; $step -le 50; $step++) {
        foreach ($end in '#FFFFFF', '#000000') {
            $shade = Merge-Color $Color $end ($step / 50)
            $ratio = ($Against | ForEach-Object { Get-Contrast $shade $_ } | Measure-Object -Minimum).Minimum
            if ($ratio -ge $Minimum) { return $shade }
            if ($ratio -gt $bestRatio) { $best = $shade; $bestRatio = $ratio }
        }
    }
    $best
}

function Get-ColorConflict($Brushes, [string]$Variant) {
    # What reads badly in a mode, by its colors: the text that reads worst, under 4.5:1 on what it's drawn on; the accent,
    # under 3:1 on the background (as Get-ThemeAccent measures it); the text on the accent, under 4.5:1; the active tab's
    # text, under 3:1 (the least a theme left as it is gives is 3.2:1).
    $c = $Brushes
    $pairs = foreach ($pair in @(@('Text', 'Surface'), @('Text', 'Bg'), @('Text', 'Control'), @('Text', 'Selection'), @('Muted', 'Surface'), @('Muted', 'Bg'))) {
        [pscustomobject]@{ Kind = 'Text'; Text = $pair[0]; On = $pair[1]; Ratio = Get-Contrast $c["R.$($pair[0])"] $c["R.$($pair[1])"] }
    }
    $pairs | Sort-Object Ratio | Select-Object -First 1 | Where-Object Ratio -LT 4.5
    $against = if ($Variant -eq 'Dark') { 'Bg' } else { 'Surface' }
    foreach ($pair in @(@('Accent', 'Accent', $against, 3), @('OnAccent', 'OnAccent', 'Accent', 4.5), @('Tab', 'AccentText', 'Selection', 3))) {
        $ratio = Get-Contrast $c["R.$($pair[1])"] $c["R.$($pair[2])"]
        if ($ratio -lt $pair[3]) { [pscustomobject]@{ Kind = $pair[0]; Text = $pair[1]; On = $pair[2]; Ratio = $ratio } }
    }
}

function Get-ColorFix($Spec, [string]$Variant) {
    # The colors to change for a mode to read well, by key: as little as needed, and the one that shows in the fewest
    # places. '' for one to leave to the accent.
    $trial = @{ Accent = $Spec.Accent; Tint = $Spec.Tint; Exact = $true; Colors = @{ Light = @{}; Dark = @{} } }
    foreach ($key in $Spec.Colors[$Variant].Keys) { $trial.Colors[$Variant][$key] = $Spec.Colors[$Variant][$key] }
    $fixes = [ordered]@{}
    # One change can uncover another. A few rounds: colors too far apart for any text to read on all of them stay so.
    for ($round = 0; $round -lt 8; $round++) {
        $c = Get-ThemeBrush $Variant $trial
        $changed = $false
        foreach ($conflict in Get-ColorConflict $c $Variant) {
            $key, $color = switch ($conflict.Kind) {
                'Text' {
                    # A button or a selected row gives way to the text, which is everywhere. The lists and the window don't.
                    if ($conflict.On -in 'Control', 'Selection') { $conflict.On, (Get-ReadableColor $c["R.$($conflict.On)"] $c['R.Text'] 4.5) }
                    else { $conflict.Text, (Get-ReadableColor $c["R.$($conflict.Text)"] $c['R.Surface'], $c['R.Bg'] 4.5) }
                }
                'Accent' { 'Accent', (Get-ReadableColor $c['R.Accent'] $c["R.$($conflict.On)"] 3) }
                'OnAccent' { 'OnAccent', '' }
                'Tab' { 'AccentText', (Get-ReadableColor $c['R.AccentText'] $c['R.Surface'], $c['R.Selection'] 4.5) }
            }
            if ($color -eq $c["R.$key"]) { continue }
            $fixes[$key] = $color
            if ($color) { $trial.Colors[$Variant][$key] = $color } else { $trial.Colors[$Variant].Remove($key) }
            $changed = $true
            break
        }
        if (-not $changed) { break }
    }
    $fixes
}

function Repair-ColorContrast {
    # Corriger: through the boxes, as if typed, so that each arrow offers the color it had. Then they're the colors shown.
    $root = $script:ColorPanel.Root
    $fixed = @{}
    foreach ($variant in 'Light', 'Dark') {
        $fixes = Get-ColorFix (Get-EditorSpec) $variant
        if ($fixes.Count) { $fixed[$variant] = @($fixes.Keys) }
        foreach ($key in $fixes.Keys) { $root.FindName("editor_color_${key}_$($variant.ToLowerInvariant())").Text = ConvertTo-HexDigit $fixes[$key] }
    }
    if ($fixed.Count) {
        if (-not $fixed.Contains($script:Editor.PreviewVariant)) { $script:Editor.PreviewVariant = @($fixed.Keys)[0] }
        $script:ColorPanel.Part = $fixed[$script:Editor.PreviewVariant]
        $root.FindName('color_part').Text = Tr 'Couleurs corrigées'
        Update-EditorPreview
    }
    # The button goes with the warning.
    if (-not $root.FindName('color_fix').IsVisible) { $null = $root.FindName('color_done').Focus() }
}

function Get-ThemeAdvice($Spec, $Brushes) {
    # Per mode, from each mode's colors ($Brushes, by variant). Notes: how the quick accent shows, when not as typed.
    # Warnings: what Get-ColorConflict finds.
    $culture = Get-TextCulture
    $notes = [System.Collections.Generic.List[string]]::new()
    $warnings = [System.Collections.Generic.List[string]]::new()
    foreach ($variant in 'Light', 'Dark') {
        $c = $Brushes[$variant]
        $mode = if ($variant -eq 'Light') { Tr 'Clair' } else { Tr 'Sombre' }
        $accent = $c['R.Accent'].ToUpperInvariant()
        $own = Get-ThemeColor $Spec $variant
        if ($own.Contains('Accent') -and $Spec['Copied'] -and $own.Accent -eq $Spec.Copied[$variant]['Accent']) {
            $notes.Add(((Tr '{0} : {1}, comme le thème de départ. Une couleur choisie ici le remplace.') -f $mode, $accent))
        }
        elseif ($own.Contains('Accent')) {
            $notes.Add(((Tr '{0} : son propre accent, {1}, défini dans les couleurs personnalisées. Une couleur choisie ici le remplace.') -f $mode, $accent))
        }
        elseif ($accent -ne $Spec.Accent.ToUpperInvariant()) {
            $format = if ($variant -eq 'Dark') { Tr '{0} : éclairci en {1} pour rester visible.' } else { Tr '{0} : assombri en {1} pour rester visible.' }
            $notes.Add(($format -f $mode, $accent))
        }
        foreach ($conflict in Get-ColorConflict $c $variant) {
            $format = switch ($conflict.Kind) {
                'Text' { Tr '{0} : « {1} » se lit mal sur « {2} » ({3:N1}:1, 4,5:1 conseillé).' }
                'Tab' { Tr '{0} : « {1} » se lit mal sur « {2} » ({3:N1}:1, 3:1 conseillé).' }
                'Accent' { Tr '{0} : l''accent ressort peu ({3:N1}:1, 3:1 conseillé) ; la sélection et le focus se verront mal.' }
                'OnAccent' { Tr '{0} : le texte des boutons d''accent se lit mal ({3:N1}:1, 4,5:1 conseillé).' }
            }
            $warnings.Add([string]::Format($culture, $format, $mode, $script:ThemeColors[$conflict.Text], $script:ThemeColors[$conflict.On], $conflict.Ratio))
        }
    }
    @{ Notes = @($notes); Warnings = @($warnings) }
}

function Update-EditorColor($Spec, $Brushes) {
    # An empty box shows the automatic color, in grey.
    $root = $script:AppearanceRoot
    $panel = $script:ColorPanel.Root
    foreach ($variant in 'Light', 'Dark') {
        $v = $variant.ToLowerInvariant()
        $c = $Brushes[$variant]
        foreach ($key in $script:ThemeColors.Keys) {
            $panel.FindName("editor_swatch_${key}_$v").Background = [System.Windows.Media.SolidColorBrush]::new((New-Color $c["R.$key"]))
            $panel.FindName("editor_color_${key}_$v").Tag = ConvertTo-HexDigit $c["R.$key"]
        }
    }
    $advice = Get-ThemeAdvice $Spec $Brushes
    # A line never ends or starts on a lone guillemet.
    $warnings = ($advice.Warnings -join "`n") -replace '(?<=\xAB) | (?=\xBB)', "`u{A0}"
    foreach ($place in @{ Root = $root; Prefix = 'editor' }, @{ Root = $panel; Prefix = 'color' }) {
        $place.Root.FindName("$($place.Prefix)_contrast").Text = $warnings
        $place.Root.FindName("$($place.Prefix)_contrast_panel").Visibility = ConvertTo-Visibility ([bool]$advice.Warnings.Count)
        $place.Root.FindName("$($place.Prefix)_system").Visibility = ConvertTo-Visibility ([System.Windows.SystemParameters]::HighContrast)
    }
    $c = $Brushes[$script:Editor.PreviewVariant]
    foreach ($state in 'Success', 'Warn', 'Danger') {
        $sample = $panel.FindName("color_sample_$state")
        $sample.Background = [System.Windows.Media.SolidColorBrush]::new((New-Color $c["R.${state}Bg"]))
        $sample.BorderBrush = [System.Windows.Media.SolidColorBrush]::new((New-Color $c["R.${state}Border"]))
        $panel.FindName("color_sample_text_$state").Foreground = [System.Windows.Media.SolidColorBrush]::new((New-Color $c["R.${state}Text"]))
    }
    foreach ($variant in 'Light', 'Dark') {
        $v = $variant.ToLowerInvariant()
        $c = $Brushes[$variant]
        foreach ($part in @(@('', 'Background', 'Bg'), @('icon_', 'Foreground', 'Text'), @('name_', 'Foreground', 'Text'), @('state_', 'Foreground', 'Muted'),
                             @('accent_', 'Background', 'Accent'), @('on_', 'Foreground', 'OnAccent'))) {
            $root.FindName("editor_mode_$($part[0])$v").($part[1]) = [System.Windows.Media.SolidColorBrush]::new((New-Color $c["R.$($part[2])"]))
        }
        $root.FindName("editor_mode_state_$v").Text = if ($script:Editor.PreviewVariant -eq $variant) { Tr 'Montré en ce moment' } else { Tr 'Cliquez pour le voir' }
    }
    $root.FindName('editor_high_contrast').IsChecked = $Spec.HighContrast
    # Contraste élevé has its own backgrounds.
    foreach ($name in 'editor_tint_neutre', 'editor_tint_teinte', 'editor_tint_intense') {
        $root.FindName($name).IsEnabled = -not $Spec.HighContrast
        $root.FindName($name).Opacity = if ($Spec.HighContrast) { 0.5 } else { 1 }
    }
    # The quick color in use, by a ring and for a screen reader.
    foreach ($key in $script:Presets.Keys) {
        $used = $script:Presets[$key].Accent -eq $Spec.Accent
        $ring = $root.FindName("editor_ring_$key")
        if ($used) { $ring.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'R.Text') } else { $ring.BorderBrush = $null }
        [System.Windows.Automation.AutomationProperties]::SetItemStatus($root.FindName("editor_pick_$key"), $(if ($used) { Tr 'Couleur choisie' } else { '' }))
    }
    # Colors of one's own over the window and the lists hide the Fond, save those of a copy, which give way to it.
    $variant = $script:Editor.PreviewVariant
    $copied = if ($script:Editor.Copied) { $script:Editor.Copied[$variant] } else { @{} }
    $hiding = @('Bg', 'Surface' | Where-Object { $Spec.Colors[$variant].Contains($_) -and $Spec.Colors[$variant][$_] -ne $copied[$_] })
    $root.FindName('editor_tint_note').Text = if ($Spec.HighContrast) { Tr 'Sans effet en contraste élevé' } elseif ($hiding.Count -eq 2) { Tr 'Se voit peu : des couleurs personnalisées le remplacent.' } else { '' }
    $note = $root.FindName('editor_accent_note')
    $note.Text = $advice.Notes -join "`n"
    $note.Visibility = ConvertTo-Visibility ([bool]$advice.Notes.Count)
    # Those the user set, not those that came with the theme it started from.
    $count = 0
    foreach ($variant in 'Light', 'Dark') {
        $copied = if ($Spec.Copied) { $Spec.Copied[$variant] } else { @{} }
        foreach ($key in $Spec.Colors[$variant].Keys) { if ($Spec.Colors[$variant][$key] -ne $copied[$key]) { $count++ } }
    }
    $custom = if ($count -eq 1) { Tr '1 couleur personnalisée' } elseif ($count) { (Tr '{0} couleurs personnalisées') -f $count }
    $root.FindName('editor_colors_note').Text = @(@((Tr 'Cliquez une partie de Repère pour changer ses couleurs'), $custom) | Where-Object { $_ }) -join "`n"
}

function Save-ThemeEditor {
    $root = $script:AppearanceRoot
    $errorText = $root.FindName('editor_error')
    $hex = ConvertTo-HexInput $root.FindName('editor_accent').Text
    $message = if (-not $hex) { Tr 'Couleur invalide. Exemple : #7553FF' }
               elseif (-not $script:Editor.Id -and $script:Appearance.CustomThemes.Count -ge $script:MaxCustomThemes) { (Tr '{0} thèmes au plus : supprimez-en un pour en créer un autre.') -f $script:MaxCustomThemes }
    if ($message) {
        $errorText.Text = $message
        $errorText.Visibility = 'Visible'
        return
    }
    $name = "$($root.FindName('editor_name').Text)".Trim()
    if (-not $name) { $name = Tr 'Mon thème' }
    $colors = @{}
    foreach ($variant in 'Light', 'Dark') {
        if ($script:Editor.Colors[$variant].Count) { $colors[$variant] = $script:Editor.Colors[$variant].Clone() }
    }
    if ($script:Editor.Id) {
        $theme = Get-SchemeSpec $script:Editor.Id
        $theme.Name = $name
        $theme.Accent = $hex
        $theme.Tint = $script:Editor.Tint
        $theme.Exact = $true
        if ($colors.Count) { $theme.Colors = $colors } else { $theme.Remove('Colors') }
        $id = $script:Editor.Id
    }
    else {
        $id = Add-CustomTheme $name $hex $script:Editor.Tint $colors -Exact
    }
    $theme = Get-SchemeSpec $id
    if ($script:Editor.HighContrast) { $theme.HighContrast = $true } else { $theme.Remove('HighContrast') }
    if ($script:Editor.Base) { $theme.Base = $script:Editor.Base } else { $theme.Remove('Base') }
    $script:Appearance.Scheme = $id
    Update-ThemeList
    Show-ThemeGallery
    Update-ThemeResource
    Update-AppearancePanel
    Save-Appearance
}

function Remove-EditedTheme {
    Remove-CustomTheme $script:Editor.Id
}

function Remove-CustomTheme([string]$Id) {
    # It can't be recovered: Annuler is the default, as for the other deletions. Named as saved, not as the editor may
    # have it unsaved, and found by its Id, so two themes of the same name can't be mixed up.
    $theme = Get-SchemeSpec $Id
    $current = $script:Appearance.Scheme -eq $Id
    $message = if ($current) { Tr 'Il ne pourra pas être récupéré. Repère reprendra son thème.' } else { Tr 'Il ne pourra pas être récupéré.' }
    Show-Dialog -Title (Tr 'Supprimer le thème') -Heading ((Tr 'Supprimer le thème « {0} » ?') -f $theme.Name) -Message $message -Icon 'trash' -Tone 'danger' `
        -OkText (Tr 'Supprimer') -CancelIsDefault -Owner $script:Settings.Window -State @{ Theme = $theme; Current = $current } -OnOk {
        param($state)
        $script:Appearance.CustomThemes.Remove($state.Theme) | Out-Null
        if ($state.Current) { $script:Appearance.Scheme = 'Repere' }
        Update-ThemeList
        Show-ThemeGallery
        Update-ThemeResource
        Update-AppearancePanel
        Save-Appearance
        # Until the next change of theme or mode, the note says what happened instead of what can be done.
        $script:AppearanceRoot.FindName('theme_own_note').Text = if ($state.Current) { (Tr 'Thème « {0} » supprimé : Repère a repris son thème.') -f $state.Theme.Name } else { (Tr 'Thème « {0} » supprimé.') -f $state.Theme.Name }
    }
}

#endregion

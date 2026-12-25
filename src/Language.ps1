# French is the text as the code has it; in English, each text is replaced by its translation from Language.en.psd1 as
# it's shown: Tr for the code's text, ConvertTo-LocalXaml for the windows' XAML (Expand-Icon calls it). A text without a
# translation stays in French; tests\Unit\Language.Tests.ps1 checks the code shows none. The table is the process's
# (AppDomain data), so Tr works the same on the background runspaces.

$script:LanguageSettingPath = Get-SettingPath 'parametres.json'
# 'fr', 'en', or '' for Windows's language.
$script:LanguageChoice = ''
# This run's: a choice made in Paramètres applies at the next launch.
$script:UILanguage = 'fr'

function Read-SavedLanguage([ref]$Unreadable) {
    # $null when nothing is saved, and when parametres.json can't be read (-Unreadable).
    $broken = $false
    $saved = Read-JsonSetting $script:LanguageSettingPath -Unreadable ([ref]$broken)
    if ($Unreadable) { $Unreadable.Value = $broken }
    $language = if ($saved) { $saved.PSObject.Properties['Language'] }
    if ($language -and [string]$language.Value -in 'fr', 'en', '') { return [string]$language.Value }
    $null
}

function Save-LanguageChoice([string]$Choice) {
    Save-JsonSetting $script:LanguageSettingPath @{ Language = $Choice } -Merge
}

function Resolve-Language([string]$Choice) {
    # For '', Windows's display language: French gives French, any other English.
    if ($Choice -in 'fr', 'en') { return $Choice }
    if ([System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'fr') { 'fr' } else { 'en' }
}

function Read-TextTable([string]$Path) {
    # Refuses a French text there twice. -SkipLimitCheck: past some 1,650 entries the file is bigger than
    # Import-PowerShellDataFile reads by default, and Repère would stay in French.
    $data = Import-PowerShellDataFile -LiteralPath $Path -SkipLimitCheck -ErrorAction Stop
    $table = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($pair in @($data.Text)) {
        if ($pair -isnot [array] -or $pair.Count -ne 2 -or $pair[0] -isnot [string] -or $pair[1] -isnot [string] -or -not $pair[1]) {
            throw "$Path : chaque entrée est @('français', 'English'), pas : $($pair -join ' | ')"
        }
        if ($table.ContainsKey($pair[0])) { throw "$Path : « $($pair[0]) » y est deux fois." }
        $table[$pair[0]] = $pair[1]
    }
    $table
}

function Initialize-Language([string]$Language, [switch]$ReadOnly) {
    # -Language when given, else the choice saved in Paramètres. Without a usable Language.en.psd1, French, rather than
    # no window at all. -ReadOnly: nothing is saved (PCSpecs.ps1 run on its own).
    $unreadable = $false
    $script:LanguageChoice = Read-SavedLanguage ([ref]$unreadable)
    if ($null -eq $script:LanguageChoice) {
        # The first run of a Repère with languages: someone who used it before keeps French, what they had; a new
        # install follows Windows. Saved, so the next runs don't take the settings this run writes for those of an
        # earlier version. A parametres.json that can't be read is left as it is, for whoever corrects it (#243).
        $folder = Split-Path $script:LanguageSettingPath
        $script:LanguageChoice = if (Get-ChildItem -LiteralPath $folder -Filter *.json -ErrorAction SilentlyContinue) { 'fr' } else { '' }
        if (-not $unreadable -and -not $ReadOnly) { Save-LanguageChoice $script:LanguageChoice }
    }
    $script:UILanguage = Resolve-Language $(if ($Language) { $Language } else { $script:LanguageChoice })
    $table = $null
    if ($script:UILanguage -eq 'en') {
        try { $table = Read-TextTable (Join-Path $PSScriptRoot 'Language.en.psd1') }
        catch {
            Write-Host "Anglais indisponible, Repère reste en français (English unavailable) : $_"
            $script:UILanguage = 'fr'
        }
    }
    [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $table)
}

function Tr([string]$Text) {
    # For a text with values in it, a format string: (Tr 'Désactiver {0} ordinateurs ?') -f $count.
    $table = [System.AppDomain]::CurrentDomain.GetData('Repere.TextTable')
    if (-not $table) { return $Text }
    $english = $null
    if ($table.TryGetValue($Text, [ref]$english)) { $english } else { $Text }
}

function Get-TextCulture {
    $name = if ([System.AppDomain]::CurrentDomain.GetData('Repere.TextTable')) { 'en-US' } else { 'fr-CA' }
    [System.Globalization.CultureInfo]::GetCultureInfo($name)
}

function Format-TextDate($Date, [switch]$Day) {
    # « 2026-01-15 à 09 h 30 », or with -Day « 2026-01-15 » (fr-CA). The CSV exports keep yyyy-MM-dd HH:mm, which sorts.
    if (-not $Date -or $Date -isnot [datetime]) { return $null }
    $culture = Get-TextCulture
    if ($Day) { return $Date.ToString('d', $culture) }
    (Tr '{0} à {1}') -f $Date.ToString('d', $culture), $Date.ToString('t', $culture)
}

# The XAML text a window shows. A Tag is only text on a TextBox (its placeholder, Theme.ps1): the others are values.
$script:XamlTextPatterns = @(
    '(?<=\s(?:Text|Content|Header|ToolTip|Title|AutomationProperties\.Name|AutomationProperties\.HelpText)=")[^"]*(?=")'
    '(?<=<TextBox\b[^>]*?\sTag=")[^"]*(?=")'
    '(?<=>)[^<>]+(?=<)'
)

function ConvertTo-XamlValue([string]$Value) {
    # $Value escaped for a XAML attribute, and marked as a value ConvertTo-LocalXaml mustn't translate: its first
    # character is a character reference, so a group named « Utilisateurs » stays as it is in English. For AD's data,
    # and for text already through Tr. {{ is written so that Expand-Icon doesn't read it, and line breaks so that they
    # don't read as spaces. A value starting with { would be taken for a markup extension, which fails to build the
    # window (#227) or, in AD's data, could open a file of its choosing: it gets XAML's escape, {}. So does one with
    # carriage returns before the {, which XAML drops first. The escape only works at an attribute's start, so $Value
    # must be a whole attribute.
    $Value = $Value -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]|[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]', ''
    if (-not $Value) { return '' }
    $first = [char]::ConvertToUtf32($Value, 0)
    $rest = $Value.Substring($(if ($first -gt 0xFFFF) { 2 } else { 1 }))
    $(if ($Value -match '^\r*\{') { '{}' }) + "&#$first;" + [System.Security.SecurityElement]::Escape($rest).Replace('{{', '&#123;&#123;').Replace("`r", '&#13;').Replace("`n", '&#10;')
}

function Test-XamlValue([string]$Raw) {
    # Put there by ConvertTo-XamlValue.
    $Raw -match '&#x?[0-9a-fA-F]+;'
}

function Get-XamlText([string]$Xaml) {
    # For the tests: the texts ConvertTo-LocalXaml translates, decoded.
    $Xaml = [regex]::Replace($Xaml, '(?s)<!--.*?-->', '')
    foreach ($pattern in $script:XamlTextPatterns) {
        foreach ($match in [regex]::Matches($Xaml, $pattern)) {
            if (Test-XamlValue $match.Value) { continue }
            $text = [System.Net.WebUtility]::HtmlDecode($match.Value).Trim()
            if ($text -match '\p{L}' -and $text -notmatch '^\{' -and $text -notmatch '\{\{icon:') { $text }
        }
    }
}

function ConvertTo-LocalXaml([string]$Xaml) {
    # The space around each text is kept.
    $table = [System.AppDomain]::CurrentDomain.GetData('Repere.TextTable')
    if (-not $table) { return $Xaml }
    foreach ($pattern in $script:XamlTextPatterns) {
        $Xaml = [regex]::Replace($Xaml, $pattern, {
                param($match)
                $raw = $match.Value
                if (Test-XamlValue $raw) { return $raw }
                $text = [System.Net.WebUtility]::HtmlDecode($raw).Trim()
                if (-not $text -or -not $table.ContainsKey($text)) { return $raw }
                $lead = $raw.Substring(0, $raw.Length - $raw.TrimStart().Length)
                $trail = $raw.Substring($raw.TrimEnd().Length)
                $lead + [System.Security.SecurityElement]::Escape($table[$text]) + $trail
            })
    }
    $Xaml
}

# For a runspace that has none of the script's functions: dot-sourced there, as .
# ([scriptblock]::Create($LanguageScript)).
$script:LanguageScript = @(
    foreach ($name in 'Tr', 'Get-TextCulture', 'Format-TextDate') { "function $name {$([Environment]::NewLine)$((Get-Item "function:$name").Definition)$([Environment]::NewLine)}" }
) -join [Environment]::NewLine

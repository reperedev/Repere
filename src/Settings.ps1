# What Repère keeps from one launch to the next, in %APPDATA%\Repere: a JSON file per part, so a file that can't be
# read only loses its own part. apparence.json (Theme.ps1), parametres.json (Paramètres' Déplacer vers and the
# language: SettingsWindow.ps1, Language.ps1), recherche.json (ComputerPage.ps1, SearchPage.ps1), redemarrage.json
# (RestartDialog.ps1), motdepasse.json (UserPage.ps1), fenetre.json, version.json and domaines.json (the main
# script). Each file's own code says what its values may be, and keeps its defaults for the others; Read-JsonSetting
# and Save-JsonSetting read and write them all the same way. prochainnom.json is Prochain nom…'s (NextName.ps1), and
# parametres.json also holds its SCCM site. accesrapide.json: the actions pinned in Accès rapide (QuickAccess.ps1).
# Dot-sourced by the main script, first.

$script:SettingsFolder = Join-Path $env:APPDATA 'Repere'
# The files that were there but couldn't be read this run, by name, each with why (apparence.json -> its JSON error):
# the main script says so in a toast once the window shows, since the console is hidden, and Save-JsonSetting moves
# each aside before writing it. All read on the main runspace: the background ones never read settings files.
$script:UnreadableSettings = [ordered]@{}

function Get-SettingPath([string]$Name) {
    # A settings file's path, by its name (apparence.json).
    Join-Path $script:SettingsFolder $Name
}

function Get-TestHook([string]$Name) {
    # What the UI tests set in $env:REPERE_<Name> to change how Repère behaves (a lower limit, a file to export to without
    # asking, a shorter timeout, a canned answer): its value, or $null when it isn't set, and always $null unless the
    # fake AD is in use ($useFakeAD, the main script's). On a real domain a variable left in the environment, by a
    # script or by someone, changes nothing: it can't make an export write where it wants, or turn off a confirmation.
    # So read when it is needed, not as a file loads: $useFakeAD is set after the first ones have.
    if (-not (Get-Variable -Name useFakeAD -Scope Script -ValueOnly -ErrorAction Ignore)) { return $null }
    $value = [Environment]::GetEnvironmentVariable("REPERE_$Name")
    if ($value) { $value }
}

function Read-SettingText([string]$Path) {
    # The file's text (Text), none when it's missing. While another program has it open (a backup, an antivirus, a
    # sync), tried again a few times, then Busy, with why: a file that's there and fine, which mustn't be taken for one
    # that can't be read, nor for none.
    for ($try = 1; ; $try++) {
        try {
            if (-not [System.IO.File]::Exists($Path)) { return @{ Text = $null } }
            return @{ Text = [System.IO.File]::ReadAllText($Path) }
        }
        catch [System.IO.IOException], [System.UnauthorizedAccessException] {
            if ($try -ge 5) { return @{ Busy = "$($_.Exception.Message)" } }
            Start-Sleep -Milliseconds 50
        }
    }
}

function Read-JsonSetting([string]$Path, [string[]]$Property, [ref]$Unreadable, [ref]$Busy) {
    # The file's settings: only $Property, each $null when the file doesn't have it (an older or newer Repère wrote it),
    # strict mode or not; all of them without $Property. $null when the file is missing or empty: its defaults. A file
    # that can't be read gives $null too, and says so in the console and in $script:UnreadableSettings rather than
    # silently. -Unreadable tells the two apart: $true when the file is there but can't be read (a hand-edited
    # parametres.json with a JSON mistake), which a save mustn't take for no settings at all (#243). -Busy: $true when
    # another program kept it open (Read-SettingText): its defaults meanwhile, said in the console, and a save mustn't
    # take it for no settings either.
    if ($Unreadable) { $Unreadable.Value = $false }
    if ($Busy) { $Busy.Value = $false }
    $file = Read-SettingText $Path
    if ($file['Busy']) {
        Write-Host ((Tr '{0} occupé par un autre programme, valeurs par défaut : {1}') -f (Split-Path $Path -Leaf), $file.Busy)
        if ($Busy) { $Busy.Value = $true }
        return
    }
    # Missing, empty, or « null »: nothing.
    if (-not "$($file.Text)".Trim()) { return }
    try { $saved = $file.Text | ConvertFrom-Json -ErrorAction Stop }
    catch {
        Write-Host ((Tr '{0} illisible, valeurs par défaut : {1}') -f (Split-Path $Path -Leaf), $_)
        $script:UnreadableSettings[(Split-Path $Path -Leaf)] = "$_"
        if ($Unreadable) { $Unreadable.Value = $true }
        return
    }
    if ($null -eq $saved) { return }
    if ($Property) { $saved | Select-Object $Property } else { $saved }
}

function Save-JsonSetting([string]$Path, $Setting, [int]$Depth = 2, [switch]$Merge, [switch]$PassThru) {
    # $Setting (a hashtable, ordered for a file that reads well) as the file, its folder made first. -Merge: the file's
    # other settings are kept as they are (parametres.json, which Paramètres and the language both write). Not being able
    # to save (a read-only profile) mustn't get in the way: said in the console. -PassThru: whether it was saved.
    # Written beside it first, under a name of this write's own: two Repère open at once, or two saves, don't write the
    # same file halfway.
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    $done = $false
    try {
        # A file that's there but can't be read has settings this save can't keep: it's moved aside, as it is, to
        # <name>.illisible (the last one kept), rather than written over (#243), as the toast at start says. Read again
        # for -Merge, which needs its settings anyway, and for a file this run found unreadable (fenetre.json is saved
        # at every close, whole): it may have been corrected since. Not Move-Item: onto a folder of that name, it
        # would move the file into it. When it can't be moved, nothing is saved. A file another program keeps open
        # (Read-SettingText) isn't one that can't be read: its settings are fine, but can't be kept either, so nothing
        # is saved.
        $name = Split-Path $Path -Leaf
        $unreadable = $false
        $busy = $false
        $saved = if ($Merge -or $script:UnreadableSettings.Contains($name)) { Read-JsonSetting $Path -Unreadable ([ref]$unreadable) -Busy ([ref]$busy) }
        if ($busy) { throw (Tr 'occupé par un autre programme') }
        if ($unreadable) {
            [System.IO.File]::Move($Path, "$Path.illisible", $true)
            # Moved: the next save of it writes it as any other.
            $script:UnreadableSettings.Remove($name)
        }
        if ($Merge) {
            $settings = [ordered]@{}
            if ($saved) { foreach ($property in $saved.PSObject.Properties) { $settings[$property.Name] = $property.Value } }
            foreach ($key in $Setting.Keys) { $settings[$key] = $Setting[$key] }
            $Setting = $settings
        }
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $Path) -ErrorAction Stop
        # Beside it first: stopped halfway, the file stays whole.
        $Setting | ConvertTo-Json -Depth $Depth | Set-Content -LiteralPath $temporary -Encoding utf8 -ErrorAction Stop
        Move-SettingFile $temporary $Path
        $done = $true
        # Those a save stopped halfway left (Repère closed meanwhile), once an hour old: not another one's, under way.
        Get-ChildItem -LiteralPath (Split-Path $Path) -Filter "$name.*.tmp" -File -ErrorAction Ignore |
            Where-Object LastWriteTime -lt (Get-Date).AddHours(-1) | Remove-Item -ErrorAction Ignore
    }
    catch {
        Write-Host ((Tr '{0} non enregistré : {1}') -f (Split-Path $Path -Leaf), $_)
        Remove-Item -LiteralPath $temporary -ErrorAction Ignore
    }
    if ($PassThru) { $done }
}

function Move-SettingFile([string]$From, [string]$To) {
    # $From in $To's place in one step: Windows' rename that replaces it, so a read meanwhile finds the old file or the
    # new one, never none (Move-Item -Force deletes it first). Tried again a few times while another program has $To
    # open (a backup, an antivirus, a sync).
    for ($try = 1; ; $try++) {
        try { [System.IO.File]::Move($From, $To, $true); return }
        catch [System.IO.IOException], [System.UnauthorizedAccessException] {
            if ($try -ge 5) { throw }
            Start-Sleep -Milliseconds 50
        }
    }
}

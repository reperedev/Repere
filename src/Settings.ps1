# What Repère keeps from one launch to the next, in %APPDATA%\Repere: a JSON file per part, so a file that can't be read
# only loses its own part. Each file's own code says what its values may be, and keeps its defaults for the others.

$script:SettingsFolder = Join-Path $env:APPDATA 'Repere'
# The files that were there but couldn't be read this run, by name, each with why. All read on the main runspace.
$script:UnreadableSettings = [ordered]@{}
# What a toast already said isn't saved, by file, until that file is saved again (Show-SettingNotSaved).
$script:UnsavedSettings = @{}

function Get-SettingPath([string]$Name) {
    Join-Path $script:SettingsFolder $Name
}

function Get-TestHook([string]$Name) {
    # What the UI tests set in $env:REPERE_<Name>, and always $null unless the fake AD is in use: on a real domain, a
    # variable left in the environment can't make an export write where it wants, or turn off a confirmation. Read when
    # it's needed, not as a file loads: $useFakeAD is set after the first ones have.
    if (-not (Get-Variable -Name useFakeAD -Scope Script -ValueOnly -ErrorAction Ignore)) { return $null }
    $value = [Environment]::GetEnvironmentVariable("REPERE_$Name")
    if ($value) { $value }
}

function Read-SettingText([string]$Path) {
    # Text: $null when the file is missing. Another program can have it open for a moment (a backup, an antivirus, a
    # sync): tried again a few times, then Busy, which is neither unreadable nor missing.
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
    # The file's settings: only $Property, each $null when the file doesn't have it, or all of them without $Property.
    # $null when the file is missing or empty. $null too when it can't be read, or stays busy: -Unreadable and -Busy
    # tell these apart, since a save mustn't take them for no settings at all (#243).
    if ($Unreadable) { $Unreadable.Value = $false }
    if ($Busy) { $Busy.Value = $false }
    $file = Read-SettingText $Path
    if ($file['Busy']) {
        Write-Host ((Tr '{0} occupé par un autre programme, valeurs par défaut : {1}') -f (Split-Path $Path -Leaf), $file.Busy)
        if ($Busy) { $Busy.Value = $true }
        return
    }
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

function Save-JsonSetting([string]$Path, $Setting, [int]$Depth = 2, [switch]$Merge, [switch]$PassThru, [switch]$Quiet, [string[]]$Known) {
    # -Merge: the file's other settings are kept as they are, but those of $Known, which go when $Setting lacks them. Not being able to save (a read-only profile) mustn't get
    # in the way: said in the console and in a toast. -Quiet: in the console only, for what isn't a setting (a cache).
    # -PassThru: whether it was saved. The temporary file's name is this write's own, for two Repère open at once.
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    $done = $false
    $what = @($Setting.Keys) -join ','
    try {
        # A file that can't be read has settings this save can't keep: it's moved aside, to <name>.illisible, rather
        # than written over (#243). It's read again first, as it may have been corrected since. A busy file's settings
        # are fine but can't be kept either, so nothing is saved. Not Move-Item: onto a folder of that name, it would
        # move the file into it.
        $name = Split-Path $Path -Leaf
        $unreadable = $false
        $busy = $false
        $saved = if ($Merge -or $script:UnreadableSettings.Contains($name)) { Read-JsonSetting $Path -Unreadable ([ref]$unreadable) -Busy ([ref]$busy) }
        if ($busy) { throw (Tr 'occupé par un autre programme') }
        if ($unreadable) {
            [System.IO.File]::Move($Path, "$Path.illisible", $true)
            $script:UnreadableSettings.Remove($name)
        }
        if ($Merge) {
            $settings = [ordered]@{}
            if ($saved) { foreach ($property in $saved.PSObject.Properties) { if ($property.Name -notin $Known) { $settings[$property.Name] = $property.Value } } }
            foreach ($key in $Setting.Keys) { $settings[$key] = $Setting[$key] }
            $Setting = $settings
        }
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $Path) -ErrorAction Stop
        # Stopped halfway, the file stays whole.
        $Setting | ConvertTo-Json -Depth $Depth | Set-Content -LiteralPath $temporary -Encoding utf8 -ErrorAction Stop
        Move-SettingFile $temporary $Path
        $done = $true
        $script:UnsavedSettings.Remove($name)
        # What saves stopped halfway left. An hour old, so not another one's under way.
        Get-ChildItem -LiteralPath (Split-Path $Path) -Filter "$name.*.tmp" -File -ErrorAction Ignore |
            Where-Object LastWriteTime -lt (Get-Date).AddHours(-1) | Remove-Item -ErrorAction Ignore
    }
    catch {
        Write-Host ((Tr '{0} non enregistré : {1}') -f (Split-Path $Path -Leaf), $_)
        Remove-Item -LiteralPath $temporary -ErrorAction Ignore
        if (-not $Quiet) { Show-SettingNotSaved (Split-Path $Path -Leaf) $what $_.Exception.GetBaseException().Message }
    }
    if ($PassThru) { $done }
}

function Show-SettingNotSaved([string]$Name, [string]$What, [string]$Reason) {
    # Once for the same settings ($What) of a file until it's saved: some are saved at each key press. Nothing before
    # the window shows, nor while Repère closes. Its Owner isn't Paramètres, whose kept toast it would drop.
    $window = Get-Variable -Name win -Scope Script -ValueOnly -ErrorAction Ignore
    if (-not $window -or -not $window.IsVisible -or $script:Settings.Exiting) { return }
    if ($What -in @($script:UnsavedSettings[$Name])) { return }
    $script:UnsavedSettings[$Name] = @($script:UnsavedSettings[$Name]) + $What
    try { $null = Show-ActionNotice (Tr 'Paramètres') ('✖ ' + ((Tr '{0} non enregistré : {1}') -f $Name, $Reason)) -Owner $Name }
    catch { Write-Host ((Tr 'Erreur : {0}') -f $_) }
}

function Move-SettingFile([string]$From, [string]$To) {
    # In one step: a read meanwhile finds the old file or the new one, never none (Move-Item -Force deletes it first).
    for ($try = 1; ; $try++) {
        try { [System.IO.File]::Move($From, $To, $true); return }
        catch [System.IO.IOException], [System.UnauthorizedAccessException] {
            if ($try -ge 5) { throw }
            Start-Sleep -Milliseconds 50
        }
    }
}

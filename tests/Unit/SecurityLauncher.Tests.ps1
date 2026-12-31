# Repère.cmd and the update check: the launcher runs Windows's own programs, not those of the current directory, and
# starts from a folder its user can't write to; the update link opens only Repère's own release pages. The launcher
# runs from copies in temp folders, with Repère's main script replaced by a stub that writes a marker: nothing is
# installed, and winget is never reachable (the PATH of the runs that could reach it has none).

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $script:LauncherSource = Join-Path $script:RepereRoot 'Repère.cmd'
    $script:MainName = 'Repere - Recherche PC AD par description.ps1'
    $script:Work = Join-Path ([System.IO.Path]::GetTempPath()) "repere-review-launcher-$PID"
    $null = New-Item -ItemType Directory -Force -Path $script:Work

    # A program that only writes where it is and its arguments to $env:REVIEW_MARKER: what a planted conhost.exe,
    # powershell.exe, choice.exe or winget.exe would run in Repère's place.
    $script:Csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    $script:Marker = Join-Path $script:Work 'Marker.exe'
    if (Test-Path -LiteralPath $script:Csc) {
        $source = Join-Path $script:Work 'Marker.cs'
        Set-Content -LiteralPath $source -Encoding ascii -Value @'
using System; using System.IO;
class P { static int Main(string[] a) {
  string f = Environment.GetEnvironmentVariable("REVIEW_MARKER");
  if (!string.IsNullOrEmpty(f)) File.AppendAllText(f, System.Reflection.Assembly.GetExecutingAssembly().Location + " | " + string.Join(" ", a) + Environment.NewLine);
  return 0; } }
'@
        $null = & $script:Csc -nologo "-out:$script:Marker" $source
    }

    function New-LauncherCopy([string]$Name) {
        # A folder with Repère.cmd and a stub main script, its APPDATA, and a separate current directory.
        $root = Join-Path $script:Work $Name
        $copy = @{ Root = $root; Release = Join-Path $root 'Repere'; Cwd = Join-Path $root 'cwd'; AppData = Join-Path $root 'appdata'
                   Empty = Join-Path $root 'empty'; Planted = Join-Path $root 'planted.txt'; Stub = Join-Path $root 'stub.txt' }
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $copy.Release 'src'), $copy.Cwd, $copy.AppData, $copy.Empty
        Copy-Item -LiteralPath $script:LauncherSource -Destination $copy.Release
        Set-Content -LiteralPath (Join-Path $copy.Release "src\$script:MainName") -Value 'Add-Content -LiteralPath $env:REVIEW_STUB -Value started'
        $copy
    }

    function Invoke-Launcher($Copy, [string]$Arguments, [hashtable]$Environment = @{}) {
        # Repère.cmd run by cmd from $Copy.Cwd, stdin empty; its output and exit code. The environment as a technician's
        # Windows has it: NoDefaultCurrentDirectoryInExePath unset (Windows's default), APPDATA the copy's own.
        $saved = @{}
        $Environment = @{ APPDATA = $Copy.AppData; NoDefaultCurrentDirectoryInExePath = $null; REVIEW_MARKER = $Copy.Planted; REVIEW_STUB = $Copy.Stub } + $Environment
        # $null removes a variable: PowerShell would pass it to SetEnvironmentVariable as '', which cmd takes for set.
        function Set-ReviewVariable([string]$Name, $Value) {
            if ($null -eq $Value) { Remove-Item -LiteralPath "Env:$Name" -ErrorAction SilentlyContinue } else { Set-Item -LiteralPath "Env:$Name" -Value $Value }
        }
        foreach ($name in $Environment.Keys) { $saved[$name] = [Environment]::GetEnvironmentVariable($name); Set-ReviewVariable $name $Environment[$name] }
        Push-Location -LiteralPath $Copy.Cwd
        try {
            $output = cmd.exe /d /c "`"$(Join-Path $Copy.Release 'Repère.cmd')`" $Arguments < nul" 2>&1
            @{ Output = ($output -join "`n"); Exit = $LASTEXITCODE }
        }
        finally {
            Pop-Location
            foreach ($name in $saved.Keys) { Set-ReviewVariable $name $saved[$name] }
        }
    }

    function Wait-File([string[]]$Path, [int]$Seconds = 20) {
        # Until one of them is there (the stub starts through conhost and pwsh, a second or two).
        $until = [datetime]::UtcNow.AddSeconds($Seconds)
        while ([datetime]::UtcNow -lt $until -and -not ($Path | Where-Object { Test-Path -LiteralPath $_ })) { Start-Sleep -Milliseconds 200 }
    }
}

AfterAll {
    if (Test-Path -LiteralPath $script:Work) {
        Get-ChildItem -LiteralPath $script:Work -Recurse -File -Force | ForEach-Object { $_.IsReadOnly = $false }
        Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe 'Repère.cmd runs Windows''s own programs, not those of the current directory' {
    # cmd looks for a bare name (conhost.exe, powershell.exe, choice, winget) in the current directory before the PATH.
    # Started from a console or a shortcut whose « Start in » is a folder someone else can write to, a program planted
    # there would run with the technician's rights.
    It '<Case>' -Skip:(-not (Test-Path -LiteralPath (Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'))) -ForEach @(
        @{ Case = 'conhost.exe, with PowerShell 7.6 found (every launch)'; Planted = @('conhost.exe'); Arguments = '-Domains a.local'; NoPwsh = $false }
        @{ Case = 'powershell.exe, asking the language when PowerShell 7.6 is missing'; Planted = @('powershell.exe'); Arguments = ''; NoPwsh = $true }
        @{ Case = 'choice and winget, offering to install PowerShell 7.6'; Planted = @('choice.exe', 'winget.exe'); Arguments = '-Language en'; NoPwsh = $true }
    ) {
        $copy = New-LauncherCopy ($Planted[0] -replace '\W')
        foreach ($name in $Planted) { Copy-Item -LiteralPath $script:Marker -Destination (Join-Path $copy.Cwd $name) }
        # Without PowerShell 7: only Windows's own folders on the PATH (no winget there), nothing where the MSI and the
        # Store would put it. ProgramW6432 too: Windows gives a new process its value as ProgramFiles.
        $environment = if ($NoPwsh) {
            @{ PATH = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"; LOCALAPPDATA = $copy.Empty; ProgramFiles = $copy.Empty; ProgramW6432 = $copy.Empty }
        } else { @{} }
        $result = Invoke-Launcher $copy $Arguments $environment
        if ($NoPwsh) { $result.Output | Should -BeLike '*PowerShell 7.6*' -Because 'the launcher must ask about the missing PowerShell: it runs those programs only then' }
        if (-not $NoPwsh) { Wait-File $copy.Planted, $copy.Stub }
        $ran = if (Test-Path -LiteralPath $copy.Planted) { (Get-Content -LiteralPath $copy.Planted) -join ' // ' }
        $ran | Should -BeNullOrEmpty -Because 'a program in the current directory must not run in place of Windows''s'
        if (-not $NoPwsh) { Test-Path -LiteralPath $copy.Stub | Should -BeTrue -Because 'Repère (the stub) still starts' }
    }
}

Describe 'Repère.cmd on a folder its user can''t write to' {
    # The zip extracted with Explorer keeps the downloaded mark on every file. In a shared folder the technicians can
    # only read (as it should be), Unblock-File can't remove it, and pwsh -File would refuse the marked script
    # (RemoteSigned, Windows's default) with nothing said, as the console is headless.
    It 'Starts Repère, or says why it can''t' {
        $copy = New-LauncherCopy 'readonly'
        foreach ($file in Get-ChildItem -LiteralPath $copy.Release -Recurse -File) {
            Set-Content -LiteralPath $file.FullName -Stream Zone.Identifier -Value "[ZoneTransfer]`r`nZoneId=3"
            $file.IsReadOnly = $true
        }
        $result = Invoke-Launcher $copy '' @{ PSExecutionPolicyPreference = 'RemoteSigned' }
        Wait-File $copy.Stub 15
        $started = Test-Path -LiteralPath $copy.Stub
        "started=$started exit=$($result.Exit)" | Should -Not -Be 'started=False exit=0' -Because 'Repère must start, or the launcher must say it couldn''t'
    }
}

Describe 'Get-NewerRelease opens only Repère''s own release pages' {
    # The link « Repère x.y.z est disponible : le télécharger » opens html_url, from GitHub's answer or version.json: it
    # must not lead to another repository's releases (someone else's zip).
    It 'Says nothing for a release page of another repository' {
        $release = [pscustomobject]@{ tag_name = 'v9.0.0'; html_url = 'https://github.com/someone-else/Repere/releases/tag/v9.0.0' }
        Get-NewerRelease $release '0.15.1' | Should -BeNullOrEmpty
    }
}

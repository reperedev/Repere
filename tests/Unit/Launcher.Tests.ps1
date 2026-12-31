# Repère.cmd's questions (PowerShell 7.6 missing): the language they're in, as Repère would choose its own, and the same
# text in both. Its :findlanguage run by cmd in a script of its own, with settings of the test's own. And the PowerShell
# it accepts: its :findpwsh run the same way, on stubs that say a version.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSetup.ps1')
    $script:Launcher = Get-Content -LiteralPath (Join-Path $script:RepereRoot 'Repère.cmd') -Raw
    $script:Folder = Join-Path ([System.IO.Path]::GetTempPath()) "repere-launcher-$PID"
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $script:Folder 'Repere')
    $part = $script:Launcher.Substring($script:Launcher.IndexOf(':findlanguage' + "`r`n"))
    Set-Content -LiteralPath (Join-Path $script:Folder 'language.cmd') -Encoding ascii -NoNewline -Value (
        "@echo off`r`nsetlocal`r`ncall :findlanguage %*`r`necho [%REPERE_LANG%]`r`nexit /b 0`r`n`r`n$part")

    function Get-LauncherLanguage([string]$Arguments) {
        $saved = $env:APPDATA
        $env:APPDATA = $script:Folder
        try { (cmd.exe /d /c "`"$(Join-Path $script:Folder 'language.cmd')`" $Arguments") -join '|' }
        finally { $env:APPDATA = $saved }
    }
    function Set-Saved([string]$Json) {
        $path = Join-Path $script:Folder 'Repere\parametres.json'
        Remove-Item -Path (Join-Path $script:Folder 'Repere\*.json')
        if ($Json) { Set-Content -LiteralPath $path -Value $Json -Encoding utf8 }
    }
}

AfterAll { Remove-Item -LiteralPath $script:Folder -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'The language of the launcher''s questions' {
    It '<Case>' -ForEach @(
        @{ Case = '-Language wins over the one saved'; Saved = '{"Language":"fr"}'; Arguments = '-Domains a.local,b.local -Language en'; Expected = '[en]' }
        @{ Case = '-Language in another case, with a colon'; Saved = '{"Language":"en"}'; Arguments = '-language:FR'; Expected = '[fr]' }
        @{ Case = 'the one saved, English'; Saved = '{"MoveRoots":["OU=Café,DC=demo"],"Language":"en"}'; Arguments = '-Domains a.local'; Expected = '[en]' }
        @{ Case = 'the one saved, French'; Saved = '{"Language":"fr"}'; Arguments = ''; Expected = '[fr]' }
        @{ Case = 'a -Language Repère does not have: the one saved'; Saved = '{"Language":"en"}'; Arguments = '-Language de'; Expected = '[en]' }
        @{ Case = 'settings of a Repère without languages: French'; Saved = '{"MoveRoots":[]}'; Arguments = ''; Expected = '[fr]' }
        @{ Case = 'settings that can not be read: French'; Saved = '{ "Language": '; Arguments = ''; Expected = '[fr]' }
    ) {
        Set-Saved $Saved
        Get-LauncherLanguage $Arguments | Should -BeExactly $Expected
    }

    It "Windows's, without settings or as Paramètres says" {
        $windows = if ((Get-UICulture).TwoLetterISOLanguageName -eq 'fr') { '[fr]' } else { '[en]' }
        Set-Saved ''
        Get-LauncherLanguage '' | Should -BeExactly $windows
        Set-Saved '{"Language":""}'
        Get-LauncherLanguage '' | Should -BeExactly $windows
    }
}

Describe 'The PowerShell the launcher accepts' {
    BeforeAll {
        $script:Launch = Join-Path $script:Folder 'launch'
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $script:Launch 'empty'), (Join-Path $script:Launch 'Repere')
        # Without the main script beside it: whatever the launcher finds, no Repère starts.
        Copy-Item -LiteralPath (Join-Path $script:RepereRoot 'Repère.cmd') -Destination $script:Launch
        $script:Kept = Join-Path $script:Launch 'Repere\pwsh.txt'
        $part = $script:Launcher.Substring($script:Launcher.IndexOf("`r`n:findpwsh`r`n"))
        Set-Content -LiteralPath (Join-Path $script:Launch 'find.cmd') -Encoding ascii -NoNewline -Value (
            "@echo off`r`nsetlocal`r`nset `"PWSH_FOUND=`"`r`ncall :findpwsh`r`necho [%PWSH%][%PWSH_FOUND%]`r`nexit /b 0`r`n$part")

        function New-PwshStub([string]$Version) {
            $path = Join-Path $script:Launch "pwsh-$Version.cmd"
            Set-Content -LiteralPath $path -Encoding ascii -Value "@echo PowerShell $Version"
            $path
        }
        function Invoke-Launch([string]$File, [string]$Arguments, [string]$Path) {
            # No other PowerShell in sight, nor winget: only Windows's folders on the PATH, after $Path. ProgramW6432 too:
            # Windows gives a new process its value as ProgramFiles.
            $windows = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
            $empty = Join-Path $script:Launch 'empty'
            $environment = @{ APPDATA = $script:Launch; LOCALAPPDATA = $empty; ProgramFiles = $empty; ProgramW6432 = $empty; PATH = $(if ($Path) { "$Path;$windows" } else { $windows }) }
            $saved = @{}
            foreach ($name in $environment.Keys) { $saved[$name] = [Environment]::GetEnvironmentVariable($name); Set-Item -LiteralPath "Env:$name" -Value $environment[$name] }
            try { (cmd.exe /d /c "`"$(Join-Path $script:Launch $File)`" $Arguments < nul") -join '|' }
            finally { foreach ($name in $saved.Keys) { Set-Item -LiteralPath "Env:$name" -Value $saved[$name] } }
        }
    }

    It '<Version>: <Case>' -ForEach @(
        @{ Version = '7.4.16'; Case = 'too old'; Accepted = $false }
        @{ Version = '7.5.13'; Case = 'too old'; Accepted = $false }
        @{ Version = '7.6.0'; Case = 'accepted'; Accepted = $true }
        @{ Version = '7.6.10'; Case = 'accepted'; Accepted = $true }
        @{ Version = '7.7.1'; Case = 'accepted'; Accepted = $true }
        @{ Version = '7.10.0'; Case = 'accepted'; Accepted = $true }
        @{ Version = '8.0.0'; Case = 'accepted'; Accepted = $true }
    ) {
        $stub = New-PwshStub $Version
        Set-Content -LiteralPath $script:Kept -Encoding ascii -Value $stub
        Invoke-Launch 'find.cmd' | Should -BeExactly $(if ($Accepted) { "[$stub][]" } else { "[][$Version]" })
    }

    It 'Remembers the one it accepted, and doesn''t ask its version again' {
        $stub = New-PwshStub '7.6.10'
        Set-Content -LiteralPath $script:Kept -Encoding ascii -Value $stub
        Invoke-Launch 'find.cmd' | Should -BeExactly "[$stub][]"
        # The same size and date, another version: only asking it would tell.
        $date = (Get-Item -LiteralPath $stub).LastWriteTime
        Set-Content -LiteralPath $stub -Encoding ascii -Value '@echo PowerShell 7.1.10'
        (Get-Item -LiteralPath $stub).LastWriteTime = $date
        Invoke-Launch 'find.cmd' | Should -BeExactly "[$stub][]"
    }

    It 'Asks again the version of one remembered by a launcher that accepted 7.5, and takes the next one' {
        $stub = New-PwshStub '7.5.13'
        # Its path, date and size, as that launcher kept them.
        Set-Content -LiteralPath $script:Kept -Encoding ascii -Value (cmd.exe /d /c "for %f in (`"$stub`") do @echo %~ff*%~tf*%~zf")
        $here = (Get-Process -Id $PID).Path
        # Not -BeExactly: this process's path may say pwsh.EXE.
        Invoke-Launch 'find.cmd' -Path (Split-Path $here) | Should -Be "[$here][7.5.13]"
    }

    It 'Says which it needs and which is installed: <Language>' -ForEach @(
        @{ Language = 'fr'; Expected = '*Repere demande PowerShell 7.6 ou plus recent (installe : 7.5.13).*Installez PowerShell 7.6 ou plus recent, puis relancez Repere :*' }
        @{ Language = 'en'; Expected = '*Repere requires PowerShell 7.6 or later (installed: 7.5.13).*Install PowerShell 7.6 or later, then start Repere again:*' }
    ) {
        Set-Content -LiteralPath $script:Kept -Encoding ascii -Value (New-PwshStub '7.5.13')
        Invoke-Launch 'Repère.cmd' "-Language $Language" | Should -BeLike $Expected
        $LASTEXITCODE | Should -Be 1
    }
}

Describe 'The launcher''s text' {
    It 'Has the same texts in French and in English, and only ASCII, which any console shows' {
        $names = @([regex]::Matches($script:Launcher, '(?m)^set "(TEXT_\w+)=') | ForEach-Object { $_.Groups[1].Value })
        $names.Count | Should -BeGreaterThan 0
        @($names | Group-Object | Where-Object Count -NE 2).Name | Should -BeNullOrEmpty
        $used = @([regex]::Matches($script:Launcher, '%(TEXT_\w+)%') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $used | Should -Be @($names | Sort-Object -Unique)
        $script:Launcher | Should -Not -Match '[^\x00-\x7F]'
    }
}

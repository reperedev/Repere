# tests\TestMap.psd1, which Test-Changed.ps1 reads to run only the tests of what changed: every file of src has its
# entry, every name it gives is a unit test file or a UI session that exists, and every unit test file is run for at
# least one file. Then what Test-Changed.ps1 picks for a few changes (-List: it runs nothing).

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSetup.ps1')
    $script:Map = Import-PowerShellDataFile (Join-Path $script:RepereRoot 'tests\TestMap.psd1')
    $script:Runner = Join-Path $script:RepereRoot 'tests\Test-Changed.ps1'
    $script:UnitNames = @(Get-ChildItem (Join-Path $script:RepereRoot 'tests\Unit') -Filter *.Tests.ps1 | ForEach-Object { $_.Name -replace '\.Tests\.ps1$' })

    # The UI sessions, as Test-RepereUI.ps1's -Only accepts them.
    $ui = Get-RepereScriptAst (Join-Path $script:RepereRoot 'tests\Test-RepereUI.ps1')
    $only = $ui.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'Only' }
    $script:Sessions = @(($only.Attributes | Where-Object { $_.TypeName.Name -eq 'ValidateSet' }).PositionalArguments.Value)

    function Get-Picked([string[]]$Path) { & $script:Runner -Path $Path -List }
}

Describe 'TestMap.psd1' {
    It 'Has an entry for every file of src that holds code' {
        $files = @(Get-ChildItem $script:RepereSource -Recurse -Include *.ps1, *.psm1, *.psd1 | ForEach-Object {
            [System.IO.Path]::GetRelativePath($script:RepereRoot, $_.FullName) -replace '\\', '/'
        })
        $files.Count | Should -BeGreaterThan 30
        @($files | Where-Object { -not $script:Map.Files.ContainsKey($_) }) | Should -BeNullOrEmpty -Because 'each needs its entry in tests\TestMap.psd1'
    }

    It 'Has only entries for files that exist' {
        @($script:Map.Files.Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $script:RepereRoot $_)) }) | Should -BeNullOrEmpty
    }

    It 'Names only unit test files that exist' {
        $named = @($script:Map.Always) + @($script:Map.Files.Values | ForEach-Object { @($_.Unit) }) | Where-Object { $_ -and $_ -ne '*' }
        @($named | Where-Object { $_ -notin $script:UnitNames } | Sort-Object -Unique) | Should -BeNullOrEmpty
    }

    It 'Names only UI sessions that Test-RepereUI.ps1 has' {
        $script:Sessions.Count | Should -BeGreaterThan 20
        $named = @($script:Map.Files.Values | ForEach-Object { @($_.UI) }) | Where-Object { $_ -and $_ -ne '*' }
        @($named | Where-Object { $_ -notin $script:Sessions } | Sort-Object -Unique) | Should -BeNullOrEmpty
    }

    It 'Runs every unit test file for at least one file' {
        $named = @($script:Map.Always) + @($script:Map.Files.Values | ForEach-Object { @($_.Unit) })
        @($script:UnitNames | Where-Object { $_ -notin $named }) | Should -BeNullOrEmpty -Because 'a test no file runs is only run by a full run'
    }

    It 'Gives every entry both a Unit and a UI list' {
        foreach ($file in $script:Map.Files.Keys) {
            $script:Map.Files[$file].Keys | Sort-Object | Should -Be 'UI', 'Unit' -Because $file
        }
    }
}

Describe 'Test-Changed.ps1 -List: what it picks' {
    It 'Picks the tests of a file, and the ones always run' {
        $picked = Get-Picked 'src/RestartDialog.ps1'
        $picked.Unit | Should -Be 'Language', 'Restart', 'StaticChecks', 'TestMap'
        $picked.UI | Should -Be 'Restart', 'SettingsSave'
        $picked.Unmapped | Should -BeNullOrEmpty
    }

    It 'Takes a Windows path, relative or full' {
        (Get-Picked 'src\RestartDialog.ps1').Files | Should -Be @('src/RestartDialog.ps1')
        (Get-Picked (Join-Path $script:RepereSource 'RestartDialog.ps1')).Files | Should -Be @('src/RestartDialog.ps1')
    }

    It 'Joins the tests of several files, each once' {
        $picked = Get-Picked 'src/LapsDialog.ps1', 'src/ComputerActions.ps1'
        @($picked.Unit | Where-Object { $_ -eq 'Laps' }) | Should -HaveCount 1
        $picked.Unit | Should -Contain 'ComputerWrite'
        $picked.UI | Should -Contain 'CopyButton'
        $picked.UI | Should -Contain 'Safeguards'
    }

    It 'Runs a test file that changed, and those always run' {
        (Get-Picked 'tests/Unit/Laps.Tests.ps1').Unit | Should -Be 'Language', 'Laps', 'StaticChecks', 'TestMap'
    }

    It 'Runs every unit test, and the whole UI suite, for a file everything goes through' {
        $picked = Get-Picked 'src/FakeAD/FakeAD.psm1'
        $picked.Unit.Count | Should -Be $script:UnitNames.Count
        $picked.UI | Should -Be @('*')
    }

    It 'Runs every unit test for a file of src the map does not have, and says which' {
        $picked = Get-Picked 'src/Nouveau.ps1'
        $picked.Unmapped | Should -Be @('src/Nouveau.ps1')
        $picked.Unit.Count | Should -Be $script:UnitNames.Count
    }

    It 'Runs nothing for the documentation' {
        $picked = Get-Picked 'docs/fr/guide.md', 'README.md'
        $picked.Unit | Should -BeNullOrEmpty
        $picked.UI | Should -BeNullOrEmpty
    }

    It 'Refuses a -Base git does not know, rather than saying nothing changed' {
        { & $script:Runner -Base 'refs/heads/pas-de-branche-de-ce-nom' -List } | Should -Throw '*pas-de-branche-de-ce-nom*'
    }
}

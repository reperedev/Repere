# tests\TestMap.psd1, which Test-Changed.ps1 reads to run only the tests of what changed: every file of src has its
# entry, every name it gives is a unit test file or a UI session that exists, and every unit test file is run for at
# least one file. Then what Test-Changed.ps1 picks for a few changes (-List: it runs nothing).

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSetup.ps1')
    $script:Map = Import-PowerShellDataFile (Join-Path $script:RepereRoot 'tests\TestMap.psd1')
    $script:Runner = Join-Path $script:RepereRoot 'tests\Test-Changed.ps1'
    $script:UnitNames = @(Get-ChildItem (Join-Path $script:RepereRoot 'tests\Unit') -Filter *.Tests.ps1 | ForEach-Object { $_.Name -replace '\.Tests\.ps1$' })

    # The UI sessions, as Test-RepereUI.ps1's -Only accepts them (UISessions.psd1), and those it defines
    # ($sessionRun['<name>'] = { … }).
    $script:UIRunner = Join-Path $script:RepereRoot 'tests\Test-RepereUI.ps1'
    $script:SessionTable = @((Import-PowerShellDataFile (Join-Path $script:RepereRoot 'tests\UISessions.psd1')).Sessions)
    $script:Sessions = @($script:SessionTable | ForEach-Object { $_.Name })
    $ui = Get-RepereScriptAst $script:UIRunner
    $script:SessionsDefined = @($ui.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left -is [System.Management.Automation.Language.IndexExpressionAst] -and
                $node.Left.Target.Extent.Text -eq '$sessionRun'
            }, $true) | ForEach-Object { $_.Left.Index.Value })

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

Describe 'UISessions.psd1: the sessions of Test-RepereUI.ps1' {
    It 'Lists each session Test-RepereUI.ps1 defines, once, and only those' {
        @($script:Sessions | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name) | Should -BeNullOrEmpty
        ($script:SessionsDefined | Sort-Object) -join ', ' | Should -BeExactly (($script:Sessions | Sort-Object) -join ', ')
    }

    It 'Gives each a duration, and a Within that is another session' {
        foreach ($session in $script:SessionTable) {
            [double]$session.Seconds | Should -BeGreaterThan 0 -Because $session.Name
            if ($session.Within) { $script:Sessions | Should -Contain $session.Within -Because $session.Name }
            if ($session.Within) { $session.Within | Should -Not -Be $session.Name }
        }
    }

    It 'Runs each session once over the shards, without those another one runs (-List)' {
        $all = @(& $script:UIRunner -List)
        $within = @($script:SessionTable | Where-Object Within | ForEach-Object { $_.Name })
        $all | Should -Be @($script:Sessions | Where-Object { $_ -notin $within })
        $sharded = @(foreach ($number in 1..4) { & $script:UIRunner -List -Shard "$number/4" })
        ($sharded | Sort-Object) -join ', ' | Should -BeExactly (($all | Sort-Object) -join ', ')
    }

    It 'Balances the shards: none takes longer than another by more than its longest session' {
        $seconds = @{}
        foreach ($session in $script:SessionTable) { $seconds[$session.Name] = [double]$session.Seconds }
        $loads = @(foreach ($number in 1..4) { (@(& $script:UIRunner -List -Shard "$number/4") | ForEach-Object { $seconds[$_] } | Measure-Object -Sum).Sum })
        $longest = ($seconds.Values | Measure-Object -Maximum).Maximum
        ($loads | Measure-Object -Maximum).Maximum - ($loads | Measure-Object -Minimum).Minimum | Should -BeLessOrEqual $longest
    }

    It 'Shares a few sessions among the shards, and runs one alone that another would run (-Only)' {
        $picked = @(foreach ($number in 1..4) { & $script:UIRunner -List -Only 'Restart', 'SettingsSave', 'Specs' -Shard "$number/4" })
        ($picked | Sort-Object) -join ', ' | Should -BeExactly 'Restart, SettingsSave, Specs'
        @(& $script:UIRunner -List -Only 'Actions', 'Specs') | Should -Be @('Actions')
    }

    It 'Refuses a session it does not have' {
        { & $script:UIRunner -List -Only 'PasUneSession' } | Should -Throw '*PasUneSession*'
    }
}

Describe 'The CI workflow (.github\workflows\lint.yml)' {
    BeforeAll {
        $script:Workflow = @(Get-Content -LiteralPath (Join-Path $script:RepereRoot '.github\workflows\lint.yml') -Encoding utf8)
    }

    It 'Pins each action to a commit, its version beside it' {
        $uses = @($script:Workflow | Where-Object { $_ -match '^\s*(-\s+)?uses:' })
        $uses.Count | Should -BeGreaterThan 3
        @($uses | Where-Object { $_ -notmatch 'uses: [\w.-]+/[\w.-]+@[0-9a-f]{40} # v\d+\.\d+\.\d+$' }) | Should -BeNullOrEmpty
    }

    It 'Runs on images of a fixed version' {
        @($script:Workflow | Where-Object { $_ -match '^\s*runs-on:' -and $_ -match 'latest' }) | Should -BeNullOrEmpty
    }

    It 'Runs the UI tests in strict mode, in as many shards as its matrix has' {
        $shards = [regex]::Match(($script:Workflow -join "`n"), 'shard: \[([\d, ]+)\]').Groups[1].Value -split ',\s*'
        $run = @($script:Workflow | Where-Object { $_ -match 'Test-RepereUI\.ps1 -Strict' })
        $run | Should -HaveCount 1
        @($script:Workflow | Where-Object { $_ -match "-Shard `"\`$env:SHARD/$($shards.Count)`"" }) | Should -HaveCount 1
    }
}

Describe 'Test-Changed.ps1 -List: what it picks' {
    It 'Picks the tests of a file, and the ones always run' {
        $picked = Get-Picked 'src/RestartDialog.ps1'
        $picked.Unit | Should -Be 'Language', 'Restart', 'StaticChecks', 'TestMap'
        $picked.UI | Should -Be 'Restart', 'SettingsSave'
        $picked.Unmapped | Should -BeNullOrEmpty
    }

    It 'With -Quick, picks only the ones always run, and none when nothing of Repère changed' {
        $quick = & $script:Runner -Path 'src/RestartDialog.ps1', 'src/FakeAD/FakeAD.psm1' -Quick -List
        $quick.Unit | Should -Be @($script:Map.Always | Sort-Object)
        $quick.UI | Should -BeNullOrEmpty
        (& $script:Runner -Path 'README.md' -Quick -List).Unit | Should -BeNullOrEmpty
    }

    It 'Is what the pre-push hook runs, with -Quick; the hook has the LF line endings sh needs' {
        $hook = [System.IO.File]::ReadAllText((Join-Path $script:RepereRoot '.githooks\pre-push'))
        $hook | Should -Match 'tests/Test-Changed\.ps1 -Quick'
        $hook | Should -Not -Match "`r"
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

    It 'Runs every test, unit and UI, for a file of src the map does not have, and says which' {
        $picked = Get-Picked 'src/Nouveau.ps1'
        $picked.Unmapped | Should -Be @('src/Nouveau.ps1')
        $picked.Unit.Count | Should -Be $script:UnitNames.Count
        $picked.UI | Should -Be @('*')
    }

    It 'Gives the UI sessions in the order a run goes through them' {
        (Get-Picked 'src/SpecsWindow.ps1').UI | Should -Be 'SpecsDelay', 'WinRMError', 'Specs', 'SpecsSccm'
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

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

    # The jobs of CI's matrices, by the job's name in lint.yml.
    $script:WorkflowText = (Get-Content -LiteralPath (Join-Path $script:RepereRoot '.github\workflows\lint.yml') -Encoding utf8) -join "`n"
    function Get-ShardList([string]$Job) {
        $text = [regex]::Match($script:WorkflowText, "(?ms)^  $($Job):\n.*?(?=^  \S|\z)").Value
        @([regex]::Match($text, 'shard: \[([\d, ]+)\]').Groups[1].Value -split ',\s*' | ForEach-Object { [int]$_ })
    }
    $script:UIShards = (Get-ShardList 'ui-shard').Count
    $script:UnitShards = (Get-ShardList 'unit-shard').Count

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
        $sharded = @(foreach ($number in 1..$script:UIShards) { & $script:UIRunner -List -Shard "$number/$script:UIShards" })
        ($sharded | Sort-Object) -join ', ' | Should -BeExactly (($all | Sort-Object) -join ', ')
    }

    It 'Balances the shards: none takes longer than another by more than its longest session' {
        $seconds = @{}
        foreach ($session in $script:SessionTable) { $seconds[$session.Name] = [double]$session.Seconds }
        $loads = @(foreach ($number in 1..$script:UIShards) { (@(& $script:UIRunner -List -Shard "$number/$script:UIShards") | ForEach-Object { $seconds[$_] } | Measure-Object -Sum).Sum })
        $longest = ($seconds.Values | Measure-Object -Maximum).Maximum
        ($loads | Measure-Object -Maximum).Maximum - ($loads | Measure-Object -Minimum).Minimum | Should -BeLessOrEqual $longest
    }

    It 'Shares a few sessions among the shards, and runs one alone that another would run (-Only)' {
        $picked = @(foreach ($number in 1..$script:UIShards) { & $script:UIRunner -List -Only 'Restart', 'SettingsSave', 'Specs' -Shard "$number/$script:UIShards" })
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

    It 'Runs the UI tests in strict mode' {
        @($script:Workflow | Where-Object { $_ -match 'Test-RepereUI\.ps1 -Strict' }) | Should -HaveCount 1
    }

    It 'Numbers the shards of <_> from 1, and gives each its number and their count' -ForEach 'unit-shard', 'ui-shard' {
        $shards = Get-ShardList $_
        $shards.Count | Should -BeGreaterThan 1
        $shards | Should -Be @(1..$shards.Count)
        $script:WorkflowText | Should -Match "(?ms)^  $($_):\n((?!^  \S).)*SHARD: \$\{\{ matrix\.shard \}\}/\$\{\{ strategy\.job-total \}\}"
    }

    It 'Keeps the check <Check> branch protection asks for: failed unless every shard of <Shards> passed' -ForEach @(
        @{ Check = 'unit-tests'; Shards = 'unit-shard' }
        @{ Check = 'ui-tests'; Shards = 'ui-shard' }
    ) {
        $job = [regex]::Match($script:WorkflowText, "(?ms)^  $($Check):\n.*?(?=^  \S|\z)").Value
        $job | Should -Match "needs: $Shards\n"
        $job | Should -Match 'if: \$\{\{ !cancelled\(\) \}\}'
        $job | Should -Match "RESULT: \$\{\{ needs\.$Shards\.result \}\}"
        $job | Should -Match 'test "\$RESULT" = success'
    }
}

Describe 'Get-UnitShard.ps1: the unit tests of each CI job' {
    BeforeAll { $script:Sharer = Join-Path $script:RepereRoot 'tests\Get-UnitShard.ps1' }

    It 'Gives every unit test file to one job, and each job some' {
        $shared = @(foreach ($number in 1..$script:UnitShards) {
                $files = @(& $script:Sharer -Shard "$number/$script:UnitShards")
                $files.Count | Should -BeGreaterThan 0
                $files
            })
        @($shared | ForEach-Object { (Split-Path $_ -Leaf) -replace '\.Tests\.ps1$' } | Sort-Object) | Should -Be @($script:UnitNames | Sort-Object)
    }

    It 'Has durations only for files that exist' {
        $table = (Get-RepereScriptAst $script:Sharer).Find({ param($node) $node -is [System.Management.Automation.Language.HashtableAst] }, $true)
        $table.KeyValuePairs.Count | Should -BeGreaterThan 10
        @($table.KeyValuePairs | ForEach-Object { $_.Item1.Value } | Where-Object { $_ -notin $script:UnitNames }) | Should -BeNullOrEmpty
    }

    It 'Refuses a shard past the last' {
        { & $script:Sharer -Shard '4/3' } | Should -Throw '*no shard 4 of 3*'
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

    It 'Runs every test for an image or a font of src' -ForEach 'src/compass.png', 'src/compass.ico', 'src/fonts/Inter[opsz,wght].ttf' {
        $picked = Get-Picked $_
        $picked.Unmapped | Should -Be @($_)
        $picked.Unit.Count | Should -Be $script:UnitNames.Count
        $picked.UI | Should -Be @('*')
    }

    It 'Runs every UI session for Test-RepereUI.ps1 given with -Path: nothing says what changed in it' {
        $picked = Get-Picked 'tests/Test-RepereUI.ps1'
        $picked.UI | Should -Be @('*')
        $picked.UIWhy | Should -Match 'every session'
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

Describe 'UISelection.ps1: the sessions a change to Test-RepereUI.ps1 goes through' {
    BeforeAll {
        . (Join-Path $script:RepereRoot 'tests\UISelection.ps1')
        $script:Sample = @'
param([switch]$List)
$sessionRun = @{}
function Start-App { 'start' }
function Stop-App { 'stop' }
function Find-Row { 'row' }
# About the users.
function Test-User { Find-Row; 'user' }
function Test-Group { & 'Find-Row'; 'group' }
function Test-Theme { 'theme' }
function Test-Alone { 'alone' }
try {
    $sessionRun['User'] = { Start-App; Test-User }
    $sessionRun['Group'] = { Start-App; Test-Group }
    $sessionRun['Theme'] = { Start-App; Test-Theme }
    foreach ($name in $sessionRun.Keys) { . $sessionRun[$name] }
}
finally { Stop-App }
'@ -replace "`r`n", "`n"
        function Get-Selected([string]$Old, [string]$New) {
            $script:Sample.Contains($Old) | Should -BeTrue -Because 'the sample holds what the case replaces'
            Select-UISession $script:Sample $script:Sample.Replace($Old, $New)
        }
    }

    It '<Case>' -ForEach @(
        @{ Case = 'A test function: its session'; Old = "'theme'"; New = "'other'"; Expected = 'Theme' }
        @{ Case = 'A function two sessions reach through others, one by its name in a string'; Old = "'row'"; New = "'other'"; Expected = 'Group, User' }
        @{ Case = 'A function every session calls'; Old = "'start'"; New = "'other'"; Expected = 'Group, Theme, User' }
        @{ Case = 'A session''s own block'; Old = 'Start-App; Test-User'; New = 'Start-App; Test-User; 1'; Expected = 'User' }
        @{ Case = 'A session added'; Old = "    foreach"; New = "    `$sessionRun['New'] = { Start-App }`n    foreach"; Expected = 'New' }
        @{ Case = 'A session removed: nothing to run'; Old = "    `$sessionRun['Theme'] = { Start-App; Test-Theme }`n"; New = ''; Expected = '' }
        @{ Case = 'A function removed, with its call'; Old = "Find-Row; 'user'"; New = "'user'"; Expected = 'User' }
        @{ Case = 'A comment, blank lines and spacing'; Old = '# About the users.'; New = "# Other words.`n`n"; Expected = '' }
        @{ Case = 'A comment inside a function'; Old = "{ 'theme' }"; New = "{ 'theme' <# why #> }"; Expected = '' }
        @{ Case = 'A # inside a string is no comment'; Old = "'theme'"; New = "'theme # 2'"; Expected = 'Theme' }
        @{ Case = 'Only the case of a text'; Old = "'theme'"; New = "'Theme'"; Expected = 'Theme' }
        @{ Case = 'A function the script itself calls: every session'; Old = "'stop'"; New = "'other'"; Expected = '*' }
        @{ Case = 'A parameter: every session'; Old = 'param([switch]$List)'; New = 'param([switch]$List, $Other)'; Expected = '*' }
        @{ Case = 'The sessions'' loop: every session'; Old = '. $sessionRun[$name]'; New = '& $sessionRun[$name]'; Expected = '*' }
        @{ Case = 'A function no session calls: every session'; Old = "'alone'"; New = "'other'"; Expected = '*' }
        @{ Case = 'A file that doesn''t parse: every session'; Old = "'alone' }"; New = "'alone'"; Expected = '*' }
    ) {
        $selected = Get-Selected $Old $New
        $selected.Sessions -join ', ' | Should -BeExactly $Expected
        $selected.Why | Should -Not -BeNullOrEmpty
    }

    It 'Runs nothing for other line endings' {
        (Select-UISession $script:Sample $script:Sample.Replace("`n", "`r`n")).Sessions | Should -BeNullOrEmpty
    }

    It 'Finds every session of the real file, and tells a page''s test from what all of them use' {
        $code = [System.IO.File]::ReadAllText($script:UIRunner)
        @((Get-UITestPart $code).Sessions.Keys | Sort-Object) | Should -Be @($script:Sessions | Sort-Object)
        $edit = { param($name) $code -replace "(?m)^function $name\b[^{\r\n]*\{", "`$0 `$null = 'edited';" }
        (Select-UISession $code (& $edit 'Test-DhcpPage')).Sessions | Should -Be @('DhcpPage')
        (Select-UISession $code (& $edit 'Stop-App')).Sessions | Should -Be @('*')
        # Every session starts Repère, those that try its start in other ways too.
        (Select-UISession $code (& $edit 'Start-App')).Sessions.Count | Should -BeGreaterThan 30
    }
}

Describe 'Test-Changed.ps1 -List, in a repository of its own' {
    It 'Compares Test-RepereUI.ps1 with where the branch left -Base, committed or not' {
        $folder = Join-Path $TestDrive 'repo'
        $null = New-Item -ItemType Directory -Path (Join-Path $folder 'tests\Unit') -Force
        foreach ($name in 'Test-Changed.ps1', 'UISelection.ps1', 'TestMap.psd1', 'UISessions.psd1', 'Test-RepereUI.ps1') {
            Copy-Item -LiteralPath (Join-Path $script:RepereRoot "tests\$name") -Destination (Join-Path $folder 'tests')
        }
        $git = { & git -C $folder -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath= @args 2>&1 | Out-Null; $LASTEXITCODE | Should -Be 0 }
        # First without the file, then with it.
        & $git init -b without
        & $git add tests/TestMap.psd1
        & $git commit -m without
        & $git checkout -b start
        & $git add .
        & $git commit -m start
        & $git checkout -b work
        $file = Join-Path $folder 'tests\Test-RepereUI.ps1'
        $code = [System.IO.File]::ReadAllText($file)
        [System.IO.File]::WriteAllText($file, ($code -replace '(?m)^function Test-DhcpPage\b[^{\r\n]*\{', "`$0 `$null = 'é';"), [System.Text.UTF8Encoding]::new($true))
        $runner = Join-Path $folder 'tests\Test-Changed.ps1'
        (& $runner -Base start -List).UI | Should -Be @('DhcpPage')
        & $git commit -a -m work
        $picked = & $runner -Base start -List
        $picked.UI | Should -Be @('DhcpPage')
        $picked.UIWhy | Should -Be @('Test-DhcpPage changed: DhcpPage')
        # Nothing to compare with.
        (& $runner -Base without -List).UI | Should -Be @('*')
    }
}

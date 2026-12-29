# Static checks over the repo's own files (StaticAnalysis.ps1), for mistakes it has made: how its files are encoded,
# and names that collide because PowerShell ignores their case. First the checks on samples of those mistakes, then on
# the repo.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'TestSetup.ps1')
    . (Join-Path $PSScriptRoot 'StaticAnalysis.ps1')
    $script:SourceFiles = @(Get-RepereSourcePath | ForEach-Object { @{ Path = $_; Name = $_.Substring($script:RepereRoot.Length + 1) } })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSetup.ps1')
    . (Join-Path $PSScriptRoot 'StaticAnalysis.ps1')
    # The main script and every file it dot-sources share one scope.
    $script:SharedScripts = @(@($script:RepereMainScript) + @(Get-RepereDotSourcedPath -Recurse) | ForEach-Object { Get-ParsedScript $_ })

    # Script variables that several of those files set on purpose, in the same case, each with why (lower case).
    $script:SharedVariables = @(
        # The OUs Déplacer vers… offers: the main script reads them (-MoveRoots, or parametres.json), Paramètres
        # (SettingsWindow.ps1, Set-MoveRoot) changes them.
        'moverootlist'
        # The language chosen in Paramètres: Language.ps1 reads it as Repère starts, Paramètres › Apparence (Theme.ps1)
        # changes it.
        'languagechoice'
    )

    # Parameters overwritten under another case and accepted, each a « Function:variable »: none.
    $script:OverwrittenParameters = @()

    # What a screen reader can't say yet, from before these checks: how many in each file. A new one fails, and so does a
    # number left as it was once some are fixed: lower it with them, until the file leaves the list.
    $script:UnnamedButtons = @{}
    $script:UnnamedColumns = @{}
}

Describe 'The checks, on samples of the mistakes' {
    It 'Find-EncodingProblem: <Case>' -ForEach @(
        @{ Case = 'one byte order mark and CRLF'; Bytes = [byte[]](0xEF, 0xBB, 0xBF, 0x23, 0x0D, 0x0A, 0x31, 0x0D, 0x0A); Expected = $null }
        @{ Case = 'no byte order mark'; Bytes = [byte[]](0x23, 0x0D, 0x0A); Expected = 'a.ps1: no UTF-8 byte order mark' }
        @{ Case = 'a byte order mark written twice'; Bytes = [byte[]](0xEF, 0xBB, 0xBF, 0xEF, 0xBB, 0xBF, 0x23, 0x0D, 0x0A); Expected = 'a.ps1: byte order mark written twice' }
        @{ Case = 'an LF alone, line 2'; Bytes = [byte[]](0xEF, 0xBB, 0xBF, 0x23, 0x0D, 0x0A, 0x31, 0x0A); Expected = 'a.ps1:2 LF without CR' }
        @{ Case = 'a CR alone'; Bytes = [byte[]](0xEF, 0xBB, 0xBF, 0x23, 0x0D, 0x31); Expected = 'a.ps1:1 CR without LF' }
    ) {
        Find-EncodingProblem 'a.ps1' $Bytes | Should -Be $Expected
    }

    It 'Find-DuplicateFunction: a function defined again in another file, in another case' {
        $one = ConvertTo-ParsedScript 'One.ps1' "function Get-DomainOfDN { }`nfunction Get-Other { }"
        $two = ConvertTo-ParsedScript 'Two.ps1' 'function get-domainofdn { }'
        Find-DuplicateFunction $one, $two | Should -BeExactly 'Get-DomainOfDN / get-domainofdn defined 2 times: One.ps1:1, Two.ps1:1'
        Find-DuplicateFunction $one | Should -BeNullOrEmpty
    }

    It 'Find-FakeParameterGap: a parameter the fake command doesn''t have' {
        $fake = ConvertTo-ParsedScript 'Fake.psm1' 'function Get-CimInstance { [CmdletBinding()] param([string]$ClassName) }'
        $code = ConvertTo-ParsedScript 'Sample.ps1' "Get-CimInstance -ClassName A -ErrorAction Stop`nGet-CimInstance A -Property B`nGet-Other -Property C"
        Find-FakeParameterGap $fake $code | Should -BeExactly 'Sample.ps1:2: Get-CimInstance -Property, which Fake.psm1''s doesn''t have'
    }

    It 'Find-ScriptVariableClash: $script:BackgroundTimer replaced by $backgroundTimer of another file' {
        $background = ConvertTo-ParsedScript 'Background.ps1' '$script:BackgroundTimer = [System.Windows.Threading.DispatcherTimer]::new()'
        $main = ConvertTo-ParsedScript 'Main.ps1' "if (`$true) {`n    `$backgroundTimer = [System.Windows.Threading.DispatcherTimer]::new()`n}"
        Find-ScriptVariableClash $background, $main | Should -BeExactly '$BackgroundTimer / $backgroundTimer set in several files: Background.ps1:1, Main.ps1:2'
    }

    It 'Find-ScriptVariableClash: the same name, a dot-sourced script parameter, and the allowlist' {
        $one = ConvertTo-ParsedScript 'One.ps1' 'param([string]$ComputerName = ".")'
        $two = ConvertTo-ParsedScript 'Two.ps1' 'function Set-Target { $script:ComputerName = "PC-1" }'
        Find-ScriptVariableClash $one, $two | Should -BeExactly '$ComputerName set in several files: One.ps1:1, Two.ps1:1'
        Find-ScriptVariableClash $one, $two -Allowed 'computername' | Should -BeNullOrEmpty
    }

    It 'Find-ScriptVariableClash: not the variables of a function or a script block' {
        $one = ConvertTo-ParsedScript 'One.ps1' '$results = @{}'
        $two = ConvertTo-ParsedScript 'Two.ps1' "function Get-Result { `$results = 1 }`n`$button.Add_Click({ `$results = 2 })`n`$job = { `$Results = 3 }"
        Find-ScriptVariableClash $one, $two | Should -BeNullOrEmpty
    }

    It 'Find-ParameterCaseAssignment: <Case>' -ForEach @(
        @{ Case = 'a parameter $Inherited overwritten by $inherited'; Code = 'function Get-ObjectGroup($Object, $Inherited) { $inherited = Read-TokenGroup }'
           Expected = 'Sample.ps1:1: $inherited overwrites the parameter $Inherited of Get-ObjectGroup' }
        @{ Case = 'in a param block, by a foreach'; Code = "function Get-Row {`n    param([string[]]`$Keys)`n    foreach (`$keys in 1) { }`n}"
           Expected = 'Sample.ps1:3: $keys overwrites the parameter $Keys of Get-Row' }
        @{ Case = 'in a script block with parameters'; Code = "`$readMany = {`n    param([string[]]`$Keys)`n    `$keys = @()`n}"
           Expected = 'Sample.ps1:3: $keys overwrites the parameter $Keys of script block at line 1' }
        @{ Case = 'in ForEach-Object, which runs in the same scope'; Code = 'function Get-Row($Row) { 1, 2 | ForEach-Object { $row = $_ } }'
           Expected = 'Sample.ps1:1: $row overwrites the parameter $Row of Get-Row' }
        @{ Case = 'the parameter in its own case'; Code = 'function Get-Row([string]$Filter) { $Filter = $Filter.Trim() }'; Expected = $null }
        @{ Case = 'an event handler, which has its own scope'; Code = 'function Show-Row($State) { $button.Add_Click({ param($b) $state = $b.Tag }) }'; Expected = $null }
        @{ Case = 'a nested function with its own parameter'; Code = 'function Show-Row($State) { function Get-Inner($state) { $state = 1 } }'; Expected = $null }
        @{ Case = 'a script block called with &'; Code = 'function Get-Row($Row) { & { $row = 1 } }'; Expected = $null }
        @{ Case = 'the allowlist'; Code = 'function Get-Row($Row) { $row = 1 }'; Allowed = 'Get-Row:row'; Expected = $null }
    ) {
        Find-ParameterCaseAssignment (ConvertTo-ParsedScript 'Sample.ps1' $Code) $Allowed | Should -Be $Expected
    }

    It 'Find-DispatcherStringArgument: <Case>' -ForEach @(
        @{ Case = 'a priority as a string'; Code = "`$d.Dispatcher.BeginInvoke([Action]{ Get-Row }, 'Input')"
           Expected = 'Sample.ps1:1: BeginInvoke given a string after its delegate; a priority must be a DispatcherPriority' }
        @{ Case = 'a DispatcherPriority'; Code = '$d.Dispatcher.BeginInvoke([Action]{ Get-Row }, [System.Windows.Threading.DispatcherPriority]::Input)'; Expected = $null }
        @{ Case = 'a delegate alone'; Code = '$d.Dispatcher.BeginInvoke([Action]{ Get-Row })'; Expected = $null }
        @{ Case = 'another method''s strings'; Code = "`$list.Insert(0, 'x')"; Expected = $null }
    ) {
        Find-DispatcherStringArgument (ConvertTo-ParsedScript 'Sample.ps1' $Code) | Should -Be $Expected
    }

    It 'Find-ClipboardCommand: Set-Clipboard, not Set-ClipboardText nor a comment' {
        $code = "# Set-Clipboard`nif (Set-ClipboardText `$a) { }`nif (`$b) { set-clipboard -Value `$b }"
        Find-ClipboardCommand (ConvertTo-ParsedScript 'Sample.ps1' $code) |
            Should -BeExactly "Sample.ps1:3: set-clipboard doesn't say when it fails; use Set-ClipboardText and what it returns"
    }

    It 'Find-ButtonTagData: <Case>' -ForEach @(
        @{ Case = 'a variable named button'; Code = '$button.Tag = $i'
           Expected = "Sample.ps1:1: a button's Tag is its corner radius; put what its click needs in CommandParameter" }
        @{ Case = 'a new Button'; Code = "`$ok = [System.Windows.Controls.Button]::new()`n`$ok.Tag = @{}"
           Expected = "Sample.ps1:2: a button's Tag is its corner radius; put what its click needs in CommandParameter" }
        @{ Case = 'a copy button found by name'; Code = "`$copy = `$body.FindName(`"bitlocker_copy_`$i`")`n`$copy.Tag = `$row"
           Expected = "Sample.ps1:2: a button's Tag is its corner radius; put what its click needs in CommandParameter" }
        @{ Case = 'FindName of a button, set at once'; Code = "`$shown.FindName('user_new_password_copy').Tag = `$Password"
           Expected = "Sample.ps1:1: a button's Tag is its corner radius; put what its click needs in CommandParameter" }
        @{ Case = 'a button read from XAML'; Code = "`$remove = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon '<Button>{{icon:x}}</Button>'))`n`$remove.Tag = `$id"
           Expected = "Sample.ps1:2: a button's Tag is its corner radius; put what its click needs in CommandParameter" }
        @{ Case = 'its CommandParameter'; Code = '$button.CommandParameter = $i'; Expected = $null }
        @{ Case = 'a menu item'; Code = "`$copy = [System.Windows.Controls.MenuItem]::new()`n`$copy.Tag = `$box"; Expected = $null }
        @{ Case = 'a check box found by name'; Code = "`$box = `$body.FindName(`"bitlocker_key_`$i`")`n`$box.Tag = `$row"; Expected = $null }
    ) {
        Find-ButtonTagData (ConvertTo-ParsedScript 'Sample.ps1' $Code) | Should -Be $Expected
    }

    It 'Find-UnnamedIconButton: <Case>' -ForEach @(
        @{ Case = 'an icon and a text'; Code = "`$xaml = @'`n<Button x:Name=`"go`" ToolTip=`"a > b`">`n  <StackPanel>{{icon:x}}<TextBlock Text=`"Go`"/></StackPanel>`n</Button>`n'@"
           Expected = 'Sample.ps1:2: the button go has an icon and no name for a screen reader; give it AutomationProperties.Name' }
        @{ Case = 'a name'; Code = "`$xaml = '<ToggleButton x:Name=`"go`" AutomationProperties.Name=`"Go`">{{icon:x}}</ToggleButton>'"; Expected = $null }
        @{ Case = 'a text alone'; Code = "`$xaml = '<Button x:Name=`"go`"><TextBlock Text=`"Go`"/></Button><Button Content=`"No`"/>'"; Expected = $null }
        @{ Case = 'named by SetName, by its x:Name'; Code = "`$xaml = '<Button x:Name=`"go`">{{icon:x}}</Button>'`n[System.Windows.Automation.AutomationProperties]::SetName(`$root.FindName('go'), 'Go')"; Expected = $null }
        @{ Case = 'named by SetName, by its variable'; Code = "`$go = [System.Windows.Markup.XamlReader]::Parse('<Button>{{icon:x}}</Button>')`n[System.Windows.Automation.AutomationProperties]::SetName(`$go, 'Go')"; Expected = $null }
        @{ Case = 'named by a …SpokenName function'; Code = "`$xaml = '<Button x:Name=`"go`">{{icon:x}}</Button>'`nfunction Set-PageSpokenName { foreach (`$id in 'go') { } }"; Expected = $null }
    ) {
        Find-UnnamedIconButton (ConvertTo-ParsedScript 'Sample.ps1' $Code) | Should -Be $Expected
    }

    It 'Find-UnnamedTemplateColumn: <Case>' -ForEach @(
        @{ Case = 'no name'; Code = "`$xaml = '<DataGridTemplateColumn Header=`"Nom`"><DataGridTemplateColumn.CellTemplate/></DataGridTemplateColumn>'"
           Expected = 'Sample.ps1:1: the cells of the column « Nom » have no name for a screen reader; set AutomationProperties.Name in its CellStyle' }
        @{ Case = 'a name in its CellStyle'; Code = "`$xaml = '<DataGridTemplateColumn Header=`"Nom`"><DataGridTemplateColumn.CellStyle><Style><Setter Property=`"AutomationProperties.Name`" Value=`"{Binding Name}`"/></Style></DataGridTemplateColumn.CellStyle></DataGridTemplateColumn>'"; Expected = $null }
        @{ Case = 'DhcpPage.ps1''s marker'; Code = "`$xaml = '<DataGridTemplateColumn Header=`"Nom`"><!--@CELL:Name@--></DataGridTemplateColumn>'"; Expected = $null }
    ) {
        Find-UnnamedTemplateColumn (ConvertTo-ParsedScript 'Sample.ps1' $Code) | Should -Be $Expected
    }

    It 'Find-RadioButtonClick: <Case>' -ForEach @(
        @{ Case = 'found by name'; Code = "`$root.FindName('one').Add_Click({ })"; Expected = "Sample.ps1:2: a radio button's Click isn't raised by a screen reader or the arrow keys; use Add_Checked" }
        @{ Case = 'by a variable'; Code = "`$one = `$root.FindName('one')`n`$one.Add_Click({ })"; Expected = "Sample.ps1:3: a radio button's Click isn't raised by a screen reader or the arrow keys; use Add_Checked" }
        @{ Case = 'in a foreach of names'; Code = "foreach (`$id in 'one', 'two') { `$root.FindName(`$id).Add_Click({ }) }"; Expected = "Sample.ps1:2: a radio button's Click isn't raised by a screen reader or the arrow keys; use Add_Checked" }
        @{ Case = 'its Checked'; Code = "`$root.FindName('one').Add_Checked({ })"; Expected = $null }
        @{ Case = 'another button''s Click'; Code = "`$root.FindName('go').Add_Click({ })"; Expected = $null }
    ) {
        Find-RadioButtonClick (ConvertTo-ParsedScript 'Sample.ps1' "`$xaml = '<RadioButton x:Name=`"one`"/>'`n$Code") | Should -Be $Expected
    }}

Describe "The repo's files: encoding" {
    It '<Name> has one UTF-8 byte order mark and CRLF line endings' -ForEach $script:SourceFiles {
        Find-EncodingProblem $Name ([System.IO.File]::ReadAllBytes($Path)) | Should -BeNullOrEmpty
    }
}

Describe 'The fakes of the tests' {
    It '<Name> takes every parameter Repère gives its commands' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\FakeAD\*.psm1' }) {
        Find-FakeParameterGap (Get-ParsedScript $Path) $script:SharedScripts | Should -BeNullOrEmpty
    }
}

Describe 'The main script and the files it dot-sources: one scope' {
    It 'Finds the files it dot-sources' {
        $script:SharedScripts.Count | Should -BeGreaterThan 5
        $script:SharedScripts.Name | Should -Contain 'Background.ps1'
        $script:SharedScripts.Name | Should -Contain 'PCSpecs.ps1'
    }

    It 'Has no syntax error' {
        $script:SharedScripts | Where-Object Errors | ForEach-Object { "$($_.Name): $($_.Errors[0].Message)" } | Should -BeNullOrEmpty
    }

    It 'Defines no function twice, names ignoring case' {
        Find-DuplicateFunction $script:SharedScripts | Should -BeNullOrEmpty
    }

    It 'Sets no script variable in two files, names ignoring case' {
        Find-ScriptVariableClash $script:SharedScripts $script:SharedVariables | Should -BeNullOrEmpty
    }
}

Describe "The repo's files: parameters" {
    It '<Name> overwrites no parameter under another case' -ForEach @($script:SourceFiles | Where-Object { $_.Path -notlike '*.psd1' }) {
        Find-ParameterCaseAssignment (Get-ParsedScript $Path) $script:OverwrittenParameters | Should -BeNullOrEmpty
    }

    It '<Name> gives a Dispatcher no priority as a string' -ForEach @($script:SourceFiles | Where-Object { $_.Path -notlike '*.psd1' }) {
        Find-DispatcherStringArgument (Get-ParsedScript $Path) | Should -BeNullOrEmpty
    }

    It '<Name> copies with Set-ClipboardText, never Set-Clipboard' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\*' -and $_.Path -notlike '*.psd1' }) {
        Find-ClipboardCommand (Get-ParsedScript $Path) | Should -BeNullOrEmpty
    }

    It '<Name> keeps no data in a button''s Tag, its corner radius' -ForEach @($script:SourceFiles | Where-Object { $_.Path -notlike '*.psd1' }) {
        Find-ButtonTagData (Get-ParsedScript $Path) | Should -BeNullOrEmpty
    }

    It '<Name> hangs nothing on a radio button''s Click' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\*.ps1' }) {
        Find-RadioButtonClick (Get-ParsedScript $Path) | Should -BeNullOrEmpty
    }

    It '<Name> has no more buttons without a name for a screen reader' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\*.ps1' }) {
        $found = @(Find-UnnamedIconButton (Get-ParsedScript $Path))
        $found.Count | Should -Be ([int]$script:UnnamedButtons[(Split-Path $Path -Leaf)]) -Because "these have none: $($found -join ' // ')"
    }

    It '<Name> has no more grid columns without a name for a screen reader' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\*.ps1' }) {
        $found = @(Find-UnnamedTemplateColumn (Get-ParsedScript $Path))
        $found.Count | Should -Be ([int]$script:UnnamedColumns[(Split-Path $Path -Leaf)]) -Because "these have none: $($found -join ' // ')"
    }

    # It can close Repère without a message: Stop-Shell instead, which says why.
    It '<Name> stops nothing with BeginStop' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\*.ps1' }) {
        $calls = (Get-ParsedScript $Path).Ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($node.Member)" -eq 'BeginStop' }, $true)
        @($calls | ForEach-Object { "line $($_.Extent.StartLineNumber)" }) | Should -BeNullOrEmpty
    }

    # A script that receives another as a text and runs it looks like malware: an antivirus blocked one. A read or an
    # action is a command, or its shell's own script; text only becomes code dot-sourced, for the functions it defines.
    It '<Name> runs no text as code' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\*.ps1' }) {
        $ast = (Get-ParsedScript $Path).Ast
        $calls = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($node.Expression)" -eq '[scriptblock]' -and "$($node.Member)" -eq 'Create' }, $true) | Where-Object {
            for ($parent = $_.Parent; $parent -and $parent -isnot [System.Management.Automation.Language.CommandAst]) { $parent = $parent.Parent }
            -not $parent -or $parent.InvocationOperator -ne 'Dot'
        })
        $calls += @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and "$($node.GetCommandName())" -in 'Invoke-Expression', 'iex' }, $true))
        @($calls | ForEach-Object { "line $($_.Extent.StartLineNumber)" }) | Should -BeNullOrEmpty
    }

    # The UI tests' variables (Get-TestHook) count with the fake AD only: a file that read one itself would honour it on a
    # real domain. REPERE_STRICT (only makes Repère stricter) and the fake AD's own (REPERE_FAKEAD_*, in modules that load
    # only with it) are read directly.
    It '<Name> reads no REPERE_ variable of the UI tests but through Get-TestHook' -ForEach @($script:SourceFiles | Where-Object { $_.Path -like '*\src\*.ps1' -and $_.Path -notlike '*\FakeAD\*' }) {
        $direct = foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
            if ($line -notmatch '^\s*#' -and $line -match '\$env:REPERE_(?!FAKEAD_|STRICT\b)\w+') { $line.Trim() }
        }
        @($direct) | Should -BeNullOrEmpty
    }
}

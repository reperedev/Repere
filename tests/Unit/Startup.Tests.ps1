# What stops Repère as it starts says why (#244): a launch option it doesn't have, and a file that doesn't load. The
# main script itself, started as Repère.cmd starts it, with -NonInteractive, where Exit-Repere writes its message on
# the error output and shows no dialog. Its settings in a folder of the test's own, in French, whatever Windows's
# language.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSetup.ps1')
    $script:AppData = Join-Path ([System.IO.Path]::GetTempPath()) "repere-startup-appdata-$PID"
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $script:AppData 'Repere')
    Set-Content -LiteralPath (Join-Path $script:AppData 'Repere\parametres.json') -Value '{"Language":"fr"}' -Encoding utf8

    function Invoke-Repere([string]$Script = $script:RepereMainScript, [string[]]$Arguments, [string]$Version) {
        # The script's exit code and error output. Stopped after a minute: a start that doesn't stop opens its window.
        # $Version: the PowerShell it takes this one for.
        $start = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        $run = if ($Version) { '-Command', "`$PSVersionTable.PSVersion = [semver]'$Version'; & '$($Script.Replace("'", "''"))' $Arguments" }
               else { @('-File', $Script) + $Arguments }
        foreach ($argument in @('-NoProfile', '-NonInteractive') + $run) { $start.ArgumentList.Add($argument) }
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardError = $true
        $start.RedirectStandardOutput = $true
        $start.Environment['APPDATA'] = $script:AppData
        $null = $start.Environment.Remove('REPERE_STRICT')
        $process = [System.Diagnostics.Process]::Start($start)
        $output = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(60000)) {
            $process.Kill($true)
            throw "Repère didn't stop: $($output.Result)"
        }
        $process.WaitForExit()
        # Only what the message has in ASCII is compared: pwsh writes its errors in the console's code page.
        [pscustomobject]@{ ExitCode = $process.ExitCode; Errors = $errors.Result }
    }
}

AfterAll { Remove-Item -LiteralPath $script:AppData -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'The PowerShell Repère needs' {
    It 'Refuses <Version>, and says which it needs: <Language>' -ForEach @(
        @{ Version = '7.5.13'; Language = 'fr'; Expected = '*demande PowerShell 7.6 ou plus r*cent (install* : 7.5.13). Installez-le avec winget install --id Microsoft.PowerShell --source winget*' }
        @{ Version = '7.5.13'; Language = 'en'; Expected = '*requires PowerShell 7.6 or later (installed: 7.5.13). Install it with winget install --id Microsoft.PowerShell --source winget*' }
        @{ Version = '7.4.16'; Language = 'fr'; Expected = '*demande PowerShell 7.6 ou plus r*cent (install* : 7.4.16)*' }
    ) {
        # An option it doesn't have either: were this PowerShell accepted, it would stop there, without its window.
        $result = Invoke-Repere -Version $Version -Arguments '-FakeAD', '-Language', $Language, '-Domainz', 'a.local'
        $result.ExitCode | Should -Be 1
        $result.Errors | Should -BeLike $Expected
    }

    It 'Accepts <Version>: it goes on to its options' -ForEach @(
        @{ Version = '7.6.0' }
        @{ Version = '7.6.10' }
        @{ Version = '7.7.1' }
    ) {
        $result = Invoke-Repere -Version $Version -Arguments '-FakeAD', '-Language', 'de'
        $result.ExitCode | Should -Be 1
        $result.Errors | Should -BeLike '*Langue inconnue pour -Language*de*'
        $result.Errors | Should -Not -BeLike '*demande PowerShell*'
    }
}

Describe 'A launch option Repère does not have' {
    It '<Case> says what is wrong, in the language chosen' -ForEach @(
        @{ Case = '-Language de'; Arguments = '-FakeAD', '-Language', 'de'; Expected = '*Langue inconnue pour -Language*de*' }
        @{ Case = 'a space after a comma in -Domains'; Arguments = '-FakeAD', '-Domains', 'a.local,', 'b.local'; Expected = '*Option de lancement inconnue : b.local.*' }
        @{ Case = 'an option misspelled, in English'; Arguments = '-FakeAD', '-Language', 'en', '-Domainz', 'a.local'; Expected = '*Unknown launch option: -Domainz a.local.*' }
    ) {
        $result = Invoke-Repere -Arguments $Arguments
        $result.ExitCode | Should -Be 1
        $result.Errors | Should -BeLike $Expected
    }
}

Describe 'A file that does not load' {
    BeforeAll {
        # A copy of src with GridText.ps1 broken (a brace never closed), dot-sourced in the middle of the start.
        $script:Copy = Join-Path ([System.IO.Path]::GetTempPath()) "repere-startup-src-$PID"
        Remove-Item -LiteralPath $script:Copy -Recurse -Force -ErrorAction SilentlyContinue
        Copy-Item -LiteralPath $script:RepereSource -Destination $script:Copy -Recurse
        [System.IO.File]::AppendAllText((Join-Path $script:Copy 'GridText.ps1'), "function Get-Broken {`r`n")
    }
    AfterAll { Remove-Item -LiteralPath $script:Copy -Recurse -Force -ErrorAction SilentlyContinue }

    It 'Stops Repère and says which file, instead of opening a window half made' {
        $result = Invoke-Repere -Script (Join-Path $script:Copy (Split-Path $script:RepereMainScript -Leaf)) -Arguments '-FakeAD'
        $result.ExitCode | Should -Be 1
        $result.Errors | Should -BeLike "*n'a pas pu d*GridText.ps1*"
    }
}

# The forest's domains, asked for on a thread of their own so that the start never waits on a domain controller that
# doesn't answer: the main script's functions alone, from its source, with the fake AD's forest handed to the lookup as
# the main script hands it. The splash and the dialog stand in; the settings files go to a folder of each test's own.
Describe 'The forest''s domains, read off the window''s thread' {
    BeforeAll {
        . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
        $ast = Get-RepereScriptAst $script:RepereMainScript
        foreach ($name in 'Start-DomainLookup', 'Receive-DomainLookup', 'Read-SavedDomainList', 'Save-DomainList', 'Get-DefaultDomain',
                          'Show-DomainLookupDialog', 'Resolve-DomainList', 'Update-DomainBox', 'Update-DomainList', 'Get-MainMinWidth', 'ConvertTo-Visibility') {
            $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
        $assignment = $ast.Find({
            param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Left.VariablePath.UserPath -eq 'script:DomainLookupScript'
        }, $true)
        . ([scriptblock]::Create($assignment.Extent.Text))
        # The window's, which Update-DomainList calls: stand-ins, mocked below.
        function Update-ColumnVisibility { }
        function Show-ActionNotice([string]$Title, [string]$Text) { }
        $script:FakeDomains = 'demo.local', 'nord.demo.local'
        function New-FakeLookup([int]$Delay, [string]$Failure, [string[]]$Domains = $script:FakeDomains) {
            Start-DomainLookup -Fake -Domains $Domains -Delay $Delay -Failure $Failure
        }
        function Wait-FakeLookup($Lookup) { $null = $Lookup.Run.AsyncWaitHandle.WaitOne(10000); $Lookup }
    }

    BeforeEach {
        $script:SettingsFolder = Join-Path $TestDrive "Repere-$([guid]::NewGuid().ToString('N'))"
        $script:DomainLookup = $null
        Mock Show-RepereSplash { }
        Mock Close-RepereSplash { }
        Mock Write-Host { }
        Mock Show-DomainLookupDialog { throw 'The dialog was not expected.' }
    }

    Context 'The lookup' {
        It 'Answers on a thread of its own: nothing while the forest takes its time, its domains once it has, each once' {
            $lookup = New-FakeLookup -Delay 800 -Domains 'demo.local', 'nord.demo.local', 'demo.local'
            Receive-DomainLookup $lookup | Should -BeNullOrEmpty
            $answer = Receive-DomainLookup $lookup 10000
            $answer.Domains | Should -Be 'demo.local', 'nord.demo.local'
            # Kept: read again once its runspace is closed.
            (Receive-DomainLookup $lookup).Domains | Should -Be 'demo.local', 'nord.demo.local'
        }

        It 'Says why it has none: the error itself, not PowerShell''s wrapping of it' {
            (Receive-DomainLookup (New-FakeLookup -Failure 'Serveur introuvable') 10000).Error | Should -Be 'Serveur introuvable'
        }

        It 'Says so when the forest gives no domain' {
            (Receive-DomainLookup (New-FakeLookup -Domains @()) 10000).Error | Should -Be 'la forêt ne donne aucun domaine'
        }

        It 'Asks the real forest through .NET, without the ActiveDirectory module, and answers either way' {
            # Its domains on a computer of a domain, why not otherwise (this one, or CI's runner).
            $answer = Receive-DomainLookup (Start-DomainLookup) 60000
            $answer | Should -Not -BeNullOrEmpty
            ($answer.Contains('Domains') -or [bool]$answer.Error) | Should -BeTrue
        }
    }

    Context 'What Repère starts on' {
        It 'The forest''s answer when it has come already, kept for the next start' {
            $lookup = Wait-FakeLookup (New-FakeLookup)
            Resolve-DomainList $lookup 'AD fictif' 'demo.local' 10 { throw 'Asked again.' } | Should -Be 'demo.local', 'nord.demo.local'
            Read-SavedDomainList 'AD fictif' | Should -Be 'demo.local', 'nord.demo.local'
            $script:DomainLookup | Should -BeNullOrEmpty
        }

        It 'The list kept from the last start, at once, while the forest takes its time: its answer is then watched for' {
            Save-DomainList 'AD fictif' @('demo.local')
            $lookup = New-FakeLookup -Delay 5000
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            Resolve-DomainList $lookup 'AD fictif' 'demo.local' 10 { throw 'Asked again.' } | Should -Be 'demo.local'
            $clock.ElapsedMilliseconds | Should -BeLessThan 2000
            [object]::ReferenceEquals($script:DomainLookup, $lookup) | Should -BeTrue
        }

        It 'Not a list kept for another source: a run on the fake AD and one on a real domain never start on each other''s' {
            Save-DomainList 'corp.local' @('corp.local', 'emea.corp.local')
            Read-SavedDomainList 'AD fictif' | Should -BeNullOrEmpty
            Read-SavedDomainList 'corp.local' | Should -Be 'corp.local', 'emea.corp.local'
        }

        It 'The list kept, when the forest fails, without asking' {
            Save-DomainList 'AD fictif' @('demo.local')
            $lookup = Wait-FakeLookup (New-FakeLookup -Failure 'Serveur introuvable')
            Resolve-DomainList $lookup 'AD fictif' 'demo.local' 10 { throw 'Asked again.' } | Should -Be 'demo.local'
            $script:DomainLookup | Should -BeNullOrEmpty
            Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*Serveur introuvable*' }
        }

        It 'At a first start, waits for the forest, then says it did not answer: Continuer avec starts on that domain alone, the answer still watched for' {
            Mock Show-DomainLookupDialog { 'Continue' }
            $lookup = New-FakeLookup -Delay 5000
            Resolve-DomainList $lookup 'AD fictif' 'demo.local' 1 { throw 'Asked again.' } | Should -Be 'demo.local'
            Should -Invoke Show-DomainLookupDialog -Times 1 -Exactly -ParameterFilter { $Reason -eq 'pas de réponse en 1 secondes' -and $Domain -eq 'demo.local' }
            # The splash again, for the rest of the start.
            Should -Invoke Show-RepereSplash -Times 1 -Exactly
            [object]::ReferenceEquals($script:DomainLookup, $lookup) | Should -BeTrue
            Read-SavedDomainList 'AD fictif' | Should -BeNullOrEmpty
        }

        It 'Réessayer, after an error, asks the forest again' {
            Mock Show-DomainLookupDialog { 'Retry' }
            $lookup = Wait-FakeLookup (New-FakeLookup -Failure 'Serveur introuvable')
            Resolve-DomainList $lookup 'AD fictif' 'demo.local' 10 { New-FakeLookup } | Should -Be 'demo.local', 'nord.demo.local'
            Should -Invoke Show-DomainLookupDialog -Times 1 -Exactly -ParameterFilter { $Reason -eq 'Serveur introuvable' }
            Read-SavedDomainList 'AD fictif' | Should -Be 'demo.local', 'nord.demo.local'
        }

        It 'Réessayer, while the forest is still answering, waits for it again rather than asking twice' {
            Mock Show-DomainLookupDialog { 'Retry' }
            Resolve-DomainList (New-FakeLookup -Delay 1500) 'AD fictif' 'demo.local' 1 { throw 'Asked again.' } | Should -Be 'demo.local', 'nord.demo.local'
            Should -Invoke Show-DomainLookupDialog -Times 1 -Exactly
        }

        It 'Quitter starts nothing' {
            Mock Show-DomainLookupDialog { 'Quit' }
            $lookup = Wait-FakeLookup (New-FakeLookup -Failure 'Serveur introuvable')
            @(Resolve-DomainList $lookup 'AD fictif' 'demo.local' 10 { throw 'Asked again.' }).Count | Should -Be 0
            Should -Invoke Show-RepereSplash -Times 0 -Exactly
        }
    }

    Context 'The list updated once the window shows' {
        BeforeEach {
            # One domain, as Repère started: the Ordinateurs page's list out of its row (ComputerPage.ps1), the
            # Utilisateurs page's hidden and empty (SearchPage.ps1).
            $ns = 'xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"'
            $script:root = [System.Windows.Markup.XamlReader]::Parse("<Grid $ns><StackPanel x:Name=`"scope_panel`"><ComboBox x:Name=`"search_type`"/></StackPanel></Grid>")
            $script:comboBoxDomain = [System.Windows.Controls.ComboBox]::new()
            foreach ($item in 'Tous les domaines', 'demo.local') { $null = $script:comboBoxDomain.Items.Add($item) }
            $script:comboBoxDomain.SelectedItem = 'demo.local'
            $userRoot = [System.Windows.Markup.XamlReader]::Parse("<Grid $ns><ComboBox x:Name=`"user_domain`" Visibility=`"Collapsed`"/></Grid>")
            $script:SearchPages = @{ user = @{ Prefix = 'user'; Root = $userRoot } }
            $script:domainList = @('demo.local')
            $script:showDomains = $false
            $script:defaultDomain = 'demo.local'
            $script:BaseMinSize = @{}
            $script:win = [pscustomobject]@{ MinWidth = 1122 }
            $script:searchPool = [pscustomobject]@{ Min = 0 } | Add-Member -MemberType ScriptMethod -Name SetMinRunspaces -Value { param($count) $this.Min = $count; $true } -PassThru
            Mock Update-ColumnVisibility { }
            Mock Show-ActionNotice { }
        }

        It 'From one domain to several: the Domaine lists and column show, the window''s minimum widens, and a toast says which came' {
            Update-DomainList @('demo.local', 'nord.demo.local') | Should -BeTrue
            $script:domainList | Should -Be 'demo.local', 'nord.demo.local'
            $script:showDomains | Should -BeTrue
            $script:root.FindName('scope_panel').Children[0] | Should -Be $script:comboBoxDomain
            @($script:comboBoxDomain.Items) | Should -Be 'Tous les domaines', 'demo.local', 'nord.demo.local'
            $script:comboBoxDomain.SelectedItem | Should -Be 'demo.local'
            $userBox = $script:SearchPages.user.Root.FindName('user_domain')
            $userBox.Visibility | Should -Be 'Visible'
            @($userBox.Items) | Should -Be 'Tous les domaines', 'demo.local', 'nord.demo.local'
            $userBox.SelectedItem | Should -Be $script:defaultDomain
            $script:win.MinWidth | Should -Be 1142
            $script:searchPool.Min | Should -Be 2
            Should -Invoke Update-ColumnVisibility -Times 1 -Exactly
            Should -Invoke Show-ActionNotice -Times 1 -Exactly -ParameterFilter { $Title -eq 'Domaines de la forêt' -and $Text -eq 'nord.demo.local ajouté' }
        }

        It 'The same list changes nothing' {
            Update-DomainList @('demo.local') | Should -BeFalse
            Should -Invoke Show-ActionNotice -Times 0 -Exactly
            $script:root.FindName('scope_panel').Children.Contains($script:comboBoxDomain) | Should -BeFalse
        }

        It 'A domain gone: each list keeps a choice still offered, and from several domains to one the lists hide again' {
            $null = Update-DomainList @('demo.local', 'nord.demo.local', 'sud.demo.local')
            $script:comboBoxDomain.SelectedItem = 'nord.demo.local'
            $userBox = $script:SearchPages.user.Root.FindName('user_domain')
            $userBox.SelectedItem = 'sud.demo.local'

            Update-DomainList @('demo.local', 'nord.demo.local') | Should -BeTrue
            @($script:comboBoxDomain.Items) | Should -Be 'Tous les domaines', 'demo.local', 'nord.demo.local'
            $script:comboBoxDomain.SelectedItem | Should -Be 'nord.demo.local'
            $userBox.SelectedItem | Should -Be $script:defaultDomain
            Should -Invoke Show-ActionNotice -Times 1 -Exactly -ParameterFilter { $Text -eq 'sud.demo.local retiré' }

            Update-DomainList @('nord.demo.local') | Should -BeTrue
            $script:root.FindName('scope_panel').Children.Contains($script:comboBoxDomain) | Should -BeFalse
            $userBox.Visibility | Should -Be 'Collapsed'
            $script:win.MinWidth | Should -Be 1122
            $script:defaultDomain | Should -Be 'nord.demo.local'
            Should -Invoke Show-ActionNotice -Times 1 -Exactly -ParameterFilter { $Text -eq 'demo.local retiré' }
        }

        It 'Puts the domains in the forest''s order, the choice kept' {
            $box = [System.Windows.Controls.ComboBox]::new()
            foreach ($item in 'Tous les domaines', 'b.local', 'a.local') { $null = $box.Items.Add($item) }
            $box.SelectedItem = 'b.local'
            Update-DomainBox $box @('a.local', 'b.local', 'c.local') 'a.local'
            @($box.Items) | Should -Be 'Tous les domaines', 'a.local', 'b.local', 'c.local'
            $box.SelectedItem | Should -Be 'b.local'
        }
    }
}

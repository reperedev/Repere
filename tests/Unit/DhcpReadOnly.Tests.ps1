# DHCP is only ever read: no DhcpServer command but the eight Get- cmdlets Repère uses, in the app and in the probe, and
# no way to reach another (a command written as text, Invoke-Expression, a script block made from text, a call through
# a variable that isn't a local script block). Then where the reads go: only to the servers AD lists, by name.
using namespace System.Management.Automation.Language

BeforeDiscovery {
    $script:Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

BeforeAll {
    $script:Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $script:Allowed = 'Get-DhcpServerInDC', 'Get-DhcpServerv4Scope', 'Get-DhcpServerv4ScopeStatistics', 'Get-DhcpServerv4ExclusionRange', 'Get-DhcpServerv4OptionValue', 'Get-DhcpServerv4Failover', 'Get-DhcpServerv4Lease', 'Get-DhcpServerv4Reservation'
    # Repère's own functions named like the module's (a new one is added here on purpose, after checking the module has
    # no command of that name).
    $script:OwnServerNames = 'ConvertTo-DhcpServer', 'Get-DhcpServerCache', 'Get-DhcpServerChoice', 'Get-DhcpServerList', 'Get-DhcpServerListCache', 'Merge-DhcpServerScope',
        'New-DhcpServerRead', 'Read-DhcpServer', 'Request-DhcpServer', 'Save-DhcpServerChoice', 'Set-DhcpServerCache', 'Set-DhcpServerListCache'
    function Get-TestAst([string]$Path) {
        $errors = $null
        $ast = [Parser]::ParseFile($Path, [ref]$null, [ref]$errors)
        if ($errors) { throw "$Path does not parse" }
        $ast
    }
    $script:AppFiles = @(Get-ChildItem (Join-Path $script:Root 'src') -Filter *.ps1)
    $script:Probe = Get-Item (Join-Path $script:Root 'tools\Test-DhcpRead.ps1')
    $script:Own = @(foreach ($file in $script:AppFiles) { (Get-TestAst $file.FullName).FindAll({ param($a) $a -is [FunctionDefinitionAst] }, $true).Name }) | Sort-Object -Unique
    # The DHCP code: its four files, the probe, and the card's functions in ComputerDetails.ps1 (named *Dhcp*).
    $script:DhcpScopes = [System.Collections.Generic.List[object]]::new()
    foreach ($name in 'Dhcp.ps1', 'DhcpPage.ps1', 'DhcpAnswer.ps1', 'DhcpMap.ps1') { $script:DhcpScopes.Add((Get-TestAst (Join-Path $script:Root "src\$name"))) }
    $script:DhcpScopes.Add((Get-TestAst $script:Probe.FullName))
    foreach ($function in (Get-TestAst (Join-Path $script:Root 'src\ComputerDetails.ps1')).FindAll({ param($a) $a -is [FunctionDefinitionAst] -and $a.Name -match 'Dhcp' }, $true)) { $script:DhcpScopes.Add($function) }
}

Describe 'DHCP is only read' {
    It 'calls no DhcpServer command but the eight Get- cmdlets, in src and in the probe' {
        $found = foreach ($file in @($script:AppFiles) + $script:Probe) {
            foreach ($command in (Get-TestAst $file.FullName).FindAll({ param($a) $a -is [CommandAst] }, $true)) {
                $name = $command.GetCommandName()
                if ($name -match 'Dhcp' -and $name -notin $script:Own -and $name -notin $script:Allowed) { "$($file.Name):$($command.Extent.StartLineNumber) $name" }
            }
        }
        $found | Should -BeNullOrEmpty
    }

    It 'names no other DhcpServer command in a string (Start-BackgroundRead -Command, AddScript, & ''…'')' {
        $found = foreach ($file in @($script:AppFiles) + $script:Probe) {
            foreach ($string in (Get-TestAst $file.FullName).FindAll({ param($a) $a -is [StringConstantExpressionAst] -or $a -is [ExpandableStringExpressionAst] }, $true)) {
                foreach ($match in [regex]::Matches($string.Value, '\b[A-Za-z]+-DhcpServer\w*')) {
                    if ($match.Value -notin $script:Allowed -and $match.Value -notin $script:Own) { "$($file.Name):$($string.Extent.StartLineNumber) $($match.Value)" }
                }
            }
        }
        $found | Should -BeNullOrEmpty
    }

    It 'has no function of its own named like a DhcpServer command it could shadow' {
        @($script:Own | Where-Object { $_ -match '^\w+-DhcpServer' -and $_ -notin $script:OwnServerNames }) | Should -BeNullOrEmpty
    }

    It 'has a fake module that exports the eight Get- cmdlets only' {
        $module = Import-Module (Join-Path $script:Root 'src\FakeAD\FakeDhcp.psm1') -PassThru -Force -Scope Local
        try { @($module.ExportedCommands.Keys | Sort-Object) | Should -Be @($script:Allowed | Sort-Object) }
        finally { Remove-Module $module }
    }

    It 'makes no code from text and no remote call of another kind in the DHCP code' {
        $found = foreach ($scope in $script:DhcpScopes) {
            foreach ($command in $scope.FindAll({ param($a) $a -is [CommandAst] }, $true)) {
                $name = $command.GetCommandName()
                if ($name -match '^(Invoke-Expression|iex|Invoke-Command|icm|Invoke-CimMethod|Set-CimInstance|New-CimInstance|Remove-CimInstance|New-CimSession|Invoke-WmiMethod|Set-WmiInstance|Remove-WmiObject|Start-Process|netsh(\.exe)?)$') {
                    "$($command.Extent.File):$($command.Extent.StartLineNumber) $name"
                }
            }
            foreach ($member in $scope.FindAll({ param($a) $a -is [InvokeMemberExpressionAst] -and $a.Static -and "$($a.Member)" -eq 'Create' -and $a.Expression.TypeName.Name -match '^(scriptblock|System\.Management\.Automation\.ScriptBlock)$' }, $true)) {
                "$($member.Extent.File):$($member.Extent.StartLineNumber) [scriptblock]::Create"
            }
        }
        $found | Should -BeNullOrEmpty
    }

    It 'calls through a variable only the script blocks it was written with' {
        # & $x and . $x: the local script blocks of Dhcp.ps1 ($addHex, $resolve, $root, $isHost), DhcpPage.ps1's $GetRead
        # (a parameter, given Get-DhcpScopeRead), the card's $x (ConvertTo-XamlValue) and Read-DhcpComputer's . $SpecsPath
        # (PCSpecs.ps1, from the app's folder). A new one is added here once checked.
        $allowed = '$addHex', '$resolve', '$root', '$isHost', '$GetRead', '$x', '$SpecsPath'
        $found = foreach ($scope in $script:DhcpScopes) {
            foreach ($command in $scope.FindAll({ param($a) $a -is [CommandAst] -and $a.InvocationOperator -ne 'Unknown' }, $true)) {
                $target = $command.CommandElements[0]
                if ($target -is [StringConstantExpressionAst] -and $target.Value -notmatch '-DhcpServer') { continue }
                if ($target.Extent.Text -notin $allowed) { "$($command.Extent.File):$($command.Extent.StartLineNumber) $($target.Extent.Text)" }
            }
        }
        $found | Should -BeNullOrEmpty
    }

    It 'starts on a runspace only its own reads, by a constant name' {
        $reads = 'Get-DhcpServerList', 'Read-DhcpServer', 'Read-DhcpScope', 'Read-DhcpExclusion', 'Read-DhcpOption', 'Find-DhcpLease', 'Read-DhcpComputer', 'Read-ComputerDhcp'
        $found = foreach ($scope in $script:DhcpScopes) {
            foreach ($command in $scope.FindAll({ param($a) $a -is [CommandAst] -and $a.GetCommandName() -in 'Start-BackgroundRead', 'Start-WindowRead' }, $true)) {
                $elements = $command.CommandElements
                $index = 0..($elements.Count - 1) | Where-Object { $elements[$_] -is [CommandParameterAst] -and $elements[$_].ParameterName -eq 'Command' } | Select-Object -First 1
                $value = if ($null -ne $index) { $elements[$index + 1] }
                if ($value -isnot [StringConstantExpressionAst] -or $value.Value -notin $reads) { "$($command.Extent.File):$($command.Extent.StartLineNumber) $($value.Extent.Text)" }
            }
        }
        $found | Should -BeNullOrEmpty
    }

    It 'ships to the runspaces only functions defined in src' {
        . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
        $shipped = @(Get-DhcpReadFunction) + @(Get-ComputerDhcpReadFunction) + 'ConvertTo-FrenchError' | Sort-Object -Unique
        @($shipped | Where-Object { $_ -notin $script:Own }) | Should -BeNullOrEmpty
        @($shipped | Where-Object { $_ -match '^\w+-DhcpServer' -and $_ -notin $script:OwnServerNames }) | Should -BeNullOrEmpty
    }
}

Describe 'DHCP reads go only to the servers AD lists, by name' {
    BeforeAll {
        . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
        $script:SettingsPath = Join-Path $TestDrive 'parametres.json'
        $script:Started = [System.Collections.Generic.List[string]]::new()
        function Start-BackgroundRead {
            # A stand-in with the real one's parameters, which only says whom it was asked to read.
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'The stand-in takes the real one''s parameters.')]
            param($Command, $Arguments, $Functions, $Variables, $OnDone, $Context, $Timeout, $Pool, $First)
            $script:Started.Add("$($Arguments[0])")
        }
        function Get-DhcpReadPool { $null }
        function New-Scope([string]$Id, [string]$Partner) {
            ConvertTo-DhcpScopeRow ([pscustomobject]@{ ScopeId = $Id; SubnetMask = '255.255.255.0'; Name = $Id; State = 'Active'; StartRange = $Id; EndRange = $Id
                    LeaseDuration = [timespan]::FromDays(8); Description = '' }) $null 'dhcp-01.demo.local' $Partner
        }
    }

    It 'never asks a failover partner AD does not list, given by <Partner>' -ForEach @(
        @{ Partner = '10.6.6.6' }, @{ Partner = 'rogue.evil.example' }, @{ Partner = 'dhcp-09' }
    ) {
        $servers = ConvertTo-DhcpServer @([pscustomobject]@{ DnsName = 'dhcp-01.demo.local'; IPAddress = '10.0.0.1' }, [pscustomobject]@{ DnsName = 'dhcp-02.demo.local'; IPAddress = '10.0.0.2' })
        Clear-DhcpCache
        $read = New-DhcpServerRead 'dhcp-01.demo.local'
        $read.Scopes = @(New-Scope '10.0.1.0' $Partner)
        $read.Failover = @([pscustomobject]@{ Name = 'f'; Partner = $Partner; ScopeIds = @('10.0.1.0'); Mode = 'LoadBalance'; State = 'Normal' })
        Set-DhcpServerCache $read
        Set-DhcpServerCache (New-DhcpServerRead 'dhcp-02.demo.local')
        $page = $script:DhcpPage
        $page.Shown = $true; $page.Started = $true; $page.Queue = New-DhcpQueue; $page.Servers = $servers; $page.Saved = @(); $page.Added = @(); $page.Epoch = 1
        Update-DhcpGroup
        $script:Started.Clear()
        $scope = @($page.Groups | ForEach-Object { $_.Scopes })[0]
        $item = @{ Key = "scope|$(Get-DhcpScopeKey $scope)"; Kind = 'Scope'; Target = $scope.Server; Why = 'Select'; Epoch = 1; Server = $scope.Server; ScopeId = $scope.ScopeId; ScopeName = $scope.Name; Partner = $scope.Partner }
        (Get-DhcpQueueSlot $page.Queue $item.Target).Running = $item
        $null = $page.Queue.Wanted.Add($item.Key)
        Complete-DhcpRead $item (New-DhcpScopeRead $scope.Server $scope.ScopeId 'accès refusé') $null $false
        @($script:Started | Where-Object { $_ -notin $servers.Name }) | Should -BeNullOrEmpty
    }

    # An entry of AD's list whose name is an address, or a single label, is dropped by ConvertTo-DhcpServer: nothing is read by it.
    It 'never reads a server by an address or a single-label name, even when AD lists it so' {
        $servers = ConvertTo-DhcpServer @([pscustomobject]@{ DnsName = '10.0.0.77'; IPAddress = '10.0.0.77' }, [pscustomobject]@{ DnsName = 'DHCP-03'; IPAddress = '10.0.0.3' },
            [pscustomobject]@{ DnsName = 'dhcp-01.demo.local'; IPAddress = '10.0.0.1' })
        Clear-DhcpCache
        $page = $script:DhcpPage
        $page.Shown = $true; $page.Started = $true; $page.ListReading = $false; $page.ListProblem = ''; $page.ModuleProblem = ''
        $page.Queue = New-DhcpQueue; $page.Servers = $servers; $page.Saved = @(); $page.Added = @(); $page.Groups = @()
        $script:Started.Clear()
        Update-DhcpWork
        @($script:Started) | Should -Be @('dhcp-01.demo.local')
        $asked = [System.Collections.Generic.List[string]]::new()
        function Find-DhcpLease { param($Server, $Address) $asked.Add($Server); [pscustomobject]@{ Server = $Server; Address = $Address; Lease = $null; Problem = ''; ReadAt = Get-Date } }
        $null = Get-ComputerDhcpAnswer $servers '10.0.9.5' @() @{}
        @($asked) | Should -Be @('dhcp-01.demo.local')
    }
}

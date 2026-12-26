# tools\Test-DhcpRead.ps1, run as its user would, in a pwsh of its own, on the fake DhcpServer module (src\FakeAD\FakeDhcp.psm1) put
# where a real one would be: what it finds, what it says of a refused server, a server that doesn't answer and one without
# failover, and above all that no server, scope, address, MAC address or host name of the fake network comes out of it.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSetup.ps1')
    $script:Probe = Join-Path $script:RepereRoot 'tools\Test-DhcpRead.ps1'
    $script:Folder = Join-Path ([System.IO.Path]::GetTempPath()) "repere-dhcp-probe-$PID"
    $module = Join-Path $script:Folder 'modules\DhcpServer'
    $null = New-Item -ItemType Directory -Force -Path $module, (Join-Path $script:Folder 'empty'), (Join-Path $script:Folder 'temp')
    # A DhcpServer module of the fake's cmdlets, found by its name as the real one is: the version a real one never has, so that
    # it's the one that loads on a computer that has RSAT's.
    $fake = (Join-Path $script:RepereSource 'FakeAD\FakeDhcp.psm1').Replace("'", "''")
    "@{ ModuleVersion = '99.0'; NestedModules = @('$fake'); FunctionsToExport = '*'; CmdletsToExport = @(); AliasesToExport = @() }" | Set-Content (Join-Path $module 'DhcpServer.psd1')

    function Invoke-ProbeRun([hashtable]$Environment = @{}, [string[]]$Arguments = @(), [switch]$PipelineOnly) {
        # The probe's output, as one text, with every stream in it, its file (File), and what it asked the servers (Calls).
        $log = Join-Path $script:Folder 'calls.txt'
        Set-Content -LiteralPath $log -Value $null
        $temp = Join-Path $script:Folder 'temp'
        $all = @{
            PSModulePath = Join-Path $script:Folder 'modules'; TEMP = $temp; TMP = $temp; REPERE_FAKEAD_DHCP_LOG = $log
            REPERE_FAKEAD_DHCP_DENIED = $null; REPERE_FAKEAD_DHCP_UNREACHABLE = $null; REPERE_FAKEAD_DHCP_STOPPED = $null; REPERE_FAKEAD_DHCP_NOMODULE = $null; REPERE_FAKEAD_DHCP_DELAY = $null
        }
        foreach ($name in $Environment.Keys) { $all[$name] = $Environment[$name] }
        $saved = @{}
        # A variable not set is a null string: PowerShell would pass $null as an empty text, which is a variable set to nothing, as REPERE_FAKEAD_DHCP_DENIED = '' means.
        foreach ($name in $all.Keys) { $saved[$name] = [Environment]::GetEnvironmentVariable($name); [Environment]::SetEnvironmentVariable($name, $(if ($null -eq $all[$name]) { [NullString]::Value } else { $all[$name] })) }
        # PipelineOnly: what `probe | clip` would keep, the pipeline's output without the host's (Write-Host's), as a PowerShell
        # that runs the probe itself would see it.
        try {
            $text = if ($PipelineOnly) { (& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -Command "& '$($script:Probe)' $($Arguments -join ' ') 6>`$null" 2>&1 | Out-String) }
                    else { (& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $script:Probe @Arguments *>&1 | Out-String) }
        }
        finally { foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $(if ($null -eq $saved[$name]) { [NullString]::Value } else { $saved[$name] })) } }
        $file = Join-Path $temp 'DhcpProbe.txt'
        [pscustomobject]@{
            Text = $text -replace '\x1b\[[0-9;]*m'; Calls = @(Get-Content -LiteralPath $log | Where-Object { $_ })
            File = if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Raw }
        }
    }
    # What a pasted output must not hold: the fake network's servers, addresses, MAC addresses, names and scopes.
    $script:Leak = '(?i)dhcp-0\d|dhcp-nord|demo\.local|10\.0\.\d|\b[0-9a-f]{2}-[0-9a-f]{2}-[0-9a-f]{2}\b|ord-\d|tablette|iphone|android|laptop|Wi-Fi invit|Imprimantes|Postes|Téléphonie|secret'

    function New-ProbeModule([string]$Name, [string]$Exclusion) {
        # A module folder like the one above, whose Get-DhcpServerv4ExclusionRange runs $Exclusion instead: the fake's hooks
        # fail or slow every call to a server alike. Imported here first: a module that didn't load would leave the probe to
        # load the computer's own DhcpServer, and ask real servers.
        $folder = Join-Path $script:Folder "$Name\DhcpServer"
        $null = New-Item -ItemType Directory -Force -Path $folder
        $source = Get-Content -LiteralPath (Join-Path $script:RepereSource 'FakeAD\FakeDhcp.psm1') -Raw
        $function = "function Get-DhcpServerv4ExclusionRange {`r`n[CmdletBinding()]`r`nparam([string]`$ComputerName, [System.Net.IPAddress[]]`$ScopeId)`r`n$Exclusion`r`n}`r`n"
        Set-Content -LiteralPath (Join-Path $folder 'Fake.psm1') -Encoding utf8BOM -Value $source.Replace('Export-ModuleMember -Function', "${function}Export-ModuleMember -Function")
        $manifest = Join-Path $folder 'DhcpServer.psd1'
        "@{ ModuleVersion = '99.0'; NestedModules = @('Fake.psm1'); FunctionsToExport = '*'; CmdletsToExport = @(); AliasesToExport = @() }" | Set-Content -LiteralPath $manifest
        Remove-Module (Import-Module $manifest -PassThru -Force -Scope Local -ErrorAction Stop)
        Split-Path $folder
    }

    # A function of the probe, as its text, taken from its code without running it (". ([scriptblock]::Create(...))" defines it).
    function Get-ProbeFunction([string]$Name) {
        $tokens = $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:Probe, [ref]$tokens, [ref]$errors)
        $function = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $Name }, $true)[0]
        $function.Extent.Text
    }
}

AfterAll { Remove-Item -LiteralPath $script:Folder -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'The DHCP probe' {
    Context 'On the fake network, with its servers as they are' {
        BeforeAll { $script:Run = Invoke-ProbeRun }

        It 'Prints no server, scope, address, MAC address or name, on screen or in the file' {
            $script:Run.Text | Should -Not -Match $script:Leak
            $script:Run.File | Should -Match '== Summary'
            $script:Run.File | Should -Not -Match $script:Leak
        }

        It 'Runs every section without an error of its own' {
            $script:Run.Text | Should -Not -Match 'PROBE ERROR'
            foreach ($title in 'PowerShell and the DhcpServer module', 'The DHCP servers AD authorizes', 'Server 1', 'Server 4', 'One scope, and one address', 'Summary') {
                $script:Run.Text | Should -Match "== $title"
            }
        }

        It 'Says the PowerShell version, whether the module is there, how it loads and how long that takes' {
            $script:Run.Text | Should -Match "PowerShell $([regex]::Escape("$($PSVersionTable.PSVersion)")), (64|32)-bit"
            $script:Run.Text | Should -Match 'DhcpServer module available +\d+ ms +1 found, version 99\.0'
            $script:Run.Text | Should -Match 'DhcpServer module loaded +\d+ ms +loads natively; ModuleType Manifest, version 99\.0, Get-DhcpServerInDC: True'
        }

        It 'Counts the servers AD lists, and numbers them' {
            $script:Run.Text | Should -Match 'Get-DhcpServerInDC +\d+ ms +4 server\(s\), 4 entry\(ies\)'
            $script:Run.Text | Should -Match 'DnsName String, IPAddress IPAddress'
        }

        It 'Counts a server''s scopes and says which statistics names it has' {
            $script:Run.Text | Should -Match 'Get-DhcpServerv4Scope +\d+ ms +4 scope\(s\), 4 active, 0 inactive'
            $script:Run.Text | Should -Match 'LeaseDuration TimeSpan'
            $script:Run.Text | Should -Match 'Get-DhcpServerv4ScopeStatistics +\d+ ms +4 entry\(ies\), for 4 scope\(s\)'
            $script:Run.Text | Should -Match 'property names: AddressesFree, AddressesInUse, PendingOffers, PercentageInUse, ReservedAddress, ScopeId'
            $script:Run.Text | Should -Match 'figures Dhcp\.ps1 reads: InUse via AddressesInUse; Free via AddressesFree; Reserved via ReservedAddress; PercentageInUse via PercentageInUse'
            $script:Run.Text | Should -Match 'as Dhcp\.ps1 converts them .*: works'
        }

        It 'Says a failover pair, and how the partner is written' {
            $script:Run.Text | Should -Match 'Get-DhcpServerv4Failover +\d+ ms +1 relationship\(s\), mode LoadBalance, state Normal, 4 scope\(s\)'
            $script:Run.Text | Should -Match 'the partner is written as: a DNS name'
        }

        It 'Says a refused server is, by what Dhcp.ps1 would call it' {
            $script:Run.Text | Should -Match '(?s)== Server 3\s+Get-DhcpServerv4Scope .* ERROR .*CimException 0x\w+ .*error_Code=0x00000005 \(5\) \[WIN32 5,Get-DhcpServerv4Scope\] +-> access denied'
            $script:Run.Text | Should -Match 'Server 3 +NOT readable: access denied'
            # The rest of that server isn't asked: Dhcp.ps1's read stops at the first call that fails.
            @($script:Run.Calls | Where-Object { $_ -match 'dhcp-03' }).Count | Should -Be 1
        }

        It 'Says a server without failover answers nothing (Windows Server 2022), and how Dhcp.ps1 reads that' {
            $script:Run.Text | Should -Match '(?s)== Server 4.*Get-DhcpServerv4Failover +\d+ ms +nothing returned: no failover'
            $script:Run.Text | Should -Match 'Server 4 +readable; no failover \(the call returns nothing\)'
        }

        It 'Counts the scopes whose free and in-use addresses fall short of their range, and the reservations of up to 20 scopes' {
            $script:Run.Text | Should -Match 'scopes where free \+ in use < range size \(exclusions not counted as free\): 1 of 4; in a superscope: 0'
            $script:Run.Text | Should -Match 'Get-DhcpServerv4Reservation, up to 20 scopes +\d+ ms +4 answered, 2 with none; threw: none'
        }

        It 'Says how the module loads in a runspace of its own, and what the compatibility session would cost' {
            $script:Run.Text | Should -Match 'local WMI provider: (True|False); powershell\.exe children: \d+, \d+ MB'
            $script:Run.Text | Should -Match 'DhcpServer with -SkipEditionCheck +loads natively in \d+ ms, ModuleType Manifest, 4 entry\(ies\), DnsName type String'
        }

        It 'Counts the AD entries Dhcp.ps1 reads none of, and the odd values of the leases' {
            $script:Run.Text | Should -Match 'entries: 0 without a name, 0 named by an address, 0 by a short name \(Dhcp\.ps1 reads none of them\); 0 server\(s\) listed more than once'
            $script:Run.Text | Should -Match 'expiry Kind Local; Active already past: 0; Expired still ahead: 0; year <1980 or >9000: 0; latest active in \d+(\.\d)? h \(scope duration 4 h; UTC offset here -?\d+(\.\d+)? h\)'
            $script:Run.Text | Should -Match 'client ID lengths: 6B 980; BAD_ADDRESS: 0'
        }

        It 'Reads the leases of the largest active scope only, of the first server that has it' {
            $script:Run.Text | Should -Match 'Server 1, scope 2: 1000 addresses, the largest active scope'
            @($script:Run.Calls | Where-Object { $_ -match 'Get-DhcpServerv4Lease .*-AllLeases' }).Count | Should -Be 1
            @($script:Run.Calls | Where-Object { $_ -match 'Get-DhcpServerv4Lease .*-AllLeases' })[0] | Should -Match 'dhcp-01'
        }

        It 'Counts the leases by AddressState, and says what their fields are' {
            $script:Run.Text | Should -Match 'Get-DhcpServerv4Lease -AllLeases +\d+ ms +980 lease\(s\)'
            $script:Run.Text | Should -Match 'by AddressState: Active 950, Expired 30'
            $script:Run.Text | Should -Match 'LeaseExpiryTime DateTime'
            $script:Run.Text | Should -Match 'ClientId as dashed pairs: 980/980'
            $script:Run.Text | Should -Match 'Get-DhcpServerv4Reservation +\d+ ms +0 reservation\(s\)'
        }

        It 'Looks an address up, one with a lease and one without, and says whether the second throws' {
            $script:Run.Text | Should -Match 'IPAddress, leased +\d+ ms +1 lease\(s\), state Active'
            $script:Run.Text | Should -Match 'IPAddress, no lease +\d+ ms +ERROR .*error_Code=0x00004E30 \(20016\) \[DHCP 20016,Get-DhcpServerv4Lease\] +-> Dhcp\.ps1 reads it as: nothing found'
        }

        It 'Looks up an address in none of the server''s scopes, and says how Dhcp.ps1 reads the answer' {
            $script:Run.Text | Should -Match 'IPAddress, outside its scopes +\d+ ms +ERROR .*error_Code=0x00004E30 \(20016\) \[DHCP 20016,Get-DhcpServerv4Lease\] +-> Dhcp\.ps1 reads it as: nothing found'
            # That address is another server's, in none of the scopes of the server asked: asked of it, it has no lease there.
            @($script:Run.Calls | Where-Object { $_ -match 'Get-DhcpServerv4Lease .*-IPAddress' }).Count | Should -Be 3
            @($script:Run.Calls | Where-Object { $_ -match 'Get-DhcpServerv4Lease .*-IPAddress 10\.0\.2\.10' }).Count | Should -Be 1
        }

        It 'Has no reservation without a lease to look up in a scope that has none' {
            $script:Run.Text | Should -Match 'IPAddress, unused reservation +no reservation without a lease to look up'
        }

        It 'Counts the lookups of an address that find nothing among the reads of an address' {
            $script:Run.Text | Should -Match 'an address +30 \(today 30\)'
        }

        It 'Sums up each server, and suggests no time limit under today''s' {
            $script:Run.Text | Should -Match 'Server 1 +readable; 1 relationship\(s\)'
            $script:Run.Text | Should -Match 'Leases read from: Server 1, scope 2'
            $script:Run.Text | Should -Match 'list of servers +30 \(today 30\): slowest \d+\.\d s\r?\n'
            $script:Run.Text | Should -Match 'a server +60 \(today 60\)'
            $script:Run.Text | Should -Match 'a scope +120 \(today 120\)'
            $script:Run.Text | Should -Match 'an address +30 \(today 30\)'
        }

        It 'Only reads: every call it makes is a Get-' {
            $script:Run.Calls.Count | Should -BeGreaterThan 10
            $script:Run.Calls | Where-Object { $_ -notmatch '^Get-Dhcp' } | Should -BeNullOrEmpty
        }
    }

    It 'Has the time limits Dhcp.ps1 has today' {
        $dhcp = Get-Content -LiteralPath (Join-Path $script:RepereSource 'Dhcp.ps1') -Raw
        $probe = Get-Content -LiteralPath $script:Probe -Raw
        foreach ($pair in @(@('list', 'DhcpListSeconds'), @('server', 'DhcpServerSeconds'), @('scope', 'DhcpScopeSeconds'), @('find', 'DhcpFindSeconds'))) {
            $today = [regex]::Match($dhcp, "\`$script:$($pair[1]) = (\d+)").Groups[1].Value
            $today | Should -Not -BeNullOrEmpty
            $probe | Should -Match "\b$($pair[0]) = $today\b" -Because "the probe's $($pair[0]) limit is Dhcp.ps1's $($pair[1])"
        }
    }

    It 'Reads « nothing found » by the same codes as Dhcp.ps1''s Test-DhcpNotFound' {
        $dhcp = Get-Content -LiteralPath (Join-Path $script:RepereSource 'Dhcp.ps1') -Raw
        $probe = Get-Content -LiteralPath $script:Probe -Raw
        # The codes of each call: an address's lease, the failover's and the exclusions'. No range: 20000 to 20999 holds the DHCP server's every
        # code, a missing scope (20005) and a stopped service among them.
        foreach ($codes in '1168, 20013, 20016', '1168, 259, 20114, 20115, 1717, 1745', '1168, 259') {
            $dhcp | Should -Match ([regex]::Escape("{ $codes }"))
            $probe | Should -Match ([regex]::Escape("{ $codes }"))
        }
        $dhcp | Should -Not -Match '20999'
        $probe | Should -Not -Match '20999'
    }

    It 'Suggests three times what it measured, up to 10 seconds, never under today''s: <Ms> ms against <Current> is <Expected>' -ForEach @(
        @{ Ms = 0; Current = 30; Expected = 30 }
        @{ Ms = 400; Current = 30; Expected = 30 }
        @{ Ms = 10000; Current = 30; Expected = 30 }
        @{ Ms = 10001; Current = 30; Expected = 40 }
        @{ Ms = 11000; Current = 30; Expected = 40 }
        @{ Ms = 45000; Current = 60; Expected = 140 }
        @{ Ms = 40000; Current = 120; Expected = 120 }
        @{ Ms = 41000; Current = 120; Expected = 130 }
    ) {
        . ([scriptblock]::Create((Get-ProbeFunction 'Get-SuggestedLimit')))
        Get-SuggestedLimit $Ms $Current | Should -Be $Expected
    }

    It 'Takes an error for what Dhcp.ps1 would: <Case>' -ForEach @(
        @{ Case = 'access denied'; Failure = [System.UnauthorizedAccessException]::new('x'); Expected = 'access denied' }
        @{ Case = 'a server that does not answer (Win32 1722)'; Failure = [System.ComponentModel.Win32Exception]::new(1722); Expected = 'RPC' }
        @{ Case = 'a code inside another error'; Failure = [System.InvalidOperationException]::new('x', [System.ComponentModel.Win32Exception]::new(5)); Expected = 'access denied' }
        @{ Case = 'a command that is not there'; Failure = [System.Management.Automation.CommandNotFoundException]::new('x'); Expected = 'module' }
        @{ Case = 'an error with no code it knows'; Failure = [System.InvalidOperationException]::new('x'); Expected = '' }
        @{ Case = 'the DHCP server''s own « not found » (1168), the only one read as nothing found'; Failure = [System.ComponentModel.Win32Exception]::new(1168); Expected = 'not found' }
        @{ Case = 'one of the DHCP server''s codes for an address with no lease'; Failure = [System.ComponentModel.Win32Exception]::new(20013); Expected = 'not found' }
        @{ Case = 'the code the real server gives for it (20016)'; Failure = [System.ComponentModel.Win32Exception]::new(20016); Expected = 'not found' }
        @{ Case = 'a missing scope (20005) isn''t an address with no lease'; Failure = [System.ComponentModel.Win32Exception]::new(20005); Expected = '' }
        @{ Case = 'the last of the range it was'; Failure = [System.ComponentModel.Win32Exception]::new(20999); Expected = '' }
        @{ Case = 'the DHCP Server service stopped (1753)'; Failure = [System.ComponentModel.Win32Exception]::new(1753); Expected = 'service stopped' }
        @{ Case = 'access denied around a « not found »'; Failure = [System.UnauthorizedAccessException]::new('x', [System.ComponentModel.Win32Exception]::new(1168)); Expected = 'access denied' }
        @{ Case = 'a DHCP code in an error''s id'; Failure = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('x'), 'DHCP 20013,Get-DhcpServerv4Lease', 'NotSpecified', $null); Expected = 'not found' }
        @{ Case = 'a Windows system error in an error''s id'; Failure = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('x'), 'Windows System Error 1168,Get-DhcpServerv4Failover', 'NotSpecified', $null); Expected = 'not found' }
        @{ Case = 'a WIN32 5 in an error''s id, not a « not found »'; Failure = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('x'), 'WIN32 5,Get-DhcpServerv4Scope', 'NotSpecified', $null); Expected = 'access denied' }
    ) {
        . ([scriptblock]::Create((Get-ProbeFunction 'Get-FailureKind')))
        Get-FailureKind $Failure | Should -BeExactly $Expected
    }

    It 'Hides any address and any MAC address, and the names it was given' {
        $script:Hidden = [ordered]@{ 'srv-secret.example.test' = '<server>' }
        . ([scriptblock]::Create((Get-ProbeFunction 'Hide-Name')))
        Hide-Name 'on srv-secret.example.test at 10.20.30.4, 00-15-5D-0A-12-01 and 00:15:5d:0a:12:02, version 2.0' |
            Should -BeExactly 'on <server> at <address>, <mac> and <mac>, version 2.0'
    }

    It 'On a server that doesn''t answer, says RPC (the cmdlets never use WinRM), and reads the largest scope from its partner' {
        $run = Invoke-ProbeRun @{ REPERE_FAKEAD_DHCP_UNREACHABLE = 'dhcp-01' }
        $run.Text | Should -Match 'Server 1 +NOT readable: RPC'
        $run.Text | Should -Match 'Server 2 +readable'
        $run.Text | Should -Match 'Leases read from: Server 2, scope 2'
        $run.Text | Should -Not -Match $script:Leak
    }

    It 'With no server refused, every server is readable' {
        $run = Invoke-ProbeRun @{ REPERE_FAKEAD_DHCP_DENIED = '' }
        $run.Text | Should -Not -Match 'NOT readable'
        $run.Text | Should -Not -Match $script:Leak
    }

    It '-Server reads that server alone, by its first label: its leases come from its own scope' {
        $run = Invoke-ProbeRun -Arguments '-Server', 'dhcp-nord'
        $run.Text | Should -Match 'only the server asked for with -Server'
        $run.Text | Should -Not -Match '== Server 2'
        $run.Text | Should -Match 'Server 1 +readable; no failover'
        # The scope that's off is bigger, and not the one to read.
        $run.Text | Should -Match 'Server 1, scope 1: 191 addresses, the largest active scope'
        @($run.Calls | Where-Object { $_ -notmatch 'dhcp-nord' }) | Where-Object { $_ -notmatch 'Get-DhcpServerInDC' } | Should -BeNullOrEmpty
        $run.Text | Should -Not -Match $script:Leak
    }

    It '-Server with a name AD doesn''t list says so, and reads it as it is' {
        $run = Invoke-ProbeRun -Arguments '-Server', 'server-secret.example.test'
        $run.Text | Should -Match 'AD does not list it'
        $run.Text | Should -Match 'Server 1 +NOT readable: RPC'
        $run.Text | Should -Not -Match $script:Leak
    }

    It '-ScopeId reads that scope''s leases and reservations, and says how many of each state' {
        $run = Invoke-ProbeRun -Arguments '-ScopeId', '10.0.1.0'
        $run.Text | Should -Match 'Server 1, scope 1: 200 addresses \(asked for with -ScopeId\)'
        $run.Text | Should -Match 'Get-DhcpServerv4Lease -AllLeases +\d+ ms +17 lease\(s\)'
        $run.Text | Should -Match 'by AddressState: Active 13, ActiveReservation 1, Declined 1, Expired 1, Offered 1'
        $run.Text | Should -Match 'Get-DhcpServerv4Reservation +\d+ ms +1 reservation\(s\); Type: Dhcp 1; 1 with an ActiveReservation lease'
        $run.Text | Should -Not -Match $script:Leak
    }

    It 'Counts a scope''s exclusion ranges and says their property names, without their addresses' {
        $run = Invoke-ProbeRun -Arguments '-ScopeId', '10.0.1.0'
        $run.Text | Should -Match 'Get-DhcpServerv4ExclusionRange +\d+ ms +1 range\(s\)\s+property names: EndRange, ScopeId, StartRange'
        @($run.Calls | Where-Object { $_ -match '^Get-DhcpServerv4ExclusionRange -ComputerName dhcp-01\.demo\.local -ScopeId 10\.0\.1\.0$' }).Count | Should -Be 1
        $run.Text | Should -Not -Match $script:Leak
        $run.File | Should -Not -Match $script:Leak
        # The scope read without -ScopeId has none.
        $none = Invoke-ProbeRun
        $none.Text | Should -Match 'Get-DhcpServerv4ExclusionRange +\d+ ms +0 range\(s\)'
        $none.Text | Should -Not -Match 'Get-DhcpServerv4ExclusionRange +\d+ ms +0 range\(s\)\s+property names'
    }

    It 'Says which options the scope and the server set, by their numbers, never their values' {
        $run = Invoke-ProbeRun -Arguments '-ScopeId', '10.0.1.0'
        $run.Text | Should -Match 'Get-DhcpServerv4OptionValue, the scope +\d+ ms +1 option\(s\): 3\s+property names: .*OptionId'
        $run.Text | Should -Match 'Get-DhcpServerv4OptionValue, the server +\d+ ms +2 option\(s\): 6, 15\s'
        $run.Text | Should -Not -Match $script:Leak
        $run.File | Should -Not -Match $script:Leak
    }

    It 'Says an error on the exclusions, by its codes, and goes on with the scope' {
        $modules = New-ProbeModule 'refused' @'
$null = Enter-FakeCall 'Get-DhcpServerv4ExclusionRange' $PSBoundParameters $PSCmdlet
Write-FakeError $PSCmdlet 'DHCP' 20005 "Failed to get the exclusions of scope $ScopeId on the DHCP server $ComputerName" ObjectNotFound "$ScopeId"
'@
        $run = Invoke-ProbeRun @{ PSModulePath = $modules } -Arguments '-ScopeId', '10.0.1.0'
        $run.Text | Should -Match 'loads natively; ModuleType Manifest, version 99\.0'
        $run.Text | Should -Match 'Get-DhcpServerv4ExclusionRange +\d+ ms +ERROR .*\[DHCP 20005,Get-DhcpServerv4ExclusionRange\] +-> Dhcp\.ps1 reads it as a FAILURE: other \(\w+\)'
        $run.Text | Should -Match 'Get-DhcpServerv4Lease -AllLeases +\d+ ms +17 lease\(s\)'
        $run.Text | Should -Match 'Get-DhcpServerv4Reservation +\d+ ms +1 reservation\(s\)'
        $run.Text | Should -Match 'IPAddress, leased +\d+ ms +1 lease\(s\)'
        $run.Text | Should -Match 'a scope +120 \(today 120\): slowest \d+\.\d s'
        $run.Text | Should -Not -Match 'PROBE ERROR'
        $run.Text | Should -Not -Match $script:Leak
        $run.File | Should -Not -Match $script:Leak
    }

    It 'Leaves the time of the exclusions out of the scope''s limit' {
        $modules = New-ProbeModule 'slow' @'
$null = Enter-FakeCall 'Get-DhcpServerv4ExclusionRange' $PSBoundParameters $PSCmdlet
Start-Sleep -Seconds 15
'@
        $run = Invoke-ProbeRun @{ PSModulePath = $modules } -Arguments '-ScopeId', '10.0.1.0'
        $run.Text | Should -Match 'loads natively; ModuleType Manifest, version 99\.0'
        [int][regex]::Match($run.Text, 'Get-DhcpServerv4ExclusionRange +(\d+) ms').Groups[1].Value | Should -BeGreaterThan 14000
        $scope = [regex]::Match($run.Text, 'a scope +\d+ \(today 120\): slowest (\d+\.\d) s')
        $scope.Success | Should -BeTrue
        [double]::Parse($scope.Groups[1].Value, [cultureinfo]::InvariantCulture) | Should -BeLessThan 15
    }

    It 'Looks up the address of a reservation with no lease, and says what came back, which Dhcp.ps1 drops' {
        $run = Invoke-ProbeRun -Arguments '-ScopeId', '10.0.8.0'
        $run.Text | Should -Match 'IPAddress, unused reservation +\d+ ms +1 lease\(s\), state InactiveReservation; Dhcp\.ps1 drops the InactiveReservation rows'
        $run.Text | Should -Match 'IPAddress, outside its scopes +\d+ ms +ERROR .*-> Dhcp\.ps1 reads it as: nothing found'
        $run.Text | Should -Not -Match $script:Leak
        $run.File | Should -Not -Match $script:Leak
    }

    It '-Server with an address AD doesn''t list is not read, and not repeated: the credentials would go to whoever holds it' {
        $run = Invoke-ProbeRun -Arguments '-Server', '10.99.99.99'
        $run.Text | Should -Match '-Server is an address that AD does not list'
        $run.Text | Should -Not -Match '10\.99'
        @($run.Calls | Where-Object { $_ -match '10\.99' }) | Should -BeNullOrEmpty
        # An address AD lists is read, by its name.
        $listed = Invoke-ProbeRun -Arguments '-Server', '10.0.0.21'
        $listed.Text | Should -Not -Match 'does not list'
        $listed.Text | Should -Match 'Server 1 +readable'
    }

    It 'Takes the id of an error that has a code and a command, with a space: <Id>' -ForEach @(
        @{ Id = 'DHCP 20013,Get-DhcpServerv4Lease'; Expected = $true }
        @{ Id = 'WIN32 5,Get-DhcpServerv4Scope'; Expected = $true }
        @{ Id = 'Windows System Error 1168,Get-DhcpServerv4Lease'; Expected = $true }
        @{ Id = 'Modules_ModuleNotFound,Microsoft.PowerShell.Commands.ImportModuleCommand'; Expected = $true }
        @{ Id = 'a free text, with spaces'; Expected = $false }
        @{ Id = 'WIN32 5 and more,Get-DhcpServerv4Scope'; Expected = $false }
    ) {
        . ([scriptblock]::Create((Get-ProbeFunction 'Get-FailureId')))
        $record = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('x'), $Id, [System.Management.Automation.ErrorCategory]::NotSpecified, $null)
        if ($Expected) { Get-FailureId $record | Should -BeExactly $Id } else { Get-FailureId $record | Should -BeNullOrEmpty }
    }

    It '-ScopeId of a scope no server has says so, without repeating it' {
        $run = Invoke-ProbeRun -Arguments '-ScopeId', '10.99.99.0'
        $run.Text | Should -Match 'on none of the servers read'
        $run.Text | Should -Not -Match '10\.99'
        @($run.Calls | Where-Object { $_ -match '-AllLeases' }) | Should -BeNullOrEmpty
    }

    It 'Past the limit, stops the call and goes on' {
        $run = Invoke-ProbeRun @{ REPERE_FAKEAD_DHCP_DELAY = '3' } -Arguments '-Server', 'dhcp-01', '-Limit', '1'
        $run.Text | Should -Match 'Get-DhcpServerInDC +\d+ ms +NO ANSWER in 1 s; stopped in \d+ ms'
        $run.Text | Should -Match 'Get-DhcpServerv4Scope +\d+ ms +NO ANSWER in 1 s'
        $run.Text | Should -Match 'Server 1 +NOT readable: no answer in time'
        $run.Text | Should -Match 'list of servers +30 \(today 30\): slowest at least \d+\.\d s'
        $run.Text | Should -Not -Match $script:Leak
    }

    It 'Without the list of servers, and no -Server, stops' {
        $run = Invoke-ProbeRun @{ REPERE_FAKEAD_DHCP_DELAY = '3' } -Arguments '-Limit', '1'
        $run.Text | Should -Match 'Get-DhcpServerInDC +\d+ ms +NO ANSWER in 1 s'
        $run.Text | Should -Match 'Stopped: without the list of servers'
    }

    It '-Detail does nothing when the output is redirected, and says so: the messages name servers and a redirection keeps them' {
        $run = Invoke-ProbeRun -Arguments '-Detail'
        $run.Text | Should -Match '\(-Detail ignored: the output is redirected or piped'
        $run.Text | Should -Not -Match 'don''t paste'
        $run.Text | Should -Not -Match 'Access is denied'
        $run.File | Should -Not -Match 'Access is denied'
        $run.File | Should -Not -Match '\(don''t paste\)'
    }

    It 'Without -Detail, says nothing of it' {
        (Invoke-ProbeRun).Text | Should -Not -Match 'Detail ignored'
    }

    It '-Detail''s messages go to the screen only: not in what a pipe or a redirection keeps' {
        $run = Invoke-ProbeRun -Arguments '-Detail' -PipelineOnly
        $run.Text | Should -Match 'NOT readable: access denied'
        $run.Text | Should -Not -Match 'don''t paste'
        $run.Text | Should -Not -Match 'Access is denied'
    }

    It 'Says « not run » for a step that never ran, and not an error of its own' {
        . ([scriptblock]::Create((Get-ProbeFunction 'Get-FailureKind')))
        . ([scriptblock]::Create((Get-ProbeFunction 'Get-FailureException')))
        . ([scriptblock]::Create((Get-ProbeFunction 'Get-Why')))
        Get-Why ([pscustomobject]@{ TimedOut = $false; Failure = $null }) | Should -BeExactly 'not run'
        Get-Why ([pscustomobject]@{ TimedOut = $true; Failure = $null }) | Should -BeExactly 'no answer in time'
    }

    It 'Takes the code in an error''s id for what Dhcp.ps1 would: <Id>' -ForEach @(
        @{ Id = 'DHCP 20013,Get-DhcpServerv4Lease'; Expected = 'not found' }
        @{ Id = 'DHCP 20016,Get-DhcpServerv4Lease'; Expected = 'not found' }
        @{ Id = 'WIN32 1753,Get-DhcpServerv4Scope'; Expected = 'service stopped' }
        @{ Id = 'Windows System Error 1168,Get-DhcpServerv4Failover'; Expected = 'not found' }
        @{ Id = 'WIN32 1168,Get-DhcpServerv4Failover'; Expected = 'not found' }
        @{ Id = 'WIN32 5,Get-DhcpServerv4Scope'; Expected = 'access denied' }
        @{ Id = 'WIN32 1722,Get-DhcpServerv4Scope'; Expected = 'RPC' }
        @{ Id = 'DHCP 21000,Get-DhcpServerv4Lease'; Expected = '' }
        @{ Id = 'WIN32 11680,Get-DhcpServerv4Lease'; Expected = '' }
    ) {
        . ([scriptblock]::Create((Get-ProbeFunction 'Get-FailureKind')))
        $record = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('x'), $Id, [System.Management.Automation.ErrorCategory]::NotSpecified, $null)
        Get-FailureKind $record | Should -BeExactly $Expected
        # Inside another error, as the module's cmdlets raise them.
        Get-FailureKind ([System.Management.Automation.RuntimeException]::new('x', $null, $record)) | Should -BeExactly $Expected
    }

    It 'Without the module, says so and stops' {
        if (Get-Module -ListAvailable -Name DhcpServer) { Set-ItResult -Skipped -Because 'this computer has the DHCP Server tools' }
        $run = Invoke-ProbeRun @{ PSModulePath = Join-Path $script:Folder 'empty' }
        $run.Text | Should -Match 'DhcpServer module available +\d+ ms +none found'
        $run.Text | Should -Match 'Stopped: no DhcpServer module'
        $run.Text | Should -Not -Match '== The DHCP servers'
        $run.Calls | Should -BeNullOrEmpty
    }

    It 'Refuses <Given>, without repeating it' -ForEach @(
        @{ Given = 'a server that isn''t one'; Arguments = '-Server', 'https://secret' }
        @{ Given = 'a scope that isn''t an address'; Arguments = '-ScopeId', 'secret' }
        @{ Given = 'a limit of 0'; Arguments = '-Limit', '0' }
    ) {
        $run = Invoke-ProbeRun -Arguments $Arguments
        $run.Text | Should -Match 'give -'
        $run.Text | Should -Not -Match $script:Leak
        $run.Calls | Should -BeNullOrEmpty
    }
}

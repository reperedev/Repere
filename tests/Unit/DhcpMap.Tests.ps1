# What each address of a DHCP scope is (DhcpMap.ps1), with no window and no read: the map of a scope from its rows and
# exclusions, the free addresses, the /24s of a subnet, what there is to draw, and where the keys go.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')

    function Get-TestNumber([string]$Address) { ConvertTo-DhcpAddressNumber $Address }
    function New-TestScope([string]$Id, [int]$Bits, [string]$From, [string]$To) {
        $mask = ConvertFrom-DhcpAddressNumber (4294967296L - (1L -shl (32 - $Bits)))
        [pscustomobject]@{ ScopeId = $Id; Mask = $mask; StartRange = $From; EndRange = $To }
    }
    # As much of a lease row and of a reservation row as the map looks at: a reservation has no State.
    function New-TestLease([string]$Address, [string]$State = 'Active') { [pscustomobject]@{ IPAddress = $Address; State = $State } }
    function New-TestReservation([string]$Address) { [pscustomobject]@{ IPAddress = $Address } }
    function New-TestRead([object[]]$Leases = @(), [object[]]$Reservations = @()) { [pscustomobject]@{ Leases = $Leases; Reservations = $Reservations } }
    function New-TestExclusion([string]$From, [string]$To) { [pscustomobject]@{ Start = (Get-TestNumber $From); End = (Get-TestNumber $To) } }
    function Get-TestMap([object[]]$Leases = @(), [object[]]$Reservations = @(), [object[]]$Exclusions = @()) {
        # A /24 whose range is .10 to .209: 200 addresses.
        Get-DhcpAddressMap (New-TestScope '10.0.1.0' 24 '10.0.1.10' '10.0.1.209') (New-TestRead $Leases $Reservations) $Exclusions
    }
    function Get-TestState($Map, [string]$Address) { Get-DhcpAddressState $Map (Get-TestNumber $Address) }
    function Get-TestAddress($Number) { if ($null -ne $Number) { ConvertFrom-DhcpAddressNumber $Number } }
    function Get-TestNext($Map, [string]$After) { Get-TestAddress (Get-DhcpNextFree $Map $(if ($After) { Get-TestNumber $After })) }
}

Describe 'The map of a scope''s addresses' {
    It 'Maps a /<Bits>: its subnet, its free range, its /24s and what there is to draw' -ForEach @(
        @{ Bits = 24; Id = '10.0.1.0'; From = '10.0.1.10'; To = '10.0.1.209'; Last = '10.0.1.255'; Size = 200; Blocks = 1; First = '10.0.1.x'; Totals = 200, 200; View = 'Cells' }
        @{ Bits = 22; Id = '10.0.4.0'; From = '10.0.4.1'; To = '10.0.7.254'; Last = '10.0.7.255'; Size = 1022; Blocks = 4; First = '10.0.4.x'; Totals = 255, 255; View = 'Cells' }
        @{ Bits = 25; Id = '10.0.1.128'; From = '10.0.1.130'; To = '10.0.1.250'; Last = '10.0.1.255'; Size = 121; Blocks = 1; First = '10.0.1.x'; Totals = 121, 121; View = 'Cells' }
        @{ Bits = 28; Id = '10.0.1.16'; From = '10.0.1.17'; To = '10.0.1.30'; Last = '10.0.1.31'; Size = 14; Blocks = 1; First = '10.0.1.x'; Totals = 14, 14; View = 'Cells' }
        @{ Bits = 16; Id = '172.21.0.0'; From = '172.21.0.10'; To = '172.21.255.250'; Last = '172.21.255.255'; Size = 65521; Blocks = 256; First = '172.21.0.x'; Totals = 246, 251; View = 'Blocks' }
    ) {
        $map = Get-DhcpAddressMap (New-TestScope $Id $Bits $From $To) (New-TestRead) @()
        Get-TestAddress $map.Network | Should -BeExactly $Id
        Get-TestAddress $map.Last | Should -BeExactly $Last
        Get-TestAddress $map.Start | Should -BeExactly $From
        Get-TestAddress $map.End | Should -BeExactly $To
        Get-TestAddress $map.FirstFree | Should -BeExactly $From
        Get-TestAddress $map.LongestStart | Should -BeExactly $From
        $map.LongestCount | Should -Be $Size
        $all = @(Get-DhcpMapBlock $map)
        $all.Count | Should -Be $Blocks
        $all[0].Label | Should -BeExactly $First
        $all[0].Total | Should -Be $Totals[0]
        $all[-1].Total | Should -Be $Totals[1]
        ($all | Measure-Object Total -Sum).Sum | Should -Be $Size
        ($all | Measure-Object Taken -Sum).Sum | Should -Be 0
        # A /24's part of the subnet: the whole subnet when it's smaller than one.
        Get-TestAddress $all[0].Start | Should -BeExactly $Id
        Get-TestAddress $all[-1].End | Should -BeExactly $Last
        (Get-DhcpMapView $map $null).Kind | Should -BeExactly $View
    }

    It 'Says <Address> is <State>' -ForEach @(
        @{ Address = '10.0.1.0'; State = 'Outside' }
        @{ Address = '10.0.1.9'; State = 'Outside' }
        @{ Address = '10.0.1.10'; State = 'Free' }
        @{ Address = '10.0.1.14'; State = 'Active' }
        @{ Address = '10.0.1.19'; State = 'Expired' }
        @{ Address = '10.0.1.20'; State = 'Reserved' }
        @{ Address = '10.0.1.100'; State = 'Excluded' }
        @{ Address = '10.0.1.109'; State = 'Excluded' }
        @{ Address = '10.0.1.110'; State = 'Free' }
        @{ Address = '10.0.1.209'; State = 'Free' }
        @{ Address = '10.0.1.210'; State = 'Outside' }
        @{ Address = '10.0.1.255'; State = 'Outside' }
    ) {
        $map = Get-TestMap @((New-TestLease '10.0.1.14'), (New-TestLease '10.0.1.19' 'Expired')) @((New-TestReservation '10.0.1.20')) @((New-TestExclusion '10.0.1.100' '10.0.1.109'))
        Get-TestState $map $Address | Should -BeExactly $State
    }

    It 'Takes the rows as the reads give them' {
        $lease = [pscustomobject]@{
            IPAddress = [System.Net.IPAddress]::Parse('10.0.1.18'); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = '00-15-5d-0a-12-08'; HostName = 'ord-08'
            AddressState = 'ActiveReservation'; LeaseExpiryTime = $null; Description = $null
        }
        $reservation = [pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.1.20'); ScopeId = [System.Net.IPAddress]::Parse('10.0.1.0'); ClientId = '00-17-c8-3a-5e-14'; Name = 'IMP'; Description = $null }
        $map = Get-TestMap @(ConvertTo-DhcpLeaseRowList @($lease) 'dhcp-01.demo.local' 'Postes' ([datetime]::Now)) @(ConvertTo-DhcpReservationRow $reservation 'dhcp-01.demo.local' 'Postes')
        Get-TestState $map '10.0.1.18' | Should -BeExactly 'ActiveReservation'
        Get-TestState $map '10.0.1.20' | Should -BeExactly 'Reserved'
        $map.Rows[(Get-TestNumber '10.0.1.20')].Name | Should -BeExactly 'IMP'
    }

    It 'Finds the longest free stretch, the first of those as long' {
        $map = Get-TestMap @((New-TestLease '10.0.1.59'), (New-TestLease '10.0.1.109'), (New-TestLease '10.0.1.159'))
        Get-TestAddress $map.FirstFree | Should -BeExactly '10.0.1.10'
        Get-TestAddress $map.LongestStart | Should -BeExactly '10.0.1.160'
        $map.LongestCount | Should -Be 50
        $map = Get-TestMap @((New-TestLease '10.0.1.60'), (New-TestLease '10.0.1.111'), (New-TestLease '10.0.1.160'))
        Get-TestAddress $map.LongestStart | Should -BeExactly '10.0.1.10'
        $map.LongestCount | Should -Be 50
    }

    It 'Has no free address when the range is full' {
        $map = Get-TestMap @(10..209 | ForEach-Object { New-TestLease "10.0.1.$_" })
        $map.FirstFree | Should -BeNullOrEmpty
        $map.LongestStart | Should -BeNullOrEmpty
        $map.LongestCount | Should -Be 0
        Get-TestNext $map | Should -BeNullOrEmpty
        Get-TestNext $map '10.0.1.50' | Should -BeNullOrEmpty
        $block = @(Get-DhcpMapBlock $map)[0]
        $block.Taken | Should -Be 200
        $block.Total | Should -Be 200
    }

    It 'Counts exclusions that <Case> once an address, within the range' -ForEach @(
        @{ Case = 'overlap'; Ranges = @(@('20', '40'), @('30', '50')); Taken = 31; First = '10'; Longest = '51'; Count = 159 }
        @{ Case = 'touch'; Ranges = @(@('20', '29'), @('30', '39')); Taken = 20; First = '10'; Longest = '40'; Count = 170 }
        @{ Case = 'hold one another'; Ranges = @(@('20', '60'), @('30', '35')); Taken = 41; First = '10'; Longest = '61'; Count = 149 }
        @{ Case = 'start before the range'; Ranges = @(, @('1', '19')); Taken = 10; First = '20'; Longest = '20'; Count = 190 }
        @{ Case = 'end after the range'; Ranges = @(, @('200', '255')); Taken = 10; First = '10'; Longest = '10'; Count = 190 }
        @{ Case = 'cover the range'; Ranges = @(, @('0', '255')); Taken = 200; First = $null; Longest = $null; Count = 0 }
        @{ Case = 'lie outside it'; Ranges = @(@('1', '9'), @('210', '220')); Taken = 0; First = '10'; Longest = '10'; Count = 200 }
    ) {
        # Given in no order: the last one first.
        $exclusions = @(foreach ($range in $Ranges) { New-TestExclusion "10.0.1.$($range[0])" "10.0.1.$($range[1])" })
        [array]::Reverse($exclusions)
        $map = Get-TestMap -Exclusions $exclusions
        Get-TestAddress $map.FirstFree | Should -BeExactly $(if ($First) { "10.0.1.$First" })
        Get-TestAddress $map.LongestStart | Should -BeExactly $(if ($Longest) { "10.0.1.$Longest" })
        $map.LongestCount | Should -Be $Count
        $block = @(Get-DhcpMapBlock $map)[0]
        $block.Taken | Should -Be $Taken
        $block.Total | Should -Be 200
        Get-TestNext $map | Should -BeExactly $(if ($First) { "10.0.1.$First" })
    }

    It 'Says a reservation in an excluded range is a reservation, and counts it once' {
        $map = Get-TestMap -Reservations @((New-TestReservation '10.0.1.105')) -Exclusions @((New-TestExclusion '10.0.1.100' '10.0.1.109'))
        Get-TestState $map '10.0.1.105' | Should -BeExactly 'Reserved'
        @(Get-DhcpMapBlock $map)[0].Taken | Should -Be 10
    }

    It 'Takes the lease of an address that has a reservation too, and counts it once' {
        $map = Get-TestMap @((New-TestLease '10.0.1.18' 'ActiveReservation')) @((New-TestReservation '10.0.1.18'))
        $map.Rows.Count | Should -Be 1
        Get-TestState $map '10.0.1.18' | Should -BeExactly 'ActiveReservation'
        @(Get-DhcpMapBlock $map)[0].Taken | Should -Be 1
    }

    It 'Leaves out a row whose address isn''t one' {
        $map = Get-TestMap @((New-TestLease 'abc'), (New-TestLease ''), (New-TestLease '10.0.1'), (New-TestLease '10.0.1.x'), (New-TestLease 'fe80::1'), (New-TestLease '10.0.1.14'))
        $map.Rows.Count | Should -Be 1
        @(Get-DhcpMapBlock $map)[0].Taken | Should -Be 1
    }

    It 'Says a reservation outside the range is one, and counts nothing outside the range' {
        $map = Get-TestMap -Reservations @((New-TestReservation '10.0.1.5'), (New-TestReservation '10.0.1.250'))
        Get-TestState $map '10.0.1.5' | Should -BeExactly 'Reserved'
        Get-TestAddress $map.FirstFree | Should -BeExactly '10.0.1.10'
        $map.LongestCount | Should -Be 200
        @(Get-DhcpMapBlock $map)[0].Taken | Should -Be 0
    }

    It 'Takes no exclusion from an empty list that came as $null' {
        $map = Get-DhcpAddressMap (New-TestScope '10.0.1.0' 24 '10.0.1.10' '10.0.1.209') (New-TestRead) $null
        @($map.Exclusions).Count | Should -Be 0
        Get-TestState $map '10.0.1.10' | Should -BeExactly 'Free'
    }

    It 'Makes no map of a scope with <Case>' -ForEach @(
        @{ Case = 'a range that ends before it starts'; Id = '10.0.1.0'; Mask = '255.255.255.0'; From = '10.0.1.20'; To = '10.0.1.10' }
        @{ Case = 'a mask that isn''t an address'; Id = '10.0.1.0'; Mask = ''; From = '10.0.1.10'; To = '10.0.1.20' }
        @{ Case = 'a range that isn''t addresses'; Id = '10.0.1.0'; Mask = '255.255.255.0'; From = 'x'; To = '10.0.1.20' }
    ) {
        $scope = [pscustomobject]@{ ScopeId = $Id; Mask = $Mask; StartRange = $From; EndRange = $To }
        Get-DhcpAddressMap $scope (New-TestRead) @() | Should -BeNullOrEmpty
    }

    It 'Counts in a /24 only what the subnet holds of a range that goes past it' {
        $map = Get-DhcpAddressMap (New-TestScope '10.0.1.0' 24 '10.0.1.200' '10.0.2.20') (New-TestRead @((New-TestLease '10.0.1.201'), (New-TestLease '10.0.2.5'))) @()
        $all = @(Get-DhcpMapBlock $map)
        $all.Count | Should -Be 1
        $all[0].Total | Should -Be 56
        $all[0].Taken | Should -Be 1
    }

    It 'Gives each /24 its own count, one outside the range none' {
        $scope = New-TestScope '10.0.0.0' 22 '10.0.0.250' '10.0.2.9'
        $read = New-TestRead @((New-TestLease '10.0.0.251'), (New-TestLease '10.0.1.7'), (New-TestLease '10.0.2.200'))
        $map = Get-DhcpAddressMap $scope $read @((New-TestExclusion '10.0.0.254' '10.0.1.3'))
        $all = @(Get-DhcpMapBlock $map)
        @($all | ForEach-Object Label) | Should -Be '10.0.0.x', '10.0.1.x', '10.0.2.x', '10.0.3.x'
        @($all | ForEach-Object Total) | Should -Be 6, 256, 10, 0
        @($all | ForEach-Object Taken) | Should -Be 3, 5, 0, 0
    }

    It 'Agrees with a count address by address, on 300 scopes made at random' {
        # The same every run: a scope over two /24s, with leases and reservations in and around its range, and exclusions
        # that may overlap.
        $random = [Random]::new(7)
        $base = Get-TestNumber '10.0.0.0'
        $wrong = [System.Collections.Generic.List[string]]::new()
        foreach ($try in 1..300) {
            $from = $base + $random.Next(200, 260)
            $to = $from + $random.Next(0, 80)
            $scope = New-TestScope '10.0.0.0' 23 (Get-TestAddress $from) (Get-TestAddress $to)
            $leases = @(for ($k = $random.Next(0, 60); $k -gt 0; $k--) { New-TestLease (Get-TestAddress ($base + $random.Next(180, 360))) })
            $reservations = @(for ($k = $random.Next(0, 8); $k -gt 0; $k--) { New-TestReservation (Get-TestAddress ($base + $random.Next(180, 360))) })
            $exclusions = @(for ($k = $random.Next(0, 4); $k -gt 0; $k--) {
                    $at = $base + $random.Next(180, 350)
                    [pscustomobject]@{ Start = $at; End = $at + $random.Next(0, 20) }
                })
            $map = Get-DhcpAddressMap $scope (New-TestRead $leases $reservations) $exclusions

            # One address at a time.
            $free = [System.Collections.Generic.List[long]]::new()
            $run = 0L; $best = 0L; $bestAt = $null
            $taken = 0, 0
            $total = 0, 0
            for ($n = $from; $n -le $to + 1; $n++) {
                $state = if ($n -le $to) { Get-DhcpAddressState $map $n }
                if ($state -eq 'Free') { $free.Add($n); $run++ }
                else { if ($run -gt $best) { $best = $run; $bestAt = $n - $run }; $run = 0L }
                if ($n -gt $to) { continue }
                $block = ($n - $base) -shr 8
                $total[$block]++
                if ($state -ne 'Free') { $taken[$block]++ }
            }
            $first = if ($free.Count) { $free[0] }
            $said = "$($map.FirstFree)|$($map.LongestStart)|$($map.LongestCount)"
            if ($said -cne "$first|$bestAt|$best") { $wrong.Add("$try : $said for $first|$bestAt|$best") }
            $blocks = @(Get-DhcpMapBlock $map)
            $said = "$(@($blocks | ForEach-Object Taken) -join ',') of $(@($blocks | ForEach-Object Total) -join ',')"
            if ($said -cne "$($taken -join ',') of $($total -join ',')") { $wrong.Add("$try : blocks $said for $($taken -join ',') of $($total -join ',')") }
            foreach ($after in @($null, ($base + $random.Next(180, 360)), ($base + $random.Next(180, 360)), $to)) {
                $expected = if ($null -ne $after) { $free | Where-Object { $_ -gt $after } | Select-Object -First 1 }
                if ($null -eq $expected) { $expected = $first }
                $next = Get-DhcpNextFree $map $after
                if ("$next" -cne "$expected") { $wrong.Add("$try : after $after, $next for $expected") }
            }
        }
        $wrong | Should -BeNullOrEmpty
    }

    It 'Counts each /24 as address by address, with exclusions that overlap, touch or go past the subnet, and rows anywhere' {
        $random = [Random]::new(11)
        $base = Get-TestNumber '10.0.4.0'
        $wrong = [System.Collections.Generic.List[string]]::new()
        foreach ($try in 1..60) {
            # A /22, its range past it now and then, at either end.
            $from = $base + $random.Next(-40, 300)
            $to = $base + $random.Next(600, 1100)
            $leases = @(for ($k = $random.Next(0, 200); $k -gt 0; $k--) { New-TestLease (Get-TestAddress ($base + $random.Next(-60, 1100))) })
            $exclusions = @(for ($k = $random.Next(0, 6); $k -gt 0; $k--) {
                    $at = $base + $random.Next(-60, 1060)
                    $end = $at + $random.Next(0, 300)
                    [pscustomobject]@{ Start = $at; End = $end }
                    # One that touches it.
                    if ($k % 2) { [pscustomobject]@{ Start = $end + 1; End = $end + 1 + $random.Next(0, 9) } }
                })
            $map = Get-DhcpAddressMap (New-TestScope '10.0.4.0' 22 (Get-TestAddress $from) (Get-TestAddress $to)) (New-TestRead $leases) $exclusions
            $taken = 0, 0, 0, 0
            $total = 0, 0, 0, 0
            for ($n = $base; $n -lt $base + 1024; $n++) {
                if ($n -lt $from -or $n -gt $to) { continue }
                $block = ($n - $base) -shr 8
                $total[$block]++
                $in = $map.Rows.ContainsKey($n)
                foreach ($each in $exclusions) { if ($n -ge $each.Start -and $n -le $each.End) { $in = $true } }
                if ($in) { $taken[$block]++ }
            }
            $blocks = @(Get-DhcpMapBlock $map)
            $said = "$(@($blocks | ForEach-Object Taken) -join ',') of $(@($blocks | ForEach-Object Total) -join ',')"
            if ($said -cne "$($taken -join ',') of $($total -join ',')") { $wrong.Add("$try : $said for $($taken -join ',') of $($total -join ',')") }
        }
        $wrong | Should -BeNullOrEmpty
    }

    It 'Finds a lease read by its number, and one without by its address' {
        $lease = ConvertTo-DhcpLeaseRow ([pscustomobject]@{ IPAddress = [System.Net.IPAddress]::Parse('10.0.1.14'); ScopeId = '10.0.1.0'; ClientId = ''; HostName = ''; AddressState = 'Active'; LeaseExpiryTime = $null; Description = '' }) 's' '' ([datetime]::Now)
        $other = New-TestLease '10.0.1.15'
        $map = Get-TestMap @($lease, $other) @((New-TestReservation '10.0.1.14'))
        $map.Rows.Count | Should -Be 2
        [object]::ReferenceEquals($map.Rows[(Get-TestNumber '10.0.1.14')], $lease) | Should -BeTrue
        [object]::ReferenceEquals($map.Rows[(Get-TestNumber '10.0.1.15')], $other) | Should -BeTrue
    }

    It 'Goes from one free address to the next, over what is taken or excluded, round to the first' {
        $map = Get-DhcpAddressMap (New-TestScope '10.0.1.0' 24 '10.0.1.10' '10.0.1.18') (New-TestRead @((New-TestLease '10.0.1.11'), (New-TestLease '10.0.1.18'))) @((New-TestExclusion '10.0.1.13' '10.0.1.15'))
        Get-TestNext $map | Should -BeExactly '10.0.1.10'
        Get-TestNext $map '10.0.1.10' | Should -BeExactly '10.0.1.12'
        Get-TestNext $map '10.0.1.12' | Should -BeExactly '10.0.1.16' -Because 'the exclusion is stepped over'
        Get-TestNext $map '10.0.1.16' | Should -BeExactly '10.0.1.17'
        Get-TestNext $map '10.0.1.17' | Should -BeExactly '10.0.1.10'
        Get-TestNext $map '10.0.1.200' | Should -BeExactly '10.0.1.10' -Because 'the address chosen may be past the range'
        Get-TestNext $map '10.0.1.0' | Should -BeExactly '10.0.1.10' -Because 'or before it'
    }

    It 'Maps 65,000 leases in under 3 s, and counts their /24s and finds the next free address as fast' {
        # Wide limits, for a slow CI: each takes under 1 s on a 3-core PC.
        $leases = @(for ($i = 10; $i -lt 65010; $i++) { New-TestLease "172.21.$($i -shr 8).$($i -band 255)" })
        $scope = New-TestScope '172.21.0.0' 16 '172.21.0.10' '172.21.255.250'
        $read = New-TestRead $leases
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $map = Get-DhcpAddressMap $scope $read @()
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 3
        $map.Rows.Count | Should -Be 65000
        Get-TestAddress $map.FirstFree | Should -BeExactly '172.21.253.242'
        $watch.Restart()
        $all = @(Get-DhcpMapBlock $map)
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 3
        ($all | Measure-Object Taken -Sum).Sum | Should -Be 65000
        $watch.Restart()
        Get-TestNext $map '172.21.0.9' | Should -BeExactly '172.21.253.242'
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 3
    }
}

Describe 'What the map draws' {
    BeforeAll {
        function Get-TestView([int]$Bits, [string]$Id, [string]$Block) {
            $number = Get-TestNumber $Id
            $map = Get-DhcpAddressMap (New-TestScope $Id $Bits (Get-TestAddress ($number + 1)) (Get-TestAddress ($number + 200))) (New-TestRead) @()
            $view = Get-DhcpMapView $map $(if ($Block) { Get-TestNumber $Block })
            "$($view.Kind) $(Get-TestAddress $view.First) $(Get-TestAddress $view.Last)"
        }
    }

    It '<Case>' -ForEach @(
        @{ Case = 'Draws a /22, 1,024 addresses, whole'; Bits = 22; Id = '10.0.4.0'; Block = ''; Said = 'Cells 10.0.4.0 10.0.7.255' }
        @{ Case = 'Draws a /22 whole even with a /24 of it chosen'; Bits = 22; Id = '10.0.4.0'; Block = '10.0.5.0'; Said = 'Cells 10.0.4.0 10.0.7.255' }
        @{ Case = 'Shows the /24s of a /21, just over 1,024 addresses'; Bits = 21; Id = '10.0.8.0'; Block = ''; Said = 'Blocks 10.0.8.0 10.0.15.255' }
        @{ Case = 'Draws the /24 of a /21 that was chosen'; Bits = 21; Id = '10.0.8.0'; Block = '10.0.10.0'; Said = 'Cells 10.0.10.0 10.0.10.255' }
        @{ Case = 'Chooses a /24 by any address of it'; Bits = 21; Id = '10.0.8.0'; Block = '10.0.15.77'; Said = 'Cells 10.0.15.0 10.0.15.255' }
        @{ Case = 'Chooses no /24 by an address before the subnet'; Bits = 21; Id = '10.0.8.0'; Block = '10.0.7.255'; Said = 'Blocks 10.0.8.0 10.0.15.255' }
        @{ Case = 'Chooses no /24 by an address after the subnet'; Bits = 21; Id = '10.0.8.0'; Block = '10.0.16.0'; Said = 'Blocks 10.0.8.0 10.0.15.255' }
        @{ Case = 'Shows the 1,024 /24s of a /14'; Bits = 14; Id = '10.4.0.0'; Block = ''; Said = 'Blocks 10.4.0.0 10.7.255.255' }
        @{ Case = 'Draws a /24 of a /14'; Bits = 14; Id = '10.4.0.0'; Block = '10.6.3.1'; Said = 'Cells 10.6.3.0 10.6.3.255' }
        @{ Case = 'Draws no map of a /13'; Bits = 13; Id = '10.8.0.0'; Block = ''; Said = 'TooLarge 10.8.0.0 10.15.255.255' }
        @{ Case = 'Draws no map of a /13, a /24 of it chosen or not'; Bits = 13; Id = '10.8.0.0'; Block = '10.9.0.0'; Said = 'TooLarge 10.8.0.0 10.15.255.255' }
    ) {
        Get-TestView $Bits $Id $Block | Should -BeExactly $Said
    }
}

Describe 'The squares of the map' {
    BeforeAll {
        function New-TestRow([string]$Address, [string]$Name, [string]$State, [string]$StateText) {
            # As the map draws a lease, or, without a State, a reservation.
            $row = [ordered]@{ IPAddress = $Address; Name = $Name; StateText = $StateText }
            if ($State) { $row.State = $State }
            [pscustomobject]$row
        }
        function Get-TestSquareList([string]$Name = 'ORD-04') {
            $leases = (New-TestRow '10.0.1.14' $Name 'Active' 'Actif'), (New-TestRow '10.0.1.15' '' 'Active' 'Actif'), (New-TestRow '10.0.1.5' 'ORD-05' 'Expired' 'Expiré')
            $map = Get-TestMap -Leases $leases -Reservations (New-TestRow '10.0.1.102' 'IMP-01' '' 'Libre') -Exclusions (New-TestExclusion '10.0.1.100' '10.0.1.109')
            $squares = Get-DhcpMapSquare $map $map.Network $map.Last
            @{ Map = $map; Squares = $squares; Leases = $leases }
        }
    }

    It 'Has a square for each address, in order, with its state, its row and what is said of it' {
        $given = Get-TestSquareList
        $squares = $given.Squares
        $squares.Count | Should -Be 256
        for ($i = 0; $i -lt 256; $i++) {
            if ($squares[$i].Number -ne $given.Map.Network + $i -or $squares[$i].Address -cne "10.0.1.$i" -or $squares[$i].State -cne (Get-DhcpAddressState $given.Map $squares[$i].Number)) { throw "Square $i" }
        }
        @(foreach ($i in 14, 15, 5, 102, 100, 20, 210) { $squares[$i].Spoken }) | Should -Be @('10.0.1.14, ORD-04, Actif', '10.0.1.15, Actif', '10.0.1.5, ORD-05, Expiré',
            '10.0.1.102, IMP-01, Réservation libre', '10.0.1.100, Exclue', '10.0.1.20, Libre', '10.0.1.210, Hors de la plage')
        [object]::ReferenceEquals($squares[14].Row, $given.Leases[0]) | Should -BeTrue
        $squares[20].Row | Should -BeNullOrEmpty
    }

    It 'Gives each address the state and the text of its number, in a view of <Case>' -ForEach @(
        @{ Case = 'a /22, its exclusions one over the other and past the range'; Id = '10.0.4.0'; Bits = 22; From = '10.0.4.10'; To = '10.0.7.200'; First = '10.0.4.0'; Last = '10.0.7.255' }
        @{ Case = 'a /26 that doesn''t start at 0'; Id = '10.0.4.64'; Bits = 26; From = '10.0.4.70'; To = '10.0.4.120'; First = '10.0.4.64'; Last = '10.0.4.127' }
        @{ Case = 'a /24 of a /16, outside the range'; Id = '10.0.0.0'; Bits = 16; From = '10.0.4.10'; To = '10.0.7.200'; First = '10.0.9.0'; Last = '10.0.9.255' }
        @{ Case = 'a /24 of a /16, where the range ends'; Id = '10.0.0.0'; Bits = 16; From = '10.0.4.10'; To = '10.0.7.200'; First = '10.0.7.0'; Last = '10.0.7.255' }
        @{ Case = 'a /24 of a /16, before the range'; Id = '10.0.0.0'; Bits = 16; From = '10.0.4.10'; To = '10.0.7.200'; First = '10.0.3.0'; Last = '10.0.3.255' }
    ) {
        $leases = foreach ($address in '10.0.4.72', '10.0.5.0', '10.0.6.255', '10.0.7.250', '10.0.9.3') { New-TestRow $address 'X' 'Active' 'Actif' }
        $exclusions = (New-TestExclusion '10.0.4.1' '10.0.4.75'), (New-TestExclusion '10.0.4.74' '10.0.4.80'), (New-TestExclusion '10.0.5.250' '10.0.6.5'), (New-TestExclusion '10.0.7.190' '10.0.7.210')
        $map = Get-DhcpAddressMap (New-TestScope $Id $Bits $From $To) (New-TestRead $leases (New-TestRow '10.0.4.76' 'R' '' 'Libre')) $exclusions
        $firstNumber = Get-TestNumber $First
        $squares = Get-DhcpMapSquare $map $firstNumber (Get-TestNumber $Last)
        $squares.Count | Should -Be ((Get-TestNumber $Last) - $firstNumber + 1)
        $wrong = for ($i = 0; $i -lt $squares.Count; $i++) {
            $square = $squares[$i]
            if ($square.Number -ne $firstNumber + $i -or $square.Address -cne (Get-TestAddress $square.Number) -or $square.State -cne (Get-DhcpAddressState $map $square.Number)) { $square.Address }
        }
        $wrong | Should -BeNullOrEmpty
    }

    It 'Makes the squares drawn say what new ones do, <Case>' -ForEach @(
        @{ Case = 'the same'; Change = {} }
        @{ Case = 'a name that changed'; Change = { $new.Squares = (Get-TestSquareList 'ORD-40').Squares } }
        @{ Case = 'a state that changed'; Change = { $new.Squares[14].State = 'Expired' } }
        @{ Case = 'a lease that went away'; Change = { $new.Squares[14] = [DhcpMapSquare]@{ Number = $new.Squares[14].Number; Address = '10.0.1.14'; State = 'Free'; Spoken = '10.0.1.14, Libre' } } }
        @{ Case = 'the addresses of another scope'; Change = { foreach ($square in $new.Squares) { $square.Number += 256; $square.Address = $square.Address.Replace('10.0.1.', '10.0.2.'); $square.Spoken = $square.Spoken.Replace('10.0.1.', '10.0.2.') } } }
    ) {
        $old, $new = (Get-TestSquareList), (Get-TestSquareList)
        . $Change
        $kept = @($old.Squares)
        # Not laid out: there's no container to draw again.
        $list = [System.Windows.Controls.ListBox]@{ ItemsSource = $old.Squares }
        Sync-DhcpMapSquare $list $old.Squares $new.Squares | Should -BeTrue
        $wrong = for ($i = 0; $i -lt 256; $i++) {
            if (-not [object]::ReferenceEquals($list.Items[$i], $kept[$i])) { "$i isn't the one drawn" }
            foreach ($name in 'Number', 'Address', 'State', 'Spoken') { if ($kept[$i].$name -cne $new.Squares[$i].$name) { "$i $name" } }
            if (-not [object]::ReferenceEquals($kept[$i].Row, $new.Squares[$i].Row)) { "$i Row" }
        }
        $wrong | Should -BeNullOrEmpty
    }

    It 'Leaves the squares drawn as they are for <Case>' -ForEach @(
        @{ Case = 'another number of them'; Change = { $new.Squares = $new.Squares[0..127] } }
        @{ Case = 'another text of the one under the mouse, whose tooltip may be open'; Change = { $new.Squares = (Get-TestSquareList 'ORD-40').Squares; Mock Get-DhcpMapPointed { $old.Squares[14] } } }
    ) {
        $old, $new = (Get-TestSquareList), (Get-TestSquareList)
        . $Change
        $list = [System.Windows.Controls.ListBox]@{ ItemsSource = $old.Squares }
        Sync-DhcpMapSquare $list $old.Squares $new.Squares | Should -BeFalse
        $old.Squares[14].Spoken | Should -BeExactly '10.0.1.14, ORD-04, Actif'
        [object]::ReferenceEquals($old.Squares[15].Row, $old.Leases[1]) | Should -BeTrue
    }

    It 'Changes the others while the one under the mouse says the same' {
        $old, $new = (Get-TestSquareList), (Get-TestSquareList 'ORD-40')
        Mock Get-DhcpMapPointed { $old.Squares[20] }
        Sync-DhcpMapSquare ([System.Windows.Controls.ListBox]@{ ItemsSource = $old.Squares }) $old.Squares $new.Squares | Should -BeTrue
        $old.Squares[14].Spoken | Should -BeExactly '10.0.1.14, ORD-40, Actif'
    }

    It 'Has nothing to keep the first time' { Sync-DhcpMapSquare ([System.Windows.Controls.ListBox]::new()) $null (Get-TestSquareList).Squares | Should -BeFalse }
}

Describe 'The size of the squares' {
    It 'Gives <Cell> px to each of the 32 in a row of <Width> px' -ForEach @(
        @{ Width = 1453; Cell = 32 }
        @{ Width = 1024; Cell = 32 }
        @{ Width = 1023.9; Cell = 31 }
        @{ Width = 744; Cell = 23 }
        @{ Width = 480; Cell = 15 }
        @{ Width = 10; Cell = 1 }
    ) {
        Get-DhcpMapCell $Width | Should -Be $Cell
    }

    It 'Gives a /24 cut by the range drawn the height of its own rows' {
        $first = ConvertTo-DhcpAddressNumber '10.0.4.0'
        @(Get-DhcpMapLabel $first ($first + 319) 30 | ForEach-Object { "$($_.Text) $($_.Height)" }) | Should -Be '10.0.4.x 240', '10.0.5.x 60'
    }
}

Describe 'The tiles of a subnet''s /24s' {
    It 'Puts 8 a row where the longest label is whole in an eighth of <Width> px, else 4' -ForEach @(
        @{ Width = 700; Label = 77; Columns = 8 }
        @{ Width = 700; Label = 78; Columns = 4 }
        @{ Width = 600; Label = 86; Columns = 4 }
    ) {
        Get-DhcpMapColumn $Width $Label | Should -Be $Columns
    }
}

Describe 'Where a key goes on the map' {
    # Offsets from the view's first address; a view of 256 addresses is 8 rows of 32 squares.
    It '<Key> from <From> goes to <To>, in a view of <Size>' -ForEach @(
        @{ Size = 256; Key = 'Left'; From = 0; To = 0 }
        @{ Size = 256; Key = 'Left'; From = 32; To = 31 }
        @{ Size = 256; Key = 'Right'; From = 31; To = 32 }
        @{ Size = 256; Key = 'Right'; From = 255; To = 255 }
        @{ Size = 256; Key = 'Up'; From = 31; To = 31 }
        @{ Size = 256; Key = 'Up'; From = 32; To = 0 }
        @{ Size = 256; Key = 'Down'; From = 223; To = 255 }
        @{ Size = 256; Key = 'Down'; From = 224; To = 224 }
        @{ Size = 256; Key = 'PageUp'; From = 0; To = 0 }
        @{ Size = 256; Key = 'PageUp'; From = 100; To = 0 }
        @{ Size = 256; Key = 'PageDown'; From = 100; To = 255 }
        @{ Size = 256; Key = 'PageDown'; From = 255; To = 255 }
        @{ Size = 1024; Key = 'PageDown'; From = 5; To = 261 }
        @{ Size = 1024; Key = 'PageUp'; From = 1023; To = 767 }
        @{ Size = 1024; Key = 'PageDown'; From = 900; To = 1023 }
        @{ Size = 256; Key = 'Home'; From = 100; To = 0 }
        @{ Size = 256; Key = 'Home'; From = 0; To = 0 }
        @{ Size = 256; Key = 'End'; From = 100; To = 255 }
        @{ Size = 256; Key = 'End'; From = 255; To = 255 }
        @{ Size = 16; Key = 'Up'; From = 3; To = 3 }
        @{ Size = 16; Key = 'Down'; From = 3; To = 3 }
        @{ Size = 16; Key = 'PageDown'; From = 3; To = 15 }
        @{ Size = 256; Key = 'Right'; From = -40; To = 1 }
        @{ Size = 256; Key = 'Left'; From = 400; To = 254 }
    ) {
        $first = Get-TestNumber '10.0.1.0'
        (Get-DhcpMapStep ($first + $From) $Key $first ($first + $Size - 1)) - $first | Should -Be $To
    }

    It 'Takes the keys as WPF gives them, PgUp and PgDn under their other names too' {
        Get-DhcpMapStep 600 ([System.Windows.Input.Key]::Prior) 0 1023 | Should -Be 344
        Get-DhcpMapStep 600 ([System.Windows.Input.Key]::Next) 0 1023 | Should -Be 856
    }

    It 'Leaves <Key> alone' -ForEach @(
        @{ Key = 'Enter' }, @{ Key = 'Escape' }, @{ Key = 'Tab' }, @{ Key = 'Space' }, @{ Key = 'C' }, @{ Key = 'LeftCtrl' }, @{ Key = 'F5' }
    ) {
        Get-DhcpMapStep 10 $Key 0 255 | Should -BeNullOrEmpty
    }
}

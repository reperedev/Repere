# DHCP: what each address of a scope is, for the map of its addresses. The lease or reservation of each address by number,
# with the free addresses (Get-DhcpAddressMap), one address's state (Get-DhcpAddressState) and the next free one
# (Get-DhcpNextFree). Then what the map draws: the /24s of a subnet (Get-DhcpMapBlock), all its addresses, its /24s or
# nothing (Get-DhcpMapView), and where a key goes (Get-DhcpMapStep). Only what's decided with no window.
#
# Addresses are numbers throughout (ConvertTo-DhcpAddressNumber), and a scope can have 65,000 leases: what goes over them
# does it in one plain loop, with no function called for each.
# Dot-sourced by the main script, after DhcpAnswer.ps1.

function Get-DhcpAddressMap {
    # The map of a scope ($Scope, the rail's row) from its read ($Read: Leases and Reservations) and its exclusions (Start
    # and End, both numbers, as Read-DhcpExclusion gives them): Network and Last, the subnet's first and last addresses;
    # Start and End, the range's; Rows, the lease or, without one, the reservation of each address that has one, by number;
    # Exclusions; FirstFree, the range's first free address ($null when none is); LongestStart and LongestCount, its
    # longest stretch of free addresses (the first of those as long; $null and 0 when none is free). $null for a scope
    # whose addresses can't be read, or whose range ends before it starts.
    param($Scope, $Read, [object[]]$Exclusions = @())
    $start = ConvertTo-DhcpAddressNumber $Scope.StartRange
    $end = ConvertTo-DhcpAddressNumber $Scope.EndRange
    $network = ConvertTo-DhcpAddressNumber $Scope.ScopeId
    $mask = ConvertTo-DhcpAddressNumber $Scope.Mask
    if ($null -in $start, $end, $network, $mask -or $end -lt $start) { return $null }
    # An « if » that gives an empty list gives $null: that's no exclusion either, not one that is nothing.
    if ($null -eq $Exclusions) { $Exclusions = @() }
    $rows = [System.Collections.Generic.Dictionary[long, object]]::new()
    # Reservations first: a lease of the same address takes its place. Split, not IPAddress.TryParse, whose [ref] takes
    # 0.7 s for 65,000 rows; the split takes 0.15 s.
    foreach ($list in $Read.Reservations, $Read.Leases) {
        foreach ($row in $list) {
            $part = $row.IPAddress.Split('.')
            if ($part.Count -ne 4) { continue }
            try { $rows[16777216L * $part[0] + 65536 * $part[1] + 256 * $part[2] + $part[3]] = $row } catch { continue }
        }
    }
    # What's taken, as intervals in order: each address that has a row, and the exclusions, which may overlap. The keys are
    # copied at once: added one by one to a list, 65,000 take 0.7 s. The loop leaves out what's outside the range.
    $from = [long[]]::new($rows.Count + $Exclusions.Count)
    $rows.Keys.CopyTo($from, 0)
    $to = [long[]]$from.Clone()
    for ($i = 0; $i -lt $Exclusions.Count; $i++) { $from[$rows.Count + $i] = $Exclusions[$i].Start; $to[$rows.Count + $i] = $Exclusions[$i].End }
    [Array]::Sort($from, $to)
    # $next: the first address not known to be taken. What lies between it and the next interval is free.
    $next = $start
    $free = $null
    $longest = 0L
    $longestAt = $null
    $count = $from.Length
    for ($i = 0; $i -le $count; $i++) {
        $stop = $end + 1
        if ($i -lt $count -and $from[$i] -lt $stop) { $stop = $from[$i] }
        $gap = $stop - $next
        if ($gap -gt 0) {
            if ($null -eq $free) { $free = $next }
            if ($gap -gt $longest) { $longest = $gap; $longestAt = $next }
        }
        if ($stop -gt $end) { break }
        if ($to[$i] -ge $next) { $next = $to[$i] + 1 }
    }
    [pscustomobject]@{
        Network = $network -band $mask; Last = ($network -band $mask) + (4294967295L - $mask); Start = $start; End = $end
        Rows = $rows; Exclusions = @($Exclusions); FirstFree = $free; LongestStart = $longestAt; LongestCount = $longest
    }
}

function Get-DhcpAddressState($Map, [long]$Number) {
    # What an address is: its lease's own State; Reserved for a reservation without a lease; without either, Outside the
    # range, Excluded from it, or Free. A reservation in an excluded range is a reservation, as many sites make them there.
    $row = $null
    if ($Map.Rows.ContainsKey($Number)) { $row = $Map.Rows[$Number] }
    if ($row) { return $(if ($row.PSObject.Properties['State']) { $row.State } else { 'Reserved' }) }
    if ($Number -lt $Map.Start -or $Number -gt $Map.End) { return 'Outside' }
    foreach ($each in $Map.Exclusions) { if ($Number -ge $each.Start -and $Number -le $each.End) { return 'Excluded' } }
    'Free'
}

function Get-DhcpNextFree($Map, $After) {
    # The first free address after $After (a number, or $null for the range's first), round to the start of the range;
    # $null when none is free. Free as Get-DhcpAddressState says it, but not asked address by address: in a full scope
    # nearly all of them are taken, and that took 3 s for 65,000. An exclusion is stepped over whole.
    if ($null -eq $Map.FirstFree) { return $null }
    if ($null -ne $After) {
        $rows, $exclusions, $end = $Map.Rows, $Map.Exclusions, $Map.End
        for ($n = [Math]::Max($Map.Start, [long]$After + 1); $n -le $end; $n++) {
            if ($rows.ContainsKey($n)) { continue }
            $free = $true
            foreach ($each in $exclusions) { if ($n -ge $each.Start -and $n -le $each.End) { $n = $each.End; $free = $false; break } }
            if ($free) { return $n }
        }
    }
    $Map.FirstFree
}

function Get-DhcpMapBlock($Map) {
    # The /24s that hold part of the subnet, in address order: Start and End (the /24's part of the subnet), Label
    # (« 10.0.4.x »), and Total and Taken, the addresses of the range in it and those of them that have a lease or a
    # reservation or are excluded, each counted once. The rows are gone over once, not the addresses: a /16 has 65,536.
    # One object a /24: a caller counts them with @(). Not for a subnet Get-DhcpMapView calls TooLarge.
    $head = $Map.Network -shr 8
    $count = ($Map.Last -shr 8) - $head + 1
    # What's counted: the range, as far as the subnet goes (a server could give one that goes further).
    $low = [Math]::Max([long]$Map.Start, [long]$Map.Network)
    $high = [Math]::Min([long]$Map.End, [long]$Map.Last)
    # The exclusions within it, in order, those that overlap or touch made one: each excluded address is in one only.
    $starts = [System.Collections.Generic.List[long]]::new()
    $ends = [System.Collections.Generic.List[long]]::new()
    foreach ($each in @($Map.Exclusions | Sort-Object Start)) {
        $from = [Math]::Max([long]$each.Start, $low)
        $to = [Math]::Min([long]$each.End, $high)
        if ($to -lt $from) { continue }
        if ($ends.Count -and $from -le $ends[$ends.Count - 1] + 1) { $ends[$ends.Count - 1] = [Math]::Max($ends[$ends.Count - 1], $to) }
        else { $starts.Add($from); $ends.Add($to) }
    }
    $excluded = $starts.ToArray()
    $taken = [int[]]::new($count)
    foreach ($number in $Map.Rows.Keys) {
        if ($number -lt $low -or $number -gt $high) { continue }
        if ($excluded.Length) {
            # The last exclusion that starts at or before the address: counted below if it holds it.
            $i = [Array]::BinarySearch($excluded, $number)
            if ($i -lt 0) { $i = (-bnot $i) - 1 }
            if ($i -ge 0 -and $number -le $ends[$i]) { continue }
        }
        $taken[($number -shr 8) - $head]++
    }
    for ($block = 0; $block -lt $count; $block++) {
        $first = ($head + $block) -shl 8
        $from = [Math]::Max($first, $low)
        $to = [Math]::Min($first + 255, $high)
        $used = $taken[$block]
        for ($i = 0; $i -lt $excluded.Length; $i++) {
            $used += [Math]::Max(0L, [Math]::Min($ends[$i], $to) - [Math]::Max($excluded[$i], $from) + 1)
        }
        [pscustomobject]@{
            Start = [Math]::Max($first, [long]$Map.Network); End = [Math]::Min($first + 255, [long]$Map.Last)
            Label = (ConvertFrom-DhcpAddressNumber $first) -replace '0$', 'x'
            Taken = [int]$used; Total = [int][Math]::Max(0L, $to - $from + 1)
        }
    }
}

function Get-DhcpMapView($Map, $Block) {
    # What the map draws: Kind, and First and Last, the addresses it goes from and to. A subnet of 1,024 addresses or fewer
    # (a /22) is drawn whole, Cells: more squares take too long to make. A larger one shows its /24s, Blocks, until one is
    # chosen ($Block: any address of it, as a number, $null for none), then that /24's Cells. With more than 1,024 /24s (a
    # mask under /14) there's no map: TooLarge. An address that isn't in the subnet chooses no /24.
    $kind, $first, $last = 'Cells', $Map.Network, $Map.Last
    if ($Map.Last - $Map.Network -ge 1024) {
        if (($Map.Last -shr 8) - ($Map.Network -shr 8) -ge 1024) { $kind = 'TooLarge' }
        elseif ($null -eq $Block -or $Block -lt $Map.Network -or $Block -gt $Map.Last) { $kind = 'Blocks' }
        else {
            # A subnet this large holds its /24s whole.
            $first = ([long]$Block -shr 8) -shl 8
            $last = $first + 255
        }
    }
    [pscustomobject]@{ Kind = $kind; First = $first; Last = $last }
}

function Get-DhcpMapStep([long]$Number, [System.Windows.Input.Key]$Key, [long]$First, [long]$Last) {
    # Where a key goes from the square of $Number, in a view from $First to $Last with 32 squares a row: ← and → to the
    # address before or after, ↑ and ↓ a row up or down (no move where there's no row), PgUp and PgDn 256 addresses, as far
    # as the view goes, Home and End to its ends. $null for any other key, which the map leaves alone. A [Key], compared by
    # value: PgUp is also called Prior.
    if ($Key -eq 'Home') { return $First }
    if ($Key -eq 'End') { return $Last }
    $at = [Math]::Max($First, [Math]::Min($Last, $Number))
    if ($Key -eq 'PageUp') { return [Math]::Max($First, $at - 256) }
    if ($Key -eq 'PageDown') { return [Math]::Min($Last, $at + 256) }
    $step = 0
    if ($Key -eq 'Left') { $step = -1 }
    elseif ($Key -eq 'Right') { $step = 1 }
    elseif ($Key -eq 'Up') { $step = -32 }
    elseif ($Key -eq 'Down') { $step = 32 }
    if (-not $step) { return $null }
    if ($at + $step -lt $First -or $at + $step -gt $Last) { $at } else { $at + $step }
}

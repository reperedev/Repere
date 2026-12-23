# DHCP: who has an address, or why nobody does. The answer to a full address searched on the DHCP page: the card above the
# scope, and its row selected. DhcpPage.ps1 says which address and in which scope (Set-DhcpAddressScope), and keeps the state
# (Answer, AnswerScope, Find… : the comment above $script:DhcpPage).
#
# First what's decided with no window: what the address is (Get-DhcpAnswerState) and the words for it (Get-DhcpAnswerText).
# Then the address asked on its own, before its scope's leases are all in (Request-DhcpFind), in the page's queue. Then the
# card (Update-DhcpAnswer) and the row (Select-DhcpAnswerRow).
# Dot-sourced by the main script, after DhcpPage.ps1.

# ---- Pure functions: what's said, with no window. ----

function Get-DhcpAnswerState {
    # What there is to say of an address searched, in its scope ($Scope, the rail's row): State, the lease's or the
    # reservation's Row ($null when there's none), why it couldn't be read (Problem) and the server that answered (Server,
    # its DNS name, '' while none has), and when (ReadAt). The scope's read ($Read, $null when it isn't read) is what's
    # believed when it came in without a problem since $Since; else the address's own answer ($Find, the page's: $null when
    # there's none, or another address's); else the scope's read has failed, or the answer is still to come. A read from
    # before $Since is said only when the address couldn't be asked since. A lease says its own state (a state this version
    # doesn't know too), a reservation without one is Reserved. With neither: Network or Broadcast (the subnet's own
    # addresses), Off, Outside the range, Excluded from it, or Free. $Exclusions: the scope's (Start and End, numbers) when
    # they were read, none otherwise.
    param([string]$Address, $Scope, $Read, $Find, [datetime]$Since = [datetime]::MinValue, [object[]]$Exclusions = @())
    $row = $null
    $state = ''
    $problem = ''
    $server = ''
    $at = $null
    $own = $Find -and $Find.Key.EndsWith("|$Address")
    $recent = $Read -and $Read.ReadAt -ge $Since
    $readServer = if (-not $Read) { '' } elseif ($Read.PSObject.Properties['From']) { $Read.From } else { $Read.Server }
    if ($Read -and -not $Read.Problem -and ($recent -or ($own -and $Find.Problem))) {
        $server = $readServer
        $at = $Read.ReadAt
        # One plain loop that stops at the lease: this is asked again at each read that comes in, and a scope can have
        # 65,000.
        foreach ($lease in $Read.Leases) {
            if ($lease.IPAddress -eq $Address) { $row = $lease; $state = $lease.State; break }
        }
        if (-not $row) {
            foreach ($reservation in $Read.Reservations) {
                if ($reservation.IPAddress -eq $Address) { $row = $reservation; $state = 'Reserved'; break }
            }
        }
    }
    elseif ($own) {
        $server = $Find.Server
        $at = $Find.ReadAt
        if ($Find.Lease) { $row = $Find.Lease; $state = $row.State }
        elseif ($Find.Reservation) { $row = $Find.Reservation; $state = 'Reserved' }
        elseif ($Find.Problem) { $state = 'Failed'; $problem = $Find.Problem }
    }
    elseif ($recent) { $state = 'Failed'; $problem = $Read.Problem; $server = $readServer }
    else { $state = 'Reading' }
    # A lease without a state is still a lease.
    if (-not $state -and -not $row) {
        # As numbers, not as texts: 10.0.1.9 is before 10.0.1.10.
        $key = ConvertTo-DhcpAddressKey $Address
        $edge = Get-DhcpSubnetEdge $Scope $Address
        $state = if ($edge) { $edge }
                 elseif (-not $Scope.Active) { 'Off' }
                 elseif ([string]::CompareOrdinal($key, (ConvertTo-DhcpAddressKey $Scope.StartRange)) -lt 0 -or
                     [string]::CompareOrdinal($key, (ConvertTo-DhcpAddressKey $Scope.EndRange)) -gt 0) { 'Outside' }
                 else { 'Free' }
        if ($state -eq 'Free' -and $Exclusions) {
            $number = ConvertTo-DhcpAddressNumber $Address
            foreach ($each in $Exclusions) { if ($number -ge $each.Start -and $number -le $each.End) { $state = 'Excluded'; break } }
        }
    }
    [pscustomobject]@{ State = $state; Row = $row; Problem = $problem; Server = $server; ReadAt = $at }
}

function Get-DhcpSubnetEdge($Scope, [string]$Address) {
    # Whether an address is one no device can have: its subnet's first (Network) or last (Broadcast), '' otherwise. A subnet
    # of one or two addresses has neither.
    $ip, $mask = $null, $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$ip) -or -not [System.Net.IPAddress]::TryParse("$($Scope.Mask)", [ref]$mask)) { return '' }
    $bytes, $net = $ip.GetAddressBytes(), $mask.GetAddressBytes()
    if ($bytes.Count -ne 4 -or $net.Count -ne 4 -or $net[3] -ge 254) { return '' }
    $first, $last = $true, $true
    foreach ($i in 0..3) {
        $free = 255 - $net[$i]
        if ($bytes[$i] -band $free) { $first = $false }
        if (($bytes[$i] -band $free) -ne $free) { $last = $false }
    }
    if ($first) { 'Network' } elseif ($last) { 'Broadcast' } else { '' }
}

function Get-DhcpAnswerText {
    # The answer's words for a state (Get-DhcpAnswerState's): Title, Detail (its parts joined by « · », the empty ones left
    # out) and Tone, 'warn' for what calls for someone to look. $Server is the server's name as shown, $Others the other
    # scopes that hold the address, each as « Postes, sur DHCP-03 »: said only when there's no lease nor reservation, as it
    # may be there. Nothing says an address is free to hand out: Free only says it's in the range, as the exclusions may not
    # have been read (an address known to be excluded is Excluded). The expiry is worded from the
    # date as of $Now, not from the row's text, which dates from its read. Names and reasons come from the network and may
    # hold braces: they're only ever arguments of a format, never part of one. An answer read ($ReadAt) five minutes ago or
    # more says so last.
    param([string]$Address, [string]$State, $Row, $Scope, [string]$Server, [string]$Problem, [string[]]$Others = @(), [datetime]$Now, $ReadAt)
    $tone = ''
    $parts = @(switch ($State) {
            'Reading' { $title = $Address; Tr 'Lecture…' }
            'Failed' { $title = (Tr '{0} : non lue') -f $Address; $tone = 'warn'; $Problem }
            { $_ -in 'Free', 'Excluded', 'Outside', 'Off' } {
                $title = (Tr '{0} : aucun bail') -f $Address
                if ($State -eq 'Free') { (Tr 'Dans la plage de {0} ({1})') -f $Scope.Name, $Scope.Range }
                elseif ($State -eq 'Excluded') { (Tr 'Exclue de la plage de {0}') -f $Scope.Name }
                elseif ($State -eq 'Outside') { (Tr 'Hors de la plage de {0} ({1}) : une adresse fixe, si un appareil l''utilise') -f $Scope.Name, $Scope.Range }
                else { (Tr '{0} est inactive') -f $Scope.Name }
                if (@($Others | Where-Object { $_ }).Count) { (Tr 'À voir aussi : {0}') -f (Join-DhcpName $Others) }
            }
            'Network' { $title = (Tr '{0} : aucun bail') -f $Address; (Tr 'Adresse du réseau de {0} ({1})') -f $Scope.Name, $Scope.Prefix }
            'Broadcast' { $title = (Tr '{0} : aucun bail') -f $Address; (Tr 'Adresse de diffusion de {0} ({1})') -f $Scope.Name, $Scope.Prefix }
            'Reserved' {
                # Without a name (an address asked on its own may come without the reservation's), none is made up.
                $title = if ($Row.Name) { (Tr '{0} : réservée pour {1}') -f $Address, $Row.Name } else { (Tr '{0} : réservée') -f $Address }
                Tr 'Aucun bail en ce moment'
                $Row.MAC
                (Tr '{0}, sur {1}') -f $Scope.Name, $Server
            }
            'Declined' {
                $title = (Tr '{0} : adresse refusée') -f $Address
                $tone = 'warn'
                Tr 'Adresse refusée par un client : conflit d''adresse ?'
                (Tr '{0}, sur {1}') -f $Scope.Name, $Server
            }
            default {
                # A lease: Active, ActiveReservation, Expired (its device no longer has the address), Offered, or a state this
                # version doesn't know.
                $title = $(if ($State -eq 'Expired') { Tr '{0} : dernier bail, {1}' } else { Tr '{0} : {1}' }) -f $Address, $(if ($Row.Name) { $Row.Name } else { Tr 'appareil sans nom' })
                $Row.StateText
                $Row.MAC
                if ($State -in 'Active', 'ActiveReservation', 'Expired') {
                    if ($null -eq $Row.Expires) { Tr 'n''expire pas' }
                    elseif ($Row.Expires -ge $Now) { (Tr 'expire {0}') -f (Format-DhcpExpiry $Row.Expires $Now) }
                    else { (Tr 'expiré {0}') -f (Format-DhcpExpiry $Row.Expires $Now) }
                }
                (Tr '{0}, sur {1}') -f $Scope.Name, $Server
            }
        })
    if ($null -ne $ReadAt -and ($Now - $ReadAt).TotalMinutes -ge 5) { $parts += (Tr 'lu {0}') -f (Format-DhcpAge $ReadAt $Now) }
    [pscustomobject]@{ Title = $title; Detail = @($parts | Where-Object { $_ }) -join ' · '; Tone = $tone }
}

# ---- The address asked on its own. ----

function Get-DhcpFindKey {
    # The queue key of the address answered, in its scope: what tells an answer is still the one asked.
    $page = $script:DhcpPage
    "find|$($page.AnswerScope)|$($page.Answer)"
}

function Request-DhcpFind($Scope) {
    # The address answered asked on its own (Find-DhcpLease), so that who has it is said before the scope's leases are all
    # in: at the front of the line of its scope's server (the partner is asked only if that one fails, as for a scope).
    # $Scope: the address's scope when it's known and not read, or read too long ago, else $null (no address to answer included), and nothing is
    # asked. Either way, what isn't asked anymore is done with: another address's answer is forgotten, and a read that still
    # waits is taken out of the lines, so that several addresses typed while a server is busy make one read of it, not one
    # each, and none once the scope's own rows are in.
    $page = $script:DhcpPage
    $key = Get-DhcpFindKey
    if ($page.Find -and $page.Find.Key -ne $key) { $page.Find = $null }
    foreach ($slot in @($page.Queue.Servers.Values)) {
        foreach ($item in @($slot.Pending)) {
            if ($item.Kind -ne 'Find' -or ($Scope -and $item.Key -eq $key)) { continue }
            $null = $slot.Pending.Remove($item)
            $null = $page.Queue.Wanted.Remove($item.Key)
        }
    }
    if (-not $Scope -or $page.Find) { return }
    # A read of that very scope under way will say it. Not one from before the last Tout actualiser: its answer is dropped.
    $reading = "scope|$($page.AnswerScope)"
    if (@($page.Queue.Servers.Values | Where-Object { $_.Running -and $_.Running.Epoch -eq $page.Epoch -and $_.Running.Key -eq $reading }).Count) { return }
    $item = @{
        Key = $key; Kind = 'Find'; Target = $Scope.Server; Why = 'Answer'; Epoch = $page.Epoch
        Server = $Scope.Server; ScopeId = $Scope.ScopeId; Address = $page.Answer; Partner = $Scope.Partner; ScopeKey = $page.AnswerScope
    }
    $null = Add-DhcpQueueItem $page.Queue $item -Front
}

function Test-DhcpAnswerOld($Read) {
    # Whether the read of the answer's scope is too old to answer from: the address's lease may have changed since.
    $Read -and $Read.ReadAt -lt $script:DhcpPage.AnswerSince
}

function Test-DhcpAnswerChanged {
    # Whether the address's own answer (Find) says otherwise than the rows of its scope read before: another state or another
    # device, or a scope that couldn't be read then. A lease renewed meanwhile isn't another.
    $page = $script:DhcpPage
    $scope = Get-DhcpSelectedScope
    if (-not $page.Find -or $page.Find.Problem -or $page.Find.Key -ne (Get-DhcpFindKey) -or -not $scope -or $page.Selected -ne $page.AnswerScope) { return $false }
    $read = Get-DhcpScopeRead $scope
    if (-not $read) { return $false }
    if ($read.Problem) { return $true }
    $before = Get-DhcpAnswerState $page.Answer $scope $read $null
    $now = Get-DhcpAnswerState $page.Answer $scope $null $page.Find
    $before.State -ne $now.State -or ($now.Row -and $before.Row.MAC -ne $now.Row.MAC)
}

# ---- The card and the row. ----

function Set-DhcpAnswer([string]$Address, [string]$ScopeKey) {
    # The address to answer and its scope: its row is to be selected, and a read of the scope from before now, give or take
    # a minute, is checked with the server.
    $page = $script:DhcpPage
    $page.Answer = $Address
    $page.AnswerScope = $ScopeKey
    $page.AnswerSince = [datetime]::Now.AddMinutes(-1)
    $page.SelectAddress = $Address
    $page.SelectTried = @()
}

function Clear-DhcpAnswer {
    # No address answered anymore: the card closes, and no row is to be selected for it. Update-DhcpWork is to run after,
    # which takes its read out of the line if it still waits, and forgets its answer (Request-DhcpFind).
    $page = $script:DhcpPage
    $page.Answer = ''
    $page.AnswerScope = ''
    $page.AnswerSince = [datetime]::MinValue
    $page.SelectAddress = ''
    $page.SelectTried = @()
    $page.AnswerKept = $null
    $page.AnswerSaid = ''
}

function Get-DhcpAnswer {
    # What the card says of the address answered, but for its words: its state (Get-DhcpAnswerState's), its scope and the
    # other scopes added that hold the address, as « Postes, sur DHCP-03 ». Kept until what it's made from changes (the
    # address, its scope, its own answer, or what was read, the scope's exclusions included, which ReadVersion says): the
    # page is drawn at each read that comes in, and a scope can have 65,000 leases to look through. The exclusions are
    # taken into account when they're already there, and never asked for here. While Tout actualiser still has the scope to
    # list, there's none: the address is being read.
    $page = $script:DhcpPage
    $key = "$($page.Answer)|$($page.AnswerScope)|$($page.ReadVersion)"
    $kept = $page.AnswerKept
    if ($kept -and $kept.Key -ceq $key -and [object]::ReferenceEquals($kept.Find, $page.Find)) { return $kept }
    $scope = $null
    $others = @(foreach ($group in Get-DhcpAddedGroup $page.Groups $page.Added) {
            foreach ($other in $group.Scopes) {
                # A failover scope seen from its partner has the same key: it's this one, not another.
                if ((Get-DhcpScopeKey $other) -eq $page.AnswerScope) { $scope = $other }
                elseif (Test-DhcpInScope $other $page.Answer) { (Tr '{0}, sur {1}') -f $other.Name, (Get-DhcpDistinctName $other.Server $page.Servers) }
            }
        })
    $state = if ($scope) {
        $find = if ($page.Find -and $page.Find.Key -eq (Get-DhcpFindKey)) { $page.Find }
        # Kept as the scope's read is: under the server the rail names, else under its failover partner.
        $excluded = Get-DhcpExclusionCache $scope.Server $scope.ScopeId
        if (-not $excluded -and $scope.Partner) { $excluded = Get-DhcpExclusionCache $scope.Partner $scope.ScopeId }
        $ranges = @(if ($excluded -and -not $excluded.Problem) { $excluded.Exclusions })
        Get-DhcpAnswerState $page.Answer $scope (Get-DhcpScopeRead $scope) $find $page.AnswerSince $ranges
    }
    else { [pscustomobject]@{ State = 'Reading'; Row = $null; Problem = ''; Server = ''; ReadAt = $null } }
    $page.AnswerKept = [pscustomobject]@{ Key = $key; Find = $page.Find; Scope = $scope; State = $state; Others = $others }
    $page.AnswerKept
}

function Send-DhcpAnswerEvent($Element) {
    # A screen reader told that the answer changed (its live region), which the tests can't hear.
    $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($Element)
    if ($peer) { $peer.RaiseAutomationEvent([System.Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) }
}

function Update-DhcpAnswer([datetime]$Now = [datetime]::Now) {
    # The card above the scope: what there is to say of the address answered (Get-DhcpAnswer), worded as of $Now, or no
    # card. A screen reader is told when its state or its device changes, and there's an answer to say: not « Lecture… », nor
    # the clock's « dans 13 h » further on, nor the name of a reservation that comes with its scope's rows.
    $page = $script:DhcpPage
    $root = $page.Root
    if (-not $root) { return }
    $card = $root.FindName('dhcp_answer')
    if (-not $page.Answer) { $card.Visibility = 'Collapsed'; return }
    $answer = Get-DhcpAnswer
    $state = $answer.State
    $server = if ($state.Server) { Get-DhcpDistinctName $state.Server $page.Servers } else { '' }
    $text = Get-DhcpAnswerText $page.Answer $state.State $state.Row $answer.Scope $server $state.Problem $answer.Others $Now $state.ReadAt
    $title = $root.FindName('dhcp_answer_title')
    $title.Text = $text.Title
    # Trimmed when the name is long: the whole line is in the tooltip.
    $title.ToolTip = $text.Title
    $root.FindName('dhcp_answer_detail').Text = $text.Detail
    [System.Windows.Automation.AutomationProperties]::SetName($title, "$($text.Title) · $($text.Detail)")
    $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, $(if ($text.Tone -eq 'warn') { 'R.WarnBorder' } else { 'R.Accent' }))
    # Shown before the event: a collapsed text isn't in UI Automation. While another tab shows, it waits for this one.
    $card.Visibility = 'Visible'
    $said = "$($state.State)|$($page.Answer)|$(if ($state.Row) { $state.Row.MAC })"
    if ($state.State -ne 'Reading' -and $page.Shown -and $said -cne $page.AnswerSaid) {
        $page.AnswerSaid = $said
        Send-DhcpAnswerEvent $title
    }
}

function Select-DhcpAnswerRow {
    # The row of the address answered (SelectAddress), selected alone and brought into view, once: when its scope's rows are
    # shown, and not those being read again. No row in this view (Réservations without a reservation), or one a column filter
    # hides: nothing is selected, the card still answers, and the other view is looked in when it's shown. The keys stay
    # where they are, the search box's included; a grid that has them goes on from the row.
    $page = $script:DhcpPage
    if (-not $page.SelectAddress -or $page.Selected -ne $page.AnswerScope) { return }
    $prefix = (Get-DhcpPageActive).Prefix
    if ($prefix -in $page.SelectTried -or $page.Refreshing.ContainsKey($page.AnswerScope)) { return }
    $model = Get-DhcpViewRow
    if (-not $model.Read -or $model.Read.Problem) { return }
    $grid = $page.Root.FindName("$($prefix)_grid")
    $row = Get-DhcpGridRow $grid $page.SelectAddress
    if (-not $row) {
        # Nor is a row chosen before: Ouvrir l'ordinateur would be another device's than the card's.
        $page.SelectTried += $prefix
        $grid.UnselectAll()
        return
    }
    $page.SelectAddress = ''
    # Laid out first: the card above has just made the grid shorter.
    $page.Root.UpdateLayout()
    Set-DhcpGridSelected $grid $row
    if (Test-DhcpGridKeys $grid) { Set-GridFocus $grid $row; return }
    $column = @($grid.Columns | Where-Object { $_.Visibility -eq 'Visible' } | Sort-Object DisplayIndex)[0]
    if ($column) { $grid.CurrentCell = [System.Windows.Controls.DataGridCellInfo]::new($row, $column) }
}

function Close-DhcpAnswer {
    # The card's ×: the search stays as it is, and its address isn't answered again until Entrée, or another text.
    # The keys, when the × had them, go back to the search box: they'd be nowhere once it hides.
    $root = $script:DhcpPage.Root
    if ($root.FindName('dhcp_answer_close').IsKeyboardFocusWithin) { $null = $root.FindName('dhcp_query').Focus() }
    Clear-DhcpAnswer
    Update-DhcpWork
    Update-DhcpView
}

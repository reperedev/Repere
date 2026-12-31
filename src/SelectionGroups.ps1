# Ajouter à un groupe… and Retirer d'un groupe… for the rows selected on the Utilisateurs and Ordinateurs pages: many
# users or computers into, or out of, several groups at once. Their groups are read in batches, then one AD call per
# group, and a line per object and group.

function ConvertTo-GroupMember($Rows, [string]$Kind) {
    # Label: in the report; Name: in a heading. Kind: 'User' or 'Computer'.
    foreach ($row in $Rows) {
        if ($Kind -eq 'Computer') { @{ Label = $row.ComputerName; Name = $row.ComputerName; Domain = $row.Domain; DistinguishedName = $row.DistinguishedName; Kind = $Kind; Row = $row } }
        else { @{ Label = $row.Login; Name = $row.Name; Domain = $row.Domain; DistinguishedName = $row.DistinguishedName; Kind = $Kind; Row = $row } }
    }
}

function Get-GroupMemberObject($Member, [string]$Server, [hashtable]$Read) {
    # What the DC of a group's domain ($Server) takes for $Member: its DN when it's of that domain; otherwise the
    # account as read in its own (once, kept in $Read), since a DC can't find another domain's account by DN. A contact
    # has no SID to give: said.
    if (-not $Server -or $Server -eq $Member.Domain) { return $Member.DistinguishedName }
    if (-not $Read.ContainsKey($Member.DistinguishedName)) {
        $at = @{ Server = $Member.Domain; Identity = $Member.DistinguishedName; ErrorAction = 'Stop' }
        $kind = $Member.Kind
        if ($kind -notin 'User', 'Computer', 'Group') {
            # Listed by its DN only: its class first.
            $class = [string](Get-ADObject @at).ObjectClass
            $kind = switch ($class) { { $_ -in 'user', 'inetOrgPerson' } { 'User' } 'computer' { 'Computer' } 'group' { 'Group' } }
            if (-not $kind) { throw ((Tr "objet {0} d'un autre domaine : seuls les utilisateurs, les ordinateurs et les groupes sont pris en charge") -f $class) }
        }
        $Read[$Member.DistinguishedName] = switch ($kind) {
            'Computer' { Get-ADComputer @at }
            'User' { Get-ADUser @at }
            'Group' { Get-ADGroup @at }
        }
    }
    $Read[$Member.DistinguishedName]
}

function Read-SelectionAccount($Members, [hashtable]$Read) {
    # The accounts going into a group of another domain, kept in $Read for Get-GroupMemberObject: 100 per search rather
    # than one by one. One a search doesn't return is read alone when it's needed, and said then if it can't be.
    foreach ($batch in @($Members | Group-Object { "$($_.Domain)|$($_.Kind)" })) {
        $all = @($batch.Group)
        for ($start = 0; $start -lt $all.Count; $start += 100) {
            $filter = Get-SelectionDnFilter @($all[$start..([Math]::Min($start + 99, $all.Count - 1))])
            $found = try {
                if ($all[0].Kind -eq 'Computer') { @(Get-ADComputer -Server $all[0].Domain -LDAPFilter $filter -ErrorAction Stop) }
                else { @(Get-ADUser -Server $all[0].Domain -LDAPFilter $filter -ErrorAction Stop) }
            }
            catch { @() }
            foreach ($object in $found) { $Read[[string]$object.DistinguishedName] = $object }
        }
    }
}

function Get-SelectionDnFilter($Members) {
    '(|' + (@($Members | ForEach-Object { "(distinguishedName=$(Get-LdapText $_.DistinguishedName))" }) -join '') + ')'
}

# How AD says a change of a group's members can't be made: this account may not change the group (8344, insufficient
# rights, or 5, access denied), or a member is already in it, or isn't (as wanted, then). By their Win32 error codes,
# their text being in Windows' language; the text, in English or French, only for an error without a code. The accents
# are matched by any letter.
$script:GroupDenied = @{ Pattern = 'Insufficient access rights|Access is denied|Acc.s refus.|0x80070005|droits d.acc.s insuffisants'; Code = 8344, 5 }
$script:GroupAlreadyIn = @{ Pattern = 'already a member|d.j. membre'; Code = 1378 }
$script:GroupNotIn = @{ Pattern = 'is not a member|n.est pas membre'; Code = 1377 }

function Test-GroupRefusal($Exception, $Refusal) {
    # As ADException's ErrorCode, Win32Exception's NativeErrorCode, or an HRESULT 0x8007xxxx (an
    # UnauthorizedAccessException's is 0x80070005).
    $codes = @(foreach ($name in 'ErrorCode', 'NativeErrorCode') {
        $property = $Exception.PSObject.Properties[$name]
        if ($property -and ($property.Value -is [int] -or $property.Value -is [uint32])) { [int64]$property.Value }
    })
    $hresult = [int64]$Exception.HResult -band 0xFFFFFFFFL
    if (($hresult -band 0xFFFF0000L) -eq 0x80070000L) { $codes += $hresult -band 0xFFFF }
    if (@($codes | Where-Object { $_ -in $Refusal.Code }).Count) { return $true }
    "$($Exception.Message)" -match $Refusal.Pattern
}

# By domain, given to the search runspace a change runs on: the DC to ask, and those found not answering.
$script:GroupServers = @{}
$script:GroupServersDown = @{}

function Get-GroupServerMap($Domains) {
    # On a search runspace: each domain's DC (Get-UserServer), so the window read again shows the change (#256).
    $map = @{}
    foreach ($domain in @($Domains | Where-Object { $_ } | Select-Object -Unique)) { $map[$domain] = Get-UserServer $domain }
    $map
}

function Invoke-OnGroupServer([string]$Domain, [scriptblock]$Call, $Value) {
    # On $Domain's DC of $script:GroupServers, or its domain (any DC) without one. When it doesn't answer, another DC
    # does, for this call and the rest of the change; $script:GroupServersDown says which, for the window's thread
    # (Register-GroupServerDown).
    $server = if ($script:GroupServers) { $script:GroupServers[$Domain] }
    if (-not $server) { $server = $Domain }
    try { & $Call $Value $server }
    catch {
        if ($server -eq $Domain -or -not (Test-ServerDown $_)) { throw }
        $problem = $_.Exception.Message
        $other = Get-DomainFallback $Domain $server
        if ($null -eq $script:GroupServersDown) { $script:GroupServersDown = @{} }
        $script:GroupServersDown[$Domain] = @{ Server = $server; Problem = $problem; Fallback = $other }
        if ($null -eq $script:GroupServers) { $script:GroupServers = @{} }
        $script:GroupServers[$Domain] = $other
        & $Call $Value $other
    }
}

function Invoke-OnGroupDomain([string[]]$Domains, [string]$Command, [object[]]$Arguments) {
    # On a search runspace, each domain's DC looked up there: a wait, the first time. As one object, since a read gives
    # back the last one written. Cache: for the window's $DomainCache (Merge-DomainCache).
    $script:GroupServers = Get-GroupServerMap $Domains
    $script:GroupServersDown = @{}
    $result = @(& $Command @Arguments)
    @{ Result = $result; Down = $script:GroupServersDown; Cache = $script:DomainCache }
}

function Register-GroupServerDown($Down) {
    if (-not $Down) { return }
    foreach ($domain in @($Down.Keys)) { Register-ServerDown $domain $Down[$domain] }
}

function Get-GroupWriteKey($Member, [string]$GroupDn) {
    # As in Propriétés (Set-ComputerGroupList and the user's): the same change isn't made from both at once.
    "Group|$($Member.Domain)|$($Member.DistinguishedName)|$GroupDn"
}

function Add-GroupMemberLine($Member, $Group, [string]$Line) {
    # $Line, a member's result in a group, also kept in the progress: known if the DC then stops answering.
    Add-WriteProgress (Get-GroupWriteKey $Member $Group.DistinguishedName) @{ Problem = $null; Line = $Line }
    $Line
}

function Invoke-GroupMemberBatch($Pending, [scriptblock]$Change, [string]$Done, [string]$Failed, $Group, $Settled, [string]$Domain) {
    # $Change with every pending member at once (each @{ Member; As }: As is what AD takes), then a line each: $Done
    # ({0} the member, {1} the group), or $Failed ({2} why). AD takes the whole call or none of it. Refused for the
    # group (access): not tried again. Otherwise each member is tried alone, so one it can't take (an account of another
    # domain, for a global group) doesn't keep the others out. $Settled: a refusal that means already as wanted.
    if (-not $Pending.Count) { return }
    try {
        Invoke-OnGroupServer $Domain $Change @($Pending | ForEach-Object { $_.As })
        foreach ($item in $Pending) { Add-GroupMemberLine $item.Member $Group ($Done -f $item.Member.Label, $Group.Name) }
        return
    }
    catch {
        $why = $_.Exception.Message
        if ($Pending.Count -eq 1 -or (Test-GroupRefusal $_.Exception $script:GroupDenied)) {
            if ($Pending.Count -eq 1 -and $Settled -and (Test-GroupRefusal $_.Exception $Settled)) { return Add-GroupMemberLine $Pending[0].Member $Group ($Done -f $Pending[0].Member.Label, $Group.Name) }
            foreach ($item in $Pending) { Add-GroupMemberLine $item.Member $Group ($Failed -f $item.Member.Label, $Group.Name, $why) }
            return
        }
    }
    foreach ($item in $Pending) {
        try {
            Invoke-OnGroupServer $Domain $Change @($item.As)
            Add-GroupMemberLine $item.Member $Group ($Done -f $item.Member.Label, $Group.Name)
        }
        catch {
            $line = if ($Settled -and (Test-GroupRefusal $_.Exception $Settled)) { $Done -f $item.Member.Label, $Group.Name }
                    else { $Failed -f $item.Member.Label, $Group.Name, $_.Exception.Message }
            Add-GroupMemberLine $item.Member $Group $line
        }
    }
}

function Add-SelectionGroupMember($Groups, $Members) {
    # AD refuses the whole call when one is already in, so those are left out first and said: by the members' own
    # groups, read once for every group, however big the group. A group of another domain lists them only in its own
    # member, as foreign security principals: its member is read for those. The primary group, which memberOf leaves
    # out, is found by AD's refusal. A group with its own Members gets only those (Start-SelectionGroupChange).
    $read = @{}
    $memberOf = (Read-SelectionMemberOf $Members).MemberOf
    $foreign = @($Members | Where-Object { $domain = $_.Domain; @($Groups | Where-Object { (Get-DomainOfDN $_.DistinguishedName) -ne $domain }).Count })
    if ($foreign.Count) { Read-SelectionAccount $foreign $read }
    foreach ($group in $Groups) {
        $dn = [string]$group.DistinguishedName
        $groupDomain = Get-DomainOfDN $dn
        $root = (@($dn -split '(?<!\\),' | Where-Object { $_ -like 'DC=*' })) -join ','
        # Read only when a member of another domain needs it; unread, AD says it.
        $present = $null
        $pending = [System.Collections.Generic.List[object]]::new()
        foreach ($member in $(if ($group.PSObject.Properties['Members']) { $group.Members } else { $Members })) {
            try { $as = Get-GroupMemberObject $member $groupDomain $read }
            catch { Add-GroupMemberLine $member $group ((Tr '✖ {0} : non ajouté à {1} ({2})') -f $member.Label, $group.Name, $_.Exception.Message); continue }
            $in = if ($member.Domain -eq $groupDomain) {
                $groupsOf = $null
                $memberOf.TryGetValue($member.DistinguishedName, [ref]$groupsOf) -and @($groupsOf) -contains $dn
            }
            else {
                if ($null -eq $present) {
                    $present = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                    try {
                        $values = (Invoke-OnGroupServer $groupDomain { param($Identity, $Server) Get-ADGroup -Server $Server -Identity $Identity -Properties member -ErrorAction Stop } $dn).member
                        foreach ($value in @($values)) { $null = $present.Add([string]$value) }
                    }
                    catch { Write-Verbose "Members of $dn not read: $_" }
                }
                $sid = if ($as -isnot [string] -and $as.PSObject.Properties['SID']) { [string]$as.SID }
                $present.Contains($member.DistinguishedName) -or ($sid -and $present.Contains("CN=$sid,CN=ForeignSecurityPrincipals,$root"))
            }
            if ($in) { Add-GroupMemberLine $member $group ((Tr '✔ {0} : déjà dans {1}') -f $member.Label, $group.Name) }
            else { $pending.Add(@{ Member = $member; As = $as }) }
        }
        $change = { param($Accounts, $Server) Add-ADGroupMember -Server $Server -Identity $dn -Members $Accounts -ErrorAction Stop }.GetNewClosure()
        Invoke-GroupMemberBatch $pending $change (Tr '✔ {0} : ajouté à {1}') (Tr '✖ {0} : non ajouté à {1} ({2})') $group $script:GroupAlreadyIn $groupDomain
    }
}

function Read-SelectionMemberOf($Members) {
    # MemberOf: the group DNs by member DN (groups of its own domain; the primary group isn't there). 100 per search:
    # 200 computers are two queries, not 200. On the DC the changes go to, so a group just left isn't offered again.
    $memberOf = [System.Collections.Generic.Dictionary[string, string[]]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $unread = [System.Collections.Generic.List[object]]::new()
    foreach ($domain in @($Members | Group-Object { $_.Domain })) {
        $all = @($domain.Group)
        for ($start = 0; $start -lt $all.Count; $start += 100) {
            $chunk = @($all[$start..([Math]::Min($start + 99, $all.Count - 1))])
            try { $found = @(Invoke-OnGroupServer $domain.Name { param($Filter, $Server) Get-ADObject -Server $Server -LDAPFilter $Filter -Properties MemberOf -ErrorAction Stop } (Get-SelectionDnFilter $chunk)) }
            catch {
                $why = $_.Exception.Message
                foreach ($member in $chunk) { $unread.Add(@{ Member = $member; Problem = $why }) }
                continue
            }
            foreach ($object in $found) { $memberOf[[string]$object.DistinguishedName] = [string[]]@($object.MemberOf | ForEach-Object { [string]$_ }) }
            foreach ($member in $chunk) {
                # As AD says it when one is read by its DN.
                if (-not $memberOf.ContainsKey($member.DistinguishedName)) {
                    $unread.Add(@{ Member = $member; Problem = "Cannot find an object with identity: '$($member.DistinguishedName)' under: '$($domain.Name)'." })
                }
            }
        }
    }
    @{ MemberOf = $memberOf; Unread = @($unread) }
}

function Read-SelectionDirectGroup($Members) {
    # On a search runspace. The primary group can't be removed: not there.
    $read = Read-SelectionMemberOf $Members
    $groups = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($member in $Members) {
        $groupsOf = $null
        if (-not $read.MemberOf.TryGetValue($member.DistinguishedName, [ref]$groupsOf)) { continue }
        foreach ($dn in $groupsOf) {
            if (-not $groups.ContainsKey($dn)) {
                $groups[$dn] = @{ Name = Get-DnName $dn; DistinguishedName = $dn; Domain = Get-DomainOfDN $dn; Members = [System.Collections.Generic.List[object]]::new() }
            }
            $groups[$dn].Members.Add($member)
        }
    }
    # For the dialog's list, and its note when the technician's own account is among the members. Unchecked: the search
    # failed, or didn't return the group. 100 per search: one call per group could outlast the read's time limit.
    foreach ($group in $groups.Values) { $group.Privileged = $false; $group.Unchecked = $true }
    foreach ($domain in @($groups.Values | Group-Object { $_.Domain })) {
        $all = @($domain.Group)
        for ($start = 0; $start -lt $all.Count; $start += 100) {
            $filter = Get-SelectionDnFilter @($all[$start..([Math]::Min($start + 99, $all.Count - 1))])
            $found = try { @(Get-ADGroup -Server $domain.Name -LDAPFilter $filter -Properties adminCount -ErrorAction Stop) } catch { @() }
            foreach ($object in $found) {
                if (-not $groups.ContainsKey([string]$object.DistinguishedName)) { continue }
                $group = $groups[[string]$object.DistinguishedName]
                $group.Privileged = Test-PrivilegedGroup $object
                $group.Unchecked = $false
            }
        }
    }
    @{ Groups = @($groups.Values | Sort-Object { $_.Name }); Unread = $read.Unread }
}

function Remove-SelectionGroupMember($Groups) {
    $read = @{}
    foreach ($group in $Groups) {
        $dn = [string]$group.DistinguishedName
        $groupDomain = Get-DomainOfDN $dn
        $pending = [System.Collections.Generic.List[object]]::new()
        foreach ($member in $group.Members) {
            try { $pending.Add(@{ Member = $member; As = Get-GroupMemberObject $member $groupDomain $read }) }
            catch { Add-GroupMemberLine $member $group ((Tr '✖ {0} : non retiré de {1} ({2})') -f $member.Label, $group.Name, $_.Exception.Message) }
        }
        $change = { param($Accounts, $Server) Remove-ADGroupMember -Server $Server -Identity $dn -Members $Accounts -Confirm:$false -ErrorAction Stop }.GetNewClosure()
        Invoke-GroupMemberBatch $pending $change (Tr '✔ {0} : retiré de {1}') (Tr '✖ {0} : non retiré de {1} ({2})') $group $script:GroupNotIn $groupDomain
    }
}

function Get-SelectionGroupSummary($Members, [string[]]$GroupNames, [switch]$Remove) {
    # « ✔ jbertrand dans GG-VPN et GG-Ventes », « ✔ 3 utilisateurs retirés de 2 groupes ». Show-ActionReport formats it
    # with the lines' count: its braces doubled.
    $Members = @($Members)
    $groups = if ($GroupNames.Count -eq 1) { $GroupNames[0] } else { (Tr '{0} groupes') -f $GroupNames.Count }
    $text = if ($Members.Count -eq 1) {
        $format = if ($Remove) { Tr '✔ {0} retiré de {1}' } else { Tr '✔ {0} dans {1}' }
        $format -f $Members[0].Label, (Join-FrenchList $GroupNames)
    }
    else {
        $format = switch ("$($Members[0].Kind)$([bool]$Remove)") {
            'ComputerTrue' { Tr '✔ {0} ordinateurs retirés de {1}' }
            'ComputerFalse' { Tr '✔ {0} ordinateurs dans {1}' }
            'UserTrue' { Tr '✔ {0} utilisateurs retirés de {1}' }
            default { Tr '✔ {0} utilisateurs dans {1}' }
        }
        $format -f $Members.Count, $groups
    }
    $text.Replace('{', '{{').Replace('}', '}}')
}

function Get-SelectionGroupHeading($Members, [switch]$Remove) {
    $Members = @($Members)
    if ($Members.Count -eq 1) {
        $format = if ($Remove) { Tr 'Retirer {0} de groupes' } else { Tr 'Ajouter {0} à des groupes' }
        return $format -f $Members[0].Name
    }
    $format = switch ("$($Members[0].Kind)$([bool]$Remove)") {
        'ComputerTrue' { Tr 'Retirer {0} ordinateurs de groupes' }
        'ComputerFalse' { Tr 'Ajouter {0} ordinateurs à des groupes' }
        'UserTrue' { Tr 'Retirer {0} utilisateurs de groupes' }
        default { Tr 'Ajouter {0} utilisateurs à des groupes' }
    }
    $format -f $Members.Count
}

function Complete-SelectionGroupChange($Members, [string[]]$Lines, [string]$Title, [string[]]$GroupNames, [switch]$Remove) {
    if ($Members[0].Kind -eq 'User') { Update-OpenUserDetail @($Members | ForEach-Object { $_.Row }) }
    Show-ActionReport @($Lines) $Title -Many (Get-SelectionGroupSummary $Members $GroupNames -Remove:$Remove)
}

function Start-SelectionGroupChange($Groups, $Members, [string]$Title, [switch]$Remove) {
    # A member already being added to a group, or taken out of it, is left out for that group, and said. $Groups with -Remove: each
    # with its own Members.
    $said = [System.Collections.Generic.List[string]]::new()
    $pending = @(foreach ($group in @($Groups)) {
        $dn = [string]$group.DistinguishedName
        $free = @(foreach ($member in $(if ($Remove) { $group.Members } else { $Members })) {
            if (Test-ADWriteBusy (Get-GroupWriteKey $member $dn)) { $said.Add((Get-WriteBusyLine "$($member.Label) ($($group.Name))")) } else { $member }
        })
        if ($free.Count) { [pscustomobject]@{ Name = [string]$group.Name; DistinguishedName = $dn; Members = $free } }
    })
    if (-not $pending.Count) {
        if ($said.Count) { Show-ActionReport @($said) $Title }
        return
    }
    $keys = @(foreach ($group in $pending) { foreach ($member in $group.Members) { Get-GroupWriteKey $member $group.DistinguishedName } })
    $free = [System.Collections.Generic.HashSet[string]]::new([string[]]@($pending | ForEach-Object { $_.Members } | ForEach-Object { $_.DistinguishedName }), [System.StringComparer]::OrdinalIgnoreCase)
    $changed = @($Members | Where-Object { $free.Contains($_.DistinguishedName) })
    $domains = @($pending | ForEach-Object { Get-DomainOfDN $_.DistinguishedName }) + @($changed | ForEach-Object { $_.Domain })
    $command = if ($Remove) { 'Remove-SelectionGroupMember' } else { 'Add-SelectionGroupMember' }
    # Not from an if: its output loses an array, and each group would be an argument of its own.
    $arguments = @(, $pending)
    if (-not $Remove) { $arguments += , $changed }
    # Its time limit: a call per group then per member at worst.
    $null = Start-ADWrite -Keys $keys -Command 'Invoke-OnGroupDomain' -Arguments @($domains, $command, $arguments) -Count $keys.Count `
        -Functions $command, 'Get-GroupMemberObject', 'Read-SelectionMemberOf', 'Read-SelectionAccount', 'Get-SelectionDnFilter', 'Invoke-GroupMemberBatch', 'Add-GroupMemberLine', 'Get-GroupWriteKey', 'Test-GroupRefusal', 'Get-DomainOfDN', 'Get-LdapText', 'Invoke-OnGroupServer', 'Get-GroupServerMap' `
        -Variables @{ GroupDenied = $script:GroupDenied; GroupAlreadyIn = $script:GroupAlreadyIn; GroupNotIn = $script:GroupNotIn } `
        -Context @{ Groups = $pending; Members = $changed; Title = $Title; Remove = [bool]$Remove; Lines = @($said) } -OnDone {
        param($write, $outcome)
        if ($outcome.Result) { Register-GroupServerDown $outcome.Result.Down }
        $lines = if ($outcome.Result) { $outcome.Result.Result } else { Get-GroupChangeLine $write.Groups $outcome }
        Complete-SelectionGroupChange $write.Members (@($write.Lines) + @($lines)) $write.Title @($write.Groups | ForEach-Object { $_.Name }) -Remove:$write.Remove
    }
}

function Get-GroupChangeLine($Groups, $Outcome) {
    # The change didn't reach its end: the lines it gave until then, and why for the rest.
    foreach ($group in $Groups) {
        foreach ($member in $group.Members) {
            $answer = Get-WriteAnswer $Outcome (Get-GroupWriteKey $member $group.DistinguishedName)
            if ($answer.Value) { $answer.Value.Line; continue }
            $name = if (@($Groups).Count -gt 1) { "$($member.Label) ($($group.Name))" } else { $member.Label }
            Get-WriteLine $name $answer $Outcome.Timeout
        }
    }
}

function Show-SelectionGroupAdd($Members) {
    # $TypeToConfirmAbove: more objects need their number typed.
    $Members = @($Members)
    if (-not $Members.Count) { return }
    $first = $Members[0]
    $content = New-GroupPickerContent $first.Domain @()
    $message = if ($first.Kind -eq 'Computer') { Tr "Les groupes du domaine {0} : cochez-en un ou plusieurs. L'appartenance prend effet au prochain redémarrage de l'ordinateur." }
               else { Tr "Les groupes du domaine {0} : cochez-en un ou plusieurs. L'appartenance prend effet à la prochaine ouverture de session." }
    $typed = if ($Members.Count -gt $script:TypeToConfirmAbove) { [string]$Members.Count }
    Show-Dialog -Title (Tr 'Ajouter à un groupe') -Heading (Get-SelectionGroupHeading $Members) -Names $(if ($Members.Count -gt 1) { @($Members | ForEach-Object { $_.Label }) }) `
        -Icon 'users' -Message ($message -f $first.Domain) -Content $content -PickFrom $content.FindName('group_results') -OkText (Tr 'Ajouter') -TypeToConfirm $typed -Owner $script:win `
        -State @{ Members = $Members; Content = $content; Groups = @() } -OnOk {
        param($dialog)
        $dialog.Groups = @($dialog.Content.FindName('group_results').SelectedItems)
        if (-not $dialog.Groups.Count) { return }
        Confirm-PrivilegedGroup $dialog.Groups (Get-SelectionGroupWho $dialog.Members) $script:win $dialog {
            param($dialog)
            Start-SelectionGroupChange $dialog.Groups $dialog.Members (Tr 'Ajouter à un groupe')
        }
    }
}

function Get-SelectionGroupWho($Members) {
    $Members = @($Members)
    if ($Members.Count -eq 1) { return [string]$Members[0].Name }
    $format = if ($Members[0].Kind -eq 'Computer') { Tr '{0} ordinateurs' } else { Tr '{0} utilisateurs' }
    $format -f $Members.Count
}

$script:SelectionGroupReading = $false

function Show-SelectionGroupRemove($Members) {
    $Members = @($Members)
    if (-not $Members.Count -or $script:SelectionGroupReading) { return }
    $script:SelectionGroupReading = $true
    Enter-BusyWindow $script:win
    try {
        # Read where the changes go, so a group just left isn't offered again.
        $sent = $script:DomainCache.Clone()
        Start-BackgroundRead -Command 'Invoke-OnGroupDomain' -Arguments @(@($Members | ForEach-Object { $_.Domain }), 'Read-SelectionDirectGroup', @(, $Members)) `
            -Functions 'Read-SelectionDirectGroup', 'Get-GroupServerMap', 'Get-UserServer', 'Get-PdcFallback', 'Read-SelectionMemberOf', 'Get-SelectionDnFilter', 'Get-DnName', 'Get-DomainOfDN', 'Get-LdapText', 'Invoke-OnGroupServer', 'Test-ServerDown', 'Get-DomainFallback', 'Test-PrivilegedGroup', 'Test-AdminGroupSid', 'Get-AdminGroupName' `
            -Variables ((Get-DetailReadVariable) + @{ DomainCache = $sent.Clone() }) -Context @{ Members = $Members; Sent = $sent } -OnDone {
            param($context, $read, $problem)
            $script:SelectionGroupReading = $false
            Exit-BusyWindow $script:win
            if ($problem -or -not $read) {
                $why = if ($problem) { $problem } else { Tr 'AD n''a rien renvoyé' }
                Show-ActionReport @($context.Members | ForEach-Object { (Tr '✖ {0} : groupes non lus ({1})') -f $_.Label, $why }) (Tr "Retirer d'un groupe")
                return
            }
            Merge-DomainCache $context.Sent $read.Cache
            Register-GroupServerDown $read.Down
            $groups = $read.Result | Select-Object -First 1
            $unread = @($groups.Unread | ForEach-Object { (Tr '✖ {0} : groupes non lus ({1})') -f $_.Member.Label, $_.Problem })
            Show-SelectionGroupRemoveDialog $context.Members @($groups.Groups) $unread
        }
    }
    catch {
        # Kept before the pipeline: there, $_ is the member.
        $why = $_.Exception.Message
        $script:SelectionGroupReading = $false
        Exit-BusyWindow $script:win
        Show-ActionReport @($Members | ForEach-Object { (Tr '✖ {0} : groupes non lus ({1})') -f $_.Label, $why }) (Tr "Retirer d'un groupe")
    }
}

function Show-SelectionGroupRemoveDialog($Members, $Groups, [string[]]$Unread) {
    # None: said, with the members that couldn't be read.
    $title = Tr "Retirer d'un groupe"
    if (-not $Groups.Count) {
        if ($Unread.Count) { Show-ActionReport $Unread $title; return }
        Show-Dialog -Title $title -Icon 'users' -Heading ((Tr '{0} : rien à faire') -f $title) -Owner $script:win `
            -Message (Tr "Membre direct d'aucun groupe : le groupe principal (Utilisateurs du domaine, Ordinateurs du domaine) ne se retire pas d'ici.")
        return
    }
    $content = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Style="{StaticResource Card}" MaxHeight="260">
  <ListBox x:Name="group_remove_results" Background="Transparent" BorderThickness="0" SelectionMode="Multiple" AutomationProperties.Name="Groupes directs">
    <ListBox.ItemContainerStyle>
      <Style TargetType="ListBoxItem" BasedOn="{StaticResource {x:Type ListBoxItem}}">
        <Setter Property="Foreground" Value="{DynamicResource R.Text}"/><Setter Property="Padding" Value="10,6"/>
        <Setter Property="AutomationProperties.Name" Value="{Binding Name}"/>
      </Style>
    </ListBox.ItemContainerStyle>
    <ListBox.ItemTemplate>
      <DataTemplate>
        <Grid Margin="2,2">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <CheckBox IsHitTestVisible="False" Focusable="False" VerticalAlignment="Center" Margin="0,0,8,0"
                    IsChecked="{Binding IsSelected, RelativeSource={RelativeSource AncestorType=ListBoxItem}}"/>
          <StackPanel Grid.Column="1">
            <TextBlock Text="{Binding Name}" FontWeight="{DynamicResource R.FontWeightStrong}"/>
            <TextBlock Text="{Binding Details}" FontSize="12" Opacity="0.75" TextTrimming="CharacterEllipsis"/>
          </StackPanel>
        </Grid>
      </DataTemplate>
    </ListBox.ItemTemplate>
  </ListBox>
</Border>
'@))
    $list = $content.FindName('group_remove_results')
    foreach ($group in $Groups) {
        $count = if ($Members.Count -gt 1) { (Tr 'membre direct : {0} sur {1}') -f $group.Members.Count, $Members.Count }
        $mark = if ($group.Privileged) { Tr 'groupe privilégié' } elseif ($group.Unchecked) { Tr 'groupe privilégié : non vérifié' }
        $null = $list.Items.Add([pscustomobject]@{ Name = $group.Name; DistinguishedName = $group.DistinguishedName; Members = @($group.Members)
                                                   Details = (@($group.Domain, $count, $mark) | Where-Object { $_ }) -join ' · ' })
    }
    $one = $Members.Count -eq 1
    $message = switch ("$($Members[0].Kind)$one") {
        'ComputerTrue' { Tr "Cochez les groupes d'où le retirer : il perd ce qu'ils donnent (accès, logiciels, stratégies) à son prochain redémarrage." }
        'ComputerFalse' { Tr "Cochez les groupes d'où les retirer : ils perdent ce qu'ils donnent (accès, logiciels, stratégies) à leur prochain redémarrage." }
        'UserTrue' { Tr "Cochez les groupes d'où le retirer : il perd ce qu'ils donnent (accès, logiciels, stratégies) à sa prochaine ouverture de session." }
        default { Tr "Cochez les groupes d'où les retirer : ils perdent ce qu'ils donnent (accès, logiciels, stratégies) à leur prochaine ouverture de session." }
    }
    $own = @($Members | Where-Object { $_.Kind -eq 'User' -and (Test-OwnAccount $_.Row) })
    if ($own.Count) {
        $unchecked = Get-UserRemovalSkipText @($Groups | Where-Object { $_.Unchecked } | ForEach-Object { $_.Name })
        $message += "`n`n" + (Get-GroupRemovalNote $own[0].Label @($Groups | Where-Object { $_.Privileged } | ForEach-Object { $_.Name }) @($unchecked.Shown))
    }
    $typed = if ($Members.Count -gt $script:TypeToConfirmAbove) { [string]$Members.Count }
    Show-Dialog -Title $title -Heading (Get-SelectionGroupHeading $Members -Remove) -Names $(if (-not $one) { @($Members | ForEach-Object { $_.Label }) }) `
        -Icon 'users' -Tone 'danger' -Message $message -Content $content -PickFrom $list -Details ($Unread -join "`n") -DetailsLabel (Tr 'Groupes non lus') -OkText (Tr 'Retirer') -CancelIsDefault -TypeToConfirm $typed -Owner $script:win `
        -State @{ Members = $Members; Content = $content } -OnOk {
        param($dialog)
        $groups = @($dialog.Content.FindName('group_remove_results').SelectedItems)
        if (-not $groups.Count) { return }
        $members = @($groups | ForEach-Object { $_.Members } | Group-Object { $_.DistinguishedName } | ForEach-Object { $_.Group[0] })
        Start-SelectionGroupChange $groups $members (Tr "Retirer d'un groupe") -Remove
    }
}

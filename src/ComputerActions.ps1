# The actions on the selected computers (the Ordinateurs page), from the action bar or the right-click menu, with the
# current user's AD rights; those that take a while run in the background. Also what the dialogs read: BitLocker keys
# and LAPS passwords. Dot-sourced after ComputerPage.ps1 and the dialogs: it wires the action bar and the menu as it
# loads.

$selectionText = $root.FindName('selection_text')

$menuProperties      = $root.FindName('menu_properties')
$menuEditDescription = $root.FindName('menu_edit_description')
$menuMove            = $root.FindName('menu_move')
$menuGroupsItem      = $root.FindName('menu_groups')
$menuGroupsAdd       = $root.FindName('menu_groups_add')
$menuGroupsRemove    = $root.FindName('menu_groups_remove')
$menuNextName        = $root.FindName('menu_next_name')
$menuBitLocker       = $root.FindName('menu_bitlocker')
$menuLaps            = $root.FindName('menu_laps')
$menuEnable          = $root.FindName('menu_enable')
$menuDisable         = $root.FindName('menu_disable')
$menuRemove          = $root.FindName('menu_remove')
$menuPing            = $root.FindName('menu_ping')
$menuSpecs           = $root.FindName('menu_specs')
$menuRdp             = $root.FindName('menu_rdp')
$menuShadow          = $root.FindName('menu_shadow')
$menuSessions        = $root.FindName('menu_sessions')
$menuCompMgmt        = $root.FindName('menu_compmgmt')
$menuCShare          = $root.FindName('menu_c_share')
$menuPwsh            = $root.FindName('menu_pwsh')
$menuServices        = $root.FindName('menu_services')
$menuEvents          = $root.FindName('menu_events')
$menuGpupdate        = $root.FindName('menu_gpupdate')
$menuRestart         = $root.FindName('menu_restart')
$menuRestartCancel   = $root.FindName('menu_restart_cancel')
$menuCopy            = $root.FindName('menu_copy')
$menuCopyOneLine     = $root.FindName('menu_copy_one_line')
$menuCopyRows        = $root.FindName('menu_copy_rows')
$menuGroups          = 'menu_group_ad', 'menu_group_keys', 'menu_group_remote', 'menu_group_restart', 'menu_group_copy' | ForEach-Object { $root.FindName($_) }
$actRdp        = $root.FindName('act_rdp')
$actShadow     = $root.FindName('act_shadow')
$actSessions   = $root.FindName('act_sessions')
$actRemoteMore = $root.FindName('act_remote_more')
$actCompMgmt   = $root.FindName('act_compmgmt')
$actCShare     = $root.FindName('act_c_share')
$actPwsh       = $root.FindName('act_pwsh')
$actServices   = $root.FindName('act_services')
$actEvents     = $root.FindName('act_events')
$actGpupdate   = $root.FindName('act_gpupdate')
$actRestart    = $root.FindName('act_restart')
$actRestartCancel = $root.FindName('act_restart_cancel')
$actPing       = $root.FindName('act_ping')
$actSpecs      = $root.FindName('act_specs')
$actToggle     = $root.FindName('act_toggle')
$actToggleText = $root.FindName('act_toggle_text')
$actToggleDisableIcon = $root.FindName('act_toggle_disable_icon')
$actToggleEnableIcon  = $root.FindName('act_toggle_enable_icon')
$actEdit       = $root.FindName('act_edit')
$actMove       = $root.FindName('act_move')
$actGroups     = $root.FindName('act_groups')
$actNextName   = $root.FindName('act_next_name')
$actBitLocker  = $root.FindName('act_bitlocker')
$actLaps       = $root.FindName('act_laps')
$actCopy       = $root.FindName('act_copy')
$actRemove     = $root.FindName('act_remove')

$actRemoteMore.Add_Click({ Open-ButtonMenu $actRemoteMore })

function Get-SelectedComputer {
    # A copy: editing or removing rows changes the selection.
    $selected = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $dataGrid.SelectedItems) { $selected.Add($row) }
    , $selected
}

function ConvertTo-ReadComputer($Computers) {
    # A copy for the background read, rather than the rows the grid shows.
    foreach ($computer in $Computers) { @{ ComputerName = $computer.ComputerName; DistinguishedName = $computer.DistinguishedName; Domain = $computer.Domain } }
}

# Without -Server, AD commands go to the user's domain, and a computer of another domain is "not found": every action
# passes the domain the row was found in.

# By its error code, since its text is in Windows' language (Test-GroupRefusal).
$script:ComputerNotLeaf = @{ Pattern = 'leaf object|objet feuille'; Code = 8213 }

function Remove-ComputerFromAD([string]$DistinguishedName, [string]$Server, $Gone = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)) {
    # The computer first: one that AD refuses for any other reason than the objects it holds keeps everything. Those are
    # then removed one at a time, then the computer. Returns how many it held. $Gone: the DNs of those removed, for the
    # caller to say when the rest fails.

    # Checked before anything is removed: the objects under a protected computer or a domain controller would go first,
    # even if AD then refused to delete it. This computer is known by its account's name, since its CN may differ, or
    # without one by the DN Windows wrote. Without $Self (not passed to this runspace), refused rather than deleted.
    if (-not $script:Self) { throw (Tr "l'ordinateur où Repère est ouvert inconnu, non supprimé") }
    $computer = Get-ADObject -Server $Server -Identity $DistinguishedName -Properties ProtectedFromAccidentalDeletion, PrimaryGroupID, sAMAccountName -ErrorAction Stop
    if ([int]$computer.PrimaryGroupID -in 516, 521) {
        throw (Tr 'contrôleur de domaine, non supprimé')
    }
    $account = [string]$computer.sAMAccountName -replace '\$$'
    $isSelf = if ($account) { Test-SelfAccount $account (Get-DomainOfDN $DistinguishedName) -Computer }
              else { [bool]$script:Self.ComputerDN -and $script:Self.ComputerDN -eq $DistinguishedName }
    if ($isSelf) {
        throw (Tr "l'ordinateur où Repère est ouvert, non supprimé")
    }
    if ($computer.ProtectedFromAccidentalDeletion) {
        throw (Tr 'protégé contre la suppression accidentelle, non supprimé')
    }
    try {
        Remove-ADComputer -Server $Server -Identity $DistinguishedName -Confirm:$false -ErrorAction Stop
        return 0
    }
    catch { if (-not (Test-GroupRefusal $_.Exception $script:ComputerNotLeaf)) { throw } }

    # BitLocker's keys last: a child that can't be deleted then leaves them where they are.
    $children = @(Get-ADObject -Server $Server -Filter * -SearchBase $DistinguishedName -SearchScope OneLevel -ErrorAction Stop |
        Sort-Object { @($_.ObjectClass)[-1] -eq 'msFVE-RecoveryInformation' })
    foreach ($child in $children) {
        try {
            Remove-ADObject -Server $Server -Identity $child.DistinguishedName -Confirm:$false -ErrorAction Stop
        }
        catch {
            throw ((Tr "impossible de supprimer l'objet {0} qu'il contient, ordinateur non supprimé : {1}") -f $child.Name, $_.Exception.Message)
        }
        $null = $Gone.Add([string]$child.DistinguishedName)
    }
    Remove-ADComputer -Server $Server -Identity $DistinguishedName -Confirm:$false -ErrorAction Stop
    $Gone.Count
}

function Get-BitLockerKey([string]$DistinguishedName, [string]$Server, [switch]$NoPassword) {
    # Each object is named "<date>{<key ID>}" and says which volume it's for. The recovery password needs extra AD
    # rights; without them it's empty. When is in UTC with its seconds: two keys can be saved in the same minute, or
    # around the autumn's change of time. A name that isn't a date has MinValue. -NoPassword: the password isn't asked
    # for, so reading the keys isn't a read of their passwords, which AD may audit.
    $properties = @(if (-not $NoPassword) { 'msFVE-RecoveryPassword' }) + 'msFVE-VolumeGuid'
    $keys = Get-ADObject -Server $Server -Filter "objectClass -eq 'msFVE-RecoveryInformation'" -SearchBase $DistinguishedName -SearchScope OneLevel -Properties $properties -ErrorAction Stop
    foreach ($key in $keys) {
        $date, $keyId = $key.Name, ''
        $label = $date
        $when = [datetimeoffset]::MinValue
        if ($key.Name -match '^(?<date>.+?)\{(?<id>[^}]+)\}$') {
            $keyId = $Matches.id
            $date = $label = $Matches.date
            $parsed = [datetimeoffset]::MinValue
            if ([datetimeoffset]::TryParse($date, [System.Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$parsed)) {
                $when = $parsed.ToUniversalTime()
                $date = $parsed.LocalDateTime.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
                $label = Format-TextDate $parsed.LocalDateTime
            }
        }
        $volume = $key.'msFVE-VolumeGuid'
        [pscustomobject]@{
            When              = $when
            Date              = $date
            DateLabel         = $label
            KeyId             = $keyId
            RecoveryPassword  = if ($NoPassword) { $null } else { $key.'msFVE-RecoveryPassword' }
            VolumeId          = if ($volume -is [byte[]] -and $volume.Length -eq 16) { [guid]::new($volume).ToString() } else { '' }
            DistinguishedName = $key.DistinguishedName
        }
    }
}

function Format-BitLockerKey($Computers, [switch]$WithOthers, [switch]$WithPasswords) {
    # As text. -WithPasswords: for Copier les clés; NoPassword is then how many AD gave without theirs. -WithOthers: the
    # other objects under the computer too, deleted with it. Unread: how many computers' keys couldn't be read.
    $others = 0
    $count = 0
    $noPassword = 0
    $unread = 0
    $sections = foreach ($computer in $Computers) {
        try {
            $keys = @(Get-BitLockerKey $computer.DistinguishedName $computer.Domain -NoPassword:(-not $WithPasswords) | Sort-Object When -Descending)
            $more = @(if ($WithOthers) {
                Get-ADObject -Server $computer.Domain -Filter "-not (objectClass -eq 'msFVE-RecoveryInformation')" -SearchBase $computer.DistinguishedName -SearchScope OneLevel -ErrorAction Stop
            })
            $others += $more.Count
            $count += $keys.Count
            $also = if ($more.Count) { "`n  " + ((Tr 'Aussi supprimé : {0}') -f (@($more | ForEach-Object { "$($_.Name) ($(@($_.ObjectClass)[-1]))" }) -join ', ')) }
            if (-not $keys.Count) {
                ((Tr '{0} : aucune clé BitLocker') -f $computer.ComputerName) + $also
                continue
            }
            if ($WithPasswords) {
                $noPassword += @($keys | Where-Object { -not $_.RecoveryPassword }).Count
                $lines = foreach ($key in $keys) {
                    $password = if ($key.RecoveryPassword) { $key.RecoveryPassword } else { Tr 'non lisible (droits insuffisants)' }
                    "  {0}  ID {1}`n  {2}`n    {3}" -f $key.DateLabel, $key.KeyId, (Tr 'Mot de passe de récupération :'), $password
                }
                "$($computer.ComputerName)`n$($lines -join "`n`n")$also"
                continue
            }
            $title = if ($keys.Count -eq 1) { (Tr '{0} : 1 clé BitLocker') -f $computer.ComputerName } else { (Tr '{0} : {1} clés BitLocker') -f $computer.ComputerName, $keys.Count }
            $lines = foreach ($key in $keys) { "  {0}  ID {1}" -f $key.DateLabel, $key.KeyId }
            "$title`n$($lines -join "`n")$also"
        }
        catch {
            $unread++
            (Tr '{0} : clés BitLocker non lues ({1})') -f $computer.ComputerName, $_.Exception.Message
        }
    }
    @{ Text = $sections -join "`n`n"; Others = $others; Keys = $count; NoPassword = $noPassword; Unread = $unread }
}

function Read-ComputerContent($Computers) {
    # On a search runspace.
    Format-BitLockerKey $Computers -WithOthers
}

function Read-ComputerKeyCopy($Computers) {
    # On a search runspace. The passwords are read only now.
    Format-BitLockerKey $Computers -WithPasswords
}

function Start-ComputerKeyCopy([System.Windows.Controls.Button]$Button, $Computers) {
    # The keys read again with their passwords. Supprimer waits meanwhile, so they're read before they're deleted; it's
    # marked as busy, so the number typed (-TypeToConfirm) doesn't enable it.
    $dialog = [System.Windows.Window]::GetWindow($Button)
    $Button.IsEnabled = $false
    Update-DialogOk $Button -Busy $true
    Enter-BusyWindow $dialog
    try {
        Start-BackgroundRead -Command 'Read-ComputerKeyCopy' -Arguments @(, @(ConvertTo-ReadComputer $Computers)) -Functions 'Format-BitLockerKey', 'Get-BitLockerKey' `
            -Timeout (Get-ReadTimeout @($Computers).Count) -Context @{ Button = $Button; Dialog = $dialog } -OnDone {
            param($context, $read, $problem)
            Complete-ComputerKeyCopy $context.Button $context.Dialog $read $problem
        }
    }
    catch { Complete-ComputerKeyCopy $Button $dialog $null $_.Exception.Message }
}

function Complete-ComputerKeyCopy([System.Windows.Controls.Button]$Button, $Dialog, $Read, [string]$Problem) {
    # Nothing is copied once the confirmation has closed: no one asks any more.
    Exit-BusyWindow $Dialog
    if (-not $Dialog.IsVisible) { return }
    $Button.IsEnabled = $true
    Update-DialogOk $Button -Busy $false
    if ($Problem -or -not $Read) {
        $reason = if ($Problem) { ConvertTo-FrenchError $Problem } else { Tr 'AD n''a rien renvoyé' }
        Set-BitLockerCopyStatus $Button $false ((Tr 'Clés non lues : {0}') -f $reason)
        return
    }
    Copy-BitLockerKeyText $Button $Read.Text $Read.Keys $Read.NoPassword $Read.Unread
}
# Above this many, the number has to be typed: one OK can't delete, disable or enable a whole search.
$script:TypeToConfirmAbove = [int]((Get-TestHook TYPE_TO_CONFIRM_ABOVE) ?? 25)

function Get-DomainControllerDN([string]$Domain) {
    # Primary groups: 516 for Domain Controllers, 521 for the read-only ones. One query, when an action needs it: the
    # property is slow to read from each computer a search finds.
    $controllers = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($controller in Get-ADObject -Server $Domain -LDAPFilter '(|(primaryGroupID=516)(primaryGroupID=521))' -ErrorAction Stop) {
        $null = $controllers.Add($controller.DistinguishedName)
    }
    , $controllers
}

function Get-SelfComputerDN {
    # By its account's name, which renaming the object in ADUC doesn't change, unlike its CN. When AD can't answer,
    # Windows' DN and the names are left (Get-ComputerGuard).
    $self = $script:Self
    $names = @($self.Computer | Where-Object { $_ })
    if (-not $names.Count -or -not $self.ComputerDomain) { return }
    $filter = '(|' + (($names | ForEach-Object { "(sAMAccountName=$(Get-LdapText "$_`$"))" }) -join '') + ')'
    try {
        foreach ($account in Get-ADObject -Server $self.ComputerDomain -LDAPFilter $filter -ErrorAction Stop) { [string]$account.DistinguishedName }
    }
    catch { Write-Host ((Tr 'Compte de cet ordinateur non lu dans AD, reconnu par son DN et son nom : {0}') -f $_) }
}

function Get-ComputerGuard($Computers) {
    # The computers an action would cut off (Désactiver, Supprimer, Déplacer) are left alone: domain controllers, and
    # the computer Repère runs on. When AD can't say which are its controllers, none of that domain's computers is
    # allowed. This computer is known by the DN AD has now, else by the one Windows wrote at its last policy refresh,
    # then by its names. Its domain comes from the row's DN: the row's Domain may be a DC's name (-Domains).
    $allowed = [System.Collections.Generic.List[object]]::new()
    $skipped = [System.Collections.Generic.List[string]]::new()
    $controllers = @{}
    $selfDN = @($script:Self.ComputerDN | Where-Object { $_ })
    $askedSelf = $false
    foreach ($computer in $Computers) {
        if (-not $controllers.ContainsKey($computer.Domain)) {
            $controllers[$computer.Domain] = try { Get-DomainControllerDN $computer.Domain } catch { [string]$_.Exception.Message }
        }
        $known = $controllers[$computer.Domain]
        if ($known -isnot [string] -and -not $askedSelf -and (Get-DomainOfDN $computer.DistinguishedName) -eq $script:Self.ComputerDomain) {
            $askedSelf = $true
            $fromAD = @(Get-SelfComputerDN)
            if ($fromAD.Count) { $selfDN = $fromAD }
        }
        $why = if ($known -is [string]) { (Tr 'contrôleur de domaine ou non, AD ne le dit pas : {0}') -f (ConvertTo-FrenchError $known) }
               elseif ($known.Contains($computer.DistinguishedName)) { Tr 'contrôleur de domaine' }
               elseif ($selfDN -contains $computer.DistinguishedName -or (Test-SelfAccount $computer.ComputerName $computer.Domain -Computer)) { Tr "l'ordinateur où Repère est ouvert" }
        if ($why) { $skipped.Add("$($computer.ComputerName) ($why)") } else { $allowed.Add($computer) }
    }
    @{ Allowed = @($allowed); Skipped = @($skipped) }
}

function Read-ComputerGuard($Computers, [bool]$WithContents) {
    # On a search runspace. The computers are copies, so those allowed come back by their index in the selection.
    # $WithContents: what goes with them, and whether AD can give them back (Supprimer de l'AD), in the same read.
    for ($i = 0; $i -lt $Computers.Count; $i++) { $Computers[$i].Index = $i }
    $guard = Get-ComputerGuard $Computers
    $contents = if ($WithContents -and $guard.Allowed.Count) { Read-ComputerContent $guard.Allowed }
    if ($contents) { $contents.Recoveries = @(Get-DomainRecovery @($guard.Allowed | ForEach-Object { $_.Domain })) }
    @{ Allowed = @($guard.Allowed | ForEach-Object { $_.Index }); Skipped = @($guard.Skipped); Contents = $contents }
}

function Start-ComputerGuard([string]$Title, [string]$Icon, $Computers, [scriptblock]$OnAllowed, [switch]$WithContents, [System.Windows.Window]$Owner, $Context) {
    # The guard is read in the background, then & $OnAllowed $allowed $skipped $contents $Context runs on the window's
    # thread. One at a time for the same computers, so a double click asks once. A read that fails allows nothing.
    $Computers = @($Computers)
    if (-not $Computers.Count) { return }
    Start-WindowRead -Kind 'ComputerGuard' -Target (Get-WindowReadTarget $Computers) -Owner $Owner -Command 'Read-ComputerGuard' -Arguments @(@(ConvertTo-ReadComputer $Computers), [bool]$WithContents) `
        -Functions 'Get-ComputerGuard', 'Get-DomainControllerDN', 'Get-SelfComputerDN', 'Test-SelfAccount', 'Get-DomainOfDN', 'Get-LdapText', 'Read-ComputerContent', 'Format-BitLockerKey', 'Get-BitLockerKey', 'Get-DomainRecovery', 'Get-UserRecovery', 'Get-ADEntryValue' `
        -Variables @{ Self = $script:Self } -Timeout (Get-ReadTimeout $Computers.Count) -Context @{ Computers = $Computers; Title = $Title; Icon = $Icon; OnAllowed = $OnAllowed; Owner = $Owner; Context = $Context } -OnDone {
        param($context, $guard, $problem)
        if ($problem -or -not $guard) {
            $reason = if ($problem) { $problem } else { Tr 'AD n''a rien renvoyé' }
            Show-ActionReport @($context.Computers | ForEach-Object { (Tr '✖ {0} : {1}') -f $_.ComputerName, $reason }) $context.Title -Owner $context.Owner
            return
        }
        $allowed = @($guard.Allowed | ForEach-Object { $context.Computers[$_] })
        if (-not $allowed.Count) {
            if ($guard.Skipped.Count) { Show-ComputerGuard $context.Title $context.Icon $guard.Skipped $context.Owner }
            return
        }
        & $context.OnAllowed $allowed @($guard.Skipped) $guard.Contents $context.Context
    }
}

function Show-ComputerGuard([string]$Title, [string]$Icon, [string[]]$Skipped, [System.Windows.Window]$Owner) {
    Show-Dialog -Title $Title -Icon $Icon -Tone 'warn' -Heading ((Tr '{0} : rien à faire') -f $Title) -Owner $Owner `
        -Message ((Tr 'Repère ne touche pas à ces ordinateurs, pour ne pas couper le domaine ou votre session : {0}.') -f ($Skipped -join ', '))
}

function Get-ComputerGuardNote([string[]]$Skipped) {
    if ($Skipped.Count) { "`n`n" + ((Tr 'Laissés de côté : {0}.') -f ($Skipped -join ', ')) }
}

# Windows LAPS's command comes with Windows since April 2023. Without it, only legacy LAPS passwords can be read.
$hasLapsCommand = [bool](Get-Command Get-LapsADPassword -ErrorAction SilentlyContinue)

function Get-LapsPassword([string]$DistinguishedName, [string]$Server) {
    # Kind is $null without a password; Problem says why one can't be shown. Windows LAPS first, which decrypts an
    # encrypted password when the user is allowed to, then the attributes: legacy LAPS, and which password exists but
    # can't be read (its expiration can be).
    $windowsError = $null
    if ($hasLapsCommand) {
        try {
            $laps = Get-LapsADPassword -Identity $DistinguishedName -Domain $Server -AsPlainText -ErrorAction Stop | Select-Object -First 1
            if ($laps) {
                $kind = if ("$($laps.Source)" -like 'Legacy*') { Tr 'LAPS hérité' } else { 'Windows LAPS' }
                if ($laps.Password) {
                    # Legacy LAPS doesn't keep the account's name.
                    $account = if (-not $laps.Account -and "$($laps.Source)" -like 'Legacy*') { Tr 'administrateur intégré (ou celui de la GPO LAPS)' } else { $laps.Account }
                    return [pscustomobject]@{ Kind = $kind; Account = $account; Password = $laps.Password; Expires = Format-LapsDate $laps.ExpirationTimestamp; Problem = $null }
                }
                if ("$($laps.Source)" -like 'Encrypted*') {
                    return [pscustomobject]@{ Kind = (Tr 'Windows LAPS (chiffré)'); Account = $laps.Account; Password = $null; Expires = Format-LapsDate $laps.ExpirationTimestamp; Problem = (Tr 'chiffré, non déchiffrable avec vos droits') }
                }
            }
        }
        catch {
            $windowsError = $_.Exception.Message
        }
    }

    $names = 'ms-Mcs-AdmPwd', 'ms-Mcs-AdmPwdExpirationTime', 'msLAPS-PasswordExpirationTime'
    $computer = Read-LapsComputer $DistinguishedName $Server $Server $names | Select-Object $names
    if ($computer.'ms-Mcs-AdmPwd') {
        # The built-in account unless a GPO names another.
        return [pscustomobject]@{ Kind = (Tr 'LAPS hérité'); Account = (Tr 'administrateur intégré (ou celui de la GPO LAPS)'); Password = $computer.'ms-Mcs-AdmPwd'; Expires = Format-LapsDate $computer.'ms-Mcs-AdmPwdExpirationTime'; Problem = $null }
    }
    $windowsExpires = Format-LapsDate $computer.'msLAPS-PasswordExpirationTime'
    if ($windowsExpires) {
        $problem = if ($windowsError) { (Tr 'non lu ({0})') -f $windowsError }
                   elseif (-not $hasLapsCommand) { Tr 'non lisible sans Get-LapsADPassword (module LAPS de Windows)' }
                   else { Tr 'non lisible (droits insuffisants)' }
        return [pscustomobject]@{ Kind = 'Windows LAPS'; Account = $null; Password = $null; Expires = $windowsExpires; Problem = $problem }
    }
    $legacyExpires = Format-LapsDate $computer.'ms-Mcs-AdmPwdExpirationTime'
    if ($legacyExpires) {
        return [pscustomobject]@{ Kind = (Tr 'LAPS hérité'); Account = $null; Password = $null; Expires = $legacyExpires; Problem = (Tr 'non lisible (droits insuffisants)') }
    }
    # No expiration, so no password: Get-LapsADPassword may have failed only for that.
    [pscustomobject]@{ Kind = $null; Account = $null; Password = $null; Expires = $null; Problem = $null }
}

function Update-MenuItem {
    # Follows the selection rather than the menu opening, so the items are already right when it opens.
    $selected = Get-SelectedComputer
    $count = $selected.Count
    $hasSelection = $count -gt 0
    $canEnable = $canDisable = $false
    foreach ($row in $selected) {
        if ($row.IsOn) { $canDisable = $true } else { $canEnable = $true }
    }
    # One computer at a time, so a large selection can't open a window per computer.
    $single = $count -eq 1
    $menuProperties.IsEnabled = $single
    $menuEditDescription.IsEnabled = $hasSelection
    $menuMove.IsEnabled = $hasSelection
    $menuGroupsItem.IsEnabled = $single
    $menuGroupsAdd.IsEnabled = $hasSelection
    $menuGroupsRemove.IsEnabled = $hasSelection
    $menuNextName.IsEnabled = $single
    $menuBitLocker.IsEnabled = $hasSelection
    $menuLaps.IsEnabled = $hasSelection
    $menuEnable.IsEnabled = $canEnable
    $menuDisable.IsEnabled = $canDisable
    $menuRemove.IsEnabled = $hasSelection
    $menuPing.IsEnabled = $hasSelection
    $menuSessions.IsEnabled = $hasSelection
    $menuSpecs.IsEnabled = $single
    $menuRdp.IsEnabled = $single
    $menuCompMgmt.IsEnabled = $single
    $menuCShare.IsEnabled = $single
    foreach ($item in $menuShadow, $menuPwsh, $menuServices, $menuEvents, $menuGpupdate, $menuRestart, $menuRestartCancel) { $item.IsEnabled = $single }
    foreach ($item in $menuCopy, $menuCopyOneLine, $menuCopyRows) { $item.IsEnabled = $hasSelection }
    foreach ($group in $menuGroups) {
        $group.IsEnabled = [bool]@($group.Items | Where-Object { $_ -is [System.Windows.Controls.MenuItem] -and $_.IsEnabled }).Count
    }
    # Désactiver becomes Activer when every selected computer is disabled.
    $actRdp.IsEnabled = $single
    $actRemoteMore.IsEnabled = $single
    $actCompMgmt.IsEnabled = $single
    $actCShare.IsEnabled = $single
    foreach ($item in $actShadow, $actPwsh, $actServices, $actEvents, $actGpupdate, $actRestart, $actRestartCancel) { $item.IsEnabled = $single }
    $actPing.IsEnabled = $hasSelection
    $actSessions.IsEnabled = $hasSelection
    $actSpecs.IsEnabled = $single
    $actToggle.IsEnabled = $hasSelection
    $offerEnable = $canEnable -and -not $canDisable
    $actToggleDisableIcon.Visibility = ConvertTo-Visibility (-not $offerEnable)
    $actToggleEnableIcon.Visibility = ConvertTo-Visibility $offerEnable
    $actToggleText.Text = if ($offerEnable) { Tr 'Activer' } else { Tr 'Désactiver…' }
    $actEdit.IsEnabled = $hasSelection
    $actMove.IsEnabled = $hasSelection
    $actGroups.IsEnabled = $single
    # act_next_name is never disabled: with none or several selected, it opens on the last format used.
    $actBitLocker.IsEnabled = $hasSelection
    $actLaps.IsEnabled = $hasSelection
    $actCopy.IsEnabled = $hasSelection
    $actRemove.IsEnabled = $hasSelection
    $selectionText.Text = switch ($count) {
        0 { Tr 'Aucune sélection' }
        1 { (Tr '{0} sélectionné') -f $selected[0].ComputerName }
        default { (Tr '{0} ordinateurs sélectionnés') -f $count }
    }
}

# The fake AD brings its own Test-Connection and Resolve-DnsName, loaded in each parallel runspace.
$fakeADModule = if ($useFakeAD) { "$PSScriptRoot\FakeAD\FakeAD.psm1" }

# Many networks block ping, so an open file sharing (445) or Remote Desktop (3389) port also counts. 48 at a time: 96
# computers that are off take 4.5 s rather than 12 at 16, for about 50 MB more. The address is given even when the
# computer is offline: a name that still points to an old address is worth seeing.
$onlineCheckScript = {
    param($Computers, [string]$FakeModule)
    $Computers | ForEach-Object -ThrottleLimit 48 -Parallel {
        if ($using:FakeModule) { Import-Module $using:FakeModule }
        $address = try {
            $ips = @(Resolve-DnsName -Name $_.HostName -Type A_AAAA -QuickTimeout -ErrorAction Stop | Where-Object { $_.PSObject.Properties['IPAddress'] -and $_.IPAddress } | ForEach-Object { [string]$_.IPAddress } | Select-Object -Unique)
            $ipv4 = @($ips | Where-Object { $_ -match '^\d{1,3}(\.\d{1,3}){3}$' })
            if ($ipv4.Count) { $ipv4 -join ', ' } elseif ($ips.Count) { $ips -join ', ' } else { '' }
        }
        catch { '' }
        $how = $null
        if (Test-Connection -TargetName $_.HostName -Count 1 -TimeoutSeconds 1 -Quiet -ErrorAction SilentlyContinue) {
            $how = 'ping'
        }
        else {
            # The first that accepts a connection within 1 s. The fake AD answers for its computers.
            $hostName = $_.HostName
            $port = $null
            if (Get-Command Test-ComputerPort -ErrorAction SilentlyContinue) { $port = Test-ComputerPort $hostName 445, 3389 1000 }
            else {
                $attempts = foreach ($tcpPort in 445, 3389) {
                    $client = [System.Net.Sockets.TcpClient]::new()
                    @{ Port = $tcpPort; Client = $client; Task = $client.ConnectAsync($hostName, $tcpPort) }
                }
                try {
                    $watch = [System.Diagnostics.Stopwatch]::StartNew()
                    while ($true) {
                        $port = $attempts | Where-Object { $_.Task.Status -eq 'RanToCompletion' } | ForEach-Object { $_.Port } | Select-Object -First 1
                        $pending = @($attempts | Where-Object { -not $_.Task.IsCompleted })
                        $left = 1000 - $watch.ElapsedMilliseconds
                        if ($port -or -not $pending.Count -or $left -le 0) { break }
                        $null = [System.Threading.Tasks.Task]::WaitAny([System.Threading.Tasks.Task[]]@($pending | ForEach-Object { $_.Task }), [int]$left)
                    }
                }
                finally { foreach ($attempt in $attempts) { $attempt.Client.Dispose() } }
            }
            if ($port) { $how = "port $port" }
        }
        [pscustomobject]@{ Id = $_.Id; How = $how; Address = $address }
    }
}.ToString()

$onlineChecks = [System.Collections.Generic.List[object]]::new()
$onlineTimer = [System.Windows.Threading.DispatcherTimer]::new()
$onlineTimer.Interval = [timespan]::FromMilliseconds(150)

function Start-OnlineCheck($Computers, [switch]$Quiet) {
    # -Quiet: no toast at the end, for a check nobody asked for.
    if (-not $gridColumns.Shown['Online']) {
        $gridColumns.Shown['Online'] = $true
        Update-ColumnVisibility
    }
    $rows = @{}
    $inputs = for ($i = 0; $i -lt $Computers.Count; $i++) {
        $row = $Computers[$i]
        $rows[$i] = $row
        $row.Online = '…'
        $row.OnlineTip = Tr 'Vérification…'
        $row.IsOnline = $null
        $row.OnlineLabel = Tr 'Vérification…'
        $row.OnlineAddress = ''

        [pscustomobject]@{ Id = $i; HostName = $row.HostName }
    }
    Update-ChangedRow
    $shell = [powershell]::Create()
    $null = $shell.AddScript($onlineCheckScript).AddParameters(@{ Computers = @($inputs); FakeModule = $fakeADModule })
    $output = [System.Management.Automation.PSDataCollection[psobject]]::new()
    $noInput = [System.Management.Automation.PSDataCollection[psobject]]::new()
    $noInput.Complete()
    $onlineChecks.Add(@{ Shell = $shell; Handle = $shell.BeginInvoke($noInput, $output); Output = $output; Read = 0; Rows = $rows; Lines = [System.Collections.Generic.List[string]]::new(); Quiet = [bool]$Quiet
                       Stale = $false; Drawn = [System.Diagnostics.Stopwatch]::StartNew() })
    $onlineTimer.Start()
}

function Update-OnlineCheck {
    foreach ($check in @($onlineChecks)) {
        $changed = $false
        while ($check.Read -lt $check.Output.Count) {
            $answer = $check.Output[$check.Read]
            $check.Read++
            $row = $check.Rows[[int]$answer.Id]
            $address = if ($answer.Address) { [string]$answer.Address } else { Tr 'nom DNS introuvable' }
            $row.IsOnline = [bool]$answer.How
            $row.Online = if ($answer.How) { "✔ $address" } else { "✖ $address" }
            $row.OnlineTip = if ($answer.How) { (Tr 'En ligne ({0})') -f $answer.How } else { Tr 'Hors ligne : pas de réponse au ping ni aux ports 445 et 3389' }
            $row.OnlineLabel = if ($answer.How) { Tr 'En ligne' } else { Tr 'Hors ligne' }
            $row.OnlineAddress = $address
            $check.Lines.Add($(if ($answer.How) { (Tr '✔ {0} : en ligne ({1}) — {2}') -f $row.ComputerName, $answer.How, $address }
                               else { (Tr '✖ {0} : hors ligne (pas de réponse au ping ni aux ports 445 et 3389) — {1}') -f $row.ComputerName, $address }))
            $changed = $true
        }
        if ($check.Handle.IsCompleted -and $check.Read -ge $check.Output.Count) {
            $onlineChecks.Remove($check) | Out-Null
            try { $null = $check.Shell.EndInvoke($check.Handle) } catch { Write-Host ((Tr 'Vérifier en ligne : {0}') -f $_) }
            finally { $check.Shell.Dispose() }
            # A computer the check couldn't answer for isn't left « … ».
            foreach ($row in $check.Rows.Values) {
                if ($row.Online -eq '…') {
                    $row.Online = '✖ ' + (Tr 'non vérifié'); $row.OnlineTip = Tr 'La vérification a échoué.'; $row.IsOnline = $false
                    $row.OnlineLabel = Tr 'Échec'; $row.OnlineAddress = Tr 'non vérifié'; $changed = $true
                }
            }
            $online = @($check.Lines | Where-Object { $_.StartsWith('✔') }).Count
            $sorted = @($check.Lines | Where-Object { $_.StartsWith('✖') }) + @($check.Lines | Where-Object { $_.StartsWith('✔') })
            $offline = @($check.Rows.Values | Where-Object { -not $_.IsOnline } | ForEach-Object ComputerName | Sort-Object)
            $heading, $text = if ($check.Lines.Count -eq 1) {
                $(if ($online) { Tr 'En ligne' } else { Tr 'Hors ligne' }), $check.Lines[0]
            }
            else {
                ((Tr '{0} en ligne sur {1}') -f $online, $check.Rows.Count), $(if ($offline.Count) { (Tr 'Hors ligne : {0}') -f ($offline -join ', ') } else { Tr '✔ Tous en ligne' })
            }
            if (-not $check.Quiet) { Show-ActionNotice $heading $text ($sorted -join "`n") }
        }
        # Each redraw goes through every row: with thousands, one a second at most.
        if ($changed) { $check.Stale = $true }
        if ($check.Stale -and ($script:results.Rows.Count -lt 1000 -or $check.Drawn.ElapsedMilliseconds -ge 1000 -or -not $onlineChecks.Contains($check))) {
            $check.Stale = $false
            $check.Drawn.Restart()
            Update-ChangedRow
        }
    }
    if (-not $onlineChecks.Count) { $onlineTimer.Stop() }
}
$onlineTimer.Add_Tick({ Update-OnlineCheck })

function Start-RemoteTool([string]$Title, [string]$FilePath, [string]$Arguments, $Computer) {
    # The host name comes from AD (dNSHostName, which whoever may write the object sets) and reaches the tool's command
    # line: only what a host name can hold gets there. A space would give the tool another argument (mstsc: a connection
    # file on someone's share).
    if ($Computer -and "$($Computer.HostName)" -notmatch '^[A-Za-z0-9._-]+\z') {
        Show-ActionReport @((Tr '✖ {0} : {1}') -f $Computer.ComputerName, ((Tr "nom d'ordinateur invalide : '{0}'") -f $Computer.HostName)) -Title $Title
        return
    }
    if ($useFakeAD) {
        Show-Dialog -Title $Title -Message ((Tr "AD fictif : rien n'est lancé.") + "`n`n$FilePath $Arguments")
        return
    }
    try {
        Start-Process -FilePath (Get-WindowsProgram $FilePath) -ArgumentList $Arguments -ErrorAction Stop
    }
    catch {
        Show-Dialog -Title $Title -Icon 'xcircle' -Tone 'danger' -Message ((Tr 'Impossible de lancer {0} : {1}') -f $FilePath, $_.Exception.Message)
    }
}

# Each action has its own runspace; a timer gives its output or error to OnDone, or stops it at its time limit.
$backgroundActions = [System.Collections.Generic.List[object]]::new()
$backgroundTimer = [System.Windows.Threading.DispatcherTimer]::new()
$backgroundTimer.Interval = [timespan]::FromMilliseconds(50)

function Start-BackgroundAction([string]$Script, [hashtable]$Parameters, [int]$TimeoutSeconds, [scriptblock]$OnDone, $State, [string[]]$Functions = @()) {
    # It follows the process's execution policy. $Functions: those of Repère that $Script calls, by their names.
    $sessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    foreach ($name in $Functions) { $sessionState.Commands.Add([System.Management.Automation.Runspaces.SessionStateFunctionEntry]::new($name, (Get-Item "function:$name").Definition)) }
    $shell = [powershell]::Create($sessionState)
    $null = $shell.AddScript($Script).AddParameters($Parameters)
    $script:backgroundActions.Add(@{ Shell = $shell; Handle = $shell.BeginInvoke(); Watch = [System.Diagnostics.Stopwatch]::StartNew()
                                     Timeout = $TimeoutSeconds; OnDone = $OnDone; State = $State })
    $script:backgroundTimer.Start()
}

function Update-BackgroundAction {
    foreach ($action in @($script:backgroundActions)) {
        $timedOut = -not $action.Handle.IsCompleted -and $action.Watch.Elapsed.TotalSeconds -ge $action.Timeout
        if (-not $action.Handle.IsCompleted -and -not $timedOut) { continue }
        # Already collected by a tick that ran while an OnDone's window was open (ShowDialog lets the timer run).
        if (-not $script:backgroundActions.Remove($action)) { continue }
        $output = $null
        $failure = $null
        if ($timedOut) {
            # Not waited for: Remove-StoppedJob disposes it once it has ended on its own.
            Stop-Shell $action.Shell
            $script:search.Stopping.Add($action)
            $failure = (Tr 'pas de réponse après {0} secondes (ordinateur éteint ou injoignable ?)') -f $action.Timeout
        }
        else {
            try {
                $output = @($action.Shell.EndInvoke($action.Handle))
                if ($action.Shell.Streams.Error.Count) { $failure = Add-ErrorKind $action.Shell.Streams.Error[0].Exception.Message $action.Shell.Streams.Error[0] }
            }
            catch {
                $failure = $_.Exception.InnerException.Message
                if (-not $failure) { $failure = $_.Exception.Message }
                $failure = Add-ErrorKind $failure $_
            }
            finally { $action.Shell.Dispose() }
        }
        & $action.OnDone $output $failure $action.State
    }
    if (-not $script:backgroundActions.Count) { $script:backgroundTimer.Stop() }
}
$backgroundTimer.Add_Tick({ Update-BackgroundAction })

# Invoke-GPUpdate when the GPMC tools are installed: it also covers each user session. Without them, or when the
# firewall closes its connection, Repère's own task over CIM, for the computer only.
$policyUpdateScript = {
    param([string]$HostName, [string]$FakeModule, [string]$RemoteAccessScript)
    $ErrorActionPreference = 'Stop'
    . ([scriptblock]::Create($RemoteAccessScript))
    $gpmcError = $null
    if ($FakeModule) { Import-Module $FakeModule }
    elseif (Get-Module -ListAvailable GroupPolicy) {
        try {
            Import-Module GroupPolicy -WarningAction SilentlyContinue
            Invoke-GPUpdate -Computer $HostName -Force -RandomDelayInMinutes 0
            return [pscustomobject]@{ Method = 'Invoke-GPUpdate'; ExitCode = 0 }
        }
        catch { $gpmcError = $_ }
    }
    try { $code = Invoke-PolicyUpdateTask $HostName }
    catch {
        if (-not $gpmcError) { throw }
        # Both errors kept with the message, for their codes (Get-ErrorKind).
        $failure = [System.Exception]::new("Invoke-GPUpdate : $($gpmcError.Exception.Message.Trim()) | $($_.Exception.Message.Trim())", $_.Exception)
        $failure.Data['Repere.Causes'] = @($gpmcError, $_)
        throw $failure
    }
    [pscustomobject]@{ Method = 'Task'; ExitCode = $code }
}.ToString()

function Get-RemoteFailureReason($Failure) {
    # By the error's codes, whatever Windows' language; by its message only for a failure that came as text. «
    # Injoignable » only for transport errors: Repère's own messages name WinRM too, about a computer that was reached.
    $kinds = @(Get-ErrorKind $Failure)
    if ($kinds -contains 'AccessDenied') { return Tr "accès refusé (il faut être administrateur de l'ordinateur)" }
    # A stale DNS record: the computer that answered isn't the one asked for.
    if ($kinds -contains 'WrongPrincipal') { return (Tr 'un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée ({0})') -f $Failure }
    if ($kinds -contains 'RpcUnavailable' -or $kinds -contains 'WinRMUnreachable') { return (Tr 'ordinateur injoignable ({0})') -f $Failure }
    if ($kinds.Count) { return "$Failure" }
    switch -Regex ($Failure) {
        'Accès refusé|Access is denied|0x80070005' { return Tr "accès refusé (il faut être administrateur de l'ordinateur)" }
        'serveur RPC n.est pas disponible|RPC server is unavailable|0x800706BA|0x80338012|WS-Management service cannot process' { return (Tr 'ordinateur injoignable ({0})') -f $Failure }
        default { return "$Failure" }
    }
}

function Test-RemoteUnreachable($Failure) {
    # Off, or behind a firewall: said in a toast rather than a report.
    $kinds = @(Get-ErrorKind $Failure)
    # DCOM failing beside it doesn't make that a computer that's off.
    if ($kinds.Count) { return $kinds -notcontains 'AccessDenied' -and $kinds -notcontains 'WrongPrincipal' -and $kinds -contains 'RpcUnavailable' }
    $timedOut = [regex]::Escape((Tr 'pas de réponse après {0} secondes (ordinateur éteint ou injoignable ?)')).Replace('\{0}', '\d+')
    $Failure -notmatch 'Accès refusé|Access is denied|0x80070005' -and
        $Failure -match "serveur RPC n.est pas disponible|RPC server is unavailable|0x800706BA|^$timedOut$"
}

function Show-UnreachableNotice([string]$Title, [string]$Name, [string]$Reason, [string]$Details, [switch]$Persist) {
    Show-ActionNotice $Title ((Tr '✖ {0} : {1}') -f $Name, $Reason) $Details -Persist:$Persist
}

$script:PolicyUpdates = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

function Start-PolicyUpdate($Computer) {
    # A failure stays until it's closed: the technician may have moved on during the 2 minutes.
    $title = Tr 'Forcer les stratégies'
    $running = (Tr '{0} : en cours…') -f $Computer.ComputerName
    $waitTip = Tr "gpupdate peut prendre jusqu'à 2 minutes."
    Show-ActionNotice $title $running $waitTip -Persist
    if (-not $script:PolicyUpdates.Add($Computer.HostName)) { return }
    Start-BackgroundAction $policyUpdateScript @{ HostName = $Computer.HostName; FakeModule = $fakeADModule; RemoteAccessScript = $script:RemoteAccessScript } 300 {
        param($output, $failure, $computer)
        $null = $script:PolicyUpdates.Remove($computer.HostName)
        $name = $computer.ComputerName
        $title = Tr 'Forcer les stratégies'
        if ($failure -and (Test-RemoteUnreachable $failure)) {
            Show-UnreachableNotice $title $name (Tr 'injoignable (ni WinRM ni DCOM ne répondent : ordinateur éteint, ou pare-feu)') $failure -Persist
            return
        }
        if ($failure) {
            Show-ActionNotice $title ((Tr '✖ {0} : {1}') -f $name, (Get-RemoteFailureReason $failure)) $failure -Persist
            return
        }
        $result = @($output)[-1]
        if ($result.Method -eq 'Invoke-GPUpdate') {
            Show-ActionNotice $title ((Tr '✔ {0} : mise à jour lancée') -f $name) (Tr "Pour l'ordinateur et chaque session ouverte.")
        }
        # The sessions of logged-on users weren't refreshed.
        elseif ($result.ExitCode -eq 0) {
            Show-ActionNotice $title ((Tr "✔ {0} : stratégies de l'ordinateur à jour") -f $name) (Tr 'Les sessions des utilisateurs les recevront à leur prochaine mise à jour.')
        }
        else {
            Show-ActionNotice $title ((Tr '✖ {0} : gpupdate a échoué (code {1})') -f $name, $result.ExitCode) (Tr "Le journal Système de l'ordinateur dit pourquoi (source GroupPolicy).") -Persist
        }
    } $Computer
}

# The computers where Repère turned WinRM on. Holders: the terminals and Caractéristiques windows that use it; once the
# last one is done, Repère puts WinRM back. Until: when the computer does it on its own.
$script:WinRMLeases = @{}
# The computers where WinRM is being put back, each with what was asked for meanwhile, done after rather than on a WinRM
# about to go.
$script:WinRMRestoring = @{}
$winrmTimer = [System.Windows.Threading.DispatcherTimer]::new()
$winrmTimer.Interval = [timespan]::FromSeconds(2)

# DCOM (135) is how Repère can turn WinRM on. Ping: the computer is on, but a firewall may be slow or strict.
$winrmCheckScript = {
    param([string]$HostName, [string]$FakeModule, [string]$RemoteAccessScript)
    if ($FakeModule) { Import-Module $FakeModule }
    . ([scriptblock]::Create($RemoteAccessScript))
    if (Test-RemotePort $HostName 5985) { return 'WinRM' }
    if (Test-RemotePort $HostName 135) { return 'DCOM' }
    if (Test-Connection -TargetName $HostName -Count 1 -TimeoutSeconds 1 -Quiet -ErrorAction SilentlyContinue) { return 'Ping' }
    'None'
}.ToString()

$winrmEnableScript = {
    param([string]$HostName, [int]$Hours, [string]$FakeModule, [string]$RemoteAccessScript)
    $ErrorActionPreference = 'Stop'
    if ($FakeModule) { Import-Module $FakeModule }
    . ([scriptblock]::Create($RemoteAccessScript))
    [pscustomobject]@{ Until = Enable-TemporaryWinRM $HostName (Get-LocalAddress) $Hours }
}.ToString()

$winrmAnswerScript = {
    param([string]$HostName, [string]$FakeModule, [string]$RemoteAccessScript)
    if ($FakeModule) { Import-Module $FakeModule }
    . ([scriptblock]::Create($RemoteAccessScript))
    (Test-RemotePort $HostName 5985) -and (Test-RemoteWinRM $HostName)
}.ToString()

$winrmRestoreScript = {
    param([string]$HostName, [string]$FakeModule, [string]$RemoteAccessScript)
    $ErrorActionPreference = 'Stop'
    if ($FakeModule) { Import-Module $FakeModule }
    . ([scriptblock]::Create($RemoteAccessScript))
    Restore-TemporaryWinRM $HostName
}.ToString()

function Start-RemotePowerShell($Computer) {
    # The host name comes from AD and goes into the new window's command line: only what a host name can hold gets
    # there.
    if ($Computer.HostName -notmatch '^[A-Za-z0-9._-]+\z') {
        Show-ActionReport @((Tr '✖ {0} : {1}') -f $Computer.ComputerName, ((Tr "nom d'ordinateur invalide : '{0}'") -f $Computer.HostName)) -Title (Tr 'PowerShell à distance')
        return
    }
    if ($script:WinRMRestoring.ContainsKey($Computer.HostName)) {
        $script:WinRMRestoring[$Computer.HostName].Terminal = $Computer
        Show-ActionNotice (Tr 'PowerShell à distance') ((Tr '{0} : WinRM est en train d''être remis comme avant. PowerShell à distance reprend ensuite.') -f $Computer.ComputerName)
        return
    }
    # Checked even where Repère turned WinRM on: with a terminal left open, the computer may have restarted, or its time
    # run out, and WinRM is off again.
    Start-BackgroundAction $winrmCheckScript @{ HostName = $Computer.HostName; FakeModule = $fakeADModule; RemoteAccessScript = $script:RemoteAccessScript } 15 {
        param($output, $failure, $computer)
        $title = Tr 'PowerShell à distance'
        # WinRM began being put back while the check ran: what it found may be gone.
        if ($script:WinRMRestoring.ContainsKey($computer.HostName)) {
            $script:WinRMRestoring[$computer.HostName].Terminal = $computer
            Show-ActionNotice $title ((Tr '{0} : WinRM est en train d''être remis comme avant. PowerShell à distance reprend ensuite.') -f $computer.ComputerName)
            return
        }
        $answer = if (-not $failure) { "$(@($output)[-1])" }
        $hours = 4
        if ($answer -eq 'None') { Show-UnreachableNotice $title $computer.ComputerName (Tr 'hors ligne (pas de réponse au ping, ni à WinRM ni à DCOM)') }
        elseif ($failure -and (Test-RemoteUnreachable $failure)) { Show-UnreachableNotice $title $computer.ComputerName $failure }
        elseif ($failure) { Show-ActionReport @((Tr '✖ {0} : {1}') -f $computer.ComputerName, $failure) -Title $title }
        elseif ($answer -eq 'WinRM') { Open-RemoteTerminal $computer }
        elseif ($answer -eq 'Ping') {
            # Turning WinRM on goes through DCOM, so it may fail too.
            $message = Tr "Ni WinRM ni DCOM n'ont répondu : un pare-feu les bloque peut-être. Repère peut essayer d'activer WinRM pour cette session. Il est remis comme avant à la fermeture du terminal."
            Request-TemporaryWinRM $computer $title $message 'terminal' $hours 'Terminal' -Heading ((Tr '{0} répond au ping, mais pas à Repère') -f $computer.ComputerName)
        }
        else {
            $message = Tr "Repère peut l'activer pour cette session. Il est remis comme avant à la fermeture du terminal."
            Request-TemporaryWinRM $computer $title $message 'terminal' $hours 'Terminal'
        }
    } $Computer
}

function Request-TemporaryWinRM($Computer, [string]$Title, [string]$Message, [string]$Icon, [int]$Hours, [string]$OpenWith, [string]$AltText, [string]$Heading, [string]$SccmWhy) {
    # $OpenWith: Terminal or Specs. $AltText: go on without WinRM, over DCOM. $SccmWhy: also offer Lire depuis SCCM,
    # whose banner says why the computer wasn't read.
    if (-not $Heading) { $Heading = (Tr "WinRM n'est pas activé sur {0}") -f $Computer.ComputerName }
    # WinRM is off, so a lease left there is over: kept, closing its last terminal would put WinRM back while it's being
    # turned on again.
    $script:WinRMLeases.Remove($Computer.HostName)
    $state = @{ Computer = $Computer; Hours = $Hours; Title = $Title; OpenWith = $OpenWith; SccmWhy = $SccmWhy; SccmFailure = $Heading }
    $sccm = @{}
    if ($SccmWhy) {
        $Message = $Message + ' ' + (Tr "Lire depuis SCCM montre son dernier inventaire, sans contacter l'ordinateur.")
        $sccm = @{ OtherText = Tr 'Lire depuis SCCM'; OnOther = { param($state) Open-SpecsWindow $state.Computer -FromSccm -Why $state.SccmWhy -Failure $state.SccmFailure } }
    }
    Show-Dialog -Title $Title -Heading $Heading -Message $Message -Icon $Icon -Tone 'warn' @sccm `
        -OkText (Tr 'Activer WinRM') -AltText $AltText -State $state -OnAlt { param($state) Open-WinRMClient $state.Computer $state.OpenWith -Dcom } -OnOk {
        param($state)
        Show-ActionNotice $state.Title ((Tr '{0} : activation de WinRM…') -f $state.Computer.ComputerName) (Tr "Repère active WinRM, puis attend qu'il réponde : jusqu'à une minute.") -Persist -Owner 'WinRM'
        if ($script:WinRMEnabling.Add($state.Computer.HostName)) { Enter-BusyWindow $script:win }
        $parameters = @{ HostName = $state.Computer.HostName; Hours = $state.Hours; FakeModule = $script:fakeADModule; RemoteAccessScript = $script:RemoteAccessScript }
        Start-BackgroundAction $script:winrmEnableScript $parameters 150 {
            param($output, $failure, $state)
            $computer = $state.Computer
            if (-not $failure) {
                Complete-WinRMEnable $computer
                Add-WinRMLease $computer @($output)[-1].Until $state.Title
                Open-WinRMClient $computer $state.OpenWith
                return
            }
            # A step can fail once WinRM is on already (#316), and a second click then worked. So WinRM is asked first:
            # when it answers, Repère goes on.
            $state.Failure = $failure
            $parameters = @{ HostName = $computer.HostName; FakeModule = $script:fakeADModule; RemoteAccessScript = $script:RemoteAccessScript }
            Start-BackgroundAction $script:winrmAnswerScript $parameters 30 {
                param($answer, $answerFailure, $state)
                $computer = $state.Computer
                Complete-WinRMEnable $computer
                if ($answerFailure -or -not ($answer -and [bool]@($answer)[-1])) {
                    Show-ActionReport @((Tr "✖ {0} : WinRM non activé ({1})") -f $computer.ComputerName, (Get-RemoteFailureReason $state.Failure)) -Title $state.Title
                    return
                }
                Write-Host ((Tr 'Activer WinRM ({0}) : {1}, mais WinRM répond.') -f $computer.HostName, $state.Failure)
                # When the computer puts it back on its own isn't known.
                Add-WinRMLease $computer $null $state.Title
                Open-WinRMClient $computer $state.OpenWith
            } $state
        } $state
    }
}

$script:WinRMEnabling = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

function Complete-WinRMEnable($Computer) {
    if ($script:WinRMEnabling.Remove($Computer.HostName)) { Exit-BusyWindow $script:win }
    if ($script:WinRMEnabling.Count) { return }
    Hide-ActionNotice -Owner 'WinRM'
}

function Add-WinRMLease($Computer, $Until, [string]$Title) {
    # Two clicks before it answered: one lease.
    if ($script:WinRMLeases.ContainsKey($Computer.HostName)) { return }
    $script:WinRMLeases[$Computer.HostName] = @{ Computer = $Computer; Holders = [System.Collections.Generic.List[object]]::new(); Until = $Until; Title = $Title }
}

function Open-WinRMClient($Computer, [string]$OpenWith, [switch]$Dcom) {
    if ($OpenWith -eq 'Specs') { Open-SpecsWindow $Computer -Protocol $(if ($Dcom) { 'DCOM' } else { '' }) }
    else { Open-RemoteTerminal $Computer }
}

# Whether the computer can be read, in a few seconds when it can't. State: Ready, NoWinRM (DCOM reads: Repère can turn
# WinRM on), Failed (WinRMError is $null when its port is closed), Offline or NoDns. Ready gives its session, still open,
# as Connection (Session, Protocol, System): whoever takes it closes it.
$specsCheckScript = {
    param([string]$HostName, [string]$FakeModule)
    if ($FakeModule) { Import-Module $FakeModule }
    if ($HostName -notmatch '^\d{1,3}(\.\d{1,3}){3}$') {
        try {
            # The fake AD's. Windows' own takes up to a second to load, and its whole name, not a pattern, would load it.
            if (Get-Command 'Resolve-DnsNam[e]' -ListImported -ErrorAction Ignore) { $null = Resolve-DnsName -Name $HostName -QuickTimeout -ErrorAction Stop }
            elseif (-not [System.Net.Dns]::GetHostAddressesAsync($HostName).Wait(5000)) { return [pscustomobject]@{ State = 'NoDns' } }
        }
        catch {
            # NoData: the name is in the DNS, without an address.
            $cause = $_.Exception.GetBaseException()
            if ($cause -isnot [System.Net.Sockets.SocketException] -or $cause.SocketErrorCode -ne 'NoData') { return [pscustomobject]@{ State = 'NoDns' } }
        }
    }
    $open = @()
    if (Get-Command Test-ComputerPort -ErrorAction SilentlyContinue) { $open = @(foreach ($port in 5985, 135) { if (Test-ComputerPort $HostName @($port) 2000) { $port } }) }
    else {
        $attempts = foreach ($port in 5985, 135) {
            $client = [System.Net.Sockets.TcpClient]::new()
            @{ Port = $port; Client = $client; Task = $client.ConnectAsync($HostName, $port) }
        }
        try {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            while ($true) {
                # Once WinRM's port answers, DCOM's isn't waited for.
                $pending = @($attempts | Where-Object { -not $_.Task.IsCompleted })
                $left = 2000 - $watch.ElapsedMilliseconds
                if ($attempts[0].Task.Status -eq 'RanToCompletion' -or -not $pending.Count -or $left -le 0) { break }
                $null = [System.Threading.Tasks.Task]::WaitAny([System.Threading.Tasks.Task[]]@($pending | ForEach-Object { $_.Task }), [int]$left)
            }
            $open = @($attempts | Where-Object { $_.Task.Status -eq 'RanToCompletion' } | ForEach-Object { $_.Port })
        }
        finally { foreach ($attempt in $attempts) { $attempt.Client.Dispose() } }
    }
    if (-not $open.Count) {
        $ping = Test-Connection -TargetName $HostName -Count 1 -TimeoutSeconds 1 -Quiet -ErrorAction SilentlyContinue
        return [pscustomobject]@{ State = 'Offline'; Ping = [bool]$ping }
    }

    $read = {
        param([switch]$Dcom, [switch]$Keep)
        $parameters = @{ ComputerName = $HostName; OperationTimeoutSec = 10; ErrorAction = 'Stop' }
        if ($Dcom) { $parameters.SessionOption = New-CimSessionOption -Protocol Dcom }
        $session = New-CimSession @parameters
        $kept = $false
        try {
            $system = Get-CimInstance -CimSession $session -ClassName Win32_OperatingSystem -OperationTimeoutSec 10 -ErrorAction Stop
            if ($Keep) {
                @{ Session = $session; Protocol = $(if ($Dcom) { 'DCOM' } else { 'WinRM' }); System = $system }
                $kept = $true
            }
        }
        finally { if (-not $kept) { Remove-CimSession $session -ErrorAction SilentlyContinue } }
    }
    $winrmError = $winrmCause = $null
    if ($open -contains 5985) {
        try { return [pscustomobject]@{ State = 'Ready'; Protocol = 'WinRM'; Connection = & $read -Keep } }
        catch { $winrmError = $_.Exception.Message.Trim(); $winrmCause = $_ }
    }
    # DCOM, as the window would, whether 135 answered in time or not.
    try { $connection = & $read -Dcom -Keep:([bool]$winrmError) }
    catch { return [pscustomobject]@{ State = 'Failed'; WinRMError = $winrmError; DcomError = $_.Exception.Message.Trim(); Causes = @($winrmCause, $_) } }
    if ($winrmError) { return [pscustomobject]@{ State = 'Ready'; Protocol = 'DCOM'; Connection = $connection } }
    [pscustomobject]@{ State = 'NoWinRM' }
}.ToString()

# The bar shows one toast at a time: when a check ends while another runs, the other's comes back.
$script:SpecsChecks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$script:SpecsCheckNotices = @{}
$script:SpecsCheckNoticeShown = @{ HostName = ''; Text = '' }

function Close-SpecsCheckSession($Output) {
    # Not Remove-CimSession: it doesn't find another runspace's session. On another thread: closing may wait for the
    # computer. By the interface: a CimSession has two Dispose methods, and no cast to Action works. The fake AD's has
    # nothing to close.
    foreach ($answer in @($Output)) {
        $connection = if ($answer) { $answer.PSObject.Properties['Connection'] }
        $session = if ($connection -and $connection.Value) { $connection.Value.Session }
        if ($session -is [System.IDisposable]) { $null = [System.Threading.Tasks.Task]::Run([System.IDisposable].GetMethod('Dispose').CreateDelegate([System.Action], $session)) }
    }
}

function Start-SpecsCheck($Computer) {
    # The window opens once the computer answers and can be read. With a site in Paramètres › SCCM, a computer that's
    # off gets SCCM's inventory instead (Start-SpecsSccmFallback).
    if (Show-OpenSpecsWindow $Computer) { return }
    if ($script:WinRMRestoring.ContainsKey($Computer.HostName)) {
        $script:WinRMRestoring[$Computer.HostName].Specs = $Computer
        Show-ActionNotice (Tr 'Caractéristiques') ((Tr '{0} : WinRM est en train d''être remis comme avant. Caractéristiques reprend ensuite.') -f $Computer.ComputerName)
        return
    }
    if (-not $script:SpecsChecks.Add($Computer.HostName)) { return }
    Enter-BusyWindow $script:win
    Show-SpecsCheckNotice $Computer.HostName ((Tr 'Connexion à {0}…') -f $Computer.ComputerName)
    Start-BackgroundAction $script:specsCheckScript @{ HostName = $Computer.HostName; FakeModule = $script:fakeADModule } 30 {
        param($output, $failure, $computer)
        # No window opens on this answer.
        if ($failure -or $script:WinRMRestoring.ContainsKey($computer.HostName)) { Close-SpecsCheckSession $output }
        Exit-SpecsCheck $computer.HostName
        # WinRM began being put back while the check ran: what it found may be gone, and a window opened now would hold
        # no lease.
        if ($script:WinRMRestoring.ContainsKey($computer.HostName)) {
            $script:WinRMRestoring[$computer.HostName].Specs = $computer
            Show-ActionNotice (Tr 'Caractéristiques') ((Tr '{0} : WinRM est en train d''être remis comme avant. Caractéristiques reprend ensuite.') -f $computer.ComputerName)
            return
        }
        $title = Tr 'Caractéristiques'
        $answer = if (-not $failure) { @($output)[-1] }
        $name = $computer.ComputerName
        # Off, or not in the DNS: a toast. Otherwise a warning with Windows' own messages. Notice and Details are read
        # by key: strict mode refuses a missing key read as a property.
        $warning = Get-SpecsCheckWarning $name $answer $failure
        $sccm = if ($warning) { Read-SccmSetting }
        if ($warning -and $warning['Notice']) {
            if ($sccm) { Start-SpecsSccmFallback $computer $sccm $warning.Notice (Get-SpecsCheckWhy $answer $failure) -Short $warning['Short']; return }
            Show-ActionNotice $title $warning.Notice
            return
        }
        if ($warning) {
            $details = $warning['Details']
            $dialog = @{
                Title = $title; Heading = $warning.Heading; Message = $warning.Message; Icon = $warning.Icon; Tone = 'warn'
                Details = $details; DetailsLabel = $(if ($details) { Tr 'Message de Windows' })
            }
            # SCCM's inventory is offered, not opened by itself: the computer may well be read once the problem is
            # fixed.
            if ($sccm) {
                $dialog.OkText = Tr 'Lire depuis SCCM'
                $dialog.State = @{ Computer = $computer; Why = Get-SpecsCheckWhy $answer $failure; Failure = (Tr '{0} : {1}') -f $warning.Heading, $warning.Message }
                $dialog.OnOk = { param($state) Open-SpecsWindow $state.Computer -FromSccm -Why $state.Why -Failure $state.Failure }
            }
            Show-Dialog @dialog
            return
        }
        if ($answer.State -eq 'Ready') {
            # WinRM that refused isn't tried again first.
            Open-SpecsWindow $computer -Protocol $answer.Protocol -Connection $answer.Connection
            return
        }
        $hours = 4
        $site = Read-SccmSetting
        if ($answer.State -eq 'Offline') {
            # Turning WinRM on goes through DCOM, as Lire par DCOM does: either may fail too.
            $message = Tr "Ni WinRM ni DCOM n'ont répondu : un pare-feu les bloque peut-être. Repère peut essayer d'activer WinRM pour cette lecture, ou de lire par DCOM. WinRM est remis comme avant à la fermeture de la fenêtre."
            $why = if ($site) { Tr 'répond au ping, mais pas à Repère' }
            Request-TemporaryWinRM $computer $title $message 'cpu' $hours 'Specs' (Tr 'Lire par DCOM') -Heading ((Tr '{0} répond au ping, mais pas à Repère') -f $name) -SccmWhy $why
            return
        }
        $message = Tr "Repère peut l'activer pour cette lecture. Il est remis comme avant à la fermeture de la fenêtre."
        $why = if ($site) { Tr "n'a pas été lu : WinRM n'y est pas activé" }
        Request-TemporaryWinRM $computer $title $message 'cpu' $hours 'Specs' (Tr 'Lire par DCOM') -SccmWhy $why
    } $Computer
}

function Show-SpecsCheckNotice([string]$HostName, [string]$Text, [switch]$Quiet) {
    # What the bar shows is noted: a notice shown since, by anything, isn't this one's.
    Show-ActionNotice (Tr 'Caractéristiques') $Text -Persist -Check -Quiet:$Quiet
    $script:SpecsCheckNotices[$HostName] = $Text
    $script:SpecsCheckNoticeShown = @{ HostName = $HostName; Text = $script:toastText.Text }
}

function Exit-SpecsCheck([string]$HostName) {
    # The toast goes only while it still says a check's: another action's stays.
    if ($script:SpecsChecks.Remove($HostName)) { Exit-BusyWindow $script:win }
    $script:SpecsCheckNotices.Remove($HostName)
    $shown = $script:SpecsCheckNoticeShown
    $checkShown = $script:noticePersists -and $shown.Text -and $script:toastText.Text -ceq $shown.Text
    if (-not $script:SpecsChecks.Count) {
        if ($checkShown) { Hide-ActionNotice -Check }
        return
    }
    if ($shown.HostName -ne $HostName -or -not $checkShown) { return }
    if (-not (Show-RunningSpecsCheckNotice)) { Hide-ActionNotice -Check }
}

function Show-RunningSpecsCheckNotice {
    # $false when none runs.
    $other = @($script:SpecsCheckNotices.Keys | Where-Object { $script:SpecsChecks.Contains($_) }) | Select-Object -First 1
    if (-not $other) { return $false }
    $null = Show-SpecsCheckNotice $other $script:SpecsCheckNotices[$other] -Quiet
    $true
}

function Show-KeptNotice {
    # $false when there's none.
    if (Show-RunningSpecsCheckNotice) { return $true }
    if ($script:SpecsChecks.Count) { return $false }
    Restore-ReplacedNotice
}

# A notice shown over a check's toast fades: the check's comes back rather than an empty bar.
$script:noticeTimer.Add_Tick({ $null = Show-KeptNotice })

function Start-SpecsSccmFallback($Computer, $Sccm, [string]$Notice, [string]$Why, [string]$Short) {
    # SCCM's inventory is read before the window opens, so that a computer SCCM has no record of only gets the toast.
    if ($script:SpecsChecks.Add($Computer.HostName)) { Enter-BusyWindow $script:win }
    Show-SpecsCheckNotice $Computer.HostName ((Tr '{0} : lecture de son inventaire SCCM…') -f $Computer.ComputerName)
    $lead = if ($Short) { $Short } else { $Notice }
    $context = @{ Computer = $Computer; Notice = $Notice; Lead = $lead; Why = $Why; Watch = [System.Diagnostics.Stopwatch]::StartNew() }
    try {
        Start-BackgroundRead -Command 'Get-SccmSpec' -Arguments @($Sccm, $Computer.ComputerName, $Computer.Domain) `
            -Functions (Get-SccmReadFunction) -Variables (Get-SccmReadVariable) -Timeout (Get-SccmReadTimeout) -Sccm -Context $context -OnDone {
            param($context, $read, $problem)
            $computer = $context.Computer
            # First: whatever fails below, the computer isn't left blocked.
            Exit-SpecsCheck $computer.HostName
            Start-SccmStopSweep
            try {
                if (-not $problem -and $read -and $read.Inventory) {
                    $read.Seconds = $context.Watch.Elapsed.TotalSeconds
                    Open-SpecsWindow $computer -SccmRead $read -Why $context.Why -Failure ($context.Notice -replace '^✖\s*')
                    return
                }
                $answer = if ($problem -or -not $read) { 'NotChecked' } else { [string]$read.Answer }
                $reason = if ($problem) { ConvertTo-FrenchError $problem } elseif ($read -and $read.Reason) { [string]$read.Reason } else { Tr "sa réponse n'est pas lisible" }
                $sccm = if ($answer -eq 'NotFound') { Tr 'introuvable dans SCCM (avec vos accès)' }
                        elseif ($answer -eq 'NoInventory') { $reason }
                        else { (Tr 'SCCM non vérifié : {0}') -f $reason }
                Show-ActionNotice (Tr 'Caractéristiques') "$($context.Lead) · $sccm"
            }
            catch {
                # Logged, not thrown, so the toast stays.
                $sccm = (Tr 'Erreur inattendue : {0}') -f $_.Exception.Message
                Show-ActionNotice (Tr 'Caractéristiques') "$($context.Lead) · $sccm"
                Write-Host ((Tr '{0} : {1}') -f (Tr 'Caractéristiques'), $_)
            }
        }
    }
    catch {
        # Logged, not thrown: the Dispatcher's handler would put the raw error in the toast's place.
        Exit-SpecsCheck $Computer.HostName
        $notChecked = (Tr 'SCCM non vérifié : {0}') -f (ConvertTo-FrenchError $_.Exception.Message)
        Show-ActionNotice (Tr 'Caractéristiques') "$lead · $notChecked"
        Write-Host ((Tr '{0} : {1}') -f (Tr 'Caractéristiques'), $_)
    }
}

function Get-SpecsCheckWhy($Answer, [string]$Failure) {
    # For the banner over SCCM's inventory, after the computer's name.
    $denied = 'Accès refusé|Access is denied|0x80070005'
    if ($Failure -or -not $Answer) {
        if ($Failure -eq ((Tr 'pas de réponse après {0} secondes (ordinateur éteint ou injoignable ?)') -f 30)) { return Tr "n'a pas répondu à temps" }
        if ($Failure -match $denied) { return Tr 'ne peut pas être lu : accès refusé' }
        return Tr 'ne peut pas être lu'
    }
    switch ($Answer.State) {
        'NoDns' { return Tr "n'est pas dans le DNS" }
        'Offline' { return Tr 'ne répond pas' }
        'Failed' {
            $causes = $Answer.PSObject.Properties['Causes']
            $kinds = @(if ($causes) { Get-ErrorKind $causes.Value })
            $text = @('WinRMError', 'DcomError' | ForEach-Object { $property = $Answer.PSObject.Properties[$_]; if ($property) { "$($property.Value)" } }) -join ' '
            if ($kinds -contains 'AccessDenied' -or (-not $kinds.Count -and $text -match $denied)) { return Tr 'ne peut pas être lu : accès refusé' }
            if ($kinds -contains 'WrongPrincipal') { return Tr 'ne peut pas être lu : son adresse dans le DNS est sans doute périmée' }
        }
    }
    Tr 'ne peut pas être lu'
}

function Get-SpecsCheckWarning([string]$Name, $Answer, [string]$Failure) {
    # Notice: a toast's line. Otherwise Heading, Message, Icon and Details. $null when the computer can be read, or when
    # Repère can offer to turn WinRM on.
    $cannotRead = (Tr 'Impossible de lire {0}') -f $Name
    if ($Failure -or -not $Answer) {
        $timedOut = (Tr 'pas de réponse après {0} secondes (ordinateur éteint ou injoignable ?)') -f 30
        if ($Failure -eq $timedOut) { return @{ Notice = (Tr '✖ {0} : {1}') -f $Name, $timedOut } }
        return @{ Heading = $cannotRead; Message = Tr "La vérification n'a pas abouti."; Icon = 'info'; Details = $(if ($Failure) { $Failure } else { Tr 'Erreur inattendue.' }) }
    }
    switch ($Answer.State) {
        'NoDns' { return @{ Notice = (Tr "✖ {0} : introuvable (son nom n'est pas dans le DNS)") -f $Name } }
        'Offline' {
            if ($Answer.Ping) { return $null }
            return @{ Notice = (Tr '✖ {0} : {1}') -f $Name, (Tr 'hors ligne (pas de réponse au ping, ni à WinRM ni à DCOM)'); Short = (Tr '✖ {0} : {1}') -f $Name, (Tr 'hors ligne') }
        }
        'Failed' {
            $winrm = if ($Answer.WinRMError) { $Answer.WinRMError } else { Tr 'le port 5985 ne répond pas' }
            $details = ((Tr 'WinRM : {0}') -f $winrm) + "`n" + ((Tr 'DCOM : {0}') -f $Answer.DcomError)
            # By the errors' codes, whatever Windows' language; by their text only for an answer without its errors.
            $causes = $Answer.PSObject.Properties['Causes']
            $kinds = @(if ($causes) { Get-ErrorKind $causes.Value })
            $denied = if ($kinds.Count) { $kinds -contains 'AccessDenied' }
                      else { "$($Answer.WinRMError) $($Answer.DcomError)" -match 'Accès refusé|Access is denied|0x80070005' }
            if ($denied) {
                return @{ Heading = $cannotRead; Message = Tr "Accès refusé : il faut être administrateur de l'ordinateur."; Icon = 'lock'; Details = $details }
            }
            # A stale DNS record, not a firewall or the rights.
            if ($kinds -contains 'WrongPrincipal') {
                return @{ Heading = $cannotRead; Message = Tr 'Un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée.'; Icon = 'info'; Details = $details }
            }
            $message = if ($Answer.WinRMError) { Tr 'La connexion a échoué, par WinRM comme par DCOM.' } else { Tr 'WinRM est fermé, et la connexion par DCOM a échoué.' }
            return @{ Heading = $cannotRead; Message = $message; Icon = 'info'; Details = $details }
        }
    }
    $null
}

function Open-SpecsWindow($Computer, $SccmRead, [string]$Why, [string]$Failure, [switch]$FromSccm, [string]$Protocol, [hashtable]$Connection) {
    # The window keeps WinRM on while it's open, when Repère turned it on there. It closes $Connection's session.
    Show-SpecsWindow $Computer $script:win $script:windowIcon $script:fakeADModule -SccmRead $SccmRead -Why $Why -Failure $Failure -FromSccm:$FromSccm -Protocol $Protocol -Connection $Connection
    $lease = $script:WinRMLeases[$Computer.HostName]
    $window = $script:SpecsWindows["$($Computer.Domain)|$($Computer.DistinguishedName)"]
    if (-not $lease -or -not $window) { return }
    if (-not $lease.Holders.Contains($window.Tag)) { $lease.Holders.Add($window.Tag) }
    Update-WinRMLease
}

function Open-RemoteTerminal($Computer) {
    # With the fake AD, closing the dialog stands for closing the terminal.
    $title = Tr 'PowerShell à distance'
    $path = (Get-Process -Id $PID).Path
    # Quoted for PowerShell: one word, whatever it holds.
    $arguments = "-NoExit -Command `"Enter-PSSession -ComputerName '$($Computer.HostName.Replace("'", "''"))'`""
    $lease = $script:WinRMLeases[$Computer.HostName]
    $process = $null
    if ($useFakeAD) { Show-Dialog -Title $title -Message ((Tr "AD fictif : rien n'est lancé.") + "`n`n$path $arguments") }
    else {
        try { $process = Start-Process -FilePath $path -ArgumentList $arguments -PassThru -ErrorAction Stop }
        catch { Show-Dialog -Title $title -Icon 'xcircle' -Tone 'danger' -Message ((Tr 'Impossible de lancer {0} : {1}') -f $path, $_.Exception.Message) }
    }
    if (-not $lease) { return }
    if ($process) { $lease.Holders.Add($process) }
    Update-WinRMLease
}

function Test-WinRMHolderDone($Holder) {
    if ($Holder -is [System.Diagnostics.Process]) { return $Holder.HasExited }
    [bool]$Holder.Closed
}

function Update-WinRMLease {
    foreach ($hostName in @($script:WinRMLeases.Keys)) {
        $lease = $script:WinRMLeases[$hostName]
        foreach ($holder in @($lease.Holders)) { if (Test-WinRMHolderDone $holder) { $null = $lease.Holders.Remove($holder) } }
        if ($lease.Holders.Count) { continue }
        $script:WinRMLeases.Remove($hostName)
        $script:WinRMRestoring[$hostName] = @{ Terminal = $null; Specs = $null }
        $parameters = @{ HostName = $hostName; FakeModule = $script:fakeADModule; RemoteAccessScript = $script:RemoteAccessScript }
        Start-BackgroundAction $script:winrmRestoreScript $parameters 90 {
            param($output, $failure, $lease)
            $name = $lease.Computer.ComputerName
            $waiting = $script:WinRMRestoring[$lease.Computer.HostName]
            $script:WinRMRestoring.Remove($lease.Computer.HostName)
            $line = if (-not $failure) { (Tr '✔ {0} : WinRM remis comme avant') -f $name }
                    elseif ($lease.Until) { (Tr "✖ {0} : WinRM pas encore remis comme avant ({1}). L'ordinateur le fera vers {2}, ou à son prochain démarrage.") -f $name, (Get-RemoteFailureReason $failure), $lease.Until.ToString('HH:mm') }
                    else { (Tr "✖ {0} : WinRM pas encore remis comme avant ({1}). L'ordinateur le fera de lui-même, au plus tard à son prochain démarrage.") -f $name, (Get-RemoteFailureReason $failure) }
            Show-ActionReport @($line) -Title $lease.Title
            if ($waiting -and $waiting.Terminal) { Start-RemotePowerShell $waiting.Terminal }
            if ($waiting -and $waiting.Specs) { Start-SpecsCheck $waiting.Specs }
        } $lease
    }
    if ($script:WinRMLeases.Count) { $script:winrmTimer.Start() } else { $script:winrmTimer.Stop() }
}
$winrmTimer.Add_Tick({ Update-WinRMLease })

# Started on the computer and left to end there.
$winrmExitScript = {
    param([string]$HostName, [string]$FakeModule, [string]$RemoteAccessScript)
    $ErrorActionPreference = 'Stop'
    if ($FakeModule) { Import-Module $FakeModule }
    . ([scriptblock]::Create($RemoteAccessScript))
    Restore-TemporaryWinRM $HostName -NoWait
}.ToString()

function Get-WinRMExitHost {
    # Those where only Repère's own windows use WinRM, or where putting it back was under way. A terminal still open
    # goes on after Repère: the computer then puts WinRM back on its own.
    $hosts = foreach ($hostName in @($script:WinRMLeases.Keys)) {
        $terminals = @($script:WinRMLeases[$hostName].Holders | Where-Object { $_ -is [System.Diagnostics.Process] -and -not $_.HasExited })
        if (-not $terminals.Count) { $hostName }
    }
    @(@($hosts) + @($script:WinRMRestoring.Keys) | Where-Object { $_ } | Select-Object -Unique)
}

function Exit-WinRMLease([int]$Seconds = 5) {
    # All at once, $Seconds at most in all, so that closing doesn't hang on a computer that no longer answers: it puts
    # WinRM back on its own later.
    $script:winrmTimer.Stop()
    $hosts = @(Get-WinRMExitHost)
    if (-not $hosts.Count) { return }
    $started = foreach ($hostName in $hosts) {
        $shell = [powershell]::Create([System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2())
        $null = $shell.AddScript($script:winrmExitScript).AddParameters(@{ HostName = $hostName; FakeModule = $script:fakeADModule; RemoteAccessScript = $script:RemoteAccessScript })
        $shell.BeginInvoke()
    }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($handle in @($started)) { $null = $handle.AsyncWaitHandle.WaitOne([int][Math]::Max(0, $Seconds * 1000 - $watch.ElapsedMilliseconds)) }
}

function Invoke-ComputerWrite([string]$Action, $Computers, $Value, [string]$Server) {
    # On a search runspace, one computer at a time. $Server: the DC a Propriétés reads from, so the window read again
    # shows the change; when it doesn't answer, any DC of the domain. Each result also goes in the progress, for when
    # the DC stops answering before the end.
    $index = 0
    @{ Results = @(foreach ($computer in $Computers) {
        # Kept from the first DC to the one tried after it.
        $gone = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $change = {
            param([string]$At)
            switch ($Action) {
                'Enable' { $null = Enable-ADAccount -Server $At -Identity $computer.DistinguishedName -ErrorAction Stop; 0 }
                'Disable' { $null = Disable-ADAccount -Server $At -Identity $computer.DistinguishedName -ErrorAction Stop; 0 }
                'Description' {
                    if ($Value) { $null = Set-ADComputer -Server $At -Identity $computer.DistinguishedName -Description $Value -ErrorAction Stop }
                    else { $null = Set-ADComputer -Server $At -Identity $computer.DistinguishedName -Clear Description -ErrorAction Stop }
                    0
                }
                'Move' {
                    # The protection forbids moves too: reported, never removed.
                    $object = Get-ADObject -Server $At -Identity $computer.DistinguishedName -Properties ProtectedFromAccidentalDeletion -ErrorAction Stop
                    if ($object.ProtectedFromAccidentalDeletion) { throw (Tr 'protégé contre la suppression accidentelle, non déplacé') }
                    $null = Move-ADObject -Server $At -Identity $computer.DistinguishedName -TargetPath $Value -ErrorAction Stop
                    0
                }
                'Remove' { Remove-ComputerFromAD $computer.DistinguishedName $At $gone }
            }
        }
        $result = try {
            $at = if ($Server) { $Server } else { $computer.Domain }
            $children = try { & $change $at }
                        catch {
                            if ($at -eq $computer.Domain -or -not (Test-ServerDown $_)) { throw }
                            & $change $computer.Domain
                        }
            @{ Problem = $null; Children = [int]$children }
        }
        catch {
            # The objects removed stay removed: the report must not read as if nothing changed.
            $format = if ($gone.Count -eq 1) { Tr '{0} (1 objet enfant déjà supprimé)' } elseif ($gone.Count) { Tr '{0} ({1} objets enfants déjà supprimés)' } else { '{0}' }
            @{ Problem = $format -f $_.Exception.Message, $gone.Count; Children = 0 }
        }
        Add-WriteProgress $index $result
        $index++
        $result
    }) }
}

function Start-ComputerWrite([string]$Action, $Computers, $Value, [string]$Title, [scriptblock]$Done, [string[]]$Lines, [string[]]$Outcome, [hashtable]$Detail) {
    # A computer already being changed so is left out, and said (Get-WriteBusyLine). A search that ends waits before replacing the rows being changed.
    # & $Done $computer $result $Value updates each row that went well and gives its line of the report. $Detail: the
    # Propriétés it was made from.
    $busy = @($Computers | Where-Object { Test-ADWriteBusy (Get-UserWriteKey $Action $_) })
    $said = @($Lines | Where-Object { $_ }) + @($busy | ForEach-Object { Get-WriteBusyLine $_.ComputerName })
    $write = @{ Computers = @($Computers | Where-Object { $busy -notcontains $_ }); Value = $Value; Title = $Title; Done = $Done; Lines = $said; Outcome = $Outcome; Detail = $Detail }
    # None to change: only $Lines to report.
    if (-not $write.Computers.Count) { Complete-ComputerWrite $write $null; return }
    $command = 'Invoke-ComputerWrite'
    $arguments = @($Action, @(ConvertTo-ReadComputer $write.Computers), $Value, $null)
    $functions = @($command, 'Remove-ComputerFromAD', 'Test-GroupRefusal', 'Test-SelfAccount', 'Get-DomainOfDN')
    if ($Detail) {
        # On the DC its Propriétés reads from. The pointer that waits stays the main window's.
        Set-DetailChanged $Detail['Window']
        $arguments = @($write.Computers[0].Domain, 3, $command, $arguments)
        $command = 'Invoke-OnUserServer'
    }
    $script:search.Dialogs++
    try {
        $null = Start-ADWrite -Keys @($write.Computers | ForEach-Object { Get-UserWriteKey $Action $_ }) -Command $command -Arguments $arguments -Functions $functions `
            -Count $write.Computers.Count -Variables @{ ComputerNotLeaf = $script:ComputerNotLeaf; Self = $script:Self } -Context $write -OnDone {
            param($write, $outcome)
            $script:search.Dialogs--
            Complete-ComputerWrite $write $outcome
        }
    }
    catch {
        $script:search.Dialogs--
        throw
    }
}

function Complete-ComputerWrite($Write, $Outcome) {
    $report = @(if ($Write.Lines) { $Write.Lines }) + @(for ($i = 0; $i -lt $Write.Computers.Count; $i++) {
        $computer = $Write.Computers[$i]
        $answer = Get-WriteAnswer $Outcome $i
        if ($answer.Problem -or $answer.Unsure) { Get-WriteLine $computer.ComputerName $answer $Outcome.Timeout }
        else { & $Write.Done $computer $answer.Value $Write.Value }
    })
    Update-ChangedRow
    if ($Write.Detail) { Complete-ComputerDetailChange $Write.Detail $report $Write.Title $Write.Outcome }
    else { Show-ActionReport $report $Write.Title -Outcome $Write.Outcome }
}

function Set-ComputerEnabled($Computers, [bool]$Enabled, [hashtable]$Detail) {
    Start-ComputerWrite $(if ($Enabled) { 'Enable' } else { 'Disable' }) $Computers $Enabled $(if ($Enabled) { Tr 'Activer' } else { Tr 'Désactiver' }) {
        param($computer, $result, $value)
        Set-RowState $computer $value
        "✔ $($computer.ComputerName)"
    } -Outcome $(if ($Enabled) { (Tr 'Activé'), (Tr 'Activés') } else { (Tr 'Désactivé'), (Tr 'Désactivés') }) -Detail $Detail
}

function Request-ComputerEnable($Computers) {
    # One computer at once; several after a confirmation, since some may be disabled on purpose.
    $selected = @($Computers | Where-Object { -not $_.IsOn })
    if (-not $selected.Count) { return }
    if ($selected.Count -eq 1) { Set-ComputerEnabled $selected $true; return }
    $typed = if ($selected.Count -gt $script:TypeToConfirmAbove) { [string]$selected.Count }
    Show-Dialog -Title (Tr 'Activer') -Heading ((Tr 'Activer {0} ordinateurs ?') -f $selected.Count) -Names @($selected | ForEach-Object { $_.ComputerName }) -Icon 'checkcircle' `
        -OkText (Tr 'Activer') -CancelIsDefault -TypeToConfirm $typed -State @{ Selected = $selected } -OnOk {
        param($state)
        Set-ComputerEnabled $state.Selected $true
    }
}

function Request-ComputerDisable($Computers, [hashtable]$Detail) {
    # Annuler is the default: reversible, but it cuts the computer off the domain.
    $owner = if ($Detail) { $Detail.Window }
    Start-ComputerGuard (Tr 'Désactiver') 'ban' @($Computers | Where-Object { $_.IsOn }) -Owner $owner -Context $Detail {
        param($selected, $skipped, $contents, $detail)
        $names = @($selected | ForEach-Object { $_.ComputerName })
        $heading = if ($names.Count -eq 1) { (Tr 'Désactiver {0} ?') -f $names[0] } else { (Tr 'Désactiver {0} ordinateurs ?') -f $names.Count }
        $message = (Tr "Un ordinateur désactivé ne peut plus s'authentifier au domaine : les utilisateurs du domaine ne peuvent plus s'y connecter. On peut le réactiver ensuite (Activer).") + (Get-ComputerGuardNote $skipped)
        $typed = if ($names.Count -gt $script:TypeToConfirmAbove) { [string]$names.Count }
        Show-Dialog -Title (Tr 'Désactiver') -Heading $heading -Names $(if ($names.Count -gt 1) { $names }) -Message $message -Icon 'ban' -Tone 'danger' -OkText (Tr 'Désactiver') -CancelIsDefault -TypeToConfirm $typed `
            -Owner $(if ($detail) { $detail.Window }) -State @{ Selected = $selected; Detail = $detail } -OnOk {
            param($state)
            Set-ComputerEnabled $state.Selected $false $state.Detail
        }
    }
}

function Request-ComputerMove($Computers, [hashtable]$Detail) {
    # AD only moves a computer within its own domain. A domain controller moved out of Domain Controllers would lose its
    # policy.
    $owner = if ($Detail) { $Detail.Window }
    Start-ComputerGuard (Tr 'Déplacer') 'move' $Computers -Owner $owner -Context $Detail {
        param($selected, $skipped, $contents, $detail)
        $domains = @($selected | ForEach-Object { $_.Domain } | Select-Object -Unique)
        if ($domains.Count -gt 1) {
            Show-Dialog -Title (Tr 'Déplacer') -Icon 'move' -Tone 'warn' -Message ((Tr 'Les ordinateurs sélectionnés sont dans {0} domaines ({1}). Un ordinateur ne se déplace que dans son domaine : déplacez-les un domaine à la fois.') -f $domains.Count, ($domains -join ', '))
            return
        }
        Show-MoveDialog $selected $skipped $detail
    }
}

function Show-ComputerDescriptionDialog($Computers, [hashtable]$Detail) {
    $names = @($Computers | ForEach-Object { $_.ComputerName })
    if ($names.Count -eq 1) {
        $heading = (Tr 'Description de {0}') -f $names[0]
        $message = ''
        $text = $Computers[0].Description
        $readAs = (Tr 'Description de {0} :') -f $names[0]
    }
    else {
        $heading = (Tr 'Description de {0} ordinateurs') -f $names.Count
        $message = Tr 'Leur description sera remplacée par celle-ci. Vide pour l''effacer.'
        $text = ''
        $readAs = ((Tr 'La description de ces {0} ordinateurs sera remplacée :') -f $names.Count) + "`n" + (Format-ComputerList $names)
    }
    Show-Dialog -Title (Tr 'Modifier la description') -Heading $heading -Names $(if ($names.Count -gt 1) { $names }) -Message $message -MessageName $readAs -Icon 'pencil' -WithTextBox -Text $text -OkText (Tr 'Enregistrer') `
        -Owner $(if ($Detail) { $Detail.Window }) -State @{ Selected = $Computers; Detail = $Detail } -OnOk {
        param($state)
        $description = "$($state.TextBox.Text)".Trim()
        Start-ComputerWrite 'Description' $state.Selected $description (Tr 'Modifier la description') {
            param($computer, $result, $value)
            Set-RowDescription $computer $value
            "✔ $($computer.ComputerName)"
        } -Outcome (Tr 'Description modifiée'), (Tr 'Descriptions modifiées') -Detail $state.Detail
    }
}

$moveDialogXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Déplacer vers…" Width="540" Height="580" MinWidth="440" MinHeight="420" WindowStartupLocation="CenterOwner" ShowInTaskbar="False"
        Background="{DynamicResource R.Bg}" Foreground="{DynamicResource R.Text}">
  <Grid Margin="20,6,20,18">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <!-- The heading reads as the whole message for UI Automation. -->
    <Grid>
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border Width="36" Height="36" CornerRadius="8" VerticalAlignment="Top" Margin="0,0,14,0" Background="{DynamicResource R.Selection}" TextElement.Foreground="{DynamicResource R.AccentText}">
        <Grid HorizontalAlignment="Center" VerticalAlignment="Center">{{icon:move:18}}</Grid>
      </Border>
      <StackPanel Grid.Column="1">
        <TextBlock x:Name="move_message" FontSize="15" FontWeight="{DynamicResource R.FontWeightStrong}" TextWrapping="Wrap"/>
        <TextBlock x:Name="move_from" Style="{StaticResource Txt.Muted}" Margin="0,4,0,0" TextWrapping="Wrap"/>
        <WrapPanel x:Name="move_names" Margin="0,10,0,0" Visibility="Collapsed"/>
        <ComboBox x:Name="move_domain" MinWidth="200" Margin="0,10,0,0" HorizontalAlignment="Left" ItemContainerStyle="{StaticResource Combo.Item}"
                  AutomationProperties.Name="Domaine" Visibility="Collapsed"/>
      </StackPanel>
    </Grid>
    <Border Grid.Row="1" Style="{StaticResource Field}" Height="34" Margin="0,14,0,8">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <Border Margin="11,0,2,0" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:filter:14}}</Border>
        <TextBox x:Name="move_filter" Grid.Column="1" Style="{StaticResource Text.Bare}" Tag="Filtrer les OU" AutomationProperties.Name="Filtrer les OU"/>
      </Grid>
    </Border>
    <Border Grid.Row="2" Style="{StaticResource Card}" Padding="4">
      <Grid>
        <TreeView x:Name="move_tree" Background="Transparent" BorderThickness="0"/>
        <TextBlock x:Name="move_status" Style="{StaticResource Txt.Muted}" HorizontalAlignment="Center" VerticalAlignment="Center"
                   TextWrapping="Wrap" TextAlignment="Center" Margin="16" Text="Chargement des OU…"/>
      </Grid>
    </Border>
    <!-- Reads as « Destination : domain/OU » for UI Automation. -->
    <Border x:Name="move_target_box" Grid.Row="3" Margin="0,10,0,0" Padding="12,9" CornerRadius="8" BorderThickness="1"
            Background="{DynamicResource R.Surface}" BorderBrush="{DynamicResource R.Border}">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <Border x:Name="move_target_icon" Margin="0,0,10,0" VerticalAlignment="Center" TextElement.Foreground="{DynamicResource R.Muted}">{{icon:folder}}</Border>
        <TextBlock x:Name="move_target" Grid.Column="1" Style="{StaticResource Txt.Muted}" VerticalAlignment="Center" TextWrapping="Wrap" Text="Choisissez l'OU de destination."/>
      </Grid>
    </Border>
    <Grid x:Name="move_note" Grid.Row="4" Margin="2,10,0,0" TextElement.Foreground="{DynamicResource R.Faint}">
      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border Margin="0,1,8,0" VerticalAlignment="Top">{{icon:info:14}}</Border>
      <TextBlock Grid.Column="1" FontSize="12" TextWrapping="Wrap" Text="Les stratégies de groupe appliquées à un ordinateur changent avec son OU."/>
    </Grid>
    <StackPanel Grid.Row="5" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
      <Button x:Name="move_ok" Style="{StaticResource Btn.Primary}" Content="Déplacer" MinWidth="100" IsDefault="True" IsEnabled="False"/>
      <Button x:Name="move_cancel" Content="Annuler" MinWidth="90" Margin="8,0,0,0" IsCancel="True"/>
    </StackPanel>
  </Grid>
</Window>
'@

# CurrentDN: the computers' OU when they share one. OuLoad: the read under way. OuKey: which read the tree shows. Pick:
# the dialog as Chercher dans une OU (Show-OuPicker), with no computers and every OU.
$move = @{ Current = $null }

function Set-MoveTarget($Dialog, [string]$Text, [string]$ReadAs, [bool]$Chosen) {
    $box = $Dialog.FindName('move_target')
    $box.Text = $Text
    [System.Windows.Automation.AutomationProperties]::SetName($box, $ReadAs)
    $strip = $Dialog.FindName('move_target_box')
    $strip.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $(if ($Chosen) { 'R.Selection' } else { 'R.Surface' }))
    $strip.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, $(if ($Chosen) { 'R.Selection' } else { 'R.Border' }))
    $box.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $(if ($Chosen) { 'R.Text' } else { 'R.Muted' }))
    if ($Chosen) { $box.SetResourceReference([System.Windows.Controls.TextBlock]::FontWeightProperty, 'R.FontWeightStrong') }
    else { $box.SetResourceReference([System.Windows.Controls.TextBlock]::FontWeightProperty, 'R.FontWeight') }
    $Dialog.FindName('move_target_icon').SetResourceReference([System.Windows.Documents.TextElement]::ForegroundProperty, $(if ($Chosen) { 'R.AccentText' } else { 'R.Muted' }))
}

function Get-ParentDN([string]$DistinguishedName) {
    # A comma escaped in a name is kept.
    $parts = $DistinguishedName -split '(?<!\\),', 2
    if ($parts.Count -gt 1) { $parts[1] } else { '' }
}

function Test-UnderDN([string]$DistinguishedName, [string]$Root) {
    $DistinguishedName -eq $Root -or $DistinguishedName.EndsWith(",$Root", [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-MoveTarget([string]$Domain, [switch]$All) {
    # Never Domain Controllers. With -MoveRoots, only those roots and what's under them, unless -All (Paramètres). Roots
    # are matched by the DN's domain, as the DN of an OU of a child domain ends like its parent's.
    $info = $script:ouCache[$Domain]
    $hidden = "OU=Domain Controllers,$($info.DomainDN)"
    $domainName = Get-DomainOfDN $info.DomainDN
    $roots = @(if (-not $All) { foreach ($root in $script:moveRootList) { if ((Get-DomainOfDN $root) -eq $domainName) { $root } } })
    $targets = [System.Collections.Generic.List[object]]::new()
    foreach ($ou in $info.OUs) { $targets.Add([pscustomobject]@{ Name = [string]$ou.Name; DN = [string]$ou.DistinguishedName }) }
    if ($info.Computers -and -not ($targets | Where-Object DN -eq $info.Computers)) {
        $targets.Add([pscustomobject]@{ Name = (($info.Computers -split '(?<!\\),')[0] -replace '^\w+=', ''); DN = $info.Computers })
    }
    foreach ($target in $targets) {
        if (Test-UnderDN $target.DN $hidden) { continue }
        if ($roots.Count -and -not @(foreach ($root in $roots) { if (Test-UnderDN $target.DN $root) { $root } }).Count) { continue }
        $target
    }
}

function Update-OuTree {
    # Built again with OUs read since, it keeps the OUs opened, the one chosen and the filter.
    $state = $script:move.Current
    $shown = [bool]$state.OuKey
    $opened = @(Get-OuOpened $state.Items)
    $chosen = $state.Target
    $targets = @(Get-MoveTarget $state.Domain -All:$state.Pick)
    $items = @{}
    foreach ($target in $targets) {
        $item = [System.Windows.Controls.TreeViewItem]::new()
        $item.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, 'Tree.Item')
        $item.Header = if ($target.DN -eq $state.CurrentDN) { (Tr '{0} (actuel)') -f $target.Name } else { $target.Name }
        $item.Tag = $target.DN
        # Set on each item: the current OU's bold would otherwise pass to the OUs under it.
        $item.SetResourceReference([System.Windows.Controls.Control]::FontWeightProperty, $(if ($target.DN -eq $state.CurrentDN) { 'R.FontWeightStrong' } else { 'R.FontWeight' }))
        [System.Windows.Automation.AutomationProperties]::SetName($item, $item.Header)
        $items[$target.DN] = $item
    }
    $state.Tree.Items.Clear()
    foreach ($target in ($targets | Sort-Object Name)) {
        $parent = $items[(Get-ParentDN $target.DN)]
        if ($parent) { $parent.Items.Add($items[$target.DN]) | Out-Null } else { $state.Tree.Items.Add($items[$target.DN]) | Out-Null }
    }
    $state.Items = $items
    $state.OuKey = $script:ouCache[$state.Domain].Key
    foreach ($dn in $opened) { if ($items[$dn]) { $items[$dn].IsExpanded = $true } }
    # Computers from several OUs have no current OU, and a $null key fails.
    $current = if ($state.CurrentDN) { $items[$state.CurrentDN] }
    if ($current) {
        for ($parent = $current.Parent; $parent -is [System.Windows.Controls.TreeViewItem]; $parent = $parent.Parent) { $parent.IsExpanded = $true }
        # Scrolled to once: a tree built again stays where the user scrolled it.
        if (-not $shown) { $null = $state.Dialog.Dispatcher.BeginInvoke([Action]{ $script:move.Current.Items[$script:move.Current.CurrentDN].BringIntoView() }, [System.Windows.Threading.DispatcherPriority]::Loaded) }
    }
    if ($chosen -and $items[$chosen]) { $items[$chosen].IsSelected = $true }
    $null = Set-OuFilter $state.Tree.Items "$($state.Dialog.FindName('move_filter').Text)".Trim()
    $state.Status.Visibility = if ($targets.Count) { 'Collapsed' } else { 'Visible' }
    if (-not $targets.Count) { $state.Status.Text = Tr 'Aucune OU à proposer dans ce domaine.' }
}

function Start-MoveOuLoad($State) {
    # Read again even when the tree already shows the last read, so that an OU made since appears.
    Start-OuLoad $State $State.Domain {
        param($state, $domain, $problem, $changed)
        if (-not [object]::ReferenceEquals($script:move.Current, $state)) { return }
        if ($problem) {
            # The OUs of the last read stay: a move to one deleted since is refused by AD.
            if (-not $state.OuKey) { $state.Status.Text = (Tr 'OU non lues : {0}') -f $problem }
            return
        }
        if ($changed) { Update-OuTree }
    }
}

function Show-MoveDialog($Computers, [string[]]$Skipped, [hashtable]$Detail) {
    # $Skipped: those the guard leaves alone, said under the heading.
    $dialog = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:moveDialogXaml))
    $dialog.Owner = if ($Detail) { $Detail.Window } else { $script:win }
    $dialog.Icon = $script:windowIcon
    Set-WindowChrome $dialog
    $currentOUs = @($Computers | ForEach-Object { Get-ParentDN $_.DistinguishedName } | Select-Object -Unique)
    $state = @{
        Dialog = $dialog; Tree = $dialog.FindName('move_tree'); Status = $dialog.FindName('move_status')
        Computers = $Computers; Domain = $Computers[0].Domain; Items = @{}; Target = $null; OuLoad = $null; OuKey = $null; Pick = $false
        CurrentDN = if ($currentOUs.Count -eq 1) { $currentOUs[0] } else { $null }
    }
    $script:move.Current = $state
    $heading = $dialog.FindName('move_message')
    if ($Computers.Count -eq 1) {
        $heading.Text = (Tr 'Déplacer {0}') -f $Computers[0].ComputerName
        $dialog.FindName('move_from').Text = (Tr "Depuis {0} · {1}. Choisissez l'OU de destination.") -f $Computers[0].OUPath, $state.Domain
        $readAs = (Tr 'Déplacer {0} ({1}) vers :') -f $Computers[0].ComputerName, $Computers[0].ShortPath
    }
    else {
        $heading.Text = (Tr 'Déplacer {0} ordinateurs') -f $Computers.Count
        $dialog.FindName('move_from').Text = (Tr "De {0}. Choisissez l'OU de destination.") -f $state.Domain
        $readAs = ((Tr 'Déplacer ces {0} ordinateurs de {1} vers :') -f $Computers.Count, $state.Domain) + "`n" +
            (Format-ComputerList @($Computers | ForEach-Object { "$($_.ComputerName)   $($_.ShortPath)" }))
        $names = $dialog.FindName('move_names')
        foreach ($computer in @($Computers | Select-Object -First 15)) {
            $chip = [System.Windows.Markup.XamlReader]::Parse("<Border xmlns=`"http://schemas.microsoft.com/winfx/2006/xaml/presentation`" Style=`"{StaticResource Pill.Key}`" Margin=`"0,0,6,6`"><TextBlock Text=`"$(ConvertTo-XamlValue $computer.ComputerName)`"/></Border>")
            $chip.ToolTip = $computer.OUPath
            $null = $names.Children.Add($chip)
        }
        $names.Visibility = 'Visible'
    }
    if ($Skipped.Count) {
        $from = $dialog.FindName('move_from')
        $from.Text += (Get-ComputerGuardNote $Skipped) -replace '^\s+', ' '
        $readAs += (Get-ComputerGuardNote $Skipped)
    }
    [System.Windows.Automation.AutomationProperties]::SetName($heading, $readAs)

    Initialize-OuDialog $state
    # A search that ends waits before replacing the rows it acts on.
    $script:search.Dialogs++
    try { $confirmed = $dialog.ShowDialog() }
    finally {
        $script:search.Dialogs--
        Stop-OuLoad $state
        $script:move.Current = $null
    }
    if ($confirmed -and $state.Target) { Move-Computer $Computers $state.Target $Detail }
}

function Show-OuPicker([string]$Domain, [string]$CurrentDN) {
    # The Recherche avancée's Choisir…. Returns the OU chosen (DN, Domain), or nothing.
    $dialog = [System.Windows.Markup.XamlReader]::Parse((Expand-Icon $script:moveDialogXaml))
    $dialog.Owner = $script:win
    $dialog.Icon = $script:windowIcon
    $dialog.Title = Tr 'Chercher dans une OU'
    Set-WindowChrome $dialog
    $state = @{
        Dialog = $dialog; Tree = $dialog.FindName('move_tree'); Status = $dialog.FindName('move_status')
        Computers = @(); Domain = $Domain; Items = @{}; Target = $null; OuLoad = $null; OuKey = $null; Pick = $true; CurrentDN = $CurrentDN
    }
    $script:move.Current = $state
    $heading = $dialog.FindName('move_message')
    $heading.Text = Tr 'Chercher dans une OU'
    $dialog.FindName('move_from').Text = Tr "Choisissez l'OU : la recherche y prend aussi les OU qu'elle contient."
    $dialog.FindName('move_note').Visibility = 'Collapsed'
    $ok = $dialog.FindName('move_ok')
    $ok.Content = Tr 'Choisir'
    $choose = Tr "Choisissez l'OU où chercher."
    Set-MoveTarget $dialog $choose $choose $false
    if ($script:showDomains) {
        $domains = $dialog.FindName('move_domain')
        foreach ($name in $script:domainList) { $null = $domains.Items.Add($name) }
        $domains.SelectedItem = $Domain
        $domains.Visibility = 'Visible'
        $domains.Add_SelectionChanged({
            $state = $script:move.Current
            $state.Domain = [string]$state.Dialog.FindName('move_domain').SelectedItem
            $state.CurrentDN = $null
            Stop-OuLoad $state
            $state.Tree.Items.Clear()
            $state.Items = @{}
            $state.OuKey = $null
            $state.Status.Text = Tr 'Chargement des OU…'
            $state.Status.Visibility = 'Visible'
            if ($script:ouCache.ContainsKey($state.Domain)) { Update-OuTree }
            Start-MoveOuLoad $state
        })
    }
    Initialize-OuDialog $state
    try { $confirmed = $dialog.ShowDialog() }
    finally {
        Stop-OuLoad $state
        $script:move.Current = $null
    }
    if ($confirmed -and $state.Target) { @{ DN = $state.Target; Domain = $state.Domain } }
}

function Initialize-OuDialog($State) {
    $State.Tree.Add_SelectedItemChanged({
        $state = $script:move.Current
        $item = $state.Tree.SelectedItem
        $state.Target = if ($item) { [string]$item.Tag }
        $ok = $state.Dialog.FindName('move_ok')
        if ($state.Pick) {
            $ok.IsEnabled = [bool]$state.Target
            if (-not $state.Target) {
                $choose = Tr "Choisissez l'OU où chercher."
                Set-MoveTarget $state.Dialog $choose $choose $false
                return
            }
            $where = Tr 'Chercher dans : {0}'
            Set-MoveTarget $state.Dialog ($where -f (Get-OUPath "CN=x,$($state.Target)")) ($where -f (Get-ShortPath "CN=x,$($state.Target)")) $true
            return
        }
        if (-not $state.Target) {
            $choose = Tr "Choisissez l'OU de destination."
            Set-MoveTarget $state.Dialog $choose $choose $false
            $ok.IsEnabled = $false
            return
        }
        $already = @($state.Computers | Where-Object { (Get-ParentDN $_.DistinguishedName) -eq $state.Target }).Count
        $note = if ($already -eq $state.Computers.Count) { ' ' + (Tr '(ils y sont déjà)') } elseif ($already) { ' ' + ((Tr '({0} y sont déjà)') -f $already) }
        $destination = Tr 'Destination : {0}'
        Set-MoveTarget $state.Dialog (($destination -f (Get-OUPath "CN=x,$($state.Target)")) + $note) (($destination -f (Get-ShortPath "CN=x,$($state.Target)")) + $note) $true
        $ok.IsEnabled = $already -lt $state.Computers.Count
    })
    Register-OuFilter $State.Dialog.FindName('move_filter') {
        # Its pause may come once the dialog has closed.
        $state = $script:move.Current
        if ($state) { $null = Set-OuFilter $state.Tree.Items "$($state.Dialog.FindName('move_filter').Text)".Trim() }
    }
    $State.Dialog.FindName('move_ok').Add_Click({
        # Text typed just before may hide the OU chosen, which is then no longer chosen.
        $state = $script:move.Current
        Sync-OuFilter $state.Dialog.FindName('move_filter')
        if ($state.Target) { $state.Dialog.DialogResult = $true }
    })

    if ($script:ouCache.ContainsKey($State.Domain)) { Update-OuTree }
    Start-MoveOuLoad $State
}

function Set-RowLocation($Row, [string]$DistinguishedName) {
    Save-RowChange $Row.DistinguishedName 'DistinguishedName' $DistinguishedName
    $Row.DistinguishedName = $DistinguishedName
    $Row.ShortPath = Get-ShortPath $DistinguishedName
    $Row.OUPath = Get-OUPath $DistinguishedName
    Update-RowText $Row
}

function Move-Computer($Computers, [string]$Target, [hashtable]$Detail) {
    $there = @($Computers | Where-Object { (Get-ParentDN $_.DistinguishedName) -eq $Target } | ForEach-Object { (Tr '✔ {0} (déjà dans cette OU)') -f $_.ComputerName })
    $moving = @($Computers | Where-Object { (Get-ParentDN $_.DistinguishedName) -ne $Target })
    # All already there: the notice keeps the action's name.
    Start-ComputerWrite 'Move' $moving $Target (Tr 'Déplacer') {
        param($computer, $result, $value)
        $from = $computer.ShortPath
        Set-RowLocation $computer "$(($computer.DistinguishedName -split '(?<!\\),', 2)[0]),$value"
        (Tr '✔ {0} : {1} → {2}') -f $computer.ComputerName, $from, $computer.ShortPath
    } $there -Outcome $(if ($moving.Count) { (Tr 'Déplacé'), (Tr 'Déplacés') }) -Detail $Detail
}

$actions = @{}

$actions.Ping = {
    $selected = Get-SelectedComputer
    if (-not $selected.Count) { return }
    Start-OnlineCheck $selected
}

$actions.Specs = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-SpecsCheck $selected[0]
}

$actions.Rdp = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-RemoteTool (Tr 'Bureau à distance') 'mstsc.exe' "/v:$($selected[0].HostName)" $selected[0]
}

$actions.Shadow = {
    # One computer at a time.
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-ShadowSession $selected[0] $fakeADModule
}

$actions.Sessions = {
    $selected = Get-SelectedComputer
    if (-not $selected.Count) { return }
    Show-ConnectedUser $selected $fakeADModule
}

$actions.CompMgmt = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-RemoteTool (Tr "Gestion de l'ordinateur") 'compmgmt.msc' "/computer=$($selected[0].HostName)" $selected[0]
}

$actions.Pwsh = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-RemotePowerShell $selected[0]
}

$actions.Services = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-RemoteTool 'Services' 'services.msc' "/computer=$($selected[0].HostName)" $selected[0]
}

$actions.Events = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-RemoteTool (Tr "Observateur d'événements") 'eventvwr.exe' $selected[0].HostName $selected[0]
}

$actions.Gpupdate = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-PolicyUpdate $selected[0]
}

$actions.Restart = {
    # One at a time: restarting a whole selection by mistake would be costly.
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Invoke-ComputerRestart $selected[0] $win $windowIcon
}

$actions.RestartCancel = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Stop-ComputerRestart $selected[0]
}

$actions.CShare = {
    # Without admin rights on the computer, Explorer shows its own error.
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Start-RemoteTool (Tr 'Ouvrir C$') 'explorer.exe' "\\$($selected[0].HostName)\c$" $selected[0]
}

$actions.Enable = {
    $selected = Get-SelectedComputer
    Request-ComputerEnable $selected
}

$actions.Disable = {
    # Stored first: @() around the call would make the whole selection one item, which the guard wouldn't know.
    $selected = Get-SelectedComputer
    Request-ComputerDisable $selected
}

$actions.BitLocker = {
    $selected = Get-SelectedComputer
    if (-not $selected.Count) { return }
    Show-BitLockerDialog $selected $win $windowIcon
}

$actions.Laps = {
    # Only shown: nothing is saved or written to AD.
    $selected = Get-SelectedComputer
    if (-not $selected.Count) { return }
    Show-LapsDialog $selected $win $windowIcon
}

$actions.EditDescription = {
    $selected = Get-SelectedComputer
    if (-not $selected.Count) { return }
    Show-ComputerDescriptionDialog @($selected)
}

$actions.Properties = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Show-ComputerDetail $selected[0] $win $windowIcon
}

$actions.Remove = {
    # The recovery passwords aren't read unless Copier les clés is clicked: a confirmation cancelled has read none.
    Start-ComputerGuard (Tr "Supprimer de l'AD") 'trash' (Get-SelectedComputer) -WithContents {
        param($selected, $skipped, $contents)
        if (-not $contents) {
            Show-ActionReport @($selected | ForEach-Object { (Tr '✖ {0} : {1}') -f $_.ComputerName, (Tr 'AD n''a rien renvoyé') }) (Tr "Supprimer de l'AD")
            return
        }
        $names = @($selected | ForEach-Object { $_.ComputerName })
        $heading = if ($names.Count -eq 1) { (Tr "Supprimer {0} de l'AD ?") -f $names[0] } else { (Tr "Supprimer {0} ordinateurs de l'AD ?") -f $names.Count }
        # Deleted one by one before it, its keys aren't restored with it.
        $keysNote = if ($contents.Keys) { ' ' + (Tr "Les clés BitLocker ne reviennent pas avec l'ordinateur.") }
        $message = (Tr "Les objets qu'un ordinateur contient (ex. : informations de récupération BitLocker) sont supprimés d'abord, puis l'ordinateur.") + "`n`n" + (Get-UserRecoveryText $contents.Recoveries -Computer) + $keysNote + (Get-ComputerGuardNote $skipped)
        $label = if ($contents.Others) { Tr 'Supprimé avec eux : clés BitLocker (à copier avant au besoin) et autres objets' } else { Tr 'Clés BitLocker supprimées avec lui (à copier avant au besoin)' }
        $typed = if ($selected.Count -gt $script:TypeToConfirmAbove) { [string]$selected.Count }
        $copyRow = if ($contents.Keys) {
            New-BitLockerCopyRow $label -Context $selected -OnCopy { param($button, $computers) Start-ComputerKeyCopy $button $computers }
        }
        Show-Dialog -Title (Tr "Supprimer de l'AD") -Heading $heading -Names $(if ($names.Count -gt 1) { $names }) -Message $message -Icon 'trash' -Tone 'danger' `
            -Content $copyRow -Details $contents.Text -DetailsLabel $(if (-not $copyRow) { $label }) -OkText (Tr 'Supprimer') -CancelIsDefault -TypeToConfirm $typed -State @{ Selected = $selected } -OnOk {
            param($state)
            Start-ComputerWrite 'Remove' $state.Selected $null (Tr "Supprimer de l'AD") {
                param($computer, $result)
                $script:results.Rows.Remove($computer) | Out-Null
                Save-RowChange $computer.DistinguishedName 'Removed' $true
                if ($result.Children -eq 1) { (Tr '✔ {0} (avec 1 objet enfant)') -f $computer.ComputerName }
                elseif ($result.Children -gt 1) { (Tr '✔ {0} (avec {1} objets enfants)') -f $computer.ComputerName, $result.Children }
                else { "✔ $($computer.ComputerName)" }
            } -Outcome (Tr 'Supprimé de l''AD'), (Tr 'Supprimés de l''AD')
        }
    }
}

$actions.Groups = {
    $selected = Get-SelectedComputer
    if ($selected.Count -ne 1) { return }
    Show-GroupsDialog $selected[0] $win $windowIcon
}

# Only in the right-click menu: the action bar has no room for them at the window's narrowest.
$actions.GroupsAdd = { Show-SelectionGroupAdd @(ConvertTo-GroupMember (Get-SelectedComputer) 'Computer') }
$actions.GroupsRemove = { Show-SelectionGroupRemove @(ConvertTo-GroupMember (Get-SelectedComputer) 'Computer') }

$actions.Move = {
    # Stored first, as for Désactiver.
    $selected = Get-SelectedComputer
    Request-ComputerMove $selected
}

$actions.NextName = {
    # With none or several selected, on the last format used. A row's domain can be a DC's name: the page's is then
    # used.
    $selected = Get-SelectedComputer
    $name = ''
    $domain = [string]$comboBoxDomain.SelectedItem
    if ($selected.Count -eq 1) {
        $name = [string]$selected[0].ComputerName
        if (@($script:domainList) -contains $selected[0].Domain) { $domain = [string]$selected[0].Domain }
    }
    Show-NextNameDialog $win $windowIcon -Name $name -PageDomain $domain
}

$actions.Copy = {
    $names = @(Get-SelectedComputer | ForEach-Object { $_.ComputerName })
    if (-not $names.Count) { return }
    if (-not (Set-ClipboardText ($names -join [Environment]::NewLine))) { $selectionText.Text = Tr 'Copie impossible'; return }
    $selectionText.Text = if ($names.Count -eq 1) { (Tr '{0} copié') -f $names[0] } else { (Tr '{0} noms copiés') -f $names.Count }
}

$actions.CopyOneLine = {
    # For a one-line field, where line breaks vanish and the names would run together.
    $names = @(Get-SelectedComputer | ForEach-Object { $_.ComputerName })
    if (-not $names.Count) { return }
    if (-not (Set-ClipboardText ($names -join ', '))) { $selectionText.Text = Tr 'Copie impossible'; return }
    $selectionText.Text = if ($names.Count -eq 1) { (Tr '{0} copié') -f $names[0] } else { (Tr '{0} noms copiés') -f $names.Count }
}

$actions.CopyRows = {
    # As Exporter writes them, to paste into Excel or a ticket.
    $selected = Get-SelectedComputer
    if (-not $selected.Count) { return }
    if (-not (Set-ClipboardText (Get-RowClipboardText $selected (Get-ComputerExportField $dataGrid.Columns)))) { $selectionText.Text = Tr 'Copie impossible'; return }
    $selectionText.Text = if ($selected.Count -eq 1) { Tr '1 ligne copiée' } else { (Tr '{0} lignes copiées') -f $selected.Count }
}

$menuProperties.Add_Click($actions.Properties)
$menuEditDescription.Add_Click($actions.EditDescription)
$menuMove.Add_Click($actions.Move)
$menuGroupsItem.Add_Click($actions.Groups)
$menuGroupsAdd.Add_Click($actions.GroupsAdd)
$menuGroupsRemove.Add_Click($actions.GroupsRemove)
$menuNextName.Add_Click($actions.NextName)
$menuBitLocker.Add_Click($actions.BitLocker)
$menuLaps.Add_Click($actions.Laps)
$menuEnable.Add_Click($actions.Enable)
$menuDisable.Add_Click($actions.Disable)
$menuRemove.Add_Click($actions.Remove)
$menuPing.Add_Click($actions.Ping)
$menuSpecs.Add_Click($actions.Specs)
$menuRdp.Add_Click($actions.Rdp)
$menuShadow.Add_Click($actions.Shadow)
$menuSessions.Add_Click($actions.Sessions)
$menuCompMgmt.Add_Click($actions.CompMgmt)
$menuCShare.Add_Click($actions.CShare)
$menuPwsh.Add_Click($actions.Pwsh)
$menuServices.Add_Click($actions.Services)
$menuEvents.Add_Click($actions.Events)
$menuCopy.Add_Click($actions.Copy)
$menuCopyOneLine.Add_Click($actions.CopyOneLine)
$menuCopyRows.Add_Click($actions.CopyRows)
$menuGpupdate.Add_Click($actions.Gpupdate)
$menuRestart.Add_Click($actions.Restart)
$menuRestartCancel.Add_Click($actions.RestartCancel)

$actRdp.Add_Click($actions.Rdp)
$actShadow.Add_Click($actions.Shadow)
$actSessions.Add_Click($actions.Sessions)
$actCompMgmt.Add_Click($actions.CompMgmt)
$actCShare.Add_Click($actions.CShare)
$actPwsh.Add_Click($actions.Pwsh)
$actServices.Add_Click($actions.Services)
$actEvents.Add_Click($actions.Events)
$actGpupdate.Add_Click($actions.Gpupdate)
$actRestart.Add_Click($actions.Restart)
$actRestartCancel.Add_Click($actions.RestartCancel)
$actPing.Add_Click($actions.Ping)
$actSpecs.Add_Click($actions.Specs)
$actToggle.Add_Click({
    # Stored first: piping the function's output would pass the whole list as one item.
    $all = Get-SelectedComputer
    if (@($all | Where-Object { $_.IsOn }).Count) { & $actions.Disable } else { & $actions.Enable }
})
$actEdit.Add_Click($actions.EditDescription)
$actMove.Add_Click($actions.Move)
$actGroups.Add_Click($actions.Groups)
$actNextName.Add_Click($actions.NextName)
$actBitLocker.Add_Click($actions.BitLocker)
$actLaps.Add_Click($actions.Laps)
$actCopy.Add_Click($actions.Copy)

# Rather than the grid's own keys: Ctrl+C would copy its cells.
$dataGrid.Add_PreviewKeyDown({
    $e = $args[1]
    if (Enter-GridByKey $dataGrid $e) { return }
    # ModifierKeys has its own converter: compared with its values, not with names.
    $modifiers = [System.Windows.Input.Keyboard]::Modifiers
    if ($e.Key -eq 'C' -and $modifiers -eq [System.Windows.Input.ModifierKeys]::Control) {
        & $script:actions.Copy
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'C' -and $modifiers -eq ([System.Windows.Input.ModifierKeys]::Control -bor [System.Windows.Input.ModifierKeys]::Shift)) {
        & $script:actions.CopyRows
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'F2' -and $modifiers -eq [System.Windows.Input.ModifierKeys]::None) {
        & $script:actions.EditDescription
        $e.Handled = $true
    }
    elseif ($e.Key -eq 'Delete' -and $modifiers -eq [System.Windows.Input.ModifierKeys]::None) {
        & $script:actions.Remove
        $e.Handled = $true
    }
    # With Alt, WPF gives the key as System, and which one in SystemKey.
    elseif ($e.Key -eq 'System' -and $e.SystemKey -eq 'Return') {
        & $script:actions.Properties
        $e.Handled = $true
    }
})
# One on a header has no row behind it.
$dataGrid.Add_MouseDoubleClick({
    param($grid, $e)
    $element = $e.OriginalSource
    while ($element -and $element -isnot [System.Windows.Controls.DataGridRow]) {
        $element = if ($element -is [System.Windows.Media.Visual]) { [System.Windows.Media.VisualTreeHelper]::GetParent($element) }
                   else { [System.Windows.LogicalTreeHelper]::GetParent($element) }
    }
    if ($element) { & $script:actions.Properties }
})
$actRemove.Add_Click($actions.Remove)

# Labels show when the whole bar fits beside the selection text's longest, so selecting doesn't make them come and go.
# The window is never narrower than the bar with every button square: a wide font (JetBrains Mono) needs more than its
# minimum width.
$actionLabelButtons = @($actEdit, $actMove, $actGroups, $actNextName, $actBitLocker, $actLaps, $actCopy, $actRemove)
$actionTextButtons = @(
    @{ Button = $actPing; Label = $root.FindName('act_ping_label'); Tip = $actPing.ToolTip }
    @{ Button = $actSpecs; Label = $root.FindName('act_specs_label'); Tip = $actSpecs.ToolTip }
    @{ Button = $actToggle; Label = $actToggleText; Tip = $null }
)
$actionLabels = @{ Level = $null; Pending = $false }
function Set-ActionLabel([int]$Level) {
    # 2: every button labelled. 1: the icon buttons square. 0: the others too.
    $Shown = $Level -eq 2
    foreach ($button in $actionLabelButtons) {
        $root.FindName("$($button.Name)_label").Visibility = ConvertTo-Visibility $Shown
        if ($Shown) {
            $button.Width = [double]::NaN
            $button.Padding = [System.Windows.Thickness]::new(12, 0, 12, 0)
        }
        else {
            $button.ClearValue([System.Windows.FrameworkElement]::WidthProperty)
            $button.ClearValue([System.Windows.Controls.Control]::PaddingProperty)
        }
    }
    $square = $Level -eq 0
    foreach ($text in $actionTextButtons) {
        $button = $text.Button
        $text.Label.Visibility = ConvertTo-Visibility (-not $square)
        if ($square) {
            # 34: as wide as the icon buttons (Btn.Icon). Désactiver's tooltip follows its label, which becomes Activer.
            $button.Width = 34
            $button.Padding = [System.Windows.Thickness]::new(0)
            if ($text.Tip) { $button.ToolTip = "$($text.Label.Text)`n$($text.Tip)" }
            else {
                $binding = [System.Windows.Data.Binding]::new('Text')
                $binding.Source = $text.Label
                $null = $button.SetBinding([System.Windows.FrameworkElement]::ToolTipProperty, $binding)
            }
        }
        else {
            $button.ClearValue([System.Windows.FrameworkElement]::WidthProperty)
            $button.ClearValue([System.Windows.Controls.Control]::PaddingProperty)
            if ($text.Tip) { $button.ToolTip = $text.Tip }
            else { $button.ClearValue([System.Windows.FrameworkElement]::ToolTipProperty) }
        }
    }
}
function Update-ActionLabel {
    $row = $root.FindName('action_row')
    $bar = $root.FindName('action_bar')
    if (-not $row.ActualWidth) { return }
    $actionLabels.Pending = $false
    $unbounded = [System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity)
    $said = $selectionText.Text
    $selectionText.Text = (Tr '{0} ordinateurs sélectionnés') -f 12
    $selectionText.Measure($unbounded)
    $textWidth = $selectionText.DesiredSize.Width + 16
    $selectionText.Text = $said
    Set-ActionLabel 0
    $bar.Measure($unbounded)
    $narrow = $bar.DesiredSize.Width
    $level = 2
    while ($level) {
        Set-ActionLabel $level
        $bar.Measure($unbounded)
        if ($bar.DesiredSize.Width + $textWidth -le $row.ActualWidth) { break }
        $level--
    }
    if (-not $level) { Set-ActionLabel 0 }
    $actionLabels.Level = $level
    # What's around the row stays as wide; the row is scaled with the text size.
    $scale = $script:Appearance.TextScale
    Set-WindowContentWidth $win ([Math]::Ceiling($win.ActualWidth + ($narrow + $textWidth - $row.ActualWidth) * $scale))
}
$win.Add_SizeChanged({ Update-ActionLabel })
$win.Add_ContentRendered({ Update-ActionLabel })
# Another font or text size changes the bar's width, not the window's: measured again once it's drawn.
$root.FindName('action_bar').Add_SizeChanged({
    if ($actionLabels.Pending) { return }
    $actionLabels.Pending = $true
    $null = $win.Dispatcher.BeginInvoke([Action]{ Update-ActionLabel }, [System.Windows.Threading.DispatcherPriority]::Background)
})

# The menu acts on the row under the pointer.
$dataGrid.Add_PreviewMouseRightButtonDown({
    param($grid, $e)
    $element = $e.OriginalSource
    while ($element -and $element -isnot [System.Windows.Controls.DataGridRow]) {
        $element = if ($element -is [System.Windows.Media.Visual]) { [System.Windows.Media.VisualTreeHelper]::GetParent($element) }
                   else { [System.Windows.LogicalTreeHelper]::GetParent($element) }
    }
    if ($element -and -not $element.IsSelected) {
        $grid.SelectedItems.Clear()
        $element.IsSelected = $true
    }
})

Update-MenuItem
$dataGrid.Add_SelectionChanged({ Update-MenuItem })
Initialize-GridText $dataGrid

# Four actions often used, so that someone who never pins one still sees what it is.
$null = Initialize-QuickAccess $dataGrid.ContextMenu 'Computers' @('menu_properties', 'menu_specs', 'menu_rdp', 'menu_copy')

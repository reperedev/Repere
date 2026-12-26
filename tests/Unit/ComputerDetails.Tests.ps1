# A computer's Propriétés, without its window: what Read-ComputerDetail reads of the fake AD's computers, and what the
# cards, the chips and Copier make of it (Get-ComputerDetailSection, Get-ComputerDetailChipXaml, Get-ComputerDetailText).

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $env:REPERE_FAKEAD_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-computer-detail-tests-$PID.log"

    function Read-TestComputer([string]$Name, [string]$Domain = 'demo.local') {
        # Propriétés of a computer of the fake AD, read as the window reads it.
        $computer = Get-ADComputer -Server $Domain -Filter "Name -eq '$Name'" | Select-Object -First 1
        $row = [pscustomobject]@{ Name = $Name; Domain = $Domain; DistinguishedName = [string]$computer.DistinguishedName; Computer = $null }
        Read-ComputerDetail $row $Domain
    }

    function Get-SectionRow($Detail, [string]$Title, [string]$Id) {
        # One row of a card: label, value, id and tone.
        foreach ($row in (Get-ComputerDetailSection $Detail)[$Title]) { if ($row[2] -eq $Id) { return , $row } }
        throw "No row $Id in $Title."
    }
}

AfterAll {
    Clear-FakeADLog
    $env:REPERE_FAKEAD_LOG = $null
}

Describe 'Read-ComputerDetail' {
    It 'reads ORD-01: its Windows LAPS expiration, not its password, and who manages it' {
        $detail = Read-TestComputer 'ORD-01'
        $detail.Laps.Kind | Should -BeExactly 'Windows LAPS'
        $detail.Laps.Expires | Should -Not -BeNullOrEmpty
        $detail.BitLocker.Count | Should -Be 0
        $detail.BitLocker.Problem | Should -BeNullOrEmpty
        $detail.Computer.ManagedBy | Should -BeLike 'CN=Nathalie Lévy,*'
        # Only what the window shows: no LAPS attribute, and so no password, kept.
        @($detail.Computer.PSObject.Properties.Name | Where-Object { $_ -like '*LAPS*' -or $_ -like 'ms-Mcs-*' }) | Should -BeNullOrEmpty
        (Get-ComputerDetailText @{ Row = $detail.Row; Detail = $detail }) | Should -Not -Match ([regex]::Escape('Vq7#mR2t!xL9pW4z'))
    }

    It 'lists its groups as Groupes… does: direct, primary, then inherited' {
        $groups = @((Read-TestComputer 'ORD-01').Groups | ForEach-Object { "$($_.Name) | $($_.Membership)" })
        $groups | Should -Be @(
            'GG-Logiciel-Office | Directe', 'GG-Postes-Accueil | Directe', 'Liste-Inventaire | Directe', 'Ordinateurs du domaine | Principale'
            'DL-Imprimantes-Accueil | Héritée', 'GU-Postes-Nord | Héritée')
    }

    It 'counts the BitLocker keys a computer holds, without their recovery passwords' {
        $detail = Read-TestComputer 'ORD-09'
        $detail.BitLocker.Count | Should -Be 3
        (Get-SectionRow $detail 'Sécurité' 'bitlocker')[1] | Should -BeExactly '3 clés'
        (Get-SectionRow $detail 'Sécurité' 'laps')[1] | Should -BeExactly 'Aucun mot de passe'
    }

    It 'says a legacy LAPS password exists, with its expiration' {
        (Get-SectionRow (Read-TestComputer 'ORD-04') 'Sécurité' 'laps')[1] | Should -BeLike 'LAPS hérité · expire le *'
    }

    It 'reads the computer from the server it is given, not only from its domain' {
        Clear-FakeADLog
        $null = Read-TestComputer 'ORD-02'
        @(Read-FakeADLog | Where-Object { $_.Command -eq 'Get-ADComputer' -and $_.Identity }).Server | Select-Object -Unique | Should -Be 'demo.local'
    }
}

Describe 'Get-ComputerDetailSection and its chips' {
    It 'a computer that never logged on: Jamais, in amber, why in its tooltip, and a chip' {
        $detail = Read-TestComputer 'ORD-03'
        $logon = Get-SectionRow $detail 'Connexion' 'last_logon'
        $logon[1] | Should -BeExactly 'Jamais'
        $logon[3] | Should -BeExactly 'warn'
        $logon[4] | Should -BeExactly 'Jamais connecté : pas encore mis en service, ou inutilisé.'
        # A chip's text starts with a character reference (ConvertTo-XamlValue).
        Get-ComputerDetailChipXaml $detail | Should -Match 'amais connecté'
    }

    It 'a computer not seen for 90 days or more: its date in amber, why in its tooltip' {
        # ORD-05: 210 days ago.
        $logon = Get-SectionRow (Read-TestComputer 'ORD-05') 'Connexion' 'last_logon'
        $logon[1] | Should -BeLike '* (il y a 7 mois)'
        $logon[3] | Should -BeExactly 'warn'
        $logon[4] | Should -BeExactly 'Aucune connexion depuis 90 jours ou plus : probablement inutilisé.'
    }

    It 'an account password unchanged for 60 days or more: its date in amber, why in its tooltip; a recent one has none' {
        # ORD-05: its password was set 12 days before its last logon, 210 days ago.
        $old = Get-SectionRow (Read-TestComputer 'ORD-05') 'Connexion' 'password_set'
        $old[3] | Should -BeExactly 'warn'
        $old[4] | Should -BeExactly "Mot de passe du compte inchangé depuis 60 jours ou plus : l'ordinateur le change de lui-même tous les 30 jours, il n'a sans doute pas contacté le domaine depuis."
        (Get-SectionRow (Read-TestComputer 'ORD-01') 'Connexion' 'password_set')[4] | Should -BeNullOrEmpty
    }

    It 'an account password never changed: Jamais, in amber, with its own tooltip' {
        $detail = Read-TestComputer 'ORD-01'
        $detail.Computer.PasswordLastSet = $null
        $password = Get-SectionRow $detail 'Connexion' 'password_set'
        $password[1] | Should -BeExactly 'Jamais'
        $password[3] | Should -BeExactly 'warn'
        $password[4] | Should -BeExactly 'Mot de passe du compte jamais changé : compte créé d''avance, ou ordinateur jamais joint au domaine avec ce compte.'
    }

    It 'a Windows past its support: said in Système, in amber, when in its tooltip, and a chip' {
        $detail = Read-TestComputer 'ORD-04'
        $system = Get-SectionRow $detail 'Système' 'system'
        $system[1] | Should -BeExactly 'Win 10 22H2 (plus supporté)'
        $system[3] | Should -BeExactly 'warn'
        # As the grid's: the full value, when its support ended, for every edition of Windows 10 22H2, then ESU.
        $system[4] | Should -BeExactly ("Windows 10 Professionnel 10.0 (19045)`nSupport terminé le 2025-10-14 pour cette version.`n" +
            'Un ordinateur inscrit aux mises à jour de sécurité étendues (ESU) reste à jour pour la sécurité.')
        Get-ComputerDetailChipXaml $detail | Should -Match 'indows plus supporté'
    }

    It 'a disabled computer: Désactivé, in red, and a chip' {
        $detail = Read-TestComputer 'ORD-01'
        $detail.Computer.Enabled = $false
        (Get-SectionRow $detail 'Ordinateur' 'state')[3] | Should -BeExactly 'danger'
        Get-ComputerDetailChipXaml $detail | Should -Match 'sactiv'
    }

    It 'a computer on the domain lately, on a supported Windows: no chip, its dates in the default color' {
        $detail = Read-TestComputer 'ORD-01'
        (Get-SectionRow $detail 'Connexion' 'last_logon')[3] | Should -BeNullOrEmpty
        (Get-SectionRow $detail 'Connexion' 'last_logon')[4] | Should -BeNullOrEmpty
        (Get-SectionRow $detail 'Connexion' 'password_set')[3] | Should -BeNullOrEmpty
        Get-ComputerDetailChipXaml $detail | Should -Not -Match '<Border'
    }

    It 'Général, Gestion and Objet as AD has them: role, pre-Windows 2000 name, location, canonical name, protection' {
        $detail = Read-TestComputer 'ORD-01'
        (Get-SectionRow $detail 'Ordinateur' 'sam')[1] | Should -BeExactly 'ORD-01$'
        (Get-SectionRow $detail 'Ordinateur' 'role')[1] | Should -BeExactly 'Poste de travail'
        (Get-SectionRow $detail 'Gestion' 'physical')[1] | Should -BeExactly 'Bâtiment A, accueil'
        (Get-SectionRow $detail 'Gestion' 'managed_by')[1] | Should -BeExactly 'Nathalie Lévy'
        (Get-SectionRow $detail 'Objet' 'canonical')[1] | Should -BeExactly 'demo.local/Postes/ORD-01'
        (Get-SectionRow $detail 'Objet' 'protected')[1] | Should -BeExactly 'Non protégé'
        (Get-SectionRow (Read-TestComputer 'ORD-07') 'Objet' 'protected')[1] | Should -BeExactly 'Protégé contre la suppression accidentelle'
        (Get-SectionRow (Read-TestComputer 'DC1') 'Ordinateur' 'role')[1] | Should -BeExactly 'Contrôleur de domaine'
        (Get-SectionRow (Read-TestComputer 'ORD-12') 'Ordinateur' 'role')[1] | Should -BeExactly 'Serveur'
    }

    It 'builds its cards' {
        $detail = Read-TestComputer 'ORD-01'
        $xaml = Get-ComputerDetailXaml $detail
        foreach ($name in 'computer_detail_toggle', 'computer_detail_edit', 'computer_detail_move', 'computer_detail_laps_open', 'computer_detail_bitlocker_open', 'computer_detail_physical_edit',
                          'computer_detail_manager', 'computer_detail_protect', 'computer_detail_specs', 'computer_group_0', 'computer_group_pick_0', 'computer_group_add', 'computer_group_remove') {
            $xaml | Should -Match "x:Name=`"$name`""
        }
        # Mot de passe LAPS… while it has one; Clés BitLocker… waits for a key.
        $xaml | Should -Match 'x:Name="computer_detail_laps_open"[^>]* IsEnabled="True"'
        $xaml | Should -Match 'x:Name="computer_detail_bitlocker_open"[^>]* IsEnabled="False"'
        # Each name once: XAML refuses a name twice, and the window would show no card (a button named as a value).
        $twice = @([regex]::Matches($xaml, 'x:Name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
        $twice | Should -BeNullOrEmpty
    }
}

Describe 'Mot de passe LAPS… and Clés BitLocker… from Propriétés: their window over it, or over the main one once it has closed' {
    # A closed window can't own another: setting it as Owner throws, and what was read would be lost, nothing shown.
    BeforeAll {
        # ComputerActions.ps1's, which loads only with the window: the computers as they are.
        function ConvertTo-ReadComputer($Computers) { $Computers }
        $script:hasLapsCommand = $true
    }

    BeforeEach {
        $script:Read = $null
        $script:Owner = 'not shown'
        Mock Start-WindowRead { $script:Read = @{ OnDone = $OnDone; Context = $Context } }
        Mock Show-LapsWindow { $script:Owner = $Owner }
        Mock Show-BitLockerWindow { $script:Owner = $Owner }
        Mock Get-ComputerDetailTarget { [pscustomobject]@{ ComputerName = 'ORD-09'; DistinguishedName = 'CN=ORD-09,OU=Postes,DC=demo,DC=local'; Domain = 'demo.local' } }
        $script:Properties = [System.Windows.Window]::new()
        $script:State = @{ Window = $script:Properties; Detail = @{ Computer = $null } }
    }

    It '<Action>: <Case>' -ForEach @(
        @{ Action = 'Laps'; Case = 'still open'; Closed = $false }
        @{ Action = 'Laps'; Case = 'closed while it read'; Closed = $true }
        @{ Action = 'BitLocker'; Case = 'still open'; Closed = $false }
        @{ Action = 'BitLocker'; Case = 'closed while it read'; Closed = $true }
    ) {
        Invoke-ComputerDetailAction $script:State $Action
        if ($Closed) { $script:State.Closed = $true }
        $read = if ($Action -eq 'Laps') { @{ Entries = @([pscustomobject]@{ Name = 'ORD-09'; Laps = [pscustomobject]@{ Password = 'x' }; Error = $null; Text = 'ORD-09' }) } }
                else { @{ Rows = [System.Collections.Generic.List[object]]@([pscustomobject]@{ ComputerName = 'ORD-09' }); Missing = @(); Failed = @() } }
        & $script:Read.OnDone $script:Read.Context $read $null
        # $null: Show-LapsWindow and Show-BitLockerWindow then open over the main window.
        if ($Closed) { $script:Owner | Should -BeNullOrEmpty }
        else { [object]::ReferenceEquals($script:Owner, $script:Properties) | Should -BeTrue }
    }
}

Describe 'Caractéristiques… from Propriétés: the page''s check, for the window''s computer, selected in the grid or not' {
    BeforeAll {
        # ComputerActions.ps1's, which loads only with the window: the check that opens Caractéristiques, and the
        # computers it's checking.
        function Start-SpecsCheck($Computer) { $Computer }
        $script:SpecsChecks = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $script:WindowCopy = [pscustomobject]@{ ComputerName = 'ORD-01'; HostName = 'ord-01.demo.local'; Domain = 'demo.local'; DistinguishedName = 'CN=ORD-01,OU=Postes,DC=demo,DC=local' }
        $script:GridRow = [pscustomobject]@{ ComputerName = 'ORD-01'; HostName = 'ord-01.demo.local'; Domain = 'demo.local'; DistinguishedName = 'CN=ORD-01,OU=Postes,DC=demo,DC=local' }
        $script:OtherRow = [pscustomobject]@{ ComputerName = 'ORD-02'; HostName = 'ord-02.demo.local'; Domain = 'demo.local'; DistinguishedName = 'CN=ORD-02,OU=Postes,DC=demo,DC=local' }
    }

    BeforeEach {
        $script:SpecsChecks.Clear()
        $script:Checked = $null
        $script:Notice = $null
        # A check started: the computer is being checked until it ends.
        Mock Start-SpecsCheck { $script:Checked = $Computer; $null = $script:SpecsChecks.Add($Computer.HostName) }
        Mock Show-DetailNotice { $script:Notice = $Text }
        $row = [pscustomobject]@{ Name = 'ORD-01'; Domain = 'demo.local'; DistinguishedName = $script:WindowCopy.DistinguishedName; Computer = $script:WindowCopy }
        $script:State = @{ Row = $row; Detail = @{ Computer = $null } }
    }

    AfterEach {
        Remove-Variable results -Scope Script -ErrorAction Ignore
    }

    It 'checks <Case>, and the window''s toast says where the check shows' -ForEach @(
        @{ Case = 'the window''s copy when the grid lists other computers'; Rows = 'OtherRow'; Expected = 'WindowCopy' }
        @{ Case = 'the grid''s row while the grid lists it, whatever is selected'; Rows = 'OtherRow', 'GridRow'; Expected = 'GridRow' }
    ) {
        $script:results = @{ Rows = @($Rows | ForEach-Object { Get-Variable $_ -Scope Script -ValueOnly }) }
        Invoke-ComputerDetailAction $script:State 'Specs'
        Should -Invoke Start-SpecsCheck -Times 1 -Exactly
        [object]::ReferenceEquals($script:Checked, (Get-Variable $Expected -Scope Script -ValueOnly)) | Should -BeTrue
        $script:Notice | Should -BeExactly "Connexion à ORD-01… : son état s'affiche en bas de la fenêtre principale."
    }

    It 'says nothing when no check starts: <Case>' -ForEach @(
        @{ Case = 'its window already open, brought to the front'; Checking = $false }
        @{ Case = 'a check of it already under way'; Checking = $true }
    ) {
        Mock Start-SpecsCheck { }
        if ($Checking) { $null = $script:SpecsChecks.Add('ord-01.demo.local') }
        Invoke-ComputerDetailAction $script:State 'Specs'
        Should -Invoke Start-SpecsCheck -Times 1 -Exactly
        $script:Notice | Should -BeNullOrEmpty
    }

    It 'waits for the window to have read the computer' {
        $script:State.Detail = $null
        Invoke-ComputerDetailAction $script:State 'Specs'
        Should -Invoke Start-SpecsCheck -Times 0 -Exactly
    }
}

Describe 'Complete-ComputerDetailChange: what a change made from Propriétés says' {
    BeforeEach {
        function Show-ActionReport { }
        $script:Reported = $null
        Mock Show-ActionReport { $script:Reported = $args[0] }
        Mock Update-ComputerDetail { }
        $dn = 'CN=ORD-01,OU=Postes,DC=demo,DC=local'
        $row = [pscustomobject]@{ Name = 'ORD-01'; Domain = 'demo.local'; DistinguishedName = $dn; Computer = [pscustomobject]@{ DistinguishedName = $dn } }
        $script:State = @{ Row = $row; Window = $null; Key = Get-DetailWindowKey 'computer_detail' $row; NoticeAfterRead = $null }
    }

    It 'shows the report, not « Désactivé. », for: <Line>' -ForEach @(
        @{ Line = '⚠ ORD-01 : pas de réponse' }
        @{ Line = '✖ ORD-01 : refusé' }
    ) {
        Complete-ComputerDetailChange $script:State @($Line) 'Désactiver' @('Désactivé', 'Désactivés')
        $script:Reported | Should -Be @($Line)
        $script:State.NoticeAfterRead | Should -BeNullOrEmpty
        Should -Invoke Update-ComputerDetail -Times 1 -Exactly
    }

    It 'lists the groups refused, then those done, in a report that scrolls' {
        $groups = @('GG-A', 'GG-B' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        $outcome = @{ Progress = @{ 0 = @{ Problem = $null }; 1 = @{ Problem = 'refusé' } }; Problem = $null; TimedOut = $false; Timeout = 45 }
        Complete-ComputerGroupWrite $script:State $groups $true $outcome
        $script:Reported | Should -Be @('✖ ORD-01 : non ajouté à GG-B (refusé)', '✔ GG-A')
    }

    It 'says « Désactivé. » when it went well' {
        Complete-ComputerDetailChange $script:State @('✔ ORD-01') 'Désactiver' @('Désactivé', 'Désactivés')
        $script:Reported | Should -BeNullOrEmpty
        $script:State.NoticeAfterRead | Should -BeExactly 'Désactivé.'
    }
}

Describe 'Sync-ComputerDetailRow' {
    It 'brings the row the window acts on up to what was read' {
        $detail = Read-TestComputer 'ORD-02'
        $copy = [pscustomobject]@{ ComputerName = 'ORD-02'; DistinguishedName = $detail.Row.DistinguishedName; Description = 'ancienne'; IsOn = $false; Disabled = 'Désactivé' }
        $detail.Row.Computer = $copy
        Sync-ComputerDetailRow @{ Row = $detail.Row; Detail = $detail }
        $copy.Description | Should -BeExactly ([string]$detail.Computer.Description)
        $copy.IsOn | Should -BeTrue
        $copy.Disabled | Should -BeNullOrEmpty
    }
}

Describe 'Get-ComputerDetailTarget: the page''s row' {
    BeforeAll {
        $script:Rows = @('A', 'B', 'b', 'C' | ForEach-Object { [pscustomobject]@{ Id = $_; DistinguishedName = "CN=$_,DC=demo" } })
        function New-TargetState([string]$Dn) { @{ Row = [pscustomobject]@{ DistinguishedName = $Dn; Computer = 'copy' } } }
    }
    AfterEach { Remove-Variable results -Scope Script -ErrorAction Ignore }

    It 'is the first one with its DN, whatever its case, and becomes the window''s' {
        $script:results = @{ Rows = $script:Rows }
        $state = New-TargetState 'cn=B,dc=DEMO'
        (Get-ComputerDetailTarget $state).Id | Should -BeExactly 'B'
        $state.Row.Computer.Id | Should -BeExactly 'B'
    }

    It 'is the window''s copy when the grid doesn''t list it, is empty, or isn''t there' {
        foreach ($rows in $script:Rows, @(), $null) {
            $script:results = @{ Rows = $rows }
            Get-ComputerDetailTarget (New-TargetState 'CN=Z') | Should -BeExactly 'copy'
        }
        Remove-Variable results -Scope Script
        Get-ComputerDetailTarget (New-TargetState 'CN=A,DC=demo') | Should -BeExactly 'copy'
    }
}

Describe 'Update-ComputerDetail: the cards when the computer is read again' {
    BeforeAll {
        $app = [System.Windows.Application]::Current
        if (-not $app) { $app = [System.Windows.Application]::new() }
        if (-not $app.Resources.Contains('Field')) { $app.Resources = [System.Windows.Markup.XamlReader]::Parse($script:SharedResources) }
        # Otherwise it ends with its last window, and can't be made twice.
        $app.ShutdownMode = 'OnExplicitShutdown'
        $script:Read = Read-TestComputer 'ORD-01'
        function Show-DhcpSearch { }
        function Show-Dialog([hashtable]$State) { $script:Asked = $State.Groups }

        function New-ReadAgain {
            # The same values in new objects, as another read gives them.
            $detail = $script:Read.Clone()
            $detail.Row = [pscustomobject]@{ Name = 'ORD-01'; Domain = 'demo.local'; DistinguishedName = $script:Read.Row.DistinguishedName; Computer = $script:Read.Row.Computer }
            $detail.Computer = $script:Read.Computer.PSObject.Copy()
            $detail.Laps = $script:Read.Laps.Clone()
            $detail.BitLocker = $script:Read.BitLocker.Clone()
            $detail.Groups = @(for ($i = 0; $i -lt 12; $i++) {
                [pscustomobject]@{ Name = "GG-$i"; Type = 'Sécurité'; Scope = 'Globale'; Membership = $(if ($i) { 'Directe' } else { 'Principale' }); Domain = 'demo.local'; Description = "Groupe $i"; DistinguishedName = "CN=GG-$i,DC=demo,DC=local" }
            })
            $detail
        }
        function New-CardState {
            # The window, never shown.
            $parts = @{ Row = (New-ReadAgain).Row; Detail = $null; Dhcp = $null; Window = [System.Windows.Window]::new() }
            foreach ($name in 'Title', 'Subtitle', 'Initials') { $parts[$name] = [System.Windows.Controls.TextBlock]::new() }
            foreach ($name in 'Glyph', 'Chips', 'Body') { $parts[$name] = [System.Windows.Controls.ContentControl]::new() }
            $parts.Window.Content = $parts.Body
            $parts.Window.Tag = $parts
            $parts.Row.Computer = [pscustomobject]@{ ComputerName = 'ORD-01'; Description = $null; IsOn = $true; Disabled = $null }
            $parts
        }
        function Get-CountShown($State) { $State.Body.Content.FindName('computer_group_remove_label').Text }
    }
    BeforeEach {
        $script:State = New-CardState
        Update-ComputerDetail $script:State (New-ReadAgain)
        $script:Cards = $script:State.Body.Content
        $script:Cards.FindName('computer_group_pick_3').IsChecked = $true
    }
    AfterEach { $script:State.Window.Close() }

    It 'leaves the cards, what is ticked and the filter when everything they show is the same' {
        Get-CountShown $script:State | Should -BeExactly 'Retirer (1)…'
        $again = New-ReadAgain
        Mock Register-ServerDown { }
        Update-ComputerDetail $script:State $again
        [object]::ReferenceEquals($script:State.Body.Content, $script:Cards) | Should -BeTrue
        [object]::ReferenceEquals($script:State.Detail, $again) | Should -BeTrue
        Should -Invoke Register-ServerDown -Times 1 -Exactly
        $script:Cards.FindName('computer_group_pick_3').IsChecked | Should -BeTrue
        # Retirer… still counts and removes what's ticked.
        $script:Cards.FindName('computer_group_pick_5').IsChecked = $true
        Get-CountShown $script:State | Should -BeExactly 'Retirer (2)…'
        Remove-ComputerGroup $script:State
        $script:Asked.Name | Should -Be @('GG-3', 'GG-5')
        $script:Cards.FindName('computer_group_pick_5').IsChecked = $false
        Get-CountShown $script:State | Should -BeExactly 'Retirer (1)…'
    }

    It 'makes the cards again when this differs: <What>' -ForEach @(
        @{ What = 'the description'; Change = { param($d) $d.Computer.Description = 'autre' } }
        @{ What = 'the case of the description'; Change = { param($d) $d.Computer.Description = "$($d.Computer.Description)".ToUpperInvariant() } }
        @{ What = 'disabled'; Change = { param($d) $d.Computer.Enabled = $false } }
        @{ What = 'the protection'; Change = { param($d) $d.Computer.ProtectedFromAccidentalDeletion = -not $d.Computer.ProtectedFromAccidentalDeletion } }
        @{ What = 'the last logon, and its chip'; Change = { param($d) $d.Computer.LastLogonDate = [datetime]'2020-01-01' } }
        @{ What = 'LAPS'; Change = { param($d) $d.Laps.Kind = $null } }
        @{ What = 'the number of BitLocker keys'; Change = { param($d) $d.BitLocker.Count = 2 } }
        @{ What = 'why the keys were not read'; Change = { param($d) $d.BitLocker.Problem = 'refusé' } }
        @{ What = 'one group less'; Change = { param($d) $d.Groups = @($d.Groups | Select-Object -Skip 1) } }
        @{ What = 'the order of the groups'; Change = { param($d) $d.Groups = @($d.Groups[1], $d.Groups[0]) + @($d.Groups | Select-Object -Skip 2) } }
        @{ What = 'a group''s name'; Change = { param($d) $d.Groups[4].Name = 'x' } }
        @{ What = 'a group''s type'; Change = { param($d) $d.Groups[4].Type = 'Distribution' } }
        @{ What = 'a group''s scope'; Change = { param($d) $d.Groups[4].Scope = 'Universelle' } }
        @{ What = 'a group''s membership'; Change = { param($d) $d.Groups[4].Membership = 'Héritée' } }
        @{ What = 'a group''s domain'; Change = { param($d) $d.Groups[4].Domain = 'nord.demo.local' } }
        @{ What = 'a group''s description'; Change = { param($d) $d.Groups[4].Description = '' } }
        @{ What = 'a group''s DN'; Change = { param($d) $d.Groups[4].DistinguishedName = 'CN=x' } }
        @{ What = 'a text that moved from one value to the next'; Change = { param($d) $d.Groups[4].Name = 'GG-4Sécurité'; $d.Groups[4].Type = '' } }
        @{ What = 'the computer''s domain'; Change = { param($d) $d.Row.Domain = 'nord.demo.local' } }
    ) {
        $again = New-ReadAgain
        & $Change $again
        Update-ComputerDetail $script:State $again
        [object]::ReferenceEquals($script:State.Body.Content, $script:Cards) | Should -BeFalse
        Get-CountShown $script:State | Should -BeExactly 'Retirer…'
    }

    It 'makes them again the next day: « il y a 3 jours » is another text' {
        $sections = Get-ComputerDetailSection $script:State.Detail
        $today = Get-ComputerDetailShown $script:State.Detail $sections ''
        Mock Get-Date { [datetime]::Now.AddDays(1) }
        $tomorrow = Get-ComputerDetailShown $script:State.Detail $sections ''
        Test-ComputerDetailShown @{ Shown = @{ Body = $script:Cards; Values = $today }; Body = $script:State.Body } $today $false | Should -BeTrue
        Test-ComputerDetailShown @{ Shown = @{ Body = $script:Cards; Values = $today }; Body = $script:State.Body } $tomorrow $false | Should -BeFalse
    }

    It 'makes them again after a message took their place, and when the Réseau (DHCP) card comes or goes' {
        $script:State.Body.Content = New-DetailMessage 'Lecture impossible'
        Update-ComputerDetail $script:State (New-ReadAgain)
        $script:State.Body.Content.FindName('computer_detail_toggle') | Should -Not -BeNullOrEmpty

        $script:State.Dhcp = @{ Result = $null; Problem = '' }
        Update-ComputerDetail $script:State (New-ReadAgain)
        $with = $script:State.Body.Content
        $with.FindName('computer_detail_dhcp_state').Text | Should -BeExactly 'Lecture…'
        # The card's own read fills it in place: left as it stands.
        $script:State.Dhcp = @{ Result = $null; Problem = 'refusé' }
        Update-ComputerDhcpCard $script:State
        Update-ComputerDetail $script:State (New-ReadAgain)
        [object]::ReferenceEquals($script:State.Body.Content, $with) | Should -BeTrue
        $with.FindName('computer_detail_dhcp_content').Content.FindName('computer_detail_dhcp_state').Text | Should -BeExactly 'Non lu : refusé'
        $script:State.Dhcp = $null
        Update-ComputerDetail $script:State (New-ReadAgain)
        $script:State.Body.Content.FindName('computer_detail_dhcp_card') | Should -BeNullOrEmpty
    }
}

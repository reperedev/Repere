# Clés BitLocker…: which key of each disk is the newest, the one Sélectionner les anciennes leaves unticked
# (BitLockerDialog.ps1), as Get-BitLockerKey reads and sorts the keys (ComputerActions.ps1). The window itself is
# tested by Test-RepereUI.ps1's BitLocker session.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')

    # ComputerActions.ps1 loads only with the window: the functions alone, from its source.
    $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
    foreach ($name in 'Get-BitLockerKey', 'Format-BitLockerKey') {
        $definition = $actions.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    # The eye's ConvertTo-Visibility is the main script's (loaded only with the window): from its source.
    $definition = (Get-RepereScriptAst $script:RepereMainScript).Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'ConvertTo-Visibility' }, $true)
    . ([scriptblock]::Create($definition.Extent.Text))
    # AD's command, for the tests to mock: neither the fake AD nor the real one is loaded here.
    function Get-ADObject { param([string]$Server, [string]$Filter, [string]$SearchBase, [string]$SearchScope, [string[]]$Properties) }
    function Remove-ADObject { [CmdletBinding(SupportsShouldProcess)] param([string]$Server, [string]$Identity) }
    # Known, so that no test looks for a PDC.
    $script:DomainCache['demo.local'] = @{ Pdc = 'dc1.demo.local'; Policy = $null; PdcDown = $null; PdcProblem = $null; Fallback = $null }

    $script:Computer = 'CN=ORD-50,OU=Postes,DC=demo,DC=local'
    $script:VolumeC = ([guid]'5A0C3E91-2B7D-4F18-9C6A-0E4D8B1F7A23').ToByteArray()

    function New-TestKey([string]$Date, [string]$Id, $Volume) {
        # A key as AD has it under the computer: named after its date and ID, its volume as 16 bytes or none.
        [pscustomobject]@{
            Name                     = "$Date{$Id}"
            ObjectClass              = 'msFVE-RecoveryInformation'
            'msFVE-RecoveryPassword' = '111111-222222-333333-444444-555555-666666-777777-888888'
            'msFVE-VolumeGuid'       = $Volume
            DistinguishedName        = "CN=$Date{$Id},$script:Computer"
        }
    }

    function Get-TestRow($Keys) {
        # The window's rows for one computer whose keys are $Keys, as Clés BitLocker… shows them.
        $script:TestKeys = $Keys
        Mock Get-ADObject { $script:TestKeys }
        $rows = (Read-BitLockerRow @([pscustomobject]@{ ComputerName = 'ORD-50'; DistinguishedName = $script:Computer; Domain = 'demo.local' })).Rows
        Update-BitLockerStatus $rows
        , $rows
    }
}

Describe 'Clés BitLocker: the newest key of each disk' {
    It "Counts each key whose volume AD doesn't say as a disk of its own, never an old key" {
        $rows = Get-TestRow @(
            New-TestKey '2026-01-15T09:30:00-05:00' '6F1C2E7A-0B9D-4C55-9E3B-1D2A4F8B7C61' $script:VolumeC
            New-TestKey '2024-03-02T11:05:00-05:00' 'A2E47C19-5D3B-4F60-B8E1-7C9A0D2F6E54' $script:VolumeC
            New-TestKey '2009-05-10T08:00:00-04:00' '11111111-0000-0000-0000-000000000001' $null
            New-TestKey '2010-02-20T15:45:00-05:00' '22222222-0000-0000-0000-000000000002' ([byte[]](1, 2, 3))
        )
        # Sélectionner les anciennes ticks the keys that aren't Latest: only C:'s 2024 one.
        @($rows | Where-Object { -not $_.Latest } | ForEach-Object KeyId) | Should -Be @('A2E47C19-5D3B-4F60-B8E1-7C9A0D2F6E54')
        @($rows | ForEach-Object { "$($_.DiskNumber)/$($_.DiskCount) $($_.KeyId.Split('-')[0])" }) | Should -Be @(
            '1/3 6F1C2E7A', '1/3 A2E47C19', '2/3 22222222', '3/3 11111111'
        )
    }

    It 'Shows each key without a volume in a card of its own, marked Volume inconnu' {
        $state = @{
            Rows   = Get-TestRow @(
                New-TestKey '2009-05-10T08:00:00-04:00' '11111111-0000-0000-0000-000000000001' $null
                New-TestKey '2010-02-20T15:45:00-05:00' '22222222-0000-0000-0000-000000000002' $null
            )
            Notes  = @()
            Sought = $null
        }
        $xaml = Get-BitLockerBodyXaml $state
        ([regex]::Matches($xaml, [regex]::Escape('Style="{StaticResource Card}"'))).Count | Should -Be 2
        # Its text escaped as the code's own (&#86;olume inconnu), which ConvertTo-LocalXaml leaves as it is.
        ([regex]::Matches($xaml, 'Text="&#86;olume inconnu"')).Count | Should -Be 2
        @($state.Rows | Where-Object Latest).Count | Should -Be 2
    }

    It "Leaves the recovery password out of each key's box name and out of the XAML: the eye shows it" {
        $state = @{
            Rows   = Get-TestRow @(New-TestKey '2026-01-15T09:30:00-05:00' '6F1C2E7A-0B9D-4C55-9E3B-1D2A4F8B7C61' $script:VolumeC)
            Notes  = @()
            Sought = $null
        }
        $state.Rows[0].Summary | Should -BeLike 'ORD-50 | * | La plus récente | 6F1C2E7A-0B9D-4C55-9E3B-1D2A4F8B7C61'
        $state.Rows[0].Summary | Should -Not -BeLike '*111111*'
        $xaml = Get-BitLockerBodyXaml $state
        $xaml | Should -Not -BeLike '*111111*'
        $xaml | Should -BeLike '*x:Name="bitlocker_password_0"*x:Name="bitlocker_show_0"*x:Name="bitlocker_hide_0"*x:Name="bitlocker_copy_0"*'
    }

    It 'Hides a recovery password as dots of its shape, read as hidden, until its eye shows it' {
        $body = [System.Windows.Markup.XamlReader]::Parse('<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">' +
            '<TextBlock x:Name="bitlocker_password_0"/><Button x:Name="bitlocker_show_0"/><Button x:Name="bitlocker_hide_0"/></StackPanel>')
        $state = @{ Body = @{ Content = $body }; Rows = @([pscustomobject]@{ Password = '111111-222222' }) }
        $block = $body.FindName('bitlocker_password_0')
        Set-BitLockerPasswordShown $state 0 $false
        $block.Text | Should -BeExactly ('{0}-{0}' -f [string]::new([char]0x2022, 6))
        [System.Windows.Automation.AutomationProperties]::GetName($block) | Should -BeExactly 'Mot de passe de récupération masqué'
        $body.FindName('bitlocker_hide_0').Visibility | Should -Be 'Collapsed'
        Set-BitLockerPasswordShown $state 0 $true
        $block.Text | Should -BeExactly '111111-222222'
        [System.Windows.Automation.AutomationProperties]::GetName($block) | Should -BeNullOrEmpty
        $body.FindName('bitlocker_show_0').Visibility | Should -Be 'Collapsed'
        $body.FindName('bitlocker_hide_0').Visibility | Should -Be 'Visible'
    }

    It "Counts a key whose name isn't a date as a disk of its own, shown last and never an old key" {
        $rows = Get-TestRow @(
            New-TestKey 'pas une date' 'CCCCCCCC-0000-0000-0000-000000000003' $script:VolumeC
            New-TestKey '2026-01-15T09:30:00-05:00' '6F1C2E7A-0B9D-4C55-9E3B-1D2A4F8B7C61' $script:VolumeC
            New-TestKey '2024-03-02T11:05:00-05:00' 'A2E47C19-5D3B-4F60-B8E1-7C9A0D2F6E54' $script:VolumeC
        )
        @($rows | Where-Object { -not $_.Latest } | ForEach-Object KeyId) | Should -Be @('A2E47C19-5D3B-4F60-B8E1-7C9A0D2F6E54')
        @($rows | ForEach-Object { "$($_.DiskNumber)/$($_.DiskCount) $($_.Latest) $($_.KeyId.Split('-')[0])" }) | Should -Be @(
            '1/2 True 6F1C2E7A', '1/2 False A2E47C19', '2/2 True CCCCCCCC'
        )
    }

    It 'Takes the later of two keys saved in the same minute, seconds apart, as the newest' {
        $rows = Get-TestRow @(
            New-TestKey '2026-03-04T10:15:05-05:00' 'AAAAAAAA-0000-0000-0000-000000000001' $script:VolumeC
            New-TestKey '2026-03-04T10:15:50-05:00' 'BBBBBBBB-0000-0000-0000-000000000002' $script:VolumeC
        )
        @($rows | ForEach-Object { "$($_.Latest) $($_.KeyId.Split('-')[0])" }) | Should -Be @('True BBBBBBBB', 'False AAAAAAAA')
    }

    It 'Takes the later key as the newest across the autumn change of time, whatever the local time says' {
        # 01:10 EST is 06:10 UTC, 40 minutes after 01:30 EDT (05:30 UTC), though its local hour reads earlier.
        $rows = Get-TestRow @(
            New-TestKey '2025-11-02T01:10:00-05:00' 'BBBBBBBB-0000-0000-0000-000000000002' $script:VolumeC
            New-TestKey '2025-11-02T01:30:00-04:00' 'AAAAAAAA-0000-0000-0000-000000000001' $script:VolumeC
        )
        @($rows | ForEach-Object { "$($_.Latest) $($_.KeyId.Split('-')[0])" }) | Should -Be @('True BBBBBBBB', 'False AAAAAAAA')
    }
}

Describe 'Get-BitLockerKey' {
    It "Reads each key's moment in UTC, seconds kept, and keeps its date as text for a spreadsheet" {
        Mock Get-ADObject { New-TestKey '2026-03-04T10:15:50-05:00' 'BBBBBBBB-0000-0000-0000-000000000002' $script:VolumeC }
        $key = Get-BitLockerKey $script:Computer 'demo.local'
        $key.When | Should -Be ([datetimeoffset]'2026-03-04T15:15:50+00:00')
        $key.When.Offset | Should -Be ([timespan]::Zero)
        $key.Date | Should -BeExactly ([datetimeoffset]'2026-03-04T10:15:50-05:00').LocalDateTime.ToString('yyyy-MM-dd HH:mm', [cultureinfo]::InvariantCulture)
        $key.VolumeId | Should -Be '5a0c3e91-2b7d-4f18-9c6a-0e4d8b1f7a23'
    }

    It 'Gives a name that is not a date no moment, its text kept as its date' {
        Mock Get-ADObject { New-TestKey 'pas une date' 'CCCCCCCC-0000-0000-0000-000000000003' $script:VolumeC }
        $key = Get-BitLockerKey $script:Computer 'demo.local'
        $key.When | Should -Be ([datetimeoffset]::MinValue)
        $key.Date | Should -BeExactly 'pas une date'
        $key.KeyId | Should -BeExactly 'CCCCCCCC-0000-0000-0000-000000000003'
    }

    It "Lists Supprimer de l'AD's keys newest first, to the second" {
        $script:TestKeys = @(
            New-TestKey '2026-03-04T10:15:05-05:00' 'AAAAAAAA-0000-0000-0000-000000000001' $script:VolumeC
            New-TestKey '2026-03-04T10:15:50-05:00' 'BBBBBBBB-0000-0000-0000-000000000002' $script:VolumeC
        )
        Mock Get-ADObject { $script:TestKeys }
        $text = (Format-BitLockerKey @([pscustomobject]@{ ComputerName = 'ORD-50'; DistinguishedName = $script:Computer; Domain = 'demo.local' })).Text
        $text.IndexOf('BBBBBBBB') | Should -BeLessThan $text.IndexOf('AAAAAAAA')
    }

    It "Lists Supprimer de l'AD's keys by their date and ID, how many, without asking AD for their recovery passwords" {
        $script:TestKeys = @(
            New-TestKey '2026-03-04T10:15:05-05:00' 'AAAAAAAA-0000-0000-0000-000000000001' $script:VolumeC
            New-TestKey '2026-03-04T10:15:50-05:00' 'BBBBBBBB-0000-0000-0000-000000000002' $script:VolumeC
        )
        Mock Get-ADObject { $script:TestKeys }
        $keys = Format-BitLockerKey @([pscustomobject]@{ ComputerName = 'ORD-50'; DistinguishedName = $script:Computer; Domain = 'demo.local' })
        $keys.Keys | Should -Be 2
        $keys.Text | Should -BeLike 'ORD-50 : 2 clés BitLocker*ID BBBBBBBB-0000-0000-0000-000000000002*ID AAAAAAAA-0000-0000-0000-000000000001'
        $keys.Text | Should -Not -BeLike '*111111*'
        Should -Invoke Get-ADObject -Times 1 -Exactly -ParameterFilter { $Properties -notcontains 'msFVE-RecoveryPassword' }
    }

    It 'Reads and lists the recovery passwords only with -WithPasswords (Copier les clés)' {
        $script:TestKeys = @(New-TestKey '2026-03-04T10:15:05-05:00' 'AAAAAAAA-0000-0000-0000-000000000001' $script:VolumeC)
        Mock Get-ADObject { $script:TestKeys }
        $keys = Format-BitLockerKey @([pscustomobject]@{ ComputerName = 'ORD-50'; DistinguishedName = $script:Computer; Domain = 'demo.local' }) -WithPasswords
        $keys.Keys | Should -Be 1
        $keys.Text | Should -BeLike "ORD-50`n*ID AAAAAAAA-0000-0000-0000-000000000001*Mot de passe de récupération :*111111-222222-333333-444444-555555-666666-777777-888888"
        Should -Invoke Get-ADObject -Times 1 -Exactly -ParameterFilter { $Properties -contains 'msFVE-RecoveryPassword' }
    }

    It 'Counts the keys AD gave without their recovery password, and the computers whose keys it did not give (Copier les clés)' {
        # This account may delete computers without reading msFVE-RecoveryPassword: AD gives the key, its password empty.
        $unreadable = New-TestKey '2026-03-04T10:15:50-05:00' 'BBBBBBBB-0000-0000-0000-000000000002' $script:VolumeC
        $unreadable.'msFVE-RecoveryPassword' = $null
        $script:TestKeys = @((New-TestKey '2026-03-04T10:15:05-05:00' 'AAAAAAAA-0000-0000-0000-000000000001' $script:VolumeC), $unreadable)
        Mock Get-ADObject { $script:TestKeys }
        Mock Get-ADObject -ParameterFilter { $SearchBase -like 'CN=ORD-51,*' } -MockWith { throw 'Access is denied' }
        $computers = @(
            [pscustomobject]@{ ComputerName = 'ORD-50'; DistinguishedName = $script:Computer; Domain = 'demo.local' }
            [pscustomobject]@{ ComputerName = 'ORD-51'; DistinguishedName = 'CN=ORD-51,OU=Postes,DC=demo,DC=local'; Domain = 'demo.local' }
        )
        $keys = Format-BitLockerKey $computers -WithPasswords
        $keys.Keys | Should -Be 2
        $keys.NoPassword | Should -Be 1
        $keys.Unread | Should -Be 1
        $keys.Text | Should -BeLike '*ID BBBBBBBB-*non lisible (droits insuffisants)*ORD-51 : clés BitLocker non lues (Access is denied)'
        # Without -WithPasswords, none is asked for: none is missing.
        (Format-BitLockerKey $computers).NoPassword | Should -Be 0
    }
}

Describe 'Copier les clés: what the copy says it holds (Copy-BitLockerKeyText)' {
    BeforeAll {
        function Test-Amber {
            # The line under the label in amber (R.WarnText) rather than its style's muted color.
            $script:Status.ReadLocalValue([System.Windows.Controls.TextBlock]::ForegroundProperty) -ne [System.Windows.DependencyProperty]::UnsetValue
        }
    }

    BeforeEach {
        $script:Clipboard = $null
        Mock Set-SecretClipboard { $script:Clipboard = $Text; $true }
        Mock Show-CopyFeedback { }
        $script:Status = [System.Windows.Controls.TextBlock]::new()
        $script:Button = [System.Windows.Controls.Button]::new()
        $script:Button.CommandParameter = @{ Status = $script:Status }
    }

    It 'Says « <Said> » for <Keys> keys, <NoPassword> without their password, <Unread> computers not read' -ForEach @(
        @{ Keys = 3; NoPassword = 0; Unread = 0; Said = '3 clés copiées'; Amber = $false }
        @{ Keys = 1; NoPassword = 0; Unread = 0; Said = '1 clé copiée'; Amber = $false }
        @{ Keys = 3; NoPassword = 1; Unread = 0; Said = '3 clés copiées, dont 1 sans mot de passe (droits insuffisants)'; Amber = $true }
        @{ Keys = 2; NoPassword = 2; Unread = 0; Said = '2 clés copiées, sans mot de passe (droits insuffisants)'; Amber = $true }
        @{ Keys = 2; NoPassword = 0; Unread = 1; Said = '2 clés copiées, 1 ordinateur non lu'; Amber = $true }
        @{ Keys = 1; NoPassword = 1; Unread = 2; Said = '1 clé copiée, sans mot de passe (droits insuffisants), 2 ordinateurs non lus'; Amber = $true }
    ) {
        Copy-BitLockerKeyText $script:Button 'ORD-09 …' $Keys $NoPassword $Unread
        $script:Clipboard | Should -BeExactly 'ORD-09 …'
        $script:Status.Text | Should -BeExactly $Said
        Test-Amber | Should -Be $Amber
        Should -Invoke Show-CopyFeedback -Times 1 -Exactly -ParameterFilter { $Copied }
    }

    It 'Copies nothing when no key was read, and says which computers were not' {
        Copy-BitLockerKeyText $script:Button 'ORD-09 : clés BitLocker non lues (Access is denied)' 0 0 1
        $script:Clipboard | Should -BeNullOrEmpty
        $script:Status.Text | Should -BeExactly 'Aucune clé copiée, 1 ordinateur non lu'
        Should -Invoke Show-CopyFeedback -Times 1 -Exactly -ParameterFilter { -not $Copied }
    }

    It 'Leaves amber once a later copy lacks nothing' {
        Copy-BitLockerKeyText $script:Button 'ORD-09 …' 2 1 0
        Test-Amber | Should -BeTrue
        Copy-BitLockerKeyText $script:Button 'ORD-09 …' 2 0 0
        Test-Amber | Should -BeFalse
        $script:Status.Text | Should -BeExactly '2 clés copiées'
    }

    It 'Says in Supprimer des clés BitLocker which ticked keys were copied without their password (Remove-BitLockerKey)' {
        # The main script's Show-Dialog, which loads only with the window: what it was given.
        function Show-Dialog { param($Title, $Heading, $Message, $MessageName, $Icon, $Tone, $Content, $Details, $OkText, [switch]$CancelIsDefault, $Owner, $State, $OnOk) $script:Content = $Content }
        # This account may read one key's recovery password, not the other's.
        $unreadable = New-TestKey '2024-03-02T11:05:00-05:00' 'A2E47C19-5D3B-4F60-B8E1-7C9A0D2F6E54' $script:VolumeC
        $unreadable.'msFVE-RecoveryPassword' = $null
        $rows = Get-TestRow @((New-TestKey '2026-01-15T09:30:00-05:00' '6F1C2E7A-0B9D-4C55-9E3B-1D2A4F8B7C61' $script:VolumeC), $unreadable)
        foreach ($row in $rows) { $row.Selected = $true }
        Remove-BitLockerKey @{ Rows = $rows; Window = $null }
        $copy = [System.Windows.LogicalTreeHelper]::FindLogicalNode($script:Content, 'dialog_keys_copy')
        $copy.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $script:Clipboard | Should -BeLike '*ID A2E47C19-*non lisible (droits insuffisants)'
        $script:Status = $copy.CommandParameter.Status
        $script:Status.Text | Should -BeExactly '2 clés copiées, dont 1 sans mot de passe (droits insuffisants)'
        Test-Amber | Should -BeTrue
    }
}

Describe 'The DC the keys are read and deleted on: the one Propriétés counts them on' {
    BeforeEach {
        $script:DomainCache['demo.local'] = @{ Pdc = 'dc1.demo.local'; Policy = $null; PdcDown = $null; PdcProblem = $null; Fallback = $null }
        $script:WriteProgress = @{}
        $script:Asked = [System.Collections.Generic.List[string]]::new()
        $script:Down = @()
        Mock Get-DomainFallback { 'dc2.demo.local' }
        Mock Remove-ADObject {
            $script:Asked.Add("$Server $Identity")
            if ($Server -in $script:Down) { throw "Unable to contact the server ($Server)" }
        }
        Mock Get-ADObject {
            $script:Asked.Add("$Server $SearchBase")
            if ($Server -in $script:Down) { throw "Unable to contact the server ($Server)" }
        }
        $script:Two = @('CN=1', 'CN=2' | ForEach-Object { [pscustomobject]@{ ComputerName = 'ORD-50'; Domain = 'demo.local'; DistinguishedName = $_ } })
    }
    AfterEach { $script:WriteProgress = $null }

    It 'is the PDC, for a deletion' {
        Remove-BitLockerKeyList $script:Two
        $script:Asked | Should -Be @('dc1.demo.local CN=1', 'dc1.demo.local CN=2')
        @($script:WriteProgress[0, 1] | ForEach-Object { $_.Problem }) | Should -Be @($null, $null)
    }

    It 'is the PDC, for the window' {
        $read = Read-BitLockerRow $script:Two
        $script:Asked | Should -Be @('dc1.demo.local CN=1', 'dc1.demo.local CN=2')
        $read.Failed | Should -BeNullOrEmpty
        $read.Missing | Should -Be @('ORD-50', 'ORD-50')
    }

    It 'is the one found in its place when the PDC is down, asked only once: <Case>' -ForEach @(
        @{ Case = 'a deletion'; Run = { Remove-BitLockerKeyList $script:Two } }
        @{ Case = 'the window'; Run = { Read-BitLockerRow $script:Two } }
    ) {
        $script:Down = @('dc1.demo.local')
        $null = & $Run
        $script:Asked | Should -Be @('dc1.demo.local CN=1', 'dc2.demo.local CN=1', 'dc2.demo.local CN=2')
        $script:DomainCache['demo.local'].Fallback | Should -BeExactly 'dc2.demo.local'
    }

    It 'says why a key was refused, and goes on to the next' {
        Mock Remove-ADObject { if ($Identity -eq 'CN=1') { throw 'Access is denied' } }
        Remove-BitLockerKeyList $script:Two
        $script:WriteProgress[0].Problem | Should -BeExactly 'Access is denied'
        $script:WriteProgress[1].Problem | Should -BeNullOrEmpty
    }
}

Describe 'A deletion that can''t start (Start-BitLockerRemoval)' {
    It 'Says so in a dialog, and the keys can be deleted again: <Case>' -ForEach @(
        @{ Case = 'an error'; Start = { throw 'plus de mémoire' }; Reason = 'plus de mémoire' }
        @{ Case = 'the same key being deleted'; Start = { $false }; Reason = 'suppression déjà en cours' }
    ) {
        function Show-Dialog { param($Title, $Icon, $Tone, $Message, $Owner) $script:Said = $Message }
        $script:Said = $null
        Mock Start-ADWrite $Start
        Mock Update-BitLockerFooter { }
        $state = @{ Removing = $false; Window = $null }
        Start-BitLockerRemoval $state @([pscustomobject]@{ Domain = 'demo.local'; DistinguishedName = 'CN=1,CN=ORD-50,DC=demo,DC=local' })
        $script:Said | Should -BeExactly "Clés BitLocker non supprimées : $Reason"
        $state.Removing | Should -BeFalse
    }
}

# Data from AD or a workstation in Repère's XAML and in the files it writes: a value never becomes markup (a markup
# extension can open a file of its choosing as the window is built), an icon or a wildcard; an export never fails on
# what a name holds. Nothing here starts a process or reaches the network: harmless objects (a Type, a local file that
# doesn't exist) stand for what an attacker would use.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $script:Ns = 'xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"'

    function Get-InnermostMessage($Exception) {
        while ($Exception.InnerException) { $Exception = $Exception.InnerException }
        $Exception.Message
    }

    function New-TestDetail([hashtable]$User = @{}) {
        # What Read-UserDetail returns (as tests/Unit/UserDetails.Tests.ps1 makes it), with $User's values.
        $properties = [ordered]@{
            Enabled = $true; LockedOut = $false; AccountLockoutTime = $null; AccountExpirationDate = $null; badPwdCount = 0
            LastBadPasswordAttempt = $null; LastLogonDate = $null; whenCreated = $null; whenChanged = $null; PasswordLastSet = $null
            DisplayName = $null; GivenName = $null; Surname = $null; SamAccountName = $null; UserPrincipalName = $null; mail = $null
            EmployeeID = $null; Description = $null; Title = $null; Department = $null; Company = $null; Office = $null; Manager = $null
            OfficePhone = $null; MobilePhone = $null; HomeDirectory = $null; HomeDrive = $null; ProfilePath = $null; ScriptPath = $null
        }
        foreach ($key in $User.Keys) { $properties[$key] = $User[$key] }
        @{ User = [pscustomobject]$properties; Row = [pscustomobject]@{ Password = 'Expire dans 40 jours'; PasswordTone = $null }; Policy = $null }
    }

    # Show-Dialog is the main script's (loaded only with the window): what it was given.
    function Show-Dialog {
        param($Title, $Heading, $Message, $MessageName, $Icon, $Tone, $Content, $Details, $DetailsLabel, $OkText,
              [switch]$CancelIsDefault, $Owner, $State, $OnOk)
        $script:Dialog = @{ Title = $Title; Message = $Message; Content = $Content; Details = $Details }
    }
}

Describe 'ConvertTo-XamlValue: a value that starts with a carriage return' {
    # XAML drops the leading CR (&#13;) before it looks for a markup extension, so « CR{…} » would be one: it needs the
    # {} escape as much as « {…} ».
    It 'Keeps « CR{x:Type Button} » as text, not a markup extension' {
        $value = ConvertTo-XamlValue "`r{x:Type Button}"
        $block = [System.Windows.Markup.XamlReader]::Parse("<TextBlock $script:Ns Tag=`"$value`"/>")
        $block.Tag | Should -BeOfType [string]
        $block.Tag | Should -BeLike '*{x:Type Button}'
    }

    It "Doesn't let a user's own telephone number (SELF-writable) make Propriétés open a file of its choosing" {
        # A domain user can write their own telephoneNumber (Personal-Information). ColorConvertedBitmap opens its colour
        # profile at the URI given, when the XAML is parsed: a file://host/share/… URI is an SMB connection with the
        # technician's credentials. Here, a local file that doesn't exist.
        $uri = ([uri](Join-Path $TestDrive 'probe.icc')).AbsoluteUri
        $phone = "`r{ColorConvertedBitmap $uri $uri $uri}"
        $rows = (Get-UserDetailSection (New-TestDetail @{ OfficePhone = $phone }))['Organisation']
        $xaml = "<Grid $script:Ns><Grid.Resources><Style x:Key=`"Txt.Muted`" TargetType=`"TextBlock`"/><Style x:Key=`"Txt.Faint`" TargetType=`"TextBlock`"/>" +
                "<Style x:Key=`"Btn.Mini`" TargetType=`"Button`"/></Grid.Resources>$(Get-DetailRowsXaml $rows)</Grid>"
        $problem = $null
        $grid = $null
        try { $grid = [System.Windows.Markup.XamlReader]::Parse($xaml) } catch { $problem = Get-InnermostMessage $_.Exception }
        $problem | Should -BeNullOrEmpty
        $grid.FindName('user_detail_phone').Text | Should -BeLike '*{ColorConvertedBitmap*'
    }
}

Describe 'Remove-BitLockerKey: the warning about a disk''s newest key' {
    # The text goes through Expand-Icon: a computer's name (its cn, chosen by whoever created it) with {{icon:…}} in it
    # would become an icon's XAML inside the attribute, and the confirmation couldn't be built.
    It 'Asks to confirm the deletion of a key of a computer named PC{{icon:key}}' {
        $script:Dialog = $null
        $row = [pscustomobject]@{ Selected = $true; Latest = $true; ComputerName = 'PC{{icon:key}}'; DateLabel = '2026-11-01'; KeyId = 'ABCD1234'; Password = '111111-222222'; Readable = $true }
        $state = @{ Rows = [System.Collections.Generic.List[object]]@($row); Window = $null; Removing = $false }
        { Remove-BitLockerKey $state } | Should -Not -Throw
        # The warning first, then the keys' label with Copier les clés.
        $script:Dialog.Content.Children[0].Child.Text | Should -BeLike '*PC{{icon:key}}*'
    }

    It 'Shows the keys by their date and ID, never their recovery password, which Copier les clés copies' {
        $script:Dialog = $null
        $row = [pscustomobject]@{ Selected = $true; Latest = $false; ComputerName = 'ORD-09'; DateLabel = '2024-03-02'; KeyId = 'A2E47C19-5D3B'; Password = '207152-660011'; Readable = $true }
        $state = @{ Rows = [System.Collections.Generic.List[object]]@($row); Window = $null; Removing = $false }
        Remove-BitLockerKey $state
        $script:Dialog.Details | Should -BeExactly 'ORD-09  2024-03-02  ID A2E47C19-5D3B'
        $script:Copied = $null
        Mock Set-SecretClipboard { $script:Copied = $Text; $true }
        Mock Show-CopyFeedback { }
        $button = $script:Dialog.Content.FindName('dialog_keys_copy')
        $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        $script:Copied | Should -BeExactly "ORD-09  2024-03-02  ID A2E47C19-5D3B`n  207152-660011"
        $script:Dialog.Content.FindName('dialog_keys_status').Text | Should -BeExactly '1 clé copiée'
    }
}

Describe 'Export-SpecsReport: a Documents folder with brackets in its path' {
    # Set-Content -Path would read [FR] as a wildcard, and the export would fail (or write where the pattern matches).
    It 'Writes the .json and .txt under « Documents [FR] »' {
        $folder = Join-Path $TestDrive 'Documents [FR]\PCSpecs'
        # The other paths are joined as usual: by the command itself, as Pester's mock answers to its name.
        $script:JoinPath = Get-Command Join-Path -CommandType Cmdlet
        Mock Join-Path { & $script:JoinPath @PesterBoundParameters }
        Mock Join-Path -ParameterFilter { $ChildPath -eq 'PCSpecs' } -MockWith { $folder }.GetNewClosure()
        Mock Format-PCSpecReport { 'rapport' }
        $state = @{
            Last = [pscustomobject]@{ General = [pscustomobject]@{ ComputerName = 'PC-01' }; Timestamp = [datetime]'2026-11-29 10:00' }
            Computer = [pscustomobject]@{ ComputerName = 'PC-01' }; LastExport = $null; Job = $null; SccmRead = $null
            Controls = @{ spec_open_folder = [pscustomobject]@{ Visibility = 'Collapsed' }; spec_status = [pscustomobject]@{ Text = '' } }
        }
        Export-SpecsReport $state
        $state.Controls['spec_status'].Text | Should -BeLike 'Exporté*'
        @(Get-ChildItem -LiteralPath $folder -Filter 'PC-01_*').Count | Should -Be 2
    }
}

Describe 'Export-GroupCompare: a user whose login is a column''s header' {
    # The users' labels are the CSV's headers, beside « Groupe » and « Domaine »: a login « groupe » must not be taken
    # for a duplicate key (keys ignore case).
    It 'Exports the comparison of « groupe » and jbertrand' {
        $script:Dialog = $null
        $path = Join-Path $TestDrive 'compare.csv'
        $entry = [pscustomobject]@{ Name = 'Comptabilité'; Domain = 'demo.local'; A = 'Directe'; B = $null }
        $window = [System.Windows.Window]::new()
        $window.Tag = @{
            Views = @{ A = @([pscustomobject]@{ Entry = $entry }); Both = @(); B = @() }
            RowA = [pscustomobject]@{ Login = 'groupe' }; RowB = [pscustomobject]@{ Login = 'jbertrand' }; LabelA = 'groupe'; LabelB = 'jbertrand'
            Status = [pscustomobject]@{ Text = ''; ToolTip = $null }
        }
        # REPERE_EXPORT_PATH counts with the fake AD only (Get-TestHook).
        $saved = $env:REPERE_EXPORT_PATH
        $env:REPERE_EXPORT_PATH = $path
        $script:useFakeAD = $true
        try { Export-GroupCompare $window }
        finally { $env:REPERE_EXPORT_PATH = $saved; $script:useFakeAD = $false }
        $(if ($script:Dialog) { $script:Dialog.Message }) | Should -BeNullOrEmpty
        Test-Path -LiteralPath $path | Should -BeTrue
    }
}

# The secrets' lifecycle: a password shown in plain text copies as a secret (out of the clipboard history, cleared
# after a minute), and Propriétés never reads a LAPS password. The real clipboard is never written: Set-SecretClipboard
# is replaced by a recorder, and WPF's own copy is cancelled (DataObject.Copying) before it reaches the clipboard, and
# counted.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD

    # The styles the dialogs' XAML names (StaticResource), as Initialize-Theme gives them to the application.
    $app = [System.Windows.Application]::Current
    if (-not $app) { $app = [System.Windows.Application]::new() }
    if (-not $app.Resources.Contains('Field')) { $app.Resources = [System.Windows.Markup.XamlReader]::Parse($script:SharedResources) }

    # What would go to the clipboard as a secret, recorded instead (Background.ps1's, replaced after it loaded).
    $script:Secrets = [System.Collections.Generic.List[string]]::new()
    function Set-SecretClipboard([string]$Text) { $script:Secrets.Add($Text); $true }
    function Show-CopyFeedback { }
    # The main script's (not loaded here), as it is there.
    function ConvertTo-Visibility([bool]$Visible) { if ($Visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed } }

    # The dialog the password is shown in, kept rather than shown.
    $script:DialogContent = $null
    function Show-Dialog { param([string]$Title, [string]$Heading, [string]$Message, [string]$Icon, [string]$Tone, $Content, $Owner) $script:DialogContent = $Content }

    $script:NativeCopies = [System.Collections.Generic.List[string]]::new()
    function Invoke-TestCopy([System.Windows.Controls.TextBox]$Box) {
        # Ctrl+C (and the context menu's Copier: the same ApplicationCommands.Copy) on $Box. WPF's own copy, which would
        # leave the text in Windows' clipboard history and send it to the user's other devices, is cancelled here
        # before it writes the clipboard, and counted.
        $handler = [System.Windows.DataObjectCopyingEventHandler]{ param($sender, $e) $script:NativeCopies.Add([string]$sender.SelectedText); $e.CancelCommand() }
        [System.Windows.DataObject]::AddCopyingHandler($Box, $handler)
        try { [System.Windows.Input.ApplicationCommands]::Copy.Execute($null, $Box) }
        finally { [System.Windows.DataObject]::RemoveCopyingHandler($Box, $handler) }
    }
}

Describe 'a reset password, shown, copies with Ctrl+C outside Set-SecretClipboard' {
    BeforeEach {
        $script:Secrets.Clear()
        $script:NativeCopies.Clear()
    }

    It 'Mot de passe réinitialisé: Ctrl+C on the shown password copies it as a secret, never through WPF''s own copy' {
        Show-NewPassword ([pscustomobject]@{ Name = 'Marc Durand'; Login = 'mdurand' }) 'Tigre-Lapin-Phare-42' $true @() $null
        $box = $script:DialogContent.FindName('user_new_password')
        $show = $script:DialogContent.FindName('user_new_password_show')
        $show.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, $show))
        # The eye shows it, to read out or select (Set-NewPasswordShown).
        $box.Text | Should -BeExactly 'Tigre-Lapin-Phare-42'
        $box.SelectAll()
        Invoke-TestCopy $box
        $script:NativeCopies | Should -HaveCount 0 -Because 'WPF''s own copy leaves the password in the clipboard history (Win+V), syncs it to the cloud clipboard, and never clears it'
        $script:Secrets | Should -Be @('Tigre-Lapin-Phare-42')
    }

    It 'Paramètres › Mots de passe: the default password, shown by its eye, copies as a secret too' {
        $root = [System.Windows.Markup.XamlReader]::Parse(@'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <PasswordBox x:Name="value"/><TextBox x:Name="text" Visibility="Collapsed"/><Button x:Name="show"/><Button x:Name="hide"/>
</StackPanel>
'@)
        $eye = Register-PasswordEye $root.FindName('value') $root.FindName('text') $root.FindName('show') $root.FindName('hide')
        $root.FindName('value').Password = 'Accueil-Temporaire-2026'
        Set-PasswordShown $eye $true
        $eye.Text.Text | Should -BeExactly 'Accueil-Temporaire-2026'
        $eye.Text.SelectAll()
        Invoke-TestCopy $eye.Text
        $script:NativeCopies | Should -HaveCount 0 -Because 'the same default password is given for every reset: WPF''s own copy keeps it in the clipboard history'
    }
}

Describe 'Propriétés of a computer reads its LAPS password from AD without showing it' {
    It 'Read-ComputerDetail asks AD for no LAPS password attribute (-Properties * returns the readable confidential ones)' {
        $script:Asked = [System.Collections.Generic.List[string]]::new()
        # The fake AD's own command, called as is: Pester's mock also answers its module-qualified name.
        $script:FakeGetADComputer = Get-Command -Name Get-ADComputer -Module FakeAD
        Mock Get-ADComputer { $script:Asked.Add("$($Identity)|$($Properties -join ',')"); & $script:FakeGetADComputer -Server $Server -Identity $Identity -Properties $Properties }
        $dn = 'CN=ORD-04,OU=Communs-Kiosques,OU=Kiosques,DC=demo,DC=local'
        $detail = Read-ComputerDetail ([pscustomobject]@{ Name = 'ORD-04'; Domain = 'demo.local'; DistinguishedName = $dn; Computer = $null }) 'demo.local'
        $detail.Laps.Kind | Should -BeExactly 'LAPS hérité'
        $secretAttributes = '*', 'ms-Mcs-AdmPwd', 'msLAPS-Password', 'msLAPS-EncryptedPassword', 'msLAPS-EncryptedDSRMPassword', 'msLAPS-EncryptedPasswordHistory'
        $asking = @($script:Asked | Where-Object { @(($_ -split '\|', 2)[1] -split ',' | Where-Object { $_ -in $secretAttributes }).Count })
        $asking | Should -HaveCount 0 -Because 'with the AD module, -Properties * returns ms-Mcs-AdmPwd and msLAPS-Password to whoever may read them: opening Propriétés then reads (and, with a SACL, audits as read) the LAPS password'
    }

    It 'Still says when a legacy LAPS password expires on a schema without Windows LAPS' {
        # The AD module refuses a property the schema doesn't have (an ArgumentException): asked again without it.
        $script:Asked = [System.Collections.Generic.List[string]]::new()
        Mock Get-ADComputer {
            $script:Asked.Add($Properties -join ',')
            if ($Properties -contains 'msLAPS-PasswordExpirationTime') { throw [System.ArgumentException]::new('One or more properties are invalid.', 'msLAPS-PasswordExpirationTime') }
            [pscustomobject]@{ Name = 'ORD-09'; DistinguishedName = $Identity; Enabled = $true; MemberOf = @(); PrimaryGroupID = 515; 'ms-Mcs-AdmPwdExpirationTime' = (Get-Date).AddDays(5).ToFileTime() }
        }
        Mock Get-ADObject { }
        Mock Read-TokenGroup { @() }
        Mock Get-ObjectGroup { }
        $dn = 'CN=ORD-09,OU=Postes,DC=demo,DC=local'
        $detail = Read-ComputerDetail ([pscustomobject]@{ Name = 'ORD-09'; Domain = 'demo.local'; DistinguishedName = $dn; Computer = $null }) 'demo.local'
        $detail.Laps.Kind | Should -BeExactly 'LAPS hérité'
        $detail.Laps.Expires | Should -Not -BeNullOrEmpty
        @($script:Asked | Where-Object { $_ -split ',' -contains '*' }) | Should -HaveCount 0
    }
}

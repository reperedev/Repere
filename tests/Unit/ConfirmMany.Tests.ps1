# Activer, Désactiver and a group's Retirer… on several objects, without their window: what they ask before changing
# anything. One is enabled at once, several after a confirmation; above $TypeToConfirmAbove, their number is typed.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    # ComputerActions.ps1 loads only with the window: the functions alone, from their source.
    $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
    foreach ($name in 'Request-ComputerEnable', 'Request-ComputerDisable') {
        $definition = $actions.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $script:TypeToConfirmAbove = 3

    # What the window gives: the dialog kept, not shown, and the changes asked for.
    function Show-Dialog {
        param([string]$Title, [string]$Heading, [string[]]$Names, [string]$Message, [string]$Icon, [string]$Tone, [string]$OkText,
              [switch]$CancelIsDefault, [string]$TypeToConfirm, $Owner, [hashtable]$State, [scriptblock]$OnOk)
        $script:Asked = @{ Heading = $Heading; Names = $Names; Cancel = [bool]$CancelIsDefault; Typed = $TypeToConfirm; State = $State; OnOk = $OnOk }
    }
    function Set-ComputerEnabled($Computers, [bool]$Enabled, $Detail) { $script:Changed = @{ Names = @($Computers.ComputerName); Enabled = $Enabled } }
    function Set-UserEnabled($Rows, [bool]$Enabled) { $script:Changed = @{ Names = @($Rows.Name); Enabled = $Enabled } }
    function Get-PageSelection { , [object[]]$script:Selection }
    function Test-SelfAccount { $false }
    function Get-SensitiveDisableNote { }
    # The guard allows every computer.
    function Get-ComputerGuardNote { }
    function Start-ComputerGuard($Title, $Icon, $Computers, [scriptblock]$OnAllowed, $Owner, $Context) { & $OnAllowed @($Computers) @() $null $Context }

    function Invoke-TestAction([string]$Kind, [string]$Action, [int]$Count) {
        # The action on $Count objects it applies to, and one already so when enabling.
        $script:Asked = $script:Changed = $null
        $on = $Action -eq 'Disable'
        $script:Selection = @(1..$Count | ForEach-Object { [pscustomobject]@{ ComputerName = "Objet $_"; Name = "Objet $_"; Login = "o$_"; Domain = 'demo.local'; IsOn = $on; IsEnabled = $on } })
        if (-not $on) { $script:Selection += [pscustomobject]@{ ComputerName = 'Actif'; Name = 'Actif'; Login = 'actif'; Domain = 'demo.local'; IsOn = $true; IsEnabled = $true } }
        if ($Kind -eq 'utilisateurs') { if ($on) { Invoke-UserDisable } else { Invoke-UserEnable } }
        elseif ($on) { Request-ComputerDisable $script:Selection }
        else { Request-ComputerEnable $script:Selection }
    }
}

Describe 'Activer: <_>' -ForEach 'utilisateurs', 'ordinateurs' {
    BeforeAll { $kind = $_ }

    It 'Enables one at once' {
        Invoke-TestAction $kind 'Enable' 1
        $script:Asked | Should -BeNullOrEmpty
        $script:Changed.Names | Should -Be @('Objet 1')
        $script:Changed.Enabled | Should -BeTrue
    }

    It 'Asks before enabling several, with their names, Annuler by default' {
        Invoke-TestAction $kind 'Enable' 3
        $script:Changed | Should -BeNullOrEmpty
        $script:Asked.Heading | Should -BeExactly "Activer 3 $kind ?"
        $script:Asked.Names | Should -Be @('Objet 1', 'Objet 2', 'Objet 3')
        $script:Asked.Cancel | Should -BeTrue
        $script:Asked.Typed | Should -BeNullOrEmpty
        & $script:Asked.OnOk $script:Asked.State
        $script:Changed.Names | Should -Be @('Objet 1', 'Objet 2', 'Objet 3')
        $script:Changed.Enabled | Should -BeTrue
    }

    It 'Asks for their number above the limit' {
        Invoke-TestAction $kind 'Enable' 4
        $script:Asked.Typed | Should -BeExactly '4'
    }
}

Describe 'Désactiver: <_>' -ForEach 'utilisateurs', 'ordinateurs' {
    BeforeAll { $kind = $_ }

    It 'Asks for their number above the limit only' {
        Invoke-TestAction $kind 'Disable' 3
        $script:Asked.Heading | Should -BeExactly "Désactiver 3 $kind ?"
        $script:Asked.Typed | Should -BeNullOrEmpty
        Invoke-TestAction $kind 'Disable' 4
        $script:Asked.Typed | Should -BeExactly '4'
        $script:Changed | Should -BeNullOrEmpty
    }
}

Describe 'Remove-GroupMember' {
    It 'Asks for the number of members above the limit only: <Count>' -ForEach @(@{ Count = 3; Typed = '' }, @{ Count = 4; Typed = '4' }) {
        $picks = @(1..$Count | ForEach-Object { [pscustomobject]@{ IsChecked = $true; Tag = [pscustomobject]@{ Name = "Objet $_"; Kind = 'Ordinateur' } } })
        Remove-GroupMember @{ Row = [pscustomobject]@{ Name = 'GG-Test' }; Picks = $picks; Window = $null; Detail = @{ Group = [pscustomobject]@{ GroupCategory = 'Distribution' } } }
        $script:Asked.Heading | Should -BeExactly "Retirer $Count membres de GG-Test ?"
        $script:Asked.Typed | Should -BeExactly $Typed
    }
}

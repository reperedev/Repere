# Déplacer vers…: which OUs a domain offers (ComputerActions.ps1's Get-MoveTarget), never Domain Controllers, only those
# under -MoveRoots or the OUs chosen in Paramètres, each domain its own, even a child domain whose DNs end like its
# parent's. The dialog itself is tested by Test-RepereUI.ps1's Actions and MoveRootsLong sessions.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')

    # ComputerActions.ps1 loads only with the window: the functions alone, from their source.
    $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
    foreach ($name in 'Test-UnderDN', 'Get-MoveTarget') {
        $definition = $actions.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }

    function New-OuInfo([string]$DomainDN, [string[]]$OUs, [string]$Computers = "CN=Computers,$DomainDN") {
        # A domain's OUs as the OU cache keeps them (ComputerActions.ps1's $ouLoadScript).
        [pscustomobject]@{
            DomainDN = $DomainDN; Computers = $Computers; Error = $null
            OUs = @(foreach ($ou in $OUs) { [pscustomobject]@{ Name = ($ou -split ',')[0] -replace '^OU=', ''; DistinguishedName = "$ou,$DomainDN" } })
        }
    }

    $script:ouCache = @{
        'demo.local' = New-OuInfo 'DC=demo,DC=local' 'OU=Domain Controllers', 'OU=Postes', 'OU=Communs,OU=Postes', 'OU=Kiosques', 'OU=Serveurs'
        'nord.demo.local' = New-OuInfo 'DC=nord,DC=demo,DC=local' 'OU=Domain Controllers', 'OU=Postes', 'OU=Labo,OU=Postes'
    }
}

Describe 'Get-MoveTarget' {
    BeforeEach { $script:moveRootList = @() }

    It 'Offers every OU and the default computers container, never Domain Controllers' {
        $targets = @(Get-MoveTarget 'demo.local')
        $targets.DN | Should -Be 'OU=Postes,DC=demo,DC=local', 'OU=Communs,OU=Postes,DC=demo,DC=local', 'OU=Kiosques,DC=demo,DC=local', 'OU=Serveurs,DC=demo,DC=local', 'CN=Computers,DC=demo,DC=local'
        $targets[-1].Name | Should -BeExactly 'Computers'
    }

    It 'Offers only what is under the roots chosen, the roots included' {
        $script:moveRootList = @('OU=Postes,DC=demo,DC=local')
        @(Get-MoveTarget 'demo.local').DN | Should -Be 'OU=Postes,DC=demo,DC=local', 'OU=Communs,OU=Postes,DC=demo,DC=local'
    }

    It "Keeps each domain's roots to itself: a parent's root doesn't limit its child domain" {
        # The child's DNs end with « DC=demo,DC=local » too.
        $script:moveRootList = @('OU=Kiosques,DC=demo,DC=local')
        @(Get-MoveTarget 'nord.demo.local').DN | Should -Be 'OU=Postes,DC=nord,DC=demo,DC=local', 'OU=Labo,OU=Postes,DC=nord,DC=demo,DC=local', 'CN=Computers,DC=nord,DC=demo,DC=local'
        @(Get-MoveTarget 'demo.local').DN | Should -Be @('OU=Kiosques,DC=demo,DC=local')
    }

    It 'Offers them all with -All, as Paramètres lists them to choose from' {
        $script:moveRootList = @('OU=Postes,DC=demo,DC=local')
        @(Get-MoveTarget 'demo.local' -All) | Should -HaveCount 5
    }

    It 'Matches a root whatever its case' {
        $script:moveRootList = @('ou=kiosques,dc=demo,dc=local')
        @(Get-MoveTarget 'demo.local').DN | Should -Be @('OU=Kiosques,DC=demo,DC=local')
    }

    It 'Does not list the computers container twice when it is an OU of the list (redirected with redircmp)' {
        $script:ouCache['redirige.local'] = New-OuInfo 'DC=redirige,DC=local' 'OU=Postes', 'OU=Nouveaux,OU=Postes' 'OU=Nouveaux,OU=Postes,DC=redirige,DC=local'
        try { @(Get-MoveTarget 'redirige.local').DN | Should -Be 'OU=Postes,DC=redirige,DC=local', 'OU=Nouveaux,OU=Postes,DC=redirige,DC=local' }
        finally { $script:ouCache.Remove('redirige.local') }
    }

    It 'Takes an OU named like a part of another as another OU' {
        # « OU=Postes-Anciens » isn't under « OU=Postes ».
        $script:ouCache['nom.local'] = New-OuInfo 'DC=nom,DC=local' 'OU=Postes', 'OU=Postes-Anciens'
        $script:moveRootList = @('OU=Postes,DC=nom,DC=local')
        try { @(Get-MoveTarget 'nom.local').DN | Should -Be @('OU=Postes,DC=nom,DC=local') }
        finally { $script:ouCache.Remove('nom.local') }
    }
}

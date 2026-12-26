# The changes to many computers (ComputerActions.ps1's Invoke-ComputerWrite), on the fake AD, without the window: each
# computer changed in its own domain, one failure not stopping the others, a move refused for a protected computer, a
# DC that doesn't answer left for any DC of the domain, and each result in the change's progress. Then
# Start-ComputerWrite, which runs it in the background.
#   In the fake AD, ORD-07 is protected from accidental deletion, and the user may not change ORD-12 (DenyWrite).

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $env:REPERE_FAKEAD_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-write-tests-$PID.log"

    # ComputerActions.ps1 loads only with the window, and Test-SelfAccount is the main script's: the functions alone,
    # from their source. The rest (Test-ServerDown, Add-WriteProgress, Test-GroupRefusal) loads with LoadRepere.ps1.
    $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
    $main = Get-RepereScriptAst $script:RepereMainScript
    foreach ($function in @(
        @{ Ast = $actions; Name = 'Invoke-ComputerWrite' }, @{ Ast = $actions; Name = 'Remove-ComputerFromAD' },
        @{ Ast = $main; Name = 'Test-SelfAccount' }, @{ Ast = (Get-RepereScriptAst (Join-Path $script:RepereSource 'GroupsDialog.ps1')); Name = 'Get-DomainOfDN' })) {
        $definition = $function.Ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $function.Name }, $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $script:ComputerNotLeaf = @{ Pattern = 'leaf object|objet feuille'; Code = 8213 }

    function Get-TestComputer([string]$Name, [string]$Domain = 'demo.local') {
        # What Start-ComputerWrite gives each computer (ConvertTo-ReadComputer): its name, domain and DN.
        $base = ($Domain -split '\.' | ForEach-Object { "DC=$_" }) -join ','
        $computer = Get-ADComputer -Server $Domain -Filter "Name -eq '$Name'" -SearchBase $base
        [pscustomobject]@{ ComputerName = $Name; Domain = $Domain; DistinguishedName = [string]$computer.DistinguishedName }
    }

    function Get-Logged([string]$Command) {
        @(Read-FakeADLog | Where-Object Command -eq $Command)
    }
}

AfterAll {
    Clear-FakeADLog
    $env:REPERE_FAKEAD_LOG = $null
    $env:REPERE_FAKEAD_UNREACHABLE = $null
    $script:WriteProgress = $null
}

Describe 'Invoke-ComputerWrite: the change, one computer at a time' {
    BeforeEach {
        # Each test from the same AD: the changes are kept in the process.
        Import-RepereFakeAD
        Clear-FakeADLog
        $script:Self = @{ Computer = @('POSTE-TECH'); ComputerDN = ''; ComputerDomain = 'demo.local'; User = ''; UserDomain = '' }
    }

    It 'Disables and enables computers, each in its own domain' {
        $computers = (Get-TestComputer 'ORD-02'), (Get-TestComputer 'ORD-01' 'nord.demo.local')
        $write = Invoke-ComputerWrite 'Disable' $computers
        $write.Results | Should -HaveCount 2
        $write.Results | ForEach-Object { $_.Problem | Should -BeNullOrEmpty }
        foreach ($computer in $computers) { (Get-ADComputer -Server $computer.Domain -Identity $computer.DistinguishedName).Enabled | Should -BeFalse }
        @(Get-Logged 'Disable-ADAccount').Server | Should -Be 'demo.local', 'nord.demo.local'

        $null = Invoke-ComputerWrite 'Enable' $computers
        foreach ($computer in $computers) { (Get-ADComputer -Server $computer.Domain -Identity $computer.DistinguishedName).Enabled | Should -BeTrue }
    }

    It 'Sets a description, and clears it when the new one is empty' {
        $computer = Get-TestComputer 'ORD-02'
        $null = Invoke-ComputerWrite 'Description' @($computer) 'Salle 3, poste du fond'
        (Get-ADComputer -Server demo.local -Identity $computer.DistinguishedName -Properties Description).Description | Should -BeExactly 'Salle 3, poste du fond'

        $write = Invoke-ComputerWrite 'Description' @($computer) ''
        $write.Results[0].Problem | Should -BeNullOrEmpty
        (Get-ADComputer -Server demo.local -Identity $computer.DistinguishedName -Properties Description).Description | Should -BeNullOrEmpty
        # Cleared, not set to an empty text, which AD refuses.
        @(Get-Logged 'Set-ADComputer')[-1].Clear | Should -Be 'Description'
    }

    It 'Moves a computer, and refuses one protected from accidental deletion without trying' {
        $target = 'OU=Communs,OU=Postes,DC=demo,DC=local'
        $write = Invoke-ComputerWrite 'Move' @((Get-TestComputer 'ORD-07'), (Get-TestComputer 'ORD-02')) $target
        $write.Results[0].Problem | Should -BeExactly 'protégé contre la suppression accidentelle, non déplacé'
        $write.Results[1].Problem | Should -BeNullOrEmpty
        @(Get-Logged 'Move-ADObject').Identity | Should -Be @('CN=ORD-02,OU=Postes,DC=demo,DC=local')
        (Get-TestComputer 'ORD-02').DistinguishedName | Should -BeExactly "CN=ORD-02,$target"
        (Get-TestComputer 'ORD-07').DistinguishedName | Should -BeExactly 'CN=ORD-07,OU=Postes,DC=demo,DC=local'
    }

    It "Goes on to the next computer when AD refuses one, saying why" {
        $write = Invoke-ComputerWrite 'Move' @((Get-TestComputer 'ORD-12'), (Get-TestComputer 'ORD-02')) 'OU=Communs,OU=Postes,DC=demo,DC=local'
        $write.Results[0].Problem | Should -BeLike 'Insufficient access rights*'
        $write.Results[1].Problem | Should -BeNullOrEmpty
    }

    It 'Deletes a computer and counts the objects it held' {
        # ORD-09 holds BitLocker recovery information, deleted with it.
        $computer = Get-TestComputer 'ORD-09'
        $held = @(Get-ADObject -Server demo.local -Filter '*' -SearchBase $computer.DistinguishedName -SearchScope OneLevel).Count
        $held | Should -BeGreaterThan 0
        $write = Invoke-ComputerWrite 'Remove' @($computer)
        $write.Results[0].Problem | Should -BeNullOrEmpty
        $write.Results[0].Children | Should -Be $held
        @(Get-ADComputer -Server demo.local -Filter "Name -eq 'ORD-09'") | Should -HaveCount 0
    }

    It 'Says how many of the objects it held were removed before one that couldn''t be: they stay removed (<Said>)' -ForEach @(
        @{ FailAt = 1; Said = 'Access is denied' }
        @{ FailAt = 2; Said = 'Access is denied (1 objet enfant déjà supprimé)' }
        @{ FailAt = 3; Said = 'Access is denied (2 objets enfants déjà supprimés)' }
    ) {
        # ORD-09 holds three BitLocker keys; AD refuses to delete the one at $FailAt.
        $script:FailAt = $FailAt
        $script:Tried = 0
        Mock Remove-ADObject { if (++$script:Tried -eq $script:FailAt) { throw [System.Exception]::new('Access is denied') } }
        $computer = Get-TestComputer 'ORD-09'
        (Invoke-ComputerWrite 'Remove' @($computer)).Results[0].Problem | Should -BeLike "impossible de supprimer l'objet * qu'il contient, ordinateur non supprimé : $Said"
        Should -Invoke Remove-ADObject -Times $FailAt -Exactly
        @(Get-ADComputer -Server demo.local -Filter "Name -eq 'ORD-09'") | Should -HaveCount 1
    }

    It 'Says how many of the objects it held are gone when the computer itself then can''t be deleted' {
        $script:Tried = 0
        Mock Remove-ADComputer {
            if (++$script:Tried -eq 1) { throw [System.Exception]::new('The directory service can perform the requested operation only on a leaf object') }
            throw [System.Exception]::new('Access is denied')
        }
        Mock Remove-ADObject { }
        $write = Invoke-ComputerWrite 'Remove' @((Get-TestComputer 'ORD-09'), (Get-TestComputer 'ORD-02'))
        $write.Results[0].Problem | Should -BeExactly 'Access is denied (3 objets enfants déjà supprimés)'
        # Counted for each computer.
        $write.Results[1].Problem | Should -BeExactly 'Access is denied'
    }

    It 'Still tries another DC when the first stops answering before the last delete, and says what the first removed if that fails too' {
        $script:Tried = 0
        Mock Remove-ADComputer {
            if (++$script:Tried -eq 1) { throw [System.Exception]::new('The directory service can perform the requested operation only on a leaf object') }
            if ($Server -eq 'dc1.demo.local') { throw [System.Exception]::new('Unable to contact the server.') }
            throw [System.Exception]::new('Access is denied')
        }
        Mock Remove-ADObject { }
        $write = Invoke-ComputerWrite 'Remove' @(Get-TestComputer 'ORD-09') $null 'dc1.demo.local'
        Should -Invoke Remove-ADComputer -Times 1 -Exactly -ParameterFilter { $Server -eq 'demo.local' }
        $write.Results[0].Problem | Should -BeExactly 'Access is denied (3 objets enfants déjà supprimés)'
    }

    It "Doesn't delete without knowing which computer is its own" {
        $script:Self = $null
        $write = Invoke-ComputerWrite 'Remove' @(Get-TestComputer 'ORD-02')
        $write.Results[0].Problem | Should -BeExactly "l'ordinateur où Repère est ouvert inconnu, non supprimé"
        @(Get-ADComputer -Server demo.local -Filter "Name -eq 'ORD-02'") | Should -HaveCount 1
    }
}

Describe 'Invoke-ComputerWrite: the DC it writes to' {
    BeforeEach {
        Import-RepereFakeAD
        Clear-FakeADLog
    }

    AfterEach { $env:REPERE_FAKEAD_UNREACHABLE = $null }

    It "Writes to the DC it's given (the one a Propriétés reads from)" {
        $null = Invoke-ComputerWrite 'Description' @(Get-TestComputer 'ORD-02') 'Accueil' 'dc1.demo.local'
        @(Get-Logged 'Set-ADComputer').Server | Should -Be @('dc1.demo.local')
    }

    It "Falls back to any DC of the domain when that DC doesn't answer" {
        $env:REPERE_FAKEAD_UNREACHABLE = 'dc1.demo.local'
        $write = Invoke-ComputerWrite 'Description' @(Get-TestComputer 'ORD-02') 'Accueil' 'dc1.demo.local'
        $write.Results[0].Problem | Should -BeNullOrEmpty
        @(Get-Logged 'Set-ADComputer').Server | Should -Be 'dc1.demo.local', 'demo.local'
        (Get-ADComputer -Server demo.local -Identity (Get-TestComputer 'ORD-02').DistinguishedName -Properties Description).Description | Should -BeExactly 'Accueil'
    }

    It 'Tries no other DC when the DC answered with a refusal' {
        $write = Invoke-ComputerWrite 'Move' @(Get-TestComputer 'ORD-12') 'OU=Communs,OU=Postes,DC=demo,DC=local' 'dc1.demo.local'
        $write.Results[0].Problem | Should -BeLike 'Insufficient access rights*'
        @(Get-Logged 'Move-ADObject') | Should -HaveCount 1
    }

    It 'Has nothing to fall back on when the domain itself is down' {
        # Read before the domain goes down.
        $computer = Get-TestComputer 'ORD-02'
        $env:REPERE_FAKEAD_UNREACHABLE = 'demo.local'
        $write = Invoke-ComputerWrite 'Disable' @($computer)
        $write.Results[0].Problem | Should -BeLike 'Unable to contact the server*'
        @(Get-Logged 'Disable-ADAccount') | Should -HaveCount 1
    }
}

Describe 'Invoke-ComputerWrite: its progress, for a DC that stops answering before the end' {
    BeforeEach {
        Import-RepereFakeAD
        $script:WriteProgress = [hashtable]::Synchronized(@{})
    }

    AfterEach { $script:WriteProgress = $null }

    It 'Puts each computer''s result in the progress, by its index, as it goes' {
        $write = Invoke-ComputerWrite 'Move' @((Get-TestComputer 'ORD-07'), (Get-TestComputer 'ORD-02')) 'OU=Communs,OU=Postes,DC=demo,DC=local'
        $script:WriteProgress.Keys | Sort-Object | Should -Be 0, 1
        $script:WriteProgress[0].Problem | Should -BeExactly $write.Results[0].Problem
        $script:WriteProgress[1].Problem | Should -BeNullOrEmpty
    }
}

Describe 'Start-ComputerWrite, in the background: tracked as the other changes are' {
    BeforeAll {
        # The page's and the main script's, not loaded here.
        foreach ($name in 'Start-ComputerWrite', 'Complete-ComputerWrite', 'ConvertTo-ReadComputer') {
            $definition = $actions.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            . ([scriptblock]::Create($definition.Extent.Text))
        }
        $script:Reports = [System.Collections.Generic.List[string]]::new()
        function Show-ActionReport([string[]]$Lines, [string]$Title, $Owner, [string]$Many, [string[]]$Outcome) { $script:Reports.Add("$Title | $($Lines -join ' | ')") }
        function Complete-ComputerDetailChange($State, [string[]]$Lines) { $script:Reports.Add("$($State.Name) | $($Lines -join ' | ')") }
        function Update-ChangedRow {}
        function Wait-ComputerChange {
            for ($i = 0; $i -lt 300 -and @($script:BackgroundReadList | Where-Object { -not $_.Handle.IsCompleted }).Count; $i++) { Start-Sleep -Milliseconds 50 }
            Complete-BackgroundRead
        }
        $script:Line = { param($computer, $result, $value) "✔ $($computer.ComputerName) $value" }
        # Before the pool, whose runspaces keep the AD they find as they open.
        Import-RepereFakeAD
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $state.ImportPSModule((Join-Path $script:RepereSource 'FakeAD\FakeAD.psm1'))
        $script:rowBuilderScript = $script:LanguageScript
        $script:searchPool = [runspacefactory]::CreateRunspacePool(1, 2, $state, $Host)
        $script:searchPool.Open()
        $script:win = [pscustomobject]@{ Cursor = $null }
        $script:search = @{ Dialogs = 0 }
    }

    AfterAll {
        $script:searchPool.Dispose()
        $script:searchPool = $null
    }

    BeforeEach {
        $script:Self = @{ Computer = @('POSTE-TECH'); ComputerDN = ''; ComputerDomain = 'demo.local'; User = ''; UserDomain = '' }
        $script:Reports.Clear()
        $script:DomainCache.Clear()
    }

    AfterEach {
        $env:REPERE_FAKEAD_SLOW = $null
        $script:WriteTimeoutFirst = 45
        $script:WriteTimeoutEach = 5
        foreach ($read in @($script:BackgroundStopping)) { $null = $read.Handle.AsyncWaitHandle.WaitOne(10000) }
        Complete-BackgroundRead
        $script:ADWrites.Clear()
    }

    It 'Holds a key per computer while it runs, says no to the same change and to Activer against Désactiver, then reports' {
        $computers = (Get-TestComputer 'ORD-02'), (Get-TestComputer 'ORD-07')
        $env:REPERE_FAKEAD_SLOW = 'demo.local=500'
        Start-ComputerWrite 'Disable' $computers $false 'Désactiver' $script:Line
        $script:ADWrites.Count | Should -Be 2
        $script:search.Dialogs | Should -Be 1
        $reads = $script:BackgroundReadList.Count
        Start-ComputerWrite 'Disable' $computers $false 'Désactiver' $script:Line
        Start-ComputerWrite 'Enable' $computers $true 'Activer' $script:Line
        $script:BackgroundReadList.Count | Should -Be $reads
        Wait-ComputerChange
        $no = "une modification est déjà en cours, celle-ci n'est pas faite"
        $script:Reports | Should -Be @(
            "Désactiver | ✖ ORD-02 : $no | ✖ ORD-07 : $no", "Activer | ✖ ORD-02 : $no | ✖ ORD-07 : $no", 'Désactiver | ✔ ORD-02 False | ✔ ORD-07 False'
        )
        $script:ADWrites.Count | Should -Be 0
        $script:search.Dialogs | Should -Be 0
        $script:win.Cursor | Should -BeNullOrEmpty
    }

    It 'Changes the free computers of a selection, and says which one was left out, with its other lines' {
        $busy, $free = (Get-TestComputer 'ORD-02'), (Get-TestComputer 'ORD-07')
        $null = $script:ADWrites.Add((Get-UserWriteKey 'Disable' $busy))
        Start-ComputerWrite 'Disable' @($busy, $free) $false 'Désactiver' $script:Line @('✔ ORD-05 (déjà fait)')
        Wait-ComputerChange
        $script:Reports | Should -Be @("Désactiver | ✔ ORD-05 (déjà fait) | ✖ ORD-02 : une modification est déjà en cours, celle-ci n'est pas faite | ✔ ORD-07 False")
    }

    It 'Says why for one AD refuses, and gives a deletion the objects it held' {
        Start-ComputerWrite 'Remove' @((Get-TestComputer 'ORD-09'), (Get-TestComputer 'ORD-07')) $null 'Supprimer' { param($computer, $result) "✔ $($computer.ComputerName) $($result.Children)" }
        Wait-ComputerChange
        $script:Reports[0] | Should -BeLike 'Supprimer | ✔ ORD-09 3 | ✖ ORD-07 : *'
    }

    It 'Writes on the DC a Propriétés reads from, looked up in the background, and keeps it' {
        $computer = Get-TestComputer 'ORD-02'
        Clear-FakeADLog
        Start-ComputerWrite 'Description' @($computer) 'Accueil' 'Modifier' $script:Line -Detail @{ Name = 'Propriétés' }
        $script:DomainCache.Count | Should -Be 0
        Wait-ComputerChange
        $script:Reports | Should -Be @('Propriétés | ✔ ORD-02 Accueil')
        @(Get-Logged 'Set-ADComputer').Server | Should -Be @('dc1.demo.local')
        $script:DomainCache['demo.local'].Pdc | Should -BeExactly 'dc1.demo.local'
    }

    It 'Says ⚠ only for the computers whose change is not known when the DC stops answering' {
        $computers = (Get-TestComputer 'ORD-01' 'nord.demo.local'), (Get-TestComputer 'ORD-02')
        $script:WriteTimeoutFirst = 2
        $script:WriteTimeoutEach = 0
        $env:REPERE_FAKEAD_SLOW = 'demo.local=8000'
        Start-ComputerWrite 'Description' $computers 'Accueil' 'Modifier' $script:Line
        $read = $script:BackgroundReadList[$script:BackgroundReadList.Count - 1]
        for ($i = 0; $i -lt 300 -and -not ((Test-ReadTimedOut $read) -and $read.Context.Progress.Count); $i++) { Start-Sleep -Milliseconds 50 }
        Complete-BackgroundRead
        $script:Reports[0] | Should -BeLike 'Modifier | ✔ ORD-01 Accueil | ⚠ ORD-02 : pas de réponse*vérifiez'
        $script:search.Dialogs | Should -Be 0
    }

    It 'Only reports its lines when there is nothing to change' {
        Start-ComputerWrite 'Move' @() 'OU=x' 'Déplacer' $script:Line @('✔ ORD-02 (déjà dans cette OU)')
        $script:Reports | Should -Be @('Déplacer | ✔ ORD-02 (déjà dans cette OU)')
        $script:BackgroundReadList | Should -HaveCount 0
    }
}

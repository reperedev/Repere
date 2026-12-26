# Mot de passe LAPS…: what Get-LapsPassword (ComputerActions.ps1) reads of each kind of LAPS the fake AD has, with and
# without Windows LAPS's Get-LapsADPassword, and how Format-LapsDate (LapsDialog.ps1) says when it expires. The window
# itself is tested by Test-RepereUI.ps1's Actions session.
#   ORD-01: Windows LAPS in clear. ORD-04: legacy LAPS. ORD-12: legacy LAPS the user can't read. ORD-06: Windows LAPS
#   encrypted for others. nord.demo.local's ORD-01: Windows LAPS encrypted for the user. ORD-02: no LAPS.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD
    $env:REPERE_FAKEAD_LOG = Join-Path ([System.IO.Path]::GetTempPath()) "repere-laps-tests-$PID.log"

    # ComputerActions.ps1 loads only with the window: the function alone, from its source. $hasLapsCommand is the
    # script's, which says whether Get-LapsADPassword exists: the fake AD has it.
    $actions = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerActions.ps1')
    $definition = $actions.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-LapsPassword' }, $true)
    . ([scriptblock]::Create($definition.Extent.Text))

    function Get-TestLapsEntry([string]$Name, [string]$Domain = 'demo.local') {
        $base = ($Domain -split '\.' | ForEach-Object { "DC=$_" }) -join ','
        $dn = (Get-ADComputer -Server $Domain -Filter "Name -eq '$Name'" -SearchBase $base).DistinguishedName
        Get-LapsPassword $dn $Domain
    }
}

AfterAll {
    Clear-FakeADLog
    $env:REPERE_FAKEAD_LOG = $null
}

Describe 'Get-LapsPassword with Windows LAPS''s Get-LapsADPassword' {
    BeforeEach {
        $script:hasLapsCommand = $true
        Clear-FakeADLog
    }

    It 'Reads a Windows LAPS password in clear, with its account and expiration' {
        $laps = Get-TestLapsEntry 'ORD-01'
        $laps.Kind | Should -BeExactly 'Windows LAPS'
        $laps.Account | Should -BeExactly 'Administrateur'
        $laps.Password | Should -BeExactly 'Vq7#mR2t!xL9pW4z'
        $laps.Expires | Should -BeLike 'expire le *'
        $laps.Problem | Should -BeNullOrEmpty
        # Asked of its own domain, as plain text: the dialog shows it.
        $asked = @(Read-FakeADLog | Where-Object Command -eq 'Get-LapsADPassword')
        $asked | Should -HaveCount 1
        $asked[0].Domain | Should -BeExactly 'demo.local'
        $asked[0].AsPlainText | Should -BeTrue
    }

    It 'Decrypts a Windows LAPS password encrypted for the user' {
        $laps = Get-TestLapsEntry 'ORD-01' 'nord.demo.local'
        $laps.Kind | Should -BeExactly 'Windows LAPS'
        $laps.Password | Should -BeExactly 'Nord-8fK2#qZ7wB'
        $laps.Problem | Should -BeNullOrEmpty
    }

    It 'Says an encrypted password the user may not decrypt is there, without a password' {
        $laps = Get-TestLapsEntry 'ORD-06'
        $laps.Kind | Should -BeExactly 'Windows LAPS (chiffré)'
        $laps.Password | Should -BeNullOrEmpty
        $laps.Expires | Should -BeLike 'expire le *'
        $laps.Problem | Should -BeExactly 'chiffré, non déchiffrable avec vos droits'
    }

    It 'Reads a legacy LAPS password from its attributes, Windows LAPS having none' {
        $laps = Get-TestLapsEntry 'ORD-04'
        $laps.Kind | Should -BeExactly 'LAPS hérité'
        $laps.Account | Should -BeExactly 'administrateur intégré (ou celui de la GPO LAPS)'
        $laps.Password | Should -BeExactly 'K3n$8vTq2Lm+Hd'
        $laps.Expires | Should -BeLike 'expire le *'
        $laps.Problem | Should -BeNullOrEmpty
    }

    It 'Says a legacy LAPS password the user may not read is there, from its expiration' {
        $laps = Get-TestLapsEntry 'ORD-12'
        $laps.Kind | Should -BeExactly 'LAPS hérité'
        $laps.Password | Should -BeNullOrEmpty
        $laps.Expires | Should -BeLike 'expire le *'
        $laps.Problem | Should -BeExactly 'non lisible (droits insuffisants)'
    }

    It 'Gives nothing for a computer without LAPS' {
        $laps = Get-TestLapsEntry 'ORD-02'
        $laps.Kind, $laps.Account, $laps.Password, $laps.Expires, $laps.Problem | ForEach-Object { $_ | Should -BeNullOrEmpty }
    }

    It "Says why a Windows LAPS password wasn't read when Get-LapsADPassword fails" {
        Mock Get-LapsADPassword { throw 'Access is denied' }
        $laps = Get-TestLapsEntry 'ORD-01'
        $laps.Kind | Should -BeExactly 'Windows LAPS'
        $laps.Password | Should -BeNullOrEmpty
        $laps.Expires | Should -BeLike 'expire le *'
        $laps.Problem | Should -BeExactly 'non lu (Access is denied)'
    }

    It 'Still reads legacy LAPS when Get-LapsADPassword fails' {
        Mock Get-LapsADPassword { throw 'Access is denied' }
        (Get-TestLapsEntry 'ORD-04').Password | Should -BeExactly 'K3n$8vTq2Lm+Hd'
    }
}

Describe 'Get-LapsPassword without Get-LapsADPassword (an older Windows)' {
    BeforeEach {
        $script:hasLapsCommand = $false
        Clear-FakeADLog
    }

    AfterEach { $script:hasLapsCommand = $true }

    It 'Does not call it' {
        $null = Get-TestLapsEntry 'ORD-01'
        @(Read-FakeADLog | Where-Object Command -eq 'Get-LapsADPassword') | Should -HaveCount 0
    }

    It 'Says a Windows LAPS password is there, and what it would take to read it' {
        $laps = Get-TestLapsEntry 'ORD-01'
        $laps.Kind | Should -BeExactly 'Windows LAPS'
        $laps.Password | Should -BeNullOrEmpty
        $laps.Expires | Should -BeLike 'expire le *'
        $laps.Problem | Should -BeExactly 'non lisible sans Get-LapsADPassword (module LAPS de Windows)'
    }

    It 'Reads legacy LAPS all the same' {
        $laps = Get-TestLapsEntry 'ORD-04'
        $laps.Kind | Should -BeExactly 'LAPS hérité'
        $laps.Password | Should -BeExactly 'K3n$8vTq2Lm+Hd'
    }
}

Describe 'Get-LapsPassword asks only for the LAPS attributes' {
    BeforeAll { $script:hasLapsCommand = $false }
    BeforeEach { $script:LapsMissing.Clear() }
    AfterAll { $script:hasLapsCommand = $true }

    It 'Never asks for every attribute' {
        Mock Get-ADComputer { [pscustomobject]@{ Name = 'ORD-02' } }
        (Get-LapsPassword 'CN=ORD-02,OU=Postes,DC=demo,DC=local' 'demo.local').Kind | Should -BeNullOrEmpty
        Should -Invoke Get-ADComputer -Times 1 -Exactly
        Should -Invoke Get-ADComputer -Times 1 -Exactly -ParameterFilter { "$Properties" -eq 'ms-Mcs-AdmPwd ms-Mcs-AdmPwdExpirationTime msLAPS-PasswordExpirationTime' }
    }

    It 'Asks again without those the schema does not have: legacy LAPS never installed' {
        Mock Get-ADComputer {
            if ("$Properties" -like '*ms-Mcs-*') { throw [System.ArgumentException]::new('One or more properties are invalid.', 'ms-Mcs-AdmPwd') }
            [pscustomobject]@{ Name = 'ORD-01'; 'msLAPS-PasswordExpirationTime' = (Get-Date).AddDays(3).ToFileTime() }
        }
        $laps = Get-LapsPassword 'CN=ORD-01,OU=Postes,DC=demo,DC=local' 'demo.local'
        $laps.Kind | Should -BeExactly 'Windows LAPS'
        $laps.Expires | Should -BeLike 'expire le *'
        # All three, each alone, then the one there is. The next computer of the domain: that one at once.
        Should -Invoke Get-ADComputer -Times 5 -Exactly
        (Get-LapsPassword 'CN=ORD-02,OU=Postes,DC=demo,DC=local' 'demo.local').Kind | Should -BeExactly 'Windows LAPS'
        Should -Invoke Get-ADComputer -Times 6 -Exactly
        # Another domain's schema isn't known.
        $null = Get-LapsPassword 'CN=ORD-01,OU=Postes,DC=nord,DC=demo,DC=local' 'nord.demo.local'
        Should -Invoke Get-ADComputer -Times 11 -Exactly
    }

    It 'Still reads the password of a domain whose Propriétés found Windows LAPS missing' {
        Mock Get-ADComputer {
            if ("$Properties" -like '*msLAPS-*') { throw [System.ArgumentException]::new('One or more properties are invalid.') }
            [pscustomobject]@{ Name = 'ORD-04'; 'ms-Mcs-AdmPwd' = 'secret'; 'ms-Mcs-AdmPwdExpirationTime' = (Get-Date).AddDays(3).ToFileTime() }
        }
        $null = Read-LapsComputer 'CN=ORD-04,DC=demo,DC=local' 'dc1.demo.local' 'demo.local' @('msLAPS-PasswordExpirationTime', 'ms-Mcs-AdmPwdExpirationTime') @('Description')
        Should -Invoke Get-ADComputer -Times 4 -Exactly
        (Get-LapsPassword 'CN=ORD-04,DC=demo,DC=local' 'demo.local').Password | Should -BeExactly 'secret'
        Should -Invoke Get-ADComputer -Times 5 -Exactly
    }

    It 'Says no LAPS when the schema has none of them, and still fails on any other error' {
        Mock Get-ADComputer { if ("$Properties" -like '*LAPS*' -or "$Properties" -like '*ms-Mcs*') { throw [System.ArgumentException]::new('One or more properties are invalid.') }; [pscustomobject]@{ Name = 'ORD-01' } }
        (Get-LapsPassword 'CN=ORD-01,OU=Postes,DC=demo,DC=local' 'demo.local').Kind | Should -BeNullOrEmpty
        Mock Get-ADComputer { throw 'Access is denied' }
        { Get-LapsPassword 'CN=ORD-01,OU=Postes,DC=demo,DC=local' 'demo.local' } | Should -Throw 'Access is denied'
    }
}

Describe 'Mot de passe LAPS… sends its runspace what it calls' {
    It 'Read-LapsComputer, and what is known of the schemas' {
        function ConvertTo-ReadComputer($Computers) { $Computers }
        Mock Start-WindowRead { $script:Sent = @{ Functions = $Functions; Variables = $Variables } }
        Show-LapsDialog @([pscustomobject]@{ DistinguishedName = 'CN=ORD-01,OU=Postes,DC=demo,DC=local' }) $null $null
        $script:Sent.Functions | Should -Contain 'Read-LapsComputer'
        [object]::ReferenceEquals($script:Sent.Variables.LapsMissing, $script:LapsMissing) | Should -BeTrue
    }
}

Describe 'Format-LapsDate: when the password expires' {
    It 'Says a date to come, from a FILETIME as AD keeps it or a date as Get-LapsADPassword gives it' {
        $future = (Get-Date).AddDays(10)
        Format-LapsDate $future.ToFileTime() | Should -BeExactly ('expire le {0}' -f (Format-TextDate $future))
        Format-LapsDate $future | Should -BeExactly ('expire le {0}' -f (Format-TextDate $future))
    }

    It 'Says a date gone by' {
        $past = (Get-Date).AddDays(-3)
        Format-LapsDate $past.ToFileTime() | Should -BeExactly ('a expiré le {0}' -f (Format-TextDate $past))
    }

    It 'Shows a UTC date in local time' {
        $local = (Get-Date).AddDays(5)
        Format-LapsDate $local.ToUniversalTime() | Should -BeExactly ('expire le {0}' -f (Format-TextDate $local))
    }

    It 'Gives nothing without an expiration, or for AD''s « never »' -TestCases @(
        @{ Case = 'null'; Date = $null }
        @{ Case = 'empty'; Date = '' }
        @{ Case = 'zero'; Date = 0 }
        @{ Case = 'never'; Date = [int64]::MaxValue }
    ) {
        Format-LapsDate $Date | Should -BeNullOrEmpty
    }
}

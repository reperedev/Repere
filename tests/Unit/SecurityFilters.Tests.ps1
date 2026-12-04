# The AD -Filter strings Repère builds from what's typed or saved: a backslash is escaped at every -like site as
# Get-ADFilterText escapes it, and a format read from prochainnom.json is checked as a typed one, so no quote reaches
# Prochain nom's -Filter.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    Import-RepereFakeAD

    function Get-LoggedQuery([string]$Command) {
        @(Read-FakeADLog | Where-Object Command -eq $Command)
    }

    # ComputerPage.ps1 loads only with the window: its per-domain search script alone, from its source.
    $computerPage = Get-RepereScriptAst (Join-Path $script:RepereSource 'ComputerPage.ps1')
    $assignment = $computerPage.Find({
        param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
        $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Left.VariablePath.UserPath -eq 'domainSearchScript'
    }, $true)
    $script:DomainSearch = $assignment.Right.Find({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }, $true).ScriptBlock.GetScriptBlock()
}

Describe 'a typed backslash in a -like clause is escaped as Get-ADFilterText escapes it, at every site' {
    # Get-ADFilterText (SearchPage.ps1) and the fake AD (Test-FakeADLike) both say AD's -Filter passes a -like value's
    # backslashes to LDAP as they are: so a raw \ typed becomes an LDAP escape (\OR: not hex, an invalid filter). The
    # description search escapes it; these sites only double the quote. Asserted against Get-ADFilterText itself, so the
    # test holds whichever way a real DC proves the escaping to be, once all sites share the one function.
    BeforeEach {
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'fakead.log'
        Clear-FakeADLog
        $script:domainList = 'demo.local', 'nord.demo.local'
    }
    AfterEach { $env:REPERE_FAKEAD_LOG = $null }

    It 'Ajouter des membres (GroupDetails.ps1 Get-GroupMemberChoice): the computers, by an LDAP filter Get-LdapText escapes' {
        # An LDAP filter since it leaves the group's members out ((!(memberOf=…))): the backslash an LDAP escape, \5c.
        $null = Get-GroupMemberChoice 'demo.local' 'DEMO\ORD' @()
        (Get-LoggedQuery 'Get-ADComputer').LDAPFilter | Should -BeExactly '(&(name=DEMO\5cORD*))'
    }

    It 'Ajouter à un groupe (UserDetails.ps1 Get-UserGroupChoice): the user''s domain''s -like' {
        $null = Get-UserGroupChoice 'demo.local' 'DEMO\GG' @()
        @(Get-LoggedQuery 'Get-ADGroup')[0].Filter | Should -BeExactly "Name -like '*$(Get-ADFilterText 'DEMO\GG')*'"
    }

    It 'Recherche avancée › Système (AdvancedSearch.ps1 Get-AdvancedSearchFilter)' {
        $criteria = New-AdvancedSearch
        $criteria.System = 'Windows\10'
        (Get-AdvancedSearchFilter $criteria (Get-Date)).Filter | Should -BeExactly " -and OperatingSystem -like '*$(Get-ADFilterText 'Windows\10')*'"
    }

    It 'Recherche avancée › OU dont le nom commence par (ComputerPage.ps1 $domainSearchScript)' {
        $null = & $script:DomainSearch -Domain 'demo.local' -Filter "Name -like '*'" -SearchBase '' -OUName 'Postes\Est' -NamedOUs $null `
            -CreatedBefore $null -Address '' -KeyId '' -HasPrefix $false -RowBuilder '' -SpecsPath (Join-Path $script:RepereSource 'PCSpecs.ps1') `
            -Today (Get-Date) -TextProperties @() -Limit 0 -SortBy 'ComputerName' -Clock $null
        (Get-LoggedQuery 'Get-ADOrganizationalUnit').Filter | Should -BeExactly "Name -like '$(Get-ADFilterText 'Postes\Est')*'"
    }
}

Describe 'a format read from prochainnom.json is checked as a typed one, so no quote reaches the -Filter' {
    # Read-NextNameSetting -> ConvertFrom-SavedNameFormat -> Get-NameFormatProblem checks only the Text blocks' text: a
    # Letters or Digits block keeps any Text, and Get-NameFormatStart puts it into Get-NextNameRead's
    # "Name -like '$Start*'" unescaped. Attacker: anyone who can write %APPDATA%\Repere\prochainnom.json.
    BeforeAll {
        $script:SavedNextNamePath = $script:NextNameSettingPath
        $script:NextNameSettingPath = Join-Path $TestDrive 'prochainnom.json'
        $hostile = @{ Recent = @(, @(
                    @{ Kind = 'Letters'; Length = 3; Text = "ORD' -or Name -like '"; Varies = $false; Locked = $false }
                    @{ Kind = 'Digits'; Length = 4; Text = ''; Varies = $true; Locked = $true }
                )) }
        Set-Content -LiteralPath $script:NextNameSettingPath -Value ($hostile | ConvertTo-Json -Depth 5) -Encoding utf8
    }
    AfterAll { $script:NextNameSettingPath = $script:SavedNextNamePath }
    BeforeEach {
        $env:REPERE_FAKEAD_LOG = Join-Path $TestDrive 'fakead.log'
        Clear-FakeADLog
    }
    AfterEach { $env:REPERE_FAKEAD_LOG = $null }

    It 'Leaves out a saved block whose text its kind could not have (a quote in a Letters block)' {
        @((Read-NextNameSetting).Recent).Count | Should -Be 0
    }

    It 'Asks AD for the names of the series only, not for every computer of the domain' {
        $recent = @((Read-NextNameSetting).Recent)
        # Unfixed: the format loads, and its start widens the query.
        $blocks = if ($recent.Count) { $recent[0] } else { @(ConvertTo-NameFormat 'ORD-####') }
        $read = Get-NextNameRead (Get-NameFormatStart $blocks) @('demo.local') $null
        $all = @(Get-ADComputer -Server demo.local -Filter "Name -like '*'").Count
        @($read.Names).Count | Should -BeLessThan $all
        (Get-LoggedQuery 'Get-ADComputer')[0].Filter | Should -Not -Match "-or"
    }
}

# Nouveautés (Changelog.ps1): which entry of CHANGELOG.md it reads, when it opens at start, and the headlines it
# shows of it.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')
    $script:Sample = Join-Path ([System.IO.Path]::GetTempPath()) 'repere-changelog-test.md'
    Set-Content -LiteralPath $script:Sample -Encoding utf8 -Value @(
        '# Journal des versions', '', '## À venir', '- Pas encore sorti.', '',
        '## 0.16.0 — 2026-12-01', '',
        '### Ordinateurs', '- **Un** : premier point.', '  - Un sous-point.', '  Un paragraphe du point.', '- Deuxième. Son détail.',
        '#### Caractéristiques', '- Troisième.', '- Quatrième.', '- Cinquième.', '',
        '### Groupes', '- Seul point.', '- **Propriétés** :', '  - une case **Membres** : son détail ;', '  - une autre.',
        '## 0.15.0 — 2026-11-19', '- Le 0.15.0.'
    )
}

AfterAll { Remove-Item -LiteralPath $script:Sample -ErrorAction SilentlyContinue }

Describe 'Read-ChangelogEntry and Get-ChangelogEntry' {
    It 'Reads each version, newest first, without « À venir »' {
        $entries = @(Read-ChangelogEntry $script:Sample)
        ($entries | ForEach-Object { "$($_.Version)" }) -join ', ' | Should -BeExactly '0.16.0, 0.15.0'
        $entries[0].Heading | Should -BeExactly '0.16.0 — 2026-12-01'
    }

    It "Gets one version's entry, none for a version it doesn't have or a file that isn't there" {
        (Get-ChangelogEntry $script:Sample '0.15.0').Heading | Should -BeExactly '0.15.0 — 2026-11-19'
        Get-ChangelogEntry $script:Sample '0.16.1' | Should -BeNullOrEmpty
        Get-ChangelogEntry (Join-Path $script:Sample 'absent.md') '0.16.0' | Should -BeNullOrEmpty
    }

    It "Gets this version's entry from the repo's own CHANGELOG.md" {
        # The main script's version: it isn't loaded here.
        $version = [regex]::Match((Get-Content -LiteralPath $script:RepereMainScript -Raw), "RepereVersion = '([\d.]+)'").Groups[1].Value
        $version | Should -Not -BeNullOrEmpty
        Get-ChangelogEntry $script:ChangelogPath $version | Should -Not -BeNullOrEmpty
    }
}

Describe 'Test-ChangelogStart: whether it opens at start' {
    It '<Name>' -ForEach @(
        @{ Name = 'After an update'; Seen = '0.15.0'; Had = $true; Expected = $true }
        @{ Name = 'The same version again'; Seen = '0.16.0'; Had = $true; Expected = $false }
        @{ Name = 'An older version than the one seen'; Seen = '0.17.0'; Had = $true; Expected = $false }
        @{ Name = 'After a Repère that saved no version (0.15.0 and before)'; Seen = $null; Had = $true; Expected = $true }
        @{ Name = 'A new install'; Seen = $null; Had = $false; Expected = $false }
    ) {
        Test-ChangelogStart ([pscustomobject]@{ SeenVersion = $Seen }) $Had '0.16.0' | Should -Be $Expected
    }

    It 'Without parametres.json: as after a Repère that saved no version' {
        Test-ChangelogStart $null $true '0.16.0' | Should -BeTrue
        Test-ChangelogStart $null $false '0.16.0' | Should -BeFalse
    }

    It 'A version seen that does not read as one counts as none: <Seen>' -ForEach @(
        @{ Seen = 'abc' }, @{ Seen = '0.15' }, @{ Seen = '99999999999.0.0' }
    ) {
        Get-ChangelogSeen ([pscustomobject]@{ SeenVersion = $Seen }) | Should -BeNullOrEmpty
        Test-ChangelogStart ([pscustomobject]@{ SeenVersion = $Seen }) $true '0.16.0' | Should -BeTrue
    }
}

Describe 'Get-ChangelogSummary: the headlines it shows' {
    It "Each section with all its points' headlines; a #### section counts in its ###; a name and « : » alone has its first sub-point's" {
        $summary = @(Get-ChangelogSummary (Get-ChangelogEntry $script:Sample '0.16.0'))
        ($summary | ForEach-Object { "$($_.Name): $($_.Headlines -join ' / ')" }) -join ' | ' |
            Should -BeExactly 'Ordinateurs: **Un** : premier point / Deuxième / Troisième / Quatrième / Cinquième | Groupes: Seul point / **Propriétés** : une case **Membres**'
    }

    It "Points before any section are in one without a name" {
        $summary = @(Get-ChangelogSummary (Get-ChangelogEntry $script:Sample '0.15.0'))
        $summary.Count | Should -Be 1
        $summary[0].Name | Should -BeExactly ''
        $summary[0].Headlines | Should -BeExactly 'Le 0.15.0'
    }

    It "Every version of the repo's CHANGELOG.md has headlines" {
        foreach ($entry in Read-ChangelogEntry $script:ChangelogPath) {
            @(Get-ChangelogSummary $entry | ForEach-Object Headlines | Where-Object { $_ }).Count | Should -BeGreaterThan 0 -Because $entry.Heading
        }
    }
}

Describe "A section's pictures" {
    It 'Reads those of src/changelog, with what they show, and leaves the headlines as they are' {
        $entry = [pscustomobject]@{ Lines = @('### DHCP', '![La carte](src/changelog/dhcp.fr.png)', '', '- Un.', '![Ailleurs](../secret.png)', '![Web](https://exemple.com/a.png)', '![](src/changelog/muette.png)', '### Groupes', '- Deux.') }
        $summary = @(Get-ChangelogSummary $entry)
        ($summary[0].Images | ForEach-Object { "$($_.Shows)=$($_.Path)" }) -join '|' | Should -BeExactly 'La carte=src/changelog/dhcp.fr.png'
        $summary[0].Headlines | Should -BeExactly 'Un'
        $summary[1].Images.Count | Should -Be 0
    }

    It 'Every one in the changelogs is there and can be drawn, says what it shows, and is in both languages' {
        $names = foreach ($file in @{ Path = $script:ChangelogPath; Language = 'fr' }, @{ Path = $script:ChangelogEnglishPath; Language = 'en' }) {
            # Read whole first, as Get-ChangelogEntry does.
            $images = @(@(Read-ChangelogEntry $file.Path) | ForEach-Object { Get-ChangelogSummary $_ } | ForEach-Object { $_.Images })
            # None written in a way the window doesn't read.
            $images.Count | Should -Be @([System.IO.File]::ReadAllLines($file.Path) -match '!\[').Count
            foreach ($image in $images) {
                $image.Path | Should -BeLike "*.$($file.Language).png"
                $picture = New-ChangelogImage $image
                $picture | Should -Not -BeNullOrEmpty -Because $image.Path
                [System.Windows.Automation.AutomationProperties]::GetName($picture) | Should -BeExactly $image.Shows
            }
            ($images.Path -replace '\.(fr|en)\.png$') -join ', '
        }
        $names[1] | Should -BeExactly $names[0]
    }

    It 'Is left out when its file is missing, and the points stay' {
        New-ChangelogImage ([pscustomobject]@{ Shows = 'Rien'; Path = 'src/changelog/absente.png' }) | Should -BeNullOrEmpty
        $images = @([pscustomobject]@{ Shows = 'Rien'; Path = 'src/changelog/absente.png' }, [pscustomobject]@{ Shows = 'La carte'; Path = 'src/changelog/dhcp.fr.png' })
        $items = @($images | ForEach-Object { [pscustomobject]@{ Kind = 'Image'; Value = $_ } }) + @('Un', 'Deux' | ForEach-Object { [pscustomobject]@{ Kind = 'Headline'; Value = $_ } })
        $body = New-ChangelogBody @([pscustomobject]@{ Name = 'DHCP'; Items = $items })
        # The section's name, the picture there is, the two points.
        ($body.Children[0].Child.Children | ForEach-Object { $_.GetType().Name }) -join ', ' | Should -BeExactly 'DockPanel, Image, DockPanel, DockPanel'
    }
}

Describe "A section's subtitles (####)" {
    It 'Show where they are written, over their picture and points' {
        $entry = [pscustomobject]@{ Lines = @('### Paramètres', '- Un.', '#### Apparence', '![Un thème](src/changelog/theme.fr.png)', '- Deux.') }
        $summary = @(Get-ChangelogSummary $entry)
        $summary[0].Items.Kind -join ', ' | Should -BeExactly 'Headline, Subtitle, Image, Headline'
        $children = (New-ChangelogBody $summary).Children[0].Child.Children
        ($children | ForEach-Object { $_.GetType().Name }) -join ', ' | Should -BeExactly 'DockPanel, DockPanel, TextBlock, Image, DockPanel'
        [System.Windows.Documents.TextRange]::new($children[2].ContentStart, $children[2].ContentEnd).Text | Should -BeExactly 'Apparence'
    }

    It 'Are as many in English as in French, in the same places' {
        $shapes = foreach ($path in $script:ChangelogPath, $script:ChangelogEnglishPath) {
            $entries = @(Read-ChangelogEntry $path | Where-Object Version -GE ([version]'0.15.1'))
            ($entries | ForEach-Object { "$($_.Version): $((Get-ChangelogSummary $_ | ForEach-Object { $_.Items.Kind -join ',' }) -join ' | ')" }) -join "`n"
        }
        $shapes[1] | Should -BeExactly $shapes[0]
    }
}

Describe "Get-ChangelogSectionName and Get-ChangelogIcon: a section's name and icon in the window" {
    It '<Name>' -ForEach @(
        @{ Name = 'Ordinateurs, Utilisateurs et Groupes'; Shown = 'Général'; Icon = 'layers' }
        @{ Name = 'Utilisateurs et Groupes'; Shown = 'Utilisateurs et Groupes'; Icon = 'layers' }
        @{ Name = 'Ordinateurs'; Shown = 'Ordinateurs'; Icon = 'monitor' }
        @{ Name = 'Paramètres'; Shown = 'Paramètres'; Icon = 'settings' }
        @{ Name = 'Fenêtre et Paramètres'; Shown = 'Fenêtre et Paramètres'; Icon = 'settings' }
        @{ Name = 'Fiabilité et sécurité'; Shown = 'Fiabilité et sécurité'; Icon = 'lock' }
        @{ Name = 'Documentation'; Shown = 'Documentation'; Icon = 'file' }
        @{ Name = 'DHCP'; Shown = 'DHCP'; Icon = 'network' }
    ) {
        Get-ChangelogSectionName $Name | Should -BeExactly $Shown
        Get-ChangelogIcon $Name | Should -BeExactly $Icon
    }
}

Describe 'Get-ChangelogHeadline: a point cut to its headline' {
    It '<Text>' -ForEach @(
        @{ Text = '**Le texte tapé ne saute plus d''un pixel** en Bureau à distance, surtout en Compacte.'; Expected = '**Le texte tapé ne saute plus d''un pixel**' }
        @{ Text = '**Le texte ne saute plus** en Bureau à distance. La suite.'; Expected = '**Le texte ne saute plus** en Bureau à distance' }
        @{ Text = '**La fenêtre s''ouvre devant** : elle s''ouvrait derrière.'; Expected = '**La fenêtre s''ouvre devant**' }
        @{ Text = '**Propriétés** : au-delà de 10 groupes, une case. Les cases cochées le restent.'; Expected = '**Propriétés** : au-delà de 10 groupes, une case' }
        @{ Text = '**L''info-bulle du temps de recherche** (« en 1 234 ms ») est un petit tableau : un domaine par ligne.'; Expected = '**L''info-bulle du temps de recherche** est un petit tableau' }
        @{ Text = '**Propriétés** : l''en-tête montre ce qui compte (verrouillé, désactivé) ; la suite.'; Expected = '**Propriétés** : l''en-tête montre ce qui compte' }
        @{ Text = '**Anglais** : Paramètres › Langue (Windows, français ou anglais), au prochain lancement ; ou `-Language en`.'; Expected = '**Anglais** : Paramètres › Langue, au prochain lancement' }
        @{ Text = '**Utilisateurs connectés…** (clic droit, Outils à distance)'; Expected = '**Utilisateurs connectés…** (clic droit, Outils à distance)' }
        @{ Text = '**Propriétés**, **Caractéristiques** et **Comparer les groupes** : les étiquettes changent. La suite.'; Expected = '**Propriétés**, **Caractéristiques** et **Comparer les groupes** : les étiquettes changent' }
        @{ Text = 'Actions : modifier la description, déplacer vers une OU, groupes, clés BitLocker.'; Expected = 'Actions : modifier la description, déplacer vers une OU' }
        @{ Text = 'Après une action réussie sur plusieurs utilisateurs ou plusieurs clés, la notification disait « ordinateurs ».'; Expected = 'Après une action réussie sur plusieurs utilisateurs ou plusieurs clés, la notification disait « ordinateurs »' }
        @{ Text = 'Hors domaine, Repère installé depuis le zip dit qu''il a besoin de l''AD, au lieu d''une erreur.'; Expected = 'Hors domaine, Repère installé depuis le zip dit qu''il a besoin de l''AD' }
        @{ Text = '**Caractéristiques** :'; Expected = '**Caractéristiques**' }
        @{ Text = '**Caractéristiques** copie et exporte « Libellé : valeur », sans espaces, pour que le texte reste droit.'; Expected = '**Caractéristiques** copie et exporte « Libellé : valeur »' }
        @{ Text = '**Prochain nom…** a son bouton dans la barre d''actions, son raccourci **Ctrl+N** et un clic droit.'; Expected = '**Prochain nom…** a son bouton dans la barre d''actions' }
        @{ Text = '**Le clic droit** range **Comparer les groupes…**, **Ajouter à un groupe…** et **Retirer** dans **Groupes**, et les copies.'; Expected = '**Le clic droit** range **Comparer les groupes…**, **Ajouter à un groupe…** et **Retirer** dans **Groupes**' }
        @{ Text = 'Le filtre `10.0.1.* : x` reste ; le reste.'; Expected = 'Le filtre `10.0.1.* : x` reste' }
        @{ Text = 'PowerShell 7.6 ou plus récent'; Expected = 'PowerShell 7.6 ou plus récent' }
    ) {
        Get-ChangelogHeadline $Text | Should -BeExactly $Expected
    }
}

Describe 'ConvertFrom-ChangelogInline: the Markdown of a headline' {
    It '<Text>' -ForEach @(
        @{ Text = '**Prochain nom…** et *Déplacer vers* (`10.0.1.*`), 2 * 3'; Expected = 'Bold Plain:Prochain nom…|Plain: et |Italic:Déplacer vers|Plain: (|Code:10.0.1.*|Plain:), 2 * 3' }
        @{ Text = '**Un `parametres.json` illisible** reste.'; Expected = 'Bold Plain:Un |Bold Code:parametres.json|Bold Plain: illisible|Plain: reste.' }
    ) {
        (ConvertFrom-ChangelogInline $Text | ForEach-Object { "$(if ($_.Bold) { 'Bold ' })$($_.Kind):$($_.Text)" }) -join '|' | Should -BeExactly $Expected
    }
}

Describe 'In English: CHANGELOG.en.md' {
    It 'Has every version from 0.15.1 on, with the same date, sections and points as in French' {
        $english = @(Read-ChangelogEntry $script:ChangelogEnglishPath)
        $french = @(Read-ChangelogEntry $script:ChangelogPath | Where-Object Version -GE ([version]'0.15.1'))
        "$($english.Version)" | Should -BeExactly "$($french.Version)"
        $areas = [ordered]@{ 'Ordinateurs' = 'Computers'; 'Utilisateurs' = 'Users'; 'Groupes' = 'Groups'; 'Paramètres' = 'Settings'; 'Sécurité' = 'Security'; 'Corrections' = 'Fixes'; 'Qualité' = 'Quality'; ' et ' = ' and ' }
        for ($i = 0; $i -lt $french.Count; $i++) {
            ($english[$i].Heading -replace 'coming soon', 'à venir') | Should -BeExactly $french[$i].Heading
            $shape = { param($Entry) @(Get-ChangelogSummary $Entry | ForEach-Object {
                        $name = $_.Name
                        foreach ($area in $areas.GetEnumerator()) { $name = $name.Replace($area.Key, $area.Value) }
                        "$name ($($_.Headlines.Count))"
                    }) -join ' | ' }
            & $shape $english[$i] | Should -BeExactly (& $shape $french[$i])
            @($english[$i].Lines | Where-Object { $_ -match '^\s+- ' }).Count | Should -Be @($french[$i].Lines | Where-Object { $_ -match '^\s+- ' }).Count
        }
    }

    It 'Get-ShownChangelogEntry: the English in English, the French for a version without it, the French in French' {
        $saved = $script:UILanguage
        try {
            $script:UILanguage = 'en'
            $shown = Get-ShownChangelogEntry '0.15.1'
            $shown.InEnglish | Should -BeTrue
            @(Get-ChangelogSummary $shown)[1].Name | Should -BeExactly 'Computers'
            $older = Get-ShownChangelogEntry '0.15.0'
            $older.InEnglish | Should -BeFalse
            @(Get-ChangelogSummary $older)[1].Name | Should -BeExactly 'Ordinateurs'
            Get-ShownChangelogEntry '0.0.1' | Should -BeNullOrEmpty
            $script:UILanguage = 'fr'
            (Get-ShownChangelogEntry '0.15.1').InEnglish | Should -BeFalse
        }
        finally { $script:UILanguage = $saved }
    }

    It 'A headline, its colon without a space before: <Text>' -ForEach @(
        @{ Text = '**Properties**: past 10 groups, a box filters **Groups**. The rest.'; Expected = '**Properties**: past 10 groups, a box filters **Groups**' }
        @{ Text = '**Properties**, **Specifications** and **Compare groups**: the labels change. The rest.'; Expected = '**Properties**, **Specifications** and **Compare groups**: the labels change' }
        @{ Text = 'It says "a: b. c" here; the rest.'; Expected = 'It says "a: b. c" here' }
        @{ Text = '**Properties…** (right-click, or Alt+Enter): a computer''s AD properties, even off. The rest.'; Expected = '**Properties…**: a computer''s AD properties, even off' }
        @{ Text = 'It opens at 09:30 (or later). The rest.'; Expected = 'It opens at 09:30' }
        @{ Text = '**Specifications**:'; Expected = '**Specifications**' }
    ) {
        Get-ChangelogHeadline $Text | Should -BeExactly $Expected
    }

    It 'A name and its colon alone has its first sub-point''s headline' {
        $entry = [pscustomobject]@{ Lines = @('### Computers', '- **Specifications**:', '  - a **Members** box: its detail;', '  - another.') }
        @(Get-ChangelogSummary $entry)[0].Headlines | Should -BeExactly '**Specifications**: a **Members** box'
    }

    It "A section's name and icon: <Name>" -ForEach @(
        @{ Name = 'Computers, Users and Groups'; Shown = 'General'; Icon = 'layers' }
        @{ Name = 'Users and Groups'; Shown = 'Users and Groups'; Icon = 'layers' }
        @{ Name = 'Computers'; Shown = 'Computers'; Icon = 'monitor' }
        @{ Name = 'Reliability and security'; Shown = 'Reliability and security'; Icon = 'lock' }
        @{ Name = 'Fixes'; Shown = 'Fixes'; Icon = 'check' }
    ) {
        [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', (Read-TextTable (Join-Path $script:RepereSource 'Language.en.psd1')))
        try {
            Get-ChangelogSectionName $Name | Should -BeExactly $Shown
            Get-ChangelogIcon $Name | Should -BeExactly $Icon
        }
        finally { [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null) }
    }
}

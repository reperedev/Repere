# AD's English errors in French (Errors.ps1's ConvertTo-FrenchError): only the messages it knows whole are replaced,
# wherever they are in a text, the rest kept; anything else passes through, and in English nothing changes.

BeforeAll {
    . (Join-Path $PSScriptRoot 'LoadRepere.ps1')

    function Use-English {
        # Repère in English, as Language.ps1 sets it: a text table in the AppDomain. Any table will do here.
        $table = [System.Collections.Generic.Dictionary[string, string]]::new()
        [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $table)
    }
}

Describe 'ConvertTo-FrenchError: the messages it knows' {
    It 'Gives <English> in French' -TestCases @(
        @{ English = 'Access is denied'; French = 'Accès refusé' }
        @{ English = 'Insufficient access rights to perform the operation'; French = 'Droits insuffisants pour cette opération' }
        @{ English = 'The server is not operational'; French = 'Le serveur ne répond pas' }
        @{ English = 'The specified account name is already a member of the group'; French = 'Déjà membre du groupe' }
        @{ English = 'The RPC server is unavailable'; French = "Le serveur RPC n'est pas disponible" }
        @{ English = 'The target principal name is incorrect'; French = "Le nom du principal cible est incorrect : l'ordinateur joint n'est pas celui que ce nom désigne" }
        @{ English = 'Unable to contact the server. This may be because this server does not exist, it is currently down, or it does not have the Active Directory Web Services running'
           French = "Le serveur ne répond pas : il n'existe pas, il est arrêté ou les services Web Active Directory n'y fonctionnent pas" }
    ) {
        ConvertTo-FrenchError $English | Should -BeExactly $French
    }

    It "Gives each wording of the password policy's refusal the same French" -TestCases @(
        @{ English = 'Unable to update the password. The value provided for the new password does not meet the length, complexity, or history requirement of the domain' }
        @{ English = 'The value provided for the new password does not meet the length, complexity, or history requirements of the domain' }
        @{ English = 'The password does not meet the length, complexity, or history requirement of the domain' }
        @{ English = 'The password does not meet the password policy requirements. Check the minimum password length, password complexity and password history requirements' }
    ) {
        ConvertTo-FrenchError $English | Should -BeExactly 'Mot de passe refusé par la stratégie du domaine (longueur, complexité ou historique)'
    }

    It 'Puts the variable parts back where the French has them' {
        ConvertTo-FrenchError "Cannot find an object with identity: 'CN=ORD-99,OU=Postes,DC=demo,DC=local' under: 'DC=demo,DC=local'." |
            Should -BeExactly 'Objet « CN=ORD-99,OU=Postes,DC=demo,DC=local » introuvable dans « DC=demo,DC=local ».'
        ConvertTo-FrenchError "Directory object not found: 'OU=Ailleurs,DC=demo,DC=local'" |
            Should -BeExactly "Objet introuvable dans l'annuaire : « OU=Ailleurs,DC=demo,DC=local »"
    }

    It 'Keeps the rest of the text, and its own last period' {
        ConvertTo-FrenchError '✖ nlevy : mot de passe non réinitialisé (Access is denied.)' |
            Should -BeExactly '✖ nlevy : mot de passe non réinitialisé (Accès refusé.)'
        ConvertTo-FrenchError 'ORD-05: Access is denied. The RPC server is unavailable.' |
            Should -BeExactly "ORD-05: Accès refusé. Le serveur RPC n'est pas disponible."
    }

    It 'Ignores case and the kind of blank between words' {
        ConvertTo-FrenchError "ACCESS IS`tDENIED" | Should -BeExactly 'Accès refusé'
        ConvertTo-FrenchError "access  is`r`ndenied" | Should -BeExactly 'Accès refusé'
    }
}

Describe 'ConvertTo-FrenchError: what it leaves alone' {
    It 'Leaves a message it does not know as it is' {
        ConvertTo-FrenchError 'The handle is invalid.' | Should -BeExactly 'The handle is invalid.'
    }

    It 'Leaves French, and other languages, as Windows wrote them' {
        ConvertTo-FrenchError 'Accès refusé.' | Should -BeExactly 'Accès refusé.'
        ConvertTo-FrenchError 'Zugriff verweigert' | Should -BeExactly 'Zugriff verweigert'
    }

    It 'Leaves a known message inside a longer word' {
        ConvertTo-FrenchError 'NoAccess is deniedX' | Should -BeExactly 'NoAccess is deniedX'
    }

    It 'Gives empty and $null back as they are' {
        ConvertTo-FrenchError '' | Should -BeExactly ''
        ConvertTo-FrenchError $null | Should -BeNullOrEmpty
    }

    It 'Changes nothing in English: AD says it best' {
        Use-English
        try {
            ConvertTo-FrenchError 'Access is denied' | Should -BeExactly 'Access is denied'
            ConvertTo-FrenchError "Cannot find an object with identity: 'CN=X' under: 'DC=demo,DC=local'" |
                Should -BeExactly "Cannot find an object with identity: 'CN=X' under: 'DC=demo,DC=local'"
        }
        finally { [System.AppDomain]::CurrentDomain.SetData('Repere.TextTable', $null) }
    }
}

Describe 'The list of messages itself' {
    It 'Has a pattern that compiles and a French text for each message' {
        foreach ($entry in $script:FrenchErrors) {
            $entry.Pattern | Should -BeOfType [regex]
            $entry.French | Should -Not -BeNullOrEmpty
        }
        $script:FrenchErrors.Count | Should -Be $script:FrenchErrorList.Count
    }

    It 'Has no French that another message would translate again' {
        # Shown twice through the display functions, a message must read the same: none of the French is English the
        # list knows.
        foreach ($entry in $script:FrenchErrorList) {
            $once = ConvertTo-FrenchError $entry[1]
            $once | Should -BeExactly $entry[1] -Because "« $($entry[1]) » must stay as it is"
        }
    }
}

Describe 'Trial' { It 'Fails on purpose' { 1 | Should -Be 2 } }

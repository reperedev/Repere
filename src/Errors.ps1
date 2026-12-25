# The errors of the AD cmdlets, ADWS, LDAP and RPC, in French: an English Windows gives them in English. Only messages
# known whole are replaced, wherever they are in a text. The functions that display text call ConvertTo-FrenchError, not
# each place that catches an error.

# Each English message as a regex, and its French. (?<name>…) comes back as ${name}. The longer messages come before
# those they contain. A message's last period isn't part of it: the text keeps its own.
$script:FrenchErrorList = @(
    , @('Access is denied', 'Accès refusé')
    , @('Insufficient access rights to perform the operation', 'Droits insuffisants pour cette opération')
    , @('The user has insufficient access rights', 'Droits insuffisants')
    , @('Unable to contact the server\. This may be because this server does not exist, it is currently down, or it does not have the Active Directory Web Services running',
        "Le serveur ne répond pas : il n'existe pas, il est arrêté ou les services Web Active Directory n'y fonctionnent pas")
    , @('Unable to find a default server with Active Directory Web Services running', 'Aucun contrôleur de domaine avec les services Web Active Directory trouvé')
    , @('The server is not operational', 'Le serveur ne répond pas')
    , @('The specified domain either does not exist or could not be contacted', 'Domaine inexistant ou injoignable')
    , @('The operation being requested was not performed because the user has not been authenticated', 'Opération non effectuée : utilisateur non authentifié')
    , @('(?:Unable to update the password\. )?The value provided for the new password does not meet the length, complexity, or history requirements? of the domain',
        'Mot de passe refusé par la stratégie du domaine (longueur, complexité ou historique)')
    , @('The password does not meet the length, complexity, or history requirements? of the domain',
        'Mot de passe refusé par la stratégie du domaine (longueur, complexité ou historique)')
    , @('The password does not meet the password policy requirements\. Check the minimum password length, password complexity and password history requirements',
        'Mot de passe refusé par la stratégie du domaine (longueur, complexité ou historique)')
    , @("Cannot find an object with identity: '(?<identity>.+?)' under: '(?<base>.+?)'", 'Objet « ${identity} » introuvable dans « ${base} »')
    , @("Directory object not found: '(?<object>.+?)'", "Objet introuvable dans l'annuaire : « `${object} »")
    , @('Directory object not found', "Objet introuvable dans l'annuaire")
    , @('There is no such object on the server', 'Objet inexistant sur le serveur')
    , @('The object name has bad syntax', "Nom d'objet mal formé")
    , @('An attempt was made to add an object to the directory with a name that is already in use', 'Un objet de ce nom existe déjà à cet endroit')
    , @('The specified account name is already a member of the group', 'Déjà membre du groupe')
    , @('The specified account name is not a member of the group', "N'est pas membre du groupe")
    , @('The server is unwilling to process the request', 'Le serveur refuse de traiter la demande')
    , @('A referral was returned from the server', 'Le serveur renvoie vers un autre domaine')
    , @('The directory service can perform the requested operation only on a leaf object', 'Opération possible seulement sur un objet sans objets enfants')
    , @('A constraint violation occurred', "Contrainte de l'annuaire non respectée")
    , @('The size limit for this request was exceeded', 'Trop de résultats : limite de la requête dépassée')
    , @('The search filter cannot be recognized', 'Filtre de recherche non reconnu')
    , @('The requested search operation is only supported for base searches', "Opération possible seulement sur un objet lu par son chemin (recherche de base)")
    , @('The operation returned because the timeout limit was exceeded', "Délai d'attente dépassé")
    , @('This operation returned because the timeout period expired', "Délai d'attente dépassé")
    , @('The RPC server is unavailable', "Le serveur RPC n'est pas disponible")
    , @('The network path was not found', 'Chemin réseau introuvable')
    , @('The target principal name is incorrect', "Le nom du principal cible est incorrect : l'ordinateur joint n'est pas celui que ce nom désigne")
)

# Whole messages only, so « Access is denied » inside a longer word isn't touched.
$script:FrenchErrors = @($script:FrenchErrorList | ForEach-Object {
    [pscustomobject]@{
        Pattern = [regex]::new("(?<!\w)$($_[0] -replace ' ', '\s+')(?!\w)", 'IgnoreCase, CultureInvariant')
        French  = $_[1]
    }
})

function ConvertTo-FrenchError([string]$Text) {
    # In English, AD's own message rather than its French put back in English.
    if (-not $Text -or [System.AppDomain]::CurrentDomain.GetData('Repere.TextTable')) { return $Text }
    foreach ($entry in $script:FrenchErrors) { $Text = $entry.Pattern.Replace($Text, $entry.French) }
    $Text
}

# What an error means, for the code that decides what to do: read from its codes and its type, never from its text,
# which is in Windows' language. Each kind is a Win32 code, in any of the forms Windows gives it, or a code of its own.
# WrongPrincipal (SEC_E_WRONG_PRINCIPAL): Kerberos reached a computer that isn't the one the name stands for, usually a
# stale DNS record.
function Get-ErrorKind($Failure) {
    # The kinds $Failure holds, each once. $Failure: an ErrorRecord, an exception, a list of them, everything inside
    # them (with the causes Repère joined into one message, in Data['Repere.Causes']), or a text Add-ErrorKind gave its
    # kinds. Self-contained, for the runspaces' -Functions.
    if ($null -eq $Failure) { return }
    $given = $Failure.PSObject.Properties['ErrorKind']
    if ($given) { return @($given.Value) }
    # Int64 keys, as the codes are read: a hashtable's 1722 and 1722L are different keys.
    $codes = @{ 5L = 'AccessDenied'; 1722L = 'RpcUnavailable'; 0x80041003L = 'AccessDenied'; 0x80338012L = 'WinRMUnreachable'; 0x8004100EL = 'InvalidNamespace'; 0x80090322L = 'WrongPrincipal' }
    $kinds = [System.Collections.Generic.List[string]]::new()
    $found = [System.Collections.Generic.List[int64]]::new()
    $pending = [System.Collections.Generic.Queue[object]]::new()
    $seen = [System.Collections.Generic.HashSet[object]]::new()
    $pending.Enqueue($Failure)
    $addHex = { param($text) if ("$text" -match '^(?:HRESULT )?0x([0-9a-f]{8})\b') { $found.Add([Convert]::ToInt64($Matches[1], 16)) } }
    while ($pending.Count -and $seen.Count -lt 50) {
        $item = $pending.Dequeue()
        if ($null -eq $item -or $item -is [string] -or -not $seen.Add($item)) { continue }
        if ($item -is [System.Management.Automation.ErrorRecord]) {
            # Such as « HRESULT 0x800706ba,Microsoft.Management.Infrastructure.CimCmdlets.NewCimSessionCommand ».
            & $addHex $item.FullyQualifiedErrorId
            $pending.Enqueue($item.Exception)
            continue
        }
        if ($item -isnot [System.Exception]) {
            if ($item -is [System.Collections.IEnumerable]) { foreach ($each in $item) { $pending.Enqueue($each) } }
            continue
        }
        if ($item -is [System.UnauthorizedAccessException]) { $kinds.Add('AccessDenied') }
        $found.Add($item.HResult)
        # WinRM says this one only in its message: the number is the same in every language.
        if ("$($item.Message)" -match '\b0x80090322\b') { $kinds.Add('WrongPrincipal') }
        # CimException's NativeErrorCode and ManagementException's ErrorCode are enums, read by their name: their values
        # aren't Win32 codes (a CIM AccessDenied is 2).
        foreach ($name in 'ErrorCode', 'NativeErrorCode') {
            $property = $item.PSObject.Properties[$name]
            if (-not $property -or $null -eq $property.Value) { continue }
            if ($property.Value -is [enum]) { if ("$($property.Value)" -in 'AccessDenied', 'InvalidNamespace') { $kinds.Add("$($property.Value)") } }
            elseif ($property.Value -is [int] -or $property.Value -is [uint32] -or $property.Value -is [int64]) { $found.Add([int64]$property.Value) }
        }
        # CIM's status: 2 is access denied. A CIM error made from its error instance has it alone, its NativeErrorCode
        # saying Ok.
        if ($item.GetType().FullName -eq 'Microsoft.Management.Infrastructure.CimException' -and $item.StatusCode -eq 2) { $kinds.Add('AccessDenied') }
        $data = $item.PSObject.Properties['ErrorData']
        if ($data -and $data.Value -and $data.Value.PSObject.Properties['CimInstanceProperties']) {
            $code = $data.Value.CimInstanceProperties['error_Code']
            if ($code -and $null -ne $code.Value) { $found.Add([int64]$code.Value) }
        }
        $id = $item.PSObject.Properties['MessageId']
        if ($id) { & $addHex $id.Value }
        $pending.Enqueue($item.InnerException)
        foreach ($name in 'InnerExceptions', 'ErrorRecord') {
            $property = $item.PSObject.Properties[$name]
            if ($property) { $pending.Enqueue($property.Value) }
        }
        if ($item.Data.Contains('Repere.Causes')) { $pending.Enqueue($item.Data['Repere.Causes']) }
    }
    foreach ($code in $found) {
        $value = $code -band 0xFFFFFFFFL
        # An HRESULT of FACILITY_WIN32 holds a Win32 code: 0x800706BA is 1722.
        if (($value -band 0xFFFF0000L) -eq 0x80070000L) { $value = $value -band 0xFFFF }
        if ($codes.ContainsKey($value)) { $kinds.Add($codes[$value]) }
    }
    @($kinds | Select-Object -Unique)
}

function Add-ErrorKind([string]$Text, $Cause) {
    # $Text with $Cause's kinds as its ErrorKind, so a failure passed on as a text still says what it was.
    $kinds = @(Get-ErrorKind $Cause)
    if (-not $Text -or -not $kinds.Count) { return $Text }
    $failure = [psobject]::new($Text)
    $failure.PSObject.Properties.Add([psnoteproperty]::new('ErrorKind', [string[]]$kinds))
    $failure
}

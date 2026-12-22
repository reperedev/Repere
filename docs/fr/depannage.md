# Dépannage

*[English](../en/troubleshooting.md) · [Retour au README](../../README.md)*

Ce que veulent dire les messages de Repère, et quoi faire.

## Au lancement

**« Repère demande PowerShell 7.5 ou plus récent »**
Repère.cmd propose de l'installer avec winget : répondez **O**. Sans winget, installez PowerShell 7.5 vous-même (`winget install --id Microsoft.PowerShell --source winget`, ou depuis le Microsoft Store), puis relancez Repère.cmd.

**« Module ActiveDirectory introuvable »**
Installez les outils RSAT pour Active Directory. Sur Windows 10 et 11 : Paramètres › Système › Fonctionnalités facultatives › Ajouter une fonctionnalité › *RSAT : outils Active Directory Domain Services*.

**« Cet ordinateur n'est pas joint à un domaine »**
Repère a besoin d'Active Directory : ouvrez-le sur un ordinateur du domaine.

**« WMI ne répond pas »**
Repère ne peut pas savoir si l'ordinateur est joint à un domaine. Redémarrer le service *Infrastructure de gestion Windows* (Winmgmt), ou l'ordinateur, règle souvent le problème.

**« Option de lancement inconnue »**
La cible du raccourci contient une option que Repère ne connaît pas, ou une liste avec des espaces. Écrivez `-Domains a.local,b.local`, sans espace après les virgules. Les options sont dans [Administration](administration.md#options-de-lancement).

**« Domaines de la forêt non lus »**
Au tout premier lancement, Repère n'a pas encore la liste des domaines de la forêt, et Active Directory ne l'a pas donnée en 10 secondes, ou a répondu par une erreur ; la fenêtre en donne la raison. Branchez-vous au réseau (ou au VPN) puis cliquez **Réessayer**, ou **Continuer avec** votre domaine seul (les autres domaines apparaissent si la forêt répond ensuite). **Quitter** ferme Repère. Aux lancements suivants, Repère démarre avec la liste lue la dernière fois (`domaines.json`) et ne pose plus la question.

**Rien ne s'ouvre après le double-clic**
Le premier lancement après le démarrage de Windows peut prendre une quinzaine de secondes ; l'écran de démarrage de Repère le montre. S'il n'apparaît pas, lancez Repère.cmd depuis une invite de commandes pour voir le message.

**La barre de l'écran de démarrage ne bouge pas**
Les animations de Windows sont désactivées (Paramètres › Accessibilité › Effets visuels). En Bureau à distance, Windows les désactive aussi, sauf si la connexion est rapide : dans la Connexion Bureau à distance, **Afficher les options › Expérience**, choisissez la vitesse la plus rapide (10 Mbits/s ou plus) ou cochez **Animation des menus et des fenêtres**.

## En cherchant

**« Aucun ordinateur trouvé »**
Le message dit où Repère a cherché. Essayez **Chercher dans tous les domaines**, vérifiez le type de recherche (**Nom contient** ou **Description contient**), ou **Retirer les critères avancés** si **Avancée** est actif.

**« Précisez la recherche pour les voir tous »**
La recherche a trouvé plus de résultats que la limite. Ajoutez des lettres, ou cliquez **Tout afficher** : la même recherche, sans limite, peut prendre un moment.

**« Sans réponse de… » ou « Recherche annulée »**
Un domaine ou un contrôleur de domaine n'a pas répondu à temps. Les résultats des autres domaines s'affichent quand même ; relancez avec F5.

**Un nom de la liste est introuvable**
Les noms introuvables s'affichent au-dessus des résultats, avec **Copier**. Cherchez-les sans domaine (`ORD-01`, pas `DEMO\ORD-01$`), ou dans **Tous les domaines**.

## En agissant sur un ordinateur

**« Éteint ou injoignable »**
L'ordinateur ne répond pas au ping : il est éteint, hors du réseau, ou un pare-feu bloque. **Vérifier en ligne** le reteste.

**Caractéristiques ou PowerShell à distance : « WinRM »**
WinRM n'est pas actif sur l'ordinateur. Repère propose de l'activer le temps de l'opération, puis le remet comme avant. Pour les Caractéristiques, **Lire par DCOM** lit sans WinRM, plus lentement.

**« Accès refusé »**
Votre compte n'a pas le droit de faire cette action sur cet ordinateur ou dans cette OU. Repère agit avec vos droits : demandez-les à l'administrateur du domaine.

**« un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée »**
Repère a atteint une adresse, mais c'est un autre ordinateur qui y a répondu (erreur Kerberos 0x80090322) : l'enregistrement DNS du nom pointe vers un autre ordinateur, par exemple parce que l'adresse a été réattribuée. Corrigez ou supprimez l'enregistrement dans le DNS (le nettoyage des enregistrements périmés, le *scavenging*, évite que cela revienne), ou joignez l'ordinateur par son adresse IP.

**Prendre la main ne fonctionne pas**
La prise en main demande des réglages dans le domaine : voir [Administration](administration.md#prendre-la-main).

**Pas de clé BitLocker, ou pas de mot de passe LAPS**
Une notification le dit. Soit l'AD n'en a pas pour cet ordinateur, soit votre compte n'a pas le droit de les lire. Un mot de passe Windows LAPS chiffré demande aussi le droit de le déchiffrer.

**« Laissés de côté »**
Repère ne désactive, ne supprime ni ne déplace jamais un contrôleur de domaine, ni l'ordinateur où il est ouvert. Un ordinateur protégé contre la suppression accidentelle n'est pas déplacé.
Pour les utilisateurs, **Supprimer de l'AD…** laisse de côté le compte qui ouvre Repère, les comptes intégrés du domaine, les comptes d'approbation entre domaines et les comptes protégés contre la suppression accidentelle. Voir [Supprimer de l'AD](guide.md#supprimer-de-lad).

**Prochain nom : « Vérification SCCM impossible »**
Le site SCCM n'est pas configuré, la console Configuration Manager manque sur cet ordinateur, ou votre compte n'a pas le droit de lire SCCM. La raison est affichée ; **Paramètres › SCCM › Tester** aide à trouver laquelle. Les noms proposés viennent alors de l'AD seul.

## DHCP

Ce que disent la page **DHCP** et la carte **Réseau (DHCP)** des Propriétés. Les droits et les outils : voir [Administration](administration.md#dhcp). Un échec se relit après correction avec **Tout actualiser** (Ctrl+F5) sur la page, ou F5 dans les Propriétés pour la carte ; sans cela, Repère relit de lui-même après 5 minutes (liste des serveurs illisible, ou serveur qui a échoué pour la carte). `tools\Test-DhcpRead.ps1` montre, serveur par serveur, ce que chacun répond : les sortes d'erreur et leurs codes.

**« Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP. »**
La page DHCP le dit à la place des serveurs, et la carte Réseau (DHCP) n'apparaît pas. Installez les outils RSAT du serveur DHCP (`Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0`), puis cliquez **Actualiser**.

**« le module DhcpServer ne se charge pas : … »**
Les outils sont là, mais PowerShell n'a pas pu charger le module ; la raison suit. Réinstallez les outils RSAT du serveur DHCP, et essayez `Import-Module DhcpServer` dans PowerShell 7 pour voir l'erreur entière.

**« accès refusé (Utilisateurs DHCP) »**
Le serveur refuse la lecture à votre compte. Demandez à être membre du groupe *Utilisateurs DHCP* de ce serveur, puis rouvrez votre session Windows : un groupe ajouté ne compte qu'à la session suivante. Si vous en êtes déjà membre, voir [Administration](administration.md#dhcp). La page le dit sous le nom du serveur, la carte sous la forme *DHCP-03 : accès refusé (Utilisateurs DHCP)*.

**« le serveur ne répond pas »**
Repère n'a pas pu joindre le serveur : il est éteint ou hors du réseau, son nom n'existe pas dans le DNS, ou un pare-feu bloque le RPC entre votre poste et lui (TCP 135 et les ports RPC dynamiques, comme pour la console DHCP ; Repère n'utilise pas WinRM pour le DHCP). Une adresse qui ne répond pas met une vingtaine de secondes à échouer. Vérifiez avec `Get-DhcpServerv4Scope -ComputerName NOM-DU-SERVEUR` depuis votre poste, puis cliquez **Tout actualiser** ; les autres serveurs s'affichent quand même.

**« le service Serveur DHCP n'est pas démarré »**
Le serveur répond, mais son service *Serveur DHCP* est arrêté : démarrez-le sur ce serveur, puis cliquez **Tout actualiser**.

**« erreur N : … »**
Une autre erreur, avec son code et la première phrase du serveur. `tools\Test-DhcpRead.ps1` montre l'erreur entière.

**« réponse illisible du serveur »**
Le serveur a répondu, mais une valeur de sa réponse n'a pas pu être lue (une étendue sans adresse valide, par exemple). `tools\Test-DhcpRead.ps1` montre laquelle.

**« un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée »**
Pour un serveur DHCP, l'enregistrement DNS de son nom pointe vers un autre ordinateur. Corrigez-le dans le DNS : voir [En agissant sur un ordinateur](#en-agissant-sur-un-ordinateur).

**« pas de réponse en 30 secondes » (ou 60, ou 120)**
Un serveur est trop lent : Repère a laissé la lecture de côté (30 secondes pour la liste des serveurs, 60 pour un serveur, 120 pour une étendue ; pour la carte, 10 secondes de DNS plus 30 par serveur ajouté, d'où *Non lu : pas de réponse en 70 secondes*). Les autres lectures continuent. Réessayez avec **Tout actualiser** (Ctrl+F5) ; `tools\Test-DhcpRead.ps1` mesure les durées sur votre site.

**« Aucun serveur DHCP n'est autorisé dans l'AD. »**
La page ne trouve aucun serveur à lire : la liste vient de l'AD, qui n'en autorise aucun. Autorisez le serveur dans la console DHCP. Tant que c'est ainsi, la carte Réseau (DHCP) n'apparaît pas.

**« … entrées de l'AD sans FQDN, jamais lues » sous les serveurs**
L'AD autorise ce serveur sous une adresse IP ou un nom court (*dhcpold*) plutôt que son nom DNS complet : `netsh dhcp add server` et `Add-DhcpServerInDC` acceptent l'un et l'autre. Repère ne l'interroge jamais, ni pour la page ni pour la carte : l'interroger enverrait vos identifiants à qui détient l'adresse, ou au poste qui répond au nom court sur le réseau. **Tout afficher** les nomme, avec entre parenthèses les adresses d'un nom court. La même ligne est sous la liste d'**Ajouter ou retirer des serveurs…**, où ces serveurs ne peuvent pas être ajoutés. Le plus souvent, c'est l'entrée d'un serveur retiré depuis longtemps : retirez-la. Sinon, autorisez le serveur sous son FQDN dans la console DHCP (ou `Add-DhcpServerInDC -DnsName dhcp-01.domaine.local -IPAddress …`), retirez l'ancienne entrée (`Remove-DhcpServerInDC`), puis cliquez **Tout actualiser**. Quand aucune entrée n'a de FQDN, la page le dit à la place des serveurs, avec un bouton **Actualiser** : **« Aucun serveur DHCP n'a de FQDN dans l'AD : … »**.

**« Aucun serveur ajouté : ajoutez-en un à gauche. »**
Repère n'interroge que les serveurs ajoutés, et il n'y en a aucun. Cliquez **Ajouter ou retirer des serveurs…** ; tant qu'aucun ne l'est, la carte Réseau (DHCP) n'apparaît pas dans les Propriétés.

**« Liste des serveurs illisible : … »**
L'AD n'a pas donné la liste des serveurs DHCP ; la raison suit. Corrigez-la, puis cliquez **Actualiser** : sinon Repère relit après 5 minutes.

**« Étendue illisible : … »**
La lecture de cette étendue a échoué ; la raison suit, l'une de celles de cette page. Après correction, **Actualiser**, à côté du nom de l'étendue (F5), la relit seule.

**« Aucune étendue lisible : la raison est à gauche. »**
Aucune étendue des serveurs ajoutés n'a pu être lue ; la raison est sous le nom du serveur, dans la liste de gauche, et c'est l'une de celles de cette page.

**« Aucune étendue ni aucun serveur ajouté ne contient « … ». »**
La recherche de gauche ne trouve que des étendues et des serveurs. Pour un ordinateur ou une adresse MAC, ouvrez son étendue, puis tapez dans **Filtrer les résultats**, à droite. Si une étendue est affichée, le bouton **Filtrer … sur « … »**, sous le champ, le fait pour vous.

**« Aucune étendue des serveurs ajoutés ne contient 10.0.9.20. »**, sous le champ de recherche
L'adresse n'est dans aucune étendue lue. Si elle devrait l'être, ajoutez le serveur qui a son étendue (**Ajouter ou retirer des serveurs…**).

**« DHCP-03 n'a pas pu être lu. »**
Dit sous le champ de recherche : ce serveur ajouté n'a pas pu être lu, donc la recherche ne connaît pas ses étendues. Effacez la recherche : la raison est sous son nom, à gauche. Un serveur en basculement dont le partenaire a répondu n'est pas nommé : le partenaire a donné ses étendues.

**Une ligne « DHCP-02 : … » sous deux serveurs en basculement**
L'un des deux a répondu et ses étendues s'affichent ; la ligne dit pourquoi l'autre n'a pas répondu, avec l'une des raisons de cette page.

**La carte Réseau (DHCP) : « Aucune étendue des serveurs ajoutés ne contient … »**
L'adresse n'est dans aucune étendue des serveurs ajoutés, donc personne n'a été interrogé : adresse fixe, VPN, ou serveur non ajouté ou non autorisé dans l'AD.

**La carte Réseau (DHCP) : « Aucun bail pour … sur les serveurs DHCP ajoutés »**
Aucun serveur ajouté n'a de bail pour l'adresse que le DNS donne à l'ordinateur : le bail est expiré et effacé, l'adresse est fixe, le serveur qui l'a donnée n'est pas ajouté, ou l'adresse du DNS est périmée. Sous la ligne, les serveurs qui n'ont pas pu répondre, avec leur raison : un bail peut s'y trouver.

**La carte Réseau (DHCP) : « Pas d'adresse IPv4 dans le DNS pour … »**
Le DNS ne donne aucune adresse IPv4 pour le nom de l'ordinateur, ou ne répond pas : la raison, quand il y en a une, suit les deux-points. Un ordinateur éteint depuis longtemps peut ne plus avoir d'enregistrement. **Pas de nom DNS pour cet ordinateur** : la carte n'a aucun nom à demander au DNS.

**La carte Réseau (DHCP) : « Le DNS donne … pour … : un ancien enregistrement ? »**
Le bail de cette adresse est à un autre nom d'hôte : l'adresse a été réattribuée, et l'enregistrement DNS de l'ordinateur est périmé. Corrigez-le dans le DNS. **Nom dans DHCP** donne le nom du bail.

**La carte Réseau (DHCP) : « Adresse refusée par un client : conflit d'adresse ? »**
Le bail de cette adresse est *Refusé* : un client a trouvé l'adresse déjà utilisée, souvent cet ordinateur avec une adresse fixe. Cherchez qui d'autre a cette adresse ; le DNS n'y est pour rien.

**La carte Réseau (DHCP) : « Non lu : … »**
La lecture a échoué ; la raison suit, l'une de celles de cette page.

**La carte Réseau (DHCP) n'apparaît pas**
Elle manque exprès quand le module DhcpServer manque, quand aucun serveur n'est ajouté sur la page DHCP, ou quand l'AD n'autorise aucun serveur DHCP ou n'en donne pas la liste. Ouvrez la page **DHCP** (Ctrl+4) : elle dit laquelle de ces raisons est la bonne.

## Paramètres

**« parametres.json illisible »**
Le fichier a été modifié à la main et contient une erreur. Repère le garde tel quel et utilise les valeurs par défaut. Corrigez-le dans `%APPDATA%\Repere`, ou enregistrez un paramètre : le fichier est alors mis de côté sous `parametres.json.illisible`.

**« occupé par un autre programme, valeurs par défaut »**
Un fichier de paramètres de `%APPDATA%\Repere` est ouvert par un autre programme (une sauvegarde, un antivirus, une synchronisation). Repère attend un instant, puis utilise les valeurs par défaut pour ce fichier, sans l'écraser : ce qu'il aurait enregistré n'est pas écrit tant que le fichier est occupé. Attendez la fin du programme, ou excluez le dossier de sa surveillance, puis relancez Repère.

**Repère est en anglais (ou en français) et vous voulez l'autre langue**
**Paramètres › Apparence › Langue**, ou l'option de lancement `-Language fr` ou `-Language en`. Après le changement, **Redémarrer Repère**, sous la langue, ferme Repère et le relance dans la langue choisie.

**Retrouver la fenêtre, les thèmes et les recherches par défaut**
Fermez Repère et supprimez le fichier correspondant dans `%APPDATA%\Repere` (voir [Administration](administration.md#où-repère-garde-ses-paramètres)).

## Autre chose ?

Ouvrez un ticket dans les [Issues](https://github.com/reperedev/Repere/issues), avec le message exact et ce que vous faisiez.

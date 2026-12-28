# Dépannage

*[English](../en/troubleshooting.md) · [Retour au README](../../README.md)*

Chaque titre est le message exact, ou ce que vous voyez. Cherchez-le dans la page avec Ctrl+F.

<!-- index -->
**[Au lancement](#au-lancement)**

- [Repère demande PowerShell 7.5 ou plus récent](#repère-demande-powershell-75-ou-plus-récent)
- [Module ActiveDirectory introuvable](#module-activedirectory-introuvable)
- [Cet ordinateur n'est pas joint à un domaine](#cet-ordinateur-nest-pas-joint-à-un-domaine)
- [WMI ne répond pas](#wmi-ne-répond-pas)
- [Option de lancement inconnue](#option-de-lancement-inconnue)
- [Domaines de la forêt non lus](#domaines-de-la-forêt-non-lus)
- [Rien ne s'ouvre après le double-clic](#rien-ne-souvre-après-le-double-clic)
- [La barre de l'écran de démarrage ne bouge pas](#la-barre-de-lécran-de-démarrage-ne-bouge-pas)

**[En cherchant](#en-cherchant)**

- [Aucun ordinateur trouvé](#aucun-ordinateur-trouvé)
- [Précisez la recherche pour les voir tous](#précisez-la-recherche-pour-les-voir-tous)
- [Sans réponse de…](#sans-réponse-de)
- [Un nom de la liste est introuvable](#un-nom-de-la-liste-est-introuvable)

**[En agissant sur un ordinateur](#en-agissant-sur-un-ordinateur)**

- [Hors ligne](#hors-ligne)
- [WinRM n'est pas activé](#winrm-nest-pas-activé)
- [Accès refusé](#accès-refusé)
- [un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée](#un-autre-ordinateur-a-répondu-à-ce-nom--son-adresse-dans-le-dns-est-sans-doute-périmée)
- [Prendre la main ne fonctionne pas](#prendre-la-main-ne-fonctionne-pas)
- [Aucune clé BitLocker, ou aucun mot de passe LAPS](#aucune-clé-bitlocker-ou-aucun-mot-de-passe-laps)
- [Laissés de côté](#laissés-de-côté)
- [Vérification SCCM impossible](#vérification-sccm-impossible)

**[Modifications dans l'AD](#modifications-dans-lad)**

- [la modification a peut-être été faite, vérifiez](#la-modification-a-peut-être-été-faite-vérifiez)
- [le mot de passe a peut-être été réinitialisé](#le-mot-de-passe-a-peut-être-été-réinitialisé)
- [Quitter Repère maintenant ?](#quitter-repère-maintenant-)

**[DHCP](#dhcp)**

- [Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.](#module-dhcpserver-introuvable--installez-les-outils-rsat-du-serveur-dhcp)
- [le module DhcpServer ne se charge pas](#le-module-dhcpserver-ne-se-charge-pas)
- [accès refusé (Utilisateurs DHCP)](#accès-refusé-utilisateurs-dhcp)
- [le serveur ne répond pas](#le-serveur-ne-répond-pas)
- [le service Serveur DHCP n'est pas démarré](#le-service-serveur-dhcp-nest-pas-démarré)
- [pas de réponse en 30 secondes](#pas-de-réponse-en-30-secondes)
- [erreur N, ou réponse illisible du serveur](#erreur-n-ou-réponse-illisible-du-serveur)
- [Aucun serveur ajouté : ajoutez-en un à gauche.](#aucun-serveur-ajouté--ajoutez-en-un-à-gauche)
- [Aucun serveur DHCP n'est autorisé dans l'AD.](#aucun-serveur-dhcp-nest-autorisé-dans-lad)
- [… entrées de l'AD sans FQDN, jamais lues](#-entrées-de-lad-sans-fqdn-jamais-lues)
- [Liste des serveurs illisible](#liste-des-serveurs-illisible)
- [Étendue illisible](#étendue-illisible)
- [Exclusions non lues : … Une adresse libre ici peut être exclue.](#exclusions-non-lues---une-adresse-libre-ici-peut-être-exclue)
- [Étendue trop grande pour la carte.](#étendue-trop-grande-pour-la-carte)
- [Aucune étendue lisible : la raison est à gauche.](#aucune-étendue-lisible--la-raison-est-à-gauche)
- [Aucune étendue ni aucun serveur ajouté ne contient…](#aucune-étendue-ni-aucun-serveur-ajouté-ne-contient)
- [Aucune étendue des serveurs ajoutés ne contient 10.0.9.20](#aucune-étendue-des-serveurs-ajoutés-ne-contient-100920)
- [DHCP-03 n'a pas pu être lu.](#dhcp-03-na-pas-pu-être-lu)
- [Une ligne « DHCP-02 : … » sous deux serveurs en basculement](#une-ligne--dhcp-02----sous-deux-serveurs-en-basculement)
- [Aucun bail pour … sur les serveurs DHCP ajoutés](#aucun-bail-pour--sur-les-serveurs-dhcp-ajoutés)
- [Pas d'adresse IPv4 dans le DNS pour…](#pas-dadresse-ipv4-dans-le-dns-pour)
- [Le DNS donne … pour … : un ancien enregistrement ?](#le-dns-donne--pour---un-ancien-enregistrement-)
- [Adresse refusée par un client : conflit d'adresse ?](#adresse-refusée-par-un-client--conflit-dadresse-)
- [Non lu, ou non lue](#non-lu-ou-non-lue)
- [La carte Réseau (DHCP) n'apparaît pas](#la-carte-réseau-dhcp-napparaît-pas)

**[Paramètres](#paramètres)**

- [parametres.json illisible](#parametresjson-illisible)
- [occupé par un autre programme, valeurs par défaut](#occupé-par-un-autre-programme-valeurs-par-défaut)
- [Repère n'est pas dans la bonne langue](#repère-nest-pas-dans-la-bonne-langue)
- [Tout remettre par défaut](#tout-remettre-par-défaut)

**[Autre chose ?](#autre-chose-)**
<!-- /index -->

## Au lancement

### Repère demande PowerShell 7.5 ou plus récent

Repère.cmd propose de l'installer avec winget : répondez **O**. Sans winget, installez-le depuis le Microsoft Store, puis relancez Repère.cmd.

### Module ActiveDirectory introuvable

Installez les outils RSAT pour Active Directory. Sur Windows 10 et 11 : Paramètres › Système › Fonctionnalités facultatives › Ajouter une fonctionnalité › *RSAT : outils Active Directory Domain Services*.

### Cet ordinateur n'est pas joint à un domaine

Ouvrez Repère sur un ordinateur du domaine : il a besoin d'Active Directory.

### WMI ne répond pas

Redémarrez le service *Infrastructure de gestion Windows* (Winmgmt), ou l'ordinateur. Sans WMI, Repère ne peut pas savoir si l'ordinateur est joint à un domaine.

### Option de lancement inconnue

La cible du raccourci contient une option que Repère ne connaît pas, ou une liste avec des espaces. Écrivez `-Domains a.local,b.local`. Voir les [options](administration.md#options-de-lancement).

### Domaines de la forêt non lus

Au tout premier lancement, Active Directory n'a pas donné la liste des domaines. La fenêtre dit pourquoi.

- Branchez-vous au réseau ou au VPN, puis cliquez **Réessayer**.
- Ou cliquez **Continuer avec** votre domaine seul. Les autres s'ajoutent si la forêt répond ensuite.

Aux lancements suivants, Repère se sert de la dernière liste lue et ne pose plus la question.

### Rien ne s'ouvre après le double-clic

Attendez une quinzaine de secondes : le premier lancement après le démarrage de Windows est plus long. Si l'écran de démarrage n'apparaît pas, ouvrez une invite de commandes dans le dossier de Repère et lancez cette commande pour lire le message :

```
pwsh -ExecutionPolicy Bypass -File "src\Repere - Recherche PC AD par description.ps1"
```

### La barre de l'écran de démarrage ne bouge pas

Ce n'est pas un problème : les animations de Windows sont désactivées (Paramètres › Accessibilité › Effets visuels).

En Bureau à distance, Windows les désactive aussi. Pour les ravoir : Connexion Bureau à distance › Afficher les options › Expérience, puis la vitesse la plus rapide, ou *Animation des menus et des fenêtres*.

## En cherchant

### Aucun ordinateur trouvé

Le message dit où Repère a cherché. Essayez :

- **Chercher dans tous les domaines** ;
- un autre type de recherche ;
- **Retirer les critères avancés**, si **Avancée** est actif.

### Précisez la recherche pour les voir tous

Il y a plus de résultats que la limite. Ajoutez des lettres, ou cliquez **Tout afficher** : cela peut prendre un moment.

### Sans réponse de…

Un domaine n'a pas répondu à temps. Les résultats des autres s'affichent quand même. Relancez avec F5.

### Un nom de la liste est introuvable

Cherchez-le sans domaine (`ORD-01`, pas `DEMO\ORD-01$`), ou dans **Tous les domaines**.

## En agissant sur un ordinateur

### Hors ligne

L'ordinateur est éteint, hors du réseau, ou un pare-feu bloque. **Vérifier en ligne** le reteste.

### WinRM n'est pas activé

Cliquez **Activer WinRM** : Repère l'active le temps de l'opération, puis le remet comme avant. Pour les Caractéristiques, **Lire par DCOM** s'en passe, plus lentement.

Ce que cela laisse sur l'ordinateur entre-temps : [Administration](administration.md#winrm).

### Accès refusé

Votre compte n'a pas ce droit sur cet ordinateur ou dans cette OU. Demandez-le à l'administrateur du domaine : voir [Droits](administration.md#droits).

### un autre ordinateur a répondu à ce nom : son adresse dans le DNS est sans doute périmée

Le DNS donne à ce nom l'adresse d'un autre ordinateur (erreur Kerberos 0x80090322).

- Corrigez ou supprimez l'enregistrement dans le DNS. Le nettoyage des enregistrements périmés (*scavenging*) évite que cela revienne.
- En attendant, joignez l'ordinateur par son adresse IP.

Le même message, sous un serveur DHCP, a la même cause.

### Prendre la main ne fonctionne pas

Il manque sans doute un réglage dans le domaine : voir [Administration](administration.md#prendre-la-main).

### Aucune clé BitLocker, ou aucun mot de passe LAPS

Soit l'AD n'en a pas pour cet ordinateur, soit votre compte n'a pas le droit de les lire. Un mot de passe Windows LAPS chiffré demande aussi le droit de le déchiffrer.

### Laissés de côté

Repère ne touche pas à ces ordinateurs ou à ces comptes :

- **Ordinateurs** : les contrôleurs de domaine et l'ordinateur où Repère est ouvert. Un ordinateur protégé contre la suppression accidentelle n'est ni déplacé ni supprimé.
- **Utilisateurs**, pour une suppression : votre compte, les comptes intégrés, les comptes d'approbation entre domaines et les comptes protégés contre la suppression accidentelle.

### Vérification SCCM impossible

La raison suit. Le plus souvent : le site n'est pas réglé, la console Configuration Manager manque sur cet ordinateur, ou votre compte ne peut pas lire SCCM. **Tester**, dans **Paramètres › SCCM**, aide à trouver. Les noms proposés viennent alors de l'AD seul.

## Modifications dans l'AD

### la modification a peut-être été faite, vérifiez

Le contrôleur de domaine n'a pas répondu à temps : Repère ne sait pas s'il a fait la modification. Relisez le compte avant de recommencer : F5 dans ses **Propriétés**, ou une nouvelle recherche.

### le mot de passe a peut-être été réinitialisé

Le contrôleur de domaine n'a pas répondu à temps. **Gardez le mot de passe affiché** : si la réinitialisation a été faite, c'est le bon, et Repère ne le garde nulle part. Ouvrez les **Propriétés** de la personne et faites F5 : la date du dernier changement de mot de passe vous le dira. Si elle n'a pas changé, recommencez.

### Quitter Repère maintenant ?

Des modifications sont encore en cours dans l'AD. **Annuler** les laisse finir. Avec **Quitter quand même**, elles peuvent s'arrêter en route, sans compte rendu : vérifiez-les ensuite dans l'AD.

## DHCP

Après une correction, **Tout actualiser** (Ctrl+F5) relit la page, et F5 relit les **Propriétés**. Pour voir ce que répond chaque serveur : [Test-DhcpRead.ps1](administration.md#dhcp).

### Module DhcpServer introuvable : installez les outils RSAT du serveur DHCP.

Lancez cette commande en administrateur, puis cliquez **Actualiser** :

```
Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0
```

### le module DhcpServer ne se charge pas

Réinstallez les outils RSAT du serveur DHCP. `Import-Module DhcpServer`, dans PowerShell 7, montre l'erreur entière.

### accès refusé (Utilisateurs DHCP)

Demandez à être membre du groupe *Utilisateurs DHCP* de ce serveur, puis **rouvrez votre session Windows** : le groupe ne compte qu'à partir de là.

### le serveur ne répond pas

Le serveur est éteint, son nom n'existe pas dans le DNS, ou un pare-feu bloque le RPC (TCP 135 et les ports RPC dynamiques). Pour vérifier depuis votre poste :

```
Get-DhcpServerv4Scope -ComputerName NOM-DU-SERVEUR
```

Les autres serveurs s'affichent quand même.

### le service Serveur DHCP n'est pas démarré

Démarrez le service *Serveur DHCP* sur ce serveur, puis cliquez **Tout actualiser**.

### pas de réponse en 30 secondes

Le serveur est trop lent, et Repère a abandonné cette lecture. Le nombre de secondes [dépend de la lecture](reference.md#charge-et-délais). Réessayez avec **Tout actualiser** ; `Test-DhcpRead.ps1` mesure les durées sur votre site.

### erreur N, ou réponse illisible du serveur

Une erreur plus rare. `Test-DhcpRead.ps1 -Detail` la montre en entier.

### Aucun serveur ajouté : ajoutez-en un à gauche.

Cliquez **Ajouter ou retirer des serveurs…** et cochez ceux à lire.

### Aucun serveur DHCP n'est autorisé dans l'AD.

Autorisez le serveur dans la console DHCP. Repère ne lit que ceux de l'AD.

### … entrées de l'AD sans FQDN, jamais lues

L'AD autorise ces serveurs sous une adresse IP ou un nom court. Repère ne les interroge pas : vos identifiants pourraient partir vers une autre machine. **Tout afficher** les nomme.

- **Le serveur n'existe plus** (le cas le plus courant) : retirez l'entrée avec `Remove-DhcpServerInDC`.
- **Il existe** : autorisez-le sous son nom complet, `Add-DhcpServerInDC -DnsName dhcp-01.domaine.local -IPAddress …`, puis retirez l'ancienne entrée.

Cliquez ensuite **Tout actualiser**. Si aucune entrée n'a de nom complet, la page dit **Aucun serveur DHCP n'a de FQDN dans l'AD**.

### Liste des serveurs illisible

L'AD n'a pas donné la liste ; la raison suit. Corrigez-la, puis cliquez **Actualiser**.

### Étendue illisible

La raison suit : c'est l'une de celles de cette page. Après correction, **Actualiser** (F5) relit cette étendue seule.

### Exclusions non lues : … Une adresse libre ici peut être exclue.

Dans **Adresses**, les baux et les réservations s'affichent, mais pas les exclusions : un carré **Libre** peut être une adresse exclue. La raison suit : c'est l'une de celles de cette page, par exemple [le serveur ne répond pas](#le-serveur-ne-répond-pas) ou [accès refusé](#accès-refusé-utilisateurs-dhcp). Après correction, **Actualiser** (F5) relit l'étendue et ses exclusions. D'ici là, chaque carré **Libre** que vous choisissez rappelle qu'il peut être exclu.

### Étendue trop grande pour la carte.

**Adresses** n'a pas de carte au-delà d'un /14. **Baux** et **Réservations** montrent toujours ce que l'étendue a.

### Aucune étendue lisible : la raison est à gauche.

Lisez la raison sous le nom du serveur, dans la liste de gauche : c'est l'une de celles de cette page.

### Aucune étendue ni aucun serveur ajouté ne contient…

Le champ de gauche ne cherche pas dans les baux. Pour un nom ou une adresse MAC, ouvrez l'étendue, puis tapez-le dans **Filtrer les résultats**, à droite. Le bouton **Filtrer … sur …**, sous le champ, le fait pour vous.

### Aucune étendue des serveurs ajoutés ne contient 10.0.9.20

Aucun serveur ajouté n'a cette adresse, donc aucun n'a été interrogé. Si l'un devrait l'avoir, ajoutez-le (**Ajouter ou retirer des serveurs…**). Sinon, c'est une adresse fixe ou un VPN.

### DHCP-03 n'a pas pu être lu.

La recherche ne connaît pas les étendues de ce serveur. Effacez-la : la raison est sous son nom, à gauche.

### Une ligne « DHCP-02 : … » sous deux serveurs en basculement

L'un des deux a répondu, et ses étendues s'affichent. La ligne dit pourquoi l'autre ne l'a pas fait.

### Aucun bail pour … sur les serveurs DHCP ajoutés

Aucun serveur ajouté n'a de bail pour l'adresse que le DNS donne à l'ordinateur. Trois causes possibles : le bail est expiré, l'adresse est fixe, ou son serveur n'est pas ajouté. Les serveurs qui n'ont pas répondu sont nommés dessous.

### Pas d'adresse IPv4 dans le DNS pour…

Le DNS ne connaît pas l'ordinateur : il est peut-être éteint depuis longtemps. **Pas de nom DNS pour cet ordinateur** veut dire que l'AD n'a aucun nom à chercher.

### Le DNS donne … pour … : un ancien enregistrement ?

Le bail de cette adresse est à un autre appareil, nommé sous **Nom dans DHCP**. Corrigez l'enregistrement de l'ordinateur dans le DNS.

### Adresse refusée par un client : conflit d'adresse ?

Un appareil a trouvé l'adresse déjà utilisée, souvent par un autre réglé avec une adresse fixe. Cherchez lequel.

### Non lu, ou non lue

La lecture a échoué. La raison suit : c'est l'une de celles de cette page.

### La carte Réseau (DHCP) n'apparaît pas

Ouvrez la page **DHCP** (Ctrl+4) : elle dit pourquoi. La carte se cache quand :

- les outils RSAT du serveur DHCP manquent ;
- Repère a déjà lu la liste des serveurs de l'AD, et aucun serveur n'est ajouté ;
- l'AD n'autorise aucun serveur, ou n'en a pas donné la liste.

Si la liste n'est pas encore lue, la carte est là, et **Lire le bail** donne la raison.

## Paramètres

### parametres.json illisible

Le fichier a été modifié à la main et contient une erreur. Repère utilise les valeurs par défaut sans y toucher. Corrigez-le dans `%APPDATA%\Repere`. Si vous enregistrez un paramètre avant, il est mis de côté sous `parametres.json.illisible`.

### occupé par un autre programme, valeurs par défaut

Une sauvegarde, un antivirus ou une synchronisation tient un fichier de `%APPDATA%\Repere`. Repère ne l'écrase pas, et n'y enregistre rien en attendant. Attendez la fin du programme, ou excluez ce dossier de sa surveillance, puis relancez Repère.

### Repère n'est pas dans la bonne langue

**Paramètres › Apparence › Langue**, puis **Redémarrer Repère**.

### Tout remettre par défaut

Fermez Repère, puis supprimez [le fichier du sujet](administration.md#où-repère-garde-ses-paramètres) dans `%APPDATA%\Repere`.

## Autre chose ?

Ouvrez un ticket dans les [Issues](https://github.com/reperedev/Repere/issues), avec le message exact et ce que vous faisiez.

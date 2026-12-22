# Guide de Repère

*[English](../en/guide.md) · [Retour au README](../../README.md)*

- [La fenêtre](#la-fenêtre)
- [Ordinateurs](#ordinateurs)
  - [Chercher](#chercher)
  - [Agir sur les résultats](#agir-sur-les-résultats)
  - [Clés BitLocker](#clés-bitlocker)
  - [Mot de passe LAPS](#mot-de-passe-laps)
  - [Caractéristiques](#caractéristiques)
  - [Prendre la main](#prendre-la-main)
  - [Prochain nom](#prochain-nom)
- [Utilisateurs](#utilisateurs)
  - [Supprimer de l'AD](#supprimer-de-lad)
- [Groupes](#groupes)
- [DHCP](#dhcp)
  - [Serveurs et étendues](#serveurs-et-étendues)
  - [Baux et réservations](#baux-et-réservations)
  - [Trouver une étendue ou un appareil](#trouver-une-étendue-ou-un-appareil)
  - [Ce que Repère lit, et quand](#ce-que-repère-lit-et-quand)
  - [La carte Réseau (DHCP)](#la-carte-réseau-dhcp)
- [Paramètres](#paramètres)
- [Raccourcis clavier](#raccourcis-clavier)

## La fenêtre

La fenêtre a quatre pages : **Ordinateurs**, **Utilisateurs**, **Groupes** et [**DHCP**](#dhcp). Les trois premières ont le même fonctionnement :

1. le **domaine** où chercher, ou **Tous les domaines** ;
2. le **type de recherche** (par nom, par description…) ;
3. le **champ de recherche**, puis Entrée ou **Rechercher**.

Les résultats s'affichent dans une grille. Chaque colonne se trie d'un clic et se filtre (**Filtres**) ; **Colonnes** choisit celles qui s'affichent, et **Exporter** enregistre les résultats affichés en CSV : les colonnes affichées, dans leur ordre, avec les dates en entier et le nom distinctif de chaque ligne en dernier. La flèche ↓ dans le champ de recherche rappelle les **recherches récentes**.

Une recherche qui ne trouve rien dit où elle a cherché et propose la suite, comme **Chercher dans tous les domaines**. Ce qui se passe en arrière-plan (une action finie, un ordinateur injoignable) s'affiche dans une notification, en bas de la fenêtre.

## Ordinateurs

### Chercher

| Type de recherche | Pour trouver |
|---|---|
| **Nom contient** | les ordinateurs dont le nom contient ces lettres : `ORD`, `ORD-01`. |
| **Description contient**, **commence par**, **termine par** | par la description dans l'AD : `accueil`, `Julie Bertrand`. |
| **Sans description** | les ordinateurs à décrire. |
| **Adresse IP** | l'ordinateur qui a cette adresse dans le DNS : `10.0.1.14`. |
| **Liste de noms** | plusieurs ordinateurs d'un coup : collez une liste. Les noms introuvables s'affichent au-dessus des résultats, à copier. |
| **ID de clé BitLocker** | l'ordinateur dont l'écran de récupération BitLocker montre cet ID (au moins les 8 premiers caractères). |

**Avancée** ajoute des critères : l'emplacement (une OU, ou les OU d'un nom donné), l'état du compte, le système et l'ancienneté de la dernière connexion.

![La recherche avancée : les ordinateurs désactivés des OU Communs, connectés il y a moins de 2 semaines](images/avancee.png)

La colonne **En ligne** dit si l'ordinateur répond, avec son adresse IP : une recherche qui en trouve un seul le vérifie d'elle-même, et **Vérifier en ligne** le fait pour la sélection. La colonne **Compte** dit si le compte est activé dans l'AD.

En orange : un Windows dont le support est terminé, et un ordinateur sans connexion depuis 90 jours ou plus, ou jamais connecté. L'infobulle dit pourquoi : la date de fin de support de cette version ou de cette édition, « probablement inutilisé » ou « jamais connecté ».

Un double-clic sur un ordinateur (ou Alt+Entrée) ouvre ses **Propriétés** : ce que l'AD sait de lui, même s'il est éteint. **Caractéristiques…**, dans leur carte **Système**, lit l'ordinateur lui-même.

### Agir sur les résultats

Sélectionnez un ou plusieurs ordinateurs, puis faites un clic droit (ou utilisez la barre au-dessus des résultats). Les actions sont groupées en quatre menus :

- **Active Directory** : modifier la description, déplacer vers une OU, voir les groupes ou ajouter et retirer plusieurs ordinateurs à la fois, activer ou désactiver, supprimer de l'AD.
- **Clés et mots de passe** : clés BitLocker et mot de passe LAPS.
- **Outils à distance** : Bureau à distance, prendre la main, utilisateurs connectés, caractéristiques, et les consoles habituelles (gestion de l'ordinateur, C$, PowerShell à distance, services, observateur d'événements, forcer les stratégies).
- **Redémarrage** : redémarrer avec un message à la personne, ou annuler un redémarrage prévu.

Le sous-menu **Copier** copie le nom, les noms sur une ligne (séparés par des virgules) ou les lignes, avec les colonnes qu'enregistre Exporter.

**Accès rapide**, en haut du menu, garde à portée d'un clic les actions que vous utilisez le plus : au départ **Propriétés…**, **Caractéristiques…**, **Bureau à distance** et **Copier le nom**. Pour y ajouter une action, faites un clic droit dessus dans son sous-menu (ou Maj+F10, ou la touche Menu, quand elle a le focus), puis **Épingler à l'accès rapide** ; pour l'en retirer, faites de même sur l'action épinglée, puis **Retirer de l'accès rapide**. Glissez une action épinglée pour changer sa place, ou utilisez Alt+↑ et Alt+↓. Les sous-menus gardent toutes les actions. Votre liste est gardée d'une fois à l'autre ; retirez toutes les actions et la section disparaît.

![Le clic droit, avec Accès rapide en haut et les outils à distance](images/menu.png)

### Clés BitLocker

Les clés de récupération de chaque disque, la plus récente en premier. Les anciennes, laissées par une réinstallation ou un disque remplacé, se cochent d'un clic (**Sélectionner les anciennes**) pour être supprimées.

![Les clés BitLocker d'un ordinateur à deux disques, dont une ancienne](images/bitlocker.png)

Pour retrouver l'ordinateur à partir de l'écran bleu de récupération, cherchez par **ID de clé BitLocker**.

### Mot de passe LAPS

Le mot de passe de l'administrateur local, de Windows LAPS comme du LAPS hérité, pour un ou plusieurs ordinateurs. Il est masqué jusqu'à ce que vous l'affichiez, et n'est ni enregistré ni journalisé.

![Le mot de passe LAPS de deux ordinateurs](images/laps.png)

### Caractéristiques

Le matériel, Windows, le réseau, les écrans, la batterie, la station d'accueil et les logiciels installés d'un ordinateur, avec ce qui mérite attention : un disque presque plein, une batterie usée, un ordinateur pas redémarré depuis longtemps. **Caractéristiques…** l'ouvre, au clic droit, dans la barre d'actions ou dans la carte **Système** des **Propriétés** de l'ordinateur.

![Les caractéristiques d'un portable : ses alertes, ses sections résumées et ses trois écrans](images/caracteristiques.png)

- **Copier** (Ctrl+C) donne le rapport en texte, à coller dans un ticket ; **Exporter** l'enregistre en JSON et en texte dans `Documents\PCSpecs` ; **Actualiser** (F5) relit l'ordinateur.
- Chaque section se replie ; **Tout réduire** ne garde que leur résumé.
- La fenêtre s'ouvre une fois l'ordinateur joint. Éteint, il le dit en quelques secondes. Sans WinRM, Repère propose de l'activer le temps de la lecture (il est remis comme avant à la fermeture), ou de **Lire par DCOM**, plus lentement.
- Avec un site dans **Paramètres › SCCM**, un ordinateur éteint, absent du DNS ou trop lent s'ouvre sur son dernier inventaire SCCM, sous un bandeau qui dit sa date : orange après deux inventaires manqués, rouge après quatre. Joint mais illisible (accès refusé), Repère propose **Lire depuis SCCM** ; sans WinRM aussi, à côté d'**Activer WinRM** et de **Lire par DCOM**, pour voir son inventaire sans contacter l'ordinateur. Les valeurs sont celles du jour de l'inventaire : l'utilisateur devient **Dernier utilisateur**, et les écrans, la batterie et la station d'accueil n'y sont pas. **Actualiser** (F5) essaie d'abord l'ordinateur, puis SCCM s'il n'est pas joint, ou si SCCM a été choisi ou affiché depuis la dernière lecture de l'ordinateur dans cette fenêtre ; joint mais illisible, l'ordinateur affiche son erreur. Un inventaire sans date est en rouge. Si SCCM n'a pas l'ordinateur non plus, n'en a pas d'inventaire (il l'a découvert sans jamais l'inventorier) ou n'a pas pu être lu, la notification le dit, ou la fenêtre après **Lire depuis SCCM** ou **Actualiser**.

### Prendre la main

**Bureau à distance** ouvre une *nouvelle* session : la personne devant l'ordinateur perd son écran. **Prendre la main…** rejoint plutôt *sa* session, pour regarder ou contrôler, avec son accord. **Utilisateurs connectés…** dit seulement qui a une session ouverte, sans la rejoindre.

![Prendre la main sur un ordinateur où deux sessions sont ouvertes](images/prendre-la-main.png)

Prendre la main demande quelques réglages dans le domaine : voir [Administration](administration.md#prendre-la-main).

### Prochain nom

**Prochain nom**, dans la barre d'actions (ou Ctrl+N), trouve le prochain nom libre d'une série, dans l'AD et, si vous le voulez, dans SCCM. Un clic droit sur un ordinateur, **Prochain nom de cette série…**, l'ouvre directement sur sa série : `ORD-0143` donne `ORD-####`. Le bouton fait de même avec un ordinateur sélectionné.

![Les prochains noms de la série ORD-##](images/prochain-nom.png)

Pas de syntaxe à apprendre :

- tapez le début d'un nom et cliquez une série déjà dans l'AD (`ORD-## · 13`) ;
- ou tapez un vrai nom, `ORD-0143`, qui devient `ORD-####`.

Repère montre le nom en blocs : un clic fixe un bloc ou le fait varier. Pour écrire un modèle vous-même, `#` est un chiffre et `@` une lettre : `ORD-@@@-####` donne `ORD-AAA-0001`, puis `ORD-AAB-0001` après `ORD-AAA-9999`. **Options** choisit un ordre aléatoire, comble les trous, commence à un nom donné ou évite des caractères (`IO0`).

Bon à savoir :

- un ordinateur désactivé compte comme pris ;
- **Rechercher** (ou Entrée) relit l'AD et redemande à SCCM, pour un ordinateur ajouté depuis ;
- le nom n'est **pas réservé** : quelqu'un d'autre peut le prendre entre-temps.

Avec SCCM, Repère ne demande que les noms qu'il va proposer : un nom que SCCM a est sauté, sans changer l'endroit où la série reprend. Si l'AD finit à `ORD-0100` et que SCCM a `ORD-0101` et `ORD-0150`, le prochain nom est `ORD-0102`. Chaque nom est **Dans SCCM**, **Libre dans SCCM (avec vos accès)** ou **Vérification SCCM impossible**, avec la raison. SCCM peut ne montrer qu'une partie des ordinateurs à votre compte : un nom qu'il cache paraît libre. Il faut le site dans **Paramètres › SCCM**, la console Configuration Manager sur cet ordinateur et des droits de lecture sur SCCM.

## Utilisateurs

Tapez le début du prénom, du nom, de l'identifiant ou du courriel : `bert` trouve Julie et Jean Bertrand, `julie b` seulement Julie. **Verrouillés** et **Désactivés** listent tous ces comptes, et une liste d'identifiants ou de courriels les cherche tous d'un coup.

![Les Bertrand de deux domaines](images/utilisateurs.png)

- **Déverrouiller**, sans toucher au mot de passe.
- **Nouveau mot de passe…** : un mot de passe généré et facile à dicter (`Pomme-Nuage-Lapin-47`), celui par défaut de **Paramètres**, ou un autre. Il s'affiche une fois et n'est enregistré nulle part. Pour un compte verrouillé, **Déverrouiller aussi le compte** (coché) le déverrouille une fois le mot de passe défini.
- **Désactiver…** et **Activer**.
- **Supprimer de l'AD…**, après une confirmation qui dit ce que chaque compte emporte ou laisse derrière lui : voir [plus bas](#supprimer-de-lad).
- **Propriétés…** : depuis quand le compte est verrouillé et pourquoi, l'expiration du compte et du mot de passe, et ses groupes, directs ou hérités, à ajouter ou retirer.
- **Ajouter à un groupe…** et **Retirer d'un groupe…** : plusieurs comptes à la fois. **Comparer les groupes…** met ceux de deux utilisateurs côte à côte.
- **Ordinateurs de l'utilisateur** : les ordinateurs dont la description contient son nom.

![Nouveau mot de passe pour Luc Lefebvre](images/reinitialiser.png)

![Les propriétés de Marc Durand, verrouillé après 5 mauvais mots de passe](images/proprietes.png)

### Supprimer de l'AD

**Supprimer de l'AD…** supprime un ou plusieurs utilisateurs : au clic droit (après **Désactiver…**), avec la corbeille au bout de la barre d'actions, ou avec Suppr dans la grille. **Propriétés…** a le même bouton, dans sa carte **Compte**.

Repère lit d'abord chaque compte, en arrière-plan, sur le contrôleur de domaine où il sera supprimé (le PDC du domaine, comme pour les autres modifications d'utilisateurs) ; la fenêtre reste utilisable. La décision vous revient : ce qui mérite attention est signalé, jamais refusé. Repère ne refuse que ces comptes, nommés sous **Laissés de côté** :

- le compte qui ouvre Repère ;
- les comptes intégrés du domaine (RID sous 1000, `krbtgt` et le `krbtgt_<n>` d'un contrôleur en lecture seule) ;
- les comptes d'approbation entre domaines ;
- les comptes protégés contre la suppression accidentelle : Repère le dit, et ne retire jamais cette protection.

La confirmation dit d'abord si la forêt peut rendre un compte supprimé. Elle lit la corbeille AD de la forêt (`EnabledScopes` du *Recycle Bin Feature* contient `CN=Partitions`) :

- corbeille AD activée : un administrateur du domaine peut le récupérer pendant N jours (`msDS-deletedObjectLifetime`, sinon `tombstoneLifetime`, sinon 60), avec ses groupes et ses attributs ;
- désactivée : il ne peut le récupérer que sans ses groupes, son responsable ni la plupart de ses attributs ;
- illisible : elle dit que Repère n'a pas pu le savoir.

Avec plusieurs comptes, elle compte ce qu'il faut vérifier (« À vérifier : 2 encore actifs, 1 avec une boîte aux lettres… »). Elle dit aussi où la fiche de chaque compte sera enregistrée. Ses détails donnent, pour chaque compte, en commençant par ceux qui ont quelque chose à peser :

- son nom, son identifiant, son domaine et son OU ;
- encore actif (⚠), avec sa dernière connexion, ou désactivé, et depuis quand : le dernier changement de son état, d'après les métadonnées de réplication. La dernière connexion vient de `lastLogonTimestamp`, qui peut avoir jusqu'à 14 jours de retard ;
- expiré, avec son dernier jour : la veille de son `AccountExpirationDate`, comme dans **Propriétés** ;
- membre d'un groupe protégé (privilégié), même par un groupe imbriqué (⚠), ou `adminCount = 1`, qui dit qu'il l'a été (⚠) ;
- une boîte aux lettres Exchange, que la suppression déconnecte (⚠), ou dans Exchange Online (⚠) ;
- synchronisé avec Entra ID : le compte cloud sera supprimé à la prochaine synchronisation (⚠) ;
- ses subordonnés, qui perdent leur responsable (⚠) ;
- les objets qu'il contient, supprimés avec lui (`ExchangeActiveSyncDevices`, par exemple) ;
- son dossier de base et son profil itinérant, qui restent en place ;
- son nombre de groupes.

**Annuler** est le bouton par défaut. Au-delà de 25 comptes, il faut taper leur nombre pour confirmer, comme pour les ordinateurs.

Juste avant de supprimer chaque compte, Repère enregistre sa fiche en JSON dans `%APPDATA%\Repere\Suppressions`, un fichier par compte (`2026-12-02_143005_srey_demo.local.json`) : son DN, son objectGUID, son SID, son identifiant et son UPN, son nom affiché, ses prénom et nom, son courriel, sa fonction, son service, sa société, son bureau, sa description, son matricule, ses téléphones (bureau, mobile), ses adresses de messagerie (`proxyAddresses`), son responsable et ses subordonnés, ses groupes (`memberOf`) et son groupe principal, son dossier de base et son lecteur, son profil itinérant, son script d'ouverture de session, s'il était activé, sa date de création et son expiration ; et quand, par qui et sur quel contrôleur il a été supprimé. Rien de secret. Ce n'est pas un journal d'audit : c'est ce qu'il faut pour recréer le compte, ou remettre ce qu'une restauration sans la corbeille AD perd. Si la fiche ne peut pas être enregistrée, le compte n'est pas supprimé ; si l'AD refuse la suppression, la fiche est retirée.

Une fiche contient des données personnelles : Repère la garde un an. Chaque fois qu'il supprime des utilisateurs, il efface de ce dossier les fiches de plus d'un an, d'après la date de leur nom, et ne touche à aucun autre fichier. Pour en garder une plus longtemps, copiez-la ailleurs.

Pour supprimer, Repère relit le compte sur ce contrôleur, et le refuse de nouveau s'il est de ceux qu'il laisse de côté. Si l'AD refuse la suppression parce que le compte contient des objets (des appareils ActiveSync…), Repère supprime ces objets, avec tout ce qu'ils contiennent, puis le compte. Il le cherche enfin sur ce contrôleur : la ligne ne quitte la grille qu'une fois le compte introuvable ; si le contrôleur ne peut pas le confirmer, le rapport le dit (⚠) et la ligne reste. Le rapport donne ✔, ✖ ou ⚠ pour chaque compte, et les **Propriétés** ouvertes des comptes supprimés se ferment.

Repère ne restaure pas un compte : avec la corbeille AD, `Restore-ADObject` ou le Centre d'administration Active Directory (**Deleted Objects**) le rend, et par défaut seul un administrateur du domaine peut l'y voir et le restaurer. Les droits qu'il faut pour supprimer et pour restaurer : voir [Administration](administration.md#supprimer-des-utilisateurs).

## Groupes

Cherchez par nom ou par description, ou trouvez les groupes **Sans membres**. **Propriétés…** liste les membres, de toute la forêt, et les groupes dont le groupe fait partie ; on y ajoute et retire des membres, et un membre s'ouvre d'un clic.

![Les propriétés de GG-Accueil](images/groupes.png)

## DHCP

La page **DHCP** (Ctrl+4) dit quel ordinateur a une adresse IP, et à quel point une étendue est pleine. Elle lit les serveurs DHCP et ne change rien sur eux.

![La page DHCP : les serveurs ajoutés et leurs étendues à gauche, les baux de l'étendue Postes à droite](images/dhcp.png)

Pour commencer :

1. **Ajouter ou retirer des serveurs…**, à gauche, et cochez ceux que vous voulez lire.
2. Cliquez sur une étendue pour voir ses baux. Le champ de recherche la trouve par son nom, son serveur ou une adresse IP.

Il faut les outils RSAT du serveur DHCP sur votre ordinateur, et le droit de lire chaque serveur : voir [Administration](administration.md#dhcp).

### Serveurs et étendues

Repère n'interroge que les serveurs ajoutés : un site qui en a beaucoup n'est pas lu en entier d'un coup. Vos serveurs sont gardés d'une fois à l'autre.

- **Ajouter ou retirer des serveurs…** liste ceux que l'AD autorise : cochez pour ajouter, décochez pour retirer, puis **Appliquer**. Quand l'AD n'en autorise qu'un ou deux, ils sont tous lus, sans rien à choisir.
- Un clic sur un serveur replie ses étendues, un autre les déplie. Repère s'en souvient. Un serveur replié est lu quand même : pour qu'il ne le soit plus, retirez-le.
- Deux serveurs en basculement ne font qu'une entrée (**DHCP-01 ⇄ DHCP-02**) dès que l'un d'eux a été lu.
- Un serveur qui ne répond pas dit pourquoi sous son nom : voir [Dépannage](depannage.md#dhcp).
- **… entrées de l'AD sans FQDN, jamais lues**, sous les serveurs : l'AD autorise ces serveurs sous une adresse IP ou un nom court. Repère ne les interroge pas. **Tout afficher** les nomme, et le [dépannage](depannage.md#dhcp) dit comment les corriger.

Sous chaque serveur, ses étendues IPv4, avec le pourcentage d'adresses utilisées. La barre devient rouge à partir de 90 %, et une étendue désactivée est marquée **inactive**. Les étendues DHCPv6 et de multidiffusion ne sont pas montrées. Quand la liste défile, le serveur dont vous parcourez les étendues reste affiché en haut. Une recherche montre aussi les étendues des serveurs repliés.

Glissez le bord droit de la liste pour l'élargir ou la réduire ; un double-clic lui rend sa largeur de départ. Repère garde la largeur choisie.

### Baux et réservations

L'étendue choisie montre sa plage, la durée de ses baux et ses adresses utilisées et libres (**16 sur 200 utilisées**, **184 libres**), avec une barre rouge à partir de 90 %. Les baux, les réservations et les adresses refusées comptent parmi les utilisées. Quand son basculement n'est pas normal, la ligne sous son nom le dit (**basculement : partenaire arrêté**, par exemple) ; cet état se lit avec le serveur, donc **Tout actualiser** le relit. **Baux** et **Réservations** changent de liste.

| Colonne | Ce qu'elle dit |
|---|---|
| **État** | Un bail est **Actif**, **Réservé**, **Expiré**, **Refusé** (un appareil a trouvé l'adresse déjà prise) ou **Offert**. Une réservation est **Utilisée** ou **Libre**. |
| **Nom** | Le nom que l'appareil s'est donné |
| **Adresse IP**, **Adresse MAC** | |
| **Expire** | Quand le bail se termine |

**Colonnes** ajoute **Nom d'hôte**, **Description**, **Serveur** et **Étendue**.

Sur une ligne :

- **Ouvrir l'ordinateur**, ou un double-clic, cherche dans l'AD l'ordinateur de ce nom et ouvre ses **Propriétés**. Si l'AD n'en a aucun, la barre du bas le dit. Un bail sans nom utilisable (aucun, ou le **BAD_ADDRESS** d'une adresse refusée) n'a pas d'ordinateur à ouvrir.
- Le clic droit propose aussi **Copier** : l'adresse IP (Ctrl+C), l'adresse MAC, le nom ou les lignes (Ctrl+Maj+C).

Repère cherche l'ordinateur par le nom d'hôte du bail (d'abord dans le domaine du serveur DHCP), et par son compte : un ordinateur renommé dans l'AD seulement est trouvé.

> **Le nom ne prouve pas l'identité d'un appareil.** C'est celui que l'appareil s'est donné, et un appareil peut emprunter le nom d'un autre ordinateur.

**Filtrer les résultats** garde les lignes qui contiennent un texte, et **Filtres** filtre une colonne. **Exporter** enregistre en CSV les lignes affichées. Un export liste l'adresse MAC et le nom de chaque appareil : gardez-le là où seule votre équipe peut le lire.

### Trouver une étendue ou un appareil

Le champ en haut à gauche (Ctrl+F) cherche une étendue ou un serveur parmi ceux ajoutés, pas dans les baux. La liste ne garde que ce qui est trouvé ; Échap la ramène en entier.

| Vous tapez | Repère montre |
|---|---|
| une adresse IP complète, `10.0.1.14` | l'étendue qui la contient, avec ses baux |
| un nom d'étendue ou un début d'adresse, `Wi-Fi` ou `10.0.1` | les étendues trouvées ; Entrée ouvre la première |
| un serveur, `DHCP-01` | toutes ses étendues |

Pour trouver un appareil, ouvrez son étendue, puis tapez son nom, son adresse IP ou son adresse MAC (avec ou sans séparateurs) dans **Filtrer les résultats**, à droite. Une adresse IP complète ne garde que cette adresse. Si vous l'avez tapé à gauche et que rien n'est trouvé, le bouton sous le champ (**Filtrer Postes sur « ORD-01 »**) le cherche dans l'étendue affichée. Si vous ne connaissez pas l'étendue d'un ordinateur, la [carte Réseau (DHCP)](#la-carte-réseau-dhcp) de ses **Propriétés** montre son bail.

### Ce que Repère lit, et quand

Rien ne se lit en arrière-plan ni à intervalles réguliers.

- **À l'ouverture de la page** : les serveurs ajoutés et leurs étendues.
- **Quand vous choisissez une étendue**, ou cherchez une adresse IP complète : les baux et les réservations de cette étendue. Leur nombre ne s'affiche qu'une fois l'étendue lue.
- **Avec Actualiser** (F5), à côté du nom de l'étendue : les baux, les réservations et les adresses utilisées de l'étendue affichée. Les lignes et la sélection restent en place pendant la lecture. Sans étendue affichée, F5 relit tout.
- **Avec Tout actualiser** (Ctrl+F5), en bas à gauche : la liste des serveurs, les serveurs ajoutés et les étendues déjà lues.

D'ici là, Repère garde ce qu'il a lu. **Expire** et « lu il y a 5 min » avancent avec l'heure sans rien relire ; l'info-bulle de « lu » donne la date et l'heure de la lecture. Un filtre sur **Expire** suit aussi : un bail coché sous « dans 14 h » n'y est plus quand il passe à « dans 13 h ».

### La carte Réseau (DHCP)

Les **Propriétés** d'un ordinateur ont une carte **Réseau (DHCP)**, après **Connexion** : le bail de cet ordinateur.

![La carte Réseau (DHCP) dans les Propriétés de ORD-01](images/dhcp-carte.png)

Repère prend l'adresse IPv4 que le DNS donne pour le nom DNS de l'ordinateur (la première, s'il y en a plusieurs), la cherche dans les serveurs ajoutés (sans interroger ceux dont les étendues connues ne peuvent pas la contenir) et s'arrête au premier bail trouvé. **Voir dans DHCP** ouvre la page DHCP sur ce bail : l'étendue qui contient l'adresse, filtrée sur elle.

Si le nom d'hôte du bail n'est pas celui de l'ordinateur, la carte ajoute **Nom dans DHCP** avec *Le DNS donne … pour … : un ancien enregistrement ?* : l'adresse du DNS est sans doute celle d'un autre ordinateur.

La carte se lit à l'ouverture des **Propriétés** et quand vous les relisez (F5). Sans DHCP, aucune fenêtre ne montre d'échec : la carte n'apparaît pas quand

- les outils RSAT du serveur DHCP manquent ;
- aucun serveur n'est ajouté sur la page DHCP ;
- l'AD n'autorise aucun serveur DHCP, ou n'en donne pas la liste.

Une liste de serveurs illisible est relue après 5 minutes, et un serveur qui a échoué n'est pas redemandé par les Propriétés suivantes avant 5 minutes, sauf par F5 ou par **Tout actualiser** sur la page DHCP. Les messages de la carte : voir [Dépannage](depannage.md#dhcp).

## Paramètres

Le bouton **Paramètres**, en haut à droite, a ces pages :

- **Apparence** : mode clair ou sombre, thèmes (ou les vôtres, avec l'éditeur), police, taille du texte, densité, et la langue, français ou anglais. Après un changement de langue, **Redémarrer Repère** ferme Repère et le relance dans la langue choisie.
- **Déplacer vers** : les OU proposées pour déplacer un ordinateur.
- **Redémarrage** : le délai et le message proposés par **Redémarrer…**.
- **Mots de passe** : un mot de passe généré, de 2 à 6 mots (3 par défaut ; 14 caractères au moins, pour que le domaine l'accepte), ou toujours le même mot de passe temporaire, gardé chiffré pour votre compte Windows.
- **SCCM** : le code du site et le serveur où **Prochain nom…** vérifie et où **Caractéristiques** lit l'inventaire, tous les combien le site inventorie les ordinateurs (7 jours par défaut), et **Tester**, qui dit si le site répond, par quel serveur, et si l'inventaire de cet ordinateur est lisible.
- **Raccourcis** : la liste des raccourcis clavier.

Tout s'enregistre sans bouton : en quittant une case, en changeant de page ou en fermant la fenêtre.

Sous le numéro de version, **Nouveautés** montre ce que la version a apporté. Cette fenêtre s'ouvre aussi d'elle-même au premier lancement d'une nouvelle version.

![Le mode et les thèmes](images/apparence.png)

## Raccourcis clavier

| Où | Touches | Pour |
|---|---|---|
| Fenêtre principale | Ctrl+1, Ctrl+2, Ctrl+3, Ctrl+4 | Ordinateurs, Utilisateurs, Groupes, DHCP |
| | Ctrl+F | Aller au champ de recherche |
| | Entrée | Rechercher |
| | F5 | Relancer la recherche |
| | Échap | Arrêter la recherche |
| | Ctrl+N | Prochain nom… (page Ordinateurs) |
| | ↓ (champ de recherche) | Recherches récentes |
| Résultats | ↓ ↑ | Parcourir les résultats |
| | Ctrl+A | Tout sélectionner |
| | Ctrl+C | Copier les noms sélectionnés (les identifiants sur Utilisateurs), ou le texte sélectionné |
| | Ctrl+Maj+C | Copier les lignes sélectionnées |
| | Glisser sur un texte | Sélectionner ce texte, pour en copier une partie |
| | Clic droit ou Maj+F10 | Toutes les actions |
| | Double-clic | Propriétés… |
| | Alt+↑, Alt+↓ | Déplacer une action d'Accès rapide, en haut du clic droit (page Ordinateurs) |
| Ordinateurs | F2 | Modifier la description… |
| | Suppr | Supprimer de l'AD… (avec confirmation) |
| | Alt+Entrée | Propriétés… |
| Caractéristiques | F5 | Lire de nouveau |
| | Ctrl+C | Copier le rapport |
| | Échap | Arrêter la lecture, puis fermer la fenêtre |
| Utilisateurs | Suppr | Supprimer de l'AD… (avec confirmation) |
| DHCP | Ctrl+F | Aller au champ de recherche |
| | Entrée (champ de recherche) | Ouvrir la première étendue trouvée |
| | ↓ ↑ (liste des serveurs) | Parcourir les serveurs et les étendues ; Entrée ouvre l'étendue, ou replie le serveur |
| | ← → (bord de la liste) | Changer la largeur de la liste |
| | Ctrl+C | Copier les adresses IP sélectionnées |
| | F5 | Lire de nouveau l'étendue affichée |
| | Ctrl+F5 | Tout actualiser |
| | Échap | Effacer la recherche, puis le filtre (le filtre d'abord dans son champ) |
| Propriétés | F5 | Lire de nouveau |
| | Échap | Annuler la modification en cours, puis fermer la fenêtre |

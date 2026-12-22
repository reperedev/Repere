# Administration

*[English](../en/administration.md) · [Retour au README](../../README.md)*

Pour installer Repère pour une équipe, le régler et savoir ce qu'il demande au domaine.

## Installer pour une équipe

Le zip d'une release contient tout ce qu'il faut : extrayez-le dans un dossier partagé ou sur chaque poste, et donnez un raccourci vers **Repère.cmd**. Repère.cmd :

- trouve une PowerShell 7.5 ou plus récente, et propose de l'installer avec winget s'il n'y en a pas ;
- débloque les fichiers téléchargés, pour que Windows ne refuse pas de les exécuter ;
- lance Repère sans fenêtre de console.

**Dans un dossier partagé, les techniciens ne doivent pouvoir que le lire.** Quiconque peut modifier les fichiers de Repère exécute son propre code avec les droits de chaque technicien qui l'ouvre : ses mots de passe LAPS, ses clés BitLocker, ses réinitialisations de mots de passe. Ne donnez l'accès en écriture qu'à qui publie Repère. Avant d'extraire le zip, débloquez-le (clic droit › Propriétés › Débloquer), pour que ses fichiers ne soient pas marqués comme téléchargés : Repère.cmd ne peut pas retirer cette marque dans un dossier où son utilisateur ne peut pas écrire, même si Repère démarre quand même.

Chaque personne garde ses propres paramètres (voir plus bas). Repère agit avec les droits de la personne qui l'ouvre : il n'a besoin d'aucun compte de service ni d'aucune installation sur les contrôleurs de domaine.

## Options de lancement

Elles s'ajoutent à la cible du raccourci, après `Repère.cmd` :

```
"C:\Outils\Repere\Repère.cmd" -Domains a.local,b.local
```

| Option | Effet |
|---|---|
| `-Domains a.local,b.local` | Les domaines proposés. Par défaut, toute la forêt. |
| `-MoveRoots "OU=Postes,DC=…;OU=Kiosques,DC=…"` | Limite **Déplacer vers…** à ces OU, à la place de celles de **Paramètres**. Pratique pour un raccourci partagé. |
| `-Language fr` ou `-Language en` | Repère en français ou en anglais. Sans elle, Repère prend la langue choisie dans **Paramètres**, ou celle de Windows au premier lancement. |
| `-NoUpdateCheck` | Ne cherche pas de nouvelle version. |

Une liste s'écrit sans espace après les virgules.

## Ce que le domaine doit permettre

Repère ne demande aucun droit de plus que la console : chaque action réussit si votre compte peut la faire dans *Utilisateurs et ordinateurs Active Directory*.

| Pour | Il faut |
|---|---|
| Chercher | lire l'AD (tout utilisateur du domaine). |
| Modifier la description, déplacer, activer, désactiver, supprimer | les droits correspondants sur l'OU de l'ordinateur. |
| Clés BitLocker | lire les informations de récupération BitLocker ; les supprimer demande le droit de supprimer ces objets. |
| Mot de passe LAPS | lire le mot de passe LAPS de ces ordinateurs, et, pour Windows LAPS chiffré, le déchiffrer. |
| Utilisateurs : déverrouiller, nouveau mot de passe, groupes | les droits délégués au soutien sur ces comptes et ces groupes. |
| Utilisateurs : supprimer de l'AD | *Supprimer* sur ces comptes, ou *Supprimer des objets Utilisateur* sur leur OU ; et *Supprimer la sous-arborescence* pour un compte qui contient des objets (appareils ActiveSync…). Voir [Supprimer des utilisateurs](#supprimer-des-utilisateurs). |
| Outils à distance, Caractéristiques, Redémarrer | être administrateur de l'ordinateur. Caractéristiques et PowerShell à distance utilisent WinRM, ou DCOM. |
| Prochain nom avec SCCM, Caractéristiques lues depuis SCCM | la console Configuration Manager sur l'ordinateur où Repère est ouvert, et des droits de lecture sur SCCM. |
| DHCP, carte Réseau (DHCP) | les outils RSAT du serveur DHCP sur l'ordinateur où Repère est ouvert, et le groupe *Utilisateurs DHCP* sur chaque serveur à lire. Voir [DHCP](#dhcp). |

### WinRM

**Caractéristiques**, **PowerShell à distance** et **Forcer les stratégies** passent par WinRM. Quand il n'est pas actif sur l'ordinateur visé, Repère propose de l'activer le temps de l'opération, puis le remet comme il était. **Lire par DCOM** lit les caractéristiques sans WinRM.

### Prendre la main

Il faut être administrateur de l'ordinateur, et :

- la stratégie *Définir les règles de contrôle à distance des sessions utilisateur des services Bureau à distance* (Configuration ordinateur › Modèles d'administration › Composants Windows › Services Bureau à distance › Hôte de la session Bureau à distance › Connexions) ;
- `AllowRemoteRPC = 1` (DWORD) dans `HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server`, pour lister les sessions ;
- la règle de pare-feu *Remote Desktop - Shadow (TCP-In)*.

### Supprimer des utilisateurs

Repère lit chaque compte et le supprime sur le PDC de son domaine, comme ses autres modifications d'utilisateurs. Pour savoir si un compte est dans un groupe protégé, même par un groupe imbriqué, il lit son attribut `tokenGroups` : un domaine durci peut le refuser, et la confirmation dit alors *Groupes protégés non vérifiés*. Ce n'est pas une erreur.

Restaurer un compte supprimé demande plus que le supprimer : par défaut, seuls les administrateurs du domaine voient le conteneur **Deleted Objects** et ont le droit *Reanimate Tombstones* sur le domaine. Ces droits peuvent se déléguer (`dsacls`), mais Repère ne le suppose pas : la confirmation dit qu'un administrateur du domaine peut récupérer le compte, pas celui qui le supprime.

Sur le contrôleur de domaine, chaque suppression laisse l'événement 4726 (*Un compte d'utilisateur a été supprimé*) dans le journal Sécurité, et 5141 (*Un objet du service d'annuaire a été supprimé*) quand l'audit des modifications du service d'annuaire est activé. La fiche que Repère enregistre avant chaque suppression n'est pas un journal d'audit : voir le [guide](guide.md#supprimer-de-lad).

### DHCP

La page **DHCP** et la carte **Réseau (DHCP)** des Propriétés lisent les serveurs avec le module PowerShell *DhcpServer*. Repère ne change rien sur les serveurs.

- **Outils** : sur l'ordinateur du technicien, les outils RSAT du serveur DHCP, qui donnent le module : `Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0`. Rien à installer sur les serveurs.
- **Droits** : lire suffit. Le compte du technicien doit être membre du groupe *Utilisateurs DHCP* de chaque serveur à lire. Qu'il suffise dépend du site : voir la sonde, plus bas.
- **Réseau** : le module lit les serveurs à distance par RPC, comme la console DHCP, et non par WinRM : il appelle le fournisseur WMI DHCP de l'ordinateur du technicien (fourni avec les outils RSAT), qui appelle le serveur. Le pare-feu doit laisser passer le RPC du poste vers chaque serveur DHCP (TCP 135 et les ports RPC dynamiques). Pour vérifier, lancez `Get-DhcpServerv4Scope -ComputerName NOM-DU-SERVEUR` depuis le poste.
- **Serveurs** : ceux que l'AD autorise comme serveurs DHCP. Un serveur qui n'y est pas n'apparaît pas.
- **Charge** : à la demande seulement, rien en arrière-plan ni à intervalles. Sur la page, une seule lecture à la fois par serveur (la carte des Propriétés lit à part, avec ses propres lectures), les serveurs côte à côte (quatre au plus), et ce qui est lu est gardé jusqu'à **Tout actualiser** (une étendue seule : **Actualiser**, F5 ; la carte : F5 dans les Propriétés). Une liste de serveurs illisible est relue après 5 minutes, et un serveur qui a échoué pour la carte n'est pas redemandé avant 5 minutes. Chaque serveur d'une paire en basculement donne ses étendues (trois petits appels chacun) ; seuls les baux et les réservations d'une étendue se lisent par un seul des deux : le premier par son nom qui répond, l'autre seulement s'il échoue. Les noms des baux sont cherchés dans l'AD, 50 par requête et par domaine.
- **Choix** : les serveurs ajoutés sont gardés dans `parametres.json`, sous `DhcpAdded` ; un serveur nouveau dans l'AD n'est lu qu'une fois ajouté. Quand l'AD n'en autorise qu'un ou deux, ils sont tous lus.

Avant de compter dessus, vérifiez la lecture sur place. `tools\Test-DhcpRead.ps1` est un seul fichier, à copier sur le poste et à lancer avec le compte du technicien : `pwsh -NoProfile -ExecutionPolicy Bypass -File Test-DhcpRead.ps1`. Il ne fait que lire. Il dit comment le module se charge, ce que répond chaque serveur autorisé (ou son refus), la durée de chaque lecture et les limites de temps qui conviendraient. Il n'affiche ni serveur, ni adresse, ni nom : des nombres, des durées et des codes d'erreur, qu'on peut coller dans un ticket. Relisez la sortie avant de la coller. `-Server` ne lit qu'un serveur.

## Où Repère garde ses paramètres

Dans `%APPDATA%\Repere`, un fichier par partie, pour qu'un fichier abîmé ne fasse perdre que la sienne :

| Fichier | Contient |
|---|---|
| `apparence.json` | le mode, le thème et vos thèmes, la police, la taille du texte, la densité |
| `parametres.json` | **Déplacer vers**, le site SCCM, la langue, les serveurs DHCP ajoutés (`DhcpAdded`), et la dernière version lancée, pour montrer **Nouveautés** une fois par mise à jour |
| `recherche.json` | le domaine, le type de recherche et les recherches récentes |
| `redemarrage.json` | le délai et le message de **Redémarrer…** |
| `motdepasse.json` | le choix de mot de passe, le nombre de mots d'un mot de passe généré, et le mot de passe par défaut, chiffré pour votre compte Windows |
| `prochainnom.json` | les modèles récents, les domaines cochés et les options de **Prochain nom…** |
| `accesrapide.json` | les actions épinglées dans **Accès rapide**, en haut du clic droit, dans leur ordre |
| `fenetre.json` | la taille et la place de la fenêtre, et la page affichée |
| `domaines.json` | les domaines de la forêt lus la dernière fois, pour démarrer sans attendre le contrôleur de domaine |

Supprimer un fichier, Repère fermé, remet sa partie par défaut. Un fichier illisible est gardé tel quel et mis de côté sous `.illisible` au prochain enregistrement.

À côté, le dossier `Suppressions` garde la fiche de chaque utilisateur supprimé de l'AD, un fichier JSON par compte. Elles contiennent des données personnelles : celles de plus d'un an sont effacées à la suppression suivante. Si vous retirez Repère d'un poste, supprimez aussi ce dossier. Voir le [guide](guide.md#supprimer-de-lad).

## Mises à jour

Au lancement, Repère demande à GitHub la dernière release ; s'il y en a une plus récente, un point apparaît sur **Paramètres**, avec un lien pour la télécharger. Rien n'est installé tout seul : remplacez le dossier par celui du nouveau zip, les paramètres restent. `-NoUpdateCheck` désactive cette vérification.

## Pour les développeurs

Le dépôt contient aussi ce que le zip n'a pas :

- `src\FakeAD` : un AD fictif pour essayer Repère sans domaine (`-FakeAD`, depuis le dépôt seulement) ;
- `tests` : les tests unitaires (Pester) et les tests de l'interface (`Test-RepereUI.ps1`) ;
- `tests\Test-Changed.ps1` : lance seulement les tests unitaires des fichiers modifiés sur la branche, et nomme les sessions des tests de l'interface qui passent par eux (`-UI` les lance aussi). `tests\TestMap.psd1` dit quels tests vont avec chaque fichier ;
- `.githooks\pre-push` : avant chaque push, lance les vérifications rapides (`tests\Test-Changed.ps1 -Quick`, environ 20 secondes). À activer une fois dans chaque clone avec `git config core.hooksPath .githooks` ; `git push --no-verify` les saute ;
- `tests\Capture-Docs.ps1` : refait les captures de cette documentation, en français et en anglais (`-Language en`) ;
- `tools\Test-DhcpRead.ps1` : la sonde de lecture DHCP décrite plus haut, essayée sur un faux module DhcpServer (`src\FakeAD\FakeDhcp.psm1`) ;
- `tools\New-RepereRelease.ps1` : construit le zip d'une release et ses notes, tirées du [journal des versions](../../CHANGELOG.md). La version doit aussi être dans [CHANGELOG.en.md](../../CHANGELOG.en.md), que **Nouveautés** montre en anglais.

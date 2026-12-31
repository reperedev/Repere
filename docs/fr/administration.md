# Administration

*[English](../en/administration.md) · [Retour au README](../../README.md)*

Pour installer Repère pour une équipe, le régler et savoir ce qu'il demande au domaine.

- [Installer pour une équipe](#installer-pour-une-équipe)
- [Options de lancement](#options-de-lancement)
- [Droits](#droits)
- [WinRM](#winrm)
- [Prendre la main](#prendre-la-main)
- [Supprimer des utilisateurs](#supprimer-des-utilisateurs)
- [SCCM](#sccm)
- [DHCP](#dhcp)
- [Où Repère garde ses paramètres](#où-repère-garde-ses-paramètres)
- [Mises à jour](#mises-à-jour)

## Installer pour une équipe

1. **Débloquez le zip** avant de l'extraire : clic droit › Propriétés › Débloquer.
2. Extrayez-le dans un dossier partagé, ou sur chaque poste.
3. Dans un dossier partagé, **donnez aux techniciens la lecture seule**.
4. Donnez-leur un raccourci vers **Repère.cmd**.

> **Quiconque peut modifier les fichiers de Repère agit avec les droits de chaque technicien qui l'ouvre** : mots de passe LAPS, clés BitLocker, réinitialisations. Ne donnez l'écriture qu'à la personne qui publie Repère.

Repère.cmd trouve PowerShell 7.6 ou plus récent, propose de l'installer avec winget s'il manque, débloque les fichiers et lance Repère sans fenêtre de console. Il ne peut pas les débloquer dans un dossier en lecture seule, d'où l'étape 1. Repère démarre quand même sans elle.

Rien à installer sur les contrôleurs de domaine, et aucun compte de service. Chaque personne garde [ses propres paramètres](#où-repère-garde-ses-paramètres).

## Options de lancement

Ajoutez-les à la cible du raccourci, après `Repère.cmd` :

```
"C:\Outils\Repere\Repère.cmd" -Domains a.local,b.local
```

| Option | Effet |
|---|---|
| `-Domains a.local,b.local` | Les domaines proposés. Par défaut, toute la forêt. |
| `-MoveRoots "OU=Postes,DC=…;OU=Kiosques,DC=…"` | Limite **Déplacer vers…** à ces OU, à la place de celles des **Paramètres**. |
| `-Language fr` ou `-Language en` | La langue. Sans elle : celle des **Paramètres**, ou celle de Windows au premier lancement. |
| `-NoUpdateCheck` | Ne cherche pas de nouvelle version. |

Une liste s'écrit sans espace après les virgules.

## Droits

Repère agit avec les droits de la personne qui l'ouvre. Une action réussit si son compte peut la faire dans *Utilisateurs et ordinateurs Active Directory*.

| Pour | Il faut |
|---|---|
| Chercher | lire l'AD : tout utilisateur du domaine le peut |
| Modifier la description, déplacer, activer, désactiver ou supprimer un ordinateur | ces droits sur son OU |
| Clés BitLocker | lire les informations de récupération BitLocker ; pour supprimer une clé, le droit de supprimer ces objets |
| Mot de passe LAPS | lire le mot de passe LAPS de l'ordinateur, et le déchiffrer si Windows LAPS le chiffre |
| Déverrouiller un compte, donner un mot de passe, changer des groupes | ces droits, délégués sur ces comptes et ces groupes |
| Supprimer un utilisateur | voir [plus bas](#supprimer-des-utilisateurs) |
| Outils à distance, Caractéristiques, Redémarrer | être administrateur de l'ordinateur |
| Inventaire SCCM, Prochain nom avec SCCM | voir [SCCM](#sccm) |
| DHCP | voir [DHCP](#dhcp) |

## WinRM

**Caractéristiques** et **PowerShell à distance** passent par WinRM. S'il n'est pas actif sur l'ordinateur, Repère propose de l'activer le temps de l'opération, puis le remet comme il était. **Lire par DCOM** s'en passe, pour les Caractéristiques.

**Tant que WinRM est activé**, l'ordinateur a une règle de pare-feu et une tâche planifiée, toutes deux nommées `Repere-WinRM-<utilisateur>`. La règle ne laisse entrer que le poste du technicien. Quand la dernière fenêtre ou le dernier terminal qui s'en sert se ferme, Repère lance la tâche : elle supprime la règle, remet WinRM comme avant, puis se supprime elle-même. Si Repère ne peut pas le faire, la tâche s'exécute d'elle-même après quelques heures, ou au prochain démarrage de l'ordinateur. Si un autre technicien s'en sert encore, WinRM reste activé jusqu'à ce qu'il ait fini.

**Forcer les stratégies (gpupdate)** fonctionne sans WinRM. Avec les outils de gestion des stratégies de groupe (GPMC) sur le poste du technicien, l'ordinateur et chaque session ouverte sont mis à jour. Sans eux, ou en cas d'échec, seul l'ordinateur l'est, par une tâche planifiée temporaire (par WinRM, sinon par DCOM).

## Prendre la main

Il faut être administrateur de l'ordinateur, et :

1. La stratégie *Définir les règles de contrôle à distance des sessions utilisateur des services Bureau à distance*, dans Configuration ordinateur › Modèles d'administration › Composants Windows › Services Bureau à distance › Hôte de la session Bureau à distance › Connexions.
2. `AllowRemoteRPC = 1` (DWORD) dans `HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server`, pour lister les sessions.
3. La règle de pare-feu *Remote Desktop - Shadow (TCP-In)*.

## Supprimer des utilisateurs

**Pour supprimer** : *Supprimer* sur les comptes, ou *Supprimer des objets Utilisateur* sur leur OU. Un compte qui contient des objets, comme des appareils ActiveSync, demande aussi *Supprimer la sous-arborescence*.

**Pour restaurer**, il faut plus. Par défaut, seuls les administrateurs du domaine voient **Deleted Objects** et ont le droit *Reanimate Tombstones*. Ces droits se délèguent avec `dsacls`.

**Dans le journal Sécurité** du contrôleur de domaine, chaque suppression laisse l'événement 4726. L'événement 5141 s'y ajoute si l'audit des modifications du service d'annuaire est activé.

**« Groupes protégés non vérifiés »**, dans la confirmation, n'est pas une erreur : un domaine durci peut refuser la lecture de `tokenGroups`.

**« Appartenance à DnsAdmins non vérifiée »** : Repère n'a pas pu chercher ce groupe dans le domaine. Vérifiez vous-même que le compte n'en est pas membre avant de le supprimer.

Ce que Repère lit et enregistre avant de supprimer : [Référence](reference.md#supprimer-un-utilisateur).

## SCCM

Facultatif. SCCM sert à deux choses : vérifier les noms de **Prochain nom**, et montrer l'inventaire d'un ordinateur éteint dans **Caractéristiques**.

1. Installez la console Configuration Manager sur l'ordinateur où Repère est ouvert.
2. Donnez au technicien des droits de lecture sur SCCM.
3. Dans **Paramètres › SCCM**, entrez le **Code du site** et le **Serveur** : le fournisseur SMS, souvent le serveur du site principal.
4. Indiquez tous les combien le site fait l'inventaire matériel. 7 jours par défaut.
5. Cliquez **Tester**.

Quand Repère se sert de SCCM à la place de l'ordinateur : [Référence](reference.md#caractéristiques-et-sccm).

## DHCP

La page **DHCP** et la carte **Réseau (DHCP)** ne font que lire. Rien à installer sur les serveurs.

| Il faut | Détail |
|---|---|
| **Les outils** | RSAT du serveur DHCP, sur l'ordinateur du technicien : `Add-WindowsCapability -Online -Name Rsat.DHCP.Tools~~~~0.0.1.0` |
| **Les droits** | Être membre du groupe *Utilisateurs DHCP* de chaque serveur à lire. |
| **Le réseau** | Le RPC du poste vers chaque serveur : TCP 135 et les ports RPC dynamiques, comme la console DHCP. WinRM n'est pas utilisé. |
| **L'autorisation** | Des serveurs autorisés dans l'AD, sous leur nom DNS complet (FQDN). Les autres ne sont jamais interrogés. |

**Pour vérifier un serveur**, depuis le poste du technicien :

```
Get-DhcpServerv4Scope -ComputerName NOM-DU-SERVEUR
```

**Pour vérifier tout le site**, copiez [`Test-DhcpRead.ps1`](../../tools/Test-DhcpRead.ps1) sur le poste (il est dans le dépôt, pas dans le zip) et lancez-le avec le compte du technicien :

```
pwsh -NoProfile -ExecutionPolicy Bypass -File Test-DhcpRead.ps1
```

Il ne fait que lire. Il dit si le module se charge, ce que répond chaque serveur, la durée des lectures et les limites de temps qui conviendraient. Sa sortie n'a ni serveur, ni adresse, ni nom, et peut donc aller dans un ticket ; relisez-la avant. `-Server` ne lit qu'un serveur.

La charge sur les serveurs et les délais : [Référence](reference.md#dhcp).

## Où Repère garde ses paramètres

Dans `%APPDATA%\Repere`, un fichier par sujet :

| Fichier | Contient |
|---|---|
| `apparence.json` | le mode, le thème, vos thèmes, le texte et la densité |
| `parametres.json` | les OU de **Déplacer vers**, SCCM, la langue, les serveurs DHCP ajoutés (`DhcpAdded`) et la dernière version lancée, pour **Nouveautés** |
| `recherche.json` | le domaine, le type de recherche et les recherches récentes |
| `redemarrage.json` | le délai et le message de **Redémarrer…** |
| `motdepasse.json` | les choix de **Mots de passe**, dont le mot de passe par défaut, chiffré pour le compte Windows |
| `prochainnom.json` | les modèles récents, les domaines et les options de **Prochain nom** |
| `accesrapide.json` | les actions épinglées dans **Accès rapide** |
| `fenetre.json` | la taille de la fenêtre, agrandie ou non, et la page affichée |
| `domaines.json` | les domaines de la forêt, pour démarrer sans attendre le contrôleur de domaine |
| `version.json` | la dernière réponse de GitHub sur les nouvelles versions, redemandée après un jour |
| `pwsh.txt` | le PowerShell 7 trouvé par `Repère.cmd` : son chemin, sa date et sa taille, et la version minimale demandée |

- **Pour remettre une partie par défaut**, fermez Repère et supprimez son fichier.
- Un fichier illisible n'est pas perdu : Repère le met de côté sous `.illisible` au prochain enregistrement.
- **Le dossier `Suppressions`** garde les fiches des utilisateurs supprimés, avec des données personnelles. Si vous retirez Repère d'un poste, supprimez ce dossier aussi. Voir [Référence](reference.md#ce-que-contient-la-fiche).

## Mises à jour

Au lancement, Repère demande à GitHub s'il existe une version plus récente. Si oui, un point apparaît sur **Paramètres**, avec un lien pour la télécharger. Rien ne s'installe tout seul.

**Pour mettre à jour**, remplacez le dossier par celui du nouveau zip. Les paramètres restent. `-NoUpdateCheck` désactive la vérification.

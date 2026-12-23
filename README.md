# 🧭 Repère

*[English](README.en.md)*

L'outil du soutien informatique pour Active Directory. Trouvez un ordinateur, un utilisateur ou un groupe en quelques lettres, dans un domaine ou dans toute la forêt, puis agissez dessus sans ouvrir la console.

![Les ordinateurs dont le nom contient ORD, ORD-01 sélectionné](docs/fr/images/apercu.png)

- **[Ordinateurs](docs/fr/ordinateurs.md)** : clés BitLocker, mot de passe LAPS, caractéristiques, prise en main, redémarrage, prochain nom libre d'une série.
- **[Utilisateurs](docs/fr/utilisateurs.md)** : déverrouillage, nouveau mot de passe facile à dicter, groupes, suppression avec une confirmation qui dit ce qui part avec le compte.
- **[Groupes](docs/fr/groupes.md)** : leurs membres, de toute la forêt.
- **[DHCP](docs/fr/dhcp.md)** : quel appareil a cette adresse IP, à quel point une étendue est pleine, et où chercher une adresse libre. En lecture seule.

Repère agit avec **vos** droits : ce que votre compte ne peut pas faire dans la console, il ne le peut pas non plus.

## Installer

Il vous faut :

- Windows, sur un ordinateur **joint au domaine** ;
- les outils **RSAT pour Active Directory** (le module PowerShell ActiveDirectory) ;
- **PowerShell 7.5** ou plus récent. S'il manque, Repère.cmd propose de l'installer.

Puis :

1. Téléchargez `Repere-<version>.zip` dans les [Releases](https://github.com/reperedev/Repere/releases).
2. Extrayez-le où vous voulez, par exemple `C:\Outils\Repere`.
3. Double-cliquez sur **Repère.cmd**. Pour l'avoir sous la main, épinglez Repère à la barre des tâches une fois ouvert.

Quand une nouvelle version sort, un point apparaît sur **Paramètres**.

## Premiers pas

1. **Choisissez où chercher** : un domaine, ou **Tous les domaines** de la forêt.
2. **Tapez quelques lettres** d'un nom à gauche (`ORD`), ou d'une description à droite (`accueil`), puis Entrée.
3. **Faites un clic droit** sur un résultat : toutes les actions sont là, groupées par sujet.

Changez de page avec **Ordinateurs**, **Utilisateurs**, **Groupes** et **DHCP** en haut de la fenêtre (Ctrl+1 à Ctrl+4). La suite : le [guide](docs/fr/guide.md).

## Documentation

| Vous… | Commencez par |
|---|---|
| **utilisez Repère** au quotidien | Le [guide](docs/fr/guide.md) : « je veux… », avec des images. Les [astuces et raccourcis](docs/fr/astuces.md). |
| **voyez un message** que vous ne comprenez pas | Le [dépannage](docs/fr/depannage.md), par message exact. |
| **installez Repère pour une équipe** | L'[administration](docs/fr/administration.md) : droits, options de lancement, SCCM, DHCP, paramètres. La [référence](docs/fr/reference.md), pour le détail. |
| **voulez modifier Repère** | [CONTRIBUTING.md](CONTRIBUTING.md), en anglais. |

Ce qui change d'une version à l'autre : le [journal des versions](CHANGELOG.md).

## Licence

[MIT](LICENSE). Les polices du dossier `src/fonts` sont sous licence SIL Open Font License 1.1.

Repère est un projet indépendant, sans lien avec Microsoft, qui ne l'approuve ni ne le soutient. Microsoft, Windows, Active Directory, PowerShell, BitLocker et Configuration Manager (SCCM) sont des marques du groupe Microsoft.

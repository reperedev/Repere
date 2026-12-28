# Groupes

*[English](../en/groups.md) · [Guide](guide.md) · [Retour au README](../../README.md)*

- [Trouver un groupe](#trouver-un-groupe)
- [Voir et changer les membres](#voir-et-changer-les-membres)
- [Les groupes dans des groupes](#les-groupes-dans-des-groupes)

## Trouver un groupe

1. Ouvrez la page **Groupes** (Ctrl+3).
2. Tapez une partie du nom, puis Entrée.

![Les groupes dont le nom contient GG, GG-Accueil sélectionné](images/page-groupes.png)

| Type de recherche | Pour trouver |
|---|---|
| **Nom contient** | par le nom : `vpn` |
| **Description contient** | par la description : `imprimantes` |
| **Sans membres** | les groupes vides |
| **Liste de noms** | plusieurs groupes d'un coup : collez leurs noms |

## Voir et changer les membres

Double-cliquez le groupe. Ses **Propriétés** listent ses membres, de toute la forêt.

![Les propriétés de GG-Accueil, avec ses membres](images/groupes.png)

- **Ajouter** : **Ajouter des membres…**, tapez le début d'un nom ou d'un identifiant, puis cochez. Le même bouton est dans la barre d'actions de la page.
- **Retirer** : cochez des membres directs, puis **Retirer…**
- **Chercher un membre** : tapez le début de son nom au-dessus de la liste. Elle montre 200 membres au plus : cherchez pour trouver les autres.
- **Ouvrir un membre** : double-cliquez-le.

Un changement prend effet à la prochaine ouverture de session de la personne, ou au prochain redémarrage de l'ordinateur.

Un ajout à un groupe privilégié, comme Admins du domaine, demande une deuxième confirmation : voir [Gérer les groupes](utilisateurs.md#gérer-les-groupes).

## Les groupes dans des groupes

Les **Propriétés** montrent aussi, sous **Membre de**, les groupes dont le groupe fait partie. Ses membres en ont les accès. Double-cliquez un de ces groupes pour remonter de l'un à l'autre.

Pour savoir d'où vient l'accès d'une personne, ouvrez plutôt ses **Propriétés** : ses groupes y sont marqués **Directe** ou **Héritée**.

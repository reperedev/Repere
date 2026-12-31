# Utilisateurs

*[English](../en/users.md) · [Guide](guide.md) · [Retour au README](../../README.md)*

- [Trouver un utilisateur](#trouver-un-utilisateur)
- [La barre d'actions](#la-barre-dactions)
- [Déverrouiller un compte](#déverrouiller-un-compte)
- [Donner un nouveau mot de passe](#donner-un-nouveau-mot-de-passe)
- [Propriétés](#propriétés)
- [Gérer les groupes](#gérer-les-groupes)
- [Trouver l'ordinateur d'une personne](#trouver-lordinateur-dune-personne)
- [Supprimer un utilisateur](#supprimer-un-utilisateur)

## Trouver un utilisateur

1. Ouvrez la page **Utilisateurs** (Ctrl+2).
2. Tapez le début du prénom, du nom, de l'identifiant ou du courriel, puis Entrée.

`bert` trouve Julie et Jean Bertrand. `julie b` ne trouve que Julie.

![Les Bertrand de deux domaines](images/utilisateurs.png)

| Type de recherche | Pour trouver |
|---|---|
| **Nom, identifiant ou courriel** | une personne |
| **Verrouillés** | tous les comptes verrouillés |
| **Désactivés** | tous les comptes désactivés |
| **Description contient** | par la description |
| **Liste d'identifiants** | plusieurs comptes d'un coup : collez leurs identifiants ou leurs courriels |

## La barre d'actions

![La barre d'actions de la page Utilisateurs, ses neuf boutons numérotés](images/barre-utilisateurs.png)

| | Bouton | |
|---|---|---|
| 1 | **Propriétés…** | [Tout le compte.](#propriétés) Un double-clic l'ouvre aussi. |
| 2 | **Déverrouiller** | [Sans toucher au mot de passe.](#déverrouiller-un-compte) |
| 3 | **Nouveau mot de passe…** | [Un utilisateur à la fois.](#donner-un-nouveau-mot-de-passe) |
| 4 | **Désactiver…** ou **Activer** | Un ou plusieurs utilisateurs. |
| 5 | **Comparer les groupes…** | [Avec deux utilisateurs sélectionnés.](#comparer-les-groupes-de-deux-personnes) |
| 6 | **Ajouter à un groupe…** | Un ou plusieurs utilisateurs. |
| 7 | **Retirer d'un groupe…** | Un ou plusieurs utilisateurs. |
| 8 | **Copier l'identifiant** | Ctrl+C |
| 9 | **Supprimer de l'AD…** | [Suppr](#supprimer-un-utilisateur) |

## Déverrouiller un compte

1. Trouvez la personne. La colonne **État** dit **Verrouillé**.
2. Cliquez **Déverrouiller**. Son mot de passe ne change pas.

**Le compte se reverrouille ?** Ouvrez ses **Propriétés** : la carte **Verrouillage** dit depuis quand il est verrouillé, le nombre de mauvais mots de passe et la date du dernier. Souvent, un téléphone ou une session oubliée utilise encore l'ancien mot de passe.

## Donner un nouveau mot de passe

1. Sélectionnez la personne, puis **Nouveau mot de passe…**
2. Gardez le mot de passe généré, facile à dicter (`Pomme-Nuage-Lapin-47`), ou choisissez **Autre** pour taper le vôtre.
3. Cliquez **Réinitialiser**.
4. Dictez ou copiez le mot de passe. **Il ne s'affiche qu'une fois.**

![Nouveau mot de passe pour Luc Lefebvre](images/reinitialiser.png)

- La personne devra changer un mot de passe généré à sa prochaine connexion.
- Si le mot de passe du compte n'expire jamais, seul **Autre** est offert.
- Si le compte est verrouillé, **Déverrouiller aussi le compte** est déjà coché.
- Repère prévient si le compte est expiré ou désactivé : un nouveau mot de passe ne suffira pas.
- Si le compte doit ouvrir sa session avec une carte à puce, **Réinitialiser** attend que vous cochiez **Réinitialiser quand même le mot de passe de ce compte à carte à puce**. Qui connaît le mot de passe a accès au réseau, sans la carte.
- Une fois copié, le mot de passe n'entre pas dans l'historique du Presse-papiers de Windows, et il est effacé du Presse-papiers après une minute.
- Le nombre de mots, ou un mot de passe toujours identique, se choisit dans les [Paramètres](parametres.md#mots-de-passe).

## Propriétés

Double-cliquez une personne.

![Les propriétés de Marc Durand, verrouillé après 5 mauvais mots de passe](images/proprietes.png)

- **Changer des valeurs** : **Modifier…**, dans une carte. Entrée enregistre, Échap annule.
- **Changer la date de fin du compte** : **Modifier l'expiration…**
- **Ouvrir son responsable** : cliquez son nom.
- **Ouvrir un groupe** : double-cliquez-le.
- **Copier une valeur** : clic droit dessus, puis **Copier**.
- **Replier une carte** : cliquez son titre.

## Gérer les groupes

**Pour une personne**, ouvrez ses **Propriétés**. Ses groupes y sont marqués **Directe** ou **Héritée**.

- **Ajouter à un groupe…** en ajoute.
- Cochez des groupes directs, puis **Retirer…** les enlève.

**Pour plusieurs personnes**, sélectionnez-les, puis **Ajouter à un groupe…** ou **Retirer d'un groupe…** dans la barre d'actions.

Un changement prend effet à la prochaine ouverture de session.

**Les groupes privilégiés**, comme Admins du domaine, peuvent donner des droits sur tout le domaine. Repère demande une deuxième confirmation avant d'y ajouter quelqu'un. Il prévient aussi quand vous en retirez votre propre compte : vous pourriez ne pas pouvoir revenir en arrière.

Dans **Retirer d'un groupe…**, « groupe privilégié : non vérifié » veut dire que Repère n'a pas pu lire ce groupe : il est peut-être privilégié. Vous pouvez quand même en retirer quelqu'un.

### Comparer les groupes de deux personnes

Pratique quand quelqu'un doit avoir « les mêmes accès que » son collègue.

1. Sélectionnez les deux personnes (Ctrl+clic).
2. Cliquez **Comparer les groupes…**

![Les groupes de Julie Bertrand et de Jean Bertrand, en trois listes](images/comparer.png)

La fenêtre montre les groupes de l'une, ceux de l'autre et ceux qu'elles ont en commun. Double-cliquez un groupe pour l'ouvrir. **Comparer avec…**, dans les **Propriétés** d'une personne, fait de même.

**Exporter** enregistre la comparaison en CSV, pour Excel. **Copier** prend les trois listes en texte.

## Trouver l'ordinateur d'une personne

Clic droit sur la personne, puis **Ordinateurs de l'utilisateur**. Dans ses **Propriétés**, c'est le bouton **Ordinateurs**. Repère cherche les ordinateurs dont la description contient son nom.

## Supprimer un utilisateur

1. Sélectionnez un ou plusieurs comptes, puis appuyez sur Suppr, ou choisissez **Supprimer de l'AD…** au clic droit.
2. Lisez la confirmation.
3. Cliquez **Supprimer**. **Annuler** est le bouton par défaut.

![La confirmation pour Julie Bertrand : encore active, avec une boîte aux lettres, synchronisée avec Entra ID](images/supprimer-utilisateur.png)

**Peut-on revenir en arrière ?** La confirmation le dit en premier. Avec la corbeille AD, un administrateur du domaine peut récupérer le compte pendant un certain nombre de jours. Sans elle, le compte revient sans ses groupes.

**Qu'est-ce qui part avec le compte ?** Les lignes ⚠ signalent ce qui mérite attention : compte encore actif, groupe protégé, boîte aux lettres, Entra ID, subordonnés.

**Repère ne refuse que quelques comptes**, nommés sous **Laissés de côté** : le vôtre, les comptes intégrés du domaine, les comptes d'approbation entre domaines, et ceux protégés contre la suppression accidentelle. Pour le reste, la décision vous revient. Au-delà de 25 comptes, il faut taper leur nombre pour confirmer.

**Repère enregistre d'abord une fiche de chaque compte**, avec ses groupes, son responsable et ses dossiers, dans `%APPDATA%\Repere\Suppressions`. Elle sert à recréer le compte. Les fiches de plus d'un an sont effacées.

Ce que Repère vérifie, ce que contient la fiche et comment restaurer un compte : [Référence](reference.md#supprimer-un-utilisateur).

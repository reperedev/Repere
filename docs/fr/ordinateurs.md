# Ordinateurs

*[English](../en/computers.md) · [Guide](guide.md) · [Retour au README](../../README.md)*

- [Trouver un ordinateur](#trouver-un-ordinateur)
- [Savoir s'il est en ligne](#savoir-sil-est-en-ligne)
- [Agir sur un ordinateur](#agir-sur-un-ordinateur)
- [Propriétés](#propriétés)
- [Dépanner à distance](#dépanner-à-distance)
- [Caractéristiques](#caractéristiques)
- [Clés BitLocker](#clés-bitlocker)
- [Mot de passe LAPS](#mot-de-passe-laps)
- [Redémarrer](#redémarrer)
- [Gérer le compte de l'ordinateur](#gérer-le-compte-de-lordinateur)
- [Prochain nom](#prochain-nom)

## Trouver un ordinateur

1. Ouvrez la page **Ordinateurs** (Ctrl+1).
2. Tapez une partie du nom à gauche (`ORD-0`), ou une partie de la description à droite (`accueil`).
3. Appuyez sur Entrée.

Un seul des deux champs suffit. Avec les deux, Repère trouve les ordinateurs qui répondent aux deux. Pour chercher autrement, changez le type de recherche :

| Type de recherche | Vous tapez à droite |
|---|---|
| **Description contient**, **Description commence par** ou **Description termine par** | une partie de la description : `accueil`, `Julie Bertrand` |
| **Sans description** | rien : ce champ disparaît |
| **Adresse IP** | l'adresse complète : `10.0.1.14`. Repère demande au DNS le nom qui lui correspond. |
| **ID de clé BitLocker** | au moins les 8 premiers caractères de l'ID que montre l'écran de récupération |
| **Liste de noms** | une liste, collée : 200 noms au plus |

### Préciser avec Avancée

**Avancée** ajoute des critères : l'emplacement (une OU, ou les OU d'un nom donné), l'état du compte, le système et la dernière connexion. **Réinitialiser** les retire tous.

![La recherche avancée : les ordinateurs désactivés des OU Communs, connectés il y a moins de 2 semaines](images/avancee.png)

### Les valeurs en orange

Une valeur en orange mérite un coup d'œil. Pointez-la pour savoir pourquoi :

- **Système** : cette version de Windows n'a plus de support ;
- **Dernière connexion** : aucune depuis 90 jours, ou jamais. L'ordinateur est probablement inutilisé.

La date de dernière connexion est exacte à 2 semaines près.

## Savoir s'il est en ligne

- Une recherche qui ne trouve qu'un ordinateur le vérifie d'elle-même.
- Pour les autres, sélectionnez-les (Ctrl+A pour tous), puis cliquez **Vérifier en ligne**.

La colonne **En ligne** donne la réponse, avec l'adresse IP. La colonne **Compte** dit autre chose : si le compte est activé dans l'AD.

## Agir sur un ordinateur

Sélectionnez un ou plusieurs ordinateurs. Les actions courantes sont dans la barre au-dessus des résultats, et toutes sont au clic droit.

### La barre d'actions

![La barre d'actions de la page Ordinateurs, ses treize boutons numérotés](images/barre-ordinateurs.png)

| | Bouton | |
|---|---|---|
| 1 | **Bureau à distance** | Ouvre une nouvelle session. |
| 2 | **Autres outils à distance** | [Prendre la main, C$, services, redémarrer…](#dépanner-à-distance) |
| 3 | **Vérifier en ligne** | [En ligne ou non, et son adresse IP.](#savoir-sil-est-en-ligne) |
| 4 | **Caractéristiques** | [Matériel, Windows et réseau.](#caractéristiques) |
| 5 | **Désactiver…** ou **Activer** | Le compte de l'ordinateur dans l'AD. |
| 6 | **Modifier la description…** | F2 |
| 7 | **Déplacer vers…** | [Vers une autre OU.](#déplacer-vers-une-autre-ou) |
| 8 | **Groupes…** | Les groupes de l'ordinateur, directs et hérités. |
| 9 | **Prochain nom libre d'une série…** | [Ctrl+N](#prochain-nom) |
| 10 | **Clés BitLocker…** | [Les clés de récupération.](#clés-bitlocker) |
| 11 | **Mot de passe LAPS…** | [Le mot de passe de l'administrateur local.](#mot-de-passe-laps) |
| 12 | **Copier le nom** | Ctrl+C |
| 13 | **Supprimer de l'AD…** | Suppr |

### Le clic droit

Les actions y sont groupées : **Active Directory**, **Clés et mots de passe**, **Outils à distance**, **Redémarrage** et **Copier**. Au clavier : Maj+F10, ou la touche Menu.

![Le clic droit, avec Accès rapide en haut et le menu Outils à distance ouvert](images/menu.png)

### Épingler vos actions dans Accès rapide

**Accès rapide**, en haut du clic droit, garde vos actions favorites à un clic.

1. Faites un clic droit sur un ordinateur, puis ouvrez le sous-menu de l'action.
2. Faites un clic droit **sur l'action elle-même**.
3. Cliquez **Épingler à l'accès rapide**.

![Un clic droit sur Mot de passe LAPS… propose de l'épingler à l'accès rapide](images/epingler.png)

- Pour retirer une action, faites un clic droit dessus dans Accès rapide, puis **Retirer de l'accès rapide**.
- Pour la déplacer, glissez-la, ou utilisez Alt+↑ et Alt+↓.

## Propriétés

Double-cliquez un ordinateur (ou Alt+Entrée). Ses **Propriétés** montrent ce que l'AD sait de lui, même s'il est éteint.

![Les Propriétés de ORD-01, rangées en cartes](images/proprietes-ordinateur.png)

- **Changer une valeur** : les cartes ont leurs boutons, comme **Description…**, **Déplacer…**, **Emplacement…**, **Géré par…** ou **Protéger**.
- **Copier une valeur** : clic droit dessus, puis **Copier**.
- **Replier une carte** : cliquez son titre. **Tout réduire** et **Tout développer** agissent sur toutes.
- **Relire** : F5.
- **Voir son bail DHCP** : **Lire le bail**, dans la carte [Réseau (DHCP)](dhcp.md#depuis-les-propriétés-dun-ordinateur).
- **Une date du mot de passe du compte en orange** : il n'a jamais changé, ou pas depuis 60 jours ou plus. Survolez-la pour savoir pourquoi. L'ordinateur le change normalement tous les 30 jours : il n'a sans doute pas contacté le domaine récemment, ou ne l'a jamais joint.

Jusqu'à 10 fenêtres **Propriétés** peuvent être ouvertes à la fois, ordinateurs, utilisateurs et groupes confondus.

## Dépanner à distance

La flèche à droite de **Bureau à distance** ouvre les autres outils.

![Le menu Autres outils à distance, ouvert par la flèche](images/bureau-a-distance.png)

| Pour | Choisissez |
|---|---|
| voir l'écran de la personne et l'aider | **Prendre la main…** |
| ouvrir votre propre session | **Bureau à distance**. La personne devant l'ordinateur perd son écran. |
| savoir qui est connecté, sans déranger | [**Utilisateurs connectés…**](#voir-qui-est-connecté) |
| ouvrir les fichiers de l'ordinateur | **Ouvrir C$** |
| appliquer les stratégies tout de suite | **Forcer les stratégies (gpupdate)** |
| ouvrir une console | **Gestion de l'ordinateur**, **Services**, **Observateur d'événements** ou **PowerShell à distance** |

Il faut être administrateur de l'ordinateur.

### Voir qui est connecté

1. Sélectionnez un ou plusieurs ordinateurs.
2. Clic droit › **Outils à distance** › **Utilisateurs connectés…**

Le tableau se remplit au fil des réponses, avec une ligne par utilisateur. Un nom ouvre les **Propriétés** de la personne, et un lien permet de prendre la main.

![Qui est connecté à quatre ordinateurs](images/utilisateurs-connectes.png)

Avec plusieurs ordinateurs sélectionnés, passez par le clic droit : la flèche à côté de **Bureau à distance** ne sert que pour un seul.

### Prendre la main

1. Sélectionnez l'ordinateur, puis cliquez la flèche et **Prendre la main…**
2. Choisissez la session de la personne.
3. Pour regarder sans agir, décochez **Contrôler la souris et le clavier (sinon, voir seulement)**.
4. Cliquez **Prendre la main**. La personne doit accepter.

![Prendre la main sur un ordinateur où deux sessions sont ouvertes](images/prendre-la-main.png)

Si cela ne fonctionne pas, il manque sans doute un réglage dans le domaine : voir [Administration](administration.md#prendre-la-main).

## Caractéristiques

**Caractéristiques…** lit l'ordinateur lui-même : matériel, Windows, réseau, écrans, batterie, station d'accueil et logiciels. En bas, les alertes disent ce qui mérite attention : un disque presque plein, une batterie usée, un ordinateur pas redémarré depuis longtemps.

![Les caractéristiques d'un portable : ses alertes, ses sections résumées et ses trois écrans](images/caracteristiques.png)

- **Aller à …**, dans une alerte, ouvre la section dont elle parle.
- **Copier** (Ctrl+C) donne le rapport en texte, à coller dans un ticket. **Copier cette section** n'en prend qu'une.
- **Exporter** l'enregistre en JSON et en texte dans `Documents\PCSpecs`. **Ouvrir le dossier** le montre.
- **Actualiser** (F5) relit l'ordinateur.
- Plusieurs fenêtres peuvent rester ouvertes, pour comparer deux ordinateurs.

### Quand l'ordinateur ne se laisse pas lire

| Repère propose | Ce que ça fait |
|---|---|
| **Activer WinRM** | L'active le temps de la lecture, puis le remet comme avant. |
| **Lire par DCOM** | Lit sans WinRM, plus lentement. |
| **Lire depuis SCCM** | Montre le dernier inventaire SCCM, sans contacter l'ordinateur. |

Si SCCM est réglé, un ordinateur éteint s'ouvre de lui-même sur son dernier inventaire. **Un bandeau en donne la date : les valeurs sont celles de ce jour-là.** Les règles exactes : [Référence](reference.md#caractéristiques-et-sccm).

## Clés BitLocker

Sélectionnez l'ordinateur, puis **Clés BitLocker…**. La clé la plus récente de chaque disque est en premier.

![Les clés BitLocker d'un ordinateur à deux disques, dont une ancienne](images/bitlocker.png)

- Une clé se copie sans être affichée. L'œil la montre.
- Une clé copiée n'entre pas dans l'historique du Presse-papiers de Windows, et elle est effacée du Presse-papiers après une minute.
- **Sélectionner les anciennes** coche les clés laissées par une réinstallation ou un disque remplacé. Suppr les supprime, après confirmation.

**La personne est devant l'écran bleu de récupération ?** Demandez-lui l'ID affiché, puis cherchez-le avec le type **ID de clé BitLocker**. Les 8 premiers caractères suffisent.

## Mot de passe LAPS

Sélectionnez un ou plusieurs ordinateurs, puis **Mot de passe LAPS…**. Repère lit Windows LAPS et l'ancien LAPS.

![Le mot de passe LAPS de deux ordinateurs](images/laps.png)

Le mot de passe reste masqué jusqu'au clic sur l'œil, et se copie sans être affiché. Repère ne l'enregistre ni ne le journalise.

Une fois copié, il n'entre pas dans l'historique du Presse-papiers de Windows, et il est effacé du Presse-papiers après une minute.

## Redémarrer

1. Sélectionnez l'ordinateur, puis faites un clic droit › **Redémarrage** › **Redémarrer…**
2. Choisissez le délai et le message. L'aperçu montre ce que la personne lira.
3. Cliquez **Redémarrer**.

![Redémarrer ORD-01 : le délai, le message et son aperçu](images/redemarrer.png)

- Le délai est de 7 jours au plus.
- **Annuler le redémarrage** l'annule tant que le délai court.
- **Enregistrer comme valeurs par défaut** garde ce délai et ce message pour la prochaine fois.
- Repère prévient quand c'est un contrôleur de domaine, un serveur ou votre propre ordinateur.

## Gérer le compte de l'ordinateur

| Pour | Faites |
|---|---|
| changer la description | F2. Avec plusieurs ordinateurs, elle est remplacée sur tous. |
| désactiver ou activer | **Désactiver…** ou **Activer** |
| ajouter à un groupe ou en retirer | clic droit › **Active Directory** › **Ajouter à un groupe…** ou **Retirer d'un groupe…** |
| supprimer de l'AD | Suppr. Les clés BitLocker partent avec l'ordinateur : copiez-les avant, au besoin. |

Avant de désactiver ou de supprimer, ou d'activer plusieurs ordinateurs, Repère demande confirmation. Au-delà de 25 ordinateurs, il faut taper leur nombre. Repère ne désactive, ne déplace et ne supprime jamais un contrôleur de domaine, ni l'ordinateur où il est ouvert.

Avant une suppression, la confirmation dit si la corbeille AD est activée. Si oui, un administrateur du domaine peut récupérer le compte de l'ordinateur pendant un certain nombre de jours, avec ses groupes et ses attributs. Sinon, le compte revient sans ses groupes ni la plupart de ses attributs.

### Déplacer vers une autre OU

1. Sélectionnez les ordinateurs, puis **Déplacer vers…**
2. Choisissez l'OU. Le champ du haut filtre la liste.
3. Cliquez **Déplacer**.

![Déplacer ORD-06 vers l'OU Kiosques](images/deplacer.png)

Il manque une OU ? La page [Déplacer vers](parametres.md#déplacer-vers) des Paramètres choisit celles que Repère propose.

## Prochain nom

Trouve le prochain nom libre d'une série, dans l'AD et, si vous le voulez, dans SCCM.

1. Sélectionnez un ordinateur de la série, puis Ctrl+N. Repère reconnaît la série : `ORD-0143` devient `ORD-####`.
2. Copiez le nom proposé.

![Les prochains noms de la série ORD-##](images/prochain-nom.png)

Sans ordinateur sélectionné, tapez un vrai nom, ou le début d'un nom, puis cliquez une série sous **Déjà dans l'AD**.

> **Le nom n'est pas réservé.** Quelqu'un d'autre peut le prendre avant vous.

Pour aller plus loin :

- **Changer la série** : un clic sur un bloc du nom le fixe ou le fait varier.
- **Écrire un modèle** : `#` est un chiffre, `@` une lettre. `ORD-@@@-####` donne `ORD-AAA-0001`.
- **Options** : ordre aléatoire, trous à combler, nom de départ, caractères à éviter (`IO0`).
- **Rechercher** relit l'AD, et SCCM s'il est coché.
- Un ordinateur désactivé compte comme pris.
- **Vérifier dans SCCM** demande [quelques réglages](administration.md#sccm). Ce que veulent dire ses réponses : [Référence](reference.md#prochain-nom-et-sccm).

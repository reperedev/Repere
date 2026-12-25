# Guide de Repère

*[English](../en/guide.md) · [Retour au README](../../README.md)*

Ce guide s'adresse à ceux qui utilisent Repère au quotidien. Pour l'installer pour une équipe ou régler le domaine : [Administration](administration.md).

- [Je veux…](#je-veux)
- [La fenêtre](#la-fenêtre)
- [Chercher](#chercher)
- [Travailler avec les résultats](#travailler-avec-les-résultats)
- [Les pages du guide](#les-pages-du-guide)

## Je veux…

| Ordinateurs | |
|---|---|
| trouver un ordinateur par son nom, sa description ou son adresse IP | [Trouver un ordinateur](ordinateurs.md#trouver-un-ordinateur) |
| savoir s'il est en ligne | [Savoir s'il est en ligne](ordinateurs.md#savoir-sil-est-en-ligne) |
| prendre la main, ou ouvrir le Bureau à distance | [Dépanner à distance](ordinateurs.md#dépanner-à-distance) |
| voir son matériel, son Windows et ses logiciels | [Caractéristiques](ordinateurs.md#caractéristiques) |
| donner une clé BitLocker | [Clés BitLocker](ordinateurs.md#clés-bitlocker) |
| lire le mot de passe de l'administrateur local | [Mot de passe LAPS](ordinateurs.md#mot-de-passe-laps) |
| le redémarrer, en prévenant la personne | [Redémarrer](ordinateurs.md#redémarrer) |
| le décrire, le déplacer, le désactiver ou le supprimer | [Gérer le compte de l'ordinateur](ordinateurs.md#gérer-le-compte-de-lordinateur) |
| nommer un nouvel ordinateur | [Prochain nom](ordinateurs.md#prochain-nom) |

| Utilisateurs et groupes | |
|---|---|
| déverrouiller un compte, et savoir pourquoi il l'était | [Déverrouiller un compte](utilisateurs.md#déverrouiller-un-compte) |
| donner un nouveau mot de passe | [Donner un nouveau mot de passe](utilisateurs.md#donner-un-nouveau-mot-de-passe) |
| donner à quelqu'un les accès d'un collègue | [Comparer les groupes](utilisateurs.md#comparer-les-groupes-de-deux-personnes) |
| supprimer un compte | [Supprimer un utilisateur](utilisateurs.md#supprimer-un-utilisateur) |
| voir ou changer les membres d'un groupe | [Voir et changer les membres](groupes.md#voir-et-changer-les-membres) |

| DHCP et Repère | |
|---|---|
| savoir quel appareil a une adresse IP | [Qui a cette adresse IP ?](dhcp.md#qui-a-cette-adresse-ip-) |
| savoir si une étendue est pleine | [Lire une étendue](dhcp.md#lire-une-étendue) |
| trouver une adresse libre | [Trouver une adresse libre](dhcp.md#trouver-une-adresse-libre) |
| changer le thème, la taille du texte ou la langue | [Apparence](parametres.md#apparence) |
| gagner du temps | [Astuces et raccourcis](astuces.md) |
| comprendre un message | [Dépannage](depannage.md) |

## La fenêtre

![La page Ordinateurs après une recherche de ORD, ORD-01 sélectionné, avec dix repères numérotés](images/fenetre.png)

1. **Les pages** : Ordinateurs, Utilisateurs, Groupes et DHCP (Ctrl+1 à Ctrl+4).
2. **La barre d'actions**, pour ce qui est sélectionné. Plusieurs boutons n'ont qu'une icône : pointez-les pour lire leur nom.
3. **Le domaine** où chercher, ou **Tous les domaines**.
4. **Le type de recherche** : par description, par adresse IP, par liste de noms…
5. **Le champ de recherche** (Ctrl+F). Sur Ordinateurs, il a deux parties : le nom à gauche, la description à droite. L'horloge, à droite, rappelle vos recherches récentes.
6. **Rechercher** (Entrée).
7. **Exporter**, **Colonnes** et **Filtres**, pour les résultats.
8. **Filtrer les résultats** : garde les lignes qui contiennent un texte.
9. **Les résultats**. Un clic droit montre toutes les actions ; un double-clic ouvre les **Propriétés**.
10. **Paramètres**. Un point y apparaît quand une nouvelle version est disponible.

La page [DHCP](dhcp.md) est faite autrement : ses serveurs sont à gauche, et elle ne fait que lire.

## Chercher

1. Choisissez le domaine, ou **Tous les domaines**.
2. Choisissez le type de recherche.
3. Tapez quelques lettres, puis Entrée.

- **F5** relance la recherche. **Échap** l'arrête.
- Une recherche qui ne trouve rien dit où elle a cherché et propose la suite, comme **Chercher dans tous les domaines**.
- Quand il y a trop de résultats, Repère s'arrête à une limite. Précisez la recherche, ou cliquez **Tout afficher**.

### Refaire une recherche récente

Cliquez l'horloge dans le champ de recherche, ou appuyez sur ↓. **Effacer les recherches récentes** vide la liste.

![Le menu des recherches récentes, ouvert sous le champ de recherche](images/recherches-recentes.png)

### Chercher une liste

1. Choisissez le type **Liste de noms** (**Liste d'identifiants** pour les utilisateurs).
2. Collez votre liste, copiée d'un courriel ou d'un tableur.
3. Appuyez sur Entrée.

Les noms introuvables s'affichent au-dessus des résultats, avec un bouton **Copier**.

## Travailler avec les résultats

### Trier et filtrer

- **Trier** : cliquez l'en-tête d'une colonne.
- **Garder les lignes qui contiennent un texte** : tapez-le dans **Filtrer les résultats**.
- **Filtrer une colonne** : cliquez l'entonnoir dans son en-tête, ou faites un clic droit sur l'en-tête, puis **Filtrer cette colonne…**
- **Retirer tous les filtres** : clic droit sur un en-tête, puis **Effacer les filtres**.

![Le filtre de la colonne Système : ses valeurs à cocher et un champ pour les chercher](images/filtre-colonne.png)

Dans le filtre d'une colonne, tapez un texte et laissez coché tout ce qui est trouvé : le filtre garde alors tout ce qui contient ce texte.

### Choisir les colonnes

**Colonnes** montre ou cache des colonnes. Un clic droit sur un en-tête donne le même choix. **Réinitialiser les colonnes** revient au départ. Glissez un en-tête pour déplacer sa colonne.

![Le menu Colonnes, où les colonnes affichées sont cochées](images/colonnes.png)

### Copier et exporter

| Pour copier | Faites |
|---|---|
| les noms sélectionnés (les identifiants sur Utilisateurs, les adresses IP sur DHCP) | Ctrl+C |
| les lignes, avec leurs colonnes | Ctrl+Maj+C |
| une partie d'un texte | glissez la souris dessus, puis Ctrl+C |

**Exporter** enregistre en CSV, pour Excel, les lignes et les colonnes affichées. Sur les trois premières pages, le nom distinctif de chaque ligne s'y ajoute à la fin.

### Lire les notifications

Ce qui se passe en arrière-plan s'affiche en bas de la fenêtre : une action finie, un ordinateur injoignable. Quand l'action portait sur plusieurs ordinateurs, pointez la notification pour lire le résultat de chacun.

## Les pages du guide

- [Ordinateurs](ordinateurs.md)
- [Utilisateurs](utilisateurs.md)
- [Groupes](groupes.md)
- [DHCP](dhcp.md)
- [Paramètres](parametres.md)
- [Astuces et raccourcis](astuces.md)
- [Dépannage](depannage.md)

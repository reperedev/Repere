# Paramètres

*[English](../en/settings.md) · [Guide](guide.md) · [Retour au README](../../README.md)*

Le bouton **Paramètres** est en haut à droite. Tout s'enregistre sans bouton : en quittant une case, en changeant de page ou en fermant la fenêtre.

| Page | Pour régler |
|---|---|
| [Apparence](#apparence) | le mode, le thème, le texte et la langue |
| [Déplacer vers](#déplacer-vers) | les OU proposées |
| [Redémarrage](#redémarrage) | le délai et le message proposés |
| [Mots de passe](#mots-de-passe) | le mot de passe proposé pour un utilisateur |
| [SCCM](#sccm) | le site à interroger |
| **Raccourcis** | rien : elle liste les raccourcis clavier |

Sous le numéro de version, **Nouveautés** montre ce que la version a apporté. Cette fenêtre s'ouvre aussi d'elle-même au premier lancement d'une nouvelle version. Quand une version plus récente existe, un lien permet de la télécharger.

## Apparence

![La page Apparence : le mode et les thèmes](images/apparence.png)

- **Mode** : clair, sombre, ou selon le système.
- **Thème** : ceux de Repère, puis les vôtres sous **Mes thèmes**.
- **Couleurs du thème** : **Personnaliser les couleurs** ouvre tout de suite les couleurs du thème choisi. Pour un thème de Repère, ce sont celles d'une copie. **Terminé** mène à son nom et à **Enregistrer** ; **Annuler** ramène aux thèmes.
- **Police**, **Taille** et **Épaisseur** du texte. **Par défaut** les remet comme au départ.
- **Densité** : la hauteur des lignes.
- **Langue** : français ou anglais. **Redémarrer Repère** l'applique tout de suite. Les dates suivent cette langue, pas les réglages de Windows : `2026-01-15` et `09 h 30` en français, `1/15/2026` et `9:30 AM` en anglais. Les exports CSV gardent `2026-01-15 09:30`.

En contraste élevé de Windows, Repère prend les couleurs de Windows, quel que soit le thème.

### Créer votre thème

1. Cliquez **Créer un thème**. Dans **Partir de**, choisissez le thème de départ : un de Repère ou un des vôtres. **Copier celui-ci** part du thème actuel et en reprend le nom.
2. Donnez-lui un nom et une **Couleur d'accent** : cliquez le carré, tapez le code après `#`, ou prenez une des couleurs proposées. **Contraste élevé** met le thème en noir et blanc, avec votre accent, dans les deux modes.
3. Choisissez le **Fond** : **Neutre**, **Teinté** ou **Intense**. Un autre accent ou un autre fond remplace les couleurs du thème de départ, pas celles que vous avez réglées.
4. Au besoin, **Personnaliser les couleurs** les règle une à une, dans une petite fenêtre à côté de Repère. Cliquez une partie de Repère pour voir ses couleurs, ou choisissez un groupe. Pointez une couleur pour voir où elle sert. Une case vide suit l'accent et le fond. La flèche à côté d'une couleur annule son changement. **Terminé** ramène au thème, **Annuler** aussi, sans ces changements.
5. Cliquez **Enregistrer**.

Repère prend les couleurs pendant que vous les changez : en haut, **Clair** et **Sombre** sont peints aux couleurs du thème dans chaque mode. Cliquez l'un ou l'autre pour voir Repère dans ce mode. Rien n'est gardé avant **Enregistrer** ; **Annuler** ramène le thème d'avant.

![L'éditeur de thème : les modes clair et sombre, le nom, le thème de départ, la couleur d'accent et le fond](images/editeur-theme.png)

Repère prévient quand un texte devient difficile à lire, sans empêcher d'enregistrer. Dans la fenêtre des couleurs, **Corriger** change juste assez les couleurs en cause.

![La fenêtre Couleurs du thème : les couleurs de la partie de Repère cliquée](images/couleurs-theme.png)

Vous pouvez avoir 8 thèmes, à **Modifier** ou à **Supprimer** quand vous voulez.

## Déplacer vers

Cochez les OU que **Déplacer vers…** propose. Une OU cochée amène celles qu'elle contient. Un domaine sans case cochée les propose toutes.

## Redémarrage

Le délai et le message que propose **Redémarrer…**. Dans le message, `{délai}` et `{heure}` sont remplacés. **Valeurs par défaut** revient à 5 minutes et au message de Repère.

## Mots de passe

![La page Mots de passe : un mot de passe généré, avec son nombre de mots, ou toujours le même](images/mots-de-passe.png)

- **Générer un mot de passe facile à dicter** : de 2 à 6 mots, puis deux chiffres. Par défaut, 3 mots. Jamais moins de 14 caractères.
- **Toujours le même mot de passe temporaire** : le vôtre, gardé chiffré pour votre compte sur cet ordinateur.
- **Un mot de passe tapé (« Autre ») doit aussi être changé** : à la prochaine connexion, comme les deux autres.

## SCCM

Le **Code du site**, le **Serveur** et l'**Inventaire matériel, en jours** : tous les combien le site inventorie les ordinateurs (7 par défaut). **Tester** dit si le site répond et si l'inventaire de cet ordinateur est lisible.

Ce qu'il faut pour que ça marche : [Administration](administration.md#sccm).

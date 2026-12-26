# DHCP

*[English](../en/dhcp.md) · [Guide](guide.md) · [Retour au README](../../README.md)*

Quel appareil a une adresse IP, à quel point une étendue est pleine, et où chercher une adresse libre. **Repère ne fait que lire** : rien ne change sur les serveurs.

- [Commencer](#commencer)
- [La page DHCP](#la-page-dhcp)
- [Qui a cette adresse IP ?](#qui-a-cette-adresse-ip-)
- [Trouver un appareil](#trouver-un-appareil)
- [Lire une étendue](#lire-une-étendue)
- [Trouver une adresse libre](#trouver-une-adresse-libre)
- [Depuis les Propriétés d'un ordinateur](#depuis-les-propriétés-dun-ordinateur)
- [Relire](#relire)

## Commencer

1. Ouvrez la page **DHCP** (Ctrl+4).
2. Cliquez **Ajouter ou retirer des serveurs…**
3. Cochez les serveurs à lire, puis **Appliquer**.
4. Cliquez une étendue pour voir ses baux.

![Le choix des serveurs DHCP à lire](images/dhcp-serveurs.png)

Repère n'interroge que les serveurs cochés, et s'en souvient. Si l'AD n'en autorise qu'un ou deux, ils sont lus sans rien choisir.

La page dit qu'un module manque, ou qu'un accès est refusé ? Voir [Dépannage](depannage.md#dhcp).

## La page DHCP

![La page DHCP, l'étendue Postes et le bail de ORD-01 sélectionné, avec neuf repères numérotés](images/dhcp.png)

1. **La recherche** (Ctrl+F) : une étendue, un serveur ou une adresse IP.
2. **Ajouter ou retirer des serveurs…**
3. **Un serveur**. Un clic replie ses étendues. Le signe ⇄ relie deux serveurs en basculement.
4. **Une étendue**, avec le pourcentage d'adresses utilisées.
5. **Tout actualiser** : relit tous les serveurs (Ctrl+F5).
6. **Actualiser** : relit cette étendue (F5).
7. **Ouvrir l'ordinateur** : ses **Propriétés** dans l'AD. Un double-clic fait de même.
8. **Baux**, **Réservations** ou **Adresses**.
9. **Filtrer les résultats** : cherche dans les baux ou les réservations de cette étendue.

Pour élargir la liste des serveurs, glissez son bord droit. Un double-clic sur ce bord lui rend sa largeur de départ.

## Qui a cette adresse IP ?

1. Ouvrez la page **DHCP** (Ctrl+4).
2. Tapez l'adresse complète dans le champ de gauche, par exemple `10.0.1.14`.
3. Lisez la réponse au-dessus de l'étendue.

![L'adresse 10.0.1.14 cherchée à gauche ; la réponse, ORD-04, au-dessus de l'étendue Postes, et sa ligne sélectionnée parmi les baux](images/dhcp-adresse.png)

1. L'adresse cherchée.
2. La réponse : l'appareil, son adresse MAC, la fin du bail, l'étendue et le serveur.
3. Sa ligne, sélectionnée parmi les autres. **Ouvrir l'ordinateur** ouvre ses **Propriétés**.
4. Ferme la réponse. Entrée dans le champ la ramène ; Échap efface la recherche.

| La réponse dit | Ce que ça veut dire |
|---|---|
| **10.0.1.14 : ORD-04** | ORD-04 a un bail pour cette adresse. |
| **10.0.1.19 : dernier bail, ORD-09** | Le bail est expiré. ORD-09 est le dernier à l'avoir eue. |
| **10.0.8.20 : réservée pour IMP-ARCHIVE** | L'adresse est gardée pour cet appareil, qui ne l'utilise pas en ce moment. |
| **… : aucun bail** | Le serveur ne l'a donnée à personne. |
| **… : adresse refusée** | Un appareil a trouvé l'adresse déjà prise : cherchez un conflit. |
| **… : non lue** | Le serveur n'a pas répondu. La raison suit. |

> **« Aucun bail » ne veut pas dire « libre ».** Un appareil réglé avec une adresse fixe n'apparaît pas dans DHCP, et l'adresse peut être exclue de la plage. Vérifiez avant de la donner : voir [Trouver une adresse libre](#trouver-une-adresse-libre).

- **À voir aussi** nomme une autre étendue qui contient l'adresse : le bail peut s'y trouver.
- **lu il y a 3 h** : le serveur ne répond plus, et la réponse date de la dernière lecture.

Depuis les **Propriétés** d'un ordinateur, une fois son bail lu, **Voir dans DHCP** fait la même recherche pour vous.

## Trouver un appareil

| Vous connaissez | Faites |
|---|---|
| son adresse IP | tapez-la à gauche : voir [Qui a cette adresse IP ?](#qui-a-cette-adresse-ip-) |
| son nom dans l'AD | ouvrez ses **Propriétés**, sur la page Ordinateurs : dans la carte **Réseau (DHCP)**, cliquez **Lire le bail** |
| son étendue, et son nom ou son adresse MAC | ouvrez l'étendue, puis tapez-le dans **Filtrer les résultats**, à droite |

L'adresse MAC s'écrit avec ou sans séparateurs. **Le champ de gauche ne cherche pas dans les baux** : il trouve une étendue, un serveur ou une adresse IP complète. S'il ne trouve rien, un bouton cherche votre texte dans l'étendue affichée.

> **Un nom ne prouve pas l'identité d'un appareil.** C'est celui que l'appareil s'est donné, et il peut emprunter celui d'un autre.

## Lire une étendue

Cliquez l'étendue, ou tapez son nom à gauche, puis Entrée. En haut : sa plage, la durée de ses baux, ses serveurs, sa description et ses adresses utilisées et libres. **La barre devient rouge à partir de 90 %.**

Sélectionnez un bail ou une réservation : la **passerelle** et les serveurs **DNS** de l'étendue s'affichent sous sa plage. Ce sont ceux de l'étendue, ou sinon ceux du serveur. Une stratégie ou une réservation peut en donner d'autres à un appareil.

| État d'un bail | Ce que ça veut dire |
|---|---|
| **Actif** | L'appareil a l'adresse. |
| **Réservé** | Il l'a, et elle est gardée pour lui. |
| **Expiré** | Il ne l'a plus. |
| **Offert** | Le serveur la lui propose. |
| **Refusé** | L'appareil a trouvé l'adresse déjà prise. |

Une réservation est **Utilisée** ou **Libre**.

- **Copier** : au clic droit, l'adresse IP (Ctrl+C), l'adresse MAC, le nom ou les lignes.
- **Colonnes** ajoute **Nom d'hôte**, **Description**, **Serveur** et **Étendue**.
- **Exporter** enregistre les lignes affichées en CSV. Le fichier contient le nom et l'adresse MAC de chaque appareil : gardez-le là où seule votre équipe peut le lire.
- **inactive**, à côté d'une étendue : elle ne donne pas d'adresses.
- **basculement : partenaire arrêté**, ou un autre état sous le nom de l'étendue : l'un des deux serveurs a un problème. Prévenez la personne qui s'en occupe.

## Trouver une adresse libre

1. Cliquez l'étendue, puis **Adresses**, à côté de **Baux** et **Réservations**. Chaque carré est une adresse ; la légende, en bas, dit ce qu'il est.
2. Cliquez **Première adresse libre**. **Adresse libre suivante** passe à la suivante, puis revient au début de la plage.

   ![La vue Adresses de l'étendue Postes : un carré par adresse, la plage exclue, la première adresse libre choisie et la légende](images/dhcp-adresses.png)

3. Avant de l'utiliser, vérifiez-la depuis un ordinateur du même sous-réseau :

   ```
   ping 10.0.1.10
   arp -a 10.0.1.10
   ```

> **« Libre » veut dire : ni bail ni réservation.** Un appareil réglé avec une adresse fixe n'apparaît pas dans DHCP. Un ping sans réponse ne suffit pas, car un appareil peut l'ignorer : si `arp -a` montre une adresse physique, l'adresse est prise. Un appareil éteint ne répond à aucun des deux.

- **Pour un appareil réglé à la main**, prenez une adresse **Hors de la plage** ou **Exclue**, et vérifiez-la de même. Une adresse **Libre**, DHCP peut la donner à tout moment.
- **Pour un appareil qui doit toujours avoir la même adresse**, une réservation vaut mieux. Repère n'en crée pas : il ne fait que lire.

Sur la carte :

- La ligne au-dessus donne la plus longue plage libre, ou dit ce qu'est le carré choisi.
- **Réservation libre** n'est pas **Libre** : l'adresse est gardée pour son appareil.
- Les flèches passent d'un carré à l'autre, et Ctrl+C copie l'adresse. Entrée ou un double-clic ouvre l'ordinateur ; le clic droit copie l'adresse IP, l'adresse MAC ou le nom. Les autres touches : [Raccourcis clavier](astuces.md#raccourcis-clavier).
- Une adresse cherchée à gauche est aussi choisie sur la carte.
- Repère lit les exclusions de l'étendue quand vous ouvrez **Adresses** ; F5 les relit. **Exclusions non lues** ? Voir [Dépannage](depannage.md#exclusions-non-lues---une-adresse-libre-ici-peut-être-exclue).

**Une étendue plus grande qu'un /22** (plus de 1 024 adresses) montre d'abord une tuile par /24, avec le nombre d'adresses prises, ou **complet** quand aucune n'est libre. Cliquez une tuile (ou Entrée) pour voir ses adresses ; **Toutes les /24** ou Échap revient aux tuiles. Le bouton d'adresse libre passe d'un bloc au suivant de lui-même. Au-delà d'un /14, il n'y a pas de carte : **Étendue trop grande pour la carte.**

## Depuis les Propriétés d'un ordinateur

Dans la carte **Réseau (DHCP)**, cliquez **Lire le bail** : elle montre l'adresse de l'ordinateur, son étendue, son serveur et la fin du bail. Repère ne demande rien au DNS ni aux serveurs DHCP avant ce clic. Ensuite, F5 relit aussi le bail.

![La carte Réseau (DHCP) des Propriétés de ORD-01 : son adresse, son serveur, son étendue et la fin de son bail](images/dhcp-carte.png)

- **Voir dans DHCP** cherche cette adresse sur la page DHCP : la réponse est au-dessus de l'étendue, et la ligne est sélectionnée.
- **Le DNS donne … pour … : un ancien enregistrement ?** L'adresse est sans doute celle d'un autre ordinateur, nommé sous **Nom dans DHCP**.
- La carte n'est pas là ? Voir [Dépannage](depannage.md#la-carte-réseau-dhcp-napparaît-pas).

## Relire

Repère ne lit rien en arrière-plan. Il garde ce qu'il a lu jusqu'à ce que vous le relisiez :

- **F5** : l'étendue affichée ;
- **Ctrl+F5** : tous les serveurs ajoutés.

« lu il y a 5 min » donne l'âge de la lecture ; pointez-le pour l'heure exacte. Une seule exception : quand vous cherchez une adresse dans une étendue lue il y a plus d'une minute, Repère la revérifie auprès du serveur.

Ce qui est lu, et les délais : [Référence](reference.md#dhcp).

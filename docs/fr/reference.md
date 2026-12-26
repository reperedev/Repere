# Référence

*[English](../en/reference.md) · [Guide](guide.md) · [Administration](administration.md) · [Retour au README](../../README.md)*

Le détail de ce que Repère lit, enregistre et décide. Pour l'usage de tous les jours, le [guide](guide.md) suffit.

- [Supprimer un utilisateur](#supprimer-un-utilisateur)
- [Caractéristiques et SCCM](#caractéristiques-et-sccm)
- [Prochain nom et SCCM](#prochain-nom-et-sccm)
- [DHCP](#dhcp)

## Supprimer un utilisateur

### Comptes laissés de côté

- Le compte qui ouvre Repère.
- Les comptes intégrés du domaine : RID sous 1000, `krbtgt`, et le `krbtgt_<n>` d'un contrôleur en lecture seule.
- Les comptes d'approbation entre domaines.
- Les comptes protégés contre la suppression accidentelle. Repère ne retire jamais cette protection de lui-même.

### Ce que vérifie la confirmation

Repère lit chaque compte sur le PDC de son domaine, là où il sera supprimé.

**La corbeille AD de la forêt**, d'après `EnabledScopes` du *Recycle Bin Feature* :

| Corbeille AD | Ce que dit la confirmation |
|---|---|
| activée | Un administrateur du domaine peut récupérer le compte pendant N jours, avec ses groupes et ses attributs. N vient de `msDS-deletedObjectLifetime`, sinon de `tombstoneLifetime`, sinon 60. |
| désactivée | Il ne peut le récupérer que sans ses groupes, son responsable ni la plupart de ses attributs. |
| illisible | Repère n'a pas pu le savoir. |

**Chaque compte**, en commençant par ceux qui ont une ligne ⚠ :

| Ligne | D'où elle vient |
|---|---|
| ⚠ Encore actif, ou désactivé et depuis quand | Dernière connexion : `lastLogonTimestamp`, jusqu'à 14 jours de retard. Date de désactivation : métadonnées de réplication. |
| Expiré, avec son dernier jour | La veille d'`AccountExpirationDate`. |
| ⚠ Membre d'un groupe protégé | `tokenGroups`, donc même par un groupe imbriqué. |
| ⚠ A été dans un groupe protégé | `adminCount = 1`. |
| ⚠ Boîte aux lettres | Exchange, que la suppression déconnecte, ou Exchange Online. |
| ⚠ Synchronisé avec Entra ID | Le compte cloud sera supprimé à la prochaine synchronisation. |
| ⚠ Subordonnés | Ils perdent leur responsable. |
| Supprimés avec lui | Les objets que le compte contient, comme `ExchangeActiveSyncDevices`. |
| Restent en place | Son dossier de base et son profil itinérant. |
| Membre de N groupes | |

Avec plusieurs comptes, un résumé compte d'abord ce qu'il faut vérifier.

### Ce que contient la fiche

Un fichier JSON par compte, dans `%APPDATA%\Repere\Suppressions`, nommé d'après la date, l'identifiant et le domaine : `2026-12-02_143005_srey_demo.local.json`.

| | |
|---|---|
| **Identité** | DN, objectGUID, SID, identifiant, UPN, nom affiché, prénom, nom, matricule |
| **Coordonnées** | courriel, `proxyAddresses`, téléphones (bureau, mobile), bureau |
| **Organisation** | fonction, service, société, responsable, subordonnés, description |
| **Accès** | groupes (`memberOf`), groupe principal |
| **Dossiers** | dossier de base et son lecteur, profil itinérant, script d'ouverture de session |
| **Compte** | activé ou non, date de création, expiration |
| **Suppression** | quand, par qui, sur quel contrôleur de domaine |

- La fiche ne contient aucun secret, et n'est pas un journal d'audit.
- Si elle ne peut pas être enregistrée, le compte n'est pas supprimé. Si l'AD refuse la suppression, la fiche est retirée.
- Elle contient des données personnelles. À chaque suppression, Repère efface les fiches de plus d'un an, d'après la date de leur nom. Pour en garder une plus longtemps, copiez-la ailleurs.

### Comment le compte est supprimé

1. Repère relit le compte sur le PDC, et le laisse de côté s'il est devenu un de ceux qu'il ne supprime pas.
2. Il enregistre la fiche, puis supprime le compte. Si l'AD refuse parce que le compte contient des objets, Repère supprime ces objets, puis le compte.
3. Il cherche le compte une dernière fois. La ligne ne quitte la liste que si le compte est introuvable. Sinon, le rapport le dit (⚠).

Les **Propriétés** ouvertes des comptes supprimés se ferment.

### Restaurer un compte

Repère ne restaure pas. Avec la corbeille AD, un administrateur du domaine le fait par le Centre d'administration Active Directory (**Deleted Objects**) ou avec `Restore-ADObject`. Les droits qu'il faut : [Administration](administration.md#supprimer-des-utilisateurs).

## Caractéristiques et SCCM

Ces règles valent quand un site est réglé dans **Paramètres › SCCM**.

| L'ordinateur | Repère |
|---|---|
| est éteint, absent du DNS ou trop lent | montre son dernier inventaire SCCM |
| répond, mais refuse l'accès | affiche l'erreur, et propose **Lire depuis SCCM** |
| répond, mais sans WinRM | propose **Activer WinRM**, **Lire par DCOM** ou **Lire depuis SCCM** |

**Le bandeau** donne la date de l'inventaire. Il est orange après deux inventaires manqués, et rouge après quatre ou sans date.

**Ce qui change dans un inventaire** : l'utilisateur devient **Dernier utilisateur**. Les écrans, la batterie et la station d'accueil n'y sont pas.

**Actualiser** (F5) essaie toujours l'ordinateur d'abord. Repère revient à SCCM si l'ordinateur n'est pas joint, ou si SCCM a été choisi ou affiché depuis la dernière lecture de l'ordinateur dans cette fenêtre. Un ordinateur joint mais illisible affiche son erreur.

**Quand SCCM n'aide pas non plus**, Repère dit pourquoi : SCCM ne connaît pas l'ordinateur, l'a découvert sans jamais l'inventorier, ou n'a pas pu être lu.

## Prochain nom et SCCM

Repère ne demande à SCCM que les noms qu'il va proposer. Un nom que SCCM a est sauté, sans changer l'endroit où la série reprend. Par exemple, l'AD finit à `ORD-0100` et SCCM a `ORD-0101` et `ORD-0150` : le prochain nom est `ORD-0102`.

| Réponse | Ce que ça veut dire |
|---|---|
| **Dans SCCM** | Le nom est pris. |
| **Libre dans SCCM (avec vos accès)** | SCCM ne le montre pas. Si votre compte ne voit qu'une partie des ordinateurs, un nom caché paraît libre. |
| **Vérification SCCM impossible** | La raison suit. Le nom vient de l'AD seul. |

## DHCP

### Ce que Repère lit, et quand

| Quand | Ce qui est lu |
|---|---|
| Vous ouvrez la page | la liste des serveurs de l'AD, puis les serveurs ajoutés et leurs étendues |
| Vous choisissez une étendue | ses baux et ses réservations |
| Vous regardez une étendue dans **Adresses** | ses exclusions (`Get-DhcpServerv4ExclusionRange`), une fois ; F5 et **Tout actualiser** les font relire |
| Vous sélectionnez un bail, une réservation ou une adresse d'une étendue | sa passerelle et son DNS, puis ceux du serveur s'il en manque un (`Get-DhcpServerv4OptionValue`), une fois ; F5 et **Tout actualiser** les font relire |
| Vous cherchez une adresse IP complète | cette adresse d'abord, si son étendue n'est pas lue ou l'est depuis plus d'une minute, puis l'étendue au besoin |
| **Actualiser** (F5) | les baux, les réservations et les adresses utilisées de l'étendue affichée ; sans étendue affichée, tout |
| **Tout actualiser** (Ctrl+F5) | la liste des serveurs, les serveurs ajoutés et les étendues déjà lues |
| Vous cliquez **Lire le bail** dans les **Propriétés** d'un ordinateur, ou y faites F5 ensuite | son adresse dans le DNS, puis son bail ; d'abord la liste des serveurs de l'AD, si elle n'est pas lue |

Rien d'autre n'est lu, ni en arrière-plan ni à intervalles réguliers. **Expire** et « lu il y a 5 min » avancent avec l'heure, sans relire ; un filtre sur **Expire** suit aussi.

Un serveur replié est lu quand même : pour qu'il ne le soit plus, retirez-le.

### Charge et délais

- Une seule lecture à la fois par serveur, et huit serveurs au plus en même temps. La carte **Réseau (DHCP)** lit à part.
- Chaque serveur d'une paire en basculement donne ses étendues, en trois petits appels chacun. Les baux ne sont demandés qu'à l'un des deux : le premier par son nom, l'autre seulement s'il échoue.
- Une liste de serveurs illisible est relue après 5 minutes. Un serveur qui a échoué pour la carte n'est pas redemandé avant 5 minutes, sauf par F5 ou **Tout actualiser**.

| Lecture | Abandonnée après |
|---|---|
| La liste des serveurs, une adresse, des exclusions, ou la passerelle et le DNS | 30 secondes |
| Un serveur | 60 secondes |
| Une étendue | 120 secondes |
| La carte **Réseau (DHCP)** | 10 secondes pour le DNS, plus 30 par serveur ajouté |

Un serveur injoignable met une vingtaine de secondes à échouer.

### Ce que Repère ne montre pas

- Les étendues DHCPv6 et de multidiffusion.
- Les serveurs que l'AD autorise sous une adresse IP ou un nom court : voir [Dépannage](depannage.md#-entrées-de-lad-sans-fqdn-jamais-lues).

### Les adresses utilisées

Repère montre le compte du serveur : les baux, les réservations et les adresses refusées. L'état du basculement se lit avec le serveur, donc **Tout actualiser** le relit.

### De l'appareil à l'ordinateur

- **Ouvrir l'ordinateur** cherche dans l'AD le nom d'hôte du bail, d'abord dans le domaine du serveur DHCP, et le compte de ce nom. Un ordinateur renommé dans l'AD seulement est donc trouvé.
- Un bail sans nom utilisable (aucun, ou **BAD_ADDRESS**) n'a pas d'ordinateur à ouvrir.
- La carte **Réseau (DHCP)** part de la première adresse IPv4 que le DNS donne au nom de l'ordinateur. Elle n'interroge pas les serveurs dont les étendues connues ne peuvent pas la contenir, et s'arrête au premier bail trouvé.

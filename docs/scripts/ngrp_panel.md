# `ngrp_panel` : administration et modération

| | |
|---|---|
| **Rôle** | Panel du staff : joueurs, sanctions, signalements, outils, suivi et réglages du serveur |
| **État** | Essayé en jeu, sauf la prison et les lieux de téléportation |
| **Volume** | 67 fichiers, 8 303 lignes de Lua, 3 680 lignes d'interface |
| **Origine** | Porté d'un panel ESX antérieur. Les fichiers `zex_*.lua` sont la couche d'adaptation écrite pour ZEX |
| **Préfixe interne** | `aa_admin` (tables, événements, commandes de touches) |
| **Tables** | 17 tables `aa_admin_*` et 2 vues SQL |
| **Actions du serveur** | 110, protégées par 91 permissions |

## Rôle

Le panel réunit la modération, l'assistance aux joueurs et les outils du staff dans une seule interface. Chaque action est contrôlée par le serveur : l'interface ne fait que la demander.

## Commandes et touches

| Pour | Commandes |
|---|---|
| Staff | `/admin`, `/am`, `/staff`, `/sc`, `/spectate`, `/back`, `/warn`, `/jail`, `/unjail`, `/annonce`, `/tenuestaff`, `/pslicense`, `/prison_cellule`, `/prison_sortie`, `/prison_vider` |
| Tous les joueurs | `/report`, `/peine` |
| Console | `aa_admin reload` |

Touches du staff : **F6** panel, **F2** noclip, **F3** invincibilité, **F4** invisibilité, **F12** noms au-dessus des joueurs. Elles ne sont enregistrées que pour les membres du staff.

Les commandes que ZEX fournit déjà (`tp`, `bring`, `tpm`, `noclip`, `revive`, `heal`, `kick`, `ban`, `car`, `dv`, `fix`) sont désactivées dans `Config.Commands` pour éviter les doublons.

## Fonctionnement

### Le chemin d'une action (`server/rpc.lua`)

Les contrôles s'enchaînent dans cet ordre, et le premier échec arrête tout :

1. l'action existe ;
2. l'appelant est du staff, sauf pour les actions publiques ;
3. son grade a la permission ;
4. il est en service, si l'action le demande ;
5. le délai entre deux appels est respecté ;
6. la cible existe, est connectée si besoin, et a un niveau strictement inférieur quand l'action est une sanction ;
7. la cible est à moins de 10 mètres, pour les actions de proximité.

L'action s'exécute dans un `pcall` et laisse une trace dans le journal.

### Grades et permissions (`server/access.lua`, `shared/permissions.lua`)

Chaque grade a un niveau de 1 à 99 et un palier qui fixe ses permissions par défaut. Elles se règlent ensuite en jeu. Le grade est rattaché à la licence du joueur. À défaut, un groupe ZEX du même nom est utilisé. Le propriétaire a tous les droits.

### Domaines

| Catégorie | Fichiers serveur | Contenu |
|---|---|---|
| Joueurs | `players`, `registry` | Liste, recherche hors ligne, fiche complète, téléportation, observation, soins, gel, message, métier, groupe, identité, étiquettes |
| Inventaire et argent | `players`, `zex_override` | Voir, donner, retirer, vider ; liquide et banque, joueur connecté ou non |
| Modération | `moderation`, `bans`, `jail`, `zex_jail` | Avertissements, expulsions, bans, prison, notes, historique |
| Signalements et staff | `reports`, `staff` | Signalements des joueurs, réponses, tchat du staff, temps de service |
| Outils personnels | `players`, `blips`, `outfits` | Noclip, invincibilité, invisibilité, noms, carte des joueurs, vision, tenue du staff |
| Véhicules | `vehicles`, `zex_extra`, `handling` | Apparition, réparation, suppression, recherche, réglage de la conduite par modèle |
| Serveur | `world`, `zex_override` | Annonces, heure, ressources, console, comptes des sociétés |
| Administration | `staff`, `logs`, `dashboard` | Grades, permissions, lieux, journal filtrable, tableau de bord |

Quelques règles :

- trois avertissements entraînent un ban de 24 heures ;
- un ban dure d'une heure à 30 jours, ou est définitif ; il porte sur les identifiants, sauf l'adresse IP, et sur les jetons matériels ;
- la peine de prison ne diminue que lorsque le joueur est connecté ;
- la suppression d'un personnage demande de taper `WIPE` ;
- `ngrp_panel`, `zexframework` et `zex_sql` ne peuvent pas être arrêtés depuis le panel ;
- le journal est conservé 30 jours, avec un envoi Discord facultatif. **Aucune adresse d'envoi n'est dans ce dépôt.**

### La couche d'adaptation à ZEX

| Fichier | Rôle |
|---|---|
| `server/zex_compat.lua` | Traduit les appels d'origine vers ZEX. Crée les vues `users` et `owned_vehicles`, en lecture seule, sur les tables ZEX |
| `server/zex_override.lua` | Remplace les actions de soins, d'inventaire, de sociétés, de météo et d'heure |
| `server/zex_extra.lua` | Don, suppression et modification de véhicules, suppression de personnage |
| `server/zex_jail.lua` | Cellules et sortie de prison placées en jeu |
| `client/zex_compat.lua` | Notifications, dialogues et échanges avec le serveur ; neutralise les fonctions natives absentes |

Le nom « ESX » visible dans ces fichiers est celui d'un objet interne : **ESX n'est pas requis**.

## Communication avec les autres ressources

Le panel n'appelle aucune autre ressource du projet, à l'exception du thème [`ngrp_ui`](ngrp_ui.md).

| Exports client | Exports serveur |
|---|---|
| `IsJailed`, `IsPanelOpen`, `OpenPanel`, `IsSpectating`, `ToggleNoclip`, `GetStaffToolStates` | `CanAccessPanel`, `IsOwnerLicense`, `GetEffectiveGroup`, `HasPermission`, `IsOnDuty`, `IsStaff`, `IsJailed` |

Événements serveur émis : `aa_admin:playerBanned`, `aa_admin:playerUnbanned`, `aa_admin:playerBanDeleted`.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Joueur | `GetPlayer`, `GetPlayerCoords`, méthodes d'argent, d'inventaire et de métier |
| Joueur absent | `ChangeMoneyByIdentifier`, `SetJobByIdentifier`, tables `zex_*` |
| Soins | `IsDead`, `Revive`, `SetStatus`, `AllowHealing` |
| Métiers et sociétés | `GetJobs`, `AddSocietyMoney`, `RemoveSocietyMoney`, lecture de `zex_society` |
| Véhicules | `AddOwnedVehicle`, `RemoveOwnedVehicle`, `SetVehicleStored`, `TransferVehicle`, `AllowCreation`, `GetNetworkVehicle` |
| Monde | `SetWorldTime`, `SetWorldWeather`, `SetPlayerAuthority` |
| Événements | `zex:playerLoaded`, `zex:jobChanged`, `zex:groupChanged`, `zex:identityChanged`, `zex:characterSwitched` |
| Facultatif | `zex_fuel`, `zex_target` (menu en visant) |

**Point d'attention pour une adaptation.** C'est la ressource la plus couplée au framework : elle accède à sept tables `zex_*`, et la suppression d'un personnage efface des lignes dans cinq d'entre elles. En revanche, l'adaptation est concentrée dans les cinq fichiers ci-dessus. Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

Les tables sont créées au démarrage par `server/db.lua` et `server/zex_jail.lua`. `sql/install.sql` contient la version à importer à la main. Elles couvrent : service, sessions, staff, grades, permissions, joueurs, notes, avertissements, bans, journal, signalements et messages, prison et cellules, lieux, tenues, réglages de conduite.

Les vues `users` et `owned_vehicles` portent les noms d'ESX. Elles entreraient en conflit avec les vraies tables sur une base ESX.

## Réglages principaux

`Config.Groups`, `Config.Duty`, `Config.Keys`, `Config.Commands`, `Config.Bans`, `Config.Warns`, `Config.Jail`, `Config.Reports`, `Config.Money`, `Config.Logs`, `Config.Announce`, `Config.HandlingGroups`, `Config.Places`.

## Limites connues

- **Météo :** la liste `Config.Weathers` est vide dans cette copie. Le changement de météo est donc indisponible tant qu'elle n'est pas remplie.
- **Lieux :** `Config.Places` est vide dans cette copie. Les lieux ajoutés en jeu sont en base et fonctionnent.
- **Coupure de courant et inventaire en direct :** non disponibles avec ZEX, l'action répond « indisponible ».
- **Capture d'écran et menu vêtements :** ils demandent `screenshot-basic` et `illenium-appearance`, absents du projet. L'action le signale.
- **Réglages hérités :** `Config.ItemImagePath`, `Config.Weather`, `Config.Ambulance` et certains champs de `Config.Wipe` citent des ressources de l'ancienne base. Ils sont sans effet ou remplacés par la couche d'adaptation.
- **Réglage de la conduite :** il dépend de fonctions natives dont la présence dans ZexM n'est pas confirmée.

# Dépendances externes

Ce document décrit tout ce que nos douze ressources `ngrp_*` demandent et qui **n'est pas dans ce dépôt** : d'où vient chaque fonction, à quoi elle sert, qui l'utilise et ce qu'il faudrait fournir pour la remplacer.

Il est établi à partir du code du dépôt, commentaires exclus. L'origine des fonctions a été relevée dans ZEX 0.10.0. Aucun code de ZEX ou de ZexM n'est reproduit ici.

> Le projet est en cours de développement. Aucune ouverture publique immédiate n'est prévue.

## Sommaire

1. [Ce qui est à nous, ce qui ne l'est pas](#1-ce-qui-est-à-nous-ce-qui-ne-lest-pas)
2. [Ce qu'il faut pour analyser, exécuter ou adapter](#2-ce-quil-faut-pour-analyser-exécuter-ou-adapter)
3. [Les 53 fonctions du framework ZEX](#3-les-53-fonctions-du-framework-zex)
4. [Les 24 fonctions du moteur ZexM](#4-les-24-fonctions-du-moteur-zexm)
5. [L'objet joueur](#5-lobjet-joueur)
6. [Les événements du framework](#6-les-événements-du-framework)
7. [Les modules appelés par export](#7-les-modules-appelés-par-export)
8. [Les tables du framework](#8-les-tables-du-framework)
9. [Les réglages nécessaires](#9-les-réglages-nécessaires)
10. [Les objets attendus dans l'inventaire](#10-les-objets-attendus-dans-linventaire)
11. [Les intégrations facultatives du panel](#11-les-intégrations-facultatives-du-panel)
12. [Adapter le code à un autre framework](#12-adapter-le-code-à-un-autre-framework)
13. [Détail par ressource](#13-détail-par-ressource)

## 1. Ce qui est à nous, ce qui ne l'est pas

| Élément | Propriétaire | Dans ce dépôt |
|---|---|---|
| Les 12 ressources `ngrp_*` : code, interfaces, tables, réglages | Nouvelle Génération RP, sous réserve des origines indiquées dans le [README](../README.md) | Oui |
| Les 53 fonctions `ZEX.*` | Framework ZEX, ressource `zexframework` | Non |
| Les 24 fonctions `ZexM.*` | Moteur ZexM | Non |
| `zex_sql`, `zex_inventory`, `zex_fuel`, `zex_proximity`, `zex_target`, `streetmap` | Modules fournis avec le serveur ZEX | Non |
| Fonctions natives (`GetEntityCoords`, `CreateThread`, `SendNUIMessage`…) | Jeu et runtime, communes à l'écosystème FiveM | Non, et non listées |

**Comment les reconnaître dans le code.** Un appel externe commence toujours par `ZEX.`, `ZexM.`, `exports.` ou `MySQL.`, ou porte sur l'objet joueur renvoyé par `ZEX.GetPlayer`.

`ngrp_ui` est la seule ressource sans dépendance.

## 2. Ce qu'il faut pour analyser, exécuter ou adapter

| Objectif | Nécessaire |
|---|---|
| **Analyser** le code | Ce dépôt et ce document suffisent |
| **Exécuter** sans modification | Un serveur ZexM avec `zexframework` 0.9 ou plus, `zex_sql`, une base MySQL ou MariaDB et, pour cinq ressources, `zex_inventory` |
| **Adapter** à une autre plateforme | Un équivalent de chaque fonction utilisée par la ressource visée. Voir la [partie 12](#12-adapter-le-code-à-un-autre-framework) |

Dépendances déclarées dans les manifestes :

| Ressources | `zexframework` | `zex_sql` | `zex_inventory` |
|---|---|---|---|
| `concession`, `garage`, `interim`, `neo`, `panel`, `phone` | Oui | Oui | Non |
| `mecano`, `resto`, `secours`, `shops`, `tabac` | Oui | Oui | Oui |
| `ui` | Non | Non | Non |

**Accès à la base.** Toutes les ressources, sauf `ngrp_ui`, chargent `@zex_sql/lib/MySQL.lua` et utilisent `MySQL.query`, `single`, `scalar`, `insert`, `update`, `transaction` et `ready`. Ces appels ont la même forme que ceux d'`oxmysql`.

## 3. Les 53 fonctions du framework ZEX

**Origine :** toutes viennent de la ressource `zexframework`. La colonne « Origine » donne le fichier qui les déclare. Elles sont accessibles par l'objet `ZEX`, chargé avec `@zexframework/import.lua`.

**Lecture :** *S* signifie appelée côté serveur, *C* côté client.

### 3.1 Joueurs et position (6)

| Fonction | Origine | Utilité | Utilisée par |
|---|---|---|---|
| `GetPlayer` (S) | `server/players.lua` | Donne l'objet d'un joueur connecté, ou `nil` s'il n'est pas chargé. C'est le point de départ de presque toutes nos actions | Les 11 ressources hors `ui` |
| `GetPlayers` (S) | `server/players.lua` | Liste les joueurs chargés | `neo` : tchat et recherches ; `secours` : patient le plus proche |
| `GetPlayerByCharacterId` (S) | `server/players.lua` | Retrouve un joueur connecté par son personnage | `garage` : clés partagées ; `neo` : amendes et permis ; `phone` : destinataire ; `tabac` : loto |
| `GetPlayerCoords` (S) | `server/players.lua` | Position lue par le serveur, jamais envoyée par le joueur. Sert à tous nos contrôles de distance | Toutes sauf `phone` et `ui` |
| `GetPlayerData` (C) | `client/player.lua` | Données du joueur local, dont son métier et son service | `mecano`, `resto`, `secours`, `tabac` : affichage des points réservés |
| `GetHealth` (C) | `client/player.lua` | Vie du joueur local, de 0 à 100 | `secours` : bilan du patient |

### 3.2 Échanges entre client et serveur (4)

| Fonction | Origine | Utilité | Utilisée par |
|---|---|---|---|
| `RegisterServerCallback` (S) | `server/callbacks.lua` | Déclare une question à laquelle le serveur répond. Nos huit points d'entrée `ngrp_<nom>:api` en dépendent | `concession`, `garage`, `interim`, `mecano`, `resto`, `secours`, `shops`, `tabac` |
| `AwaitServerCallback` (C) | `client/player.lua` | Pose cette question et attend la réponse, 10 secondes au plus | Les mêmes |
| `RegisterClientCallback` (C) | `client/callbacks.lua` | Déclare une question à laquelle le client répond | `secours` : vie du patient |
| `AwaitClientCallback` (S) | `server/callbacks.lua` | Pose cette question au client et signale un départ, un délai dépassé ou une erreur | `secours` |

`neo`, `phone` et `panel` n'utilisent pas ces fonctions : ils ont leurs propres événements.

### 3.3 Interaction et affichage (9)

| Fonction | Origine | Utilité | Utilisée par |
|---|---|---|---|
| `AddPoint` (C) | `client/target.lua` | Crée un lieu utilisable : texte, icône, distance, action. S'affiche en visant ou avec la touche **E** | Toutes sauf `panel`, `phone` et `ui` |
| `RemovePoint` (C) | `client/target.lua` | Retire ce lieu, par exemple quand le staff le déplace | Les mêmes, sauf `neo` |
| `AddTarget` (C) | `client/target.lua` | Ajoute une option en visant un joueur ou un véhicule | `mecano` : diagnostic ; `panel` : menu du staff ; `secours` : soins et pompiers |
| `RemoveTarget` (C) | `client/target.lua` | Retire cette option | Les mêmes |
| `ShowPrompt` (C) | `client/interact.lua` | Affiche une touche et un texte à l'écran | `garage` : ranger ; `interim` : étape de travail |
| `HidePrompt` (C) | `client/interact.lua` | Masque cet affichage | Les mêmes |
| `CreateBlip` (C) | `client/blips.lua` | Place un repère nommé sur la carte | `interim`, `mecano`, `neo`, `resto`, `secours`, `tabac` |
| `RemoveBlip` (C) | `client/blips.lua` | Retire ce repère | Les mêmes |
| `Notify` (S, C) | `server/notify.lua`, `client/notify.lua` | Affiche une notification | Toutes sauf `panel` et `ui` |

### 3.4 Métiers et comptes d'entreprise (8)

| Fonction | Origine | Utilité | Utilisée par |
|---|---|---|---|
| `RegisterJob` (S) | `modules/jobs/server.lua` | Crée un métier et ses grades à la première exécution. Ensuite, la base fait foi | `concession`, `mecano`, `neo`, `resto`, `tabac` |
| `GetJobs` (S) | `modules/jobs/server.lua` | Liste les métiers et leurs grades | `panel` : changement de métier |
| `GetOnDuty` (S) | `modules/jobs/server.lua` | Nombre et liste des joueurs en service d'un métier | `neo` : destinataires des appels ; `secours` : délai à terre ; `tabac` : employés et forces de l'ordre |
| `SetJobByIdentifier` (S) | `modules/jobs/server.lua` | Change le métier d'un joueur, même absent | `panel` |
| `IsBoss` (S) | `modules/jobs/boss.lua` | Indique si le joueur a un grade de patron | `concession`, `mecano`, `resto`, `tabac` |
| `GetSocietyMoney` (S) | `modules/society/server.lua` | Solde du compte d'un métier, ou `nil` s'il n'existe pas | `concession`, `mecano`, `resto`, `shops`, `tabac` |
| `AddSocietyMoney` (S) | `modules/society/server.lua` | Crédite ce compte | `concession`, `neo`, `panel`, `resto`, `shops`, `tabac` |
| `RemoveSocietyMoney` (S) | `modules/society/server.lua` | Débite ce compte, refuse si le solde est insuffisant | `concession`, `panel`, `resto`, `tabac` |

### 3.5 Argent, objets et besoins (7)

| Fonction | Origine | Utilité | Utilisée par |
|---|---|---|---|
| `ChangeMoneyByIdentifier` (S) | `modules/money/server.lua` | Ajoute, retire ou fixe l'argent d'un joueur, même absent | `panel` |
| `RegisterItem` (S) | `modules/items/registry.lua` | Crée un objet : nom, poids, quantité maximale. Ensuite, la base fait foi | `mecano`, `neo`, `resto`, `secours`, `tabac` |
| `GetItems` (S) | `modules/items/registry.lua` | Liste les objets connus | `mecano`, `panel`, `secours`, `shops`, `tabac` : libellés et vérification |
| `RegisterUsableItem` (S) | `modules/items/players.lua` | Déclare l'effet d'un objet quand le joueur l'utilise | `neo` : tablette et avis ; `resto` : plats ; `tabac` : consommation |
| `RegisterStash` (S) | `modules/items/stashes.lua` | Crée un coffre partagé | `resto` : stock du restaurant |
| `SetStatus` (S) | `modules/status/server.lua` | Fixe la faim ou la soif, de 0 à 100 | `panel` : nourrir un joueur |
| `AddStatus` (S) | `modules/status/server.lua` | Ajoute à la faim ou à la soif | `resto`, `tabac` |

### 3.6 Mort, état du joueur et permis (9)

| Fonction | Origine | Utilité | Utilisée par |
|---|---|---|---|
| `IsDead` (S, C) | `modules/death/server.lua`, `client.lua` | Indique si un joueur est à terre. Bloque nos actions dans ce cas | `mecano`, `panel`, `resto`, `secours`, `tabac` |
| `GetDeath` (S) | `modules/death/server.lua` | Depuis quand et pour quelle cause | `secours` : bilan |
| `HoldDeath` (S) | `modules/death/server.lua` | Empêche le joueur de se relever seul pendant un temps donné | `secours` : pendant un soin |
| `Revive` (S) | `modules/death/server.lua` | Relève un joueur, sur place ou à un endroit, avec une vie donnée | `panel`, `secours` |
| `IsCuffed` (S) | `modules/cuffs/server.lua` | Indique si un joueur est menotté | `mecano`, `resto`, `secours`, `tabac` |
| `SameInstance` (S) | `modules/instances/server.lua` | Vérifie que deux joueurs sont dans le même monde, et pas seulement aux mêmes coordonnées | `mecano`, `resto`, `secours`, `tabac` |
| `LeaveInstance` (S) | `modules/instances/server.lua` | Ramène un joueur dans le monde commun | `secours` : réveil à l'hôpital |
| `HasLicense` (S) | `modules/licenses/server.lua` | Indique si le personnage a une licence | `neo`, `phone` : permis de conduire |
| `RemoveLicense` (S) | `modules/licenses/server.lua` | Retire une licence | `neo` : permis invalidé |

### 3.7 Véhicules (10)

| Fonction | Origine | Utilité | Utilisée par |
|---|---|---|---|
| `AddOwnedVehicle` (S) | `modules/vehicles/server.lua` | Enregistre un véhicule au nom d'un joueur et renvoie sa plaque | `concession` : achat ; `panel` : don |
| `GetOwnedVehicles` (S) | `modules/vehicles/server.lua` | Liste les véhicules d'un joueur | `concession` : rachat et contrat |
| `GetVehicleOwner` (S) | `modules/vehicles/server.lua` | Donne le propriétaire d'une plaque et, s'il est connecté, son numéro de joueur | `mecano` : usure, préparation |
| `LinkVehicle` (S) | `modules/vehicles/server.lua` | Relie un véhicule présent dans le monde à sa fiche : coffre, clés, propriétaire | `concession`, `garage` : à chaque sortie |
| `SetVehicleStored` (S) | `modules/vehicles/server.lua` | Marque un véhicule rangé ou sorti | `concession`, `panel` |
| `TransferVehicle` (S) | `modules/vehicles/server.lua` | Change le propriétaire | `concession` : contrat ; `panel` |
| `RemoveOwnedVehicle` (S) | `modules/vehicles/server.lua` | Supprime la fiche d'un véhicule | `concession` : rachat ; `panel` |
| `RepairVehicle` (S) | `modules/vehicles/engine.lua` | Répare la carrosserie et le moteur | `mecano` |
| `SetEngineBlocked` (S) | `modules/vehicles/engine.lua` | Empêche le démarrage tant qu'une raison est active | `secours` : batterie coupée |
| `SameInstanceAsVehicle` (S) | `modules/instances/server.lua` | Vérifie qu'un joueur et un véhicule sont dans le même monde | `mecano`, `tabac` |

## 4. Les 24 fonctions du moteur ZexM

**Origine :** le moteur lui-même, par l'objet global `ZexM`. Aucune ressource ne les déclare. Leur documentation est publiée par l'éditeur : <https://getzexm.com/fr/docs/>.

**Si une fonction manque.** Notre code teste la présence de 22 d'entre elles avant de les appeler. La colonne « Sans elle » indique l'effet de leur absence. `SetWorldTime` et `SetWorldWeather` sont appelées sans ce test : l'erreur est interceptée par le panel, qui répond par un message d'échec.

### 4.1 Véhicules et entités en réseau (6)

| Fonction | Utilité | Utilisée par | Sans elle |
|---|---|---|---|
| `GetNetworkVehicle` (S) | État d'un véhicule vu par le serveur : position, modèle, vitesse, moteur | `concession`, `garage`, `mecano`, `panel`, `secours`, `tabac` | Les actions sur un véhicule sont refusées |
| `GetNetworkVehicles` (S) | Liste de tous les véhicules présents | `concession`, `garage` : place libre et véhicule déjà sorti ; `mecano` : usure ; `tabac` : livraison | Pas d'usure ; `tabac` ne demande plus de véhicule |
| `GetVehicleOccupants` (S) | Joueurs assis dans un véhicule, par siège | `concession`, `garage`, `mecano`, `secours` | Pas de contrôle des passagers, pas d'usure |
| `GetVehicleNetworkId` (C) | Numéro réseau d'un véhicule, à transmettre au serveur | `concession`, `garage`, `mecano`, `panel`, `secours` | Les actions sur un véhicule sont refusées |
| `AllowCreation` (S) | Autorise un joueur à créer un véhicule, une seule fois et pendant 20 à 40 secondes. Sans cet accord, l'anti-triche du moteur peut refuser la création | `concession`, `garage`, `panel` | Création soumise aux seules règles du moteur |
| `DeleteNetworkEntity` (S) | Supprime une entité pour tous | `concession`, `garage` | Repli sur la fonction native `DeleteEntity` |

### 4.2 État d'un véhicule (6)

| Fonction | Utilité | Utilisée par | Sans elle |
|---|---|---|---|
| `SetVehicleSpeedMultiplier` (S) | Modifie la vitesse et la force | `mecano` : usure et préparation | L'usure reste affichée, sans effet |
| `SetVehicleEngineFragility` (S) | Modifie les dégâts subis par le moteur | `mecano` : huile usée | Pas de fragilité |
| `SetVehicleEngineHealth` (S) | Fixe l'état du moteur | `mecano` : réparations | Réparation du moteur refusée |
| `CleanVehicle` (S) | Nettoie un véhicule | `mecano` | Lavage refusé |
| `SetVehicleLock` (S) | Verrouille ou ouvre les portes | `mecano` : ouverture ; `secours` : désincarcération | Action refusée |
| `SetVehicleDoor` (S) | Ouvre une porte donnée | `secours` : désincarcération | Portes déverrouillées mais fermées |

### 4.3 Feu (3)

| Fonction | Utilité | Utilisée par | Sans elle |
|---|---|---|---|
| `StartEntityFire` (S) | Enflamme une entité | `secours` : exercice du staff | Exercice refusé |
| `StopEntityFire` (S) | Éteint cette entité | `secours` : extincteur | Extinction de zone seulement |
| `StopFireInRange` (S) | Éteint les feux dans un rayon | `secours` : extincteur | Extinction de l'entité seulement |

### 4.4 Joueur (5)

| Fonction | Utilité | Utilisée par | Sans elle |
|---|---|---|---|
| `AddPlayerHealth` (S) | Rend de la vie et joue le geste associé | `secours` : soins ; `resto`, `tabac` : geste de manger ou de boire, sans vie rendue | Soins refusés ; repas et boissons sans geste |
| `AllowHealing` (S) | Prévient l'anti-triche qu'un soin va avoir lieu | `panel` | Soin soumis aux seules règles du moteur |
| `SetPlayerAuthority` (S) | Prévient l'anti-triche d'une téléportation faite par le staff, 60 secondes au plus | `panel` | La téléportation peut être signalée |
| `HoldPhone` (C) | Met le téléphone dans la main du personnage | `phone` | Téléphone utilisable, non visible dans la main |
| `SetKeyMappingPadButton` (C) | Associe un bouton de manette à une commande | `phone` : croix directionnelle haut | Clavier seulement |

### 4.5 Personnages et monde (4)

| Fonction | Utilité | Utilisée par | Sans elle |
|---|---|---|---|
| `CreateNetworkPed` (S) | Crée un personnage vu par tous | `resto` : client ; `tabac` : vendeurs | Personnage absent, vente toujours possible |
| `StartPedRoute` (S) | Fait suivre un trajet à un personnage | `resto` : client | Client non affiché, vente toujours possible |
| `SetWorldTime` (S) | Change l'heure du serveur | `panel` | Action en échec |
| `SetWorldWeather` (S) | Change la météo du serveur | `panel` | Action en échec. La liste des météos est de toute façon vide dans cette copie |

## 5. L'objet joueur

`ZEX.GetPlayer` renvoie un objet avec des champs et des méthodes.

**Champs lus :** `source`, `identifier`, `characterId`, `name`, `group` et `job` (`name`, `label`, `grade`, `gradeLabel`, `duty`).

| Méthodes | Origine dans `zexframework` | Utilité | Utilisées par |
|---|---|---|---|
| `getIdentity` | `server/players.lua` | Prénom, nom et état civil | `concession`, `garage`, `mecano`, `neo`, `panel`, `phone`, `resto`, `tabac` |
| `getAccountMoney`, `getAccounts` | `modules/money/server.lua` | Lire les soldes | `concession`, `mecano`, `panel`, `phone`, `secours`, `shops`, `tabac` |
| `addAccountMoney`, `removeAccountMoney` | `modules/money/server.lua` | Créditer ou débiter le liquide (`money`) ou la banque (`bank`) | Toutes sauf `mecano`, `resto` et `ui` |
| `setAccountMoney` | `modules/money/server.lua` | Fixer un solde | `panel` |
| `addItem`, `removeItem`, `canCarryItem` | `modules/items/registry.lua` | Donner, retirer, vérifier la place | Toutes sauf `interim`, `phone` et `ui` |
| `getItem`, `getItemCount`, `getInventory`, `setItemData` | `modules/items/` | Lire l'inventaire et les données d'un objet | `concession`, `garage`, `mecano`, `panel`, `resto`, `secours`, `tabac` |
| `getWeight`, `getMaxWeight` | `modules/items/players.lua` | Poids porté | `panel` |
| `openStash` | `modules/items/registry.lua` | Ouvrir un coffre partagé | `resto` |
| `setJob`, `setDuty` | `modules/jobs/server.lua` | Métier et service | `setJob` : `panel` ; `setDuty` : `mecano`, `neo`, `resto`, `tabac` |
| `hire`, `promote`, `fire`, `resign` | `modules/jobs/boss.lua` | Embaucher, changer un grade, renvoyer, démissionner | `mecano`, `resto`, `tabac` |
| `paySociety`, `receiveFromSociety` | `modules/society/server.lua` | Déplacer l'argent entre un joueur et un compte d'entreprise, en une seule opération | `mecano`, `resto`, `tabac` |

`getName` et `setGroup`, visibles dans `ngrp_panel`, ne viennent pas de ZEX : ce sont des méthodes de sa propre couche d'adaptation.

## 6. Les événements du framework

| Événement | Origine dans `zexframework` | Signification | Écouté par |
|---|---|---|---|
| `zex:playerLoaded` (S) | `server/players.lua` | Joueur chargé | `neo` : amendes en retard ; `panel` : entrée dans la liste |
| `zex:jobChanged` (S) | `modules/jobs/server.lua` | Métier changé | `panel` |
| `zex:groupChanged` (S) | `server/access.lua` | Groupe changé | `panel` |
| `zex:identityChanged` (S) | `server/players.lua` | Identité changée | `panel` |
| `zex:characterSwitched` (S) | `modules/characters/server.lua` | Changement de personnage | `panel`, `phone` : fin d'appel |
| `zex:vehicleOwnerChanged` (S) | `modules/vehicles/server.lua` | Véhicule acheté, transféré ou supprimé | `mecano` : nettoyage de l'usure |
| `zex:playerDied`, `zex:playerRevived` (S) | `modules/death/server.lua` | Joueur à terre, puis relevé | `secours` |
| `zex:onDeath` (C) | `modules/death/client.lua` | Le joueur local est à terre | `mecano`, `resto`, `secours`, `tabac` : fermeture des fenêtres |
| `zex:onDeathText`, `zex:onRespawn` (C) | `modules/death/client.lua` | Texte de l'écran de mort, retour en jeu | `secours` |

## 7. Les modules appelés par export

Tous ces appels sont protégés par `pcall` ou par un test d'état : ces modules sont **facultatifs**, sauf `zex_inventory` quand le manifeste le déclare.

| Module | Export | Utilité | Utilisé par | Sans lui |
|---|---|---|---|---|
| `zex_inventory` | `GiveVehicleKey` | Remet la clé d'un véhicule | `concession`, `garage` | Pas de clé |
| `zex_inventory` | `Close` | Ferme l'inventaire | `tabac` | L'inventaire reste ouvert |
| `zex_fuel` | `SetFuel`, `GetFuel` | Lit ou fixe le carburant | `concession`, `garage`, `panel` | Niveau non géré |
| `zex_proximity` | `setPlayerCall` | Place deux joueurs sur un canal vocal | `phone` | Appel sans voix |
| `zex_target` | Aucun, état de la ressource seulement | Menu du staff en visant | `panel` | Menu absent |
| `streetmap` | `getLocation` | Nom de la rue | `neo`, `secours` | `neo` utilise la fonction native ; `secours` envoie l'appel sans rue |

## 8. Les tables du framework

Nos ressources créent leurs propres tables, décrites dans le [README](../README.md). Certaines lisent ou modifient aussi celles de ZEX, en SQL direct. C'est le point à surveiller en premier lors d'une adaptation.

| Ressource | Lecture | Écriture |
|---|---|---|
| `ngrp_garage` | `zex_vehicles`, `zex_characters` | `zex_vehicles` : véhicule rangé ou sorti |
| `ngrp_mecano` | `zex_vehicles` | Aucune |
| `ngrp_neo` | `zex_characters`, `zex_jobs`, `zex_vehicles` | `zex_characters` : licences d'un personnage absent ; `zex_jobs` et `zex_job_grades` : mise à jour des anciens noms de services au démarrage |
| `ngrp_panel` | `zex_characters`, `zex_inventory`, `zex_money`, `zex_society`, `zex_users`, `zex_vehicles` | `zex_characters` : identité d'un joueur absent ; `zex_vehicles` : plaque ; suppression d'un personnage : lignes de `zex_money`, `zex_inventory`, `zex_vehicles`, `zex_bills` (impayées) et `zex_characters`, mise à jour de `zex_users` |
| `ngrp_phone` | `zex_vehicles` | Aucune |

`ngrp_panel` crée aussi deux vues en lecture seule sur ces tables, `users` et `owned_vehicles`.

Les autres ressources n'accèdent à aucune table du framework. `ngrp_concession` lit en plus un fichier de `zexframework`, `modules/commands/vehicle_names.lua`, pour proposer des noms de modèles au staff. Sans lui, la saisie reste libre.

## 9. Les réglages nécessaires

### Dans `zexframework`

| Réglage | Pourquoi |
|---|---|
| `Config.Resources.Death = 'ngrp_secours'` | Confie l'écran de mort à `ngrp_secours` à la place du module d'origine. Sans ce réglage, ses délais et ses appels ne s'appliquent pas |

### Dans la configuration du moteur

Ces options sont à activer selon les ressources utilisées. Sans elles, la ressource fonctionne, mais l'effet indiqué est absent.

| Option | Effet | Ressources |
|---|---|---|
| `6m_animations` | Gestes des personnages | `interim`, `mecano`, `neo`, `tabac` |
| `6m_itineraires` | Point GPS sur la carte | `interim`, `neo`, `panel` |
| `6m_plaques_scripts` | Écriture de la plaque | `concession`, `garage`, `panel` |
| `6m_feu_script` | Allumer et éteindre un feu | `secours` |
| `6m_pnj_script` | Personnages créés par le serveur | `resto`, `tabac` |
| `6m_pnj_ronde` | Trajets de ces personnages | `resto` |
| `6m_voix` | Voix des appels, avec `zex_proximity` | `phone` |

## 10. Les objets attendus dans l'inventaire

Nos ressources créent leurs propres objets avec `ZEX.RegisterItem`. Celles-ci utilisent aussi des objets qui doivent déjà exister :

| Ressource | Objets |
|---|---|
| `ngrp_secours` | `bandage`, `first_aid_kit`, `defibrillator`, `adrenaline`, `flashlight` |
| `ngrp_mecano` | `toolbox`, `wash_kit` |
| `ngrp_tabac` | `beer`, `coffee` |
| `ngrp_garage`, `ngrp_concession` | `car_key` |
| `ngrp_shops` | Ceux des listes `Config.Presets`, modifiables |

## 11. Les intégrations facultatives du panel

`ngrp_panel` garde des appels à des ressources de l'écosystème FiveM / ESX. **Aucune n'est requise ni fournie**, et toutes sont testées avant usage.

| Ressource | Usage | Sans elle |
|---|---|---|
| `screenshot-basic` | Capture d'écran d'un joueur | Action refusée avec un message |
| `illenium-appearance`, `skinchanger` | Apparence d'un joueur | Action refusée avec un message, ou apparence inchangée |
| `WaveShield` | Exception d'anti-triche | Remplacée par `ZexM.SetPlayerAuthority` |
| `es_extended` | Framework d'origine | Remplacé par la couche d'adaptation à ZEX |
| `esx_garage` | Liste des garages | Liste vide |
| `ps_meteo`, `wasabi_ambulance`, `ox_inventory` | Anciens réglages de météo, de soins et d'images d'objets | Météo et soins remplacés par ZEX et ZexM ; images d'objets absentes |

## 12. Adapter le code à un autre framework

Ordre conseillé, du plus simple au plus couplé :

| Étape | Ressources | Difficulté principale |
|---|---|---|
| 1 | `ui` | Aucune |
| 2 | `interim`, `shops` | Joueur, argent, objets et points d'interaction |
| 3 | `resto`, `tabac` | S'ajoutent les métiers, les comptes d'entreprise et les objets utilisables |
| 4 | `phone`, `neo` | Recherches SQL dans les tables du framework, permis et voix |
| 5 | `concession`, `garage`, `mecano` | Véhicules enregistrés et entités en réseau |
| 6 | `secours` | Gestion de la mort par le framework |
| 7 | `panel` | Couplage le plus large, mais concentré dans cinq fichiers `zex_*.lua` |

Une façon de faire est d'écrire une ressource intermédiaire qui expose les 53 fonctions sous les mêmes noms. Nos scripts resteraient alors presque inchangés. Les fonctions les plus partagées sont à traiter en premier : `GetPlayer` et son objet joueur, `GetPlayerCoords`, `Notify`, `AddPoint`, `RegisterServerCallback` et `AwaitServerCallback`.

Ce qui n'a pas d'équivalent courant sur une autre plateforme :

- `SetVehicleSpeedMultiplier` et `SetVehicleEngineFragility`, pour l'usure de `mecano` ;
- `HoldDeath`, pour les soins de `secours` ;
- `LinkVehicle`, qui rattache un véhicule du monde à sa fiche ;
- `AllowCreation`, liée à l'anti-triche du moteur : elle peut être retirée si l'autre plateforme n'en a pas besoin.

## 13. Détail par ressource

### `ngrp_concession`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`
- **Framework, côté serveur (15) :** `AddOwnedVehicle`, `AddSocietyMoney`, `GetOwnedVehicles`, `GetPlayer`, `GetPlayerCoords`, `GetSocietyMoney`, `IsBoss`, `LinkVehicle`, `Notify`, `RegisterJob`, `RegisterServerCallback`, `RemoveOwnedVehicle`, `RemoveSocietyMoney`, `SetVehicleStored`, `TransferVehicle`
- **Moteur, côté serveur (5) :** `AllowCreation`, `DeleteNetworkEntity`, `GetNetworkVehicle`, `GetNetworkVehicles`, `GetVehicleOccupants`
- **Framework, côté client (4) :** `AddPoint`, `AwaitServerCallback`, `Notify`, `RemovePoint`
- **Moteur, côté client (1) :** `GetVehicleNetworkId`
- **Méthodes du joueur :** `addAccountMoney`, `getAccountMoney`, `getIdentity`, `getInventory`, `removeAccountMoney`, `removeItem`
- **Exports :** `zex_fuel:SetFuel`, `zex_inventory:GiveVehicleKey`

### `ngrp_garage`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`
- **Framework, côté serveur (6) :** `GetPlayer`, `GetPlayerByCharacterId`, `GetPlayerCoords`, `LinkVehicle`, `Notify`, `RegisterServerCallback`
- **Moteur, côté serveur (5) :** `AllowCreation`, `DeleteNetworkEntity`, `GetNetworkVehicle`, `GetNetworkVehicles`, `GetVehicleOccupants`
- **Framework, côté client (6) :** `AddPoint`, `AwaitServerCallback`, `HidePrompt`, `Notify`, `RemovePoint`, `ShowPrompt`
- **Moteur, côté client (1) :** `GetVehicleNetworkId`
- **Méthodes du joueur :** `addAccountMoney`, `getIdentity`, `getInventory`, `removeAccountMoney`, `removeItem`
- **Exports :** `zex_fuel:GetFuel`, `zex_fuel:SetFuel`, `zex_inventory:GiveVehicleKey`
- **Tables du framework :** `zex_characters`, `zex_vehicles`

### `ngrp_interim`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`
- **Framework, côté serveur (3) :** `GetPlayer`, `GetPlayerCoords`, `RegisterServerCallback`
- **Framework, côté client (8) :** `AddPoint`, `AwaitServerCallback`, `CreateBlip`, `HidePrompt`, `Notify`, `RemoveBlip`, `RemovePoint`, `ShowPrompt`
- **Méthodes du joueur :** `addAccountMoney`

### `ngrp_mecano`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`, `zex_inventory`
- **Framework, côté serveur (15) :** `GetItems`, `GetPlayer`, `GetPlayerCoords`, `GetSocietyMoney`, `GetVehicleOwner`, `IsBoss`, `IsCuffed`, `IsDead`, `Notify`, `RegisterItem`, `RegisterJob`, `RegisterServerCallback`, `RepairVehicle`, `SameInstance`, `SameInstanceAsVehicle`
- **Moteur, côté serveur (8) :** `CleanVehicle`, `GetNetworkVehicle`, `GetNetworkVehicles`, `GetVehicleOccupants`, `SetVehicleEngineFragility`, `SetVehicleEngineHealth`, `SetVehicleLock`, `SetVehicleSpeedMultiplier`
- **Framework, côté client (10) :** `AddPoint`, `AddTarget`, `AwaitServerCallback`, `CreateBlip`, `GetPlayerData`, `IsDead`, `Notify`, `RemoveBlip`, `RemovePoint`, `RemoveTarget`
- **Moteur, côté client (1) :** `GetVehicleNetworkId`
- **Méthodes du joueur :** `addItem`, `canCarryItem`, `fire`, `getAccountMoney`, `getIdentity`, `getItemCount`, `hire`, `paySociety`, `promote`, `receiveFromSociety`, `removeItem`, `resign`, `setDuty`
- **Événements du framework :** `zex:onDeath`, `zex:vehicleOwnerChanged`
- **Exports :** `ngrp_garage:towVehicle`
- **Tables du framework :** `zex_vehicles`

### `ngrp_neo`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`
- **Framework, côté serveur (12) :** `AddSocietyMoney`, `GetOnDuty`, `GetPlayer`, `GetPlayerByCharacterId`, `GetPlayerCoords`, `GetPlayers`, `HasLicense`, `Notify`, `RegisterItem`, `RegisterJob`, `RegisterUsableItem`, `RemoveLicense`
- **Framework, côté client (4) :** `AddPoint`, `CreateBlip`, `Notify`, `RemoveBlip`
- **Méthodes du joueur :** `addItem`, `getIdentity`, `removeAccountMoney`, `removeItem`, `setDuty`
- **Événements du framework :** `zex:playerLoaded`
- **Exports :** `streetmap:getLocation`
- **Tables du framework :** `zex_characters`, `zex_job_grades`, `zex_jobs`, `zex_vehicles`

### `ngrp_panel`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`
- **Framework, côté serveur (15) :** `AddOwnedVehicle`, `AddSocietyMoney`, `ChangeMoneyByIdentifier`, `GetItems`, `GetJobs`, `GetPlayer`, `GetPlayerCoords`, `IsDead`, `RemoveOwnedVehicle`, `RemoveSocietyMoney`, `Revive`, `SetJobByIdentifier`, `SetStatus`, `SetVehicleStored`, `TransferVehicle`
- **Moteur, côté serveur (6) :** `AllowCreation`, `AllowHealing`, `GetNetworkVehicle`, `SetPlayerAuthority`, `SetWorldTime`, `SetWorldWeather`
- **Framework, côté client (2) :** `AddTarget`, `RemoveTarget`
- **Moteur, côté client (1) :** `GetVehicleNetworkId`
- **Méthodes du joueur :** `addAccountMoney`, `addItem`, `getAccounts`, `getIdentity`, `getInventory`, `getMaxWeight`, `getWeight`, `removeAccountMoney`, `removeItem`, `setAccountMoney`, `setJob`
- **Événements du framework :** `zex:characterSwitched`, `zex:groupChanged`, `zex:identityChanged`, `zex:jobChanged`, `zex:playerLoaded`
- **Exports :** `zex_fuel:SetFuel`
- **Tables du framework :** `zex_bills`, `zex_characters`, `zex_inventory`, `zex_money`, `zex_society`, `zex_users`, `zex_vehicles`

### `ngrp_phone`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`
- **Framework, côté serveur (4) :** `GetPlayer`, `GetPlayerByCharacterId`, `HasLicense`, `Notify`
- **Moteur, côté client (2) :** `HoldPhone`, `SetKeyMappingPadButton`
- **Méthodes du joueur :** `addAccountMoney`, `getAccounts`, `getIdentity`, `removeAccountMoney`
- **Événements du framework :** `zex:characterSwitched`
- **Exports :** `zex_proximity:setPlayerCall`
- **Tables du framework :** `zex_vehicles`

### `ngrp_resto`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`, `zex_inventory`
- **Framework, côté serveur (16) :** `AddSocietyMoney`, `AddStatus`, `GetPlayer`, `GetPlayerCoords`, `GetSocietyMoney`, `IsBoss`, `IsCuffed`, `IsDead`, `Notify`, `RegisterItem`, `RegisterJob`, `RegisterServerCallback`, `RegisterStash`, `RegisterUsableItem`, `RemoveSocietyMoney`, `SameInstance`
- **Moteur, côté serveur (3) :** `AddPlayerHealth`, `CreateNetworkPed`, `StartPedRoute`
- **Framework, côté client (8) :** `AddPoint`, `AwaitServerCallback`, `CreateBlip`, `GetPlayerData`, `IsDead`, `Notify`, `RemoveBlip`, `RemovePoint`
- **Méthodes du joueur :** `addItem`, `canCarryItem`, `fire`, `getIdentity`, `getInventory`, `getItem`, `getItemCount`, `hire`, `openStash`, `paySociety`, `promote`, `receiveFromSociety`, `removeItem`, `resign`, `setDuty`
- **Événements du framework :** `zex:onDeath`

### `ngrp_secours`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`, `zex_inventory`
- **Framework, côté serveur (17) :** `AwaitClientCallback`, `GetDeath`, `GetItems`, `GetOnDuty`, `GetPlayer`, `GetPlayerCoords`, `GetPlayers`, `HoldDeath`, `IsCuffed`, `IsDead`, `LeaveInstance`, `Notify`, `RegisterItem`, `RegisterServerCallback`, `Revive`, `SameInstance`, `SetEngineBlocked`
- **Moteur, côté serveur (8) :** `AddPlayerHealth`, `GetNetworkVehicle`, `GetVehicleOccupants`, `SetVehicleDoor`, `SetVehicleLock`, `StartEntityFire`, `StopEntityFire`, `StopFireInRange`
- **Framework, côté client (12) :** `AddPoint`, `AddTarget`, `AwaitServerCallback`, `CreateBlip`, `GetHealth`, `GetPlayerData`, `IsDead`, `Notify`, `RegisterClientCallback`, `RemoveBlip`, `RemovePoint`, `RemoveTarget`
- **Moteur, côté client (1) :** `GetVehicleNetworkId`
- **Méthodes du joueur :** `addAccountMoney`, `addItem`, `canCarryItem`, `getAccountMoney`, `getItemCount`, `removeAccountMoney`, `removeItem`
- **Événements du framework :** `zex:onDeath`, `zex:onDeathText`, `zex:onRespawn`, `zex:playerDied`, `zex:playerRevived`
- **Exports :** `ngrp_neo:addCall`, `streetmap:getLocation`

### `ngrp_shops`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`, `zex_inventory`
- **Framework, côté serveur (6) :** `AddSocietyMoney`, `GetItems`, `GetPlayer`, `GetPlayerCoords`, `GetSocietyMoney`, `RegisterServerCallback`
- **Framework, côté client (4) :** `AddPoint`, `AwaitServerCallback`, `Notify`, `RemovePoint`
- **Méthodes du joueur :** `addAccountMoney`, `addItem`, `canCarryItem`, `getAccountMoney`, `removeAccountMoney`, `removeItem`

### `ngrp_tabac`

- **Déclarées dans le manifeste :** `zexframework`, `zex_sql`, `zex_inventory`
- **Framework, côté serveur (19) :** `AddSocietyMoney`, `AddStatus`, `GetItems`, `GetOnDuty`, `GetPlayer`, `GetPlayerByCharacterId`, `GetPlayerCoords`, `GetSocietyMoney`, `IsBoss`, `IsCuffed`, `IsDead`, `Notify`, `RegisterItem`, `RegisterJob`, `RegisterServerCallback`, `RegisterUsableItem`, `RemoveSocietyMoney`, `SameInstance`, `SameInstanceAsVehicle`
- **Moteur, côté serveur (4) :** `AddPlayerHealth`, `CreateNetworkPed`, `GetNetworkVehicle`, `GetNetworkVehicles`
- **Framework, côté client (8) :** `AddPoint`, `AwaitServerCallback`, `CreateBlip`, `GetPlayerData`, `IsDead`, `Notify`, `RemoveBlip`, `RemovePoint`
- **Méthodes du joueur :** `addAccountMoney`, `addItem`, `canCarryItem`, `fire`, `getAccountMoney`, `getIdentity`, `getInventory`, `getItem`, `getItemCount`, `hire`, `paySociety`, `promote`, `receiveFromSociety`, `removeAccountMoney`, `removeItem`, `resign`, `setDuty`, `setItemData`
- **Événements du framework :** `zex:onDeath`
- **Exports :** `ngrp_neo:addCall`, `zex_inventory:Close`

### `ngrp_ui`

Aucune dépendance.

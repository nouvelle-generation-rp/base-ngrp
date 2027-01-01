# `ngrp_secours` : joueurs à terre, SAMU et pompiers

| | |
|---|---|
| **Rôle** | Gérer l'écran d'un joueur à terre, les soins du SAMU et le matériel des pompiers |
| **État** | À valider en jeu |
| **Volume** | 11 fichiers, 897 lignes de Lua, 202 lignes d'interface |
| **Origine** | Créé pour le projet |
| **Commandes** | `/soigner` (secouristes), `/secours` et `/incendie` (staff) |
| **Métiers utilisés** | `ambulance` et `pompier`, créés par [`ngrp_neo`](ngrp_neo.md) |
| **Objets créés** | `perfusion`, `extincteur`, `desincarceration` |
| **Table** | `ngrp_secours` |

## Rôle

La ressource donne une utilité aux secouristes : un joueur à terre doit les attendre s'il y en a en service. Elle remplace pour cela le module de mort fourni par ZEX.

## Fonctionnement

### Le joueur à terre (`client/death.lua`, `server/main.lua`)

| Situation | Attente avant de se relever seul |
|---|---|
| Au moins un secouriste en service | 300 secondes ; **E** appelle les secours, l'alerte arrive dans NEO |
| Aucun secouriste en service | 20 secondes |

Au réveil, le joueur rejoint l'hôpital le plus proche avec toute sa vie. Si aucun hôpital n'est placé, il se relève sur place avec la moitié de sa vie. Le délai suit les prises et fins de service, et le réveil est bloqué pendant un soin.

### Les soins (`server/care.lua`)

| Soin | Patient | Objet | Durée | Vie rendue | Qui |
|---|---|---|---|---|---|
| Pansement | Conscient | `bandage` | 5 s | 25 | SAMU, pompiers |
| Soin des plaies | Conscient | `first_aid_kit` | 10 s | 60 | SAMU, pompiers |
| Perfusion | Conscient | `perfusion` | 8 s | 100 | SAMU, à partir d'Infirmier |
| Défibrillation | À terre | `defibrillator`, conservé | 10 s | Réanimé à 40 | SAMU, pompiers |
| Adrénaline | À terre | `adrenaline` | 6 s | Réanimé à 60 | SAMU, à partir d'Infirmier |
| Admission à l'hôpital | Les deux | Aucun | 8 s | 100 | SAMU, pompiers, à 15 m d'un hôpital |

Le secouriste doit rester à moins de 3 mètres et un patient n'est soigné que par une personne à la fois. L'objet n'est retiré qu'à la fin, et il est rendu si le soin échoue.

Un joueur conscient peut aussi se faire soigner seul à l'accueil d'un hôpital pour 50 €, seulement si aucun secouriste n'est en service.

### Les pompiers (`server/vehicles.lua`)

À moins de 7 mètres d'un véhicule : éteindre le feu (`extincteur`), désincarcérer (`desincarceration`, ouvre les portes), couper ou rebrancher la batterie. La commande `/incendie` permet au staff d'allumer un feu d'exercice sur un véhicule vide, avec un appel aux pompiers.

### Les lieux (`server/points.lua`)

Le staff place trois types de lieux avec `/secours` : `hopital`, armoire `ambulance`, armoire `pompier`. Un agent en service y prend son matériel dans la limite d'une dotation.

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `examine` | Secouriste en service | Bilan du patient et soins possibles |
| `care` | Secouriste en service, grade selon le soin | Soin |
| `selfCare` | Joueur à l'accueil | Soin payant, si personne n'est en service |
| `vehicle` | Pompier en service | Feu, portes, batterie |
| `locker`, `equip` | Secouriste en service | Armoire de son service |
| `exercise` | Staff | Feu d'exercice, cinq au plus |
| `admin` | Staff | Placer ou retirer un lieu |

Trois événements complètent ces actions pour le joueur à terre : `ngrp_secours:askDown`, `ngrp_secours:callRescue` et `ngrp_secours:wake`. Le serveur contrôle le délai et l'état du joueur.

## Communication avec les autres ressources

| Ressource | Lien |
|---|---|
| [`ngrp_neo`](ngrp_neo.md) | Export `addCall` pour « Personne à terre » (15) et « Véhicule en feu » (18). Métiers et grades `ambulance` et `pompier` |

L'interface n'utilise pas [`ngrp_ui`](ngrp_ui.md) : elle a son propre style, sobre. Aucun export n'est fourni.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Mort et réanimation | `IsDead`, `GetDeath`, `HoldDeath`, `Revive`, `LeaveInstance` ; événements `zex:playerDied`, `zex:playerRevived`, `zex:onDeath`, `zex:onDeathText`, `zex:onRespawn` |
| **Réglage obligatoire** | `Config.Resources.Death = 'ngrp_secours'` dans `zexframework`, à la place du module de mort d'origine |
| Santé | `GetHealth`, `AddPlayerHealth`, `RegisterClientCallback`, `AwaitClientCallback` |
| Équipes | `GetOnDuty`, `GetPlayers` |
| Véhicules | `SetEngineBlocked`, `SetVehicleLock`, `SetVehicleDoor`, `StartEntityFire`, `StopEntityFire`, `StopFireInRange`, `GetVehicleOccupants` |
| Interaction | `AddTarget`, `AddPoint`, `CreateBlip`, `Notify` |
| Objets | `zex_inventory` : `bandage`, `first_aid_kit`, `defibrillator`, `adrenaline`, `flashlight` |
| Moteur | Réglage `6m_feu_script` (feu) |
| Facultatif | `streetmap` (nom de la rue) |

**Point d'attention pour une adaptation.** La gestion de la mort appartient au framework : il faudra un équivalent de `HoldDeath`, qui empêche le réveil pendant un soin. Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

`ngrp_secours` contient les hôpitaux et les armoires : type, position et orientation.

## Réglages principaux

`Config.Death`, `Config.Care`, `Config.SelfCare`, `Config.Vehicle`, `Config.Lockers`, `Config.Jobs`, `Config.CareDistance`, `Config.HospitalDistance`.

## Limites connues

- Porter un blessé n'est pas géré par cette ressource : cette action vient d'un module de ZEX, absent de ce dépôt.
- Sans hôpital placé, l'admission et les soins à l'accueil sont impossibles.
- ZexM n'a ni fumée ni particules, et l'extincteur ne se voit pas dans la main.
- Depuis l'inventaire ZEX, tout joueur qui possède un défibrillateur ou de l'adrénaline peut s'en servir, sans passer par cette ressource.

# `ngrp_mecano` : atelier mécanique

| | |
|---|---|
| **Rôle** | Faire vivre un métier de mécanicien : usure, réparations, préparation, factures et entreprise |
| **État** | À valider en jeu |
| **Volume** | 11 fichiers, 1 131 lignes de Lua, 271 lignes d'interface |
| **Origine** | Repris d'un script d'une base FiveM / ESX antérieure et réécrit pour ZEX |
| **Commandes** | `/mecano` (employés), `/atelier` (staff) |
| **Métier créé** | `mecano` : Apprenti, Mécanicien, Chef d'atelier, Patron |
| **Objets créés** | `piece_frein`, `piece_huile`, `piece_bougie`, `piece_pneu`, `kit_moteur`, `kit_carrosserie`, `kit_complet` |
| **Tables** | `ngrp_mecano_points`, `ngrp_mecano_vehicles`, `ngrp_mecano_log` |

## Rôle

Les véhicules des joueurs s'usent en roulant. Un mécanicien établit un diagnostic, remplace les pièces et facture son travail. Plusieurs entreprises concurrentes peuvent exister : il suffit d'ajouter une ligne dans `Config.Companies`.

## Fonctionnement

### L'usure (`server/wear.lua`)

Toutes les 15 secondes, le serveur parcourt les véhicules enregistrés qui ont un conducteur et roulent à 5 km/h ou plus. Quatre pièces passent progressivement de 100 à 0.

| Pièce | Effet à 0 |
|---|---|
| Freins | Avertissement seulement : le moteur ZexM ne sait pas allonger le freinage |
| Huile | Il reste 75 % de la puissance, dégâts du moteur multipliés par 3 |
| Bougies | Il reste 65 % de la puissance |
| Pneus | Il reste 70 % de la puissance |

Le conducteur est prévenu à 35 %, puis à 15 %. Les valeurs sont enregistrées toutes les minutes. À l'arrêt de la ressource, les véhicules retrouvent leurs réglages d'origine.

### Les réparations (`server/work.lua`)

| Opération | Objet | Lieu |
|---|---|---|
| Remise en route (moteur à 45 %) | `toolbox`, conservée | Hors de l'atelier |
| Plaquettes, vidange, bougies | 1 pièce | Atelier |
| Pneus | 4 pneus | Atelier |
| Moteur, carrosserie | Kit correspondant | Atelier |
| Réparation complète | `kit_complet` | Partout |

L'atelier couvre un rayon de 25 mètres. Le véhicule doit être à l'arrêt et à moins de 6 mètres.

**Autres gestes :** laver, ouvrir les portes, remorquer au garage du propriétaire.

**Préparation moteur :** trois niveaux, à 6 500, 9 500 et 15 000 €, pour 5, 10 et 15 % de puissance en plus. Le propriétaire doit être présent et accepter le paiement.

### L'entreprise (`server/company.lua`)

Service, factures de 10 à 50 000 € acceptées par le client, commission de 10 % pour l'employé, comptoir de neuf articles, annonces, démission et gestion par le patron.

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `vehicle` | Employé en service | Diagnostic du véhicule visé |
| `repair`, `service` | Employé en service | Réparation ou geste simple, avec durée et contrôle avant et après |
| `tune` | À partir de Mécanicien | Préparation payée par le propriétaire |
| `bill` | Employé en service | Facture proposée à un joueur à moins de 5 mètres |
| `shop`, `buy` | Employé | Achat de pièces, payé par l'employé et versé à l'entreprise |
| `announce` | À partir de Chef d'atelier | Annonce aux joueurs, une toutes les 300 secondes |
| `menu`, `duty`, `resign` | Employé | Écran de l'entreprise, service, démission |
| `boss` | Patron | Dépôt, retrait, grade, renvoi, embauche |
| `admin` | Staff | Placer ou retirer un atelier ou un comptoir de pièces |

## Communication avec les autres ressources

| Ressource | Lien |
|---|---|
| [`ngrp_garage`](ngrp_garage.md) | Export `towVehicle`. Sans cette ressource, le remorquage est refusé |
| [`ngrp_ui`](ngrp_ui.md) | Thème de l'interface |

Aucun export n'est fourni.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Métier, service, entreprise | `RegisterJob`, `IsBoss`, `GetSocietyMoney`, méthodes `setDuty`, `paySociety`, `receiveFromSociety`, `hire`, `promote`, `fire`, `resign` du joueur |
| Objets | `RegisterItem`, `GetItems`, `zex_inventory` pour `toolbox` et `wash_kit` |
| Propriétaire du véhicule | `GetVehicleOwner`, événement `zex:vehicleOwnerChanged`, lecture de `zex_vehicles` |
| État du joueur | `IsDead`, `IsCuffed`, `SameInstance`, `SameInstanceAsVehicle` |
| Véhicule | `RepairVehicle`, `CleanVehicle`, `SetVehicleLock`, `SetVehicleEngineHealth`, `SetVehicleEngineFragility`, `SetVehicleSpeedMultiplier`, `GetNetworkVehicle`, `GetNetworkVehicles`, `GetVehicleOccupants` |
| Interaction | `AddPoint`, `AddTarget`, `CreateBlip`, `Notify` |

L'usure repose sur deux fonctions propres au moteur ZexM (`SetVehicleSpeedMultiplier`, `SetVehicleEngineFragility`) : c'est la partie la plus délicate à porter. Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `ngrp_mecano_points` | Ateliers et comptoirs de pièces |
| `ngrp_mecano_vehicles` | Usure des quatre pièces et niveau de préparation, par plaque |
| `ngrp_mecano_log` | Activité de l'entreprise, effacée après 30 jours |

## Réglages principaux

`Config.Companies`, `Config.Grades`, `Config.Wear`, `Config.Repairs`, `Config.Services`, `Config.Tuning`, `Config.Shop`, `Config.Items`, `Config.Bill`, `Config.Commission`, `Config.Gesture`.

## Limites connues

- L'usure des freins n'a pas d'effet sur la conduite.
- Les kits de réparation de l'inventaire ZEX restent utilisables par tous. Leur limitation à un simple dépannage se règle dans `zex_inventory`, qui n'est pas dans ce dépôt.
- Les salaires sont à 0 et les prix sont provisoires.
- Les vitesses d'usure n'ont pas été réglées en conditions réelles.

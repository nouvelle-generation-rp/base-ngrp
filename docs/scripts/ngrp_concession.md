# `ngrp_concession` : concessions

| | |
|---|---|
| **Rôle** | Vendre, exposer, faire essayer et racheter des véhicules |
| **État** | Essayé en jeu. Le chargement des modèles a été réécrit dans cette copie et n'a pas été revu en jeu |
| **Volume** | 7 fichiers, 1 141 lignes de Lua, 360 lignes d'interface |
| **Origine** | Repris d'un script d'une base FiveM / ESX antérieure et réécrit pour ZEX |
| **Commandes** | `/concession` (staff), `/expo` (patron ou staff), `/vendrevehicule` (tous) |
| **Métier créé** | `concessionnaire` : Stagiaire, Vendeur, Chef des ventes, Patron |
| **Tables** | `ngrp_dealers`, `ngrp_dealer_log` |

## Rôle

La ressource gère un nombre libre de concessions, créées en jeu par le staff. Chacune a son catalogue, ses prix, ses lieux et l'un des deux modes suivants :

- **`automatic`** : stock illimité, aucun employé nécessaire ;
- **`society`** : stock limité, commandes payées par l'entreprise, ventes versées sur son compte.

## Fonctionnement

1. Le staff crée la concession avec `/concession`, place ses lieux et ajoute des modèles.
2. Un joueur ouvre le showroom. Le client affiche un exemplaire local, visible par lui seul, avec une caméra, une rotation et un choix de 11 couleurs.
3. À l'achat, le serveur relit le prix et le stock, débite le compte, puis enregistre le véhicule dans ZEX avec une plaque générée (format `AA123BB`). Si l'enregistrement échoue, le joueur est remboursé.
4. Si une place de livraison est libre, le client fait apparaître le véhicule. Le serveur contrôle qu'il existe, qu'il est proche et que c'est le bon modèle, puis il le relie à son propriétaire, remet la clé et fait le plein. Sinon, le véhicule attend au garage.

Les sept types de lieux : `showroom`, `preview`, `spawn`, `management`, `resell`, `test`, `finance`.

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `open` | Tous, selon l'écran | Ouvre le showroom, la gestion, la caisse ou le rachat |
| `buy`, `spawned` | Tous | Achat, puis contrôle du véhicule apparu |
| `test`, `testStarted`, `testEnd` | Tous | Essai de 120 secondes, une fois par minute, plaque `ESSAI`, retour au point de départ |
| `sell` | Propriétaire | Rachat à 50 % du prix de gros par défaut. Le véhicule doit être proche et vide, ou rangé, et ne pas être en fourrière |
| `contract`, `offer`, `answer` | Propriétaire, puis acheteur | Vente entre deux joueurs : 5 mètres, 180 secondes pour répondre, paiement en banque ou en liquide |
| `price` | Patron ou staff | Prix de vente. Pour le patron, entre 1 et 3 fois le prix de gros |
| `order` | Patron | Commande de stock, payée par l'entreprise, 50 exemplaires au plus |
| `expo`, `expoRemove` | Patron ou staff | Jusqu'à trois véhicules exposés par concession |
| `deposit`, `withdraw` | Patron | Argent de l'entreprise |
| `admin` | Staff | Créer, régler, placer, supprimer une concession, gérer son catalogue |

## Communication avec les autres ressources

| Ressource | Lien |
|---|---|
| [`ngrp_garage`](ngrp_garage.md) | Lit `ngrp_garage_vehicles` pour refuser la vente d'un véhicule en fourrière. Efface les clés partagées à la vente, et l'état du véhicule au rachat. Facultatif |
| [`ngrp_ui`](ngrp_ui.md) | Thème de l'interface |

Aucun export n'est fourni.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Véhicules enregistrés | `AddOwnedVehicle`, `GetOwnedVehicles`, `LinkVehicle`, `SetVehicleStored`, `TransferVehicle`, `RemoveOwnedVehicle` |
| Métier et argent | `RegisterJob`, `IsBoss`, `GetSocietyMoney`, `AddSocietyMoney`, `RemoveSocietyMoney`, méthodes du joueur |
| Entités réseau | `AllowCreation`, `DeleteNetworkEntity`, `GetNetworkVehicle`, `GetNetworkVehicles`, `GetVehicleOccupants`, `GetVehicleNetworkId` |
| Facultatif | `zex_inventory` (clé), `zex_fuel` (plein), fichier `modules/commands/vehicle_names.lua` du framework (aide à la saisie des modèles) |

Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `ngrp_dealers` | Une ligne par concession. Mode, lieux, catalogue, prix, stock et expositions sont en JSON |
| `ngrp_dealer_log` | Journal des ventes, rachats et mouvements de caisse |

## Réglages principaux

`Config.PayAccount` (compte débité), `Config.BuybackPercent`, `Config.MinMarkup`, `Config.MaxMarkup`, `Config.MaxStockOrder`, `Config.MaxExhibitions`, `Config.TestDrive`, `Config.Contract`, `Config.Colours`, `Config.Grades`.

## Limites connues

- Les concessions tiennent dans une colonne JSON : une recherche SQL directe sur le catalogue est peu pratique.
- Les salaires des quatre grades sont à 0.
- L'écriture de la plaque sur le véhicule demande le réglage `6m_plaques_scripts` du moteur, désactivé par défaut.

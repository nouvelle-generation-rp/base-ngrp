# `ngrp_garage` : garages et fourrière

| | |
|---|---|
| **Rôle** | Ranger et sortir les véhicules, partager les clés, gérer la fourrière et les véhicules de service |
| **État** | À revalider en jeu : essayé avant la refonte de l'interface. Le chargement des modèles a été réécrit dans cette copie |
| **Volume** | 9 fichiers, 998 lignes de Lua, 413 lignes d'interface |
| **Origine** | Dérivé d'`esx_garage`. Licence **GPL-3.0**, fichier `LICENSE` inclus |
| **Commandes** | `/garage_admin`, `/garage_creer`, `/garage_sortie`, `/garage_supprimer`, `/garage_vehicule`, `/garage_retirer`, `/garage_liste` (staff), `/fourriere` (forces de l'ordre) |
| **Tables** | `ngrp_garages`, `ngrp_garage_vehicles`, `ngrp_garage_keys`, `ngrp_garage_catalog` |
| **Export serveur** | `towVehicle` |

## Rôle

La ressource gère trois types de garage, tous créés en jeu :

- **`public`** : les véhicules personnels du joueur et ceux dont il a reçu une clé ;
- **`impound`** : la fourrière ;
- **`job`** : les véhicules de service d'un métier, choisis dans un catalogue avec un grade minimum.

## Fonctionnement

1. **Sortie.** Le joueur choisit un véhicule. Le serveur vérifie ses droits, trouve une place libre parmi les sorties du garage (10 au plus) et autorise une création. Le client crée le véhicule. Le serveur contrôle son modèle et sa position, le relie à son propriétaire, remet la clé et rétablit le carburant. Sans confirmation au bout de 40 secondes, l'opération est annulée.
2. **Rangement.** Au volant et près d'un garage, la touche **E** range le véhicule. Carburant, carrosserie et moteur sont enregistrés. Le serveur refuse s'il reste des passagers.
3. **Rappel.** Un véhicule perdu revient contre 500 €, gratuitement s'il est à côté du garage.
4. **Fourrière.** Un agent en service tape `/fourriere` près d'un véhicule, fixe le prix, la durée et le mode de sortie. Le propriétaire paie, ou un agent restitue le véhicule.

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `open` | Tous, ou membres du métier | Liste des véhicules du garage |
| `retrieve`, `spawned` | Propriétaire ou porteur d'une clé | Sortie, puis contrôle du véhicule apparu |
| `service` | Membre du métier, grade suffisant | Véhicule de service, deux sortis au plus par agent |
| `store` | Conducteur | Rangement, à 12 mètres au plus |
| `recall` | Propriétaire | Rappel d'un véhicule perdu |
| `release` | Propriétaire ou agent | Sortie de fourrière, payante ou gratuite |
| `poundInfo`, `pound` | `police`, `gendarmerie`, `pm` | Mise en fourrière : 3 000 € par défaut, 100 000 € au plus, de 1 à 168 heures ou sans limite |
| `rename` | Propriétaire | Nom personnalisé |
| `keys`, `giveKeys`, `revokeKeys` | Propriétaire | Clés partagées avec d'autres personnages |
| `admin` | Staff | Créer, placer les sorties, supprimer, gérer le catalogue de service |

## Communication avec les autres ressources

| Ressource | Lien |
|---|---|
| [`ngrp_mecano`](ngrp_mecano.md) | Appelle l'export `towVehicle(id)` : le véhicule rentre gratuitement au garage de son propriétaire |
| [`ngrp_concession`](ngrp_concession.md) | Lit l'état de fourrière et nettoie les clés à la vente |
| [`ngrp_phone`](ngrp_phone.md) | Lit l'état de fourrière pour l'application Garage |
| [`ngrp_neo`](ngrp_neo.md) | Aucun appel direct. Les trois métiers de `Config.PoliceJobs` sont créés par NEO |
| [`ngrp_ui`](ngrp_ui.md) | Thème de l'interface, avec des couleurs de secours si elle est absente |

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Joueur et personnage | `GetPlayer`, `GetPlayerByCharacterId`, `GetPlayerCoords`, méthodes du joueur |
| Véhicules enregistrés | `LinkVehicle`, lecture et mise à jour de la table `zex_vehicles`, lecture de `zex_characters` |
| Interaction | `AddPoint`, `RemovePoint`, `ShowPrompt`, `HidePrompt`, `Notify` |
| Entités réseau | `AllowCreation`, `DeleteNetworkEntity`, `GetNetworkVehicle`, `GetNetworkVehicles`, `GetVehicleOccupants`, `GetVehicleNetworkId` |
| Facultatif | `zex_inventory` (clé), `zex_fuel` (lire et rétablir le niveau) |

**Point d'attention pour une adaptation.** Cette ressource écrit directement dans `zex_vehicles`, sans passer par une fonction du framework. C'est, avec le panel, le couplage le plus fort aux tables de ZEX.

Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `ngrp_garages` | Nom, type, métier, position et sorties |
| `ngrp_garage_vehicles` | Par plaque : nom choisi, carburant, carrosserie, moteur, fourrière et conditions de sortie |
| `ngrp_garage_keys` | Par plaque : personnages qui ont une clé |
| `ngrp_garage_catalog` | Véhicules de service par garage, avec le grade minimum |

## Réglages principaux

`Config.AccessDistance`, `Config.StoreDistance`, `Config.RecallFee`, `Config.MaxSpawns`, `Config.ServiceOut`, `Config.PoliceJobs`, `Config.PoundCost`, `Config.PoundMaxCost`, `Config.PoundMaxHours`, `Config.Blips`.

## Limites connues

- Les données sont liées à la plaque. Un changement de plaque fait depuis [`ngrp_panel`](ngrp_panel.md) ne met pas à jour les tables `ngrp_garage_*` : clés, état et fourrière de l'ancienne plaque ne suivent pas.
- L'écriture de la plaque sur le véhicule demande le réglage `6m_plaques_scripts` du moteur.

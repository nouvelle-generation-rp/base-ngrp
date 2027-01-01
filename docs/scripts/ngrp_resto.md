# `ngrp_resto` : restaurants

| | |
|---|---|
| **Rôle** | Cuisiner, vendre et gérer un restaurant tenu par des joueurs |
| **État** | À valider en jeu |
| **Volume** | 11 fichiers, 1 302 lignes de Lua, 338 lignes d'interface |
| **Origine** | Repris d'un script d'une base FiveM / ESX antérieure et réécrit pour ZEX |
| **Commandes** | `/restaurant` (employés), `/resto` (staff) |
| **Métiers créés** | `burger`, `pizzeria`, `kebab`, `tacos` : Équipier, Cuisinier, Gérant, Patron |
| **Objets créés** | 10 : plats, boissons et ingrédients |
| **Tables** | `ngrp_resto_points`, `ngrp_resto_recipes`, `ngrp_resto_log` |

## Rôle

Quatre restaurants sont prévus. Chacun a sa carte, ses employés, son stock et sa caisse. Un restaurant n'existe pour les joueurs qu'une fois ses lieux placés par le staff avec `/resto`.

## Fonctionnement

1. **La carte.** Le patron compose ses recettes (30 plats et 30 boissons au plus) ou place une carte de départ. Un plat accepte jusqu'à 10 ingrédients, une boisson jusqu'à 5.
2. **Les ingrédients.** À partir du grade Gérant, un employé les achète au fournisseur : 5 € pour la cuisine, 3 € pour les boissons, payés par l'entreprise. Ils se rangent dans un stock partagé.
3. **La cuisine.** L'employé prépare jusqu'à cinq plats à la fois : 5 secondes pour le premier, 2 de plus pour chaque suivant. Le serveur vérifie et retire les ingrédients.
4. **La vente à un joueur.** L'employé propose une commande à moins de 5 mètres. Le client a 45 secondes pour accepter et paie par la banque. L'employé touche 10 %.
5. **Le client du comptoir.** Un personnage non joueur se présente toutes les 45 secondes et attend 60 secondes. Il paie deux fois le prix des ingrédients, dont 20 % pour l'employé. La vente fonctionne même s'il n'est pas visible.
6. **Le repas.** Un plat rend de 15 à 80 points de faim et une boisson de 20 à 70 points de soif, selon le nombre d'ingrédients.

## Lieux

`cuisine`, `boissons`, `stock`, `caisse`, `fournisseur`, `carte`, `entree`, `passage`, `comptoir`. Les trois derniers servent au trajet du client non joueur.

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `card` | Tous | Carte du restaurant |
| `kitchen`, `cook` | Employé en service | Écran de cuisine, préparation |
| `recipe` | Patron | Créer, modifier, supprimer une recette ou placer la carte de départ |
| `order`, `sell` | Employé en service | Commande proposée à un joueur |
| `serve` | Employé en service | Vente au client du comptoir |
| `storage` | Employé en service | Ouverture du stock partagé |
| `supply`, `buy` | À partir de Gérant | Achat d'ingrédients |
| `announce` | À partir de Gérant | Annonce aux joueurs, une toutes les 300 secondes |
| `menu`, `duty`, `resign` | Employé | Écran de l'entreprise, service, démission |
| `boss` | Patron | Dépôt, retrait, grade, renvoi, embauche |
| `admin` | Staff | Placer ou retirer un lieu |

## Communication avec les autres ressources

Seul [`ngrp_ui`](ngrp_ui.md) est utilisé, pour le thème. Aucun export n'est fourni et aucune autre ressource du projet n'est appelée.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Métier et entreprise | `RegisterJob`, `IsBoss`, comptes de société, méthodes `paySociety`, `receiveFromSociety`, `hire`, `promote`, `fire`, `resign` |
| Objets et stock | `RegisterItem`, `RegisterUsableItem`, `RegisterStash`, méthode `openStash` |
| Faim et soif | `AddStatus` |
| État du joueur | `IsDead`, `IsCuffed`, `SameInstance` |
| Client non joueur | `CreateNetworkPed`, `StartPedRoute` ; réglages `6m_pnj_script` et `6m_pnj_ronde` du moteur |
| Geste du repas | `AddPlayerHealth`, appelée pour son geste : la faim et la soif passent par `AddStatus` |

Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `ngrp_resto_points` | Lieux de chaque restaurant |
| `ngrp_resto_recipes` | Recettes : type, nom, prix, ingrédients |
| `ngrp_resto_log` | Activité, effacée après 30 jours |

## Réglages principaux

`Config.Companies`, `Config.Types` (ingrédients et cartes de départ par cuisine), `Config.Drink`, `Config.Cook`, `Config.Meal`, `Config.Supply`, `Config.Customer`, `Config.Commission`, `Config.Storage`.

## Limites connues

- Un seul client non joueur à la fois par restaurant.
- Les modèles et la hauteur du client non joueur restent à confirmer en jeu.
- La liste des boissons contient des noms de marques réelles. Leur usage est à valider avant toute diffusion.
- Salaires à 0 et prix provisoires.

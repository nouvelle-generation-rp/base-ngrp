# `ngrp_shops` : magasins

| | |
|---|---|
| **Rôle** | Créer et régler des magasins en jeu, sans modifier de fichier |
| **État** | Essayé en jeu |
| **Volume** | 7 fichiers, 374 lignes de Lua, 270 lignes d'interface |
| **Origine** | Repris d'un script d'une base FiveM / ESX antérieure et réécrit pour ZEX |
| **Commande** | `/magasin` (staff) |
| **Table** | `ngrp_shops` |

## Rôle

Le staff crée un magasin à sa position, choisit ses articles et leurs prix, puis décide qui peut y acheter et qui reçoit l'argent des ventes.

## Fonctionnement

1. Le staff tape `/magasin`, donne un nom et ajoute des articles, un par un ou avec une liste toute prête.
2. Le joueur ouvre le comptoir avec **E**, remplit un panier et paie en liquide ou par la banque.
3. Le serveur relit les prix, vérifie la place dans l'inventaire, débite puis remet les articles. L'achat est entier ou annulé : si un article ne peut pas être remis, les autres sont repris et le joueur est remboursé.
4. Si le magasin est lié à une société, la vente est versée sur son compte.

**Limites par défaut :** 60 articles par magasin, 50 exemplaires par article et par achat, 12 métiers autorisés au plus. L'argent et les clés de véhicule ne peuvent pas être vendus.

**Listes toutes prêtes :**

| Liste | Articles |
|---|---|
| Supérette | 13 |
| Pharmacie | 3 |
| Quincaillerie | 5 |
| Électronique | 5 |

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `open` | Joueur au comptoir, avec un métier autorisé si le magasin est réservé | Articles, prix et soldes |
| `buy` | Les mêmes | Achat du panier |
| `admin` | Staff | Créer, enregistrer, déplacer, supprimer un magasin |

## Communication avec les autres ressources

Seul [`ngrp_ui`](ngrp_ui.md) est utilisé, pour le thème. Aucun export n'est fourni.

Le lien avec les entreprises du projet est indirect : le staff peut saisir le nom d'un métier (`mecano`, `tabac`…) comme société d'un magasin. Les ventes passent alors par les comptes du framework.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Objets | `GetItems` ; méthodes `addItem`, `removeItem`, `canCarryItem` ; `zex_inventory` |
| Argent | Méthodes `getAccountMoney`, `removeAccountMoney`, `addAccountMoney` |
| Sociétés | `GetSocietyMoney`, `AddSocietyMoney` |
| Interaction | `AddPoint`, `RemovePoint`, `GetPlayerCoords`, `Notify` |

Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

`ngrp_shops` contient une ligne par magasin. Le nom, la position, les articles, les prix, les métiers et la société sont dans une colonne JSON.

## Réglages principaux

`Config.Presets`, `Config.Forbidden`, `Config.MaxItems`, `Config.MaxQty`, `Config.MaxPrice`, `Config.AccessDistance`, `Config.Blip`.

## Limites connues

- Il n'y a pas de stock : un article en vente est toujours disponible.
- Les listes toutes prêtes utilisent les noms d'objets de ZEX. Sur un autre inventaire, un article inconnu est ignoré à l'affichage.

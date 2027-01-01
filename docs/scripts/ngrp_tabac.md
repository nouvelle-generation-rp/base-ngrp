# `ngrp_tabac` : bar-tabac

| | |
|---|---|
| **Rôle** | Tenir un bar-tabac : vente, stock, grossiste, jeux, braquage et contrebande |
| **État** | À valider en jeu |
| **Volume** | 14 fichiers, 1 752 lignes de Lua, 407 lignes d'interface |
| **Origine** | Repris d'un script d'une base FiveM / ESX antérieure et réécrit pour ZEX |
| **Commandes** | `/tabac` (employés), `/tabacadmin` (staff) |
| **Métier créé** | `tabac` : Vendeur, Responsable, Patron |
| **Objets créés** | 24 |
| **Tables** | 7 tables `ngrp_tabac_*` |

## Rôle

Le commerce est utilisable par tous, avec ou sans employé. Des joueurs peuvent en faire leur métier : ils remplissent les rayons, fixent les prix et vont chercher les commandes.

## Fonctionnement

### La vente (`server/shop.lua`)

25 produits en 7 catégories. L'achat se fait au comptoir ou au bar, en liquide ou par la banque, avec 20 exemplaires et 15 produits différents au plus. Les employés en service à moins de 8 mètres se partagent 10 % de la vente.

Quand un rayon est vide, le produit reste vendu « en dépannage », 1,3 fois plus cher que son prix le plus haut, et ne rapporte rien à l'entreprise. Les cartouches et le briquet en métal sont exclus de ce dépannage, et les jeux gardent leur prix.

### Le stock et le grossiste (`server/stock.lua`)

1. Un responsable passe une commande, payée par l'entreprise. Trois commandes peuvent être en attente.
2. Elle est livrée en réserve après 20 minutes. Un employé peut aussi aller la chercher en véhicule : l'entreprise récupère alors 10 % et l'employé touche une prime de 20 à 150 €.
3. Un employé met les produits en rayon, 60 par produit au plus.

### Les jeux (`server/games.lua`)

- **Tickets à gratter :** trois jeux, à 2, 5 et 10 €. Le gain est tiré par le serveur avant l'affichage. Jusqu'à 50 €, il est payé aussitôt ; au-dessus, il s'encaisse au comptoir.
- **Loto :** quatre numéros sur vingt, un tirage chaque jour à 21 h (heure du serveur). La cagnotte part de 2 000 € et augmente de 2 € par grille.

Les gains non encaissés et les grilles sont conservés en base.

### Le braquage et la contrebande (`server/crime.lua`)

- **Braquage :** 45 secondes près du comptoir, avec une arme vérifiée par le serveur. Butin de 400 à 900 €, une fois toutes les 20 minutes, puis comptoir fermé cinq minutes. Une alerte part vers NEO. Un employé du tabac ne peut pas braquer.
- **Contrebande :** des paquets à 5 €, 60 par arrivage, 20 par joueur. Les forces de l'ordre en service déposent leurs saisies contre 4 € par paquet, versés à leur service.

### La consommation (`server/smoke.lua`)

Fumer (un briquet est nécessaire), vapoter, rouler, ouvrir une cartouche, boire au bar.

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `shop`, `buy` | Tous, au comptoir ou au bar | Produits et achat |
| `cash`, `loto` | Tous | Encaisser un gain, valider une grille |
| `rob` | Joueur armé, sauf employé | Braquage |
| `smuggler`, `smuggle` | Tous | Achat de contrebande |
| `seize` | Forces de l'ordre en service | Dépôt d'une saisie |
| `order`, `price`, `withdraw` | À partir de Responsable | Commander, fixer un prix entre le minimum et le maximum, sortir du stock |
| `pickup`, `load`, `reserve`, `unload`, `deposit`, `restock` | Employé en service | Commande, réserve et rayon |
| `announce` | À partir de Responsable | Annonce aux joueurs |
| `menu`, `duty`, `resign` | Employé | Écran de l'entreprise, service, démission |
| `boss` | Patron | Dépôt, retrait, grade, renvoi, embauche |
| `admin` | Staff | Placer ou retirer un lieu, remplir le stock |

## Communication avec les autres ressources

| Ressource | Lien |
|---|---|
| [`ngrp_neo`](ngrp_neo.md) | Export `addCall` lors d'un braquage. Les métiers `police`, `gendarmerie` et `pm`, créés par NEO, servent aux saisies et au nombre d'agents exigé |
| [`ngrp_ui`](ngrp_ui.md) | Thème de l'interface |

Aucun export n'est fourni.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Métier et entreprise | `RegisterJob`, `IsBoss`, `GetOnDuty`, comptes de société, méthodes `paySociety`, `receiveFromSociety`, `hire`, `promote`, `fire`, `resign` |
| Objets | `RegisterItem`, `RegisterUsableItem`, méthode `setItemData` (nombre d'utilisations restantes), export `Close` de `zex_inventory` |
| État du joueur | `IsDead`, `IsCuffed`, `SameInstance`, `SameInstanceAsVehicle`, `AddStatus` |
| Véhicule de livraison | `GetNetworkVehicle`, `GetNetworkVehicles` |
| Personnages | `CreateNetworkPed`, réglage `6m_pnj_script` du moteur |
| Geste | `AddPlayerHealth` (boire), réglage `6m_animations` (fumer) |
| Objets attendus | `coffee` et `beer`, fournis par `zex_inventory` |

Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `ngrp_tabac_points` | Lieux et personnages |
| `ngrp_tabac_stock` | Rayon, réserve et prix par produit |
| `ngrp_tabac_orders` | Commandes au grossiste |
| `ngrp_tabac_wins` | Gains à encaisser |
| `ngrp_tabac_loto` | Grilles validées |
| `ngrp_tabac_data` | Cagnotte et dates de tirage |
| `ngrp_tabac_log` | Activité, effacée après 30 jours |

## Réglages principaux

`Config.Products`, `Config.Categories`, `Config.Shop`, `Config.Stock`, `Config.Orders`, `Config.Delivery`, `Config.Scratch`, `Config.Loto`, `Config.Robbery`, `Config.Smuggling`, `Config.Smoke`.

## Limites connues

- `Config.Robbery.police` est à 0 : un braquage est possible sans aucun agent en service.
- Une seule entreprise et un seul stock : plusieurs comptoirs peuvent être placés, mais ils partagent le même rayon.
- Les produits portent des noms de marques réelles. Leur usage est à valider avant toute diffusion.
- Salaires à 0 et prix provisoires.

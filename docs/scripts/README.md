# Documentation des douze ressources

Chaque ressource développée pour Nouvelle Génération RP a sa propre fiche. Toutes suivent le même plan : rôle, fonctionnement, actions du serveur, liens avec les autres ressources, éléments requis de ZEX, données, réglages et limites connues.

> Le projet est en cours de développement. Aucune ouverture publique immédiate n'est prévue.

| Fiche | Rôle |
|---|---|
| [`ngrp_concession`](ngrp_concession.md) | Concessions : exposition, essai, vente, stock, rachat, contrats entre joueurs |
| [`ngrp_garage`](ngrp_garage.md) | Garages, clés partagées, catalogue de service et fourrière |
| [`ngrp_interim`](ngrp_interim.md) | Petits boulots sans contrat |
| [`ngrp_mecano`](ngrp_mecano.md) | Usure, réparations, préparation moteur et gestion d'un atelier |
| [`ngrp_neo`](ngrp_neo.md) | Tablette des services et appels d'urgence |
| [`ngrp_panel`](ngrp_panel.md) | Administration et modération |
| [`ngrp_phone`](ngrp_phone.md) | Téléphone |
| [`ngrp_resto`](ngrp_resto.md) | Restaurants |
| [`ngrp_secours`](ngrp_secours.md) | Joueurs à terre, soins du SAMU et matériel des pompiers |
| [`ngrp_shops`](ngrp_shops.md) | Magasins |
| [`ngrp_tabac`](ngrp_tabac.md) | Bar-tabac |
| [`ngrp_ui`](ngrp_ui.md) | Thème graphique commun |

## Ce qui est à nous, ce qui vient de ZEX

| | Où le trouver |
|---|---|
| **Développé pour Nouvelle Génération RP** | Tout le contenu de `resources/[ngrp]` |
| **Fourni par ZEX et requis pour exécuter le code** | Rien n'est copié dans ce dépôt. Les 53 fonctions du framework et les 24 fonctions du moteur sont décrites une par une dans [`DEPENDANCES.md`](../DEPENDANCES.md) |

Dans le code, un appel qui commence par `ZEX.` ou `ZexM.` sort toujours de nos ressources. Tout le reste est à nous, aux fonctions natives du jeu et aux appels SQL près.

## Liens entre les ressources

```mermaid
flowchart LR
    secours["ngrp_secours"] -->|appels, métiers| neo["ngrp_neo"]
    tabac["ngrp_tabac"] -->|alerte de braquage| neo
    phone["ngrp_phone"] -->|appels, amendes, page intégrée| neo
    neo -->|numéro de l'appelant| phone
    phone -->|état de fourrière| garage["ngrp_garage"]
    concession["ngrp_concession"] -->|fourrière, clés| garage
    mecano["ngrp_mecano"] -->|remorquage| garage
```

`ngrp_interim`, `ngrp_panel`, `ngrp_resto` et `ngrp_shops` ne communiquent avec aucune autre ressource du projet, thème graphique mis à part. Neuf interfaces chargent le thème de [`ngrp_ui`](ngrp_ui.md).

| De | Vers | Moyen utilisé | Sans la ressource visée |
|---|---|---|---|
| `ngrp_secours` | `ngrp_neo` | Export `addCall` ; métiers `ambulance` et `pompier` | Pas d'appel transmis, aucun secouriste en service |
| `ngrp_tabac` | `ngrp_neo` | Export `addCall` | Braquage sans alerte |
| `ngrp_phone` | `ngrp_neo` | Événements client `ngrp_neo:emergency` et `ngrp_neo:fines`, page intégrée, lecture de quatre tables `neo_*` | Numéros d'urgence refusés, application NEO masquée, fiches incomplètes |
| `ngrp_neo` | `ngrp_phone` | Lecture de `ngrp_phone_numbers` | L'appel arrive sans numéro |
| `ngrp_phone` | `ngrp_garage` | Lecture de l'état enregistré par le garage | L'état de fourrière n'est pas affiché |
| `ngrp_concession` | `ngrp_garage` | Lecture de l'état de fourrière, suppression de l'état et des clés partagées | Vente et rachat restent possibles |
| `ngrp_mecano` | `ngrp_garage` | Export du garage, cité dans les deux fiches | Remorquage refusé |

Tous ces liens sont encadrés par `pcall` ou par un test d'état de la ressource.

## Mécanismes communs

### Une seule porte d'entrée côté serveur

Huit ressources (`concession`, `garage`, `interim`, `mecano`, `resto`, `secours`, `shops`, `tabac`) déclarent un unique callback `ngrp_<nom>:api`. Le client envoie le nom d'une action et ses paramètres. Avant d'exécuter l'action, le serveur vérifie que :

1. la ressource a fini de démarrer et ses tables sont prêtes ;
2. le joueur est chargé ;
3. les paramètres sont une table ;
4. aucune autre action du même joueur n'est en cours.

L'action est exécutée dans un `pcall` : une erreur est écrite dans la console et le joueur reçoit un message. La réponse a toujours la même forme, `{ ok, msg, err, ui }`.

`ngrp_neo`, `ngrp_phone` et `ngrp_panel` utilisent une paire d'événements `call` / `answer`. Le joueur y est limité à 20 appels par seconde (`debit = 20`).

### Les points d'interaction

Les lieux sont placés en jeu par le staff et conservés en base. Au chargement, le client signale qu'il est prêt (`ngrp_<nom>:ready`), le serveur lui envoie la liste des lieux et le client crée les points avec `ZEX.AddPoint`. Le serveur recontrôle la distance à chaque action.

### Les entreprises

`ngrp_mecano`, `ngrp_resto` et `ngrp_tabac` partagent le même modèle : service, annonces, démission, embauche avec accord du joueur, changement de grade, renvoi, dépôt et retrait par le patron, journal de 30 jours. Les grades sont écrits en base au premier démarrage ; ensuite, la base fait foi.

### Le staff

Chaque ressource, sauf `ngrp_panel`, `ngrp_neo` et `ngrp_phone`, a une commande d'administration. Elle est réservée aux groupes de `Config.AdminGroups` (`owner`, `superadmin`, `admin`) ou à l'autorisation `command` du serveur.

## Légende des états

- **Essayé** : essais internes en jeu effectués.
- **À valider** : code écrit et contrôlé hors jeu, jamais confirmé en jeu dans sa version actuelle.

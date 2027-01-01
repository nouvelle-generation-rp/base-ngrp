<p align="center">
  <img src="docs/logo-ngrp.png" alt="Nouvelle Génération RP" width="420">
</p>

# Nouvelle Génération RP

Ressources développées pour un projet de serveur roleplay francophone sur GTA VI.

> **Projet en cours de développement : aucune ouverture publique immédiate n'est prévue.**
> Nouvelle Génération RP n'est pas un serveur opérationnel et n'est pas prêt à accueillir des joueurs.
> Une partie importante des ressources présentées ici n'a pas encore été validée en jeu.
>
> Ce dépôt est exclusivement destiné à l'équipe **SIXEM**, à des fins d'analyse technique, d'audit et de compréhension globale du travail réalisé.

**État du document :** 1er janvier 2027. Son contenu provient de la lecture du code, des manifestes et des fichiers de configuration du dépôt.

## Sommaire

1. [Présentation](#1-présentation)
2. [Périmètre du dépôt](#2-périmètre-du-dépôt)
3. [État d'avancement](#3-état-davancement)
4. [Technologies](#4-technologies)
5. [Organisation des dossiers](#5-organisation-des-dossiers)
6. [Architecture générale](#6-architecture-générale)
7. [Inventaire des ressources](#7-inventaire-des-ressources)
8. [Dépendances techniques](#8-dépendances-techniques)
9. [Base de données](#9-base-de-données)
10. [Configuration](#10-configuration)
11. [Éléments en développement](#11-éléments-en-développement)
12. [Points techniques nécessitant une attention particulière](#12-points-techniques-nécessitant-une-attention-particulière)
13. [Exécuter ou adapter le code](#13-exécuter-ou-adapter-le-code)
14. [Origine du code, licences et confidentialité](#14-origine-du-code-licences-et-confidentialité)

---

## 1. Présentation

Nouvelle Génération RP est un projet de serveur roleplay en français, dont le cadre de jeu s'inspire de la France : services d'urgence et forces de l'ordre avec leurs grades et leurs numéros, barème d'amendes, permis à points, prix en euros.

Le dépôt regroupe les douze ressources du projet, préfixées `ngrp_`. Elles couvrent l'administration, la tablette des services, le téléphone, les secours, les commerces, les métiers et les petits boulots, avec une identité visuelle commune.

## 2. Périmètre du dépôt

| | Contenu |
|---|---|
| **Inclus** | Les douze ressources `ngrp_*` : code serveur, code client, interfaces et configuration |
| **Non inclus** | Le framework ZEX, les ressources publiées par ZexM et les scripts d'autres auteurs |
| **Non inclus** | Les fichiers de configuration du serveur, clés, mots de passe, journaux et données des joueurs |

### Ce qui est à nous, ce qui vient de ZEX

Les ressources fonctionnent avec le framework ZEX et le moteur ZexM. Elles appellent leurs fonctions, mais aucun de leurs fichiers n'est dans ce dépôt.

| | Notre travail | Requis, non fourni |
|---|---|---|
| **Contenu** | Tout ce qui se trouve dans `resources/[ngrp]` : règles, interfaces, tables, réglages | `zexframework`, `zex_sql`, `zex_inventory`, moteur ZexM et quelques modules facultatifs |
| **Dans le code** | Tout, sauf les appels ci-contre et les fonctions natives du jeu | Les appels `ZEX.*`, `ZexM.*`, `MySQL.*`, `exports.*` et les méthodes de l'objet joueur |
| **Documentation** | Une fiche par ressource : [`docs/scripts/`](docs/scripts/README.md) | Les 77 fonctions, leur origine et leur utilité : [`docs/DEPENDANCES.md`](docs/DEPENDANCES.md) |

Les fichiers `zex_compat.lua`, `zex_override.lua`, `zex_extra.lua`, `zex_jail.lua` et `zex.js` de `ngrp_panel` font partie du projet : ils relient le panel au framework.

## 3. État d'avancement

| Domaine | Situation |
|---|---|
| Administration, téléphone, points de vente, magasins | Essais internes en jeu effectués |
| Garages | Essais internes effectués avant la refonte de l'interface, à refaire |
| Tablette des services, secours, atelier, restaurants, bar-tabac, petits boulots | Développés, **jamais validés en jeu** dans leur version actuelle |
| Économie et équilibrage | Valeurs provisoires : les salaires de tous les métiers sont à 0 |
| Ouverture au public | **Aucune ouverture immédiate n'est prévue** |

La version du dépôt diffère légèrement de la version de travail. Les éléments qui provenaient des ressources de ZEX ou de ZexM en ont été retirés : positions de lieux, liste de météos, fichiers de police, fonctions de l'appareil photo. Le chargement des modèles de `ngrp_concession` et `ngrp_garage` a été réécrit. Ces modifications ont été contrôlées hors jeu uniquement.

## 4. Technologies

| Élément | Utilisation |
|---|---|
| **Lua 5.4** | Code serveur et client (`lua54 'yes'`, `game 'gta6'`) |
| **HTML / CSS / JavaScript** | Interfaces, sans framework front-end ni étape de compilation |
| **SQL (MariaDB / MySQL)** | Données persistantes |
| **Manifestes `fxmanifest.lua`** | Format `cerulean`, proche de l'écosystème FiveM |
| **API du framework ZEX et du moteur ZexM** | Joueurs, argent, métiers, objets, entités réseau (non inclus) |

**Volume du dépôt :** 165 fichiers dans les ressources, environ 18 400 lignes de Lua et 7 400 lignes d'interface.

## 5. Organisation des dossiers

```text
.
├── README.md
├── .gitignore
├── docs/
│   ├── DEPENDANCES.md          Les 77 fonctions externes : origine, utilité, usage
│   ├── scripts/                Une fiche détaillée par ressource
│   ├── logo-ngrp.png           Logo du projet
│   └── logo-serveur.png        Icône du projet
└── resources/
    └── [ngrp]/
        ├── ngrp_concession/    Points de vente, stock et contrats
        ├── ngrp_garage/        Garages, clés et fourrière
        ├── ngrp_interim/       Petits boulots
        ├── ngrp_mecano/        Métier d'atelier
        ├── ngrp_neo/           Tablette des services et appels d'urgence
        ├── ngrp_panel/         Administration du serveur
        ├── ngrp_phone/         Téléphone
        ├── ngrp_resto/         Restaurants
        ├── ngrp_secours/       Secours et gestion des joueurs à terre
        ├── ngrp_shops/         Magasins
        ├── ngrp_tabac/         Bar-tabac
        └── ngrp_ui/            Thème graphique commun
```

Structure type d'une ressource :

```text
ngrp_xxx/
├── fxmanifest.lua              Déclaration, dépendances, ordre de chargement
├── config.lua                  Réglages : prix, grades, durées, distances, touches
├── server/                     Règles, vérifications et accès à la base
├── client/                     Interactions, touches et liaison avec l'interface
└── web/                        Interface : page, style et script
```

`ngrp_panel` suit la même logique avec un découpage plus fin : 26 fichiers serveur, 14 fichiers client et une page JavaScript par écran. `ngrp_ui` ne contient qu'une feuille de style et son manifeste.

## 6. Architecture générale

```mermaid
flowchart LR
    subgraph NGRP["Dépôt Nouvelle Génération RP"]
        P["Interface web"] -->|action| C["Client Lua"]
        C -->|demande| S["Serveur Lua"]
        S -->|réponse, état| C
        C --> P
    end
    S --> Z["API du framework<br>(non incluse)"]
    S --> Q["Accès SQL<br>(non inclus)"]
    Q --> D[("MariaDB")]
```

Principes suivis dans le code :

- **Le serveur fait autorité.** Prix, distances, métier, grade, durée d'une action et droits sont contrôlés côté serveur. L'interface transmet une demande, pas un montant à appliquer.
- **Un point d'entrée par ressource.** Huit ressources exposent un callback serveur unique `ngrp_<nom>:api`, qui reçoit le nom de l'action et ses paramètres. `ngrp_neo`, `ngrp_phone` et `ngrp_panel` utilisent leurs propres événements `call` / `answer`. Le panel centralise 110 actions dans `server/rpc.lua`, qui vérifie droits, service, cible et hiérarchie.
- **Lieux configurés en jeu.** Les positions sont enregistrées par le staff avec des commandes et conservées en base.
- **Tables créées au démarrage.** Chaque ressource crée ses tables si elles n'existent pas.
- **Dépendances facultatives protégées.** Les appels aux autres modules sont encadrés : leur absence désactive la fonction concernée sans arrêter la ressource.
- **Consommation limitée.** Les points d'interaction et les menus passent par les services du framework plutôt que par des boucles permanentes.

## 7. Inventaire des ressources

**Légende :** *Essayé* = essais internes en jeu effectués. *À valider* = code écrit et contrôlé hors jeu, jamais confirmé en jeu dans sa version actuelle.

Chaque nom renvoie à une fiche qui détaille le rôle, le fonctionnement, les actions du serveur, les liens avec les autres ressources, les éléments requis de ZEX et les limites connues.

| Ressource | Rôle | Lignes (Lua / web) | État |
|---|---|---|---|
| [`ngrp_panel`](docs/scripts/ngrp_panel.md) | Administration et modération | 8 303 / 3 680 | Essayé ; prison et lieux de téléportation à valider |
| [`ngrp_tabac`](docs/scripts/ngrp_tabac.md) | Bar-tabac | 1 752 / 407 | À valider |
| [`ngrp_neo`](docs/scripts/ngrp_neo.md) | Tablette des services et appels d'urgence | 1 400 / 607 | À valider (refonte récente) |
| [`ngrp_resto`](docs/scripts/ngrp_resto.md) | Restaurants | 1 302 / 338 | À valider |
| [`ngrp_concession`](docs/scripts/ngrp_concession.md) | Points de vente et contrats | 1 141 / 360 | Essayé |
| [`ngrp_mecano`](docs/scripts/ngrp_mecano.md) | Métier d'atelier | 1 131 / 271 | À valider |
| [`ngrp_garage`](docs/scripts/ngrp_garage.md) | Garages, clés et fourrière | 998 / 413 | À revalider après refonte |
| [`ngrp_secours`](docs/scripts/ngrp_secours.md) | Soins, réanimation, intervention | 897 / 202 | À valider |
| [`ngrp_interim`](docs/scripts/ngrp_interim.md) | Petits boulots | 617 / 246 | À valider |
| [`ngrp_phone`](docs/scripts/ngrp_phone.md) | Téléphone | 459 / 545 | Essayé ; photo et galerie non fournies |
| [`ngrp_shops`](docs/scripts/ngrp_shops.md) | Magasins | 374 / 270 | Essayé |
| [`ngrp_ui`](docs/scripts/ngrp_ui.md) | Thème graphique commun | 5 / 17 | En place |

### `ngrp_panel` : administration

Panel du staff, relié au framework par une couche de compatibilité (`zex_compat.lua`, côté serveur et côté client).

- Joueurs : liste, fiche, recherche hors ligne, téléportation, observation, soins, gel, argent, métier, identité, notes et étiquettes.
- Modération : avertissements, expulsions, bannissements, prison, historique des sanctions.
- Signalements des joueurs et discussion du staff.
- Équipe : grades créés en jeu, hiérarchie, 91 permissions réglables, temps de service.
- Serveur : annonces, météo, heure, ressources, console, comptes des sociétés.
- Journalisation en base avec conservation de 30 jours, et envoi facultatif vers Discord (aucun webhook configuré).

Commandes principales : `/admin` ou **F6** (panel), `/am`, `/report`, `/peine`, `/staff`, `/sc`, `/warn`, `/jail`, `/unjail`, `/spectate`, `/back`, `/annonce`, `/prison_cellule`, `/prison_sortie`, `/prison_vider`.

### `ngrp_neo` : tablette des services

Outil commun à la police nationale, la gendarmerie, la police municipale, le SAMU et les sapeurs-pompiers. La ressource crée ces cinq métiers et leurs grades. Les droits diffèrent selon le service : la police municipale n'a par exemple accès ni aux antécédents ni aux délits.

- Appels d'urgence (`/15`, `/17`, `/18`, `/112`, `/114`) et alertes, orientés vers les services concernés.
- Fiches des personnes, antécédents, personnes recherchées, immatriculations et assurances.
- Permis à points : retrait, restitution, invalidation, interdiction.
- Verbalisation selon un barème français (montants minoré, forfaitaire et majoré), avec paiement et échéances.
- Messagerie interne et demandes de renfort.

Commandes : `/neo` ou **O**, `/permis`, `/amendes`, `/assurer`.

### `ngrp_phone` : téléphone

Dix applications : téléphone, messages, contacts, banque, garage, permis, notes, horloge, réglages et NEO (réservée aux services). Les appels vocaux utilisent un canal fermé, ouvert par le serveur dans le module de voix du framework. L'interface prévoit aussi les applications Photo et Galerie. Leur partie jeu provenait d'un module de ZexM : elle n'est pas fournie et les deux applications sont masquées.

Accès : **flèche du haut** ou `/telephone`.

### `ngrp_secours` : secours

Gère l'écran et le délai d'un joueur à terre. Le réveil autonome dépend de la présence d'un secouriste en service (300 secondes, ou 20 secondes sans secouriste). Le joueur peut déclencher un appel dans NEO.

- Bilan du patient, pansement, trousse de soins, perfusion, défibrillateur, adrénaline, admission à l'hôpital. Les médicaments sont réservés à certains grades du SAMU.
- Matériel des pompiers : extinction, désincarcération, mise en sécurité.
- Hôpitaux et armoires de matériel placés en jeu.

Commandes : `/soigner`, `/secours` (staff), `/incendie` (staff).

### `ngrp_garage` : garages

Garages publics ou de métier créés en jeu, rangement et restitution des biens enregistrés, partage des clés, rappel payant et fourrière gérée par les forces de l'ordre. Dérivé d'`esx_garage`, distribué sous **GPL-3.0** (fichier `LICENSE` inclus).

Commandes : `/garage_admin` et commandes `/garage_*` (staff), `/fourriere`.

### `ngrp_concession` : points de vente

Points de vente gérés depuis un écran d'administration, en mode automatique ou en mode société avec stock, prix fixés par le patron et caisse. Comprend un essai limité dans le temps, le rachat, des présentations en exposition et un contrat de vente entre joueurs.

Commandes : `/concession` (staff), `/expo`.

### `ngrp_mecano` : atelier

Métier d'atelier avec usure de quatre composants calculée côté serveur, diagnostic, réparations à partir de pièces, préparation en trois niveaux payée par le propriétaire, factures acceptées par le client, comptoir de pièces et gestion de l'entreprise par le patron. Une seconde entreprise s'ajoute par une ligne de configuration.

Commandes : `/mecano`, `/atelier` (staff).

### `ngrp_shops` : magasins

Magasins créés en jeu, avec panier, paiement en liquide ou par banque, métiers autorisés et versement des ventes à une société. Quatre listes de départ : supérette, pharmacie, quincaillerie, électronique.

Commande : `/magasin` (staff).

### `ngrp_resto` : restaurants

Quatre métiers de restauration : burger, pizzeria, kebab, tacos. Le patron compose ses recettes, les employés achètent les ingrédients, cuisinent et vendent aux joueurs ou à un client non joueur au comptoir. Chaque préparation garde le nom de sa recette et agit sur la faim ou la soif.

Commandes : `/restaurant`, `/resto` (staff).

### `ngrp_tabac` : bar-tabac

Comptoir et bar, réserve et mise en rayon, commandes au grossiste avec délai de livraison, 25 produits, jeux à gratter et loto quotidien tirés côté serveur, gains à encaisser, braquage signalé dans NEO, contrebande et dépôt des saisies.

Commandes : `/tabac`, `/tabacadmin` (staff).

### `ngrp_interim` : petits boulots

Quatre modèles de missions : manutention, entretien, jardinage, service d'étage. Chaque étape est contrôlée par le serveur (lieu et durée minimale). Une expérience par chantier augmente la paie.

Commandes : `/interim` (staff), `/interim_stop`.

### `ngrp_ui` : thème commun

Feuille de style `theme.css` (couleurs, dégradés, polices), chargée par neuf interfaces du projet. `ngrp_neo` et `ngrp_secours` utilisent volontairement un style plus sobre. La police prévue, Barlow Condensed (licence SIL OFL), n'est pas fournie : une police système la remplace.

## 8. Dépendances techniques

### 8.1 Dépendances externes

Aucune de ces dépendances n'est incluse dans le dépôt. Le rôle de chaque fonction appelée, son origine, les ressources qui l'utilisent et l'effet de son absence figurent dans [`docs/DEPENDANCES.md`](docs/DEPENDANCES.md).

| Dépendance | Caractère | Utilisation |
|---|---|---|
| `zexframework` (testé avec la version 0.10.0) | Obligatoire, sauf `ngrp_ui` | Joueurs, personnages, argent, métiers, sociétés, objets, points d'interaction |
| `zex_sql` | Obligatoire, sauf `ngrp_ui` | Accès à la base, avec les mêmes appels qu'`oxmysql` |
| `zex_inventory` | Déclarée par `ngrp_mecano`, `ngrp_resto`, `ngrp_secours`, `ngrp_shops`, `ngrp_tabac` | Objets courants, inventaire, images des articles |
| `zex_inventory` (clés) | Facultative pour `ngrp_garage` et `ngrp_concession` | Remise d'une clé |
| `zex_fuel` | Facultative | Niveau de carburant |
| `zex_proximity` | Facultative | Voix des appels téléphoniques |
| `zex_target` | Facultative | Actions rapides du panel |
| `streetmap` | Facultative | Nom de la rue dans un appel d'urgence |

**Adhérence au framework.** Le code utilise 53 fonctions `ZEX.*` et 24 fonctions `ZexM.*`. Cette surface est l'élément déterminant pour estimer un portage.

### 8.2 Liens entre les ressources du projet

| Ressource | S'appuie sur | Nature du lien |
|---|---|---|
| `ngrp_secours` | `ngrp_neo` | Métiers du SAMU et des pompiers, création d'appels |
| `ngrp_tabac` | `ngrp_neo` | Alerte de braquage |
| `ngrp_phone` | `ngrp_neo` | Tablette intégrée comme application, appels d'urgence, paiement des amendes, lecture des points de permis et des assurances |
| `ngrp_neo` | `ngrp_phone` | Lecture du numéro de téléphone de l'appelant |
| `ngrp_phone` | `ngrp_garage` | Lecture de l'état de fourrière |
| `ngrp_concession` | `ngrp_garage` | Lecture de l'état de fourrière, retrait des clés partagées lors d'une vente |
| `ngrp_mecano` | `ngrp_garage` | Retour d'un bien au garage de son propriétaire |
| Neuf interfaces | `ngrp_ui` | Thème graphique |

Ces liens sont facultatifs dans le code : si la ressource visée est absente, seule la fonction concernée est indisponible. `ngrp_interim`, `ngrp_panel`, `ngrp_resto` et `ngrp_shops` n'utilisent que le thème commun.

### 8.3 Exports fournis

| Ressource | Exports |
|---|---|
| `ngrp_neo` | `addCall`, `checkPlayerBan` |
| `ngrp_garage` | Un export, utilisé par `ngrp_mecano` pour le retour au garage |
| `ngrp_phone` | `open`, `close`, `isOpen` |
| `ngrp_panel` | `CanAccessPanel`, `GetEffectiveGroup`, `GetStaffToolStates`, `HasPermission`, `IsJailed`, `IsOnDuty`, `IsOwnerLicense`, `IsPanelOpen`, `IsSpectating`, `IsStaff`, `OpenPanel`, `ToggleNoclip` |

`ngrp_neo` accepte aussi les alertes d'un script de détection par l'événement `ngrp_neo:report`. Le dépôt ne fournit pas ce script : sans lui, les appels viennent des joueurs, des demandes de renfort, des secours et du bar-tabac.

## 9. Base de données

- **Aucune importation SQL n'est nécessaire.** Les tables sont créées au démarrage par `CREATE TABLE IF NOT EXISTS`.
- Les ressources du projet définissent 52 tables.
- `ngrp_panel` crée aussi deux vues en lecture seule sur les tables du framework. Elles portent des noms de tables d'ESX et entreraient en conflit avec une base ESX existante.
- Cinq ressources (`ngrp_garage`, `ngrp_mecano`, `ngrp_neo`, `ngrp_panel`, `ngrp_phone`) lisent des tables du framework, et trois d'entre elles (`ngrp_garage`, `ngrp_neo`, `ngrp_panel`) en modifient. Le détail est dans [`docs/DEPENDANCES.md`](docs/DEPENDANCES.md#8-les-tables-du-framework).

| Ressource | Tables | Contenu |
|---|---|---|
| `ngrp_panel` | 17 (`aa_admin_*`) | Registre des joueurs, sanctions, signalements, prison, grades et permissions du staff, journaux |
| `ngrp_neo` | 8 (`neo_*`) | Antécédents, personnes recherchées, amendes, permis, messagerie, assurances |
| `ngrp_tabac` | 7 (`ngrp_tabac_*`) | Lieux, stock, commandes, gains, loto, données générales, journal |
| `ngrp_garage` | 4 (`ngrp_garage*`) | Garages, état des biens rangés, clés, catalogue de service |
| `ngrp_phone` | 4 (`ngrp_phone_*`) | Numéros, contacts, messages, appels |
| `ngrp_mecano` | 3 (`ngrp_mecano_*`) | Lieux, usure, journal |
| `ngrp_resto` | 3 (`ngrp_resto_*`) | Lieux, recettes, journal |
| `ngrp_concession` | 2 (`ngrp_dealers`, `ngrp_dealer_log`) | Points de vente, journal de caisse |
| `ngrp_interim` | 2 (`ngrp_interim`, `ngrp_interim_xp`) | Chantiers, expérience |
| `ngrp_secours` | 1 (`ngrp_secours`) | Hôpitaux et armoires |
| `ngrp_shops` | 1 (`ngrp_shops`) | Magasins et articles |

Un seul fichier SQL est présent : `ngrp_panel/sql/install.sql`. Il permet de créer manuellement les tables du panel et reste facultatif, `server/db.lua` s'en chargeant au démarrage.

Les magasins, points de vente et chantiers sont stockés sous forme de JSON dans une colonne unique, ce qui simplifie leur évolution mais limite les requêtes directes.

## 10. Configuration

Chaque ressource se règle dans son fichier `config.lua`. `ngrp_panel/server/config_server.lua`, lu uniquement par le serveur, reçoit les propriétaires et les webhooks Discord ; il est livré vide.

**Réglages volontairement vides dans le dépôt, à renseigner avant utilisation :**

| Réglage | Fichier | Sans valeur |
|---|---|---|
| `Config.BankPoints`, `Config.InsurancePoints` | `ngrp_neo/config.lua` | Seules les commandes `/amendes` et `/assurer` sont disponibles |
| `Config.Places` | `ngrp_panel/config.lua` | Les lieux s'ajoutent en jeu depuis le panel |
| `Config.Weathers` | `ngrp_panel/server/zex_override.lua` | Le changement de météo du panel est indisponible |

**Fonctions du moteur ZexM demandées par le code :**

| Réglage du moteur | Utilisation |
|---|---|
| `6m_animations` | Gestes de la tablette, de l'atelier, du bar-tabac et des petits boulots |
| `6m_itineraires` | Point GPS de la tablette, des petits boulots et du panel |
| `6m_feu_script` | Exercice d'incendie et extinction de `ngrp_secours` |
| `6m_pnj_script`, `6m_pnj_ronde` | Clients et vendeurs non joueurs de `ngrp_resto` et `ngrp_tabac` |
| `6m_voix` | Voix des appels téléphoniques |

La liste complète est dans [`docs/DEPENDANCES.md`](docs/DEPENDANCES.md#9-les-réglages-nécessaires).

## 11. Éléments en développement

- **Validation en jeu** des ressources marquées « À valider », dont les scénarios à plusieurs joueurs.
- **Photo et galerie du téléphone** : l'interface est prête, une partie jeu propre au projet reste à écrire.
- **Équilibrage économique** : salaires, prix, récompenses.
- **Argent sale** : aucun compte dédié n'existe. Les gains du braquage et de la contrebande du bar-tabac sont versés en liquide. Ce choix conditionne les futures activités illégales.
- **Placement des lieux** : hôpitaux, ateliers, restaurants, bar-tabac, chantiers et prison se configurent en jeu.

## 12. Points techniques nécessitant une attention particulière

### 12.1 Portabilité

- Les ressources ne démarrent pas sans le framework ZEX ou une couche équivalente. Les fonctions à fournir, et un ordre d'adaptation conseillé, sont dans [`docs/DEPENDANCES.md`](docs/DEPENDANCES.md#12-adapter-le-code-à-un-autre-framework).
- `ngrp_secours` demande que le framework lui confie la gestion des joueurs à terre (`Death = 'ngrp_secours'` dans `Config.Resources` de ZEX).
- `ngrp_shops` et `ngrp_tabac` affichent les images d'articles depuis `zex_inventory`. Sans elles, les articles s'affichent sans image.
- Les noms de gestes et de modèles de personnages n'ont pas tous été confirmés en jeu. Les appels concernés sont protégés et n'interrompent pas l'action.

### 12.2 Héritage technique de `ngrp_panel`

- Le code conserve des noms issus d'ESX (`aa_admin`, événements `esx:*`) derrière sa couche de compatibilité. Un nettoyage réduirait la dette technique.
- Des intégrations facultatives ne sont pas fournies : `screenshot-basic` (capture d'écran) et `illenium-appearance`. Les actions correspondantes renvoient une erreur « ressource manquante ».
- La coupure générale d'électricité et l'ouverture directe d'un inventaire sont désactivées.
- `Config.ItemImagePath` et plusieurs réglages de `Config.Wipe` visent encore des ressources absentes (`ox_inventory`, `lb-phone`).

### 12.3 Sécurité

- Les alertes reçues par `ngrp_neo:report` proviennent du client : leur position et leur description ne sont pas vérifiées. Le serveur limite l'envoi à une alerte par seconde et par joueur, et regroupe les doublons.
- Les contrôles du serveur n'ont pas fait l'objet d'un audit externe ni d'essais en charge.

### 12.4 Données personnelles

`ngrp_panel` enregistre les identifiants de connexion, des jetons matériels, le temps de jeu et les sanctions. La conservation des journaux est limitée à 30 jours, mais aucune durée n'est définie pour le registre des joueurs. Une politique de conservation devra être établie.

### 12.5 Maintenance

- Le dépôt ne contient ni test automatisé ni intégration continue.
- Plusieurs produits de `ngrp_resto` et `ngrp_tabac` portent des noms de marques réelles. Ils devront être revus avant toute diffusion publique.

## 13. Exécuter ou adapter le code

Ce dépôt est destiné à l'analyse. Il ne démarre pas seul, car le framework n'y figure pas.

**Avec le framework ZEX :**

1. Installer le framework et ses modules depuis leur source officielle.
2. Copier `resources/[ngrp]` dans le dossier `resources` du serveur.
3. Renseigner les réglages de la partie 10.
4. Démarrer `ngrp_ui` et `ngrp_neo`, puis les autres ressources. Les tables sont créées automatiquement.
5. Placer les lieux en jeu avec les commandes du staff.

**Sur une autre plateforme :** partir de `docs/DEPENDANCES.md`. Les interfaces web et les règles de calcul sont indépendantes du framework. Les appels `ZEX.*` et `ZexM.*`, les exports et les noms de tables sont à remplacer ou à relier par une couche de compatibilité, sur le modèle de `ngrp_panel/server/zex_compat.lua`.

## 14. Origine du code, licences et confidentialité

- `ngrp_phone`, `ngrp_secours` et `ngrp_ui` ont été créées pour ce projet.
- Les neuf autres ressources sont des portages ou des réécritures de scripts d'une base FiveM / ESX antérieure. L'en-tête du manifeste le précise, sauf pour `ngrp_neo`, issue de la même base.
- `ngrp_garage` est distribué sous licence **GNU GPL v3**, qui s'applique à cette ressource.
- Le reste du dépôt est communiqué à l'équipe SIXEM pour analyse. Il ne doit être ni publié, ni redistribué, ni réutilisé sans l'accord de Nouvelle Génération RP.
- Aucun mot de passe, clé ou identifiant n'est présent. Si une information sensible était malgré tout identifiée, merci de la signaler sans la diffuser.
- ZEX, ZexM et les autres noms cités appartiennent à leurs auteurs respectifs. Nouvelle Génération RP n'est affilié ni à Rockstar Games ni à Take-Two Interactive.

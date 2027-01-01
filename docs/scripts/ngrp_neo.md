# `ngrp_neo` : tablette des services

| | |
|---|---|
| **Rôle** | Donner aux forces de l'ordre, au SAMU et aux pompiers leurs fichiers, leurs appels et leur tchat |
| **État** | À valider en jeu dans sa version actuelle |
| **Volume** | 11 fichiers, 1 400 lignes de Lua, 607 lignes d'interface |
| **Origine** | Repris de scripts d'une base FiveM / ESX antérieure (tablette et répartition des appels) et réécrit pour ZEX |
| **Commandes** | `/neo` (services) ; `/permis`, `/amendes`, `/assurer`, `/15`, `/17`, `/18`, `/112`, `/114` (tous) |
| **Touches** | **O** ouvrir la tablette, **Entrée** répondre à une alerte |
| **Métiers créés** | `police`, `gendarmerie`, `pm`, `ambulance`, `pompier` |
| **Objets créés** | `neophone`, `neo_fine_ticket` |
| **Tables** | 8 tables `neo_*` |
| **Exports serveur** | `addCall`, `checkPlayerBan` |

## Rôle

C'est la ressource centrale des services. Elle crée leurs cinq métiers, reçoit tous les appels d'urgence et tient les fichiers : personnes recherchées, antécédents, permis, assurance et contraventions.

## Les droits par service

La répartition s'inspire des compétences françaises.

| Droit | Police, gendarmerie | Police municipale | SAMU, pompiers |
|---|---|---|---|
| Identité d'une personne (`people`) | Oui | Oui | Non |
| Personnes recherchées (`wanted`) | Oui | Non | Non |
| Antécédents (`record`) | Oui | Non | Non |
| Lecture du permis (`permis`) | Oui | Oui | Non |
| Retrait de points ou du permis (`sanction`) | Oui | Non | Non |
| Immatriculations (`vehicles`) | Oui | Oui | Non |
| Contraventions (`fines`) | Oui | Oui | Non |
| Délits (`crimes`) | Oui | Non | Non |
| Appels, tchat, renfort | Oui | Oui | Oui |

## Fonctionnement

Le client envoie `ngrp_neo:call(id, nom, données)`. Le serveur trouve l'action, vérifie le droit, l'exécute et répond par `ngrp_neo:answer`.

- **Appels (`server/dispatch.lua`).** Un appel arrive d'un joueur, d'une autre ressource ou d'une alerte automatique. La position d'un appel d'urgence est lue par le serveur. Une fiche s'affiche 12 secondes chez les services concernés ; **Entrée** permet d'y répondre. 40 appels sont gardés au plus, pendant 60 minutes. Deux alertes identiques proches de moins de 60 mètres et de 30 secondes sont fusionnées.
- **Fichiers (`server/records.lua`).** Recherche d'une personne ou d'une plaque, fiche recherchée, antécédents, assurance et tchat.
- **Permis (`server/permis.lua`).** 12 points. À zéro, la licence est retirée et le joueur ne peut plus la repasser pendant 7 jours.
- **Contraventions (`server/fines.lua`).** 28 infractions en 6 groupes, avec les classes et montants français. Tarif minoré pendant 2 jours, majoré après 7 jours puis prélevé automatiquement. L'argent va au service qui a verbalisé. Un délit est ajouté aux antécédents.

## Actions du serveur

| Actions | Condition |
|---|---|
| `emergency`, `getMyPermis`, `getMyUnpaidFines`, `payFine`, `deferFineTicket`, `insureVehicle` | Tous les joueurs |
| `profile`, `setDuty` | Membre d'un service, même hors service |
| `getDispatch`, `dispatchRespond`, `dispatchClose`, `backup`, `getChatMessages`, `sendChatMessage` | Agent en service |
| `searchCitizen`, `getCitizen` | Droit `people` |
| `setCitizenWanted` | Droit `wanted` |
| `addCitizenCasier`, `deleteCitizenCasier` | Droit `record` |
| `searchVehicle` | Droit `vehicles` |
| `permisSearchPlayer`, `permisGetPlayerData` | Droit `permis` |
| `permisModifyPoints`, `permisRevokeHistory`, `permisRevokeLicense`, `permisAddBan`, `permisRevokeBan` | Droit `sanction` |
| `createFine` | Droit `fines`, et `crimes` pour un délit |

## Communication avec les autres ressources

| Ressource | Lien |
|---|---|
| [`ngrp_secours`](ngrp_secours.md) | Appelle `addCall` ; utilise les métiers `ambulance` et `pompier` |
| [`ngrp_tabac`](ngrp_tabac.md) | Appelle `addCall` lors d'un braquage |
| [`ngrp_phone`](ngrp_phone.md) | Affiche la tablette dans le téléphone, déclenche `ngrp_neo:emergency` et `ngrp_neo:fines`, lit `neo_fines`, `neo_vehicles`, `neo_permis_points`, `neo_permis_history`. En retour, NEO lit `ngrp_phone_numbers` pour afficher le numéro de l'appelant |
| [`ngrp_garage`](ngrp_garage.md) | Aucun appel : la fourrière se sert des métiers créés ici |

### Contrat de l'export `addCall`

```lua
exports.ngrp_neo:addCall({
    title = 'Personne inconsciente',   -- obligatoire, 80 caractères au plus
    to = { 'ambulance', 'pompier' },   -- obligatoire : métiers alertés
    kind = 'malaise',                  -- identifiant libre du type d'appel
    number = '15',
    urgent = true,
    info = 'Texte libre',              -- 300 caractères au plus
    street = 'Nom de rue',
    pos = { x = 0.0, y = 0.0, z = 0.0 },
})
```

Le retour est `true` si l'appel est ouvert, `false` si `title` ou `to` manque.

L'événement serveur `ngrp_neo:report` reçoit les alertes d'un script de détection (coups de feu, accident, vol). 37 types sont prévus dans `Config.Alerts`. **Aucun script de détection n'est fourni dans ce dépôt**, et l'ancien nom `slade-dispatch:server:notify` reste accepté.

`checkPlayerBan(characterId)` indique si un personnage a l'interdiction de repasser son permis. Il est destiné à une auto-école, qui n'existe pas encore dans le projet.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Métiers et service | `RegisterJob`, `GetOnDuty`, méthode `setDuty` |
| Permis de conduire | `HasLicense`, `RemoveLicense` (licence `driver`) |
| Recherches | Lecture de `zex_characters`, `zex_jobs` et `zex_vehicles` |
| Mises à jour | `zex_characters` : licences d'un personnage absent. `zex_jobs` et `zex_job_grades` : anciens noms de services, au démarrage |
| Argent | `AddSocietyMoney`, méthode `removeAccountMoney` |
| Objets | `RegisterItem`, `RegisterUsableItem` |
| Événement | `zex:playerLoaded` (prélèvement des amendes majorées) |
| Facultatif | `streetmap` (nom des rues), sinon fonction native du jeu |

**Point d'attention pour une adaptation.** Cette ressource accède à quatre tables du framework en SQL direct. Sur un autre framework, ce sont ces requêtes qu'il faut reprendre en premier. Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `neo_wanted` | Personnes recherchées |
| `neo_casier` | Antécédents. Une suppression masque la ligne sans l'effacer |
| `neo_chat` | Messages entre services |
| `neo_vehicles` | Assurance et signalement de vol, par plaque |
| `neo_fines` | Contraventions |
| `neo_permis_points`, `neo_permis_history`, `neo_permis_bans` | Points, historique et interdictions de permis |

Les appels en cours restent en mémoire : ils sont perdus à l'arrêt de la ressource.

## Réglages principaux

`Config.AllowedJobs` (services, droits, grades), `Config.Classes` et `Config.Offenses`, `Config.Fines`, `Config.Permis`, `Config.Assurance`, `Config.Dispatch`, `Config.Numbers`, `Config.Alerts`, `Config.Backup`.

## Limites connues

- `Config.BankPoints` et `Config.InsurancePoints` sont vides dans cette copie : les commandes `/amendes` et `/assurer` restent utilisables.
- Les alertes envoyées par un client ne sont pas vérifiées par le serveur, seulement limitées à une par seconde.
- Le champ `retention` d'une infraction est affiché sur l'avis, sans effet automatique.
- Salaires à 0.

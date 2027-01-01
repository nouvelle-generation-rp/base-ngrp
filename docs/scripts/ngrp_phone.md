# `ngrp_phone` : téléphone

| | |
|---|---|
| **Rôle** | Téléphone du joueur : appels, messages, contacts, banque et services du projet |
| **État** | Essayé en jeu. Les fonctions photo ne sont pas dans cette copie |
| **Volume** | 8 fichiers, 459 lignes de Lua, 545 lignes d'interface |
| **Origine** | Créé pour le projet |
| **Commande et touche** | `/telephone`, **flèche haut** (croix directionnelle haut à la manette) |
| **Tables** | `ngrp_phone_numbers`, `ngrp_phone_contacts`, `ngrp_phone_messages`, `ngrp_phone_calls` |
| **Exports client** | `open`, `close`, `isOpen` |

## Rôle

Chaque personnage reçoit un numéro au format `555-1234` à sa première ouverture. Le téléphone regroupe la communication entre joueurs et l'accès aux informations des autres ressources.

## Applications

| Application | Contenu |
|---|---|
| Téléphone | Clavier, appels récents, numéros d'urgence |
| Messages | Conversations, 500 caractères par message |
| Contacts | 200 par personnage |
| Banque | Soldes et virement à un joueur connecté, 1 000 000 € au plus |
| Garage | Véhicules, assurance et fourrière |
| Permis | Points et historique |
| NEO | Tablette des services, affichée aux agents si [`ngrp_neo`](ngrp_neo.md) est démarrée |
| Notes, Horloge, Réglages | Gérées par la page elle-même |
| Photo, Galerie | Pages présentes, masquées dans cette copie |

## Fonctionnement

1. Le client ouvre la page, sort le téléphone dans la main du personnage et demande ses données avec `boot`.
2. Chaque demande passe par `ngrp_phone:call` et revient par `ngrp_phone:answer`, à raison de 20 par seconde au plus.
3. **Appels vocaux.** Le serveur vérifie que le destinataire est connecté et libre. La sonnerie dure 30 secondes. Une fois l'appel accepté, les deux joueurs rejoignent un canal vocal de `zex_proximity`.
4. **Numéros d'urgence.** Composer le 15, 17, 18, 112 ou 114 déclenche l'appel de NEO au lieu d'un appel vocal.
5. **Virement.** Le montant est débité puis crédité. Si le crédit échoue, l'expéditeur est remboursé.

## Actions du serveur

| Action | Effet |
|---|---|
| `boot` | Numéro, identité, soldes, messages non lus, accès à NEO |
| `contacts.list`, `contacts.add`, `contacts.delete` | Carnet d'adresses |
| `messages.threads`, `messages.thread`, `messages.send` | Conversations, avec 0,8 seconde au moins entre deux envois |
| `recents` | Appels récents |
| `bank`, `bank.transfer` | Soldes et virement |
| `garage` | Véhicules du personnage |
| `permis` | Points et historique du permis |
| `call.start`, `call.answer`, `call.end` | Appel vocal |

Toutes ces actions sont ouvertes à tous les joueurs et ne portent que sur leur propre personnage.

## Communication avec les autres ressources

| Ressource | Lien |
|---|---|
| [`ngrp_neo`](ngrp_neo.md) | Événements client `ngrp_neo:emergency` et `ngrp_neo:fines` ; page affichée dans le téléphone ; lecture de `neo_fines`, `neo_vehicles`, `neo_permis_points` et `neo_permis_history` |
| [`ngrp_garage`](ngrp_garage.md) | Lecture de l'état de fourrière dans `ngrp_garage_vehicles` |
| [`ngrp_ui`](ngrp_ui.md) | Thème de l'interface |

En retour, NEO lit `ngrp_phone_numbers` pour connaître le numéro d'un appelant.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Joueur et personnage | `GetPlayer`, `GetPlayerByCharacterId`, méthodes `getIdentity`, `getAccounts`, `addAccountMoney`, `removeAccountMoney` |
| Permis | `HasLicense` |
| Véhicules | Lecture de `zex_vehicles` |
| Voix | Export `setPlayerCall` de `zex_proximity` ; réglage `6m_voix` du moteur |
| Moteur | `HoldPhone` (téléphone en main), `SetKeyMappingPadButton` (manette) |
| Événement | `zex:characterSwitched` (fin de l'appel en cours) |

Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `ngrp_phone_numbers` | Numéro de chaque personnage |
| `ngrp_phone_contacts` | Contacts |
| `ngrp_phone_messages` | Messages et état de lecture |
| `ngrp_phone_calls` | Historique des appels |

## Réglages principaux

`Config.Key`, `Config.Command`, `Config.Prefix`, `Config.RingSeconds`, `Config.MaxTransfer`, `Config.PoliceJobs`.

## Limites connues

- **Photo et Galerie.** La partie jeu provenait d'un module de ZexM et n'a pas été copiée. La page est prête, mais le client répond `camera = false` : les deux applications sont masquées. `Config.Camera` n'a donc pas d'effet.
- Sans `zex_proximity`, un appel peut être établi mais les joueurs ne s'entendent pas.
- Un virement demande que le destinataire soit connecté.

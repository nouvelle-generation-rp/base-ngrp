# `ngrp_interim` : petits boulots

| | |
|---|---|
| **Rôle** | Proposer des missions courtes et payées, sans contrat ni métier |
| **État** | À valider en jeu |
| **Volume** | 7 fichiers, 617 lignes de Lua, 246 lignes d'interface |
| **Origine** | Repris d'un script d'une base FiveM / ESX antérieure et réécrit pour ZEX |
| **Commandes** | `/interim` (staff), `/interim_stop` (tous), **Retour arrière** pour abandonner |
| **Tables** | `ngrp_interim`, `ngrp_interim_xp` |

## Rôle

Le staff crée des chantiers à partir de quatre modèles. Un joueur parle à l'employeur, suit les étapes et touche sa paie à la fin.

| Modèle | Déroulement | Paie de base | Durée d'une étape |
|---|---|---|---|
| `manutention` | 10 trajets entre un retrait et un dépôt | 95 € | 6 s |
| `entretien` | Tournée de points | 72 € | 8 s |
| `jardinage` | Tournée de points | 66 € | 6 s |
| `hotel` (service d'étage) | Tournée de portes, avec des messages aléatoires | 78 € | 6 s |

## Fonctionnement

1. Le staff choisit un modèle avec `/interim`, puis place l'employeur et les lieux de travail (12 points au plus).
2. Le joueur commence la mission. Le client affiche un suivi à l'écran, un point GPS et un marqueur.
3. À chaque étape, le serveur contrôle la position du joueur et le temps écoulé, qui doit atteindre au moins 80 % de la durée prévue.
4. À la fin, la paie est versée en liquide. Le même chantier redevient disponible après 180 secondes.

**Expérience.** Chaque mission donne 6 points par chantier, jusqu'à 150. Un point ajoute 0,25 € à la paie, avec un bonus plafonné à 30 €.

## Actions du serveur

| Action | Qui | Effet |
|---|---|---|
| `open` | Tous, près de l'employeur | Présente la mission et l'expérience du joueur |
| `start` | Tous | Démarre la mission si le délai est passé |
| `step` | Joueur en mission | Valide une étape après contrôle du lieu et de la durée |
| `abandon` | Joueur en mission | Arrête la mission, sans paie |
| `admin` | Staff | Créer, nommer, placer, annuler un point, vider ou supprimer un chantier |

## Communication avec les autres ressources

Seul [`ngrp_ui`](ngrp_ui.md) est utilisé, pour le thème. Aucun export n'est fourni et aucune autre ressource n'est appelée.

## Requis de ZEX

| Besoin | Fonctions ou modules |
|---|---|
| Joueur et paie | `GetPlayer`, `GetPlayerCoords`, méthode `addAccountMoney` |
| Échange client / serveur | `RegisterServerCallback`, `AwaitServerCallback` |
| Affichage | `AddPoint`, `RemovePoint`, `CreateBlip`, `RemoveBlip`, `ShowPrompt`, `HidePrompt`, `Notify` |

C'est l'une des ressources les moins dépendantes du framework. Détail : [`DEPENDANCES.md`](../DEPENDANCES.md).

## Données

| Table | Contenu |
|---|---|
| `ngrp_interim` | Chantiers : modèle, lieux et textes, en JSON |
| `ngrp_interim_xp` | Expérience et nombre de missions, par personnage et par chantier |

## Réglages principaux

`Config.Templates` (modèles, paies, durées), `Config.TemplateOrder`, `Config.Cooldown`, `Config.XP`, `Config.PayAccount`, `Config.PointRadius`, `Config.MaxPoints`, `Config.CancelKey`.

## Limites connues

- Le personnage de l'employeur et le carton porté ne s'affichent que si le jeu connaît leur modèle. Sinon, l'employeur reste un simple point d'interaction.
- Le geste de travail demande le réglage `6m_animations` du moteur, et le point GPS `6m_itineraires`.

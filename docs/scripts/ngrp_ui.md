# `ngrp_ui` : thème commun

| | |
|---|---|
| **Rôle** | Donner les mêmes couleurs et la même police aux interfaces du projet |
| **État** | Essayé en jeu, avec la police d'origine |
| **Volume** | 2 fichiers, 22 lignes |
| **Origine** | Créé pour le projet |
| **Commandes, tables, exports** | Aucun |

## Rôle

La ressource contient une seule feuille de style, `theme.css`. Elle déclare les variables graphiques utilisées par les autres interfaces. Changer une couleur ici la change partout.

## Fonctionnement

Chaque page la charge directement depuis la ressource :

```html
<link rel="stylesheet" href="https://cfx-nui-ngrp_ui/theme.css">
```

| Variable | Usage |
|---|---|
| `--vc-nuit`, `--vc-nuit2` | Fonds |
| `--vc-carte`, `--vc-trait` | Cartes et bordures |
| `--vc-rose`, `--vc-violet`, `--vc-turquoise`, `--vc-orange` | Couleurs d'accent |
| `--vc-couchant` | Dégradé des titres et boutons principaux |
| `--vc-texte`, `--vc-doux` | Texte principal et secondaire |
| `--vc-titre`, `--vc-texte-police` | Polices des titres et du texte |

## Communication avec les autres ressources

Neuf interfaces chargent ce thème : [`ngrp_concession`](ngrp_concession.md), [`ngrp_garage`](ngrp_garage.md), [`ngrp_interim`](ngrp_interim.md), [`ngrp_mecano`](ngrp_mecano.md), [`ngrp_panel`](ngrp_panel.md), [`ngrp_phone`](ngrp_phone.md), [`ngrp_resto`](ngrp_resto.md), [`ngrp_shops`](ngrp_shops.md) et [`ngrp_tabac`](ngrp_tabac.md).

[`ngrp_neo`](ngrp_neo.md) et [`ngrp_secours`](ngrp_secours.md) ont volontairement leur propre style, plus sobre.

## Requis de ZEX

Aucune fonction, aucun module. Le manifeste déclare seulement `game 'gta6'` et la feuille de style : sur une autre plateforme, c'est la seule ligne à adapter.

## Limites connues

- La police **Barlow Condensed** n'est pas incluse dans cette copie. Sans elle, la police suivante de la liste est utilisée et les textes sont un peu plus larges.
- La ressource doit être démarrée avant les interfaces qui l'utilisent.

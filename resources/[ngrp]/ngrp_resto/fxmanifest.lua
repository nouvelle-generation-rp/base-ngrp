-- Restaurants NGRP, repris d'Aa_resto (Montpellier) et réécrit pour ZEX.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'

name 'ngrp_resto'
description 'Restaurants : recettes du patron, cuisine, vente aux joueurs et au comptoir, stock et entreprise'
version '1.0.0'

dependencies { 'zexframework', 'zex_sql', 'zex_inventory' }
zex_version '0.9'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua', 'server/kitchen.lua', 'server/counter.lua', 'server/company.lua', 'server/points.lua' }
client_script 'client/main.lua'

ui_page 'web/index.html'
files { 'web/index.html', 'web/style.css', 'web/app.js' }

-- Mécano NGRP, repris d'Aa_mechanic (Montpellier) et réécrit pour ZEX.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'

name 'ngrp_mecano'
description 'Usure, réparations, dépannage, remorquage, préparation moteur, factures et gestion du garage'
version '1.0.0'

dependencies { 'zexframework', 'zex_sql', 'zex_inventory' }
zex_version '0.9'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua', 'server/wear.lua', 'server/work.lua', 'server/company.lua', 'server/points.lua' }
client_script 'client/main.lua'

ui_page 'web/index.html'
files { 'web/index.html', 'web/style.css', 'web/app.js' }

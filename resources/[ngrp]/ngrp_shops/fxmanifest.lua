-- Magasins NGRP, repris d'Aa_shopcreator (Montpellier) et réécrit pour ZEX.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'

name 'ngrp_shops'
description 'Magasins créés en jeu : panier, liquide ou banque, métiers autorisés, compte société'
version '1.0.0'

dependencies { 'zexframework', 'zex_sql', 'zex_inventory' }
zex_version '0.9'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua' }
client_script 'client/main.lua'

ui_page 'web/index.html'
files { 'web/index.html', 'web/style.css', 'web/app.js' }

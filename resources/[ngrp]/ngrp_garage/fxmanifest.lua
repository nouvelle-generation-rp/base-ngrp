-- Garage et fourrière NGRP, repris d'esx_garage (Montpellier). Sous licence GPL-3 (voir LICENSE).
fx_version 'cerulean'
game 'gta6'
lua54 'yes'
zex_version '0.9'

ui_page 'web/ui.html'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua', 'server/admin.lua' }
client_scripts { 'client/main.lua' }

files { 'web/ui.html', 'web/css/app.css', 'web/js/app.js' }

dependencies { 'zexframework', 'zex_sql' }

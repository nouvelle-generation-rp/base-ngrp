-- NEO : la tablette des services (police, gendarmerie, police municipale, SAMU, pompiers) et les appels d'urgence.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'
zex_version '0.9'

ui_page 'web/index.html'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua', 'server/records.lua', 'server/permis.lua', 'server/fines.lua', 'server/dispatch.lua' }
client_scripts { 'client/main.lua' }

files { 'web/index.html', 'web/css/style.css', 'web/js/app.js' }

dependencies { 'zexframework', 'zex_sql' }

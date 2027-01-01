-- Le téléphone de Nouvelle Génération RP. Un seul script tient le téléphone à la fois.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'
zex_version '0.9'

ui_page 'web/index.html'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua', 'server/calls.lua' }
client_script 'client/main.lua'

files { 'web/index.html', 'web/style.css', 'web/app.js' }

dependencies { 'zexframework', 'zex_sql' }

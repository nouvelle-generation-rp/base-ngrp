-- Jobs intérim NGRP, repris d'Aa_interim (Montpellier) et réécrit pour ZEX.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'

name 'ngrp_interim'
description 'Petits boulots : employeur sur place, tournée ou manutention, paie et expérience'
version '1.0.0'

dependencies { 'zexframework', 'zex_sql' }
zex_version '0.9'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua' }
client_script 'client/main.lua'

ui_page 'web/index.html'
files { 'web/index.html', 'web/style.css', 'web/app.js' }

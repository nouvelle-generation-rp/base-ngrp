-- Secours NGRP : soins du SAMU, matériel des pompiers, écran « à terre », hôpitaux et armoires.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'

name 'ngrp_secours'
description 'Bilan et soins, réanimation, extinction, désincarcération, hôpitaux et armoires de service'
version '1.0.0'

dependencies { 'zexframework', 'zex_sql', 'zex_inventory' }
zex_version '0.9'

shared_scripts { '@zexframework/import.lua', 'config.lua' }
server_scripts { '@zex_sql/lib/MySQL.lua', 'server/main.lua', 'server/care.lua', 'server/vehicles.lua', 'server/points.lua' }
client_scripts { 'client/main.lua', 'client/death.lua' }

ui_page 'web/index.html'
files { 'web/index.html', 'web/style.css', 'web/app.js' }

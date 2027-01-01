-- Panel staff NGRP : porté depuis MT34 Admin (ESX) vers ZEX. Les deux fichiers zex_compat font le lien.
fx_version 'cerulean'
game 'gta6'
lua54 'yes'

name 'ngrp_panel'
description 'Panel staff NGRP'
version '0.1.0'

ui_page 'web/index.html'

zex_version '0.9'

shared_scripts {
    '@zexframework/import.lua',
    'config.lua',
    'shared/permissions.lua',
    'shared/handling_fields.lua',
}

server_scripts {
    '@zex_sql/lib/MySQL.lua',
    'server/config_server.lua',
    'server/core.lua',
    'server/db.lua',
    'server/zex_compat.lua',
    'server/access.lua',
    'server/rpc.lua',
    'server/logs.lua',
    'server/registry.lua',
    'server/bans.lua',
    'server/moderation.lua',
    'server/players.lua',
    'server/vehicles.lua',
    'server/dashboard.lua',
    'server/jail.lua',
    'server/reports.lua',
    'server/world.lua',
    'server/handling.lua',
    'server/staff.lua',
    'server/outfits.lua',
    'server/blips.lua',
    'server/commands.lua',
    'server/hooks.lua',
    'server/zex_override.lua',
    'server/zex_extra.lua',
    'server/zex_jail.lua',
    'server/main.lua',
}

client_scripts {
    'client/zex_compat.lua',
    'client/main.lua',
    'client/staff_tools.lua',
    'client/actions.lua',
    'client/vehicle.lua',
    'client/spectate.lua',
    'client/jail.lua',
    'client/blips.lua',
    'client/announce.lua',
    'client/nui.lua',
    'client/commands.lua',
    'client/outfit.lua',
    'client/handling.lua',
    'client/target.lua',
}

files {
    'web/index.html',
    'web/style.css',
    'web/vice.css',
    'web/js/*.js',
    'web/js/pages/*.js',
    'web/assets/*',
}

dependencies {
    'zexframework',
    'zex_sql',
}

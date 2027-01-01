-- Commandes du chat (mêmes vérifications que le panel : elles passent par AAAdmin.Call)

local ERRORS = {
    no_access = 'Réservé au staff.', no_permission = 'Tu n\'as pas la permission.', off_duty = 'Prends ton service d\'abord.',
    not_found = 'Joueur introuvable.', offline = 'Le joueur doit être connecté.', protected = 'Impossible sur ce joueur (rang égal ou supérieur).',
    no_reason = 'Indique une raison.', invalid_duration = 'Durée invalide (ex. 2h, 3j, perm).', already_banned = 'Ce joueur est déjà banni.',
    self = 'Impossible sur toi-même.', no_position = 'Aucune position précédente.', too_fast = 'Doucement…', invalid = 'Valeur invalide.',
    empty = 'Message vide.', server_error = 'Erreur serveur (voir la console).', disabled = 'Fonction désactivée.', no_cell = 'Enregistre d\'abord /prison_cellule et /prison_sortie.', not_jailed = 'Ce joueur n\'est pas en prison.',
    failed = 'Action impossible.', not_loaded = 'Personnage pas encore chargé.', missing_resource = 'Ressource nécessaire non démarrée.',
}

function AAAdmin.ErrorText(code)
    return ERRORS[code] or ('Action impossible (%s).'):format(tostring(code))
end

local function reply(src, result, okText)
    if src == 0 then
        print(('[aa_admin] %s'):format(result.ok and (okText or 'OK') or AAAdmin.ErrorText(result.error)))
        return
    end
    if result.ok then
        if okText then AAAdmin.Notify(src, okText, 'success') end
    else
        AAAdmin.Notify(src, AAAdmin.ErrorText(result.error), 'error')
    end
end

local function joinFrom(args, first)
    local parts = {}
    for i = first, #args do parts[#parts + 1] = args[i] end
    return table.concat(parts, ' ')
end

local function register(key, handler)
    local name = Config.Commands[key]
    if not name or name == '' then return end
    RegisterCommand(name, function(src, args, raw)
        if src == 0 then return end
        local ok, err = pcall(handler, src, args, raw)
        if not ok then
            print(('^1[aa_admin] commande /%s (joueur %s) : %s^0'):format(name, tostring(src), tostring(err)))
            AAAdmin.Notify(src, AAAdmin.ErrorText('server_error'), 'error')
        end
    end, false)
end

register('tp', function(src, args, raw)
    local numbers = {}
    for n in (raw:gsub('^%S+', '')):gmatch('%-?%d+%.?%d*') do numbers[#numbers + 1] = tonumber(n) end
    if #numbers >= 2 then
        reply(src, AAAdmin.SafeCall(src, 'self.teleport', { x = numbers[1], y = numbers[2], z = numbers[3] }))
    elseif numbers[1] then
        reply(src, AAAdmin.SafeCall(src, 'player.goto', { targetId = numbers[1] }))
    else
        AAAdmin.Notify(src, ('/%s [id] ou /%s x y z'):format(Config.Commands.tp, Config.Commands.tp), 'info')
    end
end)

register('bring', function(src, args)
    reply(src, AAAdmin.SafeCall(src, 'player.bring', { targetId = tonumber(args[1]) }))
end)

register('back', function(src, args)
    local id = tonumber(args[1])
    if id then
        reply(src, AAAdmin.SafeCall(src, 'player.back', { targetId = id }), 'Joueur renvoyé à sa position précédente.')
    else
        reply(src, AAAdmin.SafeCall(src, 'self.teleport', { kind = 'back' }))
    end
end)

register('spectate', function(src, args)
    local result = AAAdmin.SafeCall(src, 'player.spectate', { targetId = tonumber(args[1]) })
    if result.ok then
        TriggerClientEvent('aa_admin:startSpectate', src, result.data)
    else
        reply(src, result)
    end
end)

register('staff', function(src)
    local result = AAAdmin.SafeCall(src, 'staff.online', {})
    if not result.ok then return reply(src, result) end
    local lines = {}
    for _, s in ipairs(result.data) do
        lines[#lines + 1] = ('[%d] %s — %s%s'):format(s.id, s.name, s.groupLabel, s.duty and ' (en service)' or '')
    end
    TriggerClientEvent('chat:addMessage', src, {
        color = { 59, 130, 246 }, multiline = true,
        args = { 'Staff en ligne', #lines > 0 and table.concat(lines, '\n') or 'Personne.' },
    })
end)

register('staffChat', function(src, args)
    local message = joinFrom(args, 1)
    if message == '' then return end
    reply(src, AAAdmin.SafeCall(src, 'staffchat.send', { message = message }))
end)

register('revive', function(src, args)
    local id = tonumber(args[1])
    if id and id ~= src then
        reply(src, AAAdmin.SafeCall(src, 'player.revive', { targetId = id }), 'Joueur réanimé.')
    else
        reply(src, AAAdmin.SafeCall(src, 'self.tool', { tool = 'revive' }))
    end
end)

register('heal', function(src, args)
    local id = tonumber(args[1])
    if id and id ~= src then
        reply(src, AAAdmin.SafeCall(src, 'player.heal', { targetId = id }), 'Joueur soigné.')
    else
        reply(src, AAAdmin.SafeCall(src, 'self.tool', { tool = 'heal' }))
    end
end)

register('kick', function(src, args)
    reply(src, AAAdmin.SafeCall(src, 'kick', { targetId = tonumber(args[1]), reason = joinFrom(args, 2) }), 'Joueur expulsé.')
end)

register('ban', function(src, args)
    local seconds = AAAdmin.ParseDuration(args[2])
    if seconds == nil then return reply(src, { ok = false, error = 'invalid_duration' }) end
    local target = AAAdmin.ResolvePlayer(tonumber(args[1]), args[1])
    reply(src, AAAdmin.SafeCall(src, 'ban.add', {
        targetId = target and target.src, identifier = target and target.identifier, reason = joinFrom(args, 3), seconds = seconds,
    }), 'Joueur banni.')
end)

register('warn', function(src, args)
    reply(src, AAAdmin.SafeCall(src, 'warn.add', { targetId = tonumber(args[1]), reason = joinFrom(args, 2) }), 'Avertissement envoyé.')
end)

register('jail', function(src, args)
    reply(src, AAAdmin.SafeCall(src, 'jail.add', { targetId = tonumber(args[1]), minutes = tonumber(args[2]), reason = joinFrom(args, 3) }), 'Joueur mis en prison.')
end)

register('unjail', function(src, args)
    reply(src, AAAdmin.SafeCall(src, 'jail.remove', { targetId = tonumber(args[1]) }), 'Joueur sorti de prison.')
end)

register('announce', function(src, args)
    reply(src, AAAdmin.SafeCall(src, 'server.announce', { message = joinFrom(args, 1) }))
end)

-- Ta license (pour server/config_server.lua)
RegisterCommand('pslicense', function(src)
    if src == 0 then return end
    local license = AAAdmin.GetLicense(src)
    print(('[aa_admin] License de %s : %s'):format(GetPlayerName(src), tostring(license)))
    AAAdmin.Notify(src, license or 'License introuvable.', 'info', 'Ta license', 15000)
end, false)

-- Console : rechargement des permissions et des bans
RegisterCommand('aa_admin', function(src, args)
    if src ~= 0 then return end
    local sub = args[1]
    if sub == 'reload' then
        AAAdmin.LoadGroups()
        AAAdmin.LoadOverrides()
        AAAdmin.LoadOutfits()
        AAAdmin.LoadBans()
        AAAdmin.PushStateAll()
        print('[aa_admin] Grades, permissions, tenues staff, bans et handling rechargés.')
    else
        print('[aa_admin] Commandes console : aa_admin reload')
    end
end, true)

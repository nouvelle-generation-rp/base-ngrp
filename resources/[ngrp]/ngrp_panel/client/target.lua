-- Actions rapides staff avec ox_target : un choix « Staff » sur les joueurs et les véhicules.
-- Enregistré une seule fois quand le joueur devient staff, retiré s'il ne l'est plus.
-- Visible seulement EN SERVICE et selon les permissions du grade ; le serveur revérifie tout
-- (droit, service, hiérarchie, distance, existence de la cible).

local VEH_MENU, PLY_MENU = 'aa_staff_vehicle', 'aa_staff_player'
local registered = false
local busy = false
local vehicleNames, playerNames = {}, {}

local function can(perm)
    return AA.Can(perm)
end

local function anyCan(list)
    for i = 1, #list do
        if AA.Can(list[i]) then return true end
    end
    return false
end

--- Une action à la fois (pas de double exécution), dans un thread (les fenêtres attendent la réponse)
local function guard(fn)
    return function(data)
        if busy then return end
        busy = true
        CreateThread(function()
            local ok, err = pcall(fn, data)
            if not ok then print(('^1[aa_admin] action rapide : %s^0'):format(tostring(err))) end
            busy = false
        end)
    end
end

local function fail(r)
    AA.Notify(AA.ErrorText(r and r.error), 'error', 'Staff')
end

local function confirm(header, content, label)
    return lib.alertDialog({
        header = header, content = content, centered = true, cancel = true,
        labels = { confirm = label or 'Confirmer', cancel = 'Annuler' },
    }) == 'confirm'
end

local function vehicleLabel(model)
    local display = GetDisplayNameFromVehicleModel(model)
    local label = display and GetLabelText(display)
    if not label or label == 'NULL' then label = display or tostring(model) end
    return label
end

local function healthText(v)
    return ('moteur %d · carrosserie %d'):format(v.engine or 0, v.body or 0)
end

-- Véhicules --------------------------------------------------------------------------------

local function vehicleAction(action, okText)
    return guard(function(data)
        local entity = data.entity
        if not entity or entity == 0 or not DoesEntityExist(entity) then return fail({ error = 'not_found' }) end
        local netId = NetworkGetNetworkIdFromEntity(entity)
        if not netId or netId == 0 then return fail({ error = 'not_found' }) end
        if action == 'delete' and not confirm('Supprimer ce véhicule ?', ('Plaque %s — action définitive.'):format(GetVehicleNumberPlateText(entity) or '?'), 'Supprimer') then return end
        local r = AA.Rpc('target.vehicle', { netId = netId, action = action })
        if not r.ok then return fail(r) end
        local v = r.data or {}
        if action == 'identify' then
            local occupants = {}
            for _, o in ipairs(v.occupants or {}) do
                occupants[#occupants + 1] = ('[%d] %s%s'):format(o.id, o.name or '?', o.driver and ' (conducteur)' or '')
            end
            AA.Notify(vehicleLabel(v.model), 'info', ('Véhicule %s'):format(v.plate or '?'), 14000, {
                { label = 'Propriétaire', value = v.owned and ((v.ownerName or '?') .. (v.ownerOnline and ' (en ligne)' or '')) or 'Non enregistré (véhicule de service, PNJ ou sorti par le staff)' },
                { label = 'Garage', value = v.garage or '—' },
                { label = 'Occupants', value = #occupants > 0 and table.concat(occupants, ', ') or 'Aucun' },
                { label = 'État', value = healthText(v) },
                { label = 'Portes', value = v.lock or '—' },
            })
            return
        end
        AA.Notify(okText, action == 'burst' and 'warning' or 'success', ('Véhicule %s'):format(v.plate or ''), nil, {
            { label = 'Propriétaire', value = v.owned and (v.ownerName or '?') or 'Non enregistré' },
        })
    end)
end

local function vehicleOptions()
    local perms = { 'player_vehicles_view', 'vehicle_repair', 'vehicle_intervention', 'vehicle_delete' }
    local list = {
        { name = 'aa_staff_veh', label = 'Staff', icon = 'fa-solid fa-shield-halved', iconColor = '#3b82f6', openMenu = VEH_MENU, distance = 5.0, canInteract = function() return anyCan(perms) end },
        { name = 'aa_staff_veh_info', menuName = VEH_MENU, label = 'Identifier le véhicule', icon = 'fa-solid fa-magnifying-glass', distance = 5.0, canInteract = function() return can('player_vehicles_view') end, onSelect = vehicleAction('identify') },
        { name = 'aa_staff_veh_repair', menuName = VEH_MENU, label = 'Réparer', icon = 'fa-solid fa-wrench', distance = 5.0, canInteract = function() return can('vehicle_repair') end, onSelect = vehicleAction('repair', 'Véhicule réparé.') },
        { name = 'aa_staff_veh_burst', menuName = VEH_MENU, label = 'Crever les pneus', icon = 'fa-solid fa-circle-xmark', iconColor = '#ef4444', distance = 5.0, canInteract = function() return can('vehicle_intervention') end, onSelect = vehicleAction('burst', 'Pneus crevés.') },
        { name = 'aa_staff_veh_tyres', menuName = VEH_MENU, label = 'Réparer les pneus', icon = 'fa-solid fa-circle-check', distance = 5.0, canInteract = function() return can('vehicle_intervention') end, onSelect = vehicleAction('tyres', 'Pneus remis en état.') },
        { name = 'aa_staff_veh_eject', menuName = VEH_MENU, label = 'Faire descendre les occupants', icon = 'fa-solid fa-person-walking-arrow-right', distance = 5.0, canInteract = function() return can('vehicle_intervention') end, onSelect = vehicleAction('eject', 'Occupants sortis du véhicule.') },
        { name = 'aa_staff_veh_unlock', menuName = VEH_MENU, label = 'Déverrouiller', icon = 'fa-solid fa-lock-open', distance = 5.0, canInteract = function() return can('vehicle_repair') end, onSelect = vehicleAction('unlock', 'Véhicule déverrouillé.') },
        { name = 'aa_staff_veh_flip', menuName = VEH_MENU, label = 'Remettre sur ses roues', icon = 'fa-solid fa-rotate', distance = 5.0, canInteract = function() return can('vehicle_repair') end, onSelect = vehicleAction('flip', 'Véhicule remis sur ses roues.') },
        { name = 'aa_staff_veh_delete', menuName = VEH_MENU, label = 'Supprimer le véhicule', icon = 'fa-solid fa-trash', iconColor = '#ef4444', distance = 5.0, canInteract = function() return can('vehicle_delete') end, onSelect = vehicleAction('delete', 'Véhicule supprimé.') },
    }
    for _, o in ipairs(list) do vehicleNames[#vehicleNames + 1] = o.name end
    return list
end

-- Joueurs ----------------------------------------------------------------------------------

local function targetOf(entity)
    local player = NetworkGetPlayerIndexFromPed(entity)
    if not player or player == -1 or player == PlayerId() then return nil end
    return GetPlayerServerId(player), GetPlayerName(player)
end

local function playerAction(fn)
    return guard(function(data)
        local sid, fivemName = data.serverId, data.serverId and GetPlayerName(GetPlayerFromServerId(data.serverId))
        if not sid then sid, fivemName = targetOf(data.entity) end
        if not sid then return fail({ error = 'not_found' }) end
        fn(sid, fivemName)
    end)
end

local function banPresets()
    local opts = {}
    for _, p in ipairs(Config.Bans.presets or {}) do opts[#opts + 1] = { value = tostring(p.seconds), label = p.label } end
    opts[#opts + 1] = { value = 'custom', label = 'Autre durée (champ ci-dessous)' }
    return opts
end

local function reasonHint()
    return table.concat(Config.Bans.reasons or {}, ', ')
end

local function sanctionDone(title, who, fields)
    AA.Notify(who, 'sanction', title, 9000, fields)
end

local function playerOptions()
    local perms = { 'player_info', 'player_revive', 'player_kick', 'player_ban', 'player_jail', 'player_warn', 'inventory_open' }
    local list = {
        { name = 'aa_staff_ply', label = 'Staff', icon = 'fa-solid fa-shield-halved', iconColor = '#3b82f6', openMenu = PLY_MENU, distance = 4.0, canInteract = function() return anyCan(perms) end },
        { name = 'aa_staff_ply_sheet', menuName = PLY_MENU, label = 'Fiche du joueur (panel)', icon = 'fa-solid fa-id-card', distance = 4.0, canInteract = function() return can('player_info') and AA.Has('panel_open') end,
            onSelect = playerAction(function(sid) AA.OpenPanel('panel', { page = 'players', params = { targetId = sid } }) end) },
        { name = 'aa_staff_ply_info', menuName = PLY_MENU, label = 'Infos rapides', icon = 'fa-solid fa-circle-info', distance = 4.0, canInteract = function() return can('player_info') end,
            onSelect = playerAction(function(sid)
                local r = AA.Rpc('players.info', { targetId = sid })
                if not r.ok then return fail(r) end
                local i = r.data
                local hp = i.health and math.max(0, math.floor(((i.health - 100) / math.max(1, (i.maxHealth or 200) - 100)) * 100)) or nil
                local fields = {
                    { label = 'ID', value = tostring(i.id) },
                    { label = 'Métier', value = ('%s%s'):format(i.job or '—', i.gradeLabel and i.gradeLabel ~= '' and (' · ' .. i.gradeLabel) or '') },
                    { label = 'Santé · gilet', value = hp and ('%d %% · %d'):format(hp, i.armor or 0) or '—' },
                    { label = 'Sanctions', value = ('%d avertissement(s)%s%s'):format(i.warns or 0, i.ban and ' · banni' or '', i.jail and ' · en prison' or '') },
                }
                if i.group and i.group ~= 'user' then table.insert(fields, 2, { label = 'Grade staff', value = i.groupLabel or i.group }) end
                if i.playtime then fields[#fields + 1] = { label = 'Temps de jeu', value = ('%d h'):format(math.floor(i.playtime / 3600)) } end
                AA.Notify(('%s (%s)'):format(i.name or '?', i.fivem or ''), 'info', 'Joueur', 14000, fields)
            end) },
        { name = 'aa_staff_ply_inv', menuName = PLY_MENU, label = 'Ouvrir son inventaire', icon = 'fa-solid fa-box-open', distance = 4.0, canInteract = function() return can('inventory_open') end,
            onSelect = playerAction(function(sid)
                local r = AA.Rpc('inventory.open', { targetId = sid, near = true })
                if not r.ok then fail(r) end
            end) },
        { name = 'aa_staff_ply_inv_panel', menuName = PLY_MENU, label = 'Gérer son inventaire (panel)', icon = 'fa-solid fa-boxes-stacked', distance = 4.0, canInteract = function() return can('player_inventory_view') and AA.Has('panel_open') end,
            onSelect = playerAction(function(sid) AA.OpenPanel('panel', { page = 'players', params = { targetId = sid, tab = 'inv' } }) end) },
        { name = 'aa_staff_ply_revive', menuName = PLY_MENU, label = 'Réanimer', icon = 'fa-solid fa-heart-pulse', distance = 4.0, canInteract = function() return can('player_revive') end,
            onSelect = playerAction(function(sid)
                local r = AA.Rpc('player.revive', { targetId = sid, near = true })
                if r.ok then AA.Notify('Joueur réanimé.', 'success', 'Staff') else fail(r) end
            end) },
        { name = 'aa_staff_ply_heal', menuName = PLY_MENU, label = 'Soigner', icon = 'fa-solid fa-kit-medical', distance = 4.0, canInteract = function() return can('player_heal') end,
            onSelect = playerAction(function(sid)
                local r = AA.Rpc('player.heal', { targetId = sid, near = true })
                if r.ok then AA.Notify('Joueur soigné.', 'success', 'Staff') else fail(r) end
            end) },
        { name = 'aa_staff_ply_freeze', menuName = PLY_MENU, label = 'Geler / dégeler', icon = 'fa-solid fa-snowflake', distance = 4.0, canInteract = function() return can('player_freeze') end,
            onSelect = playerAction(function(sid)
                local frozen = Player(sid).state.aa_frozen == true
                local r = AA.Rpc('player.freeze', { targetId = sid, state = not frozen, near = true })
                if r.ok then AA.Notify(frozen and 'Joueur dégelé.' or 'Joueur gelé.', 'action', 'Staff') else fail(r) end
            end) },
        { name = 'aa_staff_ply_warn', menuName = PLY_MENU, label = 'Avertir', icon = 'fa-solid fa-triangle-exclamation', iconColor = '#f59e0b', distance = 4.0, canInteract = function() return can('player_warn') end,
            onSelect = playerAction(function(sid, fivemName)
                local input = lib.inputDialog(('Avertir %s (ID %d)'):format(fivemName or '?', sid), {
                    { type = 'input', label = 'Motif', description = reasonHint(), required = true, min = 3, max = 300 },
                })
                if not input then return end
                local r = AA.Rpc('warn.add', { targetId = sid, reason = input[1], near = true })
                if not r.ok then return fail(r) end
                sanctionDone('Avertissement envoyé', ('%s (ID %d)'):format(fivemName or '?', sid), {
                    { label = 'Motif', value = input[1] },
                    { label = 'Avertissements', value = tostring(r.data.count) .. (r.data.banned and ' · ban automatique appliqué' or '') },
                })
            end) },
        { name = 'aa_staff_ply_kick', menuName = PLY_MENU, label = 'Expulser (kick)', icon = 'fa-solid fa-door-open', iconColor = '#f59e0b', distance = 4.0, canInteract = function() return can('player_kick') end,
            onSelect = playerAction(function(sid, fivemName)
                local input = lib.inputDialog(('Expulser %s (ID %d)'):format(fivemName or '?', sid), {
                    { type = 'input', label = 'Motif (obligatoire)', description = reasonHint(), required = true, min = 3, max = 250 },
                })
                if not input then return end
                if not confirm('Expulser ce joueur ?', ('%s (ID %d)\nMotif : %s'):format(fivemName or '?', sid, input[1]), 'Expulser') then return end
                local r = AA.Rpc('kick', { targetId = sid, reason = input[1], near = true })
                if not r.ok then return fail(r) end
                sanctionDone('Joueur expulsé', ('%s (ID %d)'):format(fivemName or '?', sid), { { label = 'Motif', value = input[1] } })
            end) },
        { name = 'aa_staff_ply_ban', menuName = PLY_MENU, label = 'Bannir', icon = 'fa-solid fa-gavel', iconColor = '#ef4444', distance = 4.0, canInteract = function() return can('player_ban') end,
            onSelect = playerAction(function(sid, fivemName)
                local input = lib.inputDialog(('Bannir %s (ID %d)'):format(fivemName or '?', sid), {
                    { type = 'input', label = 'Motif (obligatoire)', description = reasonHint(), required = true, min = 3, max = 500 },
                    { type = 'select', label = 'Durée', options = banPresets(), default = '86400', required = true },
                    { type = 'input', label = 'Autre durée', description = 'Seulement si « Autre durée » : 2h, 3j, 1j12h, 1w, perm', max = 20 },
                })
                if not input then return end
                local payload = { targetId = sid, reason = input[1], near = true }
                local durationLabel
                if input[2] == 'custom' then
                    payload.duration = input[3]
                    durationLabel = input[3] ~= '' and input[3] or '?'
                else
                    payload.seconds = tonumber(input[2])
                    for _, p in ipairs(Config.Bans.presets or {}) do
                        if tostring(p.seconds) == input[2] then durationLabel = p.label end
                    end
                end
                if not confirm('Bannir ce joueur ?', ('%s (ID %d)\nDurée : %s\nMotif : %s'):format(fivemName or '?', sid, durationLabel or '?', input[1]), 'Bannir') then return end
                local r = AA.Rpc('ban.add', payload)
                if not r.ok then return fail(r) end
                sanctionDone('Ban appliqué', ('%s (ID %d)'):format(fivemName or '?', sid), {
                    { label = 'Durée', value = durationLabel or '?' }, { label = 'Motif', value = input[1] }, { label = 'Ban n°', value = tostring(r.data.id) },
                })
            end) },
        { name = 'aa_staff_ply_jail', menuName = PLY_MENU, label = 'Prison staff', icon = 'fa-solid fa-lock', iconColor = '#ef4444', distance = 4.0, canInteract = function() return can('player_jail') and Config.Jail.enabled end,
            onSelect = playerAction(function(sid, fivemName)
                local input = lib.inputDialog(('Prison · %s (ID %d)'):format(fivemName or '?', sid), {
                    { type = 'number', label = 'Durée (minutes)', default = 30, min = 1, max = Config.Jail.maxMinutes or 1440, required = true },
                    { type = 'input', label = 'Motif (obligatoire)', description = reasonHint(), required = true, min = 3, max = 300 },
                })
                if not input then return end
                if not confirm('Mettre en prison ?', ('%s (ID %d)\nDurée : %d min\nMotif : %s'):format(fivemName or '?', sid, input[1], input[2]), 'Mettre en prison') then return end
                local r = AA.Rpc('jail.add', { targetId = sid, minutes = input[1], reason = input[2], near = true })
                if not r.ok then return fail(r) end
                sanctionDone('Joueur en prison', ('%s (ID %d)'):format(fivemName or '?', sid), {
                    { label = 'Durée', value = ('%d min'):format(input[1]) }, { label = 'Motif', value = input[2] },
                })
            end) },
    }
    for _, o in ipairs(list) do playerNames[#playerNames + 1] = o.name end
    return list
end

--- Enregistre (true) ou retire (false) les options. Appelé à chaque nouvel état staff.
function AA.SetupTarget(enable)
    if Config.Target and Config.Target.enabled == false then return end
    if enable == registered then return end
    if GetResourceState('zex_target') ~= 'started' then return end
    if enable then
        vehicleNames, playerNames = {}, {}
        OxTarget:addGlobalVehicle(vehicleOptions())
        OxTarget:addGlobalPlayer(playerOptions())
        registered = true
    else
        OxTarget:removeGlobalVehicle(vehicleNames)
        OxTarget:removeGlobalPlayer(playerNames)
        registered = false
    end
end

-- ox_target redémarré : on remet nos options
AddEventHandler('onClientResourceStart', function(res)
    if res ~= 'zex_target' then return end
    registered = false
    if AA.State.staff then AA.SetupTarget(true) end
end)

-- Ordres du serveur (le serveur a vérifié le staff, la distance et le véhicule) --------------

RegisterNetEvent('aa_admin:vehicleNet', function(netId, action)
    if not NetworkDoesNetworkIdExist(netId) then return end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    Vehicle.Control(veh)
    if action == 'repair' then
        SetVehicleFixed(veh)
        SetVehicleDeformationFixed(veh)
        SetVehicleUndriveable(veh, false)
        SetVehicleEngineHealth(veh, 1000.0)
        SetVehicleBodyHealth(veh, 1000.0)
        SetVehiclePetrolTankHealth(veh, 1000.0)
    elseif action == 'burst' then
        for i = 0, 7 do SetVehicleTyreBurst(veh, i, true, 1000.0) end
    elseif action == 'tyres' then
        for i = 0, 7 do SetVehicleTyreFixed(veh, i) end
    elseif action == 'unlock' then
        SetVehicleDoorsLocked(veh, 1)
        SetVehicleDoorsLockedForAllPlayers(veh, false)
    elseif action == 'flip' then
        local rot = GetEntityRotation(veh, 2)
        SetEntityRotation(veh, 0.0, 0.0, rot.z, 2, true)
        SetVehicleOnGroundProperly(veh)
    end
end)

RegisterNetEvent('aa_admin:leaveVehicle', function()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then
        TaskLeaveVehicle(ped, veh, 0)
        AA.Notify('Un membre du staff t\'a fait descendre du véhicule.', 'action', 'Administration')
    end
end)

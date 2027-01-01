-- Restaurants NGRP : lieux, fenêtres, demandes reçues et client du comptoir. Le serveur vérifie tout.
local points, blips = {}, {}
local opened, working = nil, false   -- opened : l'écran affiché
local acting = false                 -- une préparation est en cours
local question                       -- la demande reçue, pas encore répondue
local kinds = {}
for _, k in ipairs(Config.Points) do kinds[k.id] = k end

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_resto:api', action, data or {}) or { ok = false, err = 'Le restaurant ne répond pas.' }
end

local function say(r)
    if not r.ok then return ZEX.Notify(r.err or 'Action impossible.', 'error') end
    if r.msg then ZEX.Notify(r.msg, 'success') end
end

local function show(ui)
    opened = ui.type
    SetNuiFocus(true, true)
    SendNUIMessage(ui)
end

local function answer(yes)
    local id = question
    question = nil
    if id then TriggerServerEvent('ngrp_resto:answer', id, yes == true) end
end

local function close()
    if not opened then return end
    opened = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'hide' })
    answer(false)   -- une demande fermée est refusée
end

local function request(action, data)
    if opened or working then return end
    working = true
    CreateThread(function()
        local r = api(action, data)
        working = false
        say(r)
        if r.ok and r.ui and not opened and not ZEX.IsDead() then show(r.ui) end
    end)
end

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    close()
end)

RegisterNUICallback('answer', function(body, cb)
    cb('ok')
    answer(body.yes == true)
    close()
end)

-- Ces actions ferment la fenêtre : la suite se passe dans le jeu.
local LEAVE = { cook = true, order = true, serve = true, announce = true, resign = true }

RegisterNUICallback('api', function(body, cb)
    CreateThread(function()
        local r = api(body.action, type(body.data) == 'table' and body.data or {})
        cb(r)
        say(r)
        if r.ok and LEAVE[body.action] and opened ~= 'ask' then close() end
    end)
end)

RegisterNetEvent('ngrp_resto:ask', function(ui)
    close()
    question = ui.id
    show(ui)
end)

RegisterNetEvent('ngrp_resto:askEnd', function(id)
    if question ~= id then return end
    question = nil
    close()
end)

-- Le client PNJ est arrivé : sa fenêtre s'ouvre seulement si rien d'autre n'est affiché.
RegisterNetEvent('ngrp_resto:customer', function(ui)
    if opened or working or ZEX.IsDead() then return ZEX.Notify('Un client attend à la caisse.', 'info') end
    show(ui)
end)

RegisterNetEvent('ngrp_resto:customerLeft', function()
    if opened == 'customer' then close() end
end)

-- Mon métier, si je travaille dans un restaurant.
local function job(onDuty)
    local me = ZEX.GetPlayerData()
    local j = me and me.job
    return j and Config.Companies[j.name] and (not onDuty or j.duty == true) and j.name or nil
end

RegisterCommand(Config.Commands.menu, function() request('menu') end, false)
RegisterCommand(Config.Commands.admin, function() request('admin', { op = 'list' }) end, false)

RegisterNetEvent('ngrp_resto:progress', function(label, seconds)
    acting = label ~= nil
    SendNUIMessage({ type = 'progress', label = label, seconds = seconds })
end)

-- Lieux ----------------------------------------------------------------------------------------------
local OPEN = {
    cuisine = { 'kitchen', { mode = 'food' } }, boissons = { 'kitchen', { mode = 'drink' } }, stock = { 'storage' },
    caisse = { 'sell' }, fournisseur = { 'supply' }, carte = { 'card' },
}

local function clear()
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do ZEX.RemoveBlip(b) end
    points, blips = {}, {}
end

RegisterNetEvent('ngrp_resto:points', function(list)
    clear()
    local marked = {}   -- une seule icône par restaurant : la caisse, sinon la cuisine
    for _, p in ipairs(list or {}) do
        local k, c, open, at = kinds[p.kind], Config.Companies[p.job], OPEN[p.kind], vector3(p.x, p.y, p.z)
        if k and c and open then
            points[#points + 1] = ZEX.AddPoint({
                coords = at, icon = k.icon, distance = Config.PointDistance, text = k.text,
                condition = p.kind ~= 'carte' and function() return not acting and job(true) == p.job end or nil,
                action = function()
                    local data = { point = p.id }
                    for key, v in pairs(open[2] or {}) do data[key] = v end
                    request(open[1], data)
                end,
            })
            if p.kind == 'caisse' or p.kind == 'cuisine' and not marked[p.job] then marked[p.job] = { at = at, label = c.label } end
        end
    end
    for _, m in pairs(marked) do
        local ok, b = pcall(ZEX.CreateBlip, { name = m.label, coords = m.at, color = 47, shortRange = true })
        if ok and b then blips[#blips + 1] = b end
    end
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('ngrp_resto:ready')
end)

AddEventHandler('zex:onDeath', close)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    clear()
end)

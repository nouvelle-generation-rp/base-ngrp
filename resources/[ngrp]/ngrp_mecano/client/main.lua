-- Mécano NGRP : viser un véhicule, fenêtres, demandes reçues et lieux. Le serveur vérifie tout.
local points, blips, targets = {}, {}, {}
local opened, working = nil, false   -- opened : l'écran affiché
local acting = false                 -- un travail est en cours
local question                       -- la demande reçue, pas encore répondue

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_mecano:api', action, data or {}) or { ok = false, err = 'Le garage ne répond pas.' }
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
    if id then TriggerServerEvent('ngrp_mecano:answer', id, yes == true) end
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
local LEAVE = { repair = true, service = true, tune = true, bill = true, announce = true, resign = true }

RegisterNUICallback('api', function(body, cb)
    CreateThread(function()
        local r = api(body.action, type(body.data) == 'table' and body.data or {})
        cb(r)
        say(r)
        if r.ok and LEAVE[body.action] and opened ~= 'ask' then close() end
    end)
end)

RegisterNetEvent('ngrp_mecano:ask', function(ui)
    close()
    question = ui.id
    show(ui)
end)

RegisterNetEvent('ngrp_mecano:askEnd', function(id)
    if question ~= id then return end
    question = nil
    close()
end)

-- Mon métier, si je travaille dans un garage.
local function job(onDuty)
    local me = ZEX.GetPlayerData()
    local j = me and me.job
    return j and Config.Companies[j.name] and (not onDuty or j.duty == true) and j.name or nil
end

local function networkId(vehicle)
    return vehicle and vehicle ~= 0 and ZexM.GetVehicleNetworkId and ZexM.GetVehicleNetworkId(vehicle) or 0
end

targets[#targets + 1] = ZEX.AddTarget({ type = 'vehicle' }, {
    text = 'Diagnostiquer', icon = 'wrench', distance = 3.5,
    condition = function() return not acting and job(true) ~= nil end,
    action = function(t)
        local ok, body = pcall(GetVehicleBodyHealth, t.entity)
        body = ok and tonumber(body)
        request('vehicle', { id = networkId(t.entity), body = body and math.floor(math.max(0, math.min(1000, body)) / 10) or nil })
    end,
})

RegisterCommand(Config.Commands.menu, function() request('menu') end, false)
RegisterCommand(Config.Commands.admin, function() request('admin', { op = 'list' }) end, false)

-- Barre de progression et geste ------------------------------------------------------------------
RegisterNetEvent('ngrp_mecano:progress', function(label, seconds)
    acting = label ~= nil
    SendNUIMessage({ type = 'progress', label = label, seconds = seconds })
    if Config.Gesture == '' then return end
    if acting then pcall(TaskStartScenarioInPlace, PlayerPedId(), Config.Gesture, 0, true)
    else pcall(ClearPedTasks, PlayerPedId()) end
end)

-- Lieux ----------------------------------------------------------------------------------------------
local function clear()
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do ZEX.RemoveBlip(b) end
    points, blips = {}, {}
end

RegisterNetEvent('ngrp_mecano:points', function(list)
    clear()
    for _, p in ipairs(list or {}) do
        local d, c, at = Config.Points[p.kind], Config.Companies[p.job], vector3(p.x, p.y, p.z)
        if d and c then
            local shop = p.kind == 'pieces'
            points[#points + 1] = ZEX.AddPoint({
                coords = at, icon = d.icon, distance = Config.PointDistance, text = shop and 'Comptoir de pièces' or 'Espace mécano',
                condition = function() return not acting and job(shop) == p.job end,
                action = function() if shop then request('shop', { point = p.id }) else request('menu') end end,
            })
            if not shop then blips[#blips + 1] = ZEX.CreateBlip({ name = c.label, coords = at, color = 5, shortRange = true }) end
        end
    end
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('ngrp_mecano:ready')
end)

AddEventHandler('zex:onDeath', close)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    clear()
    for _, id in ipairs(targets) do ZEX.RemoveTarget(id) end
end)

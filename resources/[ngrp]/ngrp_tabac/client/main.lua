-- Bar-tabac NGRP : lieux, fenêtres et gestes. Le serveur vérifie tout.
local points, blips = {}, {}
local opened, working = nil, false   -- opened : l'écran affiché
local acting = false                 -- un travail est en cours
local question                       -- l'offre reçue, pas encore répondue
local kinds = {}
for _, k in ipairs(Config.Points) do kinds[k.id] = k end

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_tabac:api', action, data or {}) or { ok = false, err = 'Le tabac ne répond pas.' }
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
    if id then TriggerServerEvent('ngrp_tabac:answer', id, yes == true) end
end

local function close()
    if not opened then return end
    if opened == 'scratch' then TriggerServerEvent('ngrp_tabac:scratched') end
    opened = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'hide' })
    answer(false)   -- une offre fermée est refusée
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
local LEAVE = { rob = true, load = true, unload = true, announce = true, resign = true, loto = true }

RegisterNUICallback('api', function(body, cb)
    CreateThread(function()
        local data = type(body.data) == 'table' and body.data or {}
        if body.action == 'rob' then data.armed = GetSelectedPedWeapon(PlayerPedId()) ~= GetHashKey('WEAPON_UNARMED') end
        local r = api(body.action, data)
        cb(r)
        say(r)
        if r.ok and LEAVE[body.action] and opened ~= 'ask' then close() end
    end)
end)

-- Un ticket à gratter ou une grille de loto, utilisés depuis l'inventaire.
RegisterNetEvent('ngrp_tabac:show', function(ui)
    pcall(function() exports.zex_inventory:Close() end)
    close()
    show(ui)
end)

RegisterNetEvent('ngrp_tabac:ask', function(ui)
    close()
    question = ui.id
    show(ui)
end)

RegisterNetEvent('ngrp_tabac:askEnd', function(id)
    if question ~= id then return end
    question = nil
    close()
end)

RegisterCommand(Config.Commands.menu, function() request('menu') end, false)
RegisterCommand(Config.Commands.admin, function() request('admin', { op = 'list' }) end, false)

RegisterNetEvent('ngrp_tabac:progress', function(label, seconds)
    acting = label ~= nil
    SendNUIMessage({ type = 'progress', label = label, seconds = seconds })
end)

-- Fumer : le geste du jeu, arrêté à la fin ou quand le joueur éteint sa cigarette.
local smoke = 0
RegisterNetEvent('ngrp_tabac:smoke', function(seconds)
    smoke = smoke + 1
    local mine, ped = smoke, PlayerPedId()
    if Config.Smoke.gesture == '' or IsPedInAnyVehicle(ped, false) then return end
    if not seconds then return ClearPedTasks(ped) end
    pcall(TaskStartScenarioInPlace, ped, Config.Smoke.gesture, 0, true)
    SetTimeout(seconds * 1000, function() if smoke == mine and not ZEX.IsDead() then ClearPedTasks(PlayerPedId()) end end)
end)

-- Lieux ----------------------------------------------------------------------------------------------
local forces = {}
for _, name in ipairs(Config.Forces) do forces[name] = true end

local function onDuty() local me = ZEX.GetPlayerData() local j = me and me.job return j and j.duty == true and j.name or nil end
local function employee() return not acting and onDuty() == Config.Job end
local function agent() return forces[onDuty() or ''] == true end

local OPEN = {
    comptoir = { 'shop' }, bar = { 'shop' }, contrebande = { 'smuggler' },
    rayon = { 'restock', employee }, reserve = { 'reserve', employee }, grossiste = { 'pickup', employee }, saisie = { 'seize', agent },
}

local function clear()
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do ZEX.RemoveBlip(b) end
    points, blips = {}, {}
end

RegisterNetEvent('ngrp_tabac:points', function(list)
    clear()
    for _, p in ipairs(list or {}) do
        local k, open, at = kinds[p.kind], OPEN[p.kind], vector3(p.x, p.y, p.z)
        if k and open then
            points[#points + 1] = ZEX.AddPoint({ coords = at, icon = k.icon, distance = Config.PointDistance, text = k.text, condition = open[2],
                action = function() request(open[1], { point = p.id }) end })
            if p.kind == 'comptoir' then
                local ok, b = pcall(ZEX.CreateBlip, { name = Config.Company.label, coords = at, icon = Config.Blip.icon, color = Config.Blip.color, shortRange = true })
                if ok and b then blips[#blips + 1] = b end
            end
        end
    end
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('ngrp_tabac:ready')
end)

AddEventHandler('zex:onDeath', close)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    clear()
end)

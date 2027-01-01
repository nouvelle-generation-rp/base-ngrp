-- Secours NGRP : viser un patient ou un véhicule, fenêtres et lieux. Le serveur vérifie tout.
local points, blips, targets = {}, {}, {}
local opened, working = false, false
local acting = false   -- un soin ou une intervention est en cours

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_secours:api', action, data or {}) or { ok = false, err = 'Les secours ne répondent pas.' }
end

local function say(r)
    if not r.ok then return ZEX.Notify(r.err or 'Action impossible.', 'error') end
    if r.msg then ZEX.Notify(r.msg, 'success') end
end

local function close()
    if not opened then return end
    opened = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'hide' })
end

local function request(action, data)
    if opened or working then return end
    working = true
    CreateThread(function()
        local r = api(action, data)
        working = false
        say(r)
        if not r.ok or not r.ui or ZEX.IsDead() then return end
        opened = true
        SetNuiFocus(true, true)
        SendNUIMessage(r.ui)
    end)
end

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    close()
end)

RegisterNUICallback('api', function(body, cb)
    CreateThread(function()
        local data = type(body.data) == 'table' and body.data or {}
        if body.action == 'admin' and data.op == 'create' then data.h = GetEntityHeading(PlayerPedId()) end
        local r = api(body.action, data)
        cb(r)
        say(r)
        if r.ok and body.action == 'care' then close() end   -- les mains sont prises : la fenêtre se ferme
    end)
end)

-- Mon service, seulement pendant le service.
local function service()
    local me = ZEX.GetPlayerData()
    local job = me and me.job
    return job and job.duty == true and Config.Jobs[job.name] and job.name or nil
end

function Street()
    local ok, at = pcall(function() return exports.streetmap:getLocation() end)
    if ok and type(at) == 'table' and at.street then return at.area and (at.street .. ', ' .. at.area) or at.street end
end

ZEX.RegisterClientCallback('ngrp_secours:health', function() return ZEX.GetHealth() end)

-- Viser avec Alt ------------------------------------------------------------------------------
local function networkId(vehicle)
    return vehicle and vehicle ~= 0 and ZexM.GetVehicleNetworkId and ZexM.GetVehicleNetworkId(vehicle) or 0
end

local vehicleChoices = {}
for _, act in ipairs({ 'eteindre', 'desincarcerer', 'securiser', 'rebrancher' }) do
    local d = Config.Vehicle[act]
    if d then
        vehicleChoices[#vehicleChoices + 1] = {
            text = d.label, icon = d.icon, distance = 3.5,
            condition = function() return not acting and service() == Config.VehicleJob end,
            action = function(t) request('vehicle', { act = act, id = networkId(t.entity) }) end,
        }
    end
end

targets[#targets + 1] = ZEX.AddTarget({ type = 'player' }, {
    text = 'Faire le bilan', icon = 'heart', distance = Config.CareDistance,
    condition = function() return not acting and service() ~= nil end,
    action = function(t) request('examine', { id = t.player }) end,
})
targets[#targets + 1] = ZEX.AddTarget({ type = 'vehicle' }, vehicleChoices)

-- Sans viser : le patient le plus proche.
RegisterCommand(Config.Commands.care, function() request('examine', {}) end, false)
RegisterCommand(Config.Commands.admin, function() request('admin', { op = 'list' }) end, false)
RegisterCommand(Config.Commands.exercise, function()
    local me, best, closest = GetEntityCoords(PlayerPedId()), 0, 15.0
    for _, v in ipairs(GetGamePool('CVehicle') or {}) do
        local d = #(GetEntityCoords(v) - me)
        if d < closest and networkId(v) ~= 0 then best, closest = v, d end
    end
    request('exercise', { id = networkId(best), street = Street() })
end, false)

-- Barre de progression --------------------------------------------------------------------------
RegisterNetEvent('ngrp_secours:progress', function(label, seconds)
    acting = label ~= nil
    SendNUIMessage({ type = 'progress', label = label, seconds = seconds })
end)

-- Lieux -----------------------------------------------------------------------------------------
local function clear()
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do ZEX.RemoveBlip(b) end
    points, blips = {}, {}
end

RegisterNetEvent('ngrp_secours:points', function(list)
    clear()
    for _, p in ipairs(list or {}) do
        local d, at = Config.Points[p.kind], vector3(p.x, p.y, p.z)
        if d then
            local point = { coords = at, icon = d.icon, distance = Config.PointDistance }
            if p.kind == 'hopital' then
                point.text = ('%s : soins (%d €)'):format(d.text, Config.SelfCare.price)
                point.condition = function() return not acting end
                point.action = function() request('selfCare', { point = p.id }) end
                blips[#blips + 1] = ZEX.CreateBlip({ name = d.label, coords = at, color = 1 })
            else
                point.text = d.text
                point.condition = function() return service() == p.kind end
                point.action = function() request('locker', { point = p.id }) end
            end
            points[#points + 1] = ZEX.AddPoint(point)
        end
    end
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('ngrp_secours:ready')
end)

AddEventHandler('zex:onDeath', close)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    clear()
    for _, id in ipairs(targets) do ZEX.RemoveTarget(id) end
end)

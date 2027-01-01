-- NGRP Garage : côté joueur.
local garages, points, blips = {}, {}, {}
local opened, current, working = false, nil, false

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_garage:api', action, data or {}) or { ok = false, err = 'Le garage ne répond pas.' }
end

local function say(r)
    if r.ok then
        if r.msg then ZEX.Notify(r.msg, 'success') end
    else
        ZEX.Notify(r.err or 'Action impossible.', 'error')
    end
end

local function show(message)
    opened = true
    SetNuiFocus(true, true)
    SendNUIMessage(message)
end

local function close()
    if not opened then return end
    opened = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'hide' })
end

local function netOf(veh)
    if ZexM and ZexM.GetVehicleNetworkId then return ZexM.GetVehicleNetworkId(veh) or 0 end
    return NetworkGetNetworkIdFromEntity and NetworkGetNetworkIdFromEntity(veh) or 0
end

-- Sortie d'un véhicule -------------------------------------------------------------------------

-- Une apparence toute prête (« ..._preset1 ») se demande par son nom ; un modèle, par son empreinte.
local function loadModel(name)
    if name:match('_preset%d*$') then
        RequestModel(name)
        return name
    end
    local hash = GetHashKey(name)
    if IsModelInCdimage(hash) == false or IsModelAVehicle(hash) == false then return nil, 'Modèle inconnu : ' .. name end
    RequestModel(hash)
    for _ = 1, 500 do   -- 25 secondes au plus
        if HasModelLoaded(hash) then return hash end
        Wait(50)
    end
    return nil, 'Le modèle ne se charge pas.'
end

local function create(o)
    local model, why = loadModel(o.model)
    if not model then return nil, why end
    local veh = CreateVehicle(model, o.x, o.y, o.z, o.h, true, false)
    SetModelAsNoLongerNeeded(model)
    if not veh or veh == 0 then return nil, 'Le véhicule n’a pas pu être créé.' end
    SetVehicleOnGroundProperly(veh)
    if SetVehicleNumberPlateText then SetVehicleNumberPlateText(veh, o.plate) end
    if o.body and SetVehicleBodyHealth then SetVehicleBodyHealth(veh, o.body + 0.0) end
    if o.engine and SetVehicleEngineHealth then SetVehicleEngineHealth(veh, o.engine + 0.0) end
    if o.colour and SetVehicleCustomPrimaryColour then
        SetVehicleCustomPrimaryColour(veh, o.colour[1], o.colour[2], o.colour[3])
        SetVehicleCustomSecondaryColour(veh, o.colour[1], o.colour[2], o.colour[3])
    end
    SetPedIntoVehicle(PlayerPedId(), veh, -1)
    return veh
end

local function spawn(o)
    local veh, why = create(o)
    if not veh then
        api('spawned', { net = false })
        return ZEX.Notify(why, 'error')
    end
    local net = 0
    for _ = 1, 50 do
        net = netOf(veh)
        if net ~= 0 then break end
        Wait(100)
    end
    local r = api('spawned', { net = net })
    if not r.ok then DeleteVehicle(veh) end
    say(r)
end

-- Une action à la fois, dans un fil.
local function act(action, data, closing)
    if working then return end
    working = true
    CreateThread(function()
        local r = api(action, data)
        if closing then close() end
        if r.spawn then spawn(r.spawn) else say(r) end
        if r.ui and opened then SendNUIMessage(r.ui) end
        working = false
    end)
end

local function openGarage(id)
    if opened or working then return end
    working = true
    CreateThread(function()
        local r = api('open', { garage = id })
        working = false
        if not r.ok then return say(r) end
        current = id
        show(r.ui)
    end)
end

-- Rangement au volant --------------------------------------------------------------------------

local function store(id, veh)
    if working then return end
    working = true
    CreateThread(function()
        local data = { garage = id, net = netOf(veh),
            body = GetVehicleBodyHealth and GetVehicleBodyHealth(veh) or nil,
            engine = GetVehicleEngineHealth and GetVehicleEngineHealth(veh) or nil }
        TaskLeaveVehicle(PlayerPedId(), veh, 0)
        Wait(1800)
        say(api('store', data))
        working = false
    end)
end

CreateThread(function()
    local shown = false
    while true do
        local wait, near, veh = 800, nil, 0
        local ped = PlayerPedId()
        if not opened and not working and IsPedInAnyVehicle(ped, false) then
            veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped then
                local me = GetEntityCoords(ped)
                for _, g in ipairs(garages) do
                    if g.type ~= 'impound' and #(me - vector3(g.x, g.y, g.z)) <= Config.StoreDistance - 2.0 then near = g break end
                end
            end
        end
        if near then
            wait = 0
            if not shown then shown = true ZEX.ShowPrompt({ key = 38, text = 'Ranger le véhicule', vehicle = true }) end
            if IsControlJustPressed(0, 38) then store(near.id, veh) end
        elseif shown then
            shown = false
            ZEX.HidePrompt()
        end
        Wait(wait)
    end
end)

-- Points d'accès et carte ----------------------------------------------------------------------

local function blip(g)
    local colour = Config.Blips[g.type]
    if not colour or not AddBlipForCoord then return end
    local b = AddBlipForCoord(g.x, g.y, g.z)
    pcall(function()
        SetBlipColour(b, colour)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(g.type == 'impound' and 'Fourrière' or 'Garage')
        EndTextCommandSetBlipName(b)
    end)
    blips[#blips + 1] = b
end

RegisterNetEvent('ngrp_garage:garages', function(list)
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    points, blips, garages = {}, {}, list or {}
    for _, g in ipairs(garages) do
        points[#points + 1] = ZEX.AddPoint({ coords = vector3(g.x, g.y, g.z), text = g.name, icon = 'car',
            distance = Config.AccessDistance, action = function() openGarage(g.id) end })
        blip(g)
    end
end)

CreateThread(function()
    Wait(1000)
    TriggerServerEvent('ngrp_garage:ready')
end)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    for _, b in ipairs(blips) do RemoveBlip(b) end
end)

-- Fourrière (forces de l'ordre) ----------------------------------------------------------------

RegisterCommand('fourriere', function()
    if opened or working then return end
    CreateThread(function()
        local ped = PlayerPedId()
        local me, best, far = GetEntityCoords(ped), nil, 6.0
        for _, v in ipairs(GetGamePool('CVehicle') or {}) do
            local d = #(GetEntityCoords(v) - me)
            if d < far then best, far = v, d end
        end
        if not best then return ZEX.Notify('Aucun véhicule à proximité.', 'error') end
        local net = netOf(best)
        local r = api('poundInfo', { net = net })
        if not r.ok then return say(r) end
        show({ type = 'openPoliceImpound', plate = r.plate, model = r.model, netId = net, defaultCost = r.cost })
    end)
end, false)

-- Interface ------------------------------------------------------------------------------------

local function on(name, run)
    RegisterNUICallback(name, function(data, cb)
        cb('ok')
        run(data or {})
    end)
end

-- Gestion des garages (staff) : le serveur vérifie le rang à chaque action.
RegisterCommand('garage_admin', function()
    if opened or working then return end
    CreateThread(function()
        local r = api('admin', { op = 'list' })
        if not r.ok then return say(r) end
        show(r.ui)
    end)
end, false)

on('close', close)
on('admin', function(d) act('admin', d) end)
on('retrieveVehicle', function(d) act('retrieve', { garage = current, plate = d.plate }, true) end)
on('recallVehicle', function(d) act('recall', { garage = current, plate = d.plate }) end)
on('retrieveImpounded', function(d) act('release', { garage = current, plate = d.plate, agent = d.asAgent == true }, true) end)
on('retrieveJobCatalogVehicle', function(d) act('service', { garage = current, entry = d.entryId }, true) end)
on('renameVehicle', function(d) act('rename', { plate = d.plate, label = d.customLabel }) end)
on('policeImpound', function(d)
    act('pound', { net = d.netId, cost = d.cost, duration = d.duration, unlimited = d.unlimited, jobOnly = d.jobOnly }, true)
end)

local function keys(plate)
    CreateThread(function()
        local r = api('keys', { plate = plate })
        if not r.ok then return say(r) end
        if opened then SendNUIMessage({ type = 'playerList', plate = plate, players = r.players, keyHolders = r.keyHolders }) end
    end)
end

on('requestPlayerList', function(d) keys(d.plate) end)
on('giveKeys', function(d)
    CreateThread(function()
        say(api('giveKeys', { plate = d.plate, target = d.targetId }))
        keys(d.plate)
    end)
end)
on('revokeKeys', function(d)
    CreateThread(function()
        say(api('revokeKeys', { plate = d.plate, sharedWith = d.sharedWith }))
        keys(d.plate)
    end)
end)

-- NGRP Concessionnaire : côté joueur.
local dealers, points, blips, expoCars = {}, {}, {}, {}
local opened, working, testing = false, false, false
local preview, token = nil, 0

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_concession:api', action, data or {}) or { ok = false, err = 'La concession ne répond pas.' }
end

local function say(r)
    if not r.ok then return ZEX.Notify(r.err or 'Action impossible.', 'error') end
    if r.msg then ZEX.Notify(r.msg, 'success') end
end

local function netOf(veh)
    if ZexM and ZexM.GetVehicleNetworkId then return ZexM.GetVehicleNetworkId(veh) or 0 end
    return NetworkGetNetworkIdFromEntity and NetworkGetNetworkIdFromEntity(veh) or 0
end

-- Véhicules --------------------------------------------------------------------------------------

-- Une apparence toute prête (« ..._preset1 ») se demande par son nom ; un modèle, par son empreinte.
local function isPreset(name) return name:match('_preset%d*$') ~= nil end

local function loadModel(name)
    if isPreset(name) then
        RequestModel(name)
        return name
    end
    local hash = GetHashKey(name)
    if IsModelInCdimage(hash) == false or IsModelAVehicle(hash) == false then return nil end
    RequestModel(hash)
    for _ = 1, 500 do   -- 15 secondes au plus
        if HasModelLoaded(hash) then return hash end
        Wait(30)
    end
    return nil
end

local function paint(veh, c)
    if not c then return end
    if SetVehicleCustomPrimaryColour then SetVehicleCustomPrimaryColour(veh, c[1], c[2], c[3]) end
    if SetVehicleCustomSecondaryColour then SetVehicleCustomSecondaryColour(veh, c[1], c[2], c[3]) end
end

local function erase(veh)
    if veh and DoesEntityExist(veh) then DeleteEntity(veh) end
end

-- Un véhicule visible de ce joueur seulement, figé : showroom et expositions.
local function localCar(model, x, y, z, h, colour)
    local veh = CreateVehicle(model, x, y, z - 0.5, h + 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if not veh or veh == 0 then return nil end
    paint(veh, colour)
    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)
    if SetVehicleDoorsLocked then SetVehicleDoorsLocked(veh, 2) end
    if SetEntityInvincible then SetEntityInvincible(veh, true) end
    return veh
end

-- Un vrai véhicule, avec le joueur au volant : livraison et essai.
local function drive(o)
    local model = loadModel(o.model)
    if not model then return nil, 'Modèle inconnu : ' .. o.model end
    local veh = CreateVehicle(model, o.x, o.y, o.z - 0.5, o.h + 0.0, true, false)
    SetModelAsNoLongerNeeded(model)
    if not veh or veh == 0 then return nil, 'Le véhicule n’a pas pu être créé.' end
    SetVehicleOnGroundProperly(veh)
    if SetVehicleNumberPlateText then SetVehicleNumberPlateText(veh, o.plate) end
    paint(veh, o.colour)
    SetPedIntoVehicle(PlayerPedId(), veh, -1)
    local net = 0
    for _ = 1, 50 do
        net = netOf(veh)
        if net ~= 0 then break end
        Wait(100)
    end
    return veh, nil, net
end

local function deliver(o)
    local veh, why, net = drive(o)
    if not veh then
        api('spawned', { net = false })
        return ZEX.Notify(why .. ' Le véhicule est au garage.', 'error')
    end
    local r = api('spawned', { net = net })
    if not r.ok then erase(veh) end
    say(r)
end

local function testDrive(o)
    local veh, why, net = drive(o)
    if not veh then
        api('testStarted', { net = false })
        return ZEX.Notify(why, 'error')
    end
    local r = api('testStarted', { net = net })
    say(r)
    if not r.ok then return erase(veh) end

    testing = true
    SendNUIMessage({ type = 'timer', seconds = o.seconds })
    local start = GetGameTimer()
    while GetGameTimer() - start < o.seconds * 1000 and DoesEntityExist(veh) do
        Wait(500)
        if GetGameTimer() - start > 4000 and GetVehiclePedIsIn(PlayerPedId(), false) ~= veh then break end
    end
    SendNUIMessage({ type = 'timerEnd' })
    local ended = api('testEnd')
    erase(veh)
    if ended.back then SetEntityCoords(PlayerPedId(), ended.back.x, ended.back.y, ended.back.z - 1.0, false, false, false, false) end
    testing = false
    say(ended)
end

-- Aperçu du showroom -----------------------------------------------------------------------------

local function forward(heading)
    local r = math.rad(heading)
    return -math.sin(r), math.cos(r)
end

local function stopPreview()
    token = token + 1
    if not preview then return end
    erase(preview.veh)
    RenderScriptCams(false, true, 400, true, true)
    DestroyCam(preview.cam, false)
    local ped = PlayerPedId()
    SetEntityVisible(ped, true, false)
    FreezeEntityPosition(ped, false)
    preview = nil
end

local function startPreview(d)
    stopPreview()
    local spot = d.points.preview
    if not spot then
        local s = d.points.showroom
        local x, y = forward(s.h)
        spot = { x = s.x + x * 5.0, y = s.y + y * 5.0, z = s.z, h = s.h + 90.0 }
    end
    local fx, fy = forward(spot.h + 40.0)
    local cx, cy = spot.x + fx * 6.5, spot.y + fy * 6.5
    local vx, vy = -fx, -fy
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, cx, cy, spot.z + 0.8)
    -- On vise à droite de la voiture : elle apparaît à gauche, à côté de la fiche.
    PointCamAtCoord(cam, spot.x + vy * 1.8, spot.y - vx * 1.8, spot.z - 0.5)
    SetCamFov(cam, 45.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, true)
    local ped = PlayerPedId()
    SetEntityVisible(ped, false, false)
    FreezeEntityPosition(ped, true)
    preview = { cam = cam, spot = spot, heading = spot.h }
end

local function showModel(name, colour)
    if not preview then return end
    token = token + 1
    local mine = token
    CreateThread(function()
        local model = loadModel(name)
        if mine ~= token or not preview then return end
        erase(preview.veh)
        preview.veh = nil
        if not model then return ZEX.Notify('Modèle inconnu : ' .. name, 'error') end
        local s = preview.spot
        preview.veh = localCar(model, s.x, s.y, s.z, preview.heading, colour)
    end)
end

-- Fenêtre ----------------------------------------------------------------------------------------

local function show(ui)
    opened = true
    SetNuiFocus(true, true)
    SendNUIMessage(ui)
end

local function close()
    stopPreview()
    if not opened then return end
    opened = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'hide' })
end

local function dealerById(id)
    for _, d in ipairs(dealers) do
        if d.id == id then return d end
    end
end

local function open(id, kind)
    if opened or working or testing then return end
    working = true
    CreateThread(function()
        local r = api('open', { dealer = id, kind = kind })
        working = false
        if not r.ok then return say(r) end
        if kind == 'showroom' then
            local d = dealerById(id)
            if d then startPreview(d) end
        end
        show(r.ui)
    end)
end

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    close()
end)

RegisterNUICallback('preview', function(data, cb)
    cb('ok')
    showModel(data.model, data.colour)
end)

RegisterNUICallback('rotate', function(data, cb)
    cb('ok')
    if preview and preview.veh then
        preview.heading = preview.heading + (data.d or 1) * 30.0
        SetEntityHeading(preview.veh, preview.heading % 360.0)
    end
end)

RegisterNUICallback('api', function(body, cb)
    CreateThread(function()
        local data = body.data or {}
        data.h = GetEntityHeading(PlayerPedId())
        -- Seul le jeu sait si un modèle existe : un modèle inconnu n'entre pas au catalogue.
        if body.action == 'admin' and data.op == 'addVehicle' then
            local model = tostring(data.model or ''):lower()
            if not isPreset(model) and IsModelInCdimage(GetHashKey(model)) == false then
                local r = { ok = false, err = 'Modèle inconnu : ' .. model }
                cb(r)
                return say(r)
            end
        end
        local r = api(body.action, data)
        cb(r)
        if r.spawn or r.test then close() end
        say(r)
        if r.spawn then deliver(r.spawn) elseif r.test then testDrive(r.test) end
    end)
end)

RegisterNetEvent('ngrp_concession:contract', function(ui)
    close()
    show(ui)
end)

local function command(action, data, check)
    if opened or working or testing then return end
    working = true
    CreateThread(function()
        local r = api(action, data)
        working = false
        if not r.ok then return say(r) end
        show(r.ui)
    end)
end

-- Staff : créer et régler les concessions.
RegisterCommand('concession', function() command('admin', { op = 'list' }) end, false)
RegisterCommand('vendrevehicule', function() command('contract', {}) end, false)

-- Patron ou staff : la gestion, là où l'on veut exposer un véhicule.
RegisterCommand('expo', function()
    local me, best, far = GetEntityCoords(PlayerPedId()), nil, 60.0
    for _, d in ipairs(dealers) do
        local s = d.points.showroom
        local range = #(me - vector3(s.x, s.y, s.z))
        if range < far then best, far = d, range end
    end
    if not best then return ZEX.Notify('Aucune concession à proximité.', 'error') end
    open(best.id, 'management')
end, false)

-- Points, carte et expositions -------------------------------------------------------------------

local KINDS = { showroom = 'Véhicules', management = 'Gestion', resell = 'Revendre', finance = 'Caisse' }

local function clearExpos()
    for key, veh in pairs(expoCars) do
        erase(veh)
        expoCars[key] = nil
    end
end

local function blip(d)
    if not d.blip or not AddBlipForCoord then return end
    local s = d.points.showroom
    local b = AddBlipForCoord(s.x, s.y, s.z)
    pcall(function()
        SetBlipColour(b, 8)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(d.label)
        EndTextCommandSetBlipName(b)
    end)
    blips[#blips + 1] = b
end

RegisterNetEvent('ngrp_concession:dealers', function(list)
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    clearExpos()
    points, blips, dealers = {}, {}, list or {}
    for _, d in ipairs(dealers) do
        for kind, label in pairs(KINDS) do
            local p = d.points[kind]
            if p and (kind ~= 'resell' or d.resell) then
                points[#points + 1] = ZEX.AddPoint({ coords = vector3(p.x, p.y, p.z), text = d.label .. ' : ' .. label, icon = 'car',
                    distance = Config.AccessDistance, action = function() open(d.id, kind) end })
            end
        end
        blip(d)
    end
end)

CreateThread(function()
    while true do
        Wait(1500)
        local me, keep = GetEntityCoords(PlayerPedId()), {}
        for _, d in ipairs(dealers) do
            for i, e in ipairs(d.expos or {}) do
                local key = ('%s:%s:%s'):format(d.id, i, e.model)
                if #(me - vector3(e.x, e.y, e.z)) < 70.0 then
                    keep[key] = true
                    if not expoCars[key] then
                        local model = loadModel(e.model)
                        if model then expoCars[key] = localCar(model, e.x, e.y, e.z, e.h, e.colour) end
                    end
                end
            end
        end
        for key, veh in pairs(expoCars) do
            if not keep[key] then
                erase(veh)
                expoCars[key] = nil
            end
        end
    end
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('ngrp_concession:ready')
end)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    clearExpos()
    for _, b in ipairs(blips) do RemoveBlip(b) end
end)

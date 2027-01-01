-- NGRP Intérim : l'employeur, la mission, le suivi à l'écran.
local sites, points, blips, peds = {}, {}, {}, {}
local opened, working = false, false
local mission = nil      -- { site, total, step, loaded, box }

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_interim:api', action, data or {}) or { ok = false, err = 'L’agence ne répond pas.' }
end

local function say(r)
    if not r.ok then return ZEX.Notify(r.err or 'Action impossible.', 'error') end
    if r.msg then ZEX.Notify(r.msg, 'success') end
end

local function siteById(id)
    for _, s in ipairs(sites) do
        if s.id == id then return s end
    end
end

local function templateOf(s) return Config.Templates[s.template] end

-- Gestes et objets : chaque appel est protégé, un nom inconnu du jeu ne bloque rien.

local function loadModel(name)
    local model = GetHashKey(name)
    if IsModelInCdimage(model) == false then return nil end
    local stop = GetGameTimer() + 2000
    RequestModel(model)
    while not HasModelLoaded(model) do
        if GetGameTimer() > stop then return nil end
        Wait(25)
    end
    return model
end

local function dropBox()
    if not mission or not mission.box then return end
    pcall(DeleteEntity, mission.box)
    mission.box = nil
    pcall(ClearPedTasks, PlayerPedId())
end

local function takeBox(carry)
    pcall(function()
        local model = loadModel(carry.prop)
        if not model or not mission then return end
        local ped = PlayerPedId()
        local c = GetEntityCoords(ped)
        mission.box = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
        AttachEntityToEntity(mission.box, ped, GetPedBoneIndex(ped, carry.bone), 0.0, -0.1, -0.15, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
    end)
end

-- Suivi ------------------------------------------------------------------------------------------

local function target()
    local s = mission and siteById(mission.site)
    if not s then return nil end
    local t = templateOf(s)
    if t.kind == 'carry' then
        if mission.loaded then return s.drop, t.drop, 'Apportez le colis au dépôt', s, t end
        return s.pickup, t.pickup, 'Allez chercher un colis', s, t
    end
    return s.points[mission.step + 1], t.action, 'Suivez le GPS jusqu’au point', s, t
end

local function refresh()
    local at, _, objective, s = target()
    if not at then return end
    pcall(SetNewWaypoint, at.x, at.y)
    SendNUIMessage({ type = 'hud', label = s.label, objective = objective, step = mission.step, total = mission.total })
end

local function stop()
    if not mission then return end
    dropBox()
    mission = nil
    pcall(SetWaypointOff)
    ZEX.HidePrompt()
    SendNUIMessage({ type = 'hudEnd' })
end

local function abandon()
    if not mission then return ZEX.Notify('Aucun boulot en cours.', 'error') end
    CreateThread(function()
        local r = api('abandon')
        stop()
        say(r)
    end)
end

RegisterCommand('interim_stop', abandon, false)

-- L'action sur place : le personnage travaille, puis le serveur valide l'étape.
local function work(label, t)
    local ped = PlayerPedId()
    local quick = t.kind == 'carry' and mission.loaded
    local seconds = quick and 1 or t.time
    ZEX.HidePrompt()
    FreezeEntityPosition(ped, true)
    if not quick and t.scenarios then
        pcall(TaskStartScenarioInPlace, ped, t.scenarios[math.random(#t.scenarios)], 0, true)
    end
    SendNUIMessage({ type = 'progress', label = label, seconds = seconds })
    local ends, cancelled = GetGameTimer() + seconds * 1000, false
    while GetGameTimer() < ends and mission do
        Wait(0)
        if IsControlJustPressed(0, Config.CancelKey) or IsEntityDead(ped) then cancelled = true break end
    end
    SendNUIMessage({ type = 'progressEnd' })
    FreezeEntityPosition(ped, false)
    if not quick then pcall(ClearPedTasks, ped) end
    if not mission then return end
    if cancelled then
        Wait(300)   -- la même touche ne doit pas aussi abandonner le boulot
        return ZEX.Notify('Action interrompue.', 'error')
    end

    local r = api('step')
    if not mission then return end
    if r.stop then stop() return say(r) end
    if not r.ok then return say(r) end
    if t.messages then ZEX.Notify(t.messages[math.random(#t.messages)], 'info') end
    if r.finished then stop() return say(r) end
    mission.step, mission.loaded = r.step, r.loaded
    if t.carry then
        if mission.loaded then takeBox(t.carry) else dropBox() end
    end
    refresh()
end

local function run()
    CreateThread(function()
        local shown = false
        while mission do
            local at, label, _, _, t = target()
            if not at then
                api('abandon')
                stop()
                ZEX.Notify('Ce chantier a été fermé.', 'error')
                break
            end
            local me = GetEntityCoords(PlayerPedId())
            local range = #(me - vector3(at.x, at.y, at.z))
            if range < 60.0 then
                pcall(DrawMarker, 1, at.x, at.y, at.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, Config.PointRadius, Config.PointRadius, 0.45,
                    255, 79, 163, 130, false, false, 2, false, nil, nil, false)
            end
            if range <= Config.PointRadius and not IsPedInAnyVehicle(PlayerPedId(), false) then
                if not shown then shown = true ZEX.ShowPrompt(38, label) end
                if IsControlJustPressed(0, 38) and not IsNuiFocused() then
                    shown = false
                    work(label, t)
                end
            elseif shown then
                shown = false
                ZEX.HidePrompt()
            end
            if IsControlJustPressed(0, Config.CancelKey) and not IsNuiFocused() then abandon() Wait(1000) end
            Wait(0)
        end
    end)
end

-- Fenêtre ----------------------------------------------------------------------------------------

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
        if not r.ok then return say(r) end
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
        local data = body.data or {}
        data.h = GetEntityHeading(PlayerPedId())
        local r = api(body.action, data)
        cb(r)
        say(r)
        if r.mission then
            close()
            mission = { site = r.mission.site, total = r.mission.total, step = 0, loaded = false }
            refresh()
            run()
        elseif r.stop then
            close()
            stop()
        end
    end)
end)

-- Staff : placer les employeurs et les lieux de travail.
RegisterCommand('interim', function() request('admin', { op = 'list' }) end, false)

-- Employeurs ---------------------------------------------------------------------------------------

local function removePed(id)
    if not peds[id] then return end
    pcall(DeleteEntity, peds[id])
    peds[id] = nil
end

local function clear()
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do ZEX.RemoveBlip(b) end
    for id in pairs(peds) do removePed(id) end
    points, blips = {}, {}
end

RegisterNetEvent('ngrp_interim:sites', function(list)
    clear()
    sites = list or {}
    for _, s in ipairs(sites) do
        local e = s.employer
        local at = vector3(e.x, e.y, e.z)
        points[#points + 1] = ZEX.AddPoint({ coords = at, text = s.label .. ' : Parler au responsable', icon = 'person',
            distance = Config.AccessDistance, action = function() request('open', { site = s.id }) end })
        local ok, b = pcall(ZEX.CreateBlip, { name = 'Intérim : ' .. s.label, coords = at, color = Config.BlipColour, shortRange = true })
        if ok and b then blips[#blips + 1] = b end
    end
end)

-- Le responsable n'apparaît que de près, et seulement si le jeu connaît son modèle.
CreateThread(function()
    while true do
        Wait(1500)
        local me, keep = GetEntityCoords(PlayerPedId()), {}
        for _, s in ipairs(sites) do
            local e = s.employer
            if #(me - vector3(e.x, e.y, e.z)) < 60.0 then
                keep[s.id] = true
                if not peds[s.id] then
                    pcall(function()
                        local model = loadModel(templateOf(s).ped)
                        if not model then return end
                        local ped = CreatePed(4, model, e.x, e.y, e.z - 1.0, e.h or 0.0, false, false)
                        SetEntityInvincible(ped, true)
                        SetBlockingOfNonTemporaryEvents(ped, true)
                        FreezeEntityPosition(ped, true)
                        peds[s.id] = ped
                    end)
                end
            end
        end
        for id in pairs(peds) do
            if not keep[id] then removePed(id) end
        end
    end
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('ngrp_interim:ready')
end)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    stop()
    clear()
end)

-- Ce que le panel attendait d'ox_lib et de FiveM, dit à ZexM.

-- Une native absente ne doit pas arrêter le panel : elle ne fait rien, et F8 la nomme une fois.
local NATIVES = [[AddExplosion AddStateBagChangeHandler ApplyForceToEntity BeginTextCommandDisplayText ClearPedBloodDamage ClearPedProp
DoScreenFadeOut DrawRect EndTextCommandDisplayText GetAllVehicleModels GetEntityArchetypeName GetFrameTime GetGameplayCamRot
GetInteriorFromEntity GetLabelText GetMakeNameFromVehicleModel GetNameOfZone GetNumberOfPedDrawableVariations
GetNumberOfPedPropDrawableVariations GetNumberOfPedPropTextureVariations GetNumberOfPedTextureVariations GetNumVehicleMods
GetPedDrawableVariation GetPedPaletteVariation GetPedPropIndex GetPedPropTextureIndex GetPedTextureVariation GetStreetNameAtCoord
GetStreetNameFromHashKey GetVehicleBodyHealth GetVehicleClass GetVehicleClassFromName GetVehicleNumberPlateText IsModelAPed
NetworkDoesNetworkIdExist NetworkGetEntityFromNetworkId NetworkGetNetworkIdFromEntity NetworkGetPlayerIndexFromPed
NetworkHasControlOfEntity NetworkIsSessionStarted NetworkRequestControlOfEntity NetworkSetInSpectatorMode PlaySoundFrontend
RequestCollisionAtCoord ResetEntityAlpha ResetPedVisibleDamage RestorePlayerStamina SetBlipCoords SetBlipRotation SetBlipScale
SetEntityAlpha SetEntityAsMissionEntity SetEntityCanBeDamaged SetEntityLocallyVisible SetEveryoneIgnorePlayer
SetLocalPlayerVisibleLocally SetMinimapInSpectatorMode SetNightvision SetPedComponentVariation SetPedCurrentWeaponVisible
SetPedDefaultComponentVariation SetPedPropIndex SetPedToRagdoll SetPlayerInvincible SetPlayerModel SetPoliceIgnorePlayer
SetRunSprintMultiplierForPlayer SetSeethrough SetSuperJumpThisFrame SetSwimMultiplierForPlayer SetTextCentre SetTextColour
SetTextFont SetTextOutline SetTextScale SetVehicleBodyHealth SetVehicleDeformationFixed SetVehicleDirtLevel SetVehicleDoorsLocked
SetVehicleDoorsLockedForAllPlayers SetVehicleEngineHealth SetVehicleEngineOn SetVehicleFuelLevel SetVehicleHasBeenOwnedByPlayer
SetVehicleMod SetVehicleModKit SetVehicleNumberPlateText SetVehiclePetrolTankHealth SetVehicleTyreBurst SetVehicleTyreFixed
SetVehicleUndriveable GetVehicleHandlingFloat SetVehicleHandlingFloat ModifyVehicleTopSpeed ShowHeadingIndicatorOnBlip StartEntityFire StopEntityFire TaskLeaveAnyVehicle TaskLeaveVehicle
ToggleVehicleMod WashDecalsFromVehicle World3dToScreen2d]]
local absent = {}
for name in NATIVES:gmatch('%S+') do
    if _G[name] == nil then
        absent[#absent + 1] = name
        local said = false
        _G[name] = function()
            if not said then said = true print(('^3[ngrp_panel] native absente de ZexM : %s^0'):format(name)) end
            return nil
        end
    end
end
if #absent > 0 then print(('^3[ngrp_panel] %d native(s) absente(s) : %s^0'):format(#absent, table.concat(absent, ' '))) end

local function notify(title, message)
    TriggerEvent('aa_admin:notify', { title = title, message = message, type = 'info', duration = 10000 })
end

local waiting, last = {}, 0
RegisterNetEvent('ngrp_panel:answer', function(id, ok, result)
    local answer = waiting[id]
    if not answer then return end
    waiting[id] = nil
    answer:resolve({ ok, result })
end)

local function ask(name, _, ...)
    last = last + 1
    local id, answer = last, promise.new()
    waiting[id] = answer
    SetTimeout(15000, function()
        if waiting[id] then waiting[id] = nil answer:resolve({ false }) end
    end)
    TriggerServerEvent('ngrp_panel:call', id, name, ...)
    local r = Citizen.Await(answer)
    if not r[1] then error('pas de réponse du serveur') end
    return r[2]
end

-- Les fenêtres d'ox_lib : celles de l'interface du panel.
local dialogs, lastDialog = {}, 0
local function dialog(o)
    if IsNuiFocused() and not AA.Panel.open then return nil end
    lastDialog = lastDialog + 1
    local id, answer = lastDialog, promise.new()
    dialogs[id] = answer
    o.action, o.id = 'zexDialog', id
    SetNuiFocus(true, true)
    SendNUIMessage(o)
    return Citizen.Await(answer)
end
RegisterNUICallback('zexDialog', function(d, reply)
    reply({ ok = true })
    local answer = dialogs[d.id]
    if not answer then return end
    dialogs[d.id] = nil
    if not AA.Panel.open then SetNuiFocus(false, false) end
    answer:resolve(d.result)
end)

-- Le menu d'ox_target : les choix de zex_target (sans sous-menu).
local targets = {}
local function addTarget(kind, options)
    for _, o in ipairs(options) do
        if not o.openMenu then
            targets[o.name] = ZEX.AddTarget({ type = kind }, {
                text = 'Staff : ' .. o.label,
                distance = o.distance,
                condition = o.canInteract and function() return o.canInteract() end,
                action = function(t) o.onSelect({ entity = t.entity, serverId = t.player }) end,
            })
        end
    end
end
local function removeTarget(names)
    for _, name in ipairs(names) do
        if targets[name] then ZEX.RemoveTarget(targets[name]) targets[name] = nil end
    end
end
OxTarget = {
    addGlobalVehicle = function(_, options) addTarget('vehicle', options) end,
    addGlobalPlayer = function(_, options) addTarget('player', options) end,
    removeGlobalVehicle = function(_, names) removeTarget(names) end,
    removeGlobalPlayer = function(_, names) removeTarget(names) end,
}

-- lib.onCache : le véhicule et le siège, regardés deux fois par seconde.
local watched = { vehicle = {}, seat = {} }
CreateThread(function()
    local vehicle, seat = false, -2
    while true do
        Wait(500)
        local ped = PlayerPedId()
        local v = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or false
        local s = -2
        if v then
            if v == vehicle and GetPedInVehicleSeat(v, seat) == ped then s = seat
            else for i = -1, 7 do if GetPedInVehicleSeat(v, i) == ped then s = i break end end end
        end
        if v ~= vehicle then vehicle = v for _, fn in ipairs(watched.vehicle) do pcall(fn, v) end end
        if s ~= seat then seat = s for _, fn in ipairs(watched.seat) do pcall(fn, s) end end
    end
end)

local textShown
lib = {
    callback = { await = ask },
    showTextUI = function(text)
        if textShown ~= text then textShown = text notify('Staff', text) end
    end,
    hideTextUI = function() textShown = nil end,
    onCache = function(key, fn) if watched[key] then watched[key][#watched[key] + 1] = fn end end,
    alertDialog = function(o)
        local r = dialog({ title = o.header, text = o.content, cancel = o.cancel == true, confirm = o.labels and o.labels.confirm or 'OK' })
        return r and 'confirm' or 'cancel'
    end,
    inputDialog = function(title, fields)
        local list = {}
        for i, f in ipairs(fields) do
            list[i] = { name = 'v' .. i, label = f.label, type = f.type ~= 'input' and f.type or nil, options = f.options, required = f.required, value = f.default, max = f.max }
        end
        local r = dialog({ title = title, fields = list, cancel = true, confirm = 'Valider' })
        if type(r) ~= 'table' then return nil end
        local values = {}
        for i = 1, #fields do values[i] = r['v' .. i] end
        return values
    end,
    setClipboard = function(text) print('[ngrp_panel] ' .. tostring(text)) notify('Copié dans F8', tostring(text)) end,
    requestModel = function(model, timeout)
        RequestModel(model)
        local stop = GetGameTimer() + (timeout or 10000)
        while not HasModelLoaded(model) do
            if GetGameTimer() > stop then error('modèle introuvable') end
            Wait(0)
        end
        return model
    end,
    getClosestVehicle = function(coords, maxDistance)
        local best, bestDistance
        for _, veh in ipairs(GetGamePool and GetGamePool('CVehicle') or {}) do
            local d = #(GetEntityCoords(veh) - coords)
            if d <= (maxDistance or 6.0) and (not bestDistance or d < bestDistance) then best, bestDistance = veh, d end
        end
        return best
    end,
    getVehicleProperties = function(veh)
        return { model = GetEntityModel(veh), plate = GetVehicleNumberPlateText(veh) }
    end,
}

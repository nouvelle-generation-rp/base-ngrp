-- Spectate (façon txAdmin : mode spectateur + staff caché sous la cible)

local spectating = false
local transition = false
local targetPed, targetServerId
local returnCoords, returnHeading
local resumeNoclip, resumeInvisible = false, false

local EXIT_CONTROL = 194 -- Retour arrière
local FADE_MS = 400

local function under(c)
    return vec3(c.x, c.y, c.z - 15.0)
end

local function hidePed(enabled)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, enabled)
    SetEntityVisible(ped, not enabled, false)
    SetEntityCollision(ped, not enabled, not enabled)
    SetEntityInvincible(ped, enabled or (StaffTools and StaffTools.IsActive('godmode')) or false)
end

local function fadeOut()
    DoScreenFadeOut(FADE_MS)
    local deadline = GetGameTimer() + 2000
    while not IsScreenFadedOut() and GetGameTimer() < deadline do Wait(5) end
end

local function fadeIn()
    DoScreenFadeIn(FADE_MS)
end

local function teleportLoaded(c)
    local ped = PlayerPedId()
    RequestCollisionAtCoord(c.x, c.y, c.z)
    SetEntityCoords(ped, c.x, c.y, c.z, false, false, false, false)
    local deadline = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < deadline do Wait(5) end
end

local function stop(silent)
    if not spectating and not transition then return end
    spectating = false
    transition = true
    lib.hideTextUI()
    fadeOut()

    NetworkSetInSpectatorMode(false, PlayerPedId())
    SetMinimapInSpectatorMode(false, PlayerPedId())
    if returnCoords then teleportLoaded(returnCoords) end
    hidePed(false)
    if returnHeading then SetEntityHeading(PlayerPedId(), returnHeading) end

    targetPed, targetServerId = nil, nil
    returnCoords, returnHeading = nil, nil
    fadeIn()
    transition = false
    TriggerServerEvent('aa_admin:spectateStop')

    if resumeInvisible then StaffTools.Set('invisible', true) end
    if resumeNoclip then StaffTools.Set('noclip', true) end
    resumeNoclip, resumeInvisible = false, false
    if not silent then AA.Notify('Retour à ta position.', 'info', 'Spectate') end
end

function StartSpectate(serverId, name, coords)
    if transition then return false end
    serverId = tonumber(serverId)
    if not serverId or type(coords) ~= 'table' then return false end
    if serverId == GetPlayerServerId(PlayerId()) then return false end
    if spectating then stop(true) end

    transition = true
    local ped = PlayerPedId()
    returnCoords = GetEntityCoords(ped)
    returnHeading = GetEntityHeading(ped)

    resumeNoclip = StaffTools.IsActive('noclip')
    resumeInvisible = StaffTools.IsActive('invisible')
    if resumeNoclip then StaffTools.Set('noclip', false) end
    if resumeInvisible then StaffTools.Set('invisible', false) end

    if IsPedInAnyVehicle(ped, false) then TaskLeaveAnyVehicle(ped, 0, 16) Wait(800) end
    hidePed(true)
    fadeOut()
    teleportLoaded(under(coords))

    local player, tPed = -1, 0
    for _ = 1, 200 do
        player = GetPlayerFromServerId(serverId)
        if player ~= -1 then
            tPed = GetPlayerPed(player)
            if tPed ~= 0 then break end
        end
        Wait(50)
    end

    if player == -1 or tPed == 0 then
        transition = false
        spectating = true
        stop(true)
        AA.Notify('Joueur introuvable.', 'error', 'Spectate')
        return false
    end

    targetPed, targetServerId = tPed, serverId
    NetworkSetInSpectatorMode(true, tPed)
    SetMinimapInSpectatorMode(true, tPed)
    spectating = true
    transition = false
    fadeIn()
    lib.showTextUI(('[RETOUR ARRIÈRE] Quitter · %s (%d)'):format(name or 'Joueur', serverId), { position = 'top-center', icon = 'eye' })

    CreateThread(function()
        local id = serverId
        while spectating and targetServerId == id do
            if not DoesEntityExist(targetPed) then
                local p = GetPlayerFromServerId(id)
                local newPed = p ~= -1 and GetPlayerPed(p) or 0
                if newPed == 0 then
                    AA.Notify('Le joueur n\'est plus disponible.', 'error', 'Spectate')
                    stop(true)
                    break
                end
                targetPed = newPed
                NetworkSetInSpectatorMode(true, targetPed)
            end
            local c = under(GetEntityCoords(targetPed))
            SetEntityCoords(PlayerPedId(), c.x, c.y, c.z, false, false, false, false)
            Wait(500)
        end
    end)

    CreateThread(function()
        while spectating do
            DisableControlAction(0, EXIT_CONTROL, true)
            if IsDisabledControlJustPressed(0, EXIT_CONTROL) then stop(false) end
            Wait(0)
        end
    end)
    return true
end

function StopSpectate()
    stop(false)
end

RegisterNetEvent('aa_admin:startSpectate', function(payload)
    if type(payload) ~= 'table' then return end
    StartSpectate(payload.targetId, payload.targetName, payload.coords)
end)

RegisterNetEvent('aa_admin:dutyChanged', function(onDuty)
    if not onDuty and spectating then stop(false) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() or not spectating then return end
    lib.hideTextUI()
    NetworkSetInSpectatorMode(false, PlayerPedId())
    SetMinimapInSpectatorMode(false, PlayerPedId())
    if returnCoords then SetEntityCoords(PlayerPedId(), returnCoords.x, returnCoords.y, returnCoords.z, false, false, false, false) end
    hidePed(false)
end)

exports('IsSpectating', function() return spectating end)

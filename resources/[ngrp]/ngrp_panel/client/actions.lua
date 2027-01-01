-- Actions reçues du serveur : téléportation, soins, gel, troll, ped, messages

local function waitFade(fn, timeout)
    local deadline = GetGameTimer() + (timeout or 1000)
    while not fn() and GetGameTimer() < deadline do Wait(0) end
end

local function findGround(entity, x, y, z)
    if z then
        local found, gz = GetGroundZFor_3dCoord(x, y, z + 2.0, false)
        if found then return gz end
    end
    for height = 950.0, 0.0, -50.0 do
        RequestCollisionAtCoord(x, y, height)
        SetEntityCoordsNoOffset(entity, x, y, height, false, false, false)
        Wait(0)
        local found, gz = GetGroundZFor_3dCoord(x, y, height, false)
        if found then return gz end
    end
    return z or 100.0
end

RegisterNetEvent('aa_admin:teleport', function(x, y, z, w, ground)
    if type(x) ~= 'number' or type(y) ~= 'number' then return end
    local ped = PlayerPedId()
    local entity = ped
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then entity = veh end

    DoScreenFadeOut(200)
    waitFade(IsScreenFadedOut, 800)
    FreezeEntityPosition(entity, true)

    if ground or not z then z = findGround(entity, x, y, z) end
    RequestCollisionAtCoord(x, y, z)
    SetEntityCoordsNoOffset(entity, x, y, z, false, false, false)
    local deadline = GetGameTimer() + 2000
    while not HasCollisionLoadedAroundEntity(entity) and GetGameTimer() < deadline do Wait(0) end
    if w then SetEntityHeading(entity, w) end

    if not (StaffTools and StaffTools.IsActive('noclip')) then
        FreezeEntityPosition(entity, LocalPlayer.state.aa_frozen == true)
    end
    DoScreenFadeIn(250)
end)

local function healSelf(ped)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    ClearPedBloodDamage(ped)
    ResetPedVisibleDamage(ped)
end

RegisterNetEvent('aa_admin:action', function(kind, data)
    local ped = PlayerPedId()
    data = data or {}

    if kind == 'revive' then
        local c = GetEntityCoords(ped)
        NetworkResurrectLocalPlayer(c.x, c.y, c.z, GetEntityHeading(ped), true, false)
        ped = PlayerPedId()
        healSelf(ped)
        ClearPedTasksImmediately(ped)
        TriggerEvent('esx_ambulancejob:revive')
    elseif kind == 'heal' then
        healSelf(ped)
    elseif kind == 'kill' then
        SetEntityHealth(ped, 0)
    elseif kind == 'freeze' then
        local veh = GetVehiclePedIsIn(ped, false)
        FreezeEntityPosition(ped, data.state == true)
        if veh ~= 0 then FreezeEntityPosition(veh, data.state == true) end
        AA.Notify(data.state and 'Tu as été gelé par le staff.' or 'Tu as été dégelé.', data.state and 'warning' or 'info', 'Administration')
    elseif kind == 'armor' then
        SetPedArmour(ped, tonumber(data.value) or 100)
    elseif kind == 'unarm' then
        SetCurrentPedWeapon(ped, GetHashKey('WEAPON_UNARMED'), true)
    elseif kind == 'troll' then
        local c = GetEntityCoords(ped)
        if data.kind == 'slap' then
            SetPedToRagdoll(ped, 1500, 1500, 0, false, false, false)
            ApplyForceToEntity(ped, 1, math.random(-6, 6) + 0.0, math.random(-6, 6) + 0.0, 10.0, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
            SetEntityHealth(ped, math.max(GetEntityHealth(ped) - 5, 101))
        elseif data.kind == 'ragdoll' then
            SetPedToRagdoll(ped, 6000, 6000, 0, false, false, false)
        elseif data.kind == 'fire' then
            StartEntityFire(ped)
            SetTimeout(5000, function() StopEntityFire(PlayerPedId()) end)
        elseif data.kind == 'explode' then
            AddExplosion(c.x, c.y, c.z, 2, 1.0, true, false, 1.0)
        end
    end
end)

RegisterNetEvent('aa_admin:setPed', function(model, skin)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAPed(hash) then
        return AA.Notify('Modèle de ped inconnu.', 'error')
    end
    lib.requestModel(hash, 10000)
    SetPlayerModel(PlayerId(), hash)
    SetModelAsNoLongerNeeded(hash)
    local ped = PlayerPedId()
    SetPedDefaultComponentVariation(ped)
    if type(skin) == 'table' then
        if GetResourceState('illenium-appearance') == 'started' then
            pcall(function() exports['illenium-appearance']:setPlayerAppearance(skin) end)
        elseif GetResourceState('skinchanger') == 'started' then
            TriggerEvent('skinchanger:loadSkin', skin)
        end
    end
end)

RegisterNetEvent('aa_admin:staffMessage', function(staffName, message)
    lib.alertDialog({
        header = 'Message du staff',
        content = ('%s\n\n— %s'):format(tostring(message or ''), tostring(staffName or 'Staff')),
        centered = true,
    })
end)

-- Véhicules côté staff : sortie, réparation, nettoyage, retournement, carburant, performances, plaque

Vehicle = {}
local lastSpawned

function Vehicle.Target(maxDist)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then return veh end
    local closest = lib.getClosestVehicle(GetEntityCoords(ped), maxDist or 6.0, false)
    return closest and closest ~= 0 and closest or nil
end

-- Le niveau d'essence est tenu par le serveur (zex_fuel) : il lui faut le numéro réseau du véhicule.
local function networkId(veh)
    return ZexM and ZexM.GetVehicleNetworkId and ZexM.GetVehicleNetworkId(veh) or 0
end

-- Un véhicule sorti par le staff part le plein fait. Son numéro réseau arrive un peu après lui.
local function fillSpawned(veh)
    CreateThread(function()
        local deadline = GetGameTimer() + 8000
        while DoesEntityExist(veh) and GetGameTimer() < deadline do
            local id = networkId(veh)
            if id ~= 0 and AA.Rpc('vehicle.fuelSpawned', { netId = id }).ok then return end
            Wait(500)
        end
    end)
end

local function randomPlate()
    return ('STAFF%03d'):format(math.random(0, 999))
end

function Vehicle.Spawn(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return { ok = false, error = 'invalid_model' } end
    local loaded = pcall(lib.requestModel, hash, 10000)
    if not loaded then return { ok = false, error = 'invalid_model' } end

    local ped = PlayerPedId()
    local current = GetVehiclePedIsIn(ped, false)
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    if lastSpawned and DoesEntityExist(lastSpawned) and lastSpawned ~= current then
        local occupied = false
        for seat = -1, GetVehicleMaxNumberOfPassengers(lastSpawned) - 1 do
            if not IsVehicleSeatFree(lastSpawned, seat) then occupied = true break end
        end
        if not occupied then
            SetEntityAsMissionEntity(lastSpawned, true, true)
            DeleteVehicle(lastSpawned)
        end
    end
    if current ~= 0 and GetPedInVehicleSeat(current, -1) == ped then
        coords = GetEntityCoords(current)
        heading = GetEntityHeading(current)
        if current == lastSpawned then
            SetEntityAsMissionEntity(current, true, true)
            DeleteVehicle(current)
        else
            TaskLeaveVehicle(ped, current, 16)
        end
    end

    local veh = CreateVehicle(hash, coords.x, coords.y, coords.z + 0.3, heading, true, false)
    local deadline = GetGameTimer() + 5000
    while not DoesEntityExist(veh) and GetGameTimer() < deadline do Wait(0) end
    SetModelAsNoLongerNeeded(hash)
    if not DoesEntityExist(veh) then return { ok = false, error = 'spawn_failed' } end

    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleHasBeenOwnedByPlayer(veh, true)
    SetVehicleNumberPlateText(veh, randomPlate())
    SetVehicleOnGroundProperly(veh)
    SetVehicleDirtLevel(veh, 0.0)
    SetVehicleEngineOn(veh, true, true, false)
    SetPedIntoVehicle(ped, veh, -1)
    fillSpawned(veh)
    lastSpawned = veh
    return { ok = true }
end

local function gate(action, veh, value)
    return AA.Rpc('vehicle.local', { action = action, plate = GetVehicleNumberPlateText(veh), value = value, netId = networkId(veh) })
end

local function control(veh)
    if NetworkHasControlOfEntity(veh) then return true end
    NetworkRequestControlOfEntity(veh)
    local deadline = GetGameTimer() + 1500
    while not NetworkHasControlOfEntity(veh) and GetGameTimer() < deadline do
        Wait(0)
        NetworkRequestControlOfEntity(veh)
    end
    return NetworkHasControlOfEntity(veh)
end

Vehicle.Control = control

local function repair(veh)
    SetVehicleFixed(veh)
    SetVehicleDeformationFixed(veh)
    SetVehicleUndriveable(veh, false)
    SetVehicleEngineHealth(veh, 1000.0)
    SetVehicleBodyHealth(veh, 1000.0)
    SetVehiclePetrolTankHealth(veh, 1000.0)
    SetVehicleEngineOn(veh, true, true, false)
end

local function destroy(veh)
    for i = 0, 7 do SetVehicleTyreBurst(veh, i, true, 1000.0) end
    SetVehicleEngineHealth(veh, -4000.0)
    SetVehicleBodyHealth(veh, 0.0)
end

local LOCAL = {
    repair = repair,
    destroy = destroy,
    clean = function(veh) SetVehicleDirtLevel(veh, 0.0) WashDecalsFromVehicle(veh, 1.0) end,
    flip = function(veh)
        local rot = GetEntityRotation(veh, 2)
        SetEntityRotation(veh, 0.0, 0.0, rot.z, 2, true)
        SetVehicleOnGroundProperly(veh)
    end,
    fuel = function() end,   -- fait par le serveur, avec zex_fuel
    unlock = function(veh) SetVehicleDoorsLocked(veh, 1) SetVehicleDoorsLockedForAllPlayers(veh, false) end,
    tune = function(veh)
        SetVehicleModKit(veh, 0)
        for _, mod in ipairs({ 11, 12, 13, 15, 16 }) do
            local max = GetNumVehicleMods(veh, mod) - 1
            if max >= 0 then SetVehicleMod(veh, mod, max, false) end
        end
        ToggleVehicleMod(veh, 18, true)
    end,
}

--- Action sur le véhicule du staff (ou le plus proche) après accord du serveur
function Vehicle.Local(action, value)
    local fn = LOCAL[action]
    if not fn and action ~= 'plate' then return { ok = false, error = 'invalid' } end
    local veh = Vehicle.Target()
    if not veh then return { ok = false, error = 'no_vehicle' } end
    local r = gate(action, veh, value)
    if not r.ok then return r end
    control(veh)
    if action == 'plate' then
        local plate = tostring(value or ''):upper():gsub('[^%w ]', ''):sub(1, 8)
        if plate == '' then return { ok = false, error = 'invalid' } end
        SetVehicleNumberPlateText(veh, plate)
    else
        fn(veh)
    end
    return { ok = true }
end

function Vehicle.Delete()
    local veh = Vehicle.Target()
    if not veh then return { ok = false, error = 'no_vehicle' } end
    local ped = PlayerPedId()
    if GetVehiclePedIsIn(ped, false) == veh then TaskLeaveVehicle(ped, veh, 16) end
    local netId = NetworkGetNetworkIdFromEntity(veh)
    if netId and netId ~= 0 then
        local r = AA.Rpc('vehicle.delete', { netId = netId })
        if r.ok or r.error ~= 'not_found' then return r end
    end
    -- véhicule local (non réseau)
    local r = gate('repair', veh)
    if not r.ok then return r end
    SetEntityAsMissionEntity(veh, true, true)
    DeleteVehicle(veh)
    return { ok = true }
end

local function vehicleType(hash)
    local class = GetVehicleClassFromName(hash)
    if class == 14 then return 'boat' end
    if class == 15 or class == 16 then return 'aircraft' end
    return 'car'
end

--- Don au garage : le modèle saisi, ou le véhicule dans lequel le staff est assis (avec son tuning)
function Vehicle.Give(args)
    local data = { targetId = args.targetId, identifier = args.identifier, plate = args.plate }
    if args.useCurrent then
        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh == 0 then return { ok = false, error = 'no_vehicle' } end
        local props = lib.getVehicleProperties(veh)
        props.plate = nil
        data.props = props
        data.vtype = vehicleType(GetEntityModel(veh))
        data.model = GetDisplayNameFromVehicleModel(GetEntityModel(veh)):lower()
    else
        local model = tostring(args.model or ''):lower()
        local hash = joaat(model)
        if model == '' or not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return { ok = false, error = 'invalid_model' } end
        data.model = model
        data.vtype = vehicleType(hash)
    end
    return AA.Rpc('vehicle.give', data)
end

RegisterNetEvent('aa_admin:vehicleAction', function(kind)
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh == 0 then veh = Vehicle.Target(5.0) end
    if not veh then return end
    if kind == 'repair' then repair(veh) elseif kind == 'destroy' then destroy(veh) end
end)

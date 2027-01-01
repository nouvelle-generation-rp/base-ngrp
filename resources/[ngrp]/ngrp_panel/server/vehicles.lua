-- Véhicules : sortie, suppression, don au garage, garages des joueurs, recherche, modification.
-- Les colonnes d'owned_vehicles sont détectées au démarrage (compatible avec plusieurs garages).

local DB = AAAdmin.DB
local labelCache

local function normalizePlate(plate)
    return (tostring(plate or ''):upper():gsub('%s+', ''))
end

local function modelLabels()
    if labelCache then return labelCache end
    labelCache = {}
    local ok, rows = pcall(MySQL.query.await, 'SELECT name, model FROM vehicles')
    if ok and rows then
        for _, row in ipairs(rows) do
            if row.model then labelCache[joaat(row.model)] = row.name or row.model end
        end
    end
    return labelCache
end

local function labelFor(model)
    if not model then return 'Inconnu' end
    local hash = tonumber(model) or joaat(tostring(model))
    return modelLabels()[hash] or (type(model) == 'string' and model) or ('modèle ' .. tostring(model))
end

local function defaultGarage()
    if Config.VehicleGive.defaultGarage then return Config.VehicleGive.defaultGarage end
    if GetResourceState('esx_garage') == 'started' then
        local ok, garages = pcall(function() return exports.esx_garage:getGarages() end)
        if ok and type(garages) == 'table' then
            local keys = {}
            for k in pairs(garages) do keys[#keys + 1] = k end
            table.sort(keys)
            if keys[1] then return keys[1] end
        end
    end
    return 'garage'
end

local function plateExists(plate)
    return (MySQL.scalar.await("SELECT COUNT(*) FROM owned_vehicles WHERE UPPER(REPLACE(plate, ' ', '')) = ?", { normalizePlate(plate) }) or 0) > 0
end

local function randomPlate()
    local chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ0123456789'
    local prefix = (Config.VehicleGive.platePrefix or 'ADM'):upper():sub(1, 4)
    for _ = 1, 20 do
        local plate = prefix
        while #plate < 8 do
            local i = math.random(1, #chars)
            plate = plate .. chars:sub(i, i)
        end
        if not plateExists(plate) then return plate end
    end
    return nil
end

local function deleteSpawned(plate)
    plate = normalizePlate(plate)
    if plate == '' then return end
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and normalizePlate(GetVehicleNumberPlateText(veh)) == plate then
            DeleteEntity(veh)
        end
    end
end

local function vehicleStatus(row)
    if (tonumber(row.impound) or 0) > 0 or (row.pound and row.pound ~= '') then return 'Fourrière' end
    if tonumber(row.stored) == 1 or tonumber(row.in_garage) == 1 then return 'Garage' end
    return 'Sorti'
end

local function mapRow(row)
    local model, label
    if row.vehicle then
        local ok, props = pcall(json.decode, row.vehicle)
        if ok and type(props) == 'table' then model = props.model end
    end
    label = (row.custom_label and row.custom_label ~= '' and row.custom_label)
        or (row.nickname and row.nickname ~= '' and row.nickname)
        or labelFor(model)
    return {
        plate = row.plate and tostring(row.plate):gsub('^%s+', ''):gsub('%s+$', '') or '',
        label = label,
        model = model,
        type = row.type or 'car',
        garage = row.parking or row.garage_id or '—',
        status = vehicleStatus(row),
        owner = row.owner,
        ownerName = row.firstname and AAAdmin.RowName(row) or nil,
        job = row.job,
    }
end

local VEHICLE_COLUMNS = { 'plate', 'vehicle', 'type', 'job', 'stored', 'parking', 'pound', 'in_garage', 'garage_id', 'impound', 'nickname', 'custom_label', 'owner' }

-- Sortie / suppression / réparation ------------------------------------------------------

AAAdmin.Rpc('vehicle.spawn', { perm = 'vehicle_spawn', cooldown = 1500 }, function(src, data)
    local model = AAAdmin.Str(data.model, 64):lower()
    if not model:match('^[%w_]+$') then return false, 'invalid_model' end
    AAAdmin.Log(src, 'vehicle_spawn', nil, nil, { modele = model })
    return { model = model }
end)

AAAdmin.Rpc('vehicle.delete', { perm = 'vehicle_delete', cooldown = 300 }, function(src, data)
    local netId = AAAdmin.Int(data.netId, 1)
    if not netId then return false, 'invalid' end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return false, 'not_found' end
    local plate = GetVehicleNumberPlateText(veh)
    DeleteEntity(veh)
    AAAdmin.Log(src, 'vehicle_delete', nil, nil, { plaque = plate })
    return true
end)

--- Actions faites par le client du staff sur son véhicule (réparer, nettoyer, tuning…) : droit + log
local LOCAL_ACTIONS = {
    repair = { 'vehicle_repair', 'vehicle_repair' }, clean = { 'vehicle_repair', 'vehicle_repair' },
    flip = { 'vehicle_repair', 'vehicle_repair' }, fuel = { 'vehicle_tune', 'vehicle_tune' },
    tune = { 'vehicle_tune', 'vehicle_tune' }, plate = { 'vehicle_tune', 'vehicle_tune' },
    destroy = { 'vehicle_destroy', 'vehicle_destroy' }, unlock = { 'vehicle_repair', 'vehicle_repair' },
}

-- Le plein, par zex_fuel, d'un véhicule à moins de 15 mètres du staff.
local function fill(src, netId)
    local id = AAAdmin.Int(netId, 1)
    local v = id and ZexM.GetNetworkVehicle and ZexM.GetNetworkVehicle(id)
    local at = v and ZEX.GetPlayerCoords(src)
    if not at or #(vector3(at.x, at.y, at.z) - vector3(v.x, v.y, v.z)) > 15.0 then return false end
    local ok, done = pcall(function() return exports.zex_fuel:SetFuel(id, 100.0) end)
    return ok and done == true
end

AAAdmin.Rpc('vehicle.fuelSpawned', { perm = 'vehicle_spawn', cooldown = 250 }, function(src, data)
    if not fill(src, data.netId) then return false, 'not_found' end
    return true
end)

AAAdmin.Rpc('vehicle.local', { cooldown = 250 }, function(src, data)
    local entry = LOCAL_ACTIONS[data.action]
    if not entry then return false, 'invalid' end
    if not AAAdmin.Can(src, entry[1]) then return false, AAAdmin.HasPerm(src, entry[1]) and 'off_duty' or 'no_permission' end
    if data.action == 'fuel' and not fill(src, data.netId) then return false, 'not_found' end
    AAAdmin.Log(src, entry[2], nil, nil, { action = data.action, plaque = AAAdmin.Str(data.plate, 12), valeur = data.value and AAAdmin.Str(data.value, 12) or nil })
    return true
end)

AAAdmin.Rpc('vehicle.repairTarget', { perm = 'vehicle_repair', target = 'online' }, function(src, _, ctx)
    TriggerClientEvent('aa_admin:vehicleAction', ctx.target.src, 'repair')
    AAAdmin.Log(src, 'vehicle_repair', ctx.target.identifier, ctx.target.name, nil)
    return true
end)

AAAdmin.Rpc('vehicle.destroyTarget', { perm = 'vehicle_destroy', target = 'online', hostile = true }, function(src, _, ctx)
    TriggerClientEvent('aa_admin:vehicleAction', ctx.target.src, 'destroy')
    AAAdmin.Log(src, 'vehicle_destroy', ctx.target.identifier, ctx.target.name, nil)
    return true
end)

-- Don au garage -------------------------------------------------------------------------

AAAdmin.Rpc('vehicle.give', { perm = 'vehicle_give', target = 'any', cooldown = 2000 }, function(src, data, ctx)
    if Config.VehicleGive.enabled == false then return false, 'disabled' end
    local t = ctx.target
    local props = type(data.props) == 'table' and data.props or {}
    local model = AAAdmin.Str(data.model, 64):lower()
    local hash = tonumber(props.model) or (model ~= '' and joaat(model)) or nil
    if not hash then return false, 'invalid_model' end

    local plate = normalizePlate(data.plate)
    if plate ~= '' then
        if #plate > 8 or not plate:match('^[%w]+$') then return false, 'invalid_plate' end
        if plateExists(plate) then return false, 'plate_taken' end
    else
        plate = randomPlate()
        if not plate then return false, 'failed' end
    end
    props.model = hash
    props.plate = plate

    local cols, values = { 'owner', 'plate', 'vehicle' }, { t.identifier, plate, json.encode(props) }
    local function add(col, value)
        if DB.Has('owned_vehicles', col) then
            cols[#cols + 1] = col
            values[#values + 1] = value
        end
    end
    local vtype = ({ car = 'car', boat = 'boat', aircraft = 'aircraft', heli = 'aircraft', plane = 'aircraft' })[data.vtype or 'car'] or 'car'
    add('type', vtype)
    add('stored', 1)
    add('parking', defaultGarage())
    add('in_garage', 1)
    if DB.Has('owned_vehicles', 'garage_id') then add('garage_id', defaultGarage()) end

    local marks = {}
    for i = 1, #cols do marks[i] = '?' end
    local ok = pcall(MySQL.insert.await, ('INSERT INTO owned_vehicles (%s) VALUES (%s)'):format(
        '`' .. table.concat(cols, '`, `') .. '`', table.concat(marks, ', ')), values)
    if not ok then return false, 'insert_failed' end

    local label = model ~= '' and model or labelFor(hash)
    if t.online then
        AAAdmin.Notify(t.src, 'Tu as reçu un véhicule. Il t\'attend au garage.', 'success', 'Administration', 9000, {
            { label = 'Véhicule', value = label },
            { label = 'Plaque', value = plate },
            { label = 'Par', value = AAAdmin.GetPlayerName(src) },
        })
    end
    AAAdmin.Log(src, 'vehicle_give', t.identifier, t.name, { modele = label, plaque = plate, garage = defaultGarage() })
    return { plate = plate }
end)

-- Garage d'un joueur ----------------------------------------------------------------------

AAAdmin.Rpc('vehicles.ofPlayer', { perm = 'player_vehicles_view', target = 'any', duty = false, cooldown = 250 }, function(_, _, ctx)
    if not DB.TableExists('owned_vehicles') then return {} end
    local rows = MySQL.query.await(('SELECT %s FROM owned_vehicles WHERE owner = ? ORDER BY plate'):format(DB.Select('owned_vehicles', VEHICLE_COLUMNS)), {
        ctx.target.identifier,
    }) or {}
    local list = {}
    for i, row in ipairs(rows) do list[i] = mapRow(row) end
    return list
end)

local function cleanTrunks(oldPlate, newPlate)
    if not DB.TableExists('ox_inventory') then return end
    local variants = { oldPlate, normalizePlate(oldPlate) }
    for _, p in ipairs(variants) do
        if newPlate then
            pcall(MySQL.update.await, 'UPDATE ox_inventory SET name = ? WHERE name = ?', { 'trunk' .. newPlate, 'trunk' .. p })
            pcall(MySQL.update.await, 'UPDATE ox_inventory SET name = ? WHERE name = ?', { 'glove' .. newPlate, 'glove' .. p })
        else
            pcall(MySQL.update.await, 'DELETE FROM ox_inventory WHERE name = ? OR name = ?', { 'trunk' .. p, 'glove' .. p })
        end
    end
end

local function findVehicle(plate)
    local columns = DB.Select('owned_vehicles', VEHICLE_COLUMNS)
    local exact = tostring(plate or ''):gsub('^%s+', ''):gsub('%s+$', '')
    -- d'abord la plaque telle quelle (index), sinon sans les espaces (lit toute la table)
    return MySQL.single.await(('SELECT %s FROM owned_vehicles WHERE plate = ? LIMIT 1'):format(columns), { exact })
        or MySQL.single.await(("SELECT %s FROM owned_vehicles WHERE UPPER(REPLACE(plate, ' ', '')) = ? LIMIT 1"):format(columns), {
            normalizePlate(plate),
        })
end

AAAdmin.Rpc('vehicles.delete', { perm = 'player_vehicles_delete', cooldown = 500 }, function(src, data)
    local row = findVehicle(data.plate)
    if not row then return false, 'not_found' end
    local owner = row.owner and AAAdmin.ResolvePlayer(nil, row.owner)
    if owner and not AAAdmin.CanTarget(src, owner) then return false, 'protected' end
    deleteSpawned(row.plate)
    MySQL.update.await("DELETE FROM owned_vehicles WHERE UPPER(REPLACE(plate, ' ', '')) = ?", { normalizePlate(row.plate) })
    cleanTrunks(row.plate, nil)
    if DB.TableExists('vehicle_keys') then
        pcall(MySQL.update.await, 'DELETE FROM vehicle_keys WHERE plate = ?', { row.plate })
    end
    AAAdmin.Log(src, 'vehicle_db_delete', row.owner, owner and owner.name or nil, { plaque = row.plate, modele = mapRow(row).label })
    return true
end)

AAAdmin.Rpc('vehicles.edit', { perm = 'vehicle_edit', cooldown = 500 }, function(src, data)
    local row = findVehicle(data.plate)
    if not row then return false, 'not_found' end
    local owner = row.owner and AAAdmin.ResolvePlayer(nil, row.owner)
    if owner and not AAAdmin.CanTarget(src, owner) then return false, 'protected' end
    local field = data.field
    local where = { normalizePlate(row.plate) }

    if field == 'plate' then
        local newPlate = normalizePlate(data.value)
        if newPlate == '' or #newPlate > 8 or not newPlate:match('^[%w]+$') then return false, 'invalid_plate' end
        if plateExists(newPlate) then return false, 'plate_taken' end
        local props = {}
        local ok, decoded = pcall(json.decode, row.vehicle or '{}')
        if ok and type(decoded) == 'table' then props = decoded end
        props.plate = newPlate
        deleteSpawned(row.plate)
        MySQL.update.await("UPDATE owned_vehicles SET plate = ?, vehicle = ? WHERE UPPER(REPLACE(plate, ' ', '')) = ?", { newPlate, json.encode(props), where[1] })
        cleanTrunks(row.plate, newPlate)
        if DB.TableExists('vehicle_keys') then
            pcall(MySQL.update.await, 'UPDATE vehicle_keys SET plate = ? WHERE plate = ?', { newPlate, row.plate })
        end
        AAAdmin.Log(src, 'vehicle_edit', row.owner, owner and owner.name or nil, { ancienne_plaque = row.plate, nouvelle_plaque = newPlate })
        return { plate = newPlate }
    elseif field == 'owner' then
        local newOwner = AAAdmin.ResolvePlayer(data.targetId, data.identifier)
        if not newOwner then return false, 'not_found' end
        MySQL.update.await("UPDATE owned_vehicles SET owner = ? WHERE UPPER(REPLACE(plate, ' ', '')) = ?", { newOwner.identifier, where[1] })
        if DB.TableExists('vehicle_keys') then
            pcall(MySQL.update.await, 'DELETE FROM vehicle_keys WHERE plate = ?', { row.plate })
        end
        AAAdmin.Log(src, 'vehicle_edit', newOwner.identifier, newOwner.name, { plaque = row.plate, ancien_proprietaire = owner and owner.name or row.owner })
        return true
    elseif field == 'garage' then
        deleteSpawned(row.plate)
        local sets = {}
        if DB.Has('owned_vehicles', 'stored') then sets[#sets + 1] = '`stored` = 1' end
        if DB.Has('owned_vehicles', 'in_garage') then sets[#sets + 1] = '`in_garage` = 1' end
        if DB.Has('owned_vehicles', 'pound') then sets[#sets + 1] = '`pound` = NULL' end
        if DB.Has('owned_vehicles', 'impound') then sets[#sets + 1] = '`impound` = 0' end
        if DB.Has('owned_vehicles', 'parking') and (not row.parking or row.parking == '') then
            sets[#sets + 1] = ("`parking` = '%s'"):format(defaultGarage():gsub("'", ''))
        end
        if #sets == 0 then return false, 'failed' end
        MySQL.update.await(("UPDATE owned_vehicles SET %s WHERE UPPER(REPLACE(plate, ' ', '')) = ?"):format(table.concat(sets, ', ')), where)
        AAAdmin.Log(src, 'vehicle_edit', row.owner, owner and owner.name or nil, { plaque = row.plate, action = 'rentré au garage' })
        return true
    end
    return false, 'invalid'
end)

AAAdmin.Rpc('vehicles.search', { perm = 'vehicle_db', duty = false, cooldown = 400 }, function(_, data)
    if not DB.TableExists('owned_vehicles') then return {} end
    local query = AAAdmin.Str(data.query, 32)
    if #query < 2 then return {} end
    local like = '%' .. query:gsub('[%%_]', '') .. '%'
    local cols = {}
    for _, c in ipairs(VEHICLE_COLUMNS) do
        if DB.Has('owned_vehicles', c) then cols[#cols + 1] = 'v.`' .. c .. '`' end
    end
    local where = { 'v.plate LIKE ?', "CONCAT(IFNULL(u.firstname, ''), ' ', IFNULL(u.lastname, '')) LIKE ?", 'v.owner = ?' }
    local params = { like, like, query }
    -- Recherche par nom de véhicule : l'interface envoie les modèles du jeu qui correspondent (« xk » → xk120, xkgt…)
    -- sous forme de hash (signé et non signé) et de nom ; on compare au modèle enregistré dans owned_vehicles.vehicle
    local models = {}
    if type(data.models) == 'table' then
        for i = 1, math.min(#data.models, 400) do
            local m = tostring(data.models[i])
            if m:match('^%-?%d+$') or m:match('^[%w_]+$') then models[#models + 1] = m end
        end
    end
    if #models > 0 then
        local marks = {}
        for i, m in ipairs(models) do
            marks[i] = '?'
            params[#params + 1] = m
        end
        where[#where + 1] = ("(CASE WHEN JSON_VALID(v.vehicle) THEN JSON_UNQUOTE(JSON_EXTRACT(v.vehicle, '$.model')) END) IN (%s)"):format(table.concat(marks, ','))
    end
    local rows = MySQL.query.await(([[
        SELECT %s, u.firstname, u.lastname FROM owned_vehicles v
        LEFT JOIN users u ON u.identifier = v.owner
        WHERE %s
        LIMIT 150
    ]]):format(table.concat(cols, ', '), table.concat(where, ' OR ')), params) or {}
    local list = {}
    for i, row in ipairs(rows) do list[i] = mapRow(row) end
    return list
end)

-- Actions rapides ox_target sur un véhicule (staff en service) ---------------------------
-- Vérifié ici : droit + service, véhicule existant, staff à moins de Config.Target.distance.
-- La modification est faite par le client qui « possède » le véhicule (synchronisation réseau).

local TARGET_VEHICLE = {
    identify = { perm = 'player_vehicles_view', log = 'vehicle_identify' },
    repair = { perm = 'vehicle_repair', log = 'vehicle_repair', label = 'réparé' },
    burst = { perm = 'vehicle_intervention', log = 'vehicle_tyres_burst', label = 'pneus crevés' },
    tyres = { perm = 'vehicle_intervention', log = 'vehicle_tyres_fix', label = 'pneus réparés' },
    eject = { perm = 'vehicle_intervention', log = 'vehicle_eject', label = 'occupants sortis' },
    unlock = { perm = 'vehicle_repair', log = 'vehicle_repair', label = 'déverrouillé' },
    flip = { perm = 'vehicle_repair', log = 'vehicle_repair', label = 'retourné' },
    delete = { perm = 'vehicle_delete', log = 'vehicle_delete', label = 'supprimé' },
}

local LOCK_LABELS = { [0] = 'Ouvert', [1] = 'Ouvert', [2] = 'Verrouillé', [3] = 'Verrouillé (joueur)', [4] = 'Verrouillé (dedans)', [7] = 'Verrouillé', [10] = 'Verrouillé' }

local LAST_SEAT = 15 -- bus et autres véhicules à beaucoup de places

local function occupantsOf(veh)
    local list = {}
    for seat = -1, LAST_SEAT do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped and ped ~= 0 and IsPedAPlayer(ped) then
            local owner = NetworkGetEntityOwner(ped)
            if owner and owner > 0 then
                list[#list + 1] = { id = owner, name = AAAdmin.GetPlayerName(owner), driver = seat == -1 }
            end
        end
    end
    return list
end

local function vehicleInfo(veh)
    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    local info = {
        plate = plate,
        model = GetEntityModel(veh),
        engine = math.floor(GetVehicleEngineHealth(veh)),
        body = math.floor(GetVehicleBodyHealth(veh)),
        lock = LOCK_LABELS[GetVehicleDoorLockStatus(veh)] or tostring(GetVehicleDoorLockStatus(veh)),
        occupants = occupantsOf(veh),
    }
    local ok, row = pcall(findVehicle, plate)
    if ok and row then
        info.owned = true
        info.ownerIdentifier = row.owner
        local owner = row.owner and AAAdmin.ResolvePlayer(nil, row.owner)
        info.ownerName = owner and owner.name or row.owner
        info.ownerOnline = owner and owner.online or false
        info.garage = row.parking or row.garage_id
        info.job = row.job
    end
    return info
end

AAAdmin.Rpc('target.vehicle', { cooldown = 700 }, function(src, data)
    local def = TARGET_VEHICLE[data.action]
    if not def then return false, 'invalid' end
    if not AAAdmin.Can(src, def.perm) then return false, AAAdmin.HasPerm(src, def.perm) and 'off_duty' or 'no_permission' end
    local netId = AAAdmin.Int(data.netId, 1)
    if not netId then return false, 'invalid' end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return false, 'not_found' end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(veh)) > ((Config.Target or {}).distance or 10.0) then
        return false, 'too_far'
    end

    local info = vehicleInfo(veh)
    local details = { plaque = info.plate, proprietaire = info.ownerName or 'aucun (véhicule non enregistré)' }

    if data.action == 'identify' then
        AAAdmin.Log(src, def.log, info.ownerIdentifier, info.ownerName, details)
        return info
    end

    if data.action == 'delete' then
        for _, o in ipairs(info.occupants) do
            if o.id ~= src then return false, 'vehicle_occupied' end
        end
        DeleteEntity(veh)
    elseif data.action == 'eject' then
        if #info.occupants == 0 then return false, 'vehicle_empty' end
        for _, o in ipairs(info.occupants) do
            TriggerClientEvent('aa_admin:leaveVehicle', o.id, netId)
        end
        details.occupants = #info.occupants
    else
        local owner = NetworkGetEntityOwner(veh)
        TriggerClientEvent('aa_admin:vehicleNet', (owner and owner > 0) and owner or src, netId, data.action)
    end

    details.action = def.label
    AAAdmin.Log(src, def.log, info.ownerIdentifier, info.ownerName, details)
    return info
end)

-- Nettoyage de la map --------------------------------------------------------------------

local cleanupRunning = false

local function vehicleOccupied(veh)
    for seat = -1, LAST_SEAT do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped and ped ~= 0 and IsPedAPlayer(ped) then return true end
    end
    return false
end

AAAdmin.Rpc('world.cleanup', { perm = 'world_cleanup', cooldown = 5000 }, function(src, data)
    if cleanupRunning then return false, 'busy' end
    local delay = AAAdmin.Int(data.delay, 0, 300) or 30
    cleanupRunning = true

    if delay > 0 then
        TriggerClientEvent('aa_admin:showAnnounce', -1, Config.Announce.prefix,
            ('Les véhicules inoccupés seront supprimés dans %d secondes.'):format(delay))
    end

    CreateThread(function()
        Wait(delay * 1000)
        local count = 0
        -- même en cas d'erreur, le nettoyage doit pouvoir être relancé
        local ok, err = pcall(function()
            for _, veh in ipairs(GetAllVehicles()) do
                if DoesEntityExist(veh) and not vehicleOccupied(veh) then
                    DeleteEntity(veh)
                    count = count + 1
                end
            end
        end)
        cleanupRunning = false
        if not ok then print(('^1[aa_admin] nettoyage de la map : %s^0'):format(tostring(err))) end
        AAAdmin.Notify(src, ('%d véhicule(s) supprimé(s).'):format(count), 'success')
        AAAdmin.Log(src, 'cleanup', nil, nil, { supprimes = count, delai = delay })
    end)
    return true
end)

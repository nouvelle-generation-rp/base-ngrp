-- Véhicules enregistrés et wipe, avec les tables et les fonctions de ZEX.

local function plateOf(value)
    return AAAdmin.Str(value, 8):upper()
end

local function vehicle(plate)
    return MySQL.single.await('SELECT plate, owner FROM owned_vehicles WHERE plate = ?', { plate })
end

local function ownerAllowed(src, row)
    local owner = row.owner and AAAdmin.ResolvePlayer(nil, row.owner)
    return not owner or AAAdmin.CanTarget(src, owner), owner
end

AAAdmin.Rpc('vehicle.give', { perm = 'vehicle_give', target = 'online', cooldown = 2000 }, function(src, data, ctx)
    local t = ctx.target
    local model = AAAdmin.Str(data.model, 64):lower()
    if not model:match('^[%w_]+$') then return false, 'invalid_model' end
    local plate = plateOf(data.plate)
    local ok, result = ZEX.AddOwnedVehicle(t.src, model, plate ~= '' and plate or nil, {})
    if not ok then return false, result == 'taken' and 'plate_taken' or result == 'plate' and 'invalid_plate' or 'insert_failed' end
    AAAdmin.Notify(t.src, ('Tu as reçu un véhicule (%s, plaque %s).'):format(model, result), 'success', 'Administration')
    AAAdmin.Log(src, 'vehicle_give', t.identifier, t.name, { modele = model, plaque = result })
    return { plate = result }
end)

AAAdmin.Rpc('vehicles.delete', { perm = 'player_vehicles_delete', cooldown = 500 }, function(src, data)
    local row = vehicle(plateOf(data.plate))
    if not row then return false, 'not_found' end
    local allowed, owner = ownerAllowed(src, row)
    if not allowed then return false, 'protected' end
    if not ZEX.RemoveOwnedVehicle(row.plate) then return false, 'failed' end
    AAAdmin.Log(src, 'vehicle_db_delete', row.owner, owner and owner.name or nil, { plaque = row.plate })
    return true
end)

AAAdmin.Rpc('vehicles.edit', { perm = 'vehicle_edit', cooldown = 500 }, function(src, data)
    local row = vehicle(plateOf(data.plate))
    if not row then return false, 'not_found' end
    local allowed, owner = ownerAllowed(src, row)
    if not allowed then return false, 'protected' end
    local result = true
    if data.field == 'plate' then
        local plate = plateOf(data.value):gsub('%s+', '')
        if plate == '' or not plate:match('^[%w]+$') then return false, 'invalid_plate' end
        if vehicle(plate) then return false, 'plate_taken' end
        MySQL.update.await('UPDATE zex_vehicles SET plate = ? WHERE plate = ?', { plate, row.plate })
        result = { plate = plate }
    elseif data.field == 'owner' then
        local new = AAAdmin.ResolvePlayer(data.targetId, data.identifier)
        if not new or not new.online then return false, 'offline' end
        if not ZEX.TransferVehicle(row.plate, new.src) then return false, 'failed' end
    elseif data.field == 'garage' then
        if not ZEX.SetVehicleStored(row.plate, true) then return false, 'failed' end
    else
        return false, 'invalid'
    end
    AAAdmin.Log(src, 'vehicle_edit', row.owner, owner and owner.name or nil, { plaque = row.plate, champ = data.field })
    return result
end)

-- Wipe : le personnage que le joueur joue est supprimé, comme ZEX le fait pour un personnage.
AAAdmin.Rpc('wipe.run', { perm = 'player_wipe', target = 'any', hostile = true, cooldown = 3000 }, function(src, data, ctx)
    if tostring(data.confirm or '') ~= (Config.Wipe.confirmText or 'WIPE') then return false, 'confirm' end
    local t = ctx.target
    local id = MySQL.scalar.await('SELECT last_character FROM zex_users WHERE identifier = ?', { t.identifier })
    if not id or id == 0 then return false, 'not_found' end

    if t.online then
        DropPlayer(t.src, Config.Wipe.kickMessage or 'Personnage supprimé par le staff.')
        Wait(5000)   -- ZEX écrit le personnage au départ : on supprime après
    end

    local owner = 'char:' .. id
    local queries = {
        { 'DELETE FROM zex_money WHERE character_id = ?', { id } },
        { 'DELETE FROM zex_inventory WHERE owner = ?', { owner } },
        { 'DELETE FROM zex_vehicles WHERE character_id = ?', { id } },
        { 'DELETE FROM zex_bills WHERE character_id = ? AND paid_at IS NULL', { id } },
    }
    for _, slot in ipairs(MySQL.query.await('SELECT data FROM zex_inventory WHERE owner = ? AND count > 0', { owner }) or {}) do
        local ok, item = pcall(json.decode, slot.data or '')
        if ok and type(item) == 'table' and item.bag then
            queries[#queries + 1] = { 'DELETE FROM zex_inventory WHERE owner = ?', { 'bag:' .. tostring(item.bag) } }
        end
    end
    queries[#queries + 1] = { 'DELETE FROM zex_characters WHERE id = ? AND identifier = ?', { id, t.identifier } }
    queries[#queries + 1] = { 'UPDATE zex_users SET last_character = 0 WHERE identifier = ?', { t.identifier } }
    for i, q in ipairs(queries) do queries[i] = { query = q[1], values = q[2] } end
    if not MySQL.transaction.await(queries) then return false, 'failed' end

    AAAdmin.Log(src, 'wipe', t.identifier, t.name, { personnage = id, hors_ligne = not t.online or nil })
    return true
end)

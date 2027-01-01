-- NGRP Garage : serveur. Les véhicules sont ceux de ZEX (table zex_vehicles).
Garages = {}            -- id → { id, name, type = 'public'|'impound'|'job', job, x, y, z, spawns = {} }
local ready = false
local busy, pending, service = {}, {}, {}   -- service : clé du véhicule → { src, job }

local ACCESS = 8.0      -- marge du serveur autour du point d'accès

local function fail(msg) return { ok = false, err = msg } end
local function done(msg) return { ok = true, msg = msg } end
local function yes(v) return v == true or v == 1 end

function IsGarageAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
end

local function isPolice(p) return p.job ~= nil and Config.PoliceJobs[p.job.name] == true end

local function distance(a, b)
    if not a or not b then return math.huge end
    return #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z))
end

local function playerCoords(src) return ZEX.GetPlayerCoords(src) end

-- Véhicules du monde ---------------------------------------------------------------------------

local function inWorld(key)
    if not key or key == '' or not ZexM.GetNetworkVehicles then return nil end
    for _, v in pairs(ZexM.GetNetworkVehicles()) do
        if v.key == key then return v.id end
    end
end

local function worldInfo(id)
    if math.type(id) ~= 'integer' or not ZexM.GetNetworkVehicle then return nil end
    return ZexM.GetNetworkVehicle(id)
end

local function occupied(id, except)
    for _, who in pairs(ZexM.GetVehicleOccupants and ZexM.GetVehicleOccupants(id) or {}) do
        if tonumber(who) ~= except then return true end
    end
    return false
end

local function removeWorld(id)
    if not (ZexM.DeleteNetworkEntity and ZexM.DeleteNetworkEntity(id)) then DeleteEntity(id) end
end

local function fuelOf(id)
    local ok, level = pcall(function() return exports.zex_fuel:GetFuel(id) end)
    return ok and tonumber(level) or nil
end

local function setFuel(id, level)
    if level then pcall(function() exports.zex_fuel:SetFuel(id, level) end) end
end

-- Clés (objet car_key de ZEX) ------------------------------------------------------------------

local function keyItem(p, key)
    for _, o in ipairs(p.getInventory() or {}) do
        if o.name == 'car_key' and o.data and o.data.vehicle == key then return o end
    end
end

local function giveKey(src, id)
    local info, p = worldInfo(id), ZEX.GetPlayer(src)
    if not info or not info.key or not p or keyItem(p, info.key) then return end
    pcall(function() exports.zex_inventory:GiveVehicleKey(src, id) end)
end

local function takeKey(p, key)
    local o = p and key and keyItem(p, key)
    if o then p.removeItem('car_key', 1, o.slot) end
end

-- Base de données ------------------------------------------------------------------------------

local COLUMNS = 'plate, character_id, model, props, stored, vehicle_key'

local function vehicle(plate)
    if type(plate) ~= 'string' or #plate > 8 then return nil end
    return MySQL.single.await('SELECT ' .. COLUMNS .. ' FROM zex_vehicles WHERE plate = ?', { plate })
end

local function vehicleByKey(key)
    if not key or key == '' then return nil end
    return MySQL.single.await('SELECT ' .. COLUMNS .. ' FROM zex_vehicles WHERE vehicle_key = ?', { key })
end

-- La ligne du véhicule si ce personnage en est le propriétaire (true) ou en a les clés (false).
local function access(p, plate)
    local row = vehicle(plate)
    if not row then return nil end
    if row.character_id == p.characterId then return row, true end
    if MySQL.scalar.await('SELECT 1 FROM ngrp_garage_keys WHERE plate = ? AND character_id = ?', { row.plate, p.characterId }) then
        return row, false
    end
end

local function extras(rows)
    local out, plates = {}, {}
    for _, r in ipairs(rows) do plates[#plates + 1] = r.plate end
    if #plates == 0 then return out end
    local marks = string.rep('?,', #plates):sub(1, -2)
    for _, e in ipairs(MySQL.query.await('SELECT * FROM ngrp_garage_vehicles WHERE plate IN (' .. marks .. ')', plates) or {}) do
        out[e.plate] = e
    end
    return out
end

local function extra(plate)
    return MySQL.single.await('SELECT * FROM ngrp_garage_vehicles WHERE plate = ?', { plate }) or {}
end

local function touch(plate)
    MySQL.insert.await('INSERT IGNORE INTO ngrp_garage_vehicles (plate) VALUES (?)', { plate })
end

local function setStored(plate, stored)
    return MySQL.update.await('UPDATE zex_vehicles SET stored = ? WHERE plate = ? AND stored = ?',
        { stored and 1 or 0, plate, stored and 0 or 1 }) or 0
end

local function item(row, e)
    e = e or {}
    local impounded = yes(e.impounded)
    local release = tonumber(e.release_at) or 0
    local left = impounded and math.max(0, math.ceil((release - os.time()) / 60)) or 0
    local forever = impounded and release == 0
    return {
        plate = row.plate, model = row.model, modelLabel = row.model, customLabel = e.label,
        isImpounded = impounded, cost = impounded and tonumber(e.cost) or 0, jobOnly = yes(e.job_only),
        timeLeft = left, unlimited = forever,
        canRetrieve = impounded and not yes(e.job_only) and not forever and left == 0,
        props = { fuelLevel = tonumber(e.fuel), _damage = { bodyHealth = tonumber(e.body) or 1000, engineHealth = tonumber(e.engine) or 1000 } },
    }
end

-- Listes ----------------------------------------------------------------------------------------

local function lists(p)
    local owned = MySQL.query.await('SELECT ' .. COLUMNS .. ' FROM zex_vehicles WHERE character_id = ? ORDER BY created_at, plate', { p.characterId }) or {}
    local shared = {}
    for _, k in ipairs(MySQL.query.await('SELECT plate FROM ngrp_garage_keys WHERE character_id = ?', { p.characterId }) or {}) do
        local row = vehicle(k.plate)
        if row and row.character_id ~= p.characterId then shared[#shared + 1] = row end
    end

    local out = { personal = {}, shared = {}, lost = {}, impounded = {} }
    local mine, theirs = extras(owned), extras(shared)
    for _, row in ipairs(owned) do
        local e = mine[row.plate]
        local list = (e and yes(e.impounded)) and out.impounded or (yes(row.stored) and out.personal or out.lost)
        list[#list + 1] = item(row, e)
    end
    for _, row in ipairs(shared) do
        local e = theirs[row.plate]
        if yes(row.stored) and not (e and yes(e.impounded)) then out.shared[#out.shared + 1] = item(row, e) end
    end
    return out
end

local function agentList()
    local rows = {}
    for _, e in ipairs(MySQL.query.await('SELECT plate FROM ngrp_garage_vehicles WHERE impounded = 1 ORDER BY plate') or {}) do
        local row = vehicle(e.plate)
        if row then rows[#rows + 1] = row end
    end
    local more, out = extras(rows), {}
    for _, row in ipairs(rows) do
        local one = item(row, more[row.plate])
        local c = MySQL.single.await('SELECT firstname, lastname FROM zex_characters WHERE id = ?', { row.character_id })
        one.ownerName = c and (c.firstname .. ' ' .. c.lastname) or 'Inconnu'
        out[#out + 1] = one
    end
    return out
end

-- Garages ---------------------------------------------------------------------------------------

function PublicGarages()
    local out = {}
    for id, g in pairs(Garages) do
        if #g.spawns > 0 then out[#out + 1] = { id = id, name = g.name, type = g.type, x = g.x, y = g.y, z = g.z } end
    end
    return out
end

function SendGarages(to)
    TriggerClientEvent('ngrp_garage:garages', to or -1, PublicGarages())
end

local function garageFor(src, id, kind)
    local g = Garages[tonumber(id)]
    if not g or (kind and g.type ~= kind) then return nil, 'Garage introuvable.' end
    if distance(playerCoords(src), g) > math.max(ACCESS, Config.StoreDistance + 3.0) then return nil, 'Vous êtes trop loin du garage.' end
    return g
end

local function freeSpawn(g)
    for _, s in ipairs(g.spawns) do
        local taken = false
        for _, v in pairs(ZexM.GetNetworkVehicles and ZexM.GetNetworkVehicles() or {}) do
            local c = GetEntityCoords(v.id)
            if c and distance(c, s) < 3.0 then taken = true break end
        end
        if not taken then return s end
    end
end

-- La peinture choisie à l'achat (concessionnaire), gardée dans les props du véhicule.
local function colourOf(row)
    local ok, props = pcall(json.decode, row.props or '{}')
    return ok and type(props) == 'table' and props.colour or nil
end

-- Sorties ---------------------------------------------------------------------------------------

local function order(src, wanted)
    local s = wanted.spawn
    pending[src] = wanted
    wanted.at = os.time()
    if ZexM.AllowCreation then ZexM.AllowCreation(src, not wanted.model:find('_preset%d*$') and wanted.model or nil, 1, 40) end
    return { ok = true, spawn = { model = wanted.model, plate = wanted.plate, x = s.x, y = s.y, z = s.z, h = s.h,
        fuel = wanted.fuel, body = wanted.body, engine = wanted.engine, colour = wanted.colour } }
end

local function cancel(src)
    local wanted = pending[src]
    pending[src] = nil
    if wanted and wanted.rollback then wanted.rollback() end
end

local actions = {}
GarageActions = actions   -- admin.lua y ajoute la sienne

actions.open = function(src, p, data)
    local g, why = garageFor(src, data.garage)
    if not g then return fail(why) end
    if g.type == 'public' then
        local out = lists(p)
        out.type, out.name, out.label, out.recallFee = 'openGarage', g.id, g.name, Config.RecallFee
        return { ok = true, ui = out }
    elseif g.type == 'impound' then
        return { ok = true, ui = { type = 'openImpound', name = g.id, impounded = lists(p).impounded,
            agentList = isPolice(p) and agentList() or {} } }
    end
    if (not p.job or p.job.name ~= g.job) and not IsGarageAdmin(src) then return fail('Garage réservé au service.') end
    local catalog = {}
    for _, c in ipairs(MySQL.query.await('SELECT * FROM ngrp_garage_catalog WHERE garage_id = ? ORDER BY label', { g.id }) or {}) do
        catalog[#catalog + 1] = { id = c.id, model = c.model, label = c.label, minGrade = c.min_grade,
            locked = (p.job and p.job.grade or 0) < c.min_grade and not IsGarageAdmin(src) }
    end
    return { ok = true, ui = { type = 'openJobGarage', name = g.id, label = g.name, vehicles = {}, catalog = catalog, unlimited = true } }
end

actions.retrieve = function(src, p, data)
    local g, why = garageFor(src, data.garage, 'public')
    if not g then return fail(why) end
    local row = access(p, data.plate)
    if not row then return fail('Véhicule introuvable.') end
    local e = extra(row.plate)
    if yes(e.impounded) then return fail('Ce véhicule est en fourrière.') end
    if inWorld(row.vehicle_key) then return fail('Ce véhicule est déjà dehors.') end
    local spawn = freeSpawn(g)
    if not spawn then return fail('Aucune place de sortie libre.') end
    if setStored(row.plate, false) == 0 then return fail('Ce véhicule n’est pas au garage.') end
    return order(src, { model = row.model, plate = row.plate, spawn = spawn, colour = colourOf(row), fuel = tonumber(e.fuel), body = tonumber(e.body),
        engine = tonumber(e.engine), rollback = function() setStored(row.plate, true) end })
end

actions.service = function(src, p, data)
    local g, why = garageFor(src, data.garage, 'job')
    if not g then return fail(why) end
    if (not p.job or p.job.name ~= g.job) and not IsGarageAdmin(src) then return fail('Garage réservé au service.') end
    local c = MySQL.single.await('SELECT * FROM ngrp_garage_catalog WHERE id = ? AND garage_id = ?', { tonumber(data.entry), g.id })
    if not c then return fail('Véhicule introuvable.') end
    if (p.job and p.job.grade or 0) < c.min_grade and not IsGarageAdmin(src) then return fail('Grade insuffisant.') end
    local out = 0
    for key, s in pairs(service) do
        if not inWorld(key) then service[key] = nil elseif s.src == src then out = out + 1 end
    end
    if out >= Config.ServiceOut then return fail('Rangez d’abord un véhicule de service.') end
    local spawn = freeSpawn(g)
    if not spawn then return fail('Aucune place de sortie libre.') end
    local plate = g.job:sub(1, 3):upper():gsub('[^A-Z0-9]', '') .. ('%05d'):format(math.random(0, 99999))
    return order(src, { model = c.model, plate = plate, spawn = spawn, service = g.job })
end

actions.spawned = function(src, p, data)
    local wanted = pending[src]
    if not wanted then return fail('Demande expirée.') end
    local id = data.net
    local info = worldInfo(id)
    if not info or not info.key or distance(GetEntityCoords(id), wanted.spawn) > 40.0 then
        cancel(src)
        return fail('Le véhicule n’a pas pu être sorti.')
    end
    if not wanted.model:find('_preset%d*$') and (GetEntityModel(id) & 0xFFFFFFFF) ~= (GetHashKey(wanted.model) & 0xFFFFFFFF) then
        cancel(src)
        return fail('Modèle inattendu.')
    end
    local other = vehicleByKey(info.key)
    if other and other.plate ~= wanted.plate then
        cancel(src)
        return fail('Véhicule déjà enregistré.')
    end
    pending[src] = nil
    if not wanted.service then
        local ok, why = ZEX.LinkVehicle(wanted.plate, id)
        if not ok then print(('^3[ngrp_garage] %s : clés non reliées (%s)^7'):format(wanted.plate, tostring(why))) end
    end
    local now = worldInfo(id)
    if wanted.service and now then service[now.key] = { src = src, job = wanted.service } end
    giveKey(src, id)
    setFuel(id, wanted.fuel or (wanted.service and 100.0 or nil))
    return done('Véhicule sorti.')
end

actions.recall = function(src, p, data)
    local g, why = garageFor(src, data.garage, 'public')
    if not g then return fail(why) end
    local row, owner = access(p, data.plate)
    if not row or not owner then return fail('Véhicule introuvable.') end
    if yes(row.stored) or yes(extra(row.plate).impounded) then return fail('Ce véhicule n’est pas dehors.') end
    local id = inWorld(row.vehicle_key)
    if id and occupied(id) then return fail('Quelqu’un est dans ce véhicule.') end
    local near = id and distance(GetEntityCoords(id), g) <= Config.StoreDistance
    local fee = near and 0 or Config.RecallFee
    local account
    if fee > 0 then
        account = p.removeAccountMoney('money', fee, 'rappel véhicule') and 'money'
            or (p.removeAccountMoney('bank', fee, 'rappel véhicule') and 'bank')
        if not account then return fail(('Il vous faut %d € pour le rappel.'):format(fee)) end
    end
    if setStored(row.plate, true) == 0 then
        if account then p.addAccountMoney(account, fee, 'rappel annulé') end
        return fail('Véhicule déjà rappelé.')
    end
    if id then
        if near then
            touch(row.plate)
            MySQL.update.await('UPDATE ngrp_garage_vehicles SET fuel = ? WHERE plate = ?', { fuelOf(id), row.plate })
        end
        removeWorld(id)
    end
    local out = lists(p)
    out.type = 'refreshGarage'
    return { ok = true, msg = fee > 0 and ('Véhicule rappelé (%d €).'):format(fee) or 'Véhicule rangé.', ui = out }
end

actions.store = function(src, p, data)
    local g, why = garageFor(src, data.garage)
    if not g then return fail(why) end
    local id = data.net
    local info = worldInfo(id)
    if not info or not info.key then return fail('Véhicule introuvable.') end
    local c = GetEntityCoords(id)
    if distance(c, g) > Config.StoreDistance or distance(c, playerCoords(src)) > 10.0 then return fail('Véhicule trop loin.') end
    if occupied(id, src) then return fail('Faites descendre les passagers.') end

    local s = service[info.key]
    if s then
        if g.type ~= 'job' or g.job ~= s.job then return fail('Rangez ce véhicule au garage de son service.') end
        takeKey(p, info.key)
        service[info.key] = nil
        removeWorld(id)
        return done('Véhicule de service rangé.')
    end

    if g.type ~= 'public' then return fail('Ce garage n’accepte pas les véhicules personnels.') end
    local row = vehicleByKey(info.key)
    if not row or not access(p, row.plate) then return fail('Ce véhicule n’est pas à vous.') end
    local function health(v) return math.max(0, math.min(1000, tonumber(v) or 1000)) end
    touch(row.plate)
    MySQL.update.await('UPDATE ngrp_garage_vehicles SET fuel = ?, body = ?, engine = ? WHERE plate = ?',
        { fuelOf(id), health(data.body), health(data.engine), row.plate })
    setStored(row.plate, true)
    removeWorld(id)
    return done('Véhicule rangé.')
end

actions.release = function(src, p, data)
    local g, why = garageFor(src, data.garage, 'impound')
    if not g then return fail(why) end
    local row
    if data.agent then
        if not isPolice(p) then return fail('Réservé aux forces de l’ordre.') end
        row = vehicle(data.plate)
    else
        row = access(p, data.plate)
    end
    if not row then return fail('Véhicule introuvable.') end
    local e = extra(row.plate)
    if not yes(e.impounded) then return fail('Ce véhicule n’est pas en fourrière.') end

    if data.agent then
        MySQL.update.await('UPDATE ngrp_garage_vehicles SET impounded = 0 WHERE plate = ?', { row.plate })
        setStored(row.plate, true)
        return done('Véhicule libéré : il est de retour au garage.')
    end

    if not item(row, e).canRetrieve then return fail('Ce véhicule ne peut pas encore sortir.') end
    local spawn = freeSpawn(g)
    if not spawn then return fail('La sortie est encombrée.') end
    local cost, account = tonumber(e.cost) or 0, nil
    if cost > 0 then
        account = p.removeAccountMoney('money', cost, 'fourrière') and 'money'
            or (p.removeAccountMoney('bank', cost, 'fourrière') and 'bank')
        if not account then return fail(('Il vous faut %d €.'):format(cost)) end
    end
    if MySQL.update.await('UPDATE ngrp_garage_vehicles SET impounded = 0 WHERE plate = ? AND impounded = 1', { row.plate }) == 0 then
        if account then p.addAccountMoney(account, cost, 'fourrière annulée') end
        return fail('Véhicule déjà sorti.')
    end
    setStored(row.plate, false)
    return order(src, { model = row.model, plate = row.plate, spawn = spawn, colour = colourOf(row), fuel = tonumber(e.fuel), body = tonumber(e.body),
        engine = tonumber(e.engine), rollback = function()
            MySQL.update.await('UPDATE ngrp_garage_vehicles SET impounded = 1 WHERE plate = ?', { row.plate })
            if account then p.addAccountMoney(account, cost, 'fourrière annulée') end
        end })
end

actions.poundInfo = function(src, p, data)
    if not isPolice(p) then return fail('Réservé aux forces de l’ordre.') end
    local info = worldInfo(data.net)
    if not info then return fail('Véhicule introuvable.') end
    local row = vehicleByKey(info.key)
    return { ok = true, plate = row and row.plate or 'Non enregistré', model = row and row.model or 'Véhicule', cost = Config.PoundCost }
end

actions.pound = function(src, p, data)
    if not isPolice(p) then return fail('Réservé aux forces de l’ordre.') end
    local id = data.net
    local info = worldInfo(id)
    if not info then return fail('Véhicule introuvable.') end
    if distance(GetEntityCoords(id), playerCoords(src)) > 10.0 then return fail('Véhicule trop loin.') end
    if occupied(id) then return fail('Faites d’abord descendre les occupants.') end

    local row = vehicleByKey(info.key)
    if row then
        local cost = math.floor(math.max(0, math.min(Config.PoundMaxCost, tonumber(data.cost) or Config.PoundCost)))
        local hours = math.max(1, math.min(Config.PoundMaxHours, math.floor(tonumber(data.duration) or 2)))
        local release = data.unlimited and 0 or os.time() + hours * 3600
        touch(row.plate)
        MySQL.update.await('UPDATE ngrp_garage_vehicles SET impounded = 1, cost = ?, release_at = ?, job_only = ?, fuel = ? WHERE plate = ?',
            { cost, release, data.jobOnly and 1 or 0, fuelOf(id), row.plate })
        setStored(row.plate, false)
    else
        service[info.key or ''] = nil
    end
    removeWorld(id)
    return done(row and 'Véhicule mis en fourrière.' or 'Véhicule non enregistré retiré.')
end

-- Pour ngrp_mecano, qui a déjà vérifié le mécano et la distance : le véhicule rentre au garage de son propriétaire, sans frais.
exports('towVehicle', function(id)
    local info = worldInfo(id)
    if not info then return { ok = false, text = 'Véhicule introuvable.' } end
    if occupied(id) then return { ok = false, text = 'Faites d\'abord descendre les occupants.' } end
    if info.key and service[info.key] then return { ok = false, text = 'Un véhicule de service ne se remorque pas.' } end
    local row = vehicleByKey(info.key)
    if row then
        touch(row.plate)
        local fuel = fuelOf(id)
        if fuel then MySQL.update.await('UPDATE ngrp_garage_vehicles SET fuel = ? WHERE plate = ?', { fuel, row.plate }) end
        if info.engineHealth then
            MySQL.update.await('UPDATE ngrp_garage_vehicles SET engine = ? WHERE plate = ?', { math.floor(math.max(0, math.min(1, info.engineHealth)) * 1000), row.plate })
        end
        setStored(row.plate, true)
    end
    removeWorld(id)
    return { ok = true, text = row and 'Véhicule rentré au garage de son propriétaire.' or 'Véhicule sans propriétaire retiré.' }
end)

actions.rename = function(src, p, data)
    local row, owner = access(p, data.plate)
    if not row or not owner then return fail('Seul le propriétaire peut renommer.') end
    local label = tostring(data.label or ''):sub(1, 64)
    if utf8.len(label) == nil then return fail('Nom invalide.') end
    touch(row.plate)
    MySQL.update.await('UPDATE ngrp_garage_vehicles SET label = ? WHERE plate = ?', { label ~= '' and label or nil, row.plate })
    return { ok = true }
end

local function nameOf(player)
    local i = player.getIdentity()
    return i and (i.firstname .. ' ' .. i.lastname) or GetPlayerName(player.source)
end

local function near(src, other)
    return distance(playerCoords(src), playerCoords(other)) <= 10.0
end

actions.keys = function(src, p, data)
    local row, owner = access(p, data.plate)
    if not row or not owner then return fail('Seul le propriétaire partage les clés.') end
    local players, holders = {}, {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local other = id ~= src and ZEX.GetPlayer(id)
        if other and near(src, id) then players[#players + 1] = { id = id, name = nameOf(other) } end
    end
    for _, k in ipairs(MySQL.query.await('SELECT character_id FROM ngrp_garage_keys WHERE plate = ?', { row.plate }) or {}) do
        local c = MySQL.single.await('SELECT firstname, lastname FROM zex_characters WHERE id = ?', { k.character_id })
        holders[#holders + 1] = { sharedWith = k.character_id, name = c and (c.firstname .. ' ' .. c.lastname) or 'Inconnu' }
    end
    return { ok = true, players = players, keyHolders = holders }
end

actions.giveKeys = function(src, p, data)
    local row, owner = access(p, data.plate)
    if not row or not owner then return fail('Seul le propriétaire partage les clés.') end
    local to = tonumber(data.target)
    local other = to and to ~= src and ZEX.GetPlayer(to)
    if not other or not near(src, to) then return fail('Cette personne est trop loin.') end
    MySQL.insert.await('INSERT IGNORE INTO ngrp_garage_keys (plate, character_id) VALUES (?, ?)', { row.plate, other.characterId })
    local id = inWorld(row.vehicle_key)
    if id then giveKey(to, id) end
    ZEX.Notify(to, 'On vous a confié les clés du véhicule ' .. row.plate, 'success')
    return done('Clés partagées.')
end

actions.revokeKeys = function(src, p, data)
    local row, owner = access(p, data.plate)
    if not row or not owner then return fail('Seul le propriétaire retire les clés.') end
    local who = tonumber(data.sharedWith)
    MySQL.update.await('DELETE FROM ngrp_garage_keys WHERE plate = ? AND character_id = ?', { row.plate, who })
    takeKey(who and ZEX.GetPlayerByCharacterId(who), row.vehicle_key)
    return done('Clés retirées.')
end

ZEX.RegisterServerCallback('ngrp_garage:api', function(src, action, data)
    if not ready then return fail('Le garage démarre encore.') end
    local p, run = ZEX.GetPlayer(src), actions[action]
    if not p or not run or type(data) ~= 'table' then return fail('Action impossible.') end
    if busy[src] then return fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, p, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_garage] %s : %s^7'):format(action, tostring(result)))
        return fail('Erreur du garage (voir la console).')
    end
    return result
end)

RegisterNetEvent('ngrp_garage:ready', function()
    local src = source
    if ready then SendGarages(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    busy[src] = nil
    if pending[src] then CreateThread(function() cancel(src) end) end
end)

CreateThread(function()
    while true do
        Wait(5000)
        for src, wanted in pairs(pending) do
            if os.time() - wanted.at > 40 then cancel(src) end
        end
    end
end)

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_garages (
        id INT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(60) NOT NULL, type VARCHAR(10) NOT NULL, job VARCHAR(32) NULL,
        x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL, spawns TEXT NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_garage_vehicles (
        plate VARCHAR(8) PRIMARY KEY, label VARCHAR(64) NULL, fuel FLOAT NULL, body FLOAT NULL, engine FLOAT NULL,
        impounded TINYINT NOT NULL DEFAULT 0, cost INT NOT NULL DEFAULT 0, release_at BIGINT NOT NULL DEFAULT 0,
        job_only TINYINT NOT NULL DEFAULT 0)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_garage_keys (
        plate VARCHAR(8) NOT NULL, character_id INT NOT NULL, PRIMARY KEY (plate, character_id))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_garage_catalog (
        id INT AUTO_INCREMENT PRIMARY KEY, garage_id INT NOT NULL, model VARCHAR(64) NOT NULL, label VARCHAR(64) NOT NULL,
        min_grade INT NOT NULL DEFAULT 0)]])
    for _, g in ipairs(MySQL.query.await('SELECT * FROM ngrp_garages') or {}) do
        local ok, spawns = pcall(json.decode, g.spawns or '[]')
        g.spawns = ok and spawns or {}
        Garages[g.id] = g
    end
    ready = true
    SendGarages()
end)

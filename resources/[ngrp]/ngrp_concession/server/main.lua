-- NGRP Concessionnaire : serveur. Les véhicules vendus sont ceux de ZEX (table zex_vehicles).
local Dealers = {}          -- id → concession
local ready = false
local busy, pending, tests, lastTest, contracts = {}, {}, {}, {}, {}
local contractId = 0

local POINTS = { showroom = true, preview = true, spawn = true, management = true, resell = true, test = true, finance = true }

local function fail(msg) return { ok = false, err = msg } end
local function done(msg, ui) return { ok = true, msg = msg, ui = ui } end

local function money(n)
    return (tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1 '):reverse():gsub('^ ', '')) .. ' €'
end

local function isAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
end

local function distance(a, b)
    if not a or not b then return math.huge end
    return #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z))
end

local function coords(src) return ZEX.GetPlayerCoords(src) end

local function nameOf(src)
    local p = ZEX.GetPlayer(src)
    local i = p and p.getIdentity()
    return i and (i.firstname .. ' ' .. i.lastname) or GetPlayerName(src) or 'Inconnu'
end

local function whole(v, min, max)
    v = math.floor(tonumber(v) or -1)
    if v < min or v > max then return nil end
    return v
end

local function text(v, max, default)
    v = tostring(v or ''):gsub('[%c<>]', ''):sub(1, max)
    if v == '' or utf8.len(v) == nil then return default end
    return v
end

local function cleanColour(c)
    if type(c) ~= 'table' then return nil end
    local out = {}
    for i = 1, 3 do
        out[i] = whole(c[i], 0, 255)
        if not out[i] then return nil end
    end
    return out
end

-- Véhicules du monde et clés ------------------------------------------------------------------

local function worldInfo(id)
    if math.type(id) ~= 'integer' or not ZexM.GetNetworkVehicle then return nil end
    return ZexM.GetNetworkVehicle(id)
end

local function inWorld(key)
    if not key or key == '' or not ZexM.GetNetworkVehicles then return nil end
    for _, v in pairs(ZexM.GetNetworkVehicles()) do
        if v.key == key then return v.id end
    end
end

local function occupied(id)
    for _ in pairs(ZexM.GetVehicleOccupants and ZexM.GetVehicleOccupants(id) or {}) do return true end
    return false
end

local function removeWorld(id)
    if not (ZexM.DeleteNetworkEntity and ZexM.DeleteNetworkEntity(id)) then DeleteEntity(id) end
end

local function freeSpot(s)
    for _, v in pairs(ZexM.GetNetworkVehicles and ZexM.GetNetworkVehicles() or {}) do
        local c = GetEntityCoords(v.id)
        if c and distance(c, s) < 3.0 then return false end
    end
    return true
end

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

local function allow(src, model)
    if ZexM.AllowCreation then ZexM.AllowCreation(src, not model:find('_preset%d*$') and model or nil, 1, 40) end
end

local function sameModel(id, model)
    return model:find('_preset%d*$') ~= nil or (GetEntityModel(id) & 0xFFFFFFFF) == (GetHashKey(model) & 0xFFFFFFFF)
end

-- Infos du garage NGRP, s'il est installé (ses tables peuvent ne pas exister).
local function isImpounded(plate)
    local ok, v = pcall(function()
        return MySQL.scalar.await('SELECT impounded FROM ngrp_garage_vehicles WHERE plate = ?', { plate })
    end)
    return ok and (v == true or v == 1)
end

local function forget(plate, keysOnly)
    pcall(function() MySQL.update.await('DELETE FROM ngrp_garage_keys WHERE plate = ?', { plate }) end)
    if not keysOnly then pcall(function() MySQL.update.await('DELETE FROM ngrp_garage_vehicles WHERE plate = ?', { plate }) end) end
end

local function owned(src, plate)
    for _, v in ipairs(ZEX.GetOwnedVehicles(src) or {}) do
        if v.plate == plate then return v end
    end
end

local function newPlate()
    local function letter() local n = math.random(1, 26) return ('ABCDEFGHIJKLMNOPQRSTUVWXYZ'):sub(n, n) end
    return letter() .. letter() .. ('%03d'):format(math.random(0, 999)) .. letter() .. letter()
end

-- Données --------------------------------------------------------------------------------------

local function persist(d)
    local copy = {}
    for k, v in pairs(d) do if k ~= 'id' then copy[k] = v end end
    MySQL.update.await('UPDATE ngrp_dealers SET data = ? WHERE id = ?', { json.encode(copy), d.id })
end

local function record(d, kind, amount, label)
    MySQL.insert.await('INSERT INTO ngrp_dealer_log (dealer_id, type, amount, label, at) VALUES (?, ?, ?, ?, ?)',
        { d.id, kind, amount, tostring(label):sub(1, 120), os.time() })
end

local function send(to)
    local out = {}
    for _, d in pairs(Dealers) do
        if d.enabled and d.points.showroom then
            out[#out + 1] = { id = d.id, label = d.label, blip = d.blip, resell = d.resell, points = d.points, expos = d.expos }
        end
    end
    TriggerClientEvent('ngrp_concession:dealers', to or -1, out)
end

local function vehicleIn(d, id)
    for i, v in ipairs(d.catalog) do
        if v.id == tonumber(id) then return v, i end
    end
end

local function byModel(d, model)
    for _, v in ipairs(d.catalog) do
        if v.model == tostring(model):lower() then return v end
    end
end

local function isMember(p, d) return d.mode == 'society' and p.job ~= nil and p.job.name == d.job end
local function isBoss(src, p, d) return isMember(p, d) and ZEX.IsBoss(src) end

local function bounds(v)
    local low = math.max(1, math.floor(v.wholesale * Config.MinMarkup))
    return low, math.max(low, math.floor(v.wholesale * Config.MaxMarkup))
end

-- La concession, si le joueur est près du point demandé.
local function dealerAt(src, id, kind, range)
    local d = Dealers[tonumber(id)]
    if not d or not d.enabled then return nil, 'Concession indisponible.' end
    local point = d.points[kind]
    if not point or distance(coords(src), point) > (range or 8.0) then return nil, 'Vous êtes trop loin.' end
    return d
end

local function canManage(src, p, d) return isAdmin(src) or isBoss(src, p, d) end

-- Le patron ou le staff, au point de gestion ou dans la concession.
local function managed(src, p, id)
    local d = Dealers[tonumber(id)]
    if not d then return nil, 'Concession introuvable.' end
    if not canManage(src, p, d) then return nil, 'Réservé au patron ou au staff.' end
    if distance(coords(src), d.points.showroom) > 60.0 and distance(coords(src), d.points.management) > 10.0 then
        return nil, 'Vous êtes trop loin de la concession.'
    end
    return d
end

-- Écrans ----------------------------------------------------------------------------------------

local function showroomUi(p, d)
    local list = {}
    for _, v in ipairs(d.catalog) do
        list[#list + 1] = { id = v.id, model = v.model, label = v.label, category = v.category, price = v.price,
            stock = d.mode == 'society' and v.stock or nil }
    end
    local ok, balance = pcall(function() return p.getAccountMoney(Config.PayAccount) end)
    return { type = 'showroom', dealer = d.id, label = d.label, vehicles = list, colours = Config.Colours,
        balance = ok and tonumber(balance) or nil, test = (d.points.test or d.points.spawn) ~= nil }
end

local function managementUi(src, p, d)
    local list, admin, boss = {}, isAdmin(src), isBoss(src, p, d)
    for _, v in ipairs(d.catalog) do
        local low, high = bounds(v)
        list[#list + 1] = { id = v.id, model = v.model, label = v.label, category = v.category, price = v.price,
            wholesale = v.wholesale, stock = v.stock, min = low, max = high }
    end
    return { type = 'management', dealer = d.id, label = d.label, society = d.mode == 'society',
        balance = d.mode == 'society' and ZEX.GetSocietyMoney(d.job) or nil, admin = admin, boss = boss,
        vehicles = list, expos = d.expos, maxExpos = Config.MaxExhibitions, colours = Config.Colours }
end

local function financeUi(src, p, d)
    return { type = 'finance', dealer = d.id, label = d.label, balance = ZEX.GetSocietyMoney(d.job) or 0, boss = isBoss(src, p, d),
        log = MySQL.query.await('SELECT type, amount, label, at FROM ngrp_dealer_log WHERE dealer_id = ? ORDER BY id DESC LIMIT ?',
            { d.id, Config.MaxLog }) or {} }
end

local function payout(d, v) return math.floor(v.wholesale * d.buyback / 100) end

local function resellUi(src, d)
    local list = {}
    for _, v in ipairs(ZEX.GetOwnedVehicles(src) or {}) do
        local entry = byModel(d, v.model)
        list[#list + 1] = { plate = v.plate, label = entry and entry.label or v.model,
            payout = entry and payout(d, entry) > 0 and payout(d, entry) or nil }
    end
    return { type = 'resell', dealer = d.id, label = d.label, percent = d.buyback, vehicles = list }
end

local models
local function modelList()
    if models then return models end
    models = {}
    local raw = LoadResourceFile('zexframework', 'modules/commands/vehicle_names.lua') or ''
    for spawn, name in (raw:match('%[%[\n?(.-)%]%]') or ''):gmatch('(%S+) ([^\r\n]+)') do
        if not spawn:find('_preset%d*$') then models[#models + 1] = { spawn, name } end
    end
    return models
end

local function adminUi(selected)
    local list = {}
    for _, d in pairs(Dealers) do
        local set = {}
        for kind in pairs(d.points) do set[kind] = true end
        list[#list + 1] = { id = d.id, label = d.label, mode = d.mode, job = d.job, enabled = d.enabled, blip = d.blip,
            resell = d.resell, buyback = d.buyback, set = set, catalog = d.catalog, expos = d.expos }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { type = 'admin', dealers = list, selected = selected, models = modelList(), job = Config.Job.name,
        colours = Config.Colours, maxExpos = Config.MaxExhibitions }
end

local actions = {}

actions.open = function(src, p, data)
    if data.kind == 'management' then
        local d, why = managed(src, p, data.dealer)
        if not d then return fail(why) end
        return done(nil, managementUi(src, p, d))
    end
    local kind = data.kind == 'finance' and 'finance' or data.kind == 'resell' and 'resell' or 'showroom'
    local d, why = dealerAt(src, data.dealer, kind)
    if not d then return fail(why) end
    if kind == 'finance' then
        if not isMember(p, d) and not isAdmin(src) then return fail('Réservé aux employés de la concession.') end
        if d.mode ~= 'society' then return fail('Cette concession n’a pas de caisse.') end
        return done(nil, financeUi(src, p, d))
    end
    if kind == 'resell' then
        if not d.resell then return fail('Rachat désactivé ici.') end
        return done(nil, resellUi(src, d))
    end
    if #d.catalog == 0 then return fail('Le catalogue est vide.') end
    return done(nil, showroomUi(p, d))
end

-- Achat et essai --------------------------------------------------------------------------------

actions.buy = function(src, p, data)
    local d, why = dealerAt(src, data.dealer, 'showroom', 20.0)
    if not d then return fail(why) end
    local v = vehicleIn(d, data.vehicle)
    if not v then return fail('Véhicule introuvable.') end
    local society = d.mode == 'society'
    if society and v.stock < 1 then return fail('Rupture de stock.') end
    if society and ZEX.GetSocietyMoney(d.job) == nil then return fail('Compte de la concession indisponible.') end
    if v.price < 1 then return fail('Prix invalide.') end

    local price = v.price
    if society then v.stock = v.stock - 1 end
    if not p.removeAccountMoney(Config.PayAccount, price, 'achat véhicule') then
        if society then v.stock = v.stock + 1 end
        return fail(('Il vous faut %s en banque.'):format(money(price)))
    end

    local colour = cleanColour(data.colour)
    local called, ok, plate = pcall(function()
        local good, result
        for _ = 1, 10 do
            good, result = ZEX.AddOwnedVehicle(src, v.model, newPlate(), { colour = colour })
            if good or result ~= 'taken' then break end
        end
        return good, result
    end)
    if not called or not ok then
        p.addAccountMoney(Config.PayAccount, price, 'achat annulé')
        if society then v.stock = v.stock + 1 end
        print(('^1[ngrp_concession] enregistrement refusé pour %s : %s^7'):format(v.model, tostring(called and plate or ok)))
        return fail('Le véhicule n’a pas pu être enregistré : vous êtes remboursé.')
    end
    if society then
        ZEX.AddSocietyMoney(d.job, price, 'vente ' .. v.model)
        record(d, 'vente', price, ('%s à %s'):format(v.label, nameOf(src)))
        persist(d)
    end

    local result = done(('%s acheté (%s), plaque %s.'):format(v.label, money(price), plate))
    local s = d.points.spawn
    if s and freeSpot(s) then
        pending[src] = { plate = plate, model = v.model, spawn = s, at = os.time() }
        allow(src, v.model)
        result.spawn = { model = v.model, plate = plate, x = s.x, y = s.y, z = s.z, h = s.h, colour = colour }
    else
        result.msg = result.msg .. ' Il vous attend au garage.'
    end
    return result
end

actions.spawned = function(src, p, data)
    local wanted = pending[src]
    pending[src] = nil
    if not wanted then return fail('Demande expirée : le véhicule est au garage.') end
    local id = data.net
    local info = worldInfo(id)
    if not info or not info.key or distance(GetEntityCoords(id), wanted.spawn) > 40.0 or not sameModel(id, wanted.model) then
        return fail('Livraison impossible : le véhicule est au garage.')
    end
    local ok, why = ZEX.LinkVehicle(wanted.plate, id)
    if not ok then
        print(('^3[ngrp_concession] %s : véhicule non relié (%s)^7'):format(wanted.plate, tostring(why)))
        return fail('Livraison impossible : le véhicule est au garage.')
    end
    ZEX.SetVehicleStored(wanted.plate, false)
    giveKey(src, id)
    pcall(function() exports.zex_fuel:SetFuel(id, 100.0) end)
    return done('Véhicule livré. Bonne route !')
end

local function endTest(src)
    local t = tests[src]
    tests[src] = nil
    if not t or not t.net then return t end
    local p = ZEX.GetPlayer(src)
    if t.key then takeKey(p, t.key) end
    local info = worldInfo(t.net)
    if info and info.key == t.key then removeWorld(t.net) end
    return t
end

actions.test = function(src, p, data)
    local d, why = dealerAt(src, data.dealer, 'showroom', 20.0)
    if not d then return fail(why) end
    local v = vehicleIn(d, data.vehicle)
    local s = d.points.test or d.points.spawn
    if not v or not s then return fail('Essai indisponible.') end
    if tests[src] then return fail('Un essai est déjà en cours.') end
    if lastTest[src] and os.time() - lastTest[src] < Config.TestDrive.cooldown then return fail('Patientez avant un nouvel essai.') end
    if not freeSpot(s) then return fail('La piste d’essai est encombrée.') end
    tests[src] = { model = v.model, spawn = s, back = coords(src), at = os.time() }
    allow(src, v.model)
    local result = done()
    result.test = { model = v.model, plate = 'ESSAI', x = s.x, y = s.y, z = s.z, h = s.h, colour = cleanColour(data.colour),
        seconds = Config.TestDrive.seconds }
    return result
end

actions.testStarted = function(src, p, data)
    local t = tests[src]
    if not t or t.net then return fail('Essai expiré.') end
    local info = worldInfo(data.net)
    if not info or not info.key or distance(GetEntityCoords(data.net), t.spawn) > 40.0 or not sameModel(data.net, t.model) then
        tests[src] = nil
        return fail('L’essai n’a pas pu démarrer.')
    end
    t.net, t.key, t.ends = data.net, info.key, os.time() + Config.TestDrive.seconds
    lastTest[src] = os.time()
    giveKey(src, data.net)
    pcall(function() exports.zex_fuel:SetFuel(data.net, 100.0) end)
    return done(('Essai : %d secondes.'):format(Config.TestDrive.seconds))
end

actions.testEnd = function(src)
    local t = endTest(src)
    local result = done('Essai terminé.')
    if t and t.back then result.back = { x = t.back.x, y = t.back.y, z = t.back.z } end
    return result
end

-- Gestion : prix, stock, expositions ------------------------------------------------------------

actions.price = function(src, p, data)
    local d, why = managed(src, p, data.dealer)
    if not d then return fail(why) end
    local v = vehicleIn(d, data.vehicle)
    local price = whole(data.price, 1, Config.MaxMoney)
    if not v or not price then return fail('Prix invalide.') end
    if not isAdmin(src) then
        local low, high = bounds(v)
        if price < low or price > high then return fail(('Prix autorisé : de %s à %s.'):format(money(low), money(high))) end
    end
    v.price = price
    persist(d)
    return done('Prix mis à jour.', managementUi(src, p, d))
end

actions.order = function(src, p, data)
    local d, why = managed(src, p, data.dealer)
    if not d then return fail(why) end
    if not isBoss(src, p, d) then return fail('Seul le patron commande du stock.') end
    local v, qty = vehicleIn(d, data.vehicle), whole(data.qty, 1, Config.MaxStockOrder)
    if not v or not qty then return fail('Quantité invalide.') end
    local cost = v.wholesale * qty
    if cost < 1 then return fail('Prix de gros non défini.') end
    if not ZEX.RemoveSocietyMoney(d.job, cost, 'stock ' .. v.model) then return fail('La caisse ne suffit pas.') end
    v.stock = v.stock + qty
    record(d, 'stock', -cost, ('+%d %s'):format(qty, v.label))
    persist(d)
    return done(('Stock +%d (%s).'):format(qty, money(cost)), managementUi(src, p, d))
end

local function refreshed(src, p, d, data, msg)
    return done(msg, data.admin and isAdmin(src) and adminUi(d.id) or managementUi(src, p, d))
end

actions.expo = function(src, p, data)
    local d, why = managed(src, p, data.dealer)
    if not d then return fail(why) end
    local v = vehicleIn(d, data.vehicle)
    if not v then return fail('Véhicule introuvable.') end
    if #d.expos >= Config.MaxExhibitions then return fail(('Maximum %d véhicules exposés.'):format(Config.MaxExhibitions)) end
    local c = coords(src)
    d.expos[#d.expos + 1] = { model = v.model, label = v.label, x = c.x, y = c.y, z = c.z, h = tonumber(data.h) or 0.0,
        colour = cleanColour(data.colour) }
    persist(d)
    send()
    return refreshed(src, p, d, data, v.label .. ' exposé ici.')
end

actions.expoRemove = function(src, p, data)
    local d, why = managed(src, p, data.dealer)
    if not d then return fail(why) end
    if not d.expos[tonumber(data.index)] then return fail('Exposition introuvable.') end
    table.remove(d.expos, tonumber(data.index))
    persist(d)
    send()
    return refreshed(src, p, d, data, 'Exposition retirée.')
end

-- Caisse ----------------------------------------------------------------------------------------

local function cash(src, p, data, deposit)
    local d, why = dealerAt(src, data.dealer, 'finance')
    if not d then return fail(why) end
    if not isBoss(src, p, d) then return fail('Réservé au patron.') end
    local amount = whole(data.amount, 1, Config.MaxMoney)
    if not amount then return fail('Montant invalide.') end
    if deposit then
        if not p.removeAccountMoney('bank', amount, 'dépôt concession') then return fail('Fonds insuffisants en banque.') end
        if not ZEX.AddSocietyMoney(d.job, amount, 'dépôt') then
            p.addAccountMoney('bank', amount, 'dépôt annulé')
            return fail('Dépôt refusé.')
        end
    else
        if not ZEX.RemoveSocietyMoney(d.job, amount, 'retrait') then return fail('La caisse ne suffit pas.') end
        if not p.addAccountMoney('bank', amount, 'retrait concession') then
            ZEX.AddSocietyMoney(d.job, amount, 'retrait annulé')
            return fail('Retrait refusé.')
        end
    end
    record(d, deposit and 'dépôt' or 'retrait', deposit and amount or -amount, nameOf(src))
    return done((deposit and 'Dépôt de %s.' or 'Retrait de %s.'):format(money(amount)), financeUi(src, p, d))
end

actions.deposit = function(src, p, data) return cash(src, p, data, true) end
actions.withdraw = function(src, p, data) return cash(src, p, data, false) end

-- Rachat ----------------------------------------------------------------------------------------

actions.sell = function(src, p, data)
    local d, why = dealerAt(src, data.dealer, 'resell', Config.ResellDistance)
    if not d then return fail(why) end
    if not d.resell then return fail('Rachat désactivé ici.') end
    local car = owned(src, data.plate)
    if not car then return fail('Véhicule introuvable.') end
    if isImpounded(car.plate) then return fail('Ce véhicule est en fourrière.') end
    local entry = byModel(d, car.model)
    local value = entry and payout(d, entry) or 0
    if value < 1 then return fail('Ce modèle n’est pas racheté ici.') end
    local id = inWorld(car.key)
    if id and (occupied(id) or distance(GetEntityCoords(id), d.points.resell) > Config.ResellDistance) then
        return fail('Amenez le véhicule au point de rachat et descendez.')
    end
    if not id and not car.stored then return fail('Rangez d’abord ce véhicule au garage.') end

    local society = d.mode == 'society'
    if society and not ZEX.RemoveSocietyMoney(d.job, value, 'rachat ' .. car.plate) then
        return fail('La concession n’a pas les fonds.')
    end
    if not ZEX.RemoveOwnedVehicle(car.plate) then
        if society then ZEX.AddSocietyMoney(d.job, value, 'rachat annulé') end
        return fail('Le rachat a échoué.')
    end
    takeKey(p, car.key)
    if id then removeWorld(id) end
    forget(car.plate)
    p.addAccountMoney('bank', value, 'rachat véhicule')
    if society then
        entry.stock = entry.stock + 1
        record(d, 'rachat', -value, ('%s de %s'):format(entry.label, nameOf(src)))
        persist(d)
    end
    return done(('Véhicule repris : +%s en banque.'):format(money(value)), resellUi(src, d))
end

-- Contrat de vente entre joueurs ----------------------------------------------------------------

actions.contract = function(src)
    local cars, buyers = {}, {}
    for _, v in ipairs(ZEX.GetOwnedVehicles(src) or {}) do
        if not isImpounded(v.plate) then cars[#cars + 1] = { plate = v.plate, label = v.model } end
    end
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= src and ZEX.GetPlayer(id) and distance(coords(src), coords(id)) <= Config.Contract.distance then
            buyers[#buyers + 1] = { id = id, name = nameOf(id) }
        end
    end
    return done(nil, { type = 'contract', vehicles = cars, buyers = buyers })
end

actions.offer = function(src, p, data)
    local to, price = tonumber(data.target), whole(data.price, 1, Config.MaxMoney)
    local other = to and to ~= src and ZEX.GetPlayer(to)
    if not other or distance(coords(src), coords(to)) > Config.Contract.distance then return fail('Cette personne est trop loin.') end
    if not price then return fail('Prix invalide.') end
    local car = owned(src, data.plate)
    if not car or isImpounded(car.plate) then return fail('Ce véhicule ne peut pas être vendu.') end
    for id, c in pairs(contracts) do
        if c.expires < os.time() then contracts[id] = nil
        elseif c.seller == src then return fail('Vous avez déjà un contrat en attente.') end
    end
    contractId = contractId + 1
    contracts[contractId] = { seller = src, sellerChar = p.characterId, buyer = to, buyerChar = other.characterId,
        plate = car.plate, price = price, expires = os.time() + Config.Contract.seconds }
    TriggerClientEvent('ngrp_concession:contract', to,
        { type = 'offer', id = contractId, seller = nameOf(src), label = car.model, plate = car.plate, price = price })
    return done('Contrat envoyé.')
end

actions.answer = function(src, p, data)
    local id = tonumber(data.id)
    local c = id and contracts[id]
    if not c or c.buyer ~= src or c.expires < os.time() or c.buyerChar ~= p.characterId then return fail('Contrat expiré.') end
    contracts[id] = nil
    local seller = ZEX.GetPlayer(c.seller)
    if not data.accept then
        if seller then ZEX.Notify(c.seller, 'Votre contrat a été refusé.', 'error') end
        return done('Contrat refusé.')
    end
    if not seller or seller.characterId ~= c.sellerChar then return fail('Le vendeur n’est plus là.') end
    if distance(coords(src), coords(c.seller)) > 10.0 then return fail('Le vendeur est trop loin.') end
    local car = owned(c.seller, c.plate)
    if not car or isImpounded(c.plate) then return fail('Ce véhicule n’est plus disponible.') end
    local account = data.pay == 'money' and 'money' or 'bank'
    if not p.removeAccountMoney(account, c.price, 'achat véhicule ' .. c.plate) then return fail('Fonds insuffisants.') end
    if not ZEX.TransferVehicle(c.plate, src) then
        p.addAccountMoney(account, c.price, 'vente annulée')
        return fail('Le transfert a échoué.')
    end
    seller.addAccountMoney(account, c.price, 'vente véhicule ' .. c.plate)
    takeKey(seller, car.key)
    forget(c.plate, true)
    local world = inWorld(car.key)
    if world then giveKey(src, world) end
    ZEX.Notify(c.seller, ('Véhicule %s vendu : +%s.'):format(c.plate, money(c.price)), 'success')
    return done(('Véhicule %s acheté.'):format(c.plate))
end

-- Staff -----------------------------------------------------------------------------------------

actions.admin = function(src, p, data)
    if not isAdmin(src) then return fail('Réservé au staff.') end
    local op = data.op
    if op == 'list' then return done(nil, adminUi()) end
    if op == 'create' then
        local d = { label = text(data.label, 48, 'Concession'), mode = 'automatic', job = Config.Job.name, enabled = true, blip = true,
            resell = false, buyback = Config.BuybackPercent, points = {}, catalog = {}, expos = {}, nextId = 1 }
        d.id = MySQL.insert.await('INSERT INTO ngrp_dealers (data) VALUES (?)', { '{}' })
        Dealers[d.id] = d
        persist(d)
        return done('Concession créée. Placez maintenant le showroom.', adminUi(d.id))
    end
    local d = Dealers[tonumber(data.id)]
    if not d then return fail('Concession introuvable.') end
    local msg = 'Enregistré.'
    if op == 'save' then
        d.label = text(data.label, 48, d.label)
        d.mode = data.mode == 'society' and 'society' or 'automatic'
        d.job = text(tostring(data.job or ''):lower():gsub('%s', ''), 32, Config.Job.name)
        d.enabled, d.blip, d.resell = data.enabled == true, data.blip == true, data.resell == true
        d.buyback = whole(data.buyback, 0, 100) or d.buyback
        if d.mode == 'society' and ZEX.GetSocietyMoney(d.job) == nil then msg = 'Enregistré, mais ce métier n’existe pas.' end
    elseif op == 'point' and POINTS[data.kind] then
        local c = coords(src)
        d.points[data.kind] = { x = c.x, y = c.y, z = c.z, h = tonumber(data.h) or 0.0 }
        msg = 'Point placé ici.'
    elseif op == 'clear' and POINTS[data.kind] then
        d.points[data.kind] = nil
        msg = 'Point retiré.'
    elseif op == 'delete' then
        MySQL.update.await('DELETE FROM ngrp_dealers WHERE id = ?', { d.id })
        MySQL.update.await('DELETE FROM ngrp_dealer_log WHERE dealer_id = ?', { d.id })
        Dealers[d.id] = nil
        send()
        return done('Concession supprimée.', adminUi())
    elseif op == 'addVehicle' then
        local model = tostring(data.model or ''):lower():gsub('[^%w_]', ''):sub(1, 60)
        local price, wholesale = whole(data.price, 1, Config.MaxMoney), whole(data.wholesale, 1, Config.MaxMoney)
        if model == '' or not price or not wholesale then return fail('Modèle, prix et prix de gros sont obligatoires.') end
        if byModel(d, model) then return fail('Ce modèle est déjà au catalogue.') end
        d.catalog[#d.catalog + 1] = { id = d.nextId, model = model, label = text(data.label, 48, model),
            category = text(data.category, 24, 'Divers'), price = price, wholesale = wholesale, stock = 0 }
        d.nextId = d.nextId + 1
        msg = 'Véhicule ajouté.'
    elseif op == 'removeVehicle' then
        local v, i = vehicleIn(d, data.vehicle)
        if not v then return fail('Véhicule introuvable.') end
        table.remove(d.catalog, i)
        msg = 'Véhicule retiré.'
    else
        return fail('Action inconnue.')
    end
    persist(d)
    send()
    return done(msg, adminUi(d.id))
end

ZEX.RegisterServerCallback('ngrp_concession:api', function(src, action, data)
    if not ready then return fail('La concession démarre encore.') end
    local p, run = ZEX.GetPlayer(src), actions[action]
    if not p or not run or type(data) ~= 'table' then return fail('Action impossible.') end
    if busy[src] then return fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, p, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_concession] %s : %s^7'):format(action, tostring(result)))
        return fail('Erreur de la concession (voir la console).')
    end
    return result
end)

RegisterNetEvent('ngrp_concession:ready', function()
    local src = source
    if ready then send(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    busy[src], pending[src], lastTest[src] = nil, nil, nil
    endTest(src)
    for id, c in pairs(contracts) do
        if c.seller == src or c.buyer == src then contracts[id] = nil end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(tests) do endTest(src) end
end)

CreateThread(function()
    while true do
        Wait(3000)
        for src, t in pairs(tests) do
            if (t.net and os.time() > t.ends + 8) or (not t.net and os.time() - t.at > 40) then endTest(src) end
        end
    end
end)

MySQL.ready(function()
    MySQL.query.await('CREATE TABLE IF NOT EXISTS ngrp_dealers (id INT AUTO_INCREMENT PRIMARY KEY, data LONGTEXT NOT NULL)')
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_dealer_log (
        id INT AUTO_INCREMENT PRIMARY KEY, dealer_id INT NOT NULL, type VARCHAR(12) NOT NULL, amount BIGINT NOT NULL,
        label VARCHAR(120) NOT NULL, at BIGINT NOT NULL, INDEX (dealer_id))]])
    for _, row in ipairs(MySQL.query.await('SELECT id, data FROM ngrp_dealers') or {}) do
        local ok, d = pcall(json.decode, row.data)
        if ok and type(d) == 'table' and d.label then
            d.id, d.points, d.catalog, d.expos = row.id, d.points or {}, d.catalog or {}, d.expos or {}
            Dealers[d.id] = d
        end
    end
    ZEX.RegisterJob(Config.Job.name, { label = Config.Job.label, grades = Config.Grades })
    ready = true
    send()
end)

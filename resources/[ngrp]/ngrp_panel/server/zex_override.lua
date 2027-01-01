-- Chargé en dernier : remplace les actions qui ne peuvent pas marcher telles quelles avec ZEX.

local function unavailable() return false, 'unavailable' end

-- ZEX n'a pas de garage comme ESX : la base des véhicules n'est pas gérée par le panel.
for _, name in ipairs({ 'inventory.open' }) do
    local handler = AAAdmin.Handlers[name]
    if handler then handler.fn = unavailable end
end

-- L'anti-triche de ZexM : on le prévient avant un déplacement fait par le staff.
function AAAdmin.AnticheatBypass(src, seconds)
    if ZexM.SetPlayerAuthority then pcall(ZexM.SetPlayerAuthority, src, 'teleport', math.min(seconds or 15, 60)) end
end

-- Réanimer et soigner : ZEX décide de la mort.
function AAAdmin.Revive(target)
    if ZEX.IsDead(target) then ZEX.Revive(target) else TriggerClientEvent('aa_admin:action', target, 'revive') end
end
function AAAdmin.Heal(target)
    if ZexM.AllowHealing then pcall(ZexM.AllowHealing, target, 10) end
    if ZEX.IsDead(target) then ZEX.Revive(target) end
    TriggerClientEvent('aa_admin:action', target, 'heal')
end

AAAdmin.Rpc('player.feed', { perm = 'player_feed', target = 'online' }, function(src, _, ctx)
    ZEX.SetStatus(ctx.target.src, 'hunger', 100)
    ZEX.SetStatus(ctx.target.src, 'thirst', 100)
    AAAdmin.Log(src, 'feed', ctx.target.identifier, ctx.target.name, nil)
    return true
end)

-- Le serveur autorise la création du véhicule que le staff demande.
local spawn = AAAdmin.Handlers['vehicle.spawn']
if spawn then
    local fn = spawn.fn
    spawn.fn = function(src, data, ctx)
        if ZexM.AllowCreation then pcall(ZexM.AllowCreation, src, nil, 1, 20) end
        return fn(src, data, ctx)
    end
end

-- Sociétés : les comptes des métiers de ZEX ------------------------------------------------------

AAAdmin.Rpc('society.list', { perm = 'society_manage', duty = false, cooldown = 300 }, function()
    local rows = MySQL.query.await('SELECT job, amount AS money FROM zex_society') or {}
    for _, row in ipairs(rows) do
        row.name = 'society_' .. row.job
        row.label = AAAdmin.JobLabel(row.job)
    end
    table.sort(rows, function(a, b) return a.label:lower() < b.label:lower() end)
    return rows
end)

AAAdmin.Rpc('society.transaction', { perm = 'society_manage', cooldown = 500 }, function(src, data)
    local job = AAAdmin.Str(data.name, 100):match('^society_([%w_]+)$')
    local amount = AAAdmin.Int(data.amount, 1, Config.Money.maxPerAction)
    if not job or not amount then return false, 'invalid' end
    local ok
    if data.action == 'withdraw' then ok = ZEX.RemoveSocietyMoney(job, amount, 'Administration')
    elseif data.action == 'deposit' then ok = ZEX.AddSocietyMoney(job, amount, 'Administration')
    else return false, 'invalid' end
    if not ok then return false, data.action == 'withdraw' and 'insufficient_funds' or 'failed' end
    AAAdmin.Log(src, data.action == 'withdraw' and 'society_withdraw' or 'society_deposit', nil, nil, { societe = AAAdmin.JobLabel(job), montant = amount })
    return true
end)

-- Météo et heure : celles de ZexM -------------------------------------------------------------

AAAdmin.Rpc('weather.get', { perm = { 'server_weather', 'server_time', 'server_blackout' }, duty = false }, function()
    local types = {}
    for name in pairs(Config.Weathers) do types[#types + 1] = name end
    table.sort(types)
    return { available = true, types = types, blackout = false }
end)

-- Les météos proposées au staff, à renseigner : nom affiché = 'nom dans le moteur'.
Config.Weathers = Config.Weathers or {}

AAAdmin.Rpc('weather.set', { perm = 'server_weather', cooldown = 1500 }, function(src, data)
    local weather = tostring(data.weather or ''):lower()
    if not Config.Weathers[weather] then return false, 'invalid' end
    if ZexM.SetWorldWeather(Config.Weathers[weather], 15) == false then return false, 'failed' end
    AAAdmin.Log(src, 'weather', nil, nil, { meteo = weather })
    return true
end)

AAAdmin.Rpc('time.set', { perm = 'server_time', cooldown = 1500 }, function(src, data)
    local h, m = AAAdmin.Int(data.hours, 0, 23), AAAdmin.Int(data.mins, 0, 59) or 0
    if not h then return false, 'invalid' end
    ZexM.SetWorldTime(h, m)
    AAAdmin.Log(src, 'time', nil, nil, { heure = ('%02d:%02d'):format(h, m) })
    return true
end)

AAAdmin.Rpc('blackout.set', { perm = 'server_blackout', cooldown = 1500 }, unavailable)

-- Inventaire : celui de ZEX --------------------------------------------------------------------

local function itemLabel(name)
    local def = (ZEX.GetItems() or {})[name]
    return def and def.label or name
end

local function rows(player)
    local list = {}
    for _, o in ipairs(player.getInventory() or {}) do
        local name = o.name or o.item
        list[#list + 1] = { name = name, label = o.label or itemLabel(name), count = o.count, slot = o.slot, weight = o.weight, metadata = o.data }
    end
    table.sort(list, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
    return list
end

AAAdmin.Rpc('inventory.get', { perm = 'player_inventory_view', target = 'any', duty = false, cooldown = 200 }, function(_, _, ctx)
    local p = ctx.target.online and ZEX.GetPlayer(ctx.target.src)
    if not p then return false, 'offline' end
    return { online = true, items = rows(p), weight = p.getWeight(), maxWeight = p.getMaxWeight() }
end)

AAAdmin.Rpc('inventory.items', { perm = { 'inventory_give', 'player_inventory_view' }, duty = false, cooldown = 2000 }, function()
    local list = {}
    for name, def in pairs(ZEX.GetItems() or {}) do list[#list + 1] = { name = name, label = def.label or name } end
    table.sort(list, function(a, b) return a.label:lower() < b.label:lower() end)
    return list
end)

AAAdmin.Rpc('inventory.give', { perm = 'inventory_give', target = 'online', cooldown = 300 }, function(src, data, ctx)
    local t = ctx.target
    local name, count = AAAdmin.Str(data.name, 80), AAAdmin.Int(data.count, 1, 100000)
    local p = ZEX.GetPlayer(t.src)
    if not p or name == '' or not count then return false, 'invalid' end
    if not (ZEX.GetItems() or {})[name] then return false, 'unknown_item' end
    if not p.addItem(name, count) then return false, 'give_failed' end
    AAAdmin.Notify(t.src, ('Tu as reçu %sx %s.'):format(count, itemLabel(name)), 'success', 'Administration')
    AAAdmin.Log(src, 'inv_give', t.identifier, t.name, { objet = itemLabel(name), code = name, quantite = count })
    return true
end)

AAAdmin.Rpc('inventory.remove', { perm = 'player_inventory_remove', target = 'online', hostile = true, cooldown = 200 }, function(src, data, ctx)
    local t = ctx.target
    local name, count = AAAdmin.Str(data.name, 64), AAAdmin.Int(data.count, 1, 1000000)
    local slot = AAAdmin.Int(data.slot, 1, 1000)
    local p = ZEX.GetPlayer(t.src)
    if not p or name == '' or not count then return false, 'invalid' end
    if not p.removeItem(name, count, slot) then return false, 'remove_failed' end
    AAAdmin.Log(src, 'inv_remove', t.identifier, t.name, { objet = name, quantite = count, emplacement = slot })
    return true
end)

AAAdmin.Rpc('inventory.setCount', { perm = { 'inventory_give', 'player_inventory_remove' }, target = 'online', cooldown = 300 }, function(src, data, ctx)
    local t = ctx.target
    local name, slot = AAAdmin.Str(data.name, 64), AAAdmin.Int(data.slot, 1, 1000)
    local count = AAAdmin.Int(data.count, 0, 1000000)
    local p = ZEX.GetPlayer(t.src)
    if not p or name == '' or not slot or not count then return false, 'invalid' end
    local current
    for _, o in ipairs(rows(p)) do if o.slot == slot and o.name == name then current = o.count end end
    if not current then return false, 'not_found' end
    if count > current then
        if not AAAdmin.HasPerm(src, 'inventory_give') then return false, 'no_permission' end
        if not p.addItem(name, count - current) then return false, 'give_failed' end
    elseif count < current then
        if not AAAdmin.HasPerm(src, 'player_inventory_remove') then return false, 'no_permission' end
        if not AAAdmin.CanTarget(src, t) then return false, 'protected' end
        if not p.removeItem(name, current - count, slot) then return false, 'remove_failed' end
    end
    AAAdmin.Log(src, 'inv_set', t.identifier, t.name, { objet = itemLabel(name), code = name, emplacement = slot, avant = current, apres = count })
    return { count = count }
end)

AAAdmin.Rpc('inventory.clear', { perm = 'inventory_clear', target = 'online', hostile = true, cooldown = 2000 }, function(src, _, ctx)
    local t = ctx.target
    local p = ZEX.GetPlayer(t.src)
    if not p then return false, 'offline' end
    for _, o in ipairs(rows(p)) do p.removeItem(o.name, o.count, o.slot) end
    AAAdmin.Log(src, 'inv_clear', t.identifier, t.name, nil)
    return true
end)

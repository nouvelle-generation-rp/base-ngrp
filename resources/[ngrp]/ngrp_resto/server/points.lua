-- Les lieux, placés en jeu par le staff avec /resto ; et la lecture de la base au démarrage.
local A = Resto.Actions

local function send(target)
    local list = {}
    for _, p in pairs(Resto.Points) do
        if Resto.Kinds[p.kind].text then list[#list + 1] = { id = p.id, kind = p.kind, job = p.job, x = p.x, y = p.y, z = p.z } end
    end
    TriggerClientEvent('ngrp_resto:points', target or -1, list)
end

RegisterNetEvent('ngrp_resto:ready', function()
    if Resto.Ready then send(source) end
end, { debit = 1 })

local function adminUi(src, job)
    local d = { type = 'admin', job = job, companies = {}, kinds = {}, points = {} }
    for name, c in pairs(Config.Companies) do d.companies[#d.companies + 1] = { id = name, label = c.label } end
    table.sort(d.companies, function(a, b) return a.label < b.label end)
    for _, k in ipairs(Config.Points) do d.kinds[#d.kinds + 1] = { id = k.id, label = k.label } end
    for _, p in pairs(Resto.Points) do
        local m = Resto.Distance(src, p)
        d.points[#d.points + 1] = { id = p.id, job = p.job, kind = p.kind, label = Resto.Kinds[p.kind].label, distance = m < math.huge and math.floor(m) or nil }
    end
    table.sort(d.points, function(a, b) return a.id < b.id end)
    return d
end

function A.admin(src, data)
    if not Resto.IsAdmin(src) then return Resto.Fail('Réservé au staff.') end
    local job = type(data.job) == 'string' and Config.Companies[data.job] and data.job or nil
    if data.op == 'list' then return Resto.Done(nil, adminUi(src, job)) end
    if data.op == 'create' then
        local here = ZEX.GetPlayerCoords(src)
        if not job or type(data.kind) ~= 'string' or not Resto.Kinds[data.kind] then return Resto.Fail('Choisissez un lieu.') end
        if not here then return Resto.Fail('Position introuvable.') end
        local p = { kind = data.kind, job = job, x = here.x, y = here.y, z = here.z }
        p.id = MySQL.insert.await('INSERT INTO ngrp_resto_points (kind, job, x, y, z) VALUES (?, ?, ?, ?, ?)', { p.kind, p.job, p.x, p.y, p.z })
        if not p.id then return Resto.Fail('La base ne répond pas.') end
        Resto.Points[p.id] = p
        send()
        return Resto.Done(Resto.Kinds[p.kind].label .. ' : placé ici.', adminUi(src, job))
    end
    if data.op == 'delete' then
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        if not Resto.Points[id] then return Resto.Fail('Lieu introuvable.') end
        MySQL.update.await('DELETE FROM ngrp_resto_points WHERE id = ?', { id })
        Resto.Points[id] = nil
        send()
        return Resto.Done('Lieu supprimé.', adminUi(src, job))
    end
    return Resto.Fail('Action inconnue.')
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_resto_points (id INT AUTO_INCREMENT PRIMARY KEY, kind VARCHAR(20) NOT NULL, job VARCHAR(32) NOT NULL,
        x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_resto_recipes (id INT AUTO_INCREMENT PRIMARY KEY, job VARCHAR(32) NOT NULL, mode VARCHAR(8) NOT NULL,
        label VARCHAR(64) NOT NULL, price INT NOT NULL, ingredients VARCHAR(400) NOT NULL, KEY job (job))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_resto_log (id INT AUTO_INCREMENT PRIMARY KEY, job VARCHAR(32) NOT NULL, actor VARCHAR(100) NOT NULL,
        kind VARCHAR(20) NOT NULL, text VARCHAR(200) NOT NULL, amount INT NOT NULL DEFAULT 0, created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY job_date (job, created_at))]])
    MySQL.query.await('DELETE FROM ngrp_resto_log WHERE created_at < NOW() - INTERVAL ? DAY', { Config.LogDays })
    for job in pairs(Config.Companies) do Resto.Recipes[job] = {} end
    for _, row in ipairs(MySQL.query.await('SELECT id, kind, job, x, y, z FROM ngrp_resto_points') or {}) do
        if Resto.Kinds[row.kind] and Config.Companies[row.job] then
            Resto.Points[row.id] = { id = row.id, kind = row.kind, job = row.job, x = row.x + 0.0, y = row.y + 0.0, z = row.z + 0.0 }
        end
    end
    for _, row in ipairs(MySQL.query.await('SELECT id, job, mode, label, price, ingredients FROM ngrp_resto_recipes ORDER BY id') or {}) do
        local ok, l = pcall(json.decode, row.ingredients)
        if Resto.Recipes[row.job] and ok and type(l) == 'table' and #l > 0 then
            table.insert(Resto.Recipes[row.job], { id = row.id, mode = row.mode, label = row.label, price = row.price, ingredients = l })
        end
    end
    Resto.Ready = true
    send()
end)

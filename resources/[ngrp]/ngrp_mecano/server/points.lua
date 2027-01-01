-- Ateliers et comptoirs, placés en jeu par le staff avec /atelier ; et la lecture de la base au démarrage.
local A = Mecano.Actions

local function send(target)
    local list = {}
    for _, p in pairs(Mecano.Points) do list[#list + 1] = { id = p.id, kind = p.kind, job = p.job, x = p.x, y = p.y, z = p.z } end
    TriggerClientEvent('ngrp_mecano:points', target or -1, list)
end

RegisterNetEvent('ngrp_mecano:ready', function()
    if Mecano.Ready then send(source) end
end, { debit = 1 })

local function label(p) return ('%s : %s'):format(Config.Companies[p.job].label, Config.Points[p.kind].label) end

local function adminUi(src)
    local list, kinds = {}, {}
    for _, p in pairs(Mecano.Points) do
        local d = Mecano.Distance(src, p)
        list[#list + 1] = { id = p.id, label = label(p), distance = d < math.huge and math.floor(d) or nil }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    for job in pairs(Config.Companies) do
        for kind in pairs(Config.Points) do kinds[#kinds + 1] = { job = job, kind = kind, label = label({ job = job, kind = kind }) } end
    end
    table.sort(kinds, function(a, b) return a.label < b.label end)
    return { type = 'admin', points = list, kinds = kinds, radius = math.floor(Config.WorkshopRadius) }
end

function A.admin(src, data)
    if not Mecano.IsAdmin(src) then return Mecano.Fail('Réservé au staff.') end
    if data.op == 'list' then return Mecano.Done(nil, adminUi(src)) end
    if data.op == 'create' then
        local here = ZEX.GetPlayerCoords(src)
        if type(data.kind) ~= 'string' or not Config.Points[data.kind] or type(data.job) ~= 'string' or not Config.Companies[data.job] then return Mecano.Fail('Choisissez un lieu.') end
        if not here then return Mecano.Fail('Position introuvable.') end
        local p = { kind = data.kind, job = data.job, x = here.x, y = here.y, z = here.z }
        p.id = MySQL.insert.await('INSERT INTO ngrp_mecano_points (kind, job, x, y, z) VALUES (?, ?, ?, ?, ?)', { p.kind, p.job, p.x, p.y, p.z })
        if not p.id then return Mecano.Fail('La base ne répond pas.') end
        Mecano.Points[p.id] = p
        send()
        return Mecano.Done('Placé ici.', adminUi(src))
    end
    if data.op == 'delete' then
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        if not Mecano.Points[id] then return Mecano.Fail('Lieu introuvable.') end
        MySQL.update.await('DELETE FROM ngrp_mecano_points WHERE id = ?', { id })
        Mecano.Points[id] = nil
        send()
        return Mecano.Done('Lieu supprimé.', adminUi(src))
    end
    return Mecano.Fail('Action inconnue.')
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_mecano_points (id INT AUTO_INCREMENT PRIMARY KEY, kind VARCHAR(20) NOT NULL, job VARCHAR(32) NOT NULL,
        x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_mecano_vehicles (plate VARCHAR(8) PRIMARY KEY, freins FLOAT NOT NULL DEFAULT 100, huile FLOAT NOT NULL DEFAULT 100,
        bougies FLOAT NOT NULL DEFAULT 100, pneus FLOAT NOT NULL DEFAULT 100, tune TINYINT NOT NULL DEFAULT 0)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_mecano_log (id INT AUTO_INCREMENT PRIMARY KEY, job VARCHAR(32) NOT NULL, actor VARCHAR(100) NOT NULL,
        kind VARCHAR(20) NOT NULL, text VARCHAR(200) NOT NULL, amount INT NOT NULL DEFAULT 0, created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY job_date (job, created_at))]])
    MySQL.query.await('DELETE FROM ngrp_mecano_log WHERE created_at < NOW() - INTERVAL ? DAY', { Config.LogDays })
    for _, row in ipairs(MySQL.query.await('SELECT id, kind, job, x, y, z FROM ngrp_mecano_points') or {}) do
        if Config.Points[row.kind] and Config.Companies[row.job] then
            Mecano.Points[row.id] = { id = row.id, kind = row.kind, job = row.job, x = row.x + 0.0, y = row.y + 0.0, z = row.z + 0.0 }
        end
    end
    Mecano.Ready = true
    Mecano.StartWear()
    send()
end)

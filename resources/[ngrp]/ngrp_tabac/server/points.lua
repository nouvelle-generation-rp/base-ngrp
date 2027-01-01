-- Les lieux, placés en jeu par le staff avec /tabacadmin ; les personnages ; et la lecture de la base au démarrage.
local A = Tabac.Actions
local peds, told = {}, false

local function send(target)
    local list = {}
    for _, p in pairs(Tabac.Points) do
        if Tabac.Kinds[p.kind].text then list[#list + 1] = { id = p.id, kind = p.kind, x = p.x, y = p.y, z = p.z } end
    end
    TriggerClientEvent('ngrp_tabac:points', target or -1, list)
end

RegisterNetEvent('ngrp_tabac:ready', function()
    if Tabac.Ready then send(source) end
end, { debit = 1 })

-- Le personnage n'est qu'un décor : sans lui, tout marche quand même.
local function appear(p)
    local model = Tabac.Kinds[p.kind].ped
    if not model then return end
    local ok, ped, why = false, nil, 'fonction absente'
    if ZexM.CreateNetworkPed then ok, ped, why = pcall(ZexM.CreateNetworkPed, model, p.x, p.y, p.z, p.h, p.id) end
    if ok and ped and ped ~= 0 then peds[p.id] = ped return end
    if told then return end
    told = true
    print(('^3[ngrp_tabac] les personnages ne se voient pas : %s. Il faut 6m_pnj_script 1 dans config.cfg.^7'):format(tostring(ok and why or ped or why)))
end

local function adminUi(src)
    local d = { type = 'admin', kinds = {}, points = {} }
    for _, k in ipairs(Config.Points) do d.kinds[#d.kinds + 1] = { id = k.id, label = k.label } end
    for _, p in pairs(Tabac.Points) do
        local m = Tabac.Distance(src, p)
        d.points[#d.points + 1] = { id = p.id, kind = p.kind, label = Tabac.Kinds[p.kind].label, distance = m < math.huge and math.floor(m) or nil }
    end
    table.sort(d.points, function(a, b) return a.id < b.id end)
    return d
end

function A.admin(src, data)
    if not Tabac.IsAdmin(src) then return Tabac.Fail('Réservé au staff.') end
    if data.op == 'list' then return Tabac.Done(nil, adminUi(src)) end
    if data.op == 'create' then
        local here, heading = ZEX.GetPlayerCoords(src)
        if type(data.kind) ~= 'string' or not Tabac.Kinds[data.kind] then return Tabac.Fail('Choisissez un lieu.') end
        if not here then return Tabac.Fail('Position introuvable.') end
        local p = { kind = data.kind, x = here.x, y = here.y, z = here.z, h = heading or 0.0 }
        p.id = MySQL.insert.await('INSERT INTO ngrp_tabac_points (kind, x, y, z, h) VALUES (?, ?, ?, ?, ?)', { p.kind, p.x, p.y, p.z, p.h })
        if not p.id then return Tabac.Fail('La base ne répond pas.') end
        Tabac.Points[p.id] = p
        appear(p)
        send()
        return Tabac.Done(Tabac.Kinds[p.kind].label .. ' : placé ici.', adminUi(src))
    end
    if data.op == 'delete' then
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        if not Tabac.Points[id] then return Tabac.Fail('Lieu introuvable.') end
        MySQL.update.await('DELETE FROM ngrp_tabac_points WHERE id = ?', { id })
        Tabac.Points[id] = nil
        if peds[id] then pcall(DeletePed, peds[id]) peds[id] = nil end
        send()
        return Tabac.Done('Lieu supprimé.', adminUi(src))
    end
    if data.op == 'fill' then
        Tabac.Fill()
        Tabac.Log(Tabac.Name(src), 'staff', 'Réserve remplie par le staff')
        return Tabac.Done('Un lot de chaque produit en réserve.', adminUi(src))
    end
    return Tabac.Fail('Action inconnue.')
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_tabac_points (id INT AUTO_INCREMENT PRIMARY KEY, kind VARCHAR(20) NOT NULL,
        x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL, h DOUBLE NOT NULL DEFAULT 0)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_tabac_stock (item VARCHAR(64) NOT NULL PRIMARY KEY, shelf INT NOT NULL DEFAULT 0,
        reserve INT NOT NULL DEFAULT 0, price INT NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_tabac_orders (id INT AUTO_INCREMENT PRIMARY KEY, actor VARCHAR(100) NOT NULL,
        items TEXT NOT NULL, total INT NOT NULL, ready_at BIGINT NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_tabac_wins (id INT AUTO_INCREMENT PRIMARY KEY, character_id INT NOT NULL, game VARCHAR(40) NOT NULL,
        amount INT NOT NULL, created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, KEY character_id (character_id))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_tabac_loto (id INT AUTO_INCREMENT PRIMARY KEY, character_id INT NOT NULL, numbers VARCHAR(64) NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_tabac_data (k VARCHAR(32) NOT NULL PRIMARY KEY, v TEXT NOT NULL)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_tabac_log (id INT AUTO_INCREMENT PRIMARY KEY, actor VARCHAR(100) NOT NULL, kind VARCHAR(20) NOT NULL,
        text VARCHAR(200) NOT NULL, amount INT NOT NULL DEFAULT 0, created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, KEY created_at (created_at))]])
    MySQL.query.await('DELETE FROM ngrp_tabac_log WHERE created_at < NOW() - INTERVAL ? DAY', { Config.LogDays })

    -- Un produit dont l'objet n'existe pas est ignoré : il ne pourrait pas être donné.
    local known = ZEX.GetItems() or {}
    for _, p in ipairs(Config.Products) do
        if Config.Items[p.item] or known[p.item] then
            Tabac.Products[p.item] = p
            Tabac.List[#Tabac.List + 1] = p
        else print(('^3[ngrp_tabac] produit ignoré : l\'objet "%s" n\'existe pas^7'):format(p.item)) end
    end
    for _, row in ipairs(MySQL.query.await('SELECT id, kind, x, y, z, h FROM ngrp_tabac_points') or {}) do
        if Tabac.Kinds[row.kind] then
            local p = { id = row.id, kind = row.kind, x = row.x + 0.0, y = row.y + 0.0, z = row.z + 0.0, h = row.h + 0.0 }
            Tabac.Points[p.id] = p
            appear(p)
        end
    end
    for _, load in ipairs(Tabac.Loads) do load() end
    Tabac.Ready = true
    send()

    -- Deux fois par minute : les commandes arrivées et l'heure du tirage.
    while true do
        for _, tick in ipairs(Tabac.Ticks) do
            local ok, why = pcall(tick)
            if not ok then print(('^1[ngrp_tabac] %s^7'):format(tostring(why))) end
        end
        Wait(30000)
    end
end)

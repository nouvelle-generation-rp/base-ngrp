-- NGRP Magasins : serveur. Les objets sont ceux de ZEX ; les prix sont lus ici, jamais chez le joueur.
local Shops = {}
local ready = false
local busy = {}

local function fail(msg) return { ok = false, err = msg } end
local function done(msg, ui) return { ok = true, msg = msg, ui = ui } end

local function money(n)
    return (tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1 '):reverse():gsub('^ ', '')) .. ' €'
end

local function isAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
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

local function near(src, s)
    local c = ZEX.GetPlayerCoords(src)
    return c and #(vector3(c.x, c.y, c.z) - vector3(s.x, s.y, s.z)) <= Config.AccessDistance + 2.5
end

local function jobAllowed(p, s)
    if not s.jobs or #s.jobs == 0 then return true end
    local job = p.job and p.job.name
    for _, name in ipairs(s.jobs) do
        if name == job then return true end
    end
    return false
end

local function send(target)
    local list = {}
    for id, s in pairs(Shops) do
        if s.enabled and #s.items > 0 then
            list[#list + 1] = { id = id, label = s.label, x = s.x, y = s.y, z = s.z, blip = s.blip }
        end
    end
    TriggerClientEvent('ngrp_shops:list', target or -1, list)
end

local function persist(s)
    MySQL.update.await('UPDATE ngrp_shops SET data = ? WHERE id = ?', { json.encode(s), s.id })
end

-- Client ------------------------------------------------------------------------------------------

local function shopUi(p, s)
    local all, list = ZEX.GetItems() or {}, {}
    for _, line in ipairs(s.items) do
        local def = all[line.name]
        if def then list[#list + 1] = { name = line.name, label = def.label or line.name, price = line.price } end
    end
    return { type = 'shop', id = s.id, label = s.label, max = Config.MaxQty, items = list,
        cash = p.getAccountMoney('money'), bank = p.getAccountMoney('bank') }
end

local function openable(src, p, data)
    local s = Shops[math.tointeger(tonumber(data.shop) or 0) or 0]
    if not s or not s.enabled then return nil, 'Ce magasin est fermé.' end
    if not near(src, s) then return nil, 'Vous êtes trop loin du comptoir.' end
    if not jobAllowed(p, s) then return nil, 'Ce magasin est réservé à certains métiers.' end
    return s
end

local actions = {}

function actions.open(src, p, data)
    local s, why = openable(src, p, data)
    if not s then return fail(why) end
    return done(nil, shopUi(p, s))
end

function actions.buy(src, p, data)
    local s, why = openable(src, p, data)
    if not s then return fail(why) end
    local account = data.account == 'bank' and 'bank' or 'money'
    if type(data.cart) ~= 'table' then return fail('Votre panier est vide.') end

    local prices, wanted, order = {}, {}, {}
    for _, line in ipairs(s.items) do prices[line.name] = line.price end
    for i, row in ipairs(data.cart) do
        if i > Config.MaxItems then break end
        local name = type(row) == 'table' and row.name
        local qty = name and prices[name] and whole(row.qty, 1, Config.MaxQty)
        if not qty then return fail('Un article du panier n’est plus vendu ici.') end
        if not wanted[name] then order[#order + 1] = name end
        wanted[name] = math.min(Config.MaxQty, (wanted[name] or 0) + qty)
    end
    if #order == 0 then return fail('Votre panier est vide.') end

    local total = 0
    for _, name in ipairs(order) do
        total = total + prices[name] * wanted[name]
        if not p.canCarryItem(name, wanted[name]) then return fail('Vous n’avez pas la place pour tout porter.') end
    end
    local poor = account == 'bank' and 'Solde insuffisant sur votre compte.' or 'Vous n’avez pas assez de liquide.'
    if total > 0 and (p.getAccountMoney(account) < total or not p.removeAccountMoney(account, total, 'Achat : ' .. s.label)) then
        return fail(poor)
    end

    -- Tout ou rien : un article refusé (poids cumulé) annule l'achat et rembourse.
    local given = {}
    for _, name in ipairs(order) do
        if not p.addItem(name, wanted[name]) then
            for _, g in ipairs(given) do p.removeItem(g, wanted[g]) end
            if total > 0 then p.addAccountMoney(account, total, 'Remboursement : ' .. s.label) end
            return fail('Vous n’avez pas la place pour tout porter.')
        end
        given[#given + 1] = name
    end

    if total > 0 and s.society and s.society ~= '' and ZEX.GetSocietyMoney(s.society) ~= nil then
        ZEX.AddSocietyMoney(s.society, total, 'Ventes : ' .. s.label)
    end
    return done('Achat effectué : ' .. money(total), shopUi(p, s))
end

-- Staff -------------------------------------------------------------------------------------------

local function adminUi(selected)
    local shops, catalog = {}, {}
    for _, s in pairs(Shops) do shops[#shops + 1] = s end
    table.sort(shops, function(a, b) return a.id < b.id end)
    for name, def in pairs(ZEX.GetItems() or {}) do
        if not Config.Forbidden[name] then catalog[#catalog + 1] = { name = name, label = def.label or name } end
    end
    table.sort(catalog, function(a, b) return a.label < b.label end)
    return { type = 'admin', selected = selected, shops = shops, catalog = catalog, presets = Config.Presets }
end

local function cleanItems(list)
    local all, out, seen = ZEX.GetItems() or {}, {}, {}
    if type(list) ~= 'table' then return out end
    for _, row in ipairs(list) do
        local name = type(row) == 'table' and row.name
        local price = name and whole(row.price, 0, Config.MaxPrice)
        if price and all[name] and not Config.Forbidden[name] and not seen[name] and #out < Config.MaxItems then
            seen[name] = true
            out[#out + 1] = { name = name, price = price }
        end
    end
    return out
end

function actions.admin(src, _, data)
    if not isAdmin(src) then return fail('Réservé au staff.') end
    local op = data.op
    if op == 'list' then return done(nil, adminUi()) end

    local here = ZEX.GetPlayerCoords(src)
    if op == 'create' then
        local label = text(data.label, 48)
        if not label then return fail('Donnez un nom au magasin.') end
        if not here then return fail('Position introuvable.') end
        local s = { label = label, x = here.x, y = here.y, z = here.z, blip = true, enabled = true, jobs = {}, society = '', items = {} }
        s.id = MySQL.insert.await('INSERT INTO ngrp_shops (data) VALUES (?)', { '{}' })
        persist(s)
        Shops[s.id] = s
        return done('Magasin créé ici. Ajoutez des articles puis enregistrez.', adminUi(s.id))
    end

    local s = Shops[math.tointeger(tonumber(data.id) or 0) or 0]
    if not s then return fail('Magasin introuvable.') end
    local msg
    if op == 'save' then
        s.label = text(data.label, 48, s.label)
        s.blip, s.enabled = data.blip == true, data.enabled == true
        s.jobs = {}
        for name in tostring(data.jobs or ''):gmatch('[%w_]+') do
            if #s.jobs < 12 then s.jobs[#s.jobs + 1] = name:lower() end
        end
        s.society = tostring(data.society or ''):lower():gsub('[^%w_]', ''):sub(1, 32)
        s.items = cleanItems(data.items)
        msg = 'Magasin enregistré.'
        if s.society ~= '' and ZEX.GetSocietyMoney(s.society) == nil then
            msg = 'Enregistré, mais le métier « ' .. s.society .. ' » n’existe pas : les ventes ne seront versées à personne.'
        end
    elseif op == 'move' then
        if not here then return fail('Position introuvable.') end
        s.x, s.y, s.z = here.x, here.y, here.z
        msg = 'Comptoir déplacé ici.'
    elseif op == 'delete' then
        MySQL.update.await('DELETE FROM ngrp_shops WHERE id = ?', { s.id })
        Shops[s.id] = nil
        send()
        return done('Magasin supprimé.', adminUi())
    else
        return fail('Action inconnue.')
    end
    persist(s)
    send()
    return done(msg, adminUi(s.id))
end

ZEX.RegisterServerCallback('ngrp_shops:api', function(src, action, data)
    if not ready then return fail('Les magasins démarrent encore.') end
    local p, run = ZEX.GetPlayer(src), actions[action]
    if not p or not run or type(data) ~= 'table' then return fail('Action impossible.') end
    if busy[src] then return fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, p, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_shops] %s : %s^7'):format(action, tostring(result)))
        return fail('Erreur du magasin (voir la console).')
    end
    return result
end)

RegisterNetEvent('ngrp_shops:ready', function()
    local src = source
    if ready then send(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    busy[src] = nil
end)

MySQL.ready(function()
    MySQL.query.await('CREATE TABLE IF NOT EXISTS ngrp_shops (id INT AUTO_INCREMENT PRIMARY KEY, data LONGTEXT NOT NULL)')
    for _, row in ipairs(MySQL.query.await('SELECT id, data FROM ngrp_shops') or {}) do
        local ok, s = pcall(json.decode, row.data)
        if ok and type(s) == 'table' and s.label then
            s.id, s.items, s.jobs = row.id, s.items or {}, s.jobs or {}
            Shops[s.id] = s
        end
    end
    ready = true
    send()
end)

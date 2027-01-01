-- Numéros, contacts, messages, banque, garage, permis. Tout est vérifié ici.
Phone = { api = {} }

local TABLES = {
    'CREATE TABLE IF NOT EXISTS ngrp_phone_numbers (character_id INT PRIMARY KEY, number VARCHAR(12) NOT NULL UNIQUE)',
    [[CREATE TABLE IF NOT EXISTS ngrp_phone_contacts (
        id INT AUTO_INCREMENT PRIMARY KEY, character_id INT NOT NULL, name VARCHAR(40) NOT NULL, number VARCHAR(12) NOT NULL, KEY (character_id))]],
    [[CREATE TABLE IF NOT EXISTS ngrp_phone_messages (
        id INT AUTO_INCREMENT PRIMARY KEY, from_number VARCHAR(12) NOT NULL, to_number VARCHAR(12) NOT NULL, body VARCHAR(500) NOT NULL,
        is_read TINYINT NOT NULL DEFAULT 0, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, KEY (from_number), KEY (to_number))]],
    [[CREATE TABLE IF NOT EXISTS ngrp_phone_calls (
        id INT AUTO_INCREMENT PRIMARY KEY, from_number VARCHAR(12) NOT NULL, to_number VARCHAR(12) NOT NULL,
        answered TINYINT NOT NULL DEFAULT 0, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, KEY (from_number), KEY (to_number))]],
}

function Phone.Text(value, max)
    value = tostring(value or ''):gsub('^%s+', ''):gsub('%s+$', '')
    return value:sub(1, max)
end

-- « 5551234 », « 555-1234 » ou « 555 1234 » → « 555-1234 »
function Phone.Number(value)
    local digits = tostring(value or ''):gsub('%D', '')
    if #digits ~= #Config.Prefix + 4 or digits:sub(1, #Config.Prefix) ~= Config.Prefix then return nil end
    return Config.Prefix .. '-' .. digits:sub(-4)
end

function Phone.NumberOf(characterId)
    local number = MySQL.scalar.await('SELECT number FROM ngrp_phone_numbers WHERE character_id = ?', { characterId })
    if number then return number end
    for _ = 1, 30 do
        local try = ('%s-%04d'):format(Config.Prefix, math.random(0, 9999))
        MySQL.query.await('INSERT IGNORE INTO ngrp_phone_numbers (character_id, number) VALUES (?, ?)', { characterId, try })
        number = MySQL.scalar.await('SELECT number FROM ngrp_phone_numbers WHERE character_id = ?', { characterId })
        if number then return number end
    end
end

function Phone.Owner(number)
    return MySQL.scalar.await('SELECT character_id FROM ngrp_phone_numbers WHERE number = ?', { number })
end

-- Le nom que « characterId » a donné à ce numéro, sinon le numéro.
function Phone.NameFor(characterId, number)
    return MySQL.scalar.await('SELECT name FROM ngrp_phone_contacts WHERE character_id = ? AND number = ? LIMIT 1', { characterId, number }) or number
end

RegisterNetEvent('ngrp_phone:call', function(id, name, data)
    local src = source
    local fn = type(name) == 'string' and Phone.api[name]
    if math.type(id) ~= 'integer' or not fn then return end
    if type(data) ~= 'table' then data = {} end
    CreateThread(function()
        local p = ZEX.GetPlayer(src)
        local result
        if p then
            local ok, value = pcall(fn, p, data)
            if ok then result = value else print(('^1[ngrp_phone] %s : %s^0'):format(name, tostring(value))) end
        end
        TriggerClientEvent('ngrp_phone:answer', src, id, result)
    end)
end, { debit = 20 })

local api = Phone.api

api['boot'] = function(p)
    local number = Phone.NumberOf(p.characterId)
    local identity = p.getIdentity() or {}
    return {
        number = number,
        name = Phone.Text(('%s %s'):format(identity.firstname or '', identity.lastname or ''), 60),
        police = Config.PoliceJobs[p.job.name] == true and GetResourceState('ngrp_neo') == 'started',
        unread = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM ngrp_phone_messages WHERE to_number = ? AND is_read = 0', { number })) or 0,
    }
end

-- Contacts ----------------------------------------------------------------------------------

api['contacts.list'] = function(p)
    return MySQL.query.await('SELECT id, name, number FROM ngrp_phone_contacts WHERE character_id = ? ORDER BY name LIMIT 200', { p.characterId }) or {}
end

api['contacts.add'] = function(p, data)
    local name, number = Phone.Text(data.name, 40), Phone.Number(data.number)
    if name == '' then return { ok = false, error = 'Nom obligatoire' } end
    if not number then return { ok = false, error = 'Numéro invalide' } end
    local n = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM ngrp_phone_contacts WHERE character_id = ?', { p.characterId })) or 0
    if n >= 200 then return { ok = false, error = 'Répertoire plein' } end
    MySQL.insert.await('INSERT INTO ngrp_phone_contacts (character_id, name, number) VALUES (?, ?, ?)', { p.characterId, name, number })
    return { ok = true }
end

api['contacts.delete'] = function(p, data)
    MySQL.update.await('DELETE FROM ngrp_phone_contacts WHERE id = ? AND character_id = ?', { math.tointeger(tonumber(data.id)) or 0, p.characterId })
    return { ok = true }
end

-- Messages ----------------------------------------------------------------------------------

api['messages.threads'] = function(p)
    local me = Phone.NumberOf(p.characterId)
    local rows = MySQL.query.await([[
        SELECT from_number, to_number, body, is_read, UNIX_TIMESTAMP(created_at) AS date
        FROM ngrp_phone_messages WHERE from_number = ? OR to_number = ? ORDER BY id DESC LIMIT 300
    ]], { me, me }) or {}
    local threads, seen = {}, {}
    for _, m in ipairs(rows) do
        local other = m.from_number == me and m.to_number or m.from_number
        local t = seen[other]
        if not t then
            t = { number = other, name = Phone.NameFor(p.characterId, other), body = m.body, date = m.date, unread = 0 }
            seen[other] = t
            threads[#threads + 1] = t
        end
        if m.to_number == me and tonumber(m.is_read) == 0 then t.unread = t.unread + 1 end
    end
    return threads
end

api['messages.thread'] = function(p, data)
    local me, other = Phone.NumberOf(p.characterId), Phone.Number(data.number)
    if not other then return {} end
    MySQL.update.await('UPDATE ngrp_phone_messages SET is_read = 1 WHERE to_number = ? AND from_number = ?', { me, other })
    local rows = MySQL.query.await([[
        SELECT from_number, body, UNIX_TIMESTAMP(created_at) AS date FROM ngrp_phone_messages
        WHERE (from_number = ? AND to_number = ?) OR (from_number = ? AND to_number = ?) ORDER BY id DESC LIMIT 50
    ]], { me, other, other, me }) or {}
    local list = {}
    for i = #rows, 1, -1 do list[#list + 1] = { mine = rows[i].from_number == me, body = rows[i].body, date = rows[i].date } end
    return { name = Phone.NameFor(p.characterId, other), number = other, messages = list }
end

local lastMessage = {}
api['messages.send'] = function(p, data)
    local now = GetGameTimer()
    if lastMessage[p.source] and now - lastMessage[p.source] < 800 then return { ok = false, error = 'Doucement…' } end
    lastMessage[p.source] = now
    local me, other = Phone.NumberOf(p.characterId), Phone.Number(data.number)
    local body = Phone.Text(data.body, 500)
    if body == '' then return { ok = false, error = 'Message vide' } end
    local owner = other and other ~= me and Phone.Owner(other)
    if not owner then return { ok = false, error = 'Numéro non attribué' } end
    MySQL.insert.await('INSERT INTO ngrp_phone_messages (from_number, to_number, body) VALUES (?, ?, ?)', { me, other, body })
    local target = ZEX.GetPlayerByCharacterId(owner)
    if target then
        TriggerClientEvent('ngrp_phone:message', target.source, { number = me, name = Phone.NameFor(owner, me), body = body })
    end
    return { ok = true }
end

api['recents'] = function(p)
    local me = Phone.NumberOf(p.characterId)
    local rows = MySQL.query.await([[
        SELECT from_number, to_number, answered, UNIX_TIMESTAMP(created_at) AS date
        FROM ngrp_phone_calls WHERE from_number = ? OR to_number = ? ORDER BY id DESC LIMIT 30
    ]], { me, me }) or {}
    local list = {}
    for _, c in ipairs(rows) do
        local out = c.from_number == me
        local other = out and c.to_number or c.from_number
        list[#list + 1] = { number = other, name = Phone.NameFor(p.characterId, other), out = out, answered = tonumber(c.answered) == 1, date = c.date }
    end
    return list
end

-- Banque ------------------------------------------------------------------------------------

api['bank'] = function(p)
    local accounts = p.getAccounts() or {}
    local ok, due = pcall(function()
        return MySQL.single.await("SELECT COUNT(*) AS n, IFNULL(SUM(amount), 0) AS total FROM neo_fines WHERE character_id = ? AND status = 'unpaid'", { p.characterId })
    end)
    return {
        bank = accounts.bank or 0,
        cash = accounts.money or 0,
        fines = ok and due and tonumber(due.n) or 0,
        finesTotal = ok and due and tonumber(due.total) or 0,
    }
end

api['bank.transfer'] = function(p, data)
    local number = Phone.Number(data.number)
    local amount = math.tointeger(tonumber(data.amount))
    if not amount or amount <= 0 or amount > Config.MaxTransfer then return { ok = false, error = 'Montant invalide' } end
    local owner = number and Phone.Owner(number)
    if not owner or owner == p.characterId then return { ok = false, error = 'Numéro invalide' } end
    local target = ZEX.GetPlayerByCharacterId(owner)
    if not target then return { ok = false, error = 'Le destinataire doit être connecté' } end
    if not p.removeAccountMoney('bank', amount, 'virement ' .. number) then return { ok = false, error = 'Solde insuffisant' } end
    if not target.addAccountMoney('bank', amount, 'virement reçu') then
        p.addAccountMoney('bank', amount, 'virement annulé')
        return { ok = false, error = 'Virement impossible' }
    end
    ZEX.Notify(target.source, ('Virement reçu : %d €'):format(amount), 'success')
    return { ok = true }
end

-- Garage et permis --------------------------------------------------------------------------

api['garage'] = function(p)
    local ok, rows = pcall(function()
        return MySQL.query.await([[
            SELECT v.plate, v.model, v.stored, IF(n.assurance > NOW(), 1, 0) AS insured
            FROM zex_vehicles v LEFT JOIN neo_vehicles n ON n.plate = v.plate
            WHERE v.character_id = ? ORDER BY v.created_at LIMIT 100
        ]], { p.characterId })
    end)
    if not ok then
        rows = MySQL.query.await('SELECT plate, model, stored, 0 AS insured FROM zex_vehicles WHERE character_id = ? LIMIT 100', { p.characterId })
    end
    for _, v in ipairs(rows or {}) do
        pcall(function()   -- ngrp_garage : fourrière
            local n = MySQL.scalar.await('SELECT impounded FROM ngrp_garage_vehicles WHERE plate = ?', { v.plate })
            v.impounded = n == 1 or n == true
        end)
    end
    return rows or {}
end

api['permis'] = function(p)
    local result = { hasLicense = ZEX.HasLicense(p.source, 'driver') == true, max = 12, history = {} }
    pcall(function()
        result.points = tonumber(MySQL.scalar.await('SELECT points FROM neo_permis_points WHERE character_id = ?', { p.characterId }))
        result.history = MySQL.query.await(
            'SELECT type, points, raison, UNIX_TIMESTAMP(date) AS date FROM neo_permis_history WHERE character_id = ? ORDER BY id DESC LIMIT 10',
            { p.characterId }) or {}
    end)
    result.points = result.points or (result.hasLicense and 12 or 0)
    return result
end

MySQL.ready(function()
    for _, query in ipairs(TABLES) do MySQL.query.await(query) end
end)

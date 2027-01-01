-- Amendes : ticket dans l'inventaire, paiement, prélèvement à l'échéance.

local opened = {}   -- [src] = { fine = id, slot = n } : le ticket que le joueur a en main

local COLUMNS = [[id, character_id, target_name, issuer_name, society, reason, amount, amount_low, amount_high, points_removed, license_revoke, status,
    UNIX_TIMESTAMP(created_at) AS created_at, UNIX_TIMESTAMP(due_at) AS due_at]]

local function getFine(id)
    return id and MySQL.single.await(('SELECT %s FROM neo_fines WHERE id = ?'):format(COLUMNS), { id })
end

local function date(ts)
    return ts and os.date('%d/%m/%Y %H:%M', math.floor(tonumber(ts))) or nil
end

local offenses = {}
for _, o in ipairs(Config.Offenses) do offenses[o.id] = o end

-- Le montant du jour : minoré si on paie vite, majoré une fois l'échéance passée.
local function price(fine)
    local now = os.time()
    local due, low, high = tonumber(fine.due_at), tonumber(fine.amount_low), tonumber(fine.amount_high)
    if due and now >= due then return high or fine.amount, 'tarif majoré' end
    if low and now <= (tonumber(fine.created_at) or 0) + Config.Fines.minor_days * 86400 then return low, 'tarif minoré' end
    return fine.amount, 'tarif forfaitaire'
end

local function removeTicket(src)
    local t = opened[src]
    opened[src] = nil
    local p = t and ZEX.GetPlayer(src)
    if p then p.removeItem(Config.Items.ticket, 1, t.slot) end
end

-- La ligne passe « payée » avant le prélèvement : une amende ne se paie qu'une fois.
local function pay(p, fine)
    local n = MySQL.update.await("UPDATE neo_fines SET status = 'paid', paid_at = NOW() WHERE id = ? AND status = 'unpaid'", { fine.id })
    if n ~= 1 then return { success = false, message = 'Cette amende est déjà réglée.' } end
    local amount, rate = price(fine)
    if not p.removeAccountMoney('bank', amount, 'amende') then
        MySQL.update.await("UPDATE neo_fines SET status = 'unpaid', paid_at = NULL WHERE id = ?", { fine.id })
        return { success = false, message = 'Solde bancaire insuffisant.' }
    end
    ZEX.AddSocietyMoney(fine.society, amount, 'amende ' .. fine.id)
    -- Payer, c'est reconnaître l'infraction : les points sont retirés à ce moment.
    local points = tonumber(fine.points_removed) or 0
    if points > 0 then Neo.TakePoints(fine.character_id, points, fine.reason, fine.issuer_name or 'Service') end
    return { success = true, message = ('Amende réglée : %d € (%s).'):format(amount, rate), amount = amount, rate = rate }
end

function Neo.UseTicket(src, item)
    local fine = getFine(Neo.Id(item.data and item.data.fine_id))
    if not fine then return ZEX.Notify(src, 'Cette amende est introuvable.', 'error') end
    opened[src] = { fine = fine.id, slot = item.slot }
    local today, rate = price(fine)
    TriggerClientEvent('ngrp_neo:ticket', src, {
        today = today, rate = rate, amount_low = fine.amount_low, amount_high = fine.amount_high,
        minor_until = fine.amount_low and (tonumber(fine.created_at) or 0) + Config.Fines.minor_days * 86400 or nil,
        service = Config.AllowedJobs[fine.society] and Config.AllowedJobs[fine.society].label or nil,
        fine_id = fine.id,
        date = fine.created_at,
        amount = fine.amount,
        reason = fine.reason,
        issuer_name = fine.issuer_name,
        target_name = fine.target_name,
        points_removed = fine.points_removed,
        license_revoke = tonumber(fine.license_revoke) == 1,
        due_at = fine.due_at,
    })
end

-- Le montant et les points viennent du barème. Seule une infraction hors barème (id « autre ») se chiffre à la main.
Neo.Api('createFine', 'fines', function(p, data)
    local id = Neo.Id(data.target_identifier)
    local o, note = offenses[data.offense], Neo.Text(data.note, 250)
    if (not o or o.crime) and not Neo.Can(p, 'crimes') then
        return { success = false, message = 'Votre service ne peut verbaliser que les contraventions du barème.' }
    end
    if not o and data.offense ~= 'autre' then return { success = false, message = 'Choisissez une infraction.' } end
    local amount = o and o.amount or Neo.Id(math.floor(tonumber(data.amount) or 0))
    local removed = o and o.points or math.max(0, math.min(Config.Permis.max_points, math.floor(tonumber(data.points) or 0)))
    local revoke = o ~= nil and o.retention == true
    local reason = o and (note ~= '' and o.label .. ' (' .. note .. ')' or o.label) or note
    local citizen = Neo.Citizen(id)
    if not citizen then return { success = false, message = 'Citoyen invalide.' } end
    if not amount or amount > Config.Fines.max_amount then return { success = false, message = 'Montant invalide.' } end
    if reason == '' then return { success = false, message = 'Raison obligatoire.' } end

    local target = ('%s %s'):format(citizen.firstname or '', citizen.lastname or '')
    local fineId = MySQL.insert.await([[
        INSERT INTO neo_fines (character_id, target_name, issuer_name, society, reason, amount, points_removed, license_revoke, amount_low, amount_high, due_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULLIF(?, 0), NULLIF(?, 0), DATE_ADD(NOW(), INTERVAL ? DAY))
    ]], { id, target, Neo.Name(p), p.job.name, reason, amount, removed, revoke and 1 or 0,
        o and o.low or 0, o and o.high or 0, Config.Fines.expiry_days })

    -- Un délit s'inscrit aux antécédents, une contravention non.
    if o and o.crime then
        MySQL.insert.await('INSERT INTO neo_casier (character_id, agent_id, agent_name, reason) VALUES (?, ?, ?, ?)',
            { id, p.characterId, Neo.Name(p), 'Amende délictuelle : ' .. reason })
    end

    local t = Neo.Online(id)
    if t then
        t.addItem(Config.Items.ticket, 1, { fine_id = fineId })
        ZEX.Notify(t.source, ('Vous êtes verbalisé : %s, %d €'):format(reason, amount), 'info')
    end
    return { success = true, fineId = fineId, message = 'Avis envoyé.' }
end)

-- On paie ses propres amendes, ou celle du ticket qu'on a en main.
Neo.Api('payFine', false, function(p, data)
    local fine = getFine(Neo.Id(data.fine_id))
    local ticket = opened[p.source]
    if not fine or (fine.character_id ~= p.characterId and not (ticket and ticket.fine == fine.id)) then
        return { success = false, message = 'Amende introuvable.' }
    end
    local result = pay(p, fine)
    if result.success and ticket and ticket.fine == fine.id then removeTicket(p.source) end
    return result
end)

Neo.Api('deferFineTicket', false, function(p)
    removeTicket(p.source)
    return { success = true, message = 'Ticket rangé. L\'amende reste à payer à la banque.' }
end)

Neo.Api('getMyUnpaidFines', false, function(p)
    local list = MySQL.query.await(
        ("SELECT %s FROM neo_fines WHERE character_id = ? AND status = 'unpaid' ORDER BY due_at LIMIT 20"):format(COLUMNS),
        { p.characterId }) or {}
    for _, fine in ipairs(list) do
        fine.price, fine.rate = price(fine)
        fine.due_at = date(fine.due_at)
    end
    return list
end)

local function collect(p)
    local list = MySQL.query.await(
        ("SELECT %s FROM neo_fines WHERE character_id = ? AND status = 'unpaid' AND due_at <= NOW() LIMIT 20"):format(COLUMNS),
        { p.characterId }) or {}
    for _, fine in ipairs(list) do
        local done = pay(p, fine)
        if done.success then ZEX.Notify(p.source, ('Amende impayée prélevée au tarif majoré : %d €'):format(done.amount), 'info') end
    end
end

AddEventHandler('zex:playerLoaded', function(src)
    SetTimeout(5000, function()
        CreateThread(function()
            local p = ZEX.GetPlayer(src)
            if p then collect(p) end
        end)
    end)
end)

AddEventHandler('playerDropped', function()
    opened[source] = nil
end)

MySQL.ready(function()
    while true do
        Wait(math.max(1, Config.Fines.check_interval_minutes) * 60000)
        for _, p in ipairs(ZEX.GetPlayers()) do collect(p) end
    end
end)

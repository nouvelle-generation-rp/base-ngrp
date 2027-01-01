-- Permis à points. Le permis lui-même est celui de ZEX (« driver »).

local MAX = Config.Permis.max_points
local LICENSE = Config.Permis.license

local function hasLicense(id)
    local p = Neo.Online(id)
    if p then return ZEX.HasLicense(p.source, LICENSE) == true end
    local raw = MySQL.scalar.await('SELECT licenses FROM zex_characters WHERE id = ?', { id })
    local ok, list = pcall(json.decode, raw or '{}')
    return ok and type(list) == 'table' and list[LICENSE] ~= nil
end

local function removeLicense(id)
    local p = Neo.Online(id)
    if p then
        ZEX.RemoveLicense(p.source, LICENSE)
        return
    end
    local raw = MySQL.scalar.await('SELECT licenses FROM zex_characters WHERE id = ?', { id })
    local ok, list = pcall(json.decode, raw or '{}')
    if ok and type(list) == 'table' and list[LICENSE] then
        list[LICENSE] = nil
        MySQL.update.await('UPDATE zex_characters SET licenses = ? WHERE id = ?', { json.encode(list), id })
    end
end

local function points(id, create)
    if create then MySQL.query.await('INSERT IGNORE INTO neo_permis_points (character_id, points) VALUES (?, ?)', { id, MAX }) end
    return tonumber(MySQL.scalar.await('SELECT points FROM neo_permis_points WHERE character_id = ?', { id })) or 0
end

local function setPoints(id, value)
    MySQL.update.await('UPDATE neo_permis_points SET points = ? WHERE character_id = ?', { value, id })
end

local function activeBan(id)
    local ban = MySQL.single.await([[
        SELECT id, raison, fin_interdiction, indefinite, agent_name FROM neo_permis_bans
        WHERE character_id = ? AND revoked = 0 AND (indefinite = 1 OR fin_interdiction IS NULL OR fin_interdiction > ?)
        ORDER BY indefinite DESC, fin_interdiction DESC LIMIT 1
    ]], { id, os.time() })
    if ban then
        ban.indefinite = ban.indefinite == 1 or ban.indefinite == true
        ban.until_ts = tonumber(ban.fin_interdiction)
    end
    return ban
end

local function history(id, limit)
    return MySQL.query.await([[
        SELECT id, type, points, raison, agent_name, UNIX_TIMESTAMP(date) AS date, revoked
        FROM neo_permis_history WHERE character_id = ? ORDER BY id DESC LIMIT ?
    ]], { id, limit }) or {}
end

local function record(id, by, kind, amount, reason)
    return MySQL.insert.await('INSERT INTO neo_permis_history (character_id, agent_name, type, points, raison) VALUES (?, ?, ?, ?, ?)',
        { id, by, kind, amount, reason })
end

-- Retire des points. À zéro, le permis est invalidé et ne peut être repassé qu'après un délai.
-- Rend le nouveau solde, ou nil si la personne n'a pas de permis.
function Neo.TakePoints(id, amount, reason, by)
    if amount <= 0 or not hasLicense(id) then return nil end
    local new = math.max(0, points(id, true) - amount)
    setPoints(id, new)
    record(id, by, 'retrait', amount, reason)
    if new > 0 then
        Neo.Tell(id, ('Permis : %d point(s) retiré(s), il vous en reste %d.'):format(amount, new), 'error')
        return new
    end
    removeLicense(id)
    MySQL.query.await('DELETE FROM neo_permis_points WHERE character_id = ?', { id })
    record(id, by, 'invalidation', 0, 'Solde de points nul')
    MySQL.insert.await('INSERT INTO neo_permis_bans (character_id, agent_name, raison, fin_interdiction, indefinite) VALUES (?, ?, ?, ?, 0)',
        { id, by, 'Permis invalidé : solde de points nul', os.time() + Config.Permis.invalid_days * 86400 })
    Neo.Tell(id, 'Votre permis est invalidé : solde de points nul.', 'error')
    return 0
end

function Neo.PermisSummary(id)
    local licensed = hasLicense(id)
    return { points = points(id, licensed), maxPoints = MAX, hasLicense = licensed, activeBan = activeBan(id) }
end

-- Le dossier vu par un agent.
function Neo.PermisFile(id)
    local file = Neo.PermisSummary(id)
    file.history = history(id, 20)
    return file
end

Neo.Api('getMyPermis', false, function(p)
    local summary = Neo.PermisSummary(p.characterId)
    summary.history = history(p.characterId, 10)
    return summary
end)

Neo.Api('permisSearchPlayer', 'permis', function(_, data)
    local list = Neo.Search(data.query)
    for _, c in ipairs(list) do c.fullname = ('%s %s'):format(c.firstname or '', c.lastname or '') end
    return list
end)

Neo.Api('permisGetPlayerData', 'permis', function(_, data)
    local id = Neo.Id(data.identifier)
    local c = Neo.Citizen(id)
    if not c then return false end
    local file = Neo.PermisSummary(id)
    file.identifier = c.identifier
    file.fullname = ('%s %s'):format(c.firstname or '', c.lastname or '')
    file.history = history(id, 50)
    file.bans = MySQL.query.await([[
        SELECT id, raison, fin_interdiction, indefinite, agent_name, revoked
        FROM neo_permis_bans WHERE character_id = ? ORDER BY id DESC
    ]], { id }) or {}
    return file
end)

Neo.Api('permisModifyPoints', 'sanction', function(p, data)
    local id = Neo.Id(data.identifier)
    local amount = Neo.Id(data.points)
    local reason = Neo.Text(data.raison, 255)
    local kind = data.type
    if not Neo.Citizen(id) then return { success = false, message = 'Citoyen invalide' } end
    if not amount or amount > MAX then return { success = false, message = 'Points invalides' } end
    if reason == '' then return { success = false, message = 'Motif obligatoire' } end
    if kind ~= 'retrait' and kind ~= 'ajout' then return { success = false, message = 'Type invalide' } end

    if not hasLicense(id) then return { success = false, message = 'Cette personne n\'a pas de permis.' } end
    if kind == 'retrait' then
        return { success = true, newPoints = Neo.TakePoints(id, amount, reason, Neo.Signature(p)), message = 'Points retirés.' }
    end
    local new = math.min(MAX, points(id, true) + amount)
    setPoints(id, new)
    record(id, Neo.Signature(p), kind, amount, reason)
    Neo.Tell(id, ('Permis : %d point(s) restitué(s).'):format(amount), 'success')
    return { success = true, newPoints = new, message = 'Points restitués.' }
end)

Neo.Api('permisRevokeHistory', 'sanction', function(p, data)
    local entry = MySQL.single.await('SELECT id, character_id, type, points FROM neo_permis_history WHERE id = ? AND revoked = 0', { Neo.Id(data.id) or 0 })
    if not entry then return { success = false, message = 'Entrée introuvable ou déjà révoquée' } end
    -- d'abord marquée : deux demandes en même temps ne rendent les points qu'une fois
    local n = MySQL.update.await('UPDATE neo_permis_history SET revoked = 1, revoked_by = ? WHERE id = ? AND revoked = 0', { Neo.Name(p), entry.id })
    if n ~= 1 then return { success = false } end
    local current = points(entry.character_id, false)
    if entry.type == 'retrait' then
        setPoints(entry.character_id, math.min(MAX, current + entry.points))
    elseif entry.type == 'ajout' then
        setPoints(entry.character_id, math.max(0, current - entry.points))
    end
    return { success = true }
end)

Neo.Api('permisRevokeLicense', 'sanction', function(p, data)
    local id = Neo.Id(data.identifier)
    if not Neo.Citizen(id) then return { success = false, message = 'Citoyen invalide' } end
    local reason = Neo.Text(data.raison, 255)
    removeLicense(id)
    MySQL.query.await('DELETE FROM neo_permis_points WHERE character_id = ?', { id })
    record(id, Neo.Signature(p), 'retrait_permis', 0, reason ~= '' and reason or 'Retrait administratif du permis')
    Neo.Tell(id, 'Votre permis de conduire vous a été retiré.', 'error')
    return { success = true }
end)

Neo.Api('permisAddBan', 'sanction', function(p, data)
    local id = Neo.Id(data.identifier)
    if not Neo.Citizen(id) then return { success = false, message = 'Citoyen invalide' } end
    local reason = Neo.Text(data.raison, 255)
    if reason == '' then reason = 'Interdiction de repasser le permis' end
    local indefinite = data.indefinite == true
    local days = Neo.Id(data.duration)
    local untilTs = (not indefinite and days) and os.time() + math.min(days, 3650) * 86400 or nil
    MySQL.insert.await('INSERT INTO neo_permis_bans (character_id, agent_name, raison, fin_interdiction, indefinite) VALUES (?, ?, ?, NULLIF(?, 0), ?)',
        { id, Neo.Signature(p), reason, untilTs or 0, indefinite and 1 or 0 })
    Neo.Tell(id, 'Interdiction de repasser le permis : ' .. reason, 'error')
    return { success = true }
end)

Neo.Api('permisRevokeBan', 'sanction', function(p, data)
    local ban = MySQL.single.await('SELECT id, character_id FROM neo_permis_bans WHERE id = ? AND revoked = 0', { Neo.Id(data.id) or 0 })
    if not ban then return { success = false, message = 'Interdiction introuvable ou déjà levée' } end
    MySQL.update.await('UPDATE neo_permis_bans SET revoked = 1, revoked_by = ? WHERE id = ?', { Neo.Name(p), ban.id })
    Neo.Tell(ban.character_id, 'Votre interdiction de repasser le permis a été levée.', 'success')
    return { success = true }
end)

-- Pour d'autres scripts (auto-école) : interdit de repasser ?
exports('checkPlayerBan', function(characterId)
    local id = Neo.Id(characterId)
    return id ~= nil and activeBan(id) ~= nil
end)

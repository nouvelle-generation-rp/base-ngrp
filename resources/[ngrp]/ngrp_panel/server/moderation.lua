-- Avertissements, expulsions, historique des sanctions, notes staff

local function staffIds(src)
    return AAAdmin.GetIdentifier(src) or 'system', AAAdmin.GetPlayerName(src)
end

AAAdmin.Rpc('warn.add', { perm = 'player_warn', target = 'any', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    local reason = AAAdmin.Str(data.reason, 500)
    if reason == '' then return false, 'no_reason' end
    local target = ctx.target
    local staffId, staffName = staffIds(src)

    MySQL.insert.await([[
        INSERT INTO aa_admin_warns (target_identifier, target_name, staff_name, reason, staff_identifier)
        VALUES (?, ?, ?, ?, ?)
    ]], { target.identifier, target.name, staffName, reason, staffId })

    AAAdmin.Log(src, 'warn', target.identifier, target.name, { raison = reason })

    local count = MySQL.scalar.await('SELECT COUNT(*) FROM aa_admin_warns WHERE target_identifier = ?', { target.identifier }) or 0
    local limit = tonumber(Config.Warns.banAfter) or 0
    if target.online then
        AAAdmin.Notify(target.src, 'Tu as reçu un avertissement du staff.', 'sanction', 'Avertissement', 15000, {
            { label = 'Motif', value = reason },
            { label = 'Par', value = staffName },
            { label = 'Avertissements', value = limit > 0 and ('%d / %d'):format(count, limit) or tostring(count) },
        })
    end
    local banned = false
    if limit > 0 and count >= limit and not AAAdmin.IsIdentifierBanned(target.identifier) then
        AAAdmin.BanTarget(src, target, ('%s (%d avertissements)'):format(Config.Warns.banReason, count), tonumber(Config.Warns.banSeconds) or 86400)
        banned = true
    end
    return { count = count, banned = banned }
end)

AAAdmin.Rpc('warn.remove', { perm = 'warn_remove', cooldown = 300 }, function(src, data)
    local id = AAAdmin.Int(data.id, 1)
    if not id then return false, 'invalid' end
    local row = MySQL.single.await('SELECT target_identifier, target_name, reason FROM aa_admin_warns WHERE id = ?', { id })
    if not row then return false, 'not_found' end
    local target = AAAdmin.ResolvePlayer(nil, row.target_identifier)
    if target and not AAAdmin.CanTarget(src, target) then return false, 'protected' end
    -- on ne retire pas ses propres avertissements, sauf l'owner
    local _, level = AAAdmin.GetRank(src)
    if level < AAAdmin.OWNER_LEVEL and AAAdmin.LicenseKey(nil, row.target_identifier) == AAAdmin.GetLicense(src) then
        return false, 'self'
    end
    MySQL.update.await('DELETE FROM aa_admin_warns WHERE id = ?', { id })
    AAAdmin.Log(src, 'warn_remove', row.target_identifier, row.target_name, { raison_de_l_avertissement = row.reason })
    return true
end)

AAAdmin.Rpc('kick', { perm = 'player_kick', target = 'online', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    local reason = AAAdmin.Str(data.reason, 256)
    if #reason < 3 then return false, 'no_reason' end
    local target = ctx.target
    AAAdmin.Log(src, 'kick', target.identifier, target.name, { raison = reason })
    DropPlayer(target.src, ('Expulsé par le staff.\nRaison : %s\nPar : %s'):format(reason, AAAdmin.GetPlayerName(src)))
    return true
end)

-- Historique ----------------------------------------------------------------------

AAAdmin.Rpc('sanctions.history', { perm = 'player_warn_history', target = 'any', duty = false, cooldown = 300 }, function(_, _, ctx)
    local identifier = ctx.target.identifier
    local list = {}

    for _, row in ipairs(MySQL.query.await([[
        SELECT id, reason, staff_name, UNIX_TIMESTAMP(created_at) AS ts FROM aa_admin_warns
        WHERE target_identifier = ? ORDER BY id DESC LIMIT 100
    ]], { identifier }) or {}) do
        list[#list + 1] = { kind = 'warn', id = row.id, reason = row.reason, staff = row.staff_name, ts = row.ts }
    end

    local now = os.time()
    for _, row in ipairs(MySQL.query.await([[
        SELECT id, reason, staff_name, permanent, active, unban_staff, UNIX_TIMESTAMP(expires_at) AS exp, UNIX_TIMESTAMP(created_at) AS ts
        FROM aa_admin_bans WHERE target_identifier = ? ORDER BY id DESC LIMIT 100
    ]], { identifier }) or {}) do
        local permanent = tonumber(row.permanent) == 1
        local status = 'actif'
        if tonumber(row.active) ~= 1 then
            status = row.unban_staff and ('levé par ' .. row.unban_staff) or 'levé'
        elseif not permanent and row.exp and row.exp <= now then
            status = 'terminé'
        elseif not permanent and not row.exp then
            status = 'sans durée (jamais appliqué)'
        end
        list[#list + 1] = {
            kind = 'ban', id = row.id, reason = row.reason, staff = row.staff_name, ts = row.ts,
            permanent = permanent, expires = row.exp, status = status, active = tonumber(row.active) == 1,
        }
    end

    for _, row in ipairs(MySQL.query.await([[
        SELECT id, action, staff_name, details, UNIX_TIMESTAMP(created_at) AS ts FROM aa_admin_logs
        WHERE target_identifier = ? AND action IN ('kick', 'jail', 'unjail') ORDER BY id DESC LIMIT 100
    ]], { identifier }) or {}) do
        local ok, details = pcall(json.decode, row.details or '{}')
        details = ok and type(details) == 'table' and details or {}
        list[#list + 1] = {
            kind = row.action, id = row.id, reason = details.raison, staff = row.staff_name, ts = row.ts,
            minutes = details.minutes,
        }
    end

    table.sort(list, function(a, b) return (a.ts or 0) > (b.ts or 0) end)
    return list
end)

-- Notes staff -----------------------------------------------------------------------

AAAdmin.Rpc('notes.list', { perm = 'notes_view', target = 'any', duty = false, cooldown = 200 }, function(_, _, ctx)
    return MySQL.query.await([[
        SELECT id, staff_name, note, UNIX_TIMESTAMP(created_at) AS ts FROM aa_admin_notes
        WHERE target_identifier = ? ORDER BY id DESC LIMIT 100
    ]], { ctx.target.identifier }) or {}
end)

AAAdmin.Rpc('notes.add', { perm = 'notes_add', target = 'any', duty = false, cooldown = 1000 }, function(src, data, ctx)
    local note = AAAdmin.Str(data.note, 1000)
    if note == '' then return false, 'empty' end
    local staffId, staffName = staffIds(src)
    local id = MySQL.insert.await('INSERT INTO aa_admin_notes (target_identifier, staff_name, note, staff_identifier) VALUES (?, ?, ?, ?)', {
        ctx.target.identifier, staffName, note, staffId,
    })
    AAAdmin.Log(src, 'note_add', ctx.target.identifier, ctx.target.name, { note = note })
    return { id = id }
end)

AAAdmin.Rpc('notes.remove', { perm = 'notes_delete', duty = false, cooldown = 300 }, function(src, data)
    local id = AAAdmin.Int(data.id, 1)
    if not id then return false, 'invalid' end
    local row = MySQL.single.await('SELECT target_identifier, note FROM aa_admin_notes WHERE id = ?', { id })
    if not row then return false, 'not_found' end
    MySQL.update.await('DELETE FROM aa_admin_notes WHERE id = ?', { id })
    AAAdmin.Log(src, 'note_delete', row.target_identifier, nil, { note = row.note })
    return true
end)

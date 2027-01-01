-- Bans : gardés en mémoire (aucune requête SQL à la connexion), appliqués sur TOUS les
-- identifiants connus du joueur (license, license2, discord, fivem, steam…) + jetons matériels.

local index = {}     -- [identifiant ou jeton] = ban
local bansById = {}

local function decodeList(raw)
    if type(raw) ~= 'string' or raw == '' then return {} end
    local ok, list = pcall(json.decode, raw)
    return ok and type(list) == 'table' and list or {}
end

local function indexBan(ban)
    bansById[ban.id] = ban
    for _, id in ipairs(ban.ids) do index[id] = ban end
    for _, token in ipairs(ban.tokens) do index[token] = ban end
end

local function unindexBan(banId)
    local ban = bansById[banId]
    if not ban then return end
    bansById[banId] = nil
    for key, b in pairs(index) do
        if b == ban then index[key] = nil end
    end
end

local function isExpired(ban)
    return not ban.permanent and ban.expires and ban.expires <= os.time()
end

local function buildBan(row)
    local ids = decodeList(row.identifiers)
    local seen = {}
    for _, id in ipairs(ids) do seen[id] = true end
    if row.target_license and row.target_license ~= '' and not seen[row.target_license] then
        ids[#ids + 1] = row.target_license
    end
    -- anciens bans : l'identifiant ESX (char1:hash) donne la license
    local hash = AAAdmin.HashOf(row.target_identifier)
    if hash and hash ~= '' then
        local license = 'license:' .. hash
        if not seen[license] and license ~= row.target_license then ids[#ids + 1] = license end
    end
    return {
        id = tonumber(row.id),
        identifier = row.target_identifier,
        name = row.target_name,
        reason = row.reason,
        staff = row.staff_name,
        permanent = tonumber(row.permanent) == 1,
        expires = tonumber(row.exp),
        created = tonumber(row.created),
        ids = ids,
        tokens = decodeList(row.tokens),
    }
end

function AAAdmin.LoadBans()
    index, bansById = {}, {}
    local rows = MySQL.query.await([[
        SELECT id, target_identifier, target_license, target_name, staff_name, reason, permanent, identifiers, tokens,
               UNIX_TIMESTAMP(expires_at) AS exp, UNIX_TIMESTAMP(created_at) AS created
        FROM aa_admin_bans WHERE active = 1
    ]]) or {}
    local count = 0
    for _, row in ipairs(rows) do
        local ban = buildBan(row)
        -- ancien bug : ban temporaire sans date de fin → jamais appliqué, on le laisse tel quel
        if ban.permanent or ban.expires then
            if not isExpired(ban) then
                indexBan(ban)
                count = count + 1
            end
        end
    end
    print(('[aa_admin] %d ban(s) actif(s) chargé(s).'):format(count))
end

function AAAdmin.FindBan(src)
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        local kind = id:match('^([^:]+):')
        if not (Config.Bans.skipIdentifiers or {})[kind] then
            local ban = index[id]
            if ban and not isExpired(ban) then return ban end
        end
    end
    for _, token in ipairs(AAAdmin.GetTokens(src)) do
        local ban = index[token]
        if ban and not isExpired(ban) then return ban end
    end
    return nil
end

function AAAdmin.BanMessage(ban)
    local ending = ban.permanent and 'Définitif' or os.date('%d/%m/%Y à %H:%M', ban.expires)
    return ('\nTu es banni de %s.\n\nRaison : %s\nFin : %s\nBan n°%s par %s\n\n%s'):format(
        Config.ServerName, ban.reason or '—', ending, ban.id, ban.staff or 'le staff', Config.Bans.appeal or '')
end

AddEventHandler('playerConnecting', function(_, setKickReason)
    local src = source
    local ban = AAAdmin.FindBan(src)
    if ban then
        setKickReason(AAAdmin.BanMessage(ban))
        CancelEvent()
    end
end)

--- Identifiants + jetons d'une cible (en ligne : direct ; hors ligne : registre ou license déduite)
local function collectTargetIds(target)
    local ids, tokens = {}, {}
    local skip = Config.Bans.skipIdentifiers or {}
    if target.online then
        for kind, id in pairs(AAAdmin.GetIdentifierMap(target.src)) do
            if not skip[kind] then ids[#ids + 1] = id end
        end
        tokens = AAAdmin.GetTokens(target.src)
    else
        local reg = AAAdmin.GetRegistry(target.identifier)
        if reg then
            ids = reg.identifiers
            tokens = reg.tokens
        end
        if #ids == 0 then
            local hash = AAAdmin.HashOf(target.identifier)
            if hash then ids[1] = 'license:' .. hash end
        end
    end
    return ids, tokens
end

--- Bannit une cible résolue. seconds = 0 → définitif
function AAAdmin.BanTarget(staffSrc, target, reason, seconds)
    local ids, tokens = collectTargetIds(target)
    local license
    for _, id in ipairs(ids) do
        if id:find('^license:') then license = id break end
    end

    local permanent = (seconds or 0) <= 0
    local expires = not permanent and (os.time() + seconds) or nil
    local staffId = staffSrc and staffSrc > 0 and AAAdmin.GetIdentifier(staffSrc) or 'system'
    local staffName = staffSrc and staffSrc > 0 and AAAdmin.GetPlayerName(staffSrc) or 'Système'

    local id = MySQL.insert.await([[
        INSERT INTO aa_admin_bans (target_identifier, target_license, target_name, staff_identifier, staff_name, reason,
            expires_at, permanent, active, identifiers, tokens)
        VALUES (?, ?, ?, ?, ?, ?, IF(? IS NULL, NULL, FROM_UNIXTIME(?)), ?, 1, ?, ?)
    ]], {
        target.identifier, license, target.name, staffId, staffName, reason,
        expires, expires, permanent and 1 or 0, json.encode(ids), json.encode(tokens),
    })
    if not id then return nil end

    local ban = {
        id = id, identifier = target.identifier, name = target.name, reason = reason, staff = staffName,
        permanent = permanent, expires = expires, created = os.time(), ids = ids, tokens = tokens,
    }
    indexBan(ban)

    AAAdmin.Log(staffSrc, 'ban', target.identifier, target.name, {
        raison = reason, duree = AAAdmin.FormatDuration(seconds), ban = id, hors_ligne = not target.online or nil,
    })
    TriggerEvent('aa_admin:playerBanned', ban)

    if target.online then
        DropPlayer(target.src, AAAdmin.BanMessage(ban))
    end
    return ban
end

function AAAdmin.Unban(staffSrc, banId)
    local row = MySQL.single.await('SELECT id, target_identifier, target_name, reason, active FROM aa_admin_bans WHERE id = ?', { banId })
    if not row then return false, 'not_found' end
    if tonumber(row.active) ~= 1 then return false, 'already_unbanned' end
    MySQL.update.await('UPDATE aa_admin_bans SET active = 0, unban_staff = ?, unban_at = NOW() WHERE id = ?', {
        AAAdmin.GetPlayerName(staffSrc), banId,
    })
    unindexBan(banId)
    AAAdmin.Log(staffSrc, 'unban', row.target_identifier, row.target_name, { ban = banId, raison_du_ban = row.reason })
    TriggerEvent('aa_admin:playerUnbanned', { id = banId, identifier = row.target_identifier })
    return true
end

--- Efface le ban de la base (actif ou déjà levé). Le joueur peut se reconnecter.
function AAAdmin.DeleteBan(staffSrc, banId)
    local row = MySQL.single.await('SELECT id, target_identifier, target_name, reason, active FROM aa_admin_bans WHERE id = ?', { banId })
    if not row then return false, 'not_found' end
    MySQL.update.await('DELETE FROM aa_admin_bans WHERE id = ?', { banId })
    unindexBan(banId)
    AAAdmin.Log(staffSrc, 'ban_delete', row.target_identifier, row.target_name, {
        ban = banId, raison_du_ban = row.reason, etait_actif = tonumber(row.active) == 1 or nil,
    })
    TriggerEvent('aa_admin:playerBanDeleted', { id = banId, identifier = row.target_identifier })
    return true
end

function AAAdmin.ActiveBanCount()
    local n = 0
    for _, ban in pairs(bansById) do
        if not isExpired(ban) then n = n + 1 end
    end
    return n
end

function AAAdmin.IsIdentifierBanned(identifier)
    for _, ban in pairs(bansById) do
        if ban.identifier == identifier and not isExpired(ban) then return ban end
    end
    return nil
end

-- Bans arrivés à échéance : retirés de la mémoire et marqués inactifs
CreateThread(function()
    while true do
        Wait(300000)
        local expired = {}
        for id, ban in pairs(bansById) do
            if isExpired(ban) then expired[#expired + 1] = id end
        end
        for _, id in ipairs(expired) do unindexBan(id) end
        if #expired > 0 then
            MySQL.update('UPDATE aa_admin_bans SET active = 0 WHERE active = 1 AND permanent = 0 AND expires_at IS NOT NULL AND expires_at < NOW()')
        end
    end
end)

-- Panel ---------------------------------------------------------------------------

AAAdmin.Rpc('ban.add', { perm = 'player_ban', target = 'any', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    local reason = AAAdmin.Str(data.reason, 500)
    if reason == '' then return false, 'no_reason' end
    local seconds = AAAdmin.Int(data.seconds, 0, 315360000)
    if seconds == nil and data.duration then seconds = AAAdmin.ParseDuration(data.duration) end
    if seconds == nil then return false, 'invalid_duration' end
    if AAAdmin.IsIdentifierBanned(ctx.target.identifier) then return false, 'already_banned' end
    local ban = AAAdmin.BanTarget(src, ctx.target, reason, seconds)
    if not ban then return false, 'failed' end
    return { id = ban.id }
end)

AAAdmin.Rpc('ban.remove', { perm = 'player_unban', cooldown = 500 }, function(src, data)
    local banId = AAAdmin.Int(data.banId, 1)
    if not banId then return false, 'invalid' end
    return AAAdmin.Unban(src, banId)
end)

AAAdmin.Rpc('ban.delete', { perm = 'ban_delete', cooldown = 500 }, function(src, data)
    local banId = AAAdmin.Int(data.banId, 1)
    if not banId then return false, 'invalid' end
    return AAAdmin.DeleteBan(src, banId)
end)

AAAdmin.Rpc('ban.list', { perm = { 'ban_list', 'player_unban' }, duty = false, cooldown = 300 }, function(_, data)
    local where, params = { 'b.active = ?' }, { data.inactive and 0 or 1 }
    local search = AAAdmin.Str(data.search, 64)
    if search ~= '' then
        local like = '%' .. search:gsub('[%%_]', '') .. '%'
        where[#where + 1] = '(b.target_name LIKE ? OR b.target_identifier LIKE ? OR b.reason LIKE ? OR b.staff_name LIKE ? OR b.id = ?)'
        params[#params + 1] = like
        params[#params + 1] = like
        params[#params + 1] = like
        params[#params + 1] = like
        params[#params + 1] = tonumber(search) or -1
    end
    local rows = MySQL.query.await(([[
        SELECT b.id, b.target_name, b.target_identifier, b.reason, b.staff_name, b.permanent, b.active, b.unban_staff,
               UNIX_TIMESTAMP(b.expires_at) AS expires, UNIX_TIMESTAMP(b.created_at) AS created
        FROM aa_admin_bans b WHERE %s ORDER BY b.id DESC LIMIT 200
    ]]):format(table.concat(where, ' AND ')), params) or {}
    local now = os.time()
    for _, row in ipairs(rows) do
        row.permanent = tonumber(row.permanent) == 1
        row.expired = not row.permanent and row.expires ~= nil and row.expires <= now
        row.invalid = not row.permanent and row.expires == nil
    end
    return rows
end)

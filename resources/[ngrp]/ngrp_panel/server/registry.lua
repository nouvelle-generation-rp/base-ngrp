-- Registre des joueurs : identifiants, jetons matériels, temps de jeu, étiquettes.
-- Sert aux bans hors ligne (on connaît tous les identifiants du joueur) et à la fiche joueur.

local function encodeIds(ids)
    local list = {}
    for kind, id in pairs(ids or {}) do
        if kind ~= 'ip' then list[#list + 1] = id end
    end
    table.sort(list)
    return json.encode(list)
end

AAAdmin.On('playerLoaded', function(src, entry, _, alreadyOnline)
    entry.tokens = AAAdmin.GetTokens(src)
    MySQL.insert([[
        INSERT INTO aa_admin_players (identifier, license, name, fivem_name, identifiers, tokens, last_seen, connections)
        VALUES (?, ?, ?, ?, ?, ?, NOW(), 1)
        ON DUPLICATE KEY UPDATE license = VALUES(license), name = VALUES(name), fivem_name = VALUES(fivem_name),
            identifiers = VALUES(identifiers), tokens = VALUES(tokens), last_seen = NOW(), connections = connections + ?
    ]], {
        entry.identifier,
        entry.ids.license,
        entry.name,
        entry.fivemName,
        encodeIds(entry.ids),
        json.encode(entry.tokens),
        alreadyOnline and 0 or 1, -- un redémarrage de la ressource n'est pas une nouvelle connexion
    })
end)

local function savePlaytime(entry)
    if not entry or not entry.joinedAt then return end
    local seconds = os.time() - entry.joinedAt
    entry.joinedAt = os.time()
    if seconds <= 0 then return end
    MySQL.update('UPDATE aa_admin_players SET playtime = playtime + ?, last_seen = NOW() WHERE identifier = ?', {
        seconds, entry.identifier,
    })
end

AAAdmin.On('playerDropped', function(_, entry)
    savePlaytime(entry)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, entry in pairs(AAAdmin.Players) do savePlaytime(entry) end
end)

function AAAdmin.GetRegistry(identifier)
    local row = MySQL.single.await([[
        SELECT identifier, license, name, fivem_name, identifiers, tokens, flags, playtime, connections,
               UNIX_TIMESTAMP(first_seen) AS first_seen, UNIX_TIMESTAMP(last_seen) AS last_seen
        FROM aa_admin_players WHERE identifier = ?
    ]], { identifier })
    if not row then return nil end
    local ok, ids = pcall(json.decode, row.identifiers or '[]')
    row.identifiers = ok and type(ids) == 'table' and ids or {}
    local okT, tokens = pcall(json.decode, row.tokens or '[]')
    row.tokens = okT and type(tokens) == 'table' and tokens or {}
    row.flags = AAAdmin.ParseFlags(row.flags)
    return row
end

function AAAdmin.ParseFlags(raw)
    local list = {}
    for id in tostring(raw or ''):gmatch('[^,]+') do list[#list + 1] = id end
    return list
end

local validFlags = {}
for _, f in ipairs(Config.Flags or {}) do validFlags[f.id] = true end

AAAdmin.Rpc('flags.set', { perm = 'flags_edit', target = 'any', cooldown = 300 }, function(src, data, ctx)
    local flag = AAAdmin.Str(data.flag, 32)
    if not validFlags[flag] then return false, 'invalid' end
    local target = ctx.target
    local row = MySQL.single.await('SELECT flags FROM aa_admin_players WHERE identifier = ?', { target.identifier })
    local flags = AAAdmin.ParseFlags(row and row.flags)
    local set, out = {}, {}
    for _, f in ipairs(flags) do set[f] = true end
    set[flag] = data.enabled == true or nil
    for _, f in ipairs(Config.Flags) do
        if set[f.id] then out[#out + 1] = f.id end
    end
    local value = table.concat(out, ',')
    MySQL.insert.await([[
        INSERT INTO aa_admin_players (identifier, name, flags) VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE flags = VALUES(flags)
    ]], { target.identifier, target.name, value })
    AAAdmin.Log(src, 'flag', target.identifier, target.name, { etiquette = flag, active = data.enabled == true })
    return out
end)

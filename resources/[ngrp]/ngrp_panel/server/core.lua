AAAdmin = AAAdmin or {}

-- Cache des joueurs chargés : [src] = { src, identifier, name, fivemName, group, job, ids, owner, joinedAt }
-- Rempli par les événements ESX : les vérifications de droits ne rappellent jamais ESX.
AAAdmin.Players = {}
AAAdmin.ByIdentifier = {}

local listeners = {}

function AAAdmin.On(name, fn)
    listeners[name] = listeners[name] or {}
    listeners[name][#listeners[name] + 1] = fn
end

function AAAdmin.Emit(name, ...)
    local list = listeners[name]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then
            print(('^1[aa_admin] %s : %s^0'):format(name, tostring(err)))
        end
    end
end

-- ESX -------------------------------------------------------------------------

local esxObject

function AAAdmin.GetESX()
    if esxObject then return esxObject end
    if GetResourceState('es_extended') ~= 'started' then return nil end
    local ok, obj = pcall(function()
        return exports['es_extended']:getSharedObject()
    end)
    if ok and obj then esxObject = obj end
    return esxObject
end

function AAAdmin.GetXPlayer(src)
    local ESX = AAAdmin.GetESX()
    if not ESX or not src then return nil end
    return ESX.GetPlayerFromId(src)
end

-- Outils ----------------------------------------------------------------------

function AAAdmin.Str(value, maxLen)
    -- texte ou nombre seulement : un tableau envoyé par un client modifié donnerait « table: 0x… »
    local kind = type(value)
    if kind ~= 'string' and kind ~= 'number' then return '' end
    local s = tostring(value):gsub('^%s+', ''):gsub('%s+$', '')
    if maxLen and #s > maxLen then
        local cut = maxLen
        -- ne pas couper au milieu d'un caractère accentué (octets de suite UTF-8 : 10xxxxxx)
        while cut > 0 and (s:byte(cut + 1) & 0xC0) == 0x80 do cut = cut - 1 end
        s = s:sub(1, cut)
    end
    return s
end

function AAAdmin.Int(value, min, max)
    local n = tonumber(value)
    if not n or n ~= n then return nil end
    n = math.floor(n)
    if min and n < min then return nil end
    if max and n > max then return nil end
    return n
end

--- Carte de notification sur le côté de l'écran du joueur
--- ntype : success | error | warning | info | sanction | action | report
--- fields : { { label = 'Motif', value = '…' }, … } (facultatif)
function AAAdmin.Notify(src, description, ntype, title, duration, fields)
    if not src or src < 1 then return end
    TriggerClientEvent('aa_admin:notify', src, {
        title = title or Config.ServerName,
        message = description,
        type = ntype or 'info',
        duration = duration,
        fields = fields,
    })
end

function AAAdmin.PedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local c = GetEntityCoords(ped)
    return { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) }
end

function AAAdmin.FormatDuration(seconds)
    seconds = math.floor(tonumber(seconds) or 0)
    if seconds <= 0 then return 'définitif' end
    local d = seconds // 86400
    local h = (seconds % 86400) // 3600
    local m = (seconds % 3600) // 60
    local parts = {}
    if d > 0 then parts[#parts + 1] = d .. ' j' end
    if h > 0 then parts[#parts + 1] = h .. ' h' end
    if m > 0 and d == 0 then parts[#parts + 1] = m .. ' min' end
    if #parts == 0 then parts[1] = seconds .. ' s' end
    return table.concat(parts, ' ')
end

--- '2h', '3j', '1j12h', '30m', '1w', 'perm' → secondes (0 = définitif, nil = invalide)
function AAAdmin.ParseDuration(text)
    text = tostring(text or ''):lower():gsub('%s+', '')
    if text == '' then return nil end
    if text == 'perm' or text == 'permanent' or text == 'def' or text == 'definitif' or text == '0' then
        return 0
    end
    if text:match('^%d+$') then
        return tonumber(text) * 3600 -- nombre seul = heures
    end
    local units = { y = 31536000, a = 31536000, w = 604800, s = 604800, d = 86400, j = 86400, h = 3600, m = 60 }
    local total, matched = 0, 0
    for amount, unit in text:gmatch('(%d+)(%a)') do
        local mult = units[unit]
        if not mult then return nil end
        total = total + tonumber(amount) * mult
        matched = matched + #amount + 1
    end
    if matched ~= #text or total <= 0 then return nil end
    return total
end

-- Identifiants -----------------------------------------------------------------

--- { license = 'license:…', license2 = …, discord = …, fivem = …, steam = …, ip = … }
function AAAdmin.GetIdentifierMap(src)
    local map = {}
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        local kind = id:match('^([^:]+):')
        if kind and not map[kind] then map[kind] = id end
    end
    return map
end

function AAAdmin.GetTokens(src)
    local tokens = {}
    local count = GetNumPlayerTokens(src) or 0
    for i = 0, math.min(count, 20) - 1 do
        local token = GetPlayerToken(src, i)
        if token then tokens[#tokens + 1] = token end
    end
    return tokens
end

--- Partie après « type: » (char1:abc → abc, license:abc → abc)
function AAAdmin.HashOf(identifier)
    if type(identifier) ~= 'string' then return nil end
    return identifier:match(':(.+)$') or identifier
end

function AAAdmin.GetLicense(src)
    local p = AAAdmin.Players[src]
    if p and p.ids and p.ids.license then return p.ids.license end
    return GetPlayerIdentifierByType(src, 'license')
end

-- Métiers (libellés en mémoire, rafraîchis avec ESX) ---------------------------

local jobLabels = {}

function AAAdmin.RefreshJobs()
    local ESX = AAAdmin.GetESX()
    if not ESX then return end
    local ok, jobs = pcall(function() return ESX.GetJobs() end)
    if not ok or type(jobs) ~= 'table' then return end
    jobLabels = {}
    for name, job in pairs(jobs) do
        jobLabels[name] = job.label or name
    end
    AAAdmin.JobsCache = jobs
end

function AAAdmin.JobLabel(name)
    if not name or name == '' then return '—' end
    return jobLabels[name] or name
end

AddEventHandler('esx:jobsRefreshed', function()
    SetTimeout(500, AAAdmin.RefreshJobs)
end)

-- Cache joueurs -------------------------------------------------------------

local function readJob(job)
    if type(job) ~= 'table' then
        return { name = 'unemployed', label = 'Sans emploi', grade = 0, gradeLabel = '' }
    end
    return {
        name = job.name,
        label = job.label or AAAdmin.JobLabel(job.name),
        grade = tonumber(job.grade) or 0,
        gradeLabel = job.grade_label or job.gradeLabel or '',
    }
end

function AAAdmin.CachePlayer(src, xPlayer)
    if not src or not xPlayer or not xPlayer.identifier then return nil end
    local entry = AAAdmin.Players[src] or { joinedAt = os.time() }
    if entry.identifier and entry.identifier ~= xPlayer.identifier then
        AAAdmin.ByIdentifier[entry.identifier] = nil
        entry.joinedAt = os.time()
    end

    local okName, rpName = pcall(function()
        return xPlayer.getName and xPlayer.getName()
    end)

    entry.src = src
    entry.identifier = xPlayer.identifier
    entry.name = (okName and rpName and rpName ~= '' and rpName) or xPlayer.name or GetPlayerName(src) or ('ID ' .. src)
    entry.group = xPlayer.group or 'user'
    entry.job = readJob(xPlayer.job)
    entry.fivemName = GetPlayerName(src) or entry.name
    entry.ids = AAAdmin.GetIdentifierMap(src)
    entry.owner = entry.group == 'owner' or (AAAdmin.IsOwnerIdentity and AAAdmin.IsOwnerIdentity(entry.ids, entry.identifier)) or false

    AAAdmin.Players[src] = entry
    AAAdmin.ByIdentifier[entry.identifier] = src
    return entry
end

function AAAdmin.GetPlayer(src)
    return AAAdmin.Players[tonumber(src) or -1]
end

function AAAdmin.GetPlayerByIdentifier(identifier)
    local src = AAAdmin.ByIdentifier[identifier]
    return src and AAAdmin.Players[src] or nil
end

function AAAdmin.GetPlayerName(src)
    local p = AAAdmin.Players[src]
    if p then return p.name end
    return GetPlayerName(src) or ('ID %s'):format(src)
end

function AAAdmin.GetIdentifier(src)
    local p = AAAdmin.Players[src]
    return p and p.identifier or nil
end

local function forget(src, reason)
    local entry = AAAdmin.Players[src]
    if not entry then return end
    AAAdmin.Emit('playerDropped', src, entry, reason)
    AAAdmin.Players[src] = nil
    if AAAdmin.ByIdentifier[entry.identifier] == src then
        AAAdmin.ByIdentifier[entry.identifier] = nil
    end
end

AddEventHandler('esx:playerLoaded', function(playerId, xPlayer, isNew)
    local src = tonumber(playerId) or (xPlayer and xPlayer.source)
    if not src or not AAAdmin.Ready then return end
    local entry = AAAdmin.CachePlayer(src, xPlayer)
    if entry then AAAdmin.Emit('playerLoaded', src, entry, isNew == true) end
end)

AddEventHandler('esx:setJob', function(playerId, job)
    local entry = AAAdmin.Players[tonumber(playerId) or -1]
    if entry then entry.job = readJob(job) end
end)

AddEventHandler('esx:setGroup', function(playerId, group, lastGroup)
    local src = tonumber(playerId)
    local entry = AAAdmin.Players[src or -1]
    if not entry then return end
    entry.group = group or 'user'
    AAAdmin.Emit('groupChanged', src, entry, lastGroup)
end)

-- /relog (multipersonnage) : le personnage quitte, le joueur reste connecté
AddEventHandler('esx:playerLogout', function(playerId)
    forget(tonumber(playerId), 'logout')
end)

AddEventHandler('playerDropped', function(reason)
    forget(source, reason)
end)

--- Chargement des joueurs déjà connectés (restart de la ressource)
function AAAdmin.SeedPlayers()
    local ESX = AAAdmin.GetESX()
    if not ESX then return end
    local ok, players = pcall(function() return ESX.GetExtendedPlayers() end)
    if not ok or type(players) ~= 'table' then return end
    for _, xPlayer in pairs(players) do
        local src = xPlayer and xPlayer.source
        if src then
            local entry = AAAdmin.CachePlayer(src, xPlayer)
            if entry then AAAdmin.Emit('playerLoaded', src, entry, false, true) end -- true = déjà connecté
        end
    end
end

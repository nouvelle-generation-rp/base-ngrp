-- Logs : base de données (insertions groupées) + Discord (file d'attente, 10 embeds par envoi,
-- respect des limites de Discord). Rien n'est envoyé à chaque action : tout part toutes les 2 s.

local LABELS = {
    duty_on = 'Prise de service', duty_off = 'Fin de service', panel_open = 'Ouverture du panel',
    teleport_to = 'TP sur un joueur', teleport_here = 'TP d\'un joueur sur soi', teleport_back = 'Renvoi à la position précédente',
    self_teleport = 'TP perso', spectate = 'Spectate', routing_bucket = 'Routing bucket',
    revive = 'Réanimation', heal = 'Soins', kill = 'Kill', freeze = 'Gel', unfreeze = 'Dégel', armor = 'Gilet donné',
    feed = 'Nourri / hydraté', troll = 'Action troll', unarm = 'Désarmé', clothing = 'Menu vêtements ouvert',
    ped = 'Ped changé', message = 'Message privé', screenshot = 'Capture d\'écran', identity = 'Identité modifiée',
    inv_remove = 'Objet retiré', inv_give = 'Objet donné', inv_clear = 'Inventaire vidé', inv_open = 'Inventaire ouvert',
    warn = 'Avertissement', warn_remove = 'Avertissement retiré', kick = 'Expulsion', ban = 'Ban', unban = 'Déban', ban_delete = 'Ban supprimé',
    jail = 'Prison', unjail = 'Sortie de prison', wipe = 'Wipe personnage',
    give_money = 'Argent donné', remove_money = 'Argent retiré', set_money = 'Solde fixé',
    set_job = 'Métier modifié', set_group = 'Groupe modifié', note_add = 'Note ajoutée', note_delete = 'Note supprimée', flag = 'Étiquette',
    announce = 'Annonce serveur', weather = 'Météo', time = 'Heure', blackout = 'Blackout',
    resource = 'Ressource', console = 'Commande console', kickall = 'Expulsion générale', cleanup = 'Nettoyage de la map',
    vehicle_destroy = 'Véhicule cassé', vehicle_repair = 'Véhicule réparé', vehicle_spawn = 'Véhicule sorti',
    vehicle_delete = 'Véhicule supprimé', vehicle_give = 'Véhicule donné', vehicle_db_delete = 'Véhicule supprimé du garage',
    vehicle_edit = 'Véhicule modifié', vehicle_tune = 'Véhicule modifié (tuning/plaque)',
    vehicle_tyres_burst = 'Pneus crevés', vehicle_tyres_fix = 'Pneus réparés', vehicle_eject = 'Occupants sortis du véhicule',
    vehicle_identify = 'Véhicule identifié', inv_set = 'Quantité d\'objet modifiée',
    self_noclip = 'Noclip', self_godmode = 'Godmode', self_invisible = 'Invisible', staff_player_tags = 'Noms joueurs',
    self_blips = 'Blips joueurs', self_vision = 'Vision', self_powers = 'Pouvoirs', self_heal = 'Soins perso', self_coords = 'Coordonnées',
    report_new = 'Nouveau report', report_claim = 'Report pris', report_close = 'Report fermé', report_reply = 'Réponse à un report',
    society_deposit = 'Dépôt société', society_withdraw = 'Retrait société',
    perm_set = 'Permission modifiée', group_create = 'Grade créé', group_edit = 'Grade modifié', group_delete = 'Grade supprimé', teleport_add = 'Lieu de TP ajouté', teleport_remove = 'Lieu de TP supprimé',
    outfit_save = 'Tenue staff enregistrée', outfit_delete = 'Tenue staff supprimée',
    handling_set = 'Puissance véhicule réglée', handling_remove = 'Réglage véhicule retiré',
}

local CATEGORY = {
    warn = 'sanctions', warn_remove = 'sanctions', kick = 'sanctions', ban = 'sanctions', unban = 'sanctions', ban_delete = 'sanctions',
    jail = 'sanctions', unjail = 'sanctions', wipe = 'sanctions', kickall = 'sanctions',
    give_money = 'economie', remove_money = 'economie', set_money = 'economie', inv_give = 'economie',
    inv_remove = 'economie', inv_clear = 'economie', inv_set = 'economie', vehicle_give = 'economie', vehicle_db_delete = 'economie',
    society_deposit = 'economie', society_withdraw = 'economie',
    report_new = 'reports', report_claim = 'reports', report_close = 'reports', report_reply = 'reports',
    duty_on = 'service', duty_off = 'service',
}

local COLORS = { sanctions = 15548997, economie = 15105570, reports = 3447003, service = 5763719, actions = 9807270 }

AAAdmin.LogLabels = LABELS

function AAAdmin.LogLabel(action)
    return LABELS[action] or action
end

local function webhookFor(category)
    local hooks = ServerConfig.Webhooks or {}
    local url = hooks[category]
    if url and url ~= '' then return url end
    local convar = GetConvar('aa_admin_webhook', '')
    if convar ~= '' then return convar end
    return hooks.default ~= '' and hooks.default or nil
end

local function formatDetails(details)
    if details == nil then return nil end
    if type(details) ~= 'table' then return tostring(details) end
    local parts = {}
    for k, v in pairs(details) do
        if type(v) == 'table' then v = json.encode(v) end
        parts[#parts + 1] = ('**%s** : %s'):format(tostring(k), tostring(v))
    end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, '\n') or nil
end

-- File Discord ------------------------------------------------------------------

local discordQueues = {}   -- [url] = { embeds… }
local discordBusy = {}
local discordFails = {}    -- [url] = échecs réseau d'affilée (nouvel essai de plus en plus espacé)
local scheduleFlush

local function sendBatch(url)
    local queue = discordQueues[url]
    if discordBusy[url] or not queue or #queue == 0 then return end
    discordBusy[url] = true

    local batch = {}
    for i = 1, math.min(10, #queue) do batch[i] = queue[i] end

    local cfg = ServerConfig.Discord or {}
    PerformHttpRequest(url, function(status, body, headers)
        if status == 429 then
            local retry = 2000
            local ok, data = pcall(json.decode, body or '')
            if ok and type(data) == 'table' and data.retry_after then
                retry = math.floor((tonumber(data.retry_after) or 2) * 1000) + 250
            end
            SetTimeout(retry, function()
                discordBusy[url] = nil
                sendBatch(url)
            end)
            return
        end
        if status >= 200 and status < 500 then
            -- envoyé, ou refusé par Discord (URL invalide / supprimée, message refusé) : inutile de réessayer
            for _ = 1, #batch do table.remove(queue, 1) end
            discordFails[url] = nil
            if status >= 400 then
                print(('^3[aa_admin] Webhook Discord refusé (%s) : vérifie l\'URL dans server/config_server.lua^0'):format(status))
            end
            discordBusy[url] = nil
            if #queue > 0 then scheduleFlush() end
            return
        end
        -- erreur réseau ou Discord indisponible : nouvel essai dans 2 s, 4 s, 8 s… (60 s au plus)
        local fails = (discordFails[url] or 0) + 1
        discordFails[url] = fails
        SetTimeout(math.min(60000, 1000 * 2 ^ fails), function()
            discordBusy[url] = nil
            sendBatch(url)
        end)
    end, 'POST', json.encode({
        username = cfg.botName or Config.ServerName,
        avatar_url = cfg.avatarUrl ~= '' and cfg.avatarUrl or nil,
        embeds = batch,
    }), { ['Content-Type'] = 'application/json' })
end

local function queueDiscord(category, embed)
    local url = webhookFor(category)
    if not url then return end
    local queue = discordQueues[url]
    if not queue then
        queue = {}
        discordQueues[url] = queue
    end
    if #queue >= 300 then table.remove(queue, 1) end
    queue[#queue + 1] = embed
    scheduleFlush()
end

-- File base de données ----------------------------------------------------------

local dbQueue = {}

local function flushDb()
    if #dbQueue == 0 then return end
    local rows = dbQueue
    dbQueue = {}
    local values, params = {}, {}
    local n = 0
    for i = 1, #rows do
        local r = rows[i]
        -- index explicite (des valeurs peuvent être nil) et jamais de nil en dernier paramètre
        -- (oxmysql décalerait les valeurs) : l'identifiant staff ferme chaque ligne
        values[i] = '(?, ?, ?, ?, ?, ?)'
        params[n + 1] = r[4]
        params[n + 2] = r[5]
        params[n + 3] = r[6]
        params[n + 4] = r[2]
        params[n + 5] = r[3]
        params[n + 6] = r[1]
        n = n + 6
    end
    MySQL.insert(('INSERT INTO aa_admin_logs (target_identifier, target_name, details, staff_name, action, staff_identifier) VALUES %s')
        :format(table.concat(values, ',')), params)
end

-- Aucun travail tant qu'il n'y a rien à écrire : un envoi groupé est programmé 2 s après le premier log
local flushPending = false

function scheduleFlush()
    if flushPending then return end
    flushPending = true
    SetTimeout(2000, function()
        flushPending = false
        flushDb()
        for url, queue in pairs(discordQueues) do
            if #queue > 0 then sendBatch(url) end
        end
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then flushDb() end
end)

--- @param staffSrc number|nil  (0 / nil = système / console)
function AAAdmin.Log(staffSrc, action, targetIdentifier, targetName, details)
    local cfg = Config.Logs or {}
    if cfg.enabled == false then return end

    local staffId, staffName, staffLicense = 'system', 'Système', nil
    if staffSrc and staffSrc > 0 then
        local p = AAAdmin.Players[staffSrc]
        staffId = p and p.identifier or ('src:' .. staffSrc)
        staffName = p and p.name or GetPlayerName(staffSrc) or ('ID ' .. staffSrc)
        staffLicense = p and p.ids and p.ids.license or nil
    end

    if cfg.database ~= false then
        dbQueue[#dbQueue + 1] = {
            staffId, staffName, action, targetIdentifier, targetName,
            details ~= nil and json.encode(details) or nil,
        }
        if #dbQueue >= 50 then flushDb() else scheduleFlush() end
    end

    if cfg.discordIgnore and cfg.discordIgnore[action] then return end

    local category = CATEGORY[action] or 'actions'
    local fields = {
        { name = 'Staff', value = ('%s\n`%s`%s'):format(staffName, staffId, staffLicense and ('\n`' .. staffLicense .. '`') or ''), inline = true },
    }
    if targetIdentifier or targetName then
        fields[#fields + 1] = { name = 'Joueur', value = ('%s\n`%s`'):format(targetName or '—', targetIdentifier or '—'), inline = true }
    end
    local text = formatDetails(details)
    if text then
        fields[#fields + 1] = { name = 'Détails', value = text:sub(1, 1024), inline = false }
    end

    queueDiscord(category, {
        title = AAAdmin.LogLabel(action),
        color = COLORS[category] or COLORS.actions,
        fields = fields,
        footer = { text = Config.ServerName },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    })
end

-- Purge -------------------------------------------------------------------------

function AAAdmin.PurgeLogs()
    local days = tonumber(Config.Logs.retentionDays) or 0
    if days <= 0 then return end
    MySQL.update('DELETE FROM aa_admin_logs WHERE created_at < (NOW() - INTERVAL ? DAY)', { days }, function(count)
        if count and count > 0 then
            print(('[aa_admin] %d logs de plus de %d jours supprimés.'):format(count, days))
        end
    end)
end

-- Lecture depuis le panel ---------------------------------------------------------

AAAdmin.Rpc('logs.list', { perm = 'logs_view', duty = false, cooldown = 300 }, function(src, data)
    local where, params = {}, {}
    local action = AAAdmin.Str(data.action, 64)
    if action ~= '' then
        where[#where + 1] = 'action = ?'
        params[#params + 1] = action
    end
    local search = AAAdmin.Str(data.search, 64)
    if search ~= '' then
        local like = '%' .. search:gsub('[%%_]', '') .. '%'
        where[#where + 1] = '(staff_name LIKE ? OR target_name LIKE ? OR target_identifier LIKE ? OR staff_identifier LIKE ? OR details LIKE ?)'
        for _ = 1, 5 do params[#params + 1] = like end
    end
    local identifier = AAAdmin.Str(data.identifier, 64)
    if identifier ~= '' then
        where[#where + 1] = '(target_identifier = ? OR staff_identifier = ?)'
        params[#params + 1] = identifier
        params[#params + 1] = identifier
    end

    local page = AAAdmin.Int(data.page, 1, 10000) or 1
    local perPage = 50
    params[#params + 1] = perPage + 1
    params[#params + 1] = (page - 1) * perPage

    local rows = MySQL.query.await(([[
        SELECT id, staff_name, staff_identifier, action, target_name, target_identifier, details,
               UNIX_TIMESTAMP(created_at) AS ts
        FROM aa_admin_logs %s ORDER BY id DESC LIMIT ? OFFSET ?
    ]]):format(#where > 0 and ('WHERE ' .. table.concat(where, ' AND ')) or ''), params) or {}

    local hasMore = #rows > perPage
    if hasMore then rows[#rows] = nil end
    for _, row in ipairs(rows) do
        row.label = AAAdmin.LogLabel(row.action)
    end
    return { rows = rows, page = page, hasMore = hasMore }
end)

AAAdmin.Rpc('logs.actions', { perm = 'logs_view', duty = false }, function()
    local list = {}
    for id, label in pairs(LABELS) do list[#list + 1] = { id = id, label = label } end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end)

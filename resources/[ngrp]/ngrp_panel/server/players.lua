-- Joueurs : liste, fiche, téléportations, santé, actions, argent, métier, groupe, identité

local LastPos = {}          -- [src] = { x, y, z, w, bucket } : position avant le dernier TP (pour /back)
local SpectateBucket = {}   -- [src] = bucket d'origine pendant un spectate

local function targetName(t) return t.name or ('ID ' .. tostring(t.src)) end

local function anticheat(src, seconds)
    if AAAdmin.AnticheatBypass then pcall(AAAdmin.AnticheatBypass, src, seconds or 10) end
end

--- Téléporte un joueur (côté client, avec recherche du sol si demandé) en mémorisant sa position
function AAAdmin.TeleportPlayer(src, coords, opts)
    opts = opts or {}
    local before = AAAdmin.PedCoords(src)
    if before and not opts.noSave then
        before.bucket = GetPlayerRoutingBucket(src)
        LastPos[src] = before
    end
    if opts.bucket ~= nil and opts.bucket ~= GetPlayerRoutingBucket(src) then
        SetPlayerRoutingBucket(src, opts.bucket)
    end
    anticheat(src, 10)
    TriggerClientEvent('aa_admin:teleport', src, coords.x + 0.0, coords.y + 0.0, coords.z and (coords.z + 0.0) or nil, coords.w and (coords.w + 0.0) or nil, opts.ground == true)
end

AAAdmin.On('playerDropped', function(src)
    LastPos[src] = nil
    SpectateBucket[src] = nil
end)

-- Liste ----------------------------------------------------------------------------

local function onlineEntry(p)
    local rank, level = AAAdmin.GetRank(p.src)
    return {
        online = true,
        id = p.src,
        identifier = p.identifier,
        name = p.name,
        fivem = p.fivemName,
        job = p.job and p.job.label or '—',
        grade = p.job and p.job.gradeLabel or '',
        jobName = p.job and p.job.name or '',
        group = rank or 'user',
        staff = level > 0,
        duty = AAAdmin.Duty[p.src] == true,
        ping = GetPlayerPing(p.src),
    }
end

AAAdmin.Rpc('players.list', { perm = 'player_list', duty = false, cooldown = 250 }, function(src, data)
    local query = AAAdmin.Str(data.query, 64):lower()
    local results, seen = {}, {}

    for _, p in pairs(AAAdmin.Players) do
        local e = onlineEntry(p)
        if query == '' or tostring(e.id) == query
            or e.name:lower():find(query, 1, true)
            or (e.fivem or ''):lower():find(query, 1, true)
            or e.identifier:lower():find(query, 1, true)
            or e.job:lower():find(query, 1, true) then
            results[#results + 1] = e
        end
        seen[p.identifier] = true
    end
    table.sort(results, function(a, b) return a.id < b.id end)

    if #query >= 2 and AAAdmin.HasPerm(src, 'player_offline') and AAAdmin.DB.TableExists('users') then
        local like = '%' .. query:gsub('[%%_]', '') .. '%'
        local rows = MySQL.query.await([[
            SELECT identifier, firstname, lastname, job, `group` FROM users
            WHERE CONCAT(IFNULL(firstname, ''), ' ', IFNULL(lastname, '')) LIKE ? OR identifier LIKE ?
            ORDER BY lastname, firstname LIMIT 30
        ]], { like, like }) or {}
        for _, row in ipairs(rows) do
            if not seen[row.identifier] then
                local rank, level = AAAdmin.RankOf(nil, row.identifier, row.group)
                results[#results + 1] = {
                    online = false,
                    identifier = row.identifier,
                    name = AAAdmin.RowName(row),
                    job = AAAdmin.JobLabel(row.job),
                    group = rank or 'user',
                    staff = level > 0,
                }
            end
        end
    end

    return { players = results, online = #GetPlayers(), max = GetConvarInt('sv_maxclients', 48) }
end)

-- Fiche ----------------------------------------------------------------------------

local function accountsList(accounts)
    local labels = {}
    for _, a in ipairs(Config.Money.accounts) do labels[a.name] = a.label end
    local list = {}
    for name, money in pairs(accounts) do
        list[#list + 1] = { name = name, label = labels[name] or name, money = tonumber(money) or 0 }
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

function AAAdmin.ParseAccountsJson(raw)
    local accounts = {}
    if type(raw) ~= 'string' or raw == '' then return accounts end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then return accounts end
    if data[1] and type(data[1]) == 'table' then
        for _, acc in ipairs(data) do
            if acc.name then accounts[acc.name] = tonumber(acc.money) or 0 end
        end
    else
        for name, amount in pairs(data) do accounts[name] = tonumber(amount) or 0 end
    end
    return accounts
end

AAAdmin.Rpc('players.info', { perm = 'player_info', target = 'any', duty = false, cooldown = 150 }, function(src, _, ctx)
    local t = ctx.target
    local rank
    if t.online then rank = AAAdmin.GetRank(t.src) else rank = AAAdmin.RankOf(nil, t.identifier, t.group) end
    local info = {
        online = t.online,
        id = t.src,
        identifier = t.identifier,
        name = t.name,
        group = rank or 'user',
        groupLabel = AAAdmin.GroupLabel(rank),
        esxGroup = t.group,
        canTarget = AAAdmin.CanTarget(src, t),
    }

    local row = t.row or AAAdmin.GetUserRow(t.identifier) or {}
    -- déconnecté pendant la lecture en base : fiche hors ligne
    local p = t.online and AAAdmin.Players[t.src] or nil
    if t.online and (not p or p.identifier ~= t.identifier) then
        t = { online = false, identifier = t.identifier, name = t.name, group = t.group }
        info.online = false
        info.id = nil
    end
    info.dateofbirth = row.dateofbirth
    info.sex = row.sex
    info.height = row.height
    info.phone = row.phone_number
    info.firstname = row.firstname
    info.lastname = row.lastname

    if t.online then
        info.fivem = p.fivemName
        info.job = p.job.label
        info.jobName = p.job.name
        info.grade = p.job.grade
        info.gradeLabel = p.job.gradeLabel
        info.duty = AAAdmin.Duty[t.src] == true
        info.ping = GetPlayerPing(t.src)
        info.bucket = GetPlayerRoutingBucket(t.src)
        info.session = os.time() - (p.joinedAt or os.time())

        local ped = GetPlayerPed(t.src)
        if ped and ped ~= 0 then
            local c = GetEntityCoords(ped)
            info.coords = { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) }
            info.health = GetEntityHealth(ped)
            info.maxHealth = GetEntityMaxHealth(ped)
            info.armor = GetPedArmour(ped)
            local veh = GetVehiclePedIsIn(ped, false)
            if veh and veh ~= 0 then
                info.vehicle = { plate = GetVehicleNumberPlateText(veh), model = GetEntityModel(veh) }
            end
        end
        local state = Player(t.src).state
        info.dead = state and (state.dead == true or state.isDead == true) or false
        info.frozen = state and state.aa_frozen == true or false

        local xPlayer = AAAdmin.GetXPlayer(t.src)
        local accounts = {}
        if xPlayer then
            for _, acc in ipairs(xPlayer.getAccounts() or {}) do accounts[acc.name] = acc.money end
        end
        info.accounts = accountsList(accounts)

        if AAAdmin.HasPerm(src, 'player_identifiers') then
            local ids = {}
            for kind, id in pairs(p.ids) do
                if kind ~= 'ip' then ids[#ids + 1] = id end
            end
            table.sort(ids)
            info.identifiers = ids
        end
        if AAAdmin.HasPerm(src, 'player_ip') then
            info.ip = GetPlayerEndpoint(t.src)
        end
    else
        info.job = AAAdmin.JobLabel(row.job)
        info.jobName = row.job
        info.grade = tonumber(row.job_grade) or 0
        info.accounts = accountsList(AAAdmin.ParseAccountsJson(row.accounts))
        info.lastSeen = row.last_seen
    end

    local reg = AAAdmin.GetRegistry(t.identifier)
    if reg then
        info.firstSeen = reg.first_seen
        info.lastSeen = reg.last_seen or info.lastSeen
        info.playtime = reg.playtime + (info.session or 0)
        info.connections = reg.connections
        info.flags = reg.flags
        if not info.identifiers and not t.online and AAAdmin.HasPerm(src, 'player_identifiers') then
            info.identifiers = reg.identifiers
        end
    end
    info.flags = info.flags or {}

    info.warns = MySQL.scalar.await('SELECT COUNT(*) FROM aa_admin_warns WHERE target_identifier = ?', { t.identifier }) or 0
    info.notes = MySQL.scalar.await('SELECT COUNT(*) FROM aa_admin_notes WHERE target_identifier = ?', { t.identifier }) or 0
    local ban = AAAdmin.IsIdentifierBanned(t.identifier)
    if ban then
        info.ban = { id = ban.id, reason = ban.reason, permanent = ban.permanent, expires = ban.expires, staff = ban.staff }
    end
    info.jail = AAAdmin.GetJailInfo and AAAdmin.GetJailInfo(t.identifier) or nil
    return info
end)

-- Téléportations ---------------------------------------------------------------------

AAAdmin.Rpc('player.goto', { perm = 'player_teleport_to', target = 'online' }, function(src, _, ctx)
    local t = ctx.target
    if t.src == src then return false, 'self' end
    local coords = AAAdmin.PedCoords(t.src)
    if not coords then return false, 'not_found' end
    AAAdmin.TeleportPlayer(src, coords, { bucket = GetPlayerRoutingBucket(t.src) })
    AAAdmin.Log(src, 'teleport_to', t.identifier, targetName(t), nil)
    return true
end)

AAAdmin.Rpc('player.bring', { perm = 'player_teleport_here', target = 'online', hostile = true }, function(src, _, ctx)
    local t = ctx.target
    if t.src == src then return false, 'self' end
    local coords = AAAdmin.PedCoords(src)
    if not coords then return false, 'not_found' end
    AAAdmin.TeleportPlayer(t.src, coords, { bucket = GetPlayerRoutingBucket(src) })
    AAAdmin.Log(src, 'teleport_here', t.identifier, targetName(t), nil)
    return true
end)

AAAdmin.Rpc('player.back', { perm = 'player_teleport_here', target = 'online', hostile = true }, function(src, _, ctx)
    local t = ctx.target
    local pos = LastPos[t.src]
    if not pos then return false, 'no_position' end
    AAAdmin.TeleportPlayer(t.src, pos, { bucket = pos.bucket, noSave = true })
    LastPos[t.src] = nil
    AAAdmin.Log(src, 'teleport_back', t.identifier, targetName(t), nil)
    return true
end)

AAAdmin.Rpc('self.teleport', { perm = 'self_teleport' }, function(src, data)
    local kind = data.kind
    if kind == 'back' then
        local pos = LastPos[src]
        if not pos then return false, 'no_position' end
        AAAdmin.TeleportPlayer(src, pos, { bucket = pos.bucket, noSave = true })
        LastPos[src] = nil
        AAAdmin.Log(src, 'self_teleport', nil, nil, { vers = 'position précédente' })
        return true
    end
    local x, y, z = tonumber(data.x), tonumber(data.y), tonumber(data.z)
    if not x or not y or math.abs(x) > 20000 or math.abs(y) > 20000 then return false, 'invalid' end
    if z and math.abs(z) > 3000 then return false, 'invalid' end
    AAAdmin.TeleportPlayer(src, { x = x, y = y, z = z, w = tonumber(data.w) }, { ground = z == nil or data.ground == true })
    local label = AAAdmin.Str(data.label, 64)
    AAAdmin.Log(src, 'self_teleport', nil, nil, {
        vers = label ~= '' and label or (kind == 'waypoint' and 'marqueur' or 'coordonnées'),
        coords = ('%.1f, %.1f, %.1f'):format(x, y, z or 0),
    })
    return true
end)

-- Spectate ----------------------------------------------------------------------------

AAAdmin.Rpc('player.spectate', { perm = 'player_spectate', target = 'online' }, function(src, _, ctx)
    local t = ctx.target
    if t.src == src then return false, 'self' end
    local coords = AAAdmin.PedCoords(t.src)
    if not coords then return false, 'not_found' end
    local myBucket, targetBucket = GetPlayerRoutingBucket(src), GetPlayerRoutingBucket(t.src)
    if myBucket ~= targetBucket then
        if SpectateBucket[src] == nil then SpectateBucket[src] = myBucket end
        SetPlayerRoutingBucket(src, targetBucket)
    end
    anticheat(src, 30)
    AAAdmin.Log(src, 'spectate', t.identifier, targetName(t), nil)
    return { targetId = t.src, targetName = targetName(t), coords = coords }
end)

-- Pas de vérification de droit : ne fait que rendre le bucket mémorisé par le serveur
RegisterNetEvent('aa_admin:spectateStop', function()
    local src = source
    local bucket = SpectateBucket[src]
    SpectateBucket[src] = nil
    if bucket ~= nil then SetPlayerRoutingBucket(src, bucket) end
end)

-- Santé et actions --------------------------------------------------------------------

local function ambulance()
    local res = Config.Ambulance and Config.Ambulance.resource
    if res and GetResourceState(res) == 'started' then return res end
    return nil
end

function AAAdmin.Revive(target)
    local res = ambulance()
    if res then
        local ok = pcall(function() exports[res]:RevivePlayer(target) end)
        if ok then return end
    end
    TriggerClientEvent('aa_admin:action', target, 'revive')
end

function AAAdmin.Heal(target)
    local res = ambulance()
    if res then TriggerClientEvent(res .. ':heal', target, true, true) end
    TriggerClientEvent('aa_admin:action', target, 'heal')
end

AAAdmin.Rpc('player.revive', { perm = 'player_revive', target = 'online' }, function(src, _, ctx)
    AAAdmin.Revive(ctx.target.src)
    AAAdmin.Log(src, 'revive', ctx.target.identifier, targetName(ctx.target), nil)
    return true
end)

AAAdmin.Rpc('player.heal', { perm = 'player_heal', target = 'online' }, function(src, _, ctx)
    AAAdmin.Heal(ctx.target.src)
    AAAdmin.Log(src, 'heal', ctx.target.identifier, targetName(ctx.target), nil)
    return true
end)

AAAdmin.Rpc('player.kill', { perm = 'player_kill', target = 'online', hostile = true }, function(src, _, ctx)
    local res = ambulance()
    if res then
        TriggerClientEvent(res .. ':killPlayer', ctx.target.src)
    else
        TriggerClientEvent('aa_admin:action', ctx.target.src, 'kill')
    end
    AAAdmin.Log(src, 'kill', ctx.target.identifier, targetName(ctx.target), nil)
    return true
end)

AAAdmin.Rpc('player.freeze', { perm = 'player_freeze', target = 'online', hostile = true }, function(src, data, ctx)
    local state = data.state == true
    Player(ctx.target.src).state:set('aa_frozen', state or nil, true)
    TriggerClientEvent('aa_admin:action', ctx.target.src, 'freeze', { state = state })
    AAAdmin.Log(src, state and 'freeze' or 'unfreeze', ctx.target.identifier, targetName(ctx.target), nil)
    return true
end)

AAAdmin.Rpc('player.armor', { perm = 'player_armor', target = 'online' }, function(src, data, ctx)
    local value = AAAdmin.Int(data.value, 0, 100) or 100
    TriggerClientEvent('aa_admin:action', ctx.target.src, 'armor', { value = value })
    AAAdmin.Log(src, 'armor', ctx.target.identifier, targetName(ctx.target), { gilet = value })
    return true
end)

AAAdmin.Rpc('player.feed', { perm = 'player_feed', target = 'online' }, function(src, _, ctx)
    TriggerClientEvent('esx_status:set', ctx.target.src, 'hunger', 1000000)
    TriggerClientEvent('esx_status:set', ctx.target.src, 'thirst', 1000000)
    AAAdmin.Log(src, 'feed', ctx.target.identifier, targetName(ctx.target), nil)
    return true
end)

local TROLLS = { slap = 'gifle', ragdoll = 'ragdoll', fire = 'feu', explode = 'explosion' }

AAAdmin.Rpc('player.troll', { perm = 'player_troll', target = 'online', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    local kind = data.kind
    if not TROLLS[kind] then return false, 'invalid' end
    TriggerClientEvent('aa_admin:action', ctx.target.src, 'troll', { kind = kind })
    AAAdmin.Log(src, 'troll', ctx.target.identifier, targetName(ctx.target), { action = TROLLS[kind] })
    return true
end)

AAAdmin.Rpc('player.unarm', { perm = 'player_unarm', target = 'online', hostile = true }, function(src, _, ctx)
    TriggerClientEvent('ox_inventory:disarm', ctx.target.src, true)
    TriggerClientEvent('aa_admin:action', ctx.target.src, 'unarm')
    AAAdmin.Log(src, 'unarm', ctx.target.identifier, targetName(ctx.target), nil)
    return true
end)

AAAdmin.Rpc('player.clothing', { perm = 'player_clothing', target = 'online' }, function(src, _, ctx)
    if GetResourceState('illenium-appearance') ~= 'started' then return false, 'missing_resource' end
    TriggerClientEvent('illenium-appearance:client:openClothingShopMenu', ctx.target.src, true)
    AAAdmin.Log(src, 'clothing', ctx.target.identifier, targetName(ctx.target), nil)
    return true
end)

AAAdmin.Rpc('player.bucket', { perm = 'player_routing_bucket', target = 'online', hostile = true }, function(src, data, ctx)
    local bucket = AAAdmin.Int(data.bucket, 0, 65535)
    if bucket == nil then return false, 'invalid' end
    SetPlayerRoutingBucket(ctx.target.src, bucket)
    AAAdmin.Log(src, 'routing_bucket', ctx.target.identifier, targetName(ctx.target), { bucket = bucket })
    return true
end)

AAAdmin.Rpc('player.message', { perm = 'player_message', target = 'online', cooldown = 1000 }, function(src, data, ctx)
    local message = AAAdmin.Str(data.message, 500)
    if message == '' then return false, 'empty' end
    TriggerClientEvent('aa_admin:staffMessage', ctx.target.src, AAAdmin.GetPlayerName(src), message)
    AAAdmin.Log(src, 'message', ctx.target.identifier, targetName(ctx.target), { message = message })
    return true
end)

-- Ped ---------------------------------------------------------------------------------

local FREEMODE = { male = 'mp_m_freemode_01', female = 'mp_f_freemode_01' }

AAAdmin.Rpc('player.ped', { perm = 'player_ped_reset', target = 'online', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    local t = ctx.target
    local gender = data.gender
    if FREEMODE[gender] then
        local skin = {}
        local raw = MySQL.scalar.await('SELECT skin FROM users WHERE identifier = ?', { t.identifier })
        if raw and raw ~= '' then
            local ok, decoded = pcall(json.decode, raw)
            if ok and type(decoded) == 'table' then skin = decoded end
        end
        skin.model = FREEMODE[gender]
        skin.sex = gender == 'male' and 0 or 1
                TriggerClientEvent('aa_admin:setPed', t.src, skin.model, skin)
        AAAdmin.Log(src, 'ped', t.identifier, targetName(t), { ped = skin.model })
        return true
    end
    local model = AAAdmin.Str(data.model, 64)
    if not model:match('^[%w_]+$') then return false, 'invalid' end
    TriggerClientEvent('aa_admin:setPed', t.src, model, nil)
    AAAdmin.Log(src, 'ped', t.identifier, targetName(t), { ped = model, temporaire = true })
    return true
end)

-- Capture d'écran ---------------------------------------------------------------------

AAAdmin.Rpc('player.screenshot', { perm = 'player_screenshot', target = 'online', hostile = true, cooldown = 5000 }, function(src, _, ctx)
    if GetResourceState('screenshot-basic') ~= 'started' then return false, 'missing_resource' end
    local t = ctx.target
    local name = targetName(t)
    exports['screenshot-basic']:requestClientScreenshot(t.src, { encoding = 'jpg', quality = 0.55 }, function(err, data)
        -- l'image est envoyée par le client ciblé : on n'accepte qu'une vraie image en base64, sinon un
        -- tricheur pourrait injecter du code dans le menu du staff
        if err or type(data) ~= 'string' or not data:match('^data:image/%a+;base64,[%w+/=]+$') then
            AAAdmin.Notify(src, 'Capture impossible.', 'error')
            return
        end
        TriggerLatentClientEvent('aa_admin:screenshot', src, 250000, name, data)
    end)
    AAAdmin.Log(src, 'screenshot', t.identifier, name, nil)
    return true
end)

-- Argent ------------------------------------------------------------------------------

local validAccounts = {}
for _, a in ipairs(Config.Money.accounts) do validAccounts[a.name] = a.label end

AAAdmin.Rpc('money.change', { perm = { 'money_give', 'money_remove', 'money_set' }, target = 'any', cooldown = 500 }, function(src, data, ctx)
    local t = ctx.target
    local mode = data.mode
    local perm = ({ give = 'money_give', remove = 'money_remove', set = 'money_set' })[mode]
    if not perm then return false, 'invalid' end
    if not AAAdmin.HasPerm(src, perm) then return false, 'no_permission' end
    if mode ~= 'give' and not AAAdmin.CanTarget(src, t) then return false, 'protected' end

    local account = tostring(data.account or '')
    if not validAccounts[account] then return false, 'invalid_account' end
    local amount = AAAdmin.Int(data.amount, mode == 'set' and 0 or 1, Config.Money.maxPerAction)
    if not amount then return false, 'invalid_amount' end

    local newBalance
    if t.online then
        local xPlayer = AAAdmin.GetXPlayer(t.src)
        if not xPlayer then return false, 'offline' end
        if mode == 'give' then
            xPlayer.addAccountMoney(account, amount, 'Administration')
        elseif mode == 'remove' then
            local current = (xPlayer.getAccount(account) or {}).money or 0
            xPlayer.removeAccountMoney(account, math.min(amount, current), 'Administration')
        else
            xPlayer.setAccountMoney(account, amount, 'Administration')
        end
        newBalance = (xPlayer.getAccount(account) or {}).money
        local cur = Config.CurrencySymbol
        local msg = mode == 'give' and ('+%s %s sur ton compte %s.'):format(amount, cur, validAccounts[account])
            or mode == 'remove' and ('-%s %s sur ton compte %s.'):format(amount, cur, validAccounts[account])
            or ('Ton compte %s a été fixé à %s %s.'):format(validAccounts[account], amount, cur)
        AAAdmin.Notify(t.src, msg, mode == 'give' and 'success' or 'warning', 'Administration', nil, {
            { label = 'Compte', value = validAccounts[account] },
            { label = 'Nouveau solde', value = ('%s %s'):format(newBalance or 0, Config.CurrencySymbol) },
            { label = 'Par', value = AAAdmin.GetPlayerName(src) },
        })
    else
        local ok, balance = ZEX.ChangeMoneyByIdentifier(t.identifier, mode == 'give' and 'add' or mode, account, amount, 'Administration')
        if not ok then return false, 'failed' end
        newBalance = balance
    end

    local action = ({ give = 'give_money', remove = 'remove_money', set = 'set_money' })[mode]
    AAAdmin.Log(src, action, t.identifier, targetName(t), {
        compte = validAccounts[account], montant = amount, nouveau_solde = newBalance, hors_ligne = not t.online or nil,
    })
    return { balance = newBalance }
end)

-- Métier ------------------------------------------------------------------------------

AAAdmin.Rpc('jobs.list', { perm = { 'job_set', 'player_info' }, duty = false }, function()
    if not AAAdmin.JobsCache then AAAdmin.RefreshJobs() end
    local list = {}
    for name, job in pairs(AAAdmin.JobsCache or {}) do
        local grades = {}
        for key, g in pairs(job.grades or {}) do
            grades[#grades + 1] = { grade = tonumber(key) or tonumber(g.grade) or 0, label = g.label or tostring(key) }
        end
        table.sort(grades, function(a, b) return a.grade < b.grade end)
        list[#list + 1] = { name = name, label = job.label or name, grades = grades }
    end
    table.sort(list, function(a, b) return a.label:lower() < b.label:lower() end)
    return list
end)

AAAdmin.Rpc('job.set', { perm = 'job_set', target = 'any', hostile = true, cooldown = 500 }, function(src, data, ctx)
    local t = ctx.target
    local job = AAAdmin.Str(data.job, 50)
    local grade = AAAdmin.Int(data.grade, 0, 100)
    if job == '' or grade == nil then return false, 'invalid' end
    local ESX = AAAdmin.GetESX()
    if not ESX or not ESX.DoesJobExist(job, grade) then return false, 'unknown_job' end

    if t.online then
        local xPlayer = AAAdmin.GetXPlayer(t.src)
        if not xPlayer then return false, 'offline' end
        xPlayer.setJob(job, grade)
    else
        if not ZEX.SetJobByIdentifier(t.identifier, job, grade) then return false, 'failed' end
    end
    AAAdmin.Log(src, 'set_job', t.identifier, targetName(t), { metier = AAAdmin.JobLabel(job), grade = grade, hors_ligne = not t.online or nil })
    return true
end)

-- Groupe ------------------------------------------------------------------------------

--- Grade staff du joueur (attaché à sa license, donc à tous ses personnages). « user » = retiré du staff.
AAAdmin.Rpc('group.set', { perm = 'group_set', target = 'any', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    local t = ctx.target
    local group = AAAdmin.Str(data.group, 50)
    if group == 'owner' or not AAAdmin.CanAssignGroup(src, group) then return false, 'no_permission' end
    local license = AAAdmin.LicenseKey(t.online and t.ids or nil, t.identifier)
    if not license then return false, 'not_found' end

    local before
    if t.online then before = AAAdmin.GetRank(t.src) else before = AAAdmin.RankOf(nil, t.identifier, t.group) end
    AAAdmin.SetMember(license, group ~= 'user' and group or nil, targetName(t), AAAdmin.GetPlayerName(src))

    -- Ancien système : un groupe ESX qui porte le nom d'un grade donne ce grade → on le remet à « user »
    if group == 'user' and Config.StaffFromEsxGroup ~= false and t.group and AAAdmin.Groups[t.group] then
        if t.online then
            local xPlayer = AAAdmin.GetXPlayer(t.src)
            if xPlayer then xPlayer.setGroup('user') end
        else
            -- rang d'un joueur absent : /setgroup
        end
    end

    AAAdmin.Log(src, 'set_group', t.identifier, targetName(t), {
        ancien = AAAdmin.GroupLabel(before), nouveau = group == 'user' and 'aucun (retiré du staff)' or AAAdmin.GroupLabel(group),
    })
    return true
end)

-- Identité ----------------------------------------------------------------------------

local function validName(s)
    return s ~= '' and #s <= 16 and not s:find('[%c<>"\\{}%[%]]')
end

AAAdmin.Rpc('player.identity', { perm = 'player_identity', target = 'any', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    if ctx.target.online then return false, 'offline_only' end
    local t = ctx.target
    local first, last = AAAdmin.Str(data.firstname, 16), AAAdmin.Str(data.lastname, 16)
    if not validName(first) or not validName(last) then return false, 'invalid_name' end
    local dob = AAAdmin.Str(data.dateofbirth, 10)
    local sets, params = { 'firstname = ?', 'lastname = ?' }, { first, last }
    if dob ~= '' and AAAdmin.DB.Has('users', 'dateofbirth') then
        if not dob:match('^%d%d[/%-]%d%d[/%-]%d%d%d%d$') and not dob:match('^%d%d%d%d%-%d%d%-%d%d$') then return false, 'invalid_date' end
        sets[#sets + 1] = 'dateofbirth = ?'
        params[#params + 1] = dob
    end
    params[#params + 1] = t.identifier
    MySQL.update.await(('UPDATE zex_characters SET %s WHERE id = (SELECT last_character FROM zex_users WHERE identifier = ?)'):format(table.concat(sets, ', ')), params)

    if t.online then
        local xPlayer = AAAdmin.GetXPlayer(t.src)
        if xPlayer then
            xPlayer.setName(('%s %s'):format(first, last))
            xPlayer.set('firstName', first)
            xPlayer.set('lastName', last)
            if dob ~= '' then xPlayer.set('dateofbirth', dob) end
        end
        local p = AAAdmin.Players[t.src]
        if p then p.name = ('%s %s'):format(first, last) end
    end
    AAAdmin.Log(src, 'identity', t.identifier, ('%s %s'):format(first, last), { ancien_nom = t.name, naissance = dob ~= '' and dob or nil })
    return true
end)

-- Service et outils perso ---------------------------------------------------------------

AAAdmin.Rpc('duty.toggle', { perm = 'duty_toggle', duty = false, cooldown = 1000 }, function(src)
    return { duty = AAAdmin.SetDuty(src, not AAAdmin.Duty[src]) }
end)

local SELF_TOOLS = {
    noclip = 'self_noclip', godmode = 'self_godmode', invisible = 'self_invisible', tags = 'staff_player_tags',
    nightvision = 'self_vision', thermal = 'self_vision', superjump = 'self_powers', fastrun = 'self_powers',
    stamina = 'self_powers', coords = 'self_coords', heal = 'self_heal', revive = 'self_heal',
}

--- Le client demande l'autorisation avant d'activer un outil (et c'est journalisé)
AAAdmin.Rpc('self.tool', { cooldown = 150 }, function(src, data)
    local tool = data.tool
    local perm = SELF_TOOLS[tool]
    if not perm then return false, 'invalid' end
    if not AAAdmin.Can(src, perm) then
        return false, AAAdmin.HasPerm(src, perm) and 'off_duty' or 'no_permission'
    end
    local enabled = data.enabled ~= false
    if enabled and (tool == 'noclip' or tool == 'godmode' or tool == 'invisible') then
        anticheat(src, 3600)
    end
    if tool == 'revive' then
        AAAdmin.Revive(src)
    elseif tool == 'heal' then
        AAAdmin.Heal(src)
    end
    AAAdmin.Log(src, perm, nil, nil, { outil = tool, actif = enabled })
    return true
end)

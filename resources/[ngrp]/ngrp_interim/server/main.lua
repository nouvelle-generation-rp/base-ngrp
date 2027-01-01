-- NGRP Intérim : serveur. Chaque étape est vérifiée ici (lieu et durée) avant la paie.
local Sites = {}
local ready = false
local busy, active, cooldowns = {}, {}, {}

local function fail(msg) return { ok = false, err = msg } end
local function done(msg, ui) return { ok = true, msg = msg, ui = ui } end

local function isAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
end

local function whole(v, min, max, default)
    v = math.floor(tonumber(v) or -1)
    if v < min or v > max then return default end
    return v
end

local function text(v, max, default)
    v = tostring(v or ''):gsub('[%c<>]', ''):sub(1, max)
    if v == '' or utf8.len(v) == nil then return default end
    return v
end

local function near(src, at, range)
    local c = ZEX.GetPlayerCoords(src)
    return c and at and #(vector3(c.x, c.y, c.z) - vector3(at.x, at.y, at.z)) <= range
end

local function template(site) return Config.Templates[site.template] end

local function total(site)
    return template(site).kind == 'carry' and site.trips or #site.points
end

local function complete(site)
    if template(site).kind == 'carry' then return site.pickup ~= nil and site.drop ~= nil end
    return #site.points > 0
end

local function send(target)
    local list = {}
    for id, s in pairs(Sites) do
        if s.enabled and complete(s) then
            list[#list + 1] = { id = id, label = s.label, template = s.template, employer = s.employer,
                points = s.points, pickup = s.pickup, drop = s.drop }
        end
    end
    TriggerClientEvent('ngrp_interim:sites', target or -1, list)
end

local function persist(s)
    MySQL.update.await('UPDATE ngrp_interim SET data = ? WHERE id = ?', { json.encode(s), s.id })
end

-- Expérience et paie -----------------------------------------------------------------------------

local function xpOf(char, id)
    return MySQL.scalar.await('SELECT xp FROM ngrp_interim_xp WHERE character_id = ? AND site_id = ?', { char, id }) or 0
end

local function bonus(xp) return math.min(Config.XP.maxBonus, math.floor(xp * Config.XP.perXp)) end

local function wait(char, id)
    return math.max(0, (cooldowns[char .. ':' .. id] or 0) - os.time())
end

local function siteOf(data)
    return Sites[math.tointeger(tonumber(data.site) or 0) or 0]
end

local actions = {}

function actions.open(src, p, data)
    local s = siteOf(data)
    if not s or not s.enabled or not complete(s) then return fail('Ce chantier est fermé.') end
    if not near(src, s.employer, Config.AccessDistance + 3.0) then return fail('Allez voir le responsable sur place.') end
    local char, t = tostring(p.characterId), template(s)
    local xp, m = xpOf(char, s.id), active[src]
    return done(nil, { type = 'job', id = s.id, label = s.label, description = t.description, pay = s.pay, bonus = bonus(xp),
        xp = xp, maxXp = Config.XP.max, total = total(s), wait = wait(char, s.id),
        running = m and m.site == s.id and m.done or nil, elsewhere = m ~= nil and m.site ~= s.id })
end

function actions.start(src, p, data)
    local s = siteOf(data)
    if not s or not s.enabled or not complete(s) then return fail('Ce chantier est fermé.') end
    if not near(src, s.employer, Config.AccessDistance + 3.0) then return fail('Allez voir le responsable sur place.') end
    local char = tostring(p.characterId)
    if active[src] and active[src].char == char then return fail('Vous avez déjà un boulot en cours.') end
    local left = wait(char, s.id)
    if left > 0 then return fail(('Revenez dans %d min.'):format(math.ceil(left / 60))) end
    active[src] = { site = s.id, char = char, done = 0, total = total(s), last = os.time(), loaded = false }
    local r = done('Au travail ! Suivez le GPS.')
    r.mission = { site = s.id, total = active[src].total }
    return r
end

-- Une action finie sur place : retrait, dépôt ou point de tournée.
function actions.step(src, p)
    local m = active[src]
    local s = m and Sites[m.site]
    if not s or m.char ~= tostring(p.characterId) then
        active[src] = nil
        return { ok = false, err = 'Ce boulot n’existe plus.', stop = true }
    end
    local t, carry = template(s), template(s).kind == 'carry'
    local at = carry and (m.loaded and s.drop or s.pickup) or s.points[m.done + 1]
    if not at then
        active[src] = nil
        return { ok = false, err = 'Ce chantier a changé, recommencez.', stop = true }
    end
    if not near(src, at, Config.PointRadius + 4.0) then return fail('Vous n’êtes pas au bon endroit.') end
    local minimum = (carry and m.loaded) and 1 or math.floor(t.time * 0.8)
    if os.time() - m.last < minimum then return fail('Trop rapide.') end
    m.last = os.time()

    if carry and not m.loaded then
        m.loaded = true
        local r = done()
        r.step, r.loaded = m.done, true
        return r
    end
    m.loaded = false
    m.done = m.done + 1
    if m.done < m.total then
        local r = done()
        r.step, r.loaded = m.done, false
        return r
    end

    active[src] = nil
    local xp = xpOf(m.char, s.id)
    local pay = s.pay + bonus(xp)
    cooldowns[m.char .. ':' .. s.id] = os.time() + Config.Cooldown
    MySQL.query.await('INSERT INTO ngrp_interim_xp (character_id, site_id, xp, missions) VALUES (?, ?, ?, 1) ON DUPLICATE KEY UPDATE xp = LEAST(?, xp + ?), missions = missions + 1',
        { m.char, s.id, math.min(Config.XP.perMission, Config.XP.max), Config.XP.max, Config.XP.perMission })
    p.addAccountMoney(Config.PayAccount, pay, 'Intérim : ' .. s.label)
    local r = done(('Boulot terminé : %d € de paie.'):format(pay))
    r.finished = true
    return r
end

function actions.abandon(src)
    if not active[src] then return fail('Aucun boulot en cours.') end
    active[src] = nil
    local r = done('Boulot abandonné : pas de paie.')
    r.stop = true
    return r
end

-- Staff -------------------------------------------------------------------------------------------

local function adminUi(selected)
    local sites, templates = {}, {}
    for _, s in pairs(Sites) do
        sites[#sites + 1] = { id = s.id, label = s.label, kind = template(s).kind, pay = s.pay, trips = s.trips, enabled = s.enabled,
            points = #s.points, pickup = s.pickup ~= nil, drop = s.drop ~= nil, ready = complete(s) }
    end
    table.sort(sites, function(a, b) return a.id < b.id end)
    for _, name in ipairs(Config.TemplateOrder) do
        templates[#templates + 1] = { name = name, label = Config.Templates[name].label }
    end
    return { type = 'admin', selected = selected, sites = sites, templates = templates, maxPoints = Config.MaxPoints }
end

function actions.admin(src, _, data)
    if not isAdmin(src) then return fail('Réservé au staff.') end
    local op = data.op
    if op == 'list' then return done(nil, adminUi()) end
    local c = ZEX.GetPlayerCoords(src)
    local here = c and { x = c.x, y = c.y, z = c.z }

    if op == 'create' then
        local t = Config.Templates[data.template]
        if not t or not here then return fail('Action impossible.') end
        here.h = tonumber(data.h) or 0.0
        local s = { template = data.template, label = t.label, pay = t.pay, trips = t.trips or 0, enabled = true, employer = here, points = {} }
        s.id = MySQL.insert.await('INSERT INTO ngrp_interim (data) VALUES (?)', { '{}' })
        persist(s)
        Sites[s.id] = s
        send()
        return done('Employeur placé ici. Placez maintenant les lieux de travail.', adminUi(s.id))
    end

    local s = siteOf({ site = data.id })
    if not s then return fail('Chantier introuvable.') end
    if op == 'delete' then
        MySQL.update.await('DELETE FROM ngrp_interim WHERE id = ?', { s.id })
        MySQL.update.await('DELETE FROM ngrp_interim_xp WHERE site_id = ?', { s.id })
        Sites[s.id] = nil
        send()
        return done('Chantier supprimé.', adminUi())
    end

    -- Les champs modifiés accompagnent chaque action : rien n'est perdu.
    s.label = text(data.label, 48, s.label)
    s.pay = whole(data.pay, 1, 100000, s.pay)
    if template(s).kind == 'carry' then s.trips = whole(data.trips, 1, 30, s.trips) end
    s.enabled = data.enabled == true

    local msg = 'Enregistré.'
    if op == 'employer' or op == 'pickup' or op == 'drop' or op == 'point' then
        if not here then return fail('Position introuvable.') end
        if op == 'employer' then
            here.h = tonumber(data.h) or 0.0
            s.employer, msg = here, 'Employeur déplacé ici.'
        elseif op == 'point' then
            if #s.points >= Config.MaxPoints then return fail('Nombre maximum de points atteint.') end
            s.points[#s.points + 1], msg = here, ('Point %d ajouté ici.'):format(#s.points + 1)
        else
            s[op], msg = here, op == 'pickup' and 'Retrait placé ici.' or 'Dépôt placé ici.'
        end
    elseif op == 'undo' then
        table.remove(s.points)
        msg = 'Dernier point retiré.'
    elseif op == 'clear' then
        s.points, msg = {}, 'Points effacés.'
    elseif op ~= 'save' then
        return fail('Action inconnue.')
    end
    persist(s)
    send()
    return done(msg, adminUi(s.id))
end

ZEX.RegisterServerCallback('ngrp_interim:api', function(src, action, data)
    if not ready then return fail('L’agence d’intérim démarre encore.') end
    local p, run = ZEX.GetPlayer(src), actions[action]
    if not p or not run or type(data) ~= 'table' then return fail('Action impossible.') end
    if busy[src] then return fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, p, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_interim] %s : %s^7'):format(action, tostring(result)))
        return fail('Erreur de l’intérim (voir la console).')
    end
    return result
end)

RegisterNetEvent('ngrp_interim:ready', function()
    local src = source
    if ready then send(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    busy[src], active[src] = nil, nil
end)

MySQL.ready(function()
    MySQL.query.await('CREATE TABLE IF NOT EXISTS ngrp_interim (id INT AUTO_INCREMENT PRIMARY KEY, data LONGTEXT NOT NULL)')
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_interim_xp (
        character_id VARCHAR(64) NOT NULL, site_id INT NOT NULL, xp INT NOT NULL DEFAULT 0, missions INT NOT NULL DEFAULT 0,
        PRIMARY KEY (character_id, site_id))]])
    for _, row in ipairs(MySQL.query.await('SELECT id, data FROM ngrp_interim') or {}) do
        local ok, s = pcall(json.decode, row.data)
        if ok and type(s) == 'table' and Config.Templates[s.template] then
            s.id, s.points = row.id, s.points or {}
            Sites[s.id] = s
        end
    end
    ready = true
    send()
end)

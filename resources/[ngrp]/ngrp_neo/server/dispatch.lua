-- Appels : numéros d'urgence, alertes du jeu (envoyées par slade-dispatch) et demandes de renfort.
-- Tout vient d'un joueur : les textes sont nettoyés, et c'est ici qu'on décide quel service reçoit quoi.
local calls, nextId = {}, 0
local lastReport, lastCall, lastBackup = {}, {}, {}

local function short(value, max)
    if type(value) ~= 'string' and type(value) ~= 'number' then return nil end
    value = Neo.Text(value, max):gsub('%c', ' ')
    -- Une lettre accentuée coupée en deux ne doit pas perdre tout le texte.
    while value ~= '' and not utf8.len(value) do value = value:sub(1, -2) end
    if value == '' then return nil end
    return value
end

local function position(c)
    local kind = type(c)
    if kind ~= 'table' and kind ~= 'vector3' and kind ~= 'vector4' then return nil end
    local x, y, z = tonumber(c.x), tonumber(c.y), tonumber(c.z)
    if not x or not y or x ~= x or y ~= y or math.abs(x) > 50000 or math.abs(y) > 50000 then return nil end
    return { x = x + 0.0, y = y + 0.0, z = (z or 0) + 0.0 }
end

-- « Metallic Dark Blue » → « bleu »
local COLOURS = { black = 'noir', white = 'blanc', silver = 'argent', grey = 'gris', gray = 'gris', steel = 'acier', graphite = 'gris', aluminium = 'aluminium',
    chrome = 'chrome', red = 'rouge', blue = 'bleu', green = 'vert', lime = 'vert clair', yellow = 'jaune', orange = 'orange', purple = 'violet', pink = 'rose',
    brown = 'marron', beige = 'beige', cream = 'crème', ivory = 'ivoire', sand = 'sable', gold = 'doré', bronze = 'bronze', champagne = 'champagne' }
local function colour(value)
    local text = short(value, 40)
    if not text then return nil end
    local found
    for word in text:lower():gmatch('%a+') do found = COLOURS[word] or found end
    return found or text
end

local function clean()
    local limit = os.time() - Config.Dispatch.minutes * 60
    for i = #calls, 1, -1 do
        if calls[i].at < limit then table.remove(calls, i) end
    end
    while #calls > Config.Dispatch.keep do table.remove(calls, 1) end
end

local function find(p, id)
    id = Neo.Id(id)
    for i, call in ipairs(calls) do
        if call.id == id and call.to[p.job.name] then return call, i end
    end
end

-- Ce que voit un agent.
local function view(c, characterId)
    local units, mine = {}, false
    for id, unit in pairs(c.units) do
        units[#units + 1] = { name = unit.name, short = unit.short, color = unit.color, there = unit.there }
        if id == characterId then mine = unit.there and 'there' or 'going' end
    end
    table.sort(units, function(a, b) return a.name < b.name end)
    return {
        id = c.id, title = c.title, number = c.number, urgent = c.urgent, info = c.info, street = c.street, name = c.name, phone = c.phone,
        vehicle = c.vehicle, plate = c.plate, color = c.color, weapon = c.weapon, count = c.count, age = os.time() - c.at, pos = c.pos,
        units = units, mine = mine,
    }
end

-- d : title, number, to (liste de métiers), urgent, pos, et les détails. except : le joueur qui n'a pas besoin de la carte.
local function add(d, except)
    nextId = nextId + 1
    local to = {}
    for _, job in ipairs(d.to) do to[job] = true end
    d.id, d.to, d.at, d.last, d.count, d.units = nextId, to, os.time(), os.time(), 1, {}
    calls[#calls + 1] = d
    clean()
    local card = view(d)
    for job in pairs(to) do
        local _, list = ZEX.GetOnDuty(job)
        for _, src in ipairs(list or {}) do
            if src ~= except then TriggerClientEvent('ngrp_neo:alert', src, card) end
        end
    end
    return d
end

-- Un autre script du serveur ouvre un appel : exports.ngrp_neo:addCall({ title, to = { métiers }, number, urgent, info, street, pos }).
exports('addCall', function(d)
    if type(d) ~= 'table' or type(d.to) ~= 'table' then return false end
    local title = short(d.title, 80)
    if not title then return false end
    add({
        kind = short(d.kind, 40) or 'script', to = d.to, number = short(d.number, 6), title = title, urgent = d.urgent == true,
        info = short(d.info, 300), street = short(d.street, 80), pos = position(d.pos),
    })
    return true
end)

-- Dix coups de feu au même endroit ne font qu'un appel.
local function same(kind, at)
    for _, call in ipairs(calls) do
        if call.kind == kind and call.pos and at and os.time() - call.last < 30
            and (call.pos.x - at.x) ^ 2 + (call.pos.y - at.y) ^ 2 < 60 ^ 2 then return call end
    end
end

local function phoneOf(p)
    local ok, number = pcall(function()
        return MySQL.scalar.await('SELECT number FROM ngrp_phone_numbers WHERE character_id = ?', { p.characterId })
    end)
    return ok and short(number, 20) or nil
end

-- Une alerte inconnue de la configuration : on se fie aux métiers indiqués, à défaut les forces de l'ordre.
local function guess(jobs)
    local medical, police = false, false
    for _, name in pairs(type(jobs) == 'table' and jobs or { jobs }) do
        if name == 'ems' or name == 'ambulance' then medical = true end
        if name == 'leo' or name == 'police' or name == 'gendarmerie' or name == 'pm' then police = true end
    end
    if medical and police then return Config.Numbers['112'].to, '112' end
    if medical then return { 'ambulance', 'pompier' }, '15' end
    return Config.Numbers['17'].to, '17'
end

local function report(data)
    local src = source
    if type(data) ~= 'table' then return end
    local p = ZEX.GetPlayer(src)
    if not p then return end
    local now = GetGameTimer()
    if lastReport[src] and now - lastReport[src] < 1000 then return end
    lastReport[src] = now

    local kind, at = short(data.codeName, 40) or 'alerte', position(data.coords)
    local known = Config.Alerts[kind]
    if known and known.agent and not Neo.IsAgent(p) then return end
    if not (known and known.phone) then
        local twin = same(kind, at)
        if twin then
            twin.last, twin.count = os.time(), twin.count + 1
            return
        end
    end
    local to, number
    if known then to, number = known.to, known.number else to, number = guess(data.jobs) end
    local call = add({
        kind = kind, to = to, number = number, pos = at,
        title = known and known.title or short(data.message, 80) or 'Alerte',
        urgent = known and known.urgent == true or not known and tonumber(data.priority) == 1,
        info = short(data.information, 300), street = short(data.street, 80), name = short(data.name, 80), phone = short(data.number, 20),
        vehicle = short(data.vehicle, 60), plate = short(data.plate, 8), color = colour(data.color), weapon = short(data.weapon, 40),
    }, known and known.agent and src or nil)
    if known and known.phone and not call.phone then call.phone = phoneOf(p) end
end
RegisterNetEvent('ngrp_neo:report', report)
RegisterNetEvent('slade-dispatch:server:notify', report)   -- ce qui arrive encore par l'ancien chemin

-- /17, /15, /18, /112, /114 et le téléphone. La position vient du serveur, pas du joueur.
Neo.Api('emergency', false, function(p, data)
    local number = tostring(data.number or '')
    local service = Config.Numbers[number]
    if not service then return { success = false, message = 'Numéro inconnu.' } end
    local text = short(data.text, 300)
    if not text or #text < 3 then return { success = false, message = ('Expliquez la situation : /%s votre message'):format(number) } end
    local now = GetGameTimer()
    local wait = Config.Dispatch.call_cooldown * 1000
    if lastCall[p.source] and now - lastCall[p.source] < wait then return { success = false, message = 'Patientez avant de rappeler.' } end
    lastCall[p.source] = now
    add({
        kind = 'appel', to = service.to, number = number, title = 'Appel au ' .. number, info = text, street = short(data.street, 80),
        name = Neo.Name(p), phone = phoneOf(p), pos = position(ZEX.GetPlayerCoords(p.source)),
    })
    return { success = true, message = ('%s : votre appel est transmis.'):format(service.label) }
end)

-- La tablette -------------------------------------------------------------------------------

Neo.Api('getDispatch', true, function(p)
    clean()
    local list = {}
    for i = #calls, 1, -1 do
        if calls[i].to[p.job.name] then list[#list + 1] = view(calls[i], p.characterId) end
    end
    local staff = {}
    for name, job in pairs(Config.AllowedJobs) do
        staff[job.order] = { short = job.short, color = job.color, count = (ZEX.GetOnDuty(name)) or 0 }
    end
    return { calls = list, staff = staff }
end)

-- step : 'going' (en route), 'there' (sur les lieux) ou 'leave' (désengagé).
Neo.Api('dispatchRespond', true, function(p, data)
    local call = find(p, data.id)
    if not call then return { success = false, message = 'Cet appel est clos.' } end
    if data.step == 'leave' then
        call.units[p.characterId] = nil
        return { success = true, message = 'Vous êtes de nouveau disponible.' }
    end
    local job = Config.AllowedJobs[p.job.name]
    if data.step == 'there' then
        local unit = call.units[p.characterId]
        if not unit then return { success = false, message = 'Prenez d\'abord l\'appel.' } end
        unit.there = true
        return { success = true, message = 'Arrivée sur les lieux signalée.' }
    end
    -- Une unité n'est engagée que sur un appel à la fois.
    for _, other in ipairs(calls) do other.units[p.characterId] = nil end
    call.units[p.characterId] = { name = Neo.Name(p), short = job.short, color = job.color, src = p.source, there = false }
    return { success = true, message = 'Vous êtes en route. Itinéraire tracé.', pos = call.pos }
end)

Neo.Api('dispatchClose', true, function(p, data)
    local call, index = find(p, data.id)
    if not call then return { success = false, message = 'Cet appel est déjà clos.' } end
    table.remove(calls, index)
    for id, unit in pairs(call.units) do
        if id ~= p.characterId then ZEX.Notify(unit.src, ('Intervention terminée : %s'):format(call.title), 'info') end
    end
    return { success = true, message = 'Intervention terminée.' }
end)

Neo.Api('backup', true, function(p, data)
    local now = GetGameTimer()
    if lastBackup[p.source] and now - lastBackup[p.source] < 15000 then return { success = false, message = 'Renfort déjà demandé.' } end
    lastBackup[p.source] = now
    local job = Config.AllowedJobs[p.job.name]
    add({
        kind = 'renfort', to = Config.Backup[p.job.name] or { p.job.name }, number = job.short, title = 'Demande de renfort', urgent = true,
        name = ('%s, %s'):format(Neo.Name(p), job.label), street = short(data.street, 80), pos = position(ZEX.GetPlayerCoords(p.source)),
    }, p.source)
    return { success = true, message = 'Demande de renfort envoyée.' }
end)

local function release(src)
    for _, call in ipairs(calls) do
        for id, unit in pairs(call.units) do
            if unit.src == src then call.units[id] = nil end
        end
    end
end

Neo.Api('setDuty', 'agent', function(p, data)
    local on = data.on == true
    p.setDuty(on)
    if not on then release(p.source) end
    return { success = true, message = on and 'Prise de service enregistrée.' or 'Fin de service enregistrée.' }
end)

AddEventHandler('playerDropped', function()
    local src = source
    lastReport[src], lastCall[src], lastBackup[src] = nil, nil, nil
    release(src)
end)

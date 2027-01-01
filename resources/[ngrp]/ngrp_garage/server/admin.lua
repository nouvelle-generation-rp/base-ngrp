-- NGRP Garage : gestion par le staff (écran /garage_admin, ou les commandes). Tout se crée là où vous vous tenez.
local function say(src, text, kind) ZEX.Notify(src, text, kind or 'info') end

local Admin = {}   -- chaque fonction rend : réussi, message

function Admin.create(src, kind, name)
    kind = tostring(kind or ''):lower():sub(1, 32)
    name = tostring(name or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 60)
    if kind == '' or name == '' then return false, 'Il faut un type et un nom.' end
    local kindName = (kind == 'public' and 'public') or (kind == 'fourriere' and 'impound') or 'job'
    local job = kindName == 'job' and kind or nil
    local c = ZEX.GetPlayerCoords(src)
    local id = MySQL.insert.await('INSERT INTO ngrp_garages (name, type, job, x, y, z, spawns) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { name, kindName, job, c.x, c.y, c.z, '[]' })
    Garages[id] = { id = id, name = name, type = kindName, job = job, x = c.x, y = c.y, z = c.z, spawns = {} }
    return true, ('Garage %d créé. Ajoutez-lui une place de sortie.'):format(id)
end

function Admin.spawn(src, g)
    if #g.spawns >= Config.MaxSpawns then return false, 'Nombre maximal de places atteint.' end
    local c = ZEX.GetPlayerCoords(src)
    g.spawns[#g.spawns + 1] = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(GetPlayerPed(src)) }
    MySQL.update.await('UPDATE ngrp_garages SET spawns = ? WHERE id = ?', { json.encode(g.spawns), g.id })
    SendGarages()
    return true, ('Place %d ajoutée au garage %d.'):format(#g.spawns, g.id)
end

function Admin.delete(_, g)
    MySQL.update.await('DELETE FROM ngrp_garages WHERE id = ?', { g.id })
    MySQL.update.await('DELETE FROM ngrp_garage_catalog WHERE garage_id = ?', { g.id })
    Garages[g.id] = nil
    SendGarages()
    return true, 'Garage supprimé. Les véhicules des joueurs ne sont pas touchés.'
end

function Admin.addVehicle(_, g, model, grade, label)
    model = tostring(model or ''):lower()
    if g.type ~= 'job' or model == '' or #model > 64 or model:find('[^%w_]') then return false, 'Modèle ou garage invalide.' end
    label = tostring(label or '')
    if label == '' then label = model end
    MySQL.insert.await('INSERT INTO ngrp_garage_catalog (garage_id, model, label, min_grade) VALUES (?, ?, ?, ?)',
        { g.id, model, label:sub(1, 64), math.max(0, math.floor(tonumber(grade) or 0)) })
    return true, ('%s ajouté au garage %d.'):format(label, g.id)
end

function Admin.removeVehicle(_, g, model)
    local n = MySQL.update.await('DELETE FROM ngrp_garage_catalog WHERE garage_id = ? AND model = ?', { g.id, tostring(model or ''):lower() })
    if (n or 0) == 0 then return false, 'Ce modèle n’est pas dans ce garage.' end
    return true, 'Modèle retiré.'
end

local function listing()
    local out = {}
    for id, g in pairs(Garages) do
        local vehicles = {}
        if g.type == 'job' then
            for _, c in ipairs(MySQL.query.await('SELECT model, label, min_grade FROM ngrp_garage_catalog WHERE garage_id = ? ORDER BY label', { id }) or {}) do
                vehicles[#vehicles + 1] = { model = c.model, label = c.label, grade = c.min_grade }
            end
        end
        out[#out + 1] = { id = id, name = g.name, type = g.type, job = g.job, spawns = #g.spawns, vehicles = vehicles }
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- L'écran de gestion (le verrou d'une action à la fois est celui de main.lua).
GarageActions.admin = function(src, _, data)
    if not IsGarageAdmin(src) then return { ok = false, err = 'Réservé au staff.' } end
    local ok, message = true, nil
    if data.op == 'create' then
        ok, message = Admin.create(src, data.kind, data.name)
    elseif data.op ~= 'list' then
        local g, run = Garages[tonumber(data.id)], Admin[data.op]
        if not g or not run then return { ok = false, err = 'Garage introuvable.' } end
        ok, message = run(src, g, data.model, data.grade, data.label)
    end
    return { ok = ok, msg = ok and message or nil, err = not ok and message or nil, ui = { type = 'openAdmin', garages = listing() } }
end

-- Les mêmes actions en commandes.
local function command(name, run)
    RegisterCommand(name, function(src, args)
        if src == 0 then return print('[ngrp_garage] Commande à taper en jeu.') end
        if not IsGarageAdmin(src) then return say(src, 'Réservé au staff.', 'error') end
        local ok, message = run(src, args)
        if message then say(src, message, ok and 'success' or 'error') end
    end, false)
end

local function withGarage(src, args, run)
    local g = Garages[tonumber(args[1])]
    if not g then return false, 'Garage introuvable : voir /garage_liste.' end
    return run(src, g)
end

command('garage_creer', function(src, args) return Admin.create(src, args[1], table.concat(args, ' ', 2)) end)
command('garage_sortie', function(src, args) return withGarage(src, args, Admin.spawn) end)
command('garage_supprimer', function(src, args) return withGarage(src, args, Admin.delete) end)
command('garage_vehicule', function(src, args)
    return withGarage(src, args, function(s, g) return Admin.addVehicle(s, g, args[2], args[3], table.concat(args, ' ', 4)) end)
end)
command('garage_retirer', function(src, args)
    return withGarage(src, args, function(s, g) return Admin.removeVehicle(s, g, args[2]) end)
end)
command('garage_liste', function()
    local lines = {}
    for _, g in ipairs(listing()) do
        lines[#lines + 1] = ('%d. %s (%s, %d place(s))'):format(g.id, g.name, g.job or (g.type == 'impound' and 'fourrière' or 'public'), g.spawns)
    end
    return true, #lines > 0 and table.concat(lines, ' | ') or 'Aucun garage.'
end)

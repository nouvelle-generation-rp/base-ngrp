-- Handling des véhicules, réglé depuis le panel et appliqué à tout le serveur.
-- Valeurs en pourcentage du réglage d'origine (100 = inchangé) : voir shared/handling_fields.lua.

local settings = {} -- [modèle] = { [réglage] = % } (seulement les valeurs différentes de 100)

local function publish()
    GlobalState.aaHandling = settings
end

--- Ligne SQL → réglages. `data` = tous les réglages ; sinon les 4 colonnes de la première version.
local function readRow(row)
    local values
    if row.data and row.data ~= '' then
        local ok, decoded = pcall(json.decode, row.data)
        if ok and type(decoded) == 'table' then values = decoded end
    end
    values = values or { power = row.power, topSpeed = row.topspeed, brake = row.brake, grip = row.grip }

    local out = {}
    for _, field in ipairs(HandlingFields.List) do
        local n = tonumber(values[field.id])
        if n then
            n = math.floor(math.max(field.min, math.min(field.max, n)))
            if n ~= 100 then out[field.id] = n end
        end
    end
    return out
end

function AAAdmin.LoadHandling()
    local rows = MySQL.query.await('SELECT model, power, topspeed, brake, grip, data FROM aa_admin_handling') or {}
    settings = {}
    for _, row in ipairs(rows) do
        local values = readRow(row)
        if next(values) then settings[row.model] = values end
    end
    publish()
end

local function readModel(value)
    local model = AAAdmin.Str(value, 64):lower()
    if not model:match('^[%w_%-]+$') then return nil end
    return model
end

AAAdmin.Rpc('handling.list', { perm = 'vehicle_handling', duty = false, cooldown = 100 }, function()
    local list = {}
    for model, values in pairs(settings) do
        list[#list + 1] = { model = model, values = values }
    end
    table.sort(list, function(a, b) return a.model < b.model end)
    return list
end)

AAAdmin.Rpc('handling.set', { perm = 'vehicle_handling', cooldown = 500 }, function(src, data)
    local model = readModel(data.model)
    if not model then return false, 'invalid_model' end
    if type(data.values) ~= 'table' then return false, 'invalid' end

    local values, details = {}, { modele = model }
    for _, field in ipairs(HandlingFields.List) do
        local raw = data.values[field.id]
        if raw ~= nil then
            local n = AAAdmin.Int(raw, field.min, field.max)
            if not n then return false, 'invalid' end
            if n ~= 100 then
                values[field.id] = n
                details[field.label] = n .. ' %'
            end
        end
    end

    -- Tout à 100 % : plus rien à modifier, on retire le réglage
    if next(values) then
        MySQL.insert.await([[
            INSERT INTO aa_admin_handling (model, power, topspeed, brake, grip, data, updated_by) VALUES (?, ?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE power = VALUES(power), topspeed = VALUES(topspeed), brake = VALUES(brake),
                grip = VALUES(grip), data = VALUES(data), updated_by = VALUES(updated_by)
        ]], {
            model, values.power or 100, values.topSpeed or 100, values.brake or 100, values.grip or 100,
            json.encode(values), AAAdmin.GetPlayerName(src),
        })
        settings[model] = values
    else
        MySQL.update.await('DELETE FROM aa_admin_handling WHERE model = ?', { model })
        settings[model] = nil
    end

    publish()
    AAAdmin.Log(src, 'handling_set', nil, nil, details)
    return true
end)

AAAdmin.Rpc('handling.remove', { perm = 'vehicle_handling', cooldown = 500 }, function(src, data)
    local model = readModel(data.model)
    if not model then return false, 'invalid_model' end
    if not settings[model] then return false, 'not_found' end
    MySQL.update.await('DELETE FROM aa_admin_handling WHERE model = ?', { model })
    settings[model] = nil
    publish()
    AAAdmin.Log(src, 'handling_remove', nil, nil, { modele = model })
    return true
end)

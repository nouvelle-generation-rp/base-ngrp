-- Citoyens, casier, véhicules, assurance, discussion.

local function search(query)
    query = Neo.Text(query, 60)
    if #query < Config.Citizens.minimum_search_length then return {} end
    local like = '%' .. query:gsub('[%%_\\]', '\\%0') .. '%'
    return MySQL.query.await([[
        SELECT CAST(c.id AS CHAR) AS identifier, c.firstname, c.lastname, c.dateofbirth, c.sex,
               IF(w.character_id IS NULL, 0, 1) AS wanted, w.reason AS wanted_reason
        FROM zex_characters c LEFT JOIN neo_wanted w ON w.character_id = c.id
        WHERE c.firstname LIKE ? OR c.lastname LIKE ? OR CONCAT(c.firstname, ' ', c.lastname) LIKE ?
        ORDER BY c.lastname, c.firstname LIMIT 30
    ]], { like, like, like }) or {}
end
Neo.Search = search

function Neo.Citizen(id)
    if not id then return nil end
    return MySQL.single.await([[
        SELECT CAST(c.id AS CHAR) AS identifier, c.firstname, c.lastname, c.dateofbirth, c.sex,
               IF(w.character_id IS NULL, 0, 1) AS wanted, w.reason AS wanted_reason
        FROM zex_characters c LEFT JOIN neo_wanted w ON w.character_id = c.id
        WHERE c.id = ?
    ]], { id })
end

Neo.Api('searchCitizen', 'people', function(p, data)
    local list = search(data.query)
    if not Neo.Can(p, 'wanted') then
        for _, c in ipairs(list) do c.wanted, c.wanted_reason = 0, nil end
    end
    return list
end)

Neo.Api('getCitizen', 'people', function(p, data)
    local id = Neo.Id(data.identifier)
    local citizen = Neo.Citizen(id)
    if not citizen then return false end
    if not Neo.Can(p, 'wanted') then citizen.wanted, citizen.wanted_reason = 0, nil end
    local casier = Neo.Can(p, 'record') and MySQL.query.await([[
        SELECT id, reason, agent_name, UNIX_TIMESTAMP(created_at) AS created_at, 'neo' AS source
        FROM neo_casier WHERE character_id = ? AND deleted = 0 ORDER BY id DESC LIMIT 50
    ]], { id }) or {}
    return { citizen = citizen, profile = {}, casier = casier, permisInfo = Neo.Can(p, 'permis') and Neo.PermisFile(id) or nil }
end)

Neo.Api('setCitizenWanted', 'wanted', function(p, data)
    local id = Neo.Id(data.identifier)
    if not Neo.Citizen(id) then return { success = false, message = 'Citoyen invalide.' } end
    if data.wanted == true then
        local reason = Neo.Text(data.reason, 300)
        MySQL.query.await('REPLACE INTO neo_wanted (character_id, reason, by_name) VALUES (?, ?, ?)',
            { id, reason ~= '' and reason or 'Recherche en cours', Neo.Name(p) })
    else
        MySQL.query.await('DELETE FROM neo_wanted WHERE character_id = ?', { id })
    end
    return { success = true }
end)

Neo.Api('addCitizenCasier', 'record', function(p, data)
    local id = Neo.Id(data.identifier)
    local reason = Neo.Text(data.reason, 1000)
    if not Neo.Citizen(id) then return { success = false, message = 'Citoyen invalide.' } end
    if reason == '' then return { success = false, message = 'Motif obligatoire.' } end
    MySQL.insert.await('INSERT INTO neo_casier (character_id, agent_id, agent_name, reason) VALUES (?, ?, ?, ?)',
        { id, p.characterId, Neo.Name(p), reason })
    return { success = true, message = 'Infraction ajoutée au casier.' }
end)

Neo.Api('deleteCitizenCasier', 'record', function(_, data)
    local id = Neo.Id(data.id)
    if not id then return { success = false, message = 'Infraction invalide.' } end
    MySQL.update.await('UPDATE neo_casier SET deleted = 1 WHERE id = ?', { id })
    return { success = true, message = 'Infraction retirée du casier.' }
end)

-- Véhicules ---------------------------------------------------------------------------------

local function cleanPlate(plate)
    return Neo.Text(plate, 8):upper()
end

local function vehicle(plate)
    return MySQL.single.await([[
        SELECT v.plate, v.model, v.character_id, c.firstname, c.lastname, c.dateofbirth,
               DATE_FORMAT(n.assurance, '%d/%m/%Y %H:%i') AS assurance, IF(n.assurance > NOW(), 1, 0) AS insured,
               IFNULL(n.stolen, 'Non') AS stolen
        FROM zex_vehicles v
        LEFT JOIN zex_characters c ON c.id = v.character_id
        LEFT JOIN neo_vehicles n ON n.plate = v.plate
        WHERE v.plate = ?
    ]], { plate })
end

Neo.Api('searchVehicle', 'vehicles', function(_, data)
    local plate = cleanPlate(data.plate)
    if plate == '' then return { success = false, message = 'Plaque invalide.' } end
    local v = vehicle(plate)
    if not v then
        return { success = true, plate = plate, assurance_valid = false, stolen = 'Oui', not_registered = true }
    end
    return {
        success = true,
        plate = v.plate,
        owner = { identifier = tostring(v.character_id), firstname = v.firstname, lastname = v.lastname, dateofbirth = v.dateofbirth },
        vehicle = v.model,
        assurance = v.assurance,
        assurance_valid = tonumber(v.insured) == 1,
        stolen = v.stolen,
    }
end)

Neo.Api('insureVehicle', false, function(p, data)
    local plate = cleanPlate(data.plate)
    local v = plate ~= '' and vehicle(plate)
    if not v then return { success = false, message = 'Véhicule non enregistré.' } end
    local ok = p.removeAccountMoney('bank', Config.Assurance.cost, 'assurance')
    if not ok then return { success = false, message = 'Solde bancaire insuffisant.' } end
    MySQL.query.await([[
        INSERT INTO neo_vehicles (plate, assurance) VALUES (?, DATE_ADD(NOW(), INTERVAL ? DAY))
        ON DUPLICATE KEY UPDATE assurance = VALUES(assurance)
    ]], { v.plate, Config.Assurance.duration_days })
    return { success = true, message = ('Véhicule assuré pendant %d jours.'):format(Config.Assurance.duration_days) }
end)

-- Discussion --------------------------------------------------------------------------------

local function channelOf(p, value)
    local channel = Neo.Text(value or 'ALL', 16):upper()
    if channel == 'ALL' or Config.AllowedJobs[p.job.name].channel == channel then return channel end
end

Neo.Api('getChatMessages', true, function(p, data)
    local channel = channelOf(p, data.channel)
    if not channel then return {} end
    return MySQL.query.await([[
        SELECT channel, CAST(sender_id AS CHAR) AS sender_identifier, sender_name, message, UNIX_TIMESTAMP(created_at) AS date
        FROM neo_chat WHERE channel = ? ORDER BY id DESC LIMIT 40
    ]], { channel }) or {}
end)

Neo.Api('sendChatMessage', true, function(p, data)
    local channel = channelOf(p, data.channel)
    local message = Neo.Text(data.message, 500)
    if not channel or message == '' then return { success = false } end
    MySQL.insert.await('INSERT INTO neo_chat (channel, sender_id, sender_name, message) VALUES (?, ?, ?, ?)',
        { channel, p.characterId, Neo.Name(p), message })
    return { success = true }
end)

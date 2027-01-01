-- Base : tables, métiers, objets, appels de l'interface.
Neo = { api = {} }

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS neo_wanted (
        character_id INT PRIMARY KEY, reason TEXT, by_name VARCHAR(128), at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS neo_casier (
        id INT AUTO_INCREMENT PRIMARY KEY, character_id INT NOT NULL, agent_id INT NOT NULL, agent_name VARCHAR(128) NOT NULL,
        reason TEXT NOT NULL, deleted TINYINT NOT NULL DEFAULT 0, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, KEY (character_id, deleted))]],
    [[CREATE TABLE IF NOT EXISTS neo_chat (
        id INT AUTO_INCREMENT PRIMARY KEY, channel VARCHAR(16) NOT NULL, sender_id INT NOT NULL, sender_name VARCHAR(128) NOT NULL,
        message VARCHAR(500) NOT NULL, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, KEY (channel, id))]],
    [[CREATE TABLE IF NOT EXISTS neo_vehicles (
        plate VARCHAR(8) PRIMARY KEY, assurance DATETIME NULL, stolen VARCHAR(8) NOT NULL DEFAULT 'Non')]],
    [[CREATE TABLE IF NOT EXISTS neo_fines (
        id INT AUTO_INCREMENT PRIMARY KEY, character_id INT NOT NULL, target_name VARCHAR(128), issuer_name VARCHAR(128),
        society VARCHAR(32) NOT NULL, reason VARCHAR(500), amount INT NOT NULL, points_removed INT NOT NULL DEFAULT 0,
        license_revoke TINYINT NOT NULL DEFAULT 0, status VARCHAR(12) NOT NULL DEFAULT 'unpaid',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, due_at DATETIME NULL, paid_at DATETIME NULL, KEY (character_id, status))]],
    [[CREATE TABLE IF NOT EXISTS neo_permis_points (character_id INT PRIMARY KEY, points INT NOT NULL)]],
    [[CREATE TABLE IF NOT EXISTS neo_permis_history (
        id INT AUTO_INCREMENT PRIMARY KEY, character_id INT NOT NULL, agent_name VARCHAR(128) NOT NULL, type VARCHAR(20) NOT NULL,
        points INT NOT NULL DEFAULT 0, raison VARCHAR(255) NOT NULL, date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        revoked TINYINT NOT NULL DEFAULT 0, revoked_by VARCHAR(128), KEY (character_id))]],
    [[CREATE TABLE IF NOT EXISTS neo_permis_bans (
        id INT AUTO_INCREMENT PRIMARY KEY, character_id INT NOT NULL, agent_name VARCHAR(128) NOT NULL, raison VARCHAR(255) NOT NULL,
        fin_interdiction BIGINT NULL, indefinite TINYINT NOT NULL DEFAULT 0, date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        revoked TINYINT NOT NULL DEFAULT 0, revoked_by VARCHAR(128), KEY (character_id))]],
}

function Neo.Text(value, max)
    value = tostring(value or ''):gsub('^%s+', ''):gsub('%s+$', '')
    return value:sub(1, max or 255)
end

function Neo.Id(value)
    local n = math.tointeger(tonumber(value))
    return n and n > 0 and n or nil
end

function Neo.Name(p)
    local i = p.getIdentity()
    if i and i.firstname then return Neo.Text(i.firstname .. ' ' .. (i.lastname or ''), 100) end
    return GetPlayerName(p.source)
end

function Neo.Signature(p)
    return ('%s [%s]'):format(Neo.Name(p), p.job.label or 'Service')
end

function Neo.Online(characterId)
    return ZEX.GetPlayerByCharacterId(characterId)
end

function Neo.Tell(characterId, text, kind)
    local p = Neo.Online(characterId)
    if p then ZEX.Notify(p.source, text, kind or 'info') end
end

function Neo.IsAgent(p)
    return p ~= nil and p.job ~= nil and Config.AllowedJobs[p.job.name] ~= nil
end

function Neo.Can(p, right)
    return Neo.IsAgent(p) and Config.AllowedJobs[p.job.name].rights[right] == true
end

-- right : false = tout le monde, 'agent' = un service, même hors service, true = en service, sinon un droit de config.lua.
local function allowed(p, right)
    if right == false then return true end
    if not Neo.IsAgent(p) then return false end
    if right == 'agent' then return true end
    if not p.job.duty then return false end
    return right == true or Neo.Can(p, right)
end

-- Sans personnage chargé, rien n'est fait.
function Neo.Api(name, right, fn)
    Neo.api[name] = { right = right, fn = fn }
end

RegisterNetEvent('ngrp_neo:call', function(id, name, data)
    local src = source
    local entry = type(name) == 'string' and Neo.api[name]
    if math.type(id) ~= 'integer' or not entry then return end
    if type(data) ~= 'table' then data = {} end
    CreateThread(function()
        local p = ZEX.GetPlayer(src)
        local result
        if p and allowed(p, entry.right) then
            local ok, value = pcall(entry.fn, p, data)
            if ok then result = value else print(('^1[ngrp_neo] %s : %s^0'):format(name, tostring(value))) end
        end
        TriggerClientEvent('ngrp_neo:answer', src, id, result)
    end)
end, { debit = 20 })

Neo.Api('profile', 'agent', function(p)
    local identity = p.getIdentity() or {}
    local job = Config.AllowedJobs[p.job.name]
    return {
        identifier = tostring(p.characterId),
        firstname = identity.firstname or '',
        lastname = identity.lastname or '',
        name = Neo.Name(p),
        job = p.job.name,
        jobLabel = p.job.label,
        gradeLabel = p.job.gradeLabel,
        serviceName = job.label,
        short = job.short,
        channel = job.channel,
        color = job.color,
        rail = job.rail,
        rights = job.rights,
        duty = p.job.duty == true,
    }
end)

MySQL.ready(function()
    for _, query in ipairs(TABLES) do MySQL.query.await(query) end

    -- Les tarifs minoré et majoré, ajoutés aux amendes d'une ancienne version.
    MySQL.query.await('ALTER TABLE neo_fines ADD COLUMN IF NOT EXISTS amount_low INT NULL')
    MySQL.query.await('ALTER TABLE neo_fines ADD COLUMN IF NOT EXISTS amount_high INT NULL')

    -- Les grades provisoires (Recrue, Agent, Gradé, Chef de service) deviennent les grades français. Un nom changé à la main est gardé.
    local OLD = { [0] = 'Recrue', [1] = 'Agent', [2] = 'Gradé', [3] = 'Chef de service' }
    local OLD_JOB = { police = 'Police', gendarmerie = 'Gendarmerie', pm = 'Police Municipale' }
    for name, old in pairs(OLD_JOB) do
        local job = Config.AllowedJobs[name]
        local now = MySQL.scalar.await('SELECT label FROM zex_jobs WHERE name = ?', { name })
        if job and now == old then
            MySQL.update.await('UPDATE zex_jobs SET label = ? WHERE name = ?', { job.label, name })
            for i, label in pairs(OLD) do
                local g = job.grades[i]
                MySQL.update.await('UPDATE zex_job_grades SET name = ?, label = ?, boss = ? WHERE job_name = ? AND grade = ? AND label = ?',
                    { g.name, g.label, g.boss and 1 or 0, name, i, label })
            end
        end
    end

    for name, job in pairs(Config.AllowedJobs) do
        ZEX.RegisterJob(name, { label = job.label, grades = job.grades })
    end

    ZEX.RegisterItem(Config.Items.neo, { label = 'Tablette NEO', weight = 300, stack = 1 })
    ZEX.RegisterItem(Config.Items.ticket, { label = 'Avis de contravention', weight = 5, stack = 1 })
    ZEX.RegisterUsableItem(Config.Items.neo, function(src)
        if Neo.IsAgent(ZEX.GetPlayer(src)) then
            TriggerClientEvent('ngrp_neo:open', src)
        else
            ZEX.Notify(src, 'Réservé aux services de secours et de sécurité.', 'error')
        end
    end)
    ZEX.RegisterUsableItem(Config.Items.ticket, function(src, item)
        Neo.UseTicket(src, item)
    end)
end)

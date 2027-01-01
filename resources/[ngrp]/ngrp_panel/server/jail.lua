-- Prison staff : le temps ne défile que quand le joueur est connecté.
-- Le serveur vérifie lui-même la position (un client modifié ne peut pas sortir de la cellule).

local Jailed = {}   -- [src] = { identifier, name, remaining, total, cell, reason, staff }
local dirty = {}
local ensureJailLoop

local function cellCoords(index)
    local cells = Config.Jail.cells
    local cell = cells[index] or cells[1]
    return cell and cell.coords
end

local function sendToCell(src, j)
    local c = cellCoords(j.cell)
    if not c then return end
    TriggerClientEvent('aa_admin:jail', src, {
        coords = { x = c.x, y = c.y, z = c.z, w = c.w },
        radius = Config.Jail.radius,
        remaining = j.remaining,
        reason = j.reason,
    })
end

local function save(identifier, j)
    MySQL.update('UPDATE aa_admin_jail SET remaining = ? WHERE identifier = ?', { math.max(0, j.remaining), identifier })
end

local function release(src, staffSrc, silent)
    local j = Jailed[src]
    if not j then return false end
    Jailed[src] = nil
    dirty[src] = nil
    MySQL.update('DELETE FROM aa_admin_jail WHERE identifier = ?', { j.identifier })
    local r = Config.Jail.release
    TriggerClientEvent('aa_admin:unjail', src, r and { x = r.x, y = r.y, z = r.z, w = r.w } or nil)
    if not silent then
        AAAdmin.Notify(src, 'Tu es sorti de prison. Tu peux reprendre le jeu.', 'success', 'Prison')
    end
    if staffSrc then
        AAAdmin.Log(staffSrc, 'unjail', j.identifier, j.name, nil)
    end
    return true
end

function AAAdmin.JailedCount()
    local n = 0
    for _ in pairs(Jailed) do n = n + 1 end
    return n
end

function AAAdmin.GetJailInfo(identifier)
    local src = AAAdmin.ByIdentifier[identifier]
    if src and Jailed[src] then
        local j = Jailed[src]
        return { remaining = j.remaining, total = j.total, reason = j.reason, staff = j.staff }
    end
    local row = MySQL.single.await('SELECT remaining, total, reason, staff_name FROM aa_admin_jail WHERE identifier = ?', { identifier })
    if row then return { remaining = row.remaining, total = row.total, reason = row.reason, staff = row.staff_name } end
    return nil
end

AAAdmin.On('playerLoaded', function(src, entry)
    if not Config.Jail.enabled then return end
    local row = MySQL.single.await('SELECT remaining, total, cell, reason, staff_name FROM aa_admin_jail WHERE identifier = ?', { entry.identifier })
    if not row or (tonumber(row.remaining) or 0) <= 0 then return end
    Jailed[src] = {
        identifier = entry.identifier, name = entry.name, remaining = tonumber(row.remaining), total = tonumber(row.total) or 0,
        cell = tonumber(row.cell) or 1, reason = row.reason, staff = row.staff_name,
    }
    ensureJailLoop()
    SetTimeout(4000, function()
        if Jailed[src] then sendToCell(src, Jailed[src]) end
    end)
end)

AAAdmin.On('playerDropped', function(src)
    local j = Jailed[src]
    if j then save(j.identifier, j) end
    Jailed[src] = nil
    dirty[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, j in pairs(Jailed) do save(j.identifier, j) end
end)

-- Décompte (10 s) + contrôle de position + sauvegarde (60 s). Ne tourne que s'il y a quelqu'un en prison.
local loopRunning = false

function ensureJailLoop()
    if loopRunning or not next(Jailed) then return end
    loopRunning = true
    CreateThread(function()
        local tick = 0
        while next(Jailed) do
            Wait(10000)
            tick = tick + 1
            local radius = (Config.Jail.radius or 5.0) * 3
            for src, j in pairs(Jailed) do
                j.remaining = j.remaining - 10
                dirty[src] = true
                if j.remaining <= 0 then
                    release(src, nil, false)
                else
                    local c = cellCoords(j.cell)
                    local ped = GetPlayerPed(src)
                    if c and ped and ped ~= 0 then
                        local pos = GetEntityCoords(ped)
                        if #(pos - vec3(c.x, c.y, c.z)) > radius then sendToCell(src, j) end
                    end
                end
            end
            if tick % 6 == 0 then
                for src in pairs(dirty) do
                    local j = Jailed[src]
                    if j then save(j.identifier, j) end
                end
                dirty = {}
            end
        end
        loopRunning = false
    end)
end

AAAdmin.Rpc('jail.add', { perm = 'player_jail', target = 'any', hostile = true, cooldown = 1000 }, function(src, data, ctx)
    if not Config.Jail.enabled then return false, 'disabled' end
    if #Config.Jail.cells == 0 or not Config.Jail.release then return false, 'no_cell' end
    local t = ctx.target
    local minutes = AAAdmin.Int(data.minutes, 1, Config.Jail.maxMinutes or 1440)
    if not minutes then return false, 'invalid_duration' end
    local reason = AAAdmin.Str(data.reason, 300)
    if reason == '' then return false, 'no_reason' end
    local cell = math.random(1, math.max(1, #Config.Jail.cells))
    local staffName = AAAdmin.GetPlayerName(src)
    local seconds = minutes * 60

    MySQL.insert.await([[
        INSERT INTO aa_admin_jail (identifier, name, remaining, total, reason, staff_name, cell) VALUES (?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE name = VALUES(name), remaining = VALUES(remaining), total = VALUES(total),
            reason = VALUES(reason), staff_name = VALUES(staff_name), cell = VALUES(cell), created_at = CURRENT_TIMESTAMP
    ]], { t.identifier, t.name, seconds, seconds, reason, staffName, cell })

    local p = t.online and AAAdmin.Players[t.src] or nil
    if t.online and p and p.identifier == t.identifier then
        Jailed[t.src] = { identifier = t.identifier, name = t.name, remaining = seconds, total = seconds, cell = cell, reason = reason, staff = staffName }
        sendToCell(t.src, Jailed[t.src])
        ensureJailLoop()
        AAAdmin.Notify(t.src, 'Tu as été mis en prison par le staff.', 'sanction', 'Prison', 15000, {
            { label = 'Durée', value = ('%d minute(s)'):format(minutes) },
            { label = 'Motif', value = reason },
            { label = 'Par', value = staffName },
            { label = 'Temps restant', value = ('/%s'):format(Config.Commands.sentence or 'peine') },
        })
    end
    AAAdmin.Log(src, 'jail', t.identifier, t.name, { minutes = minutes, raison = reason, hors_ligne = not t.online or nil })
    return true
end)

AAAdmin.Rpc('jail.remove', { perm = 'player_unjail', target = 'any', cooldown = 1000 }, function(src, _, ctx)
    local t = ctx.target
    -- on ne se libère pas soi-même (même depuis un autre personnage), sauf l'owner
    local _, level = AAAdmin.GetRank(src)
    if level < AAAdmin.OWNER_LEVEL and AAAdmin.LicenseKey(t.ids, t.identifier) == AAAdmin.GetLicense(src) then
        return false, 'self'
    end
    if t.online and Jailed[t.src] then
        release(t.src, src, false)
        return true
    end
    local affected = MySQL.update.await('DELETE FROM aa_admin_jail WHERE identifier = ?', { t.identifier })
    if not affected or affected == 0 then return false, 'not_jailed' end
    AAAdmin.Log(src, 'unjail', t.identifier, t.name, { hors_ligne = true })
    return true
end)

AAAdmin.Rpc('jail.list', { perm = { 'player_jail', 'player_unjail' }, duty = false, cooldown = 300 }, function()
    local rows = MySQL.query.await('SELECT identifier, name, remaining, total, reason, staff_name, UNIX_TIMESTAMP(created_at) AS ts FROM aa_admin_jail ORDER BY created_at DESC LIMIT 200') or {}
    for _, row in ipairs(rows) do
        local src = AAAdmin.ByIdentifier[row.identifier]
        if src and Jailed[src] then
            row.remaining = Jailed[src].remaining
            row.online = true
            row.id = src
        end
    end
    return rows
end)

-- Joueur : temps restant
AAAdmin.Rpc('jail.mine', { public = true, cooldown = 1000 }, function(src)
    local j = Jailed[src]
    if not j then return { jailed = false } end
    return { jailed = true, remaining = j.remaining, reason = j.reason }
end)

exports('IsJailed', function(src) return Jailed[src] ~= nil end)

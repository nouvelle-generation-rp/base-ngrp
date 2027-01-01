-- Hôpitaux et armoires, placés en jeu par le staff ; et ce qu'on prend dans une armoire.
local A = Secours.Actions

local function send(target)
    local list = {}
    for _, p in pairs(Secours.Points) do list[#list + 1] = { id = p.id, kind = p.kind, x = p.x, y = p.y, z = p.z } end
    TriggerClientEvent('ngrp_secours:points', target or -1, list)
end

RegisterNetEvent('ngrp_secours:ready', function()
    if Secours.Ready then send(source) end
end, { debit = 1 })

-- Armoires --------------------------------------------------------------------------------------

local function locker(src, data)
    local p = Secours.Agent(src)
    if not p then return nil, 'Réservé aux secours en service.' end
    local point = Secours.Points[math.tointeger(tonumber(data.point) or 0) or 0]
    if not point or point.kind ~= p.job.name or not Config.Lockers[point.kind] then return nil, 'Cette armoire n\'est pas celle de votre service.' end
    if Secours.Distance(src, point) > Config.PointDistance + 2.5 then return nil, 'Vous êtes trop loin de l\'armoire.' end
    return p, point
end

local function lockerUi(p, point)
    local all, list = ZEX.GetItems() or {}, {}
    for _, line in ipairs(Config.Lockers[point.kind]) do
        local def = all[line[1]]
        if def then
            list[#list + 1] = { name = line[1], label = def.label or line[1], max = line[2], count = p.getItemCount(line[1]),
                locked = (p.job.grade or 0) < (line[3] or 0) }
        end
    end
    local job = Config.Jobs[point.kind]
    return { type = 'locker', point = point.id, service = job.label, color = job.color, items = list }
end

function A.locker(src, data)
    local p, point = locker(src, data)
    if not p then return Secours.Fail(point) end
    return Secours.Done(nil, lockerUi(p, point))
end

-- take = true : complète jusqu'au maximum. Sinon tout est remis dans l'armoire.
function A.equip(src, data)
    local p, point = locker(src, data)
    if not p then return Secours.Fail(point) end
    for _, line in ipairs(Config.Lockers[point.kind]) do
        if line[1] == data.name then
            local have = p.getItemCount(line[1])
            if data.take ~= true then
                if have < 1 then return Secours.Fail('Vous n\'en avez pas.') end
                if not p.removeItem(line[1], have) then return Secours.Fail('Cet objet ne peut pas être rangé.') end
                return Secours.Done(nil, lockerUi(p, point))
            end
            if (p.job.grade or 0) < (line[3] or 0) then return Secours.Fail('Réservé aux infirmiers et médecins.') end
            local want = line[2] - have
            if want < 1 then return Secours.Fail('Vous avez déjà le maximum.') end
            while want > 0 and not p.canCarryItem(line[1], want) do want = want - 1 end
            if want < 1 or not p.addItem(line[1], want) then return Secours.Fail('Vous n\'avez pas la place pour le porter.') end
            return Secours.Done(nil, lockerUi(p, point))
        end
    end
    return Secours.Fail('Objet inconnu.')
end

-- Staff -------------------------------------------------------------------------------------------

local function adminUi(src)
    local list, here = {}, ZEX.GetPlayerCoords(src)
    for _, p in pairs(Secours.Points) do
        list[#list + 1] = { id = p.id, kind = p.kind, label = Config.Points[p.kind].label, distance = here and math.floor(Secours.Distance(src, p)) or nil }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    local kinds = {}
    for kind, d in pairs(Config.Points) do kinds[#kinds + 1] = { kind = kind, label = d.label } end
    table.sort(kinds, function(a, b) return a.label < b.label end)
    return { type = 'admin', points = list, kinds = kinds }
end

function A.admin(src, data)
    if not Secours.IsAdmin(src) then return Secours.Fail('Réservé au staff.') end
    if data.op == 'list' then return Secours.Done(nil, adminUi(src)) end
    if data.op == 'create' then
        local here = ZEX.GetPlayerCoords(src)
        if type(data.kind) ~= 'string' or not Config.Points[data.kind] then return Secours.Fail('Choisissez un type de lieu.') end
        if not here then return Secours.Fail('Position introuvable.') end
        local heading = tonumber(data.h) or 0.0
        if heading ~= heading or math.abs(heading) > 360 then heading = 0.0 end
        local p = { kind = data.kind, x = here.x, y = here.y, z = here.z, h = heading }
        p.id = MySQL.insert.await('INSERT INTO ngrp_secours (kind, x, y, z, h) VALUES (?, ?, ?, ?, ?)', { p.kind, p.x, p.y, p.z, p.h })
        if not p.id then return Secours.Fail('La base ne répond pas.') end
        Secours.Points[p.id] = p
        send()
        return Secours.Done(Config.Points[p.kind].label .. ' : placé ici.', adminUi(src))
    end
    if data.op == 'delete' then
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        if not Secours.Points[id] then return Secours.Fail('Lieu introuvable.') end
        MySQL.update.await('DELETE FROM ngrp_secours WHERE id = ?', { id })
        Secours.Points[id] = nil
        send()
        return Secours.Done('Lieu supprimé.', adminUi(src))
    end
    return Secours.Fail('Action inconnue.')
end

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS ngrp_secours (id INT AUTO_INCREMENT PRIMARY KEY, kind VARCHAR(20) NOT NULL,
        x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL, h DOUBLE NOT NULL DEFAULT 0)]])
    for _, row in ipairs(MySQL.query.await('SELECT id, kind, x, y, z, h FROM ngrp_secours') or {}) do
        if Config.Points[row.kind] then
            Secours.Points[row.id] = { id = row.id, kind = row.kind, x = row.x + 0.0, y = row.y + 0.0, z = row.z + 0.0, h = row.h + 0.0 }
        end
    end
    Secours.Ready = true
    send()
end)

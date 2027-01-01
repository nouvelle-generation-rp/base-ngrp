-- Bar-tabac NGRP : outils communs, travail en cours et questions aux joueurs. Le serveur décide de tout.
Tabac = { Points = {}, Actions = {}, Kinds = {}, Products = {}, List = {}, Ticks = {}, Loads = {} }
for _, k in ipairs(Config.Points) do Tabac.Kinds[k.id] = k end

function Tabac.Fail(msg) return { ok = false, err = msg } end
function Tabac.Done(msg, ui) return { ok = true, msg = msg, ui = ui } end

function Tabac.Money(n)
    local s = tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1 '):reverse():gsub('^ ', '')
    return s .. ' €'
end

function Tabac.Whole(v, min, max)
    v = tonumber(v)
    if not v or v ~= v or v < min or v > max or v ~= math.floor(v) then return nil end
    return math.floor(v)
end

-- Un texte propre, coupé à "max" lettres ; '' s'il n'est pas valable.
function Tabac.Text(v, max)
    if type(v) ~= 'string' then return '' end
    v = v:gsub('[%c<>]', ' '):gsub('%s+', ' '):match('^%s*(.-)%s*$')
    local n = utf8.len(v)
    if not n then return '' end
    return n > max and v:sub(1, utf8.offset(v, max + 1) - 1) or v
end

function Tabac.IsAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
end

function Tabac.Name(src)
    local p = ZEX.GetPlayer(src)
    local i = p and p.getIdentity()
    return i and i.firstname and (i.firstname .. ' ' .. (i.lastname or '')) or GetPlayerName(src) or 'Inconnu'
end

-- Debout et libre de ses mains.
function Tabac.Free(src) return ZEX.GetPlayer(src) ~= nil and not ZEX.IsDead(src) and not ZEX.IsCuffed(src) end

-- Un employé, en service ou non : le joueur et son métier ; sinon nil.
function Tabac.Member(src)
    local p = ZEX.GetPlayer(src)
    if not p or not p.job or p.job.name ~= Config.Job then return nil end
    return p, p.job
end

-- Un employé en service, libre et du bon grade ; sinon nil et la raison.
function Tabac.Agent(src, what)
    local p, job = Tabac.Member(src)
    if not p then return nil, 'Réservé aux employés du tabac.' end
    if job.duty ~= true then return nil, 'Prenez d\'abord votre service.' end
    if not Tabac.Free(src) then return nil, 'Impossible pour le moment.' end
    if (job.grade or 0) < (Config.Grades[what or 'work'] or 0) then return nil, 'Votre grade ne suffit pas.' end
    return p, job
end

function Tabac.Distance(src, at)
    local c = ZEX.GetPlayerCoords(src)
    if not c or not at or not at.x then return math.huge end
    return #(vector3(c.x, c.y, c.z) - vector3(at.x + 0.0, at.y + 0.0, at.z + 0.0))
end

function Tabac.Near(src, other, metres)
    return src ~= other and ZEX.GetPlayer(other) ~= nil and ZEX.SameInstance(src, other) and Tabac.Distance(src, ZEX.GetPlayerCoords(other)) <= metres
end

function Tabac.Around(src, metres)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if Tabac.Near(src, id, metres) then list[#list + 1] = { id = id, name = Tabac.Name(id) } end
    end
    return list
end

-- Le lieu demandé, s'il est de ce genre et à portée. kinds : { genre = true }.
function Tabac.Point(src, id, kinds)
    local p = Tabac.Points[math.tointeger(tonumber(id) or 0) or 0]
    if not p or not kinds[p.kind] or Tabac.Distance(src, p) > Config.PointDistance + 2.5 then return nil end
    return p
end

-- Les employés en service.
function Tabac.Staff()
    local _, list = ZEX.GetOnDuty(Config.Job)
    return list or {}
end
function Tabac.TellStaff(text, kind)
    for _, id in ipairs(Tabac.Staff()) do ZEX.Notify(id, text, kind or 'info') end
end
function Tabac.TellAll(text)
    for _, id in ipairs(GetPlayers()) do ZEX.Notify(tonumber(id), text, 'announce') end
end

function Tabac.Log(actor, kind, text, amount)
    MySQL.insert('INSERT INTO ngrp_tabac_log (actor, kind, text, amount) VALUES (?, ?, ?, ?)', { actor, kind, Tabac.Text(text, 180), amount or 0 })
end

-- Les objets --------------------------------------------------------------------------------------

local labels = {}
function Tabac.Label(name)
    if Config.Items[name] then return Config.Items[name].label end
    if not labels[name] then labels[name] = ((ZEX.GetItems() or {})[name] or {}).label end
    return labels[name] or name
end

-- Combien d'objets neufs le joueur a sur lui : un paquet entamé ne se remet pas en rayon.
function Tabac.Fresh(p, name)
    local n = 0
    for _, o in ipairs(p.getInventory() or {}) do
        if o.name == name and not (o.data and o.data.uses) then n = n + o.count end
    end
    return n
end

-- Prend n objets neufs : tous, ou aucun.
function Tabac.TakeFresh(p, name, n)
    if Tabac.Fresh(p, name) < n then return false end
    local taken = {}
    for _, o in ipairs(p.getInventory() or {}) do
        if n > 0 and o.name == name and not (o.data and o.data.uses) then
            local c = math.min(n, o.count)
            if not p.removeItem(name, c, o.slot) then
                for _, t in ipairs(taken) do p.addItem(name, t.count, t.data) end
                return false
            end
            taken[#taken + 1], n = { count = c, data = o.data }, n - c
        end
    end
    return n == 0
end

-- Une utilisation de moins sur cet objet de l'inventaire. size : ce qu'il contient neuf.
-- Renvoie ce qu'il reste, ou nil et la raison : rien n'a changé.
function Tabac.Spend(p, o, size)
    local left = math.min(size, o.data and math.tointeger(tonumber(o.data.uses)) or size) - 1
    if left <= 0 then
        if p.removeItem(o.name, 1, o.slot) then return 0 end
        return nil, 'Cet objet n\'est plus là.'
    end
    local new = { uses = left, label = ('%s (%d)'):format(Tabac.Label(o.name), left) }
    if o.count == 1 then
        if p.setItemData(o.slot, new) then return left end
        return nil, 'Cet objet n\'est plus là.'
    end
    if not p.removeItem(o.name, 1, o.slot) then return nil, 'Cet objet n\'est plus là.' end
    if p.addItem(o.name, 1, new) then return left end
    p.addItem(o.name, 1, o.data)
    return nil, 'Il vous faut une case libre pour l\'entamer.'
end

-- Le travail en cours ---------------------------------------------------------------------------
local working = {}

-- job : { label, seconds, radius, check = function() → raison ou nil, finish = function() → texte, ou nil et la raison, fail = function() }
function Tabac.Work(src, job)
    if working[src] then return Tabac.Fail('Vous êtes déjà occupé.') end
    local start = ZEX.GetPlayerCoords(src)
    if not start then return Tabac.Fail('Position introuvable.') end
    local o = {}
    working[src] = o
    CreateThread(function()
        local stop, why, text = GetGameTimer() + job.seconds * 1000, nil, nil
        TriggerClientEvent('ngrp_tabac:progress', src, job.label, job.seconds)
        repeat
            Wait(math.max(0, math.min(250, stop - GetGameTimer())))
            if not Tabac.Free(src) then why = 'Travail interrompu.'
            elseif Tabac.Distance(src, start) > (job.radius or 1.5) then why = 'Vous avez bougé : travail interrompu.'
            else why = job.check and job.check() end
        until why or GetGameTimer() >= stop
        if not why then
            local ok, done, no = pcall(job.finish)
            if not ok then
                print(('^1[ngrp_tabac] %s : %s^7'):format(job.label, tostring(done)))
                done, no = nil, 'Erreur du script (voir la console).'
            end
            text, why = done, not done and (no or 'Cela n\'a pas marché.') or nil
        end
        if why and job.fail then job.fail() end
        if working[src] == o then working[src] = nil end
        if ZEX.GetPlayer(src) then
            TriggerClientEvent('ngrp_tabac:progress', src)
            ZEX.Notify(src, why or text, why and 'error' or 'success')
        end
    end)
    return Tabac.Done()
end

-- Demander à un joueur --------------------------------------------------------------------------
-- true : oui.   false : non, ou pas de réponse.   nil : il a déjà une question ouverte.
local asks, askId = {}, 0

function Tabac.Ask(id, question)
    if asks[id] then return nil end
    askId = askId + 1
    local mine = { id = askId, answer = promise.new() }
    asks[id] = mine
    question.type, question.id, question.seconds = 'ask', mine.id, Config.AskSeconds
    TriggerClientEvent('ngrp_tabac:ask', id, question)
    SetTimeout(Config.AskSeconds * 1000, function()
        if asks[id] == mine then
            asks[id] = nil
            TriggerClientEvent('ngrp_tabac:askEnd', id, mine.id)
            mine.answer:resolve(false)
        end
    end)
    return Citizen.Await(mine.answer)
end

RegisterNetEvent('ngrp_tabac:answer', function(id, yes)
    local mine = asks[source]
    if not mine or mine.id ~= id then return end
    asks[source] = nil
    mine.answer:resolve(yes == true)
end, { debit = 3 })

AddEventHandler('playerDropped', function()
    local src = source
    working[src] = nil
    local mine = asks[src]
    asks[src] = nil
    if mine then mine.answer:resolve(false) end
end)

-- Demandes de la fenêtre ------------------------------------------------------------------------
local busy = {}
ZEX.RegisterServerCallback('ngrp_tabac:api', function(src, action, data)
    local run = type(action) == 'string' and Tabac.Actions[action]
    if not Tabac.Ready then return Tabac.Fail('Le tabac démarre encore.') end
    if not run or type(data) ~= 'table' or not ZEX.GetPlayer(src) then return Tabac.Fail('Action impossible.') end
    if busy[src] then return Tabac.Fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_tabac] %s : %s^7'):format(action, tostring(result)))
        return Tabac.Fail('Erreur du script (voir la console).')
    end
    return result
end)

for name, item in pairs(Config.Items) do ZEX.RegisterItem(name, item) end
ZEX.RegisterJob(Config.Job, { label = Config.Company.label, grades = Config.Company.grades })

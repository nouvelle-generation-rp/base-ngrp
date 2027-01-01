-- Restaurants NGRP : outils communs, travail en cours et questions aux joueurs. Le serveur décide de tout.
Resto = { Points = {}, Recipes = {}, Actions = {}, Kinds = {} }
for _, k in ipairs(Config.Points) do Resto.Kinds[k.id] = k end

function Resto.Fail(msg) return { ok = false, err = msg } end
function Resto.Done(msg, ui) return { ok = true, msg = msg, ui = ui } end

function Resto.Money(n)
    local s = tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1 '):reverse():gsub('^ ', '')
    return s .. ' €'
end

function Resto.Whole(v, min, max)
    v = tonumber(v)
    if not v or v ~= v or v < min or v > max or v ~= math.floor(v) then return nil end
    return math.floor(v)
end

-- Un texte propre, coupé à "max" lettres ; '' s'il n'est pas valable.
function Resto.Text(v, max)
    if type(v) ~= 'string' then return '' end
    v = v:gsub('[%c<>]', ' '):gsub('%s+', ' '):match('^%s*(.-)%s*$')
    local n = utf8.len(v)
    if not n then return '' end
    return n > max and v:sub(1, utf8.offset(v, max + 1) - 1) or v
end

function Resto.IsAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
end

function Resto.Name(src)
    local p = ZEX.GetPlayer(src)
    local i = p and p.getIdentity()
    return i and i.firstname and (i.firstname .. ' ' .. (i.lastname or '')) or GetPlayerName(src) or 'Inconnu'
end

-- Un employé, en service ou non : le joueur, son restaurant et son métier ; sinon nil.
function Resto.Member(src)
    local p = ZEX.GetPlayer(src)
    local job = p and p.job
    local company = job and Config.Companies[job.name]
    if not company then return nil end
    return p, company, job
end

-- Un employé en service, debout, libre de ses mains et du bon grade ; sinon nil et la raison.
function Resto.Agent(src, what)
    local p, company, job = Resto.Member(src)
    if not p then return nil, 'Réservé aux employés du restaurant.' end
    if job.duty ~= true then return nil, 'Prenez d\'abord votre service.' end
    if ZEX.IsDead(src) or ZEX.IsCuffed(src) then return nil, 'Impossible pour le moment.' end
    if (job.grade or 0) < (Config.Grades[what or 'work'] or 0) then return nil, 'Votre grade ne suffit pas.' end
    return p, company, job
end

function Resto.Distance(src, at)
    local c = ZEX.GetPlayerCoords(src)
    if not c or not at or not at.x then return math.huge end
    return #(vector3(c.x, c.y, c.z) - vector3(at.x + 0.0, at.y + 0.0, at.z + 0.0))
end

function Resto.Near(src, other, metres)
    return src ~= other and ZEX.GetPlayer(other) ~= nil and ZEX.SameInstance(src, other) and Resto.Distance(src, ZEX.GetPlayerCoords(other)) <= metres
end

function Resto.Around(src, metres)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if Resto.Near(src, id, metres) then list[#list + 1] = { id = id, name = Resto.Name(id) } end
    end
    return list
end

-- Le lieu demandé, s'il est de ce genre, de ce restaurant (nil : de n'importe lequel) et à portée.
function Resto.Point(src, id, kind, job)
    local p = Resto.Points[math.tointeger(tonumber(id) or 0) or 0]
    if not p or p.kind ~= kind or job and p.job ~= job or Resto.Distance(src, p) > Config.PointDistance + 2.5 then return nil end
    return p
end

function Resto.PointsOf(job, kind)
    local list = {}
    for _, p in pairs(Resto.Points) do if p.job == job and p.kind == kind then list[#list + 1] = p end end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- Le travail en cours ---------------------------------------------------------------------------
local working = {}

-- job : { label, seconds, check = function() → raison ou nil, finish = function() → texte, ou nil et la raison }
function Resto.Work(src, job)
    if working[src] then return Resto.Fail('Vous êtes déjà occupé.') end
    local start = ZEX.GetPlayerCoords(src)
    if not start then return Resto.Fail('Position introuvable.') end
    local o = {}
    working[src] = o
    CreateThread(function()
        local stop, why, text = GetGameTimer() + job.seconds * 1000, nil, nil
        TriggerClientEvent('ngrp_resto:progress', src, job.label, job.seconds)
        repeat
            Wait(math.max(0, math.min(250, stop - GetGameTimer())))
            if not ZEX.GetPlayer(src) or ZEX.IsDead(src) or ZEX.IsCuffed(src) then why = 'Travail interrompu.'
            elseif Resto.Distance(src, start) > 1.5 then why = 'Vous avez bougé : travail interrompu.'
            else why = job.check and job.check() end
        until why or GetGameTimer() >= stop
        if not why then
            local ok, done, no = pcall(job.finish)
            if not ok then
                print(('^1[ngrp_resto] %s : %s^7'):format(job.label, tostring(done)))
                done, no = nil, 'Erreur du script (voir la console).'
            end
            text, why = done, not done and (no or 'Cela n\'a pas marché.') or nil
        end
        if working[src] == o then working[src] = nil end
        if ZEX.GetPlayer(src) then
            TriggerClientEvent('ngrp_resto:progress', src)
            ZEX.Notify(src, why or text, why and 'error' or 'success')
        end
    end)
    return Resto.Done()
end

-- Demander à un joueur --------------------------------------------------------------------------
-- true : oui.   false : non, ou pas de réponse.   nil : il a déjà une question ouverte.
local asks, askId = {}, 0

function Resto.Ask(id, question)
    if asks[id] then return nil end
    askId = askId + 1
    local mine = { id = askId, answer = promise.new() }
    asks[id] = mine
    question.type, question.id, question.seconds = 'ask', mine.id, Config.AskSeconds
    TriggerClientEvent('ngrp_resto:ask', id, question)
    SetTimeout(Config.AskSeconds * 1000, function()
        if asks[id] == mine then
            asks[id] = nil
            TriggerClientEvent('ngrp_resto:askEnd', id, mine.id)
            mine.answer:resolve(false)
        end
    end)
    return Citizen.Await(mine.answer)
end

RegisterNetEvent('ngrp_resto:answer', function(id, yes)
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

-- La part de l'employé, prise dans la caisse. Renvoie ce qu'il a touché.
function Resto.Share(src, job, amount, percent)
    local p, share = ZEX.GetPlayer(src), math.floor(amount * percent / 100)
    if share < 1 or not p or not p.receiveFromSociety(job, 'bank', share, 'commission') then return 0 end
    return share
end

function Resto.Log(job, actor, kind, text, amount)
    MySQL.insert('INSERT INTO ngrp_resto_log (job, actor, kind, text, amount) VALUES (?, ?, ?, ?, ?)', { job, actor, kind, Resto.Text(text, 180), amount or 0 })
end

-- Demandes de la fenêtre ------------------------------------------------------------------------
local busy = {}
ZEX.RegisterServerCallback('ngrp_resto:api', function(src, action, data)
    local run = type(action) == 'string' and Resto.Actions[action]
    if not Resto.Ready then return Resto.Fail('Le restaurant démarre encore.') end
    if not run or type(data) ~= 'table' or not ZEX.GetPlayer(src) then return Resto.Fail('Action impossible.') end
    if busy[src] then return Resto.Fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_resto] %s : %s^7'):format(action, tostring(result)))
        return Resto.Fail('Erreur du script (voir la console).')
    end
    return result
end)

for name, item in pairs(Config.Items) do ZEX.RegisterItem(name, item) end
for name, c in pairs(Config.Companies) do
    ZEX.RegisterJob(name, { label = c.label, grades = c.grades })
    ZEX.RegisterStash('resto_' .. name, { label = 'Stock : ' .. c.label, slots = Config.Storage.slots, weight = Config.Storage.weight })
end

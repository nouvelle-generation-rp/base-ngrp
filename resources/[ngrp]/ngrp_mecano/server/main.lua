-- Mécano NGRP : outils communs, travail en cours et questions aux joueurs. Le serveur décide de tout.
Mecano = { Points = {}, Actions = {} }

function Mecano.Fail(msg) return { ok = false, err = msg } end
function Mecano.Done(msg, ui) return { ok = true, msg = msg, ui = ui } end

function Mecano.Money(n)
    local s = tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1 '):reverse():gsub('^ ', '')
    return s .. ' €'
end

function Mecano.Whole(v, min, max)
    v = tonumber(v)
    if not v or v ~= v or v ~= math.floor(v) or v < min or v > max then return nil end
    return math.floor(v)
end

function Mecano.IsAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
end

function Mecano.Name(src)
    local p = ZEX.GetPlayer(src)
    local i = p and p.getIdentity()
    return i and i.firstname and (i.firstname .. ' ' .. (i.lastname or '')) or GetPlayerName(src) or 'Inconnu'
end

-- Un employé, en service ou non : le joueur, son entreprise et son métier ; sinon nil.
function Mecano.Member(src)
    local p = ZEX.GetPlayer(src)
    local job = p and p.job
    local company = job and Config.Companies[job.name]
    if not company then return nil end
    return p, company, job
end

-- Un employé en service, debout, libre de ses mains et du bon grade ; sinon nil et la raison.
function Mecano.Agent(src, what)
    local p, company, job = Mecano.Member(src)
    if not p then return nil, 'Réservé aux mécaniciens.' end
    if job.duty ~= true then return nil, 'Prenez d\'abord votre service.' end
    if ZEX.IsDead(src) or ZEX.IsCuffed(src) then return nil, 'Impossible pour le moment.' end
    if (job.grade or 0) < (Config.Grades[what or 'work'] or 0) then return nil, 'Votre grade ne suffit pas.' end
    return p, company, job
end

function Mecano.Distance(src, at)
    local c = ZEX.GetPlayerCoords(src)
    if not c or not at or not at.x then return math.huge end
    return #(vector3(c.x, c.y, c.z) - vector3(at.x + 0.0, at.y + 0.0, at.z + 0.0))
end

function Mecano.Near(src, other, metres)
    return src ~= other and ZEX.GetPlayer(other) ~= nil and ZEX.SameInstance(src, other) and Mecano.Distance(src, ZEX.GetPlayerCoords(other)) <= metres
end

function Mecano.Around(src, metres)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if Mecano.Near(src, id, metres) then list[#list + 1] = { id = id, name = Mecano.Name(id) } end
    end
    return list
end

-- Le véhicule du monde, s'il est à portée ; sinon nil.
function Mecano.Vehicle(src, id, metres)
    id = math.tointeger(tonumber(id) or 0)
    local v = id and id > 0 and ZexM.GetNetworkVehicle and ZexM.GetNetworkVehicle(id)
    if not v or Mecano.Distance(src, v) > (metres or Config.VehicleDistance) or not ZEX.SameInstanceAsVehicle(src, id) then return nil end
    return id, v
end

-- À l'atelier de son entreprise ?
function Mecano.InWorkshop(src, job)
    for _, p in pairs(Mecano.Points) do
        if p.kind == 'atelier' and p.job == job and Mecano.Distance(src, p) <= Config.WorkshopRadius then return true end
    end
    return false
end

function Mecano.ItemLabel(name)
    local d = (ZEX.GetItems() or {})[name]
    return d and d.label or (Config.Items[name] or {}).label or name
end

-- Le travail en cours ---------------------------------------------------------------------------
-- Un mécano fait une chose à la fois, et un véhicule n'est réparé que par une personne.
local working, vehicles = {}, {}

-- job : { label, seconds, vehicle, check = function() → raison ou nil, finish = function() → texte, ou nil et la raison }
function Mecano.Work(src, job)
    if working[src] then return Mecano.Fail('Vous êtes déjà occupé.') end
    if job.vehicle and vehicles[job.vehicle] then return Mecano.Fail('Quelqu\'un travaille déjà sur ce véhicule.') end
    local start = ZEX.GetPlayerCoords(src)
    if not start then return Mecano.Fail('Position introuvable.') end
    local o = {}
    working[src] = o
    if job.vehicle then vehicles[job.vehicle] = src end

    CreateThread(function()
        local stop = GetGameTimer() + job.seconds * 1000
        TriggerClientEvent('ngrp_mecano:progress', src, job.label, job.seconds)
        repeat
            Wait(math.max(0, math.min(250, stop - GetGameTimer())))
            if not o.why then
                if not ZEX.GetPlayer(src) or ZEX.IsDead(src) or ZEX.IsCuffed(src) then o.why = 'Travail interrompu.'
                elseif Mecano.Distance(src, start) > 1.5 then o.why = 'Vous avez bougé : travail interrompu.'
                else o.why = job.check and job.check() end
            end
        until o.why or GetGameTimer() >= stop

        local text
        if not o.why then
            local ok, done, why = pcall(job.finish)
            if not ok then
                print(('^1[ngrp_mecano] %s : %s^7'):format(job.label, tostring(done)))
                done, why = nil, 'Erreur du script (voir la console).'
            end
            text, o.why = done, not done and (why or 'Cela n\'a pas marché.') or nil
        end
        if working[src] == o then working[src] = nil end
        if job.vehicle then vehicles[job.vehicle] = nil end
        if ZEX.GetPlayer(src) then
            TriggerClientEvent('ngrp_mecano:progress', src)
            ZEX.Notify(src, o.why or text, o.why and 'error' or 'success')
        end
    end)
    return Mecano.Done()
end

-- Demander à un joueur --------------------------------------------------------------------------
-- true : oui.   false : non, ou pas de réponse.   nil : il a déjà une question ouverte.
local asks, askId = {}, 0

function Mecano.Ask(id, question)
    if asks[id] then return nil end
    askId = askId + 1
    local mine = { id = askId, answer = promise.new() }
    asks[id] = mine
    question.type, question.id, question.seconds = 'ask', mine.id, Config.Bill.seconds
    TriggerClientEvent('ngrp_mecano:ask', id, question)
    SetTimeout(Config.Bill.seconds * 1000, function()
        if asks[id] == mine then
            asks[id] = nil
            TriggerClientEvent('ngrp_mecano:askEnd', id, mine.id)
            mine.answer:resolve(false)
        end
    end)
    return Citizen.Await(mine.answer)
end

RegisterNetEvent('ngrp_mecano:answer', function(id, yes)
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

-- L'argent ------------------------------------------------------------------------------------------
-- Le client paie l'entreprise, puis l'employé touche sa part. true, ou false et la raison.
function Mecano.Charge(client, worker, job, amount, reason)
    local payer = ZEX.GetPlayer(client)
    if not payer then return false, 'Le client est parti.' end
    local ok, why = payer.paySociety(job, 'bank', amount, reason)
    if not ok then return false, why == 'money' and 'Le client n\'a pas assez d\'argent en banque.' or 'Le paiement a été refusé.' end
    local share = math.floor(amount * Config.Commission / 100)
    local p = ZEX.GetPlayer(worker)
    if share > 0 and p then p.receiveFromSociety(job, 'bank', share, 'commission') else share = 0 end
    return true, share
end

function Mecano.Log(job, actor, kind, text, amount)
    MySQL.insert('INSERT INTO ngrp_mecano_log (job, actor, kind, text, amount) VALUES (?, ?, ?, ?, ?)', { job, actor, kind, text, amount or 0 })
end

-- Demandes de la fenêtre ------------------------------------------------------------------------------
local busy = {}
ZEX.RegisterServerCallback('ngrp_mecano:api', function(src, action, data)
    local run = type(action) == 'string' and Mecano.Actions[action]
    if not Mecano.Ready then return Mecano.Fail('Le garage démarre encore.') end
    if not run or type(data) ~= 'table' or not ZEX.GetPlayer(src) then return Mecano.Fail('Action impossible.') end
    if busy[src] then return Mecano.Fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_mecano] %s : %s^7'):format(action, tostring(result)))
        return Mecano.Fail('Erreur du script (voir la console).')
    end
    return result
end)

for name, item in pairs(Config.Items) do ZEX.RegisterItem(name, item) end
for name, c in pairs(Config.Companies) do ZEX.RegisterJob(name, { label = c.label, grades = c.grades }) end

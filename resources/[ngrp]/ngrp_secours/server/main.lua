-- Secours NGRP : outils communs, joueurs à terre et réveil. Le serveur décide de tout.
Secours = { Points = {}, Actions = {} }

function Secours.Fail(msg) return { ok = false, err = msg } end
function Secours.Done(msg, ui) return { ok = true, msg = msg, ui = ui } end

function Secours.IsAdmin(src)
    local p = ZEX.GetPlayer(src)
    return (p and Config.AdminGroups[p.group] == true) or IsPlayerAceAllowed(src, 'command')
end

-- Un secouriste en service, debout et libre de ses mains ; sinon nil.
function Secours.Agent(src)
    local p = ZEX.GetPlayer(src)
    if not p or not p.job or p.job.duty ~= true or not Config.Jobs[p.job.name] then return nil end
    if ZEX.IsDead(src) or ZEX.IsCuffed(src) then return nil end
    return p
end

function Secours.OnDuty()
    local n = 0
    for name in pairs(Config.Jobs) do n = n + (ZEX.GetOnDuty(name) or 0) end
    return n
end

function Secours.Distance(src, at)
    local c = ZEX.GetPlayerCoords(src)
    if not c or not at or not at.x then return math.huge end
    return #(vector3(c.x, c.y, c.z) - vector3(at.x + 0.0, at.y + 0.0, at.z + 0.0))
end

-- Le point de ce genre le plus proche, et sa distance.
function Secours.Nearest(kind, at)
    local best, closest = nil, math.huge
    if not at or not at.x then return nil, closest end
    for _, p in pairs(Secours.Points) do
        if p.kind == kind then
            local d = #(vector3(p.x, p.y, p.z) - vector3(at.x + 0.0, at.y + 0.0, at.z + 0.0))
            if d < closest then best, closest = p, d end
        end
    end
    return best, closest
end

-- Rend de la vie à un joueur conscient, et attend la réponse de son jeu. true : c'est fait.
function Secours.Heal(id, points)
    if not ZexM.AddPlayerHealth then return false end
    local answer, done = promise.new(), false
    local function reply(state)
        if done then return end
        done = true
        answer:resolve(state or 'none')
    end
    if not pcall(ZexM.AddPlayerHealth, id, points, {}, reply) then return false end
    SetTimeout(8000, function() reply('timeout') end)
    local state = Citizen.Await(answer)
    return state == 'ok' or state == 'full'
end

-- Le travail en cours --------------------------------------------------------------------------
-- Un secouriste fait une chose à la fois, et un patient n'est soigné que par une personne.
local working, patients = {}, {}

function Secours.IsTreated(id) return patients[id] ~= nil end

-- job : { label, seconds, patient, check = function() → raison ou nil, finish = function() → texte, ou nil et la raison }
-- Il s'arrête si le secouriste bouge, tombe, ou si check donne une raison.
function Secours.Work(src, job)
    if working[src] then return Secours.Fail('Vous êtes déjà occupé.') end
    if job.patient and patients[job.patient] then return Secours.Fail('Ce patient est déjà pris en charge.') end
    local start = ZEX.GetPlayerCoords(src)
    if not start then return Secours.Fail('Position introuvable.') end
    local o = {}
    working[src] = o
    if job.patient then patients[job.patient] = src end

    CreateThread(function()
        local stop = GetGameTimer() + job.seconds * 1000
        TriggerClientEvent('ngrp_secours:progress', src, job.label, job.seconds)
        -- Le geste du jeu, vu par les autres. Il ne rend aucune vie ici.
        if ZexM.AddPlayerHealth then
            pcall(ZexM.AddPlayerHealth, src, 0, { gesture = 'bandage', seconds = job.seconds, always = true }, function(state)
                if state == 'armed' then o.why = 'Rangez d\'abord votre arme.' end
            end)
        end
        repeat
            Wait(math.max(0, math.min(250, stop - GetGameTimer())))
            if not o.why then
                if not ZEX.GetPlayer(src) or ZEX.IsDead(src) or ZEX.IsCuffed(src) then o.why = 'Intervention interrompue.'
                elseif Secours.Distance(src, start) > 1.5 then o.why = 'Vous avez bougé : intervention interrompue.'
                else o.why = job.check and job.check() end
            end
        until o.why or GetGameTimer() >= stop

        local text
        if not o.why then
            local ok, done, why = pcall(job.finish)
            if not ok then
                print(('^1[ngrp_secours] %s : %s^7'):format(job.label, tostring(done)))
                done, why = nil, 'Erreur du script (voir la console).'
            end
            text, o.why = done, not done and (why or 'Cela n\'a pas marché.') or nil
        end
        working[src] = nil
        if job.patient then patients[job.patient] = nil end
        if job.stopped and o.why then pcall(job.stopped) end
        if ZEX.GetPlayer(src) then
            TriggerClientEvent('ngrp_secours:progress', src)
            ZEX.Notify(src, o.why or text, o.why and 'error' or 'success')
        end
    end)
    return Secours.Done()
end

RegisterNetEvent('ngrp_secours:cancel', function()
    local o = working[source]
    if o then o.why = o.why or 'Intervention annulée.' end
end, { debit = 2 })

-- À terre --------------------------------------------------------------------------------------
local down = {}   -- joueur → { at, called, wait }

local function delay() return Secours.OnDuty() > 0 and Config.Death.WithRescue or Config.Death.WithoutRescue end

local function tell(id, d, wait)
    d.wait = wait
    TriggerClientEvent('ngrp_secours:down', id, {
        left = math.max(0, wait - (GetGameTimer() - d.at) / 1000),
        rescue = Secours.OnDuty(), called = d.called == true, treated = Secours.IsTreated(id),
        hospital = next(Secours.Points) ~= nil and Secours.Nearest('hopital', ZEX.GetPlayerCoords(id)) ~= nil,
    })
end

-- Tourne seulement tant qu'un joueur est à terre : le délai suit les prises de service.
local watching = false
local function watch()
    if watching then return end
    watching = true
    CreateThread(function()
        while next(down) do
            Wait(2000)
            local wait = delay()
            for id, d in pairs(down) do
                if not ZEX.IsDead(id) then down[id] = nil
                else
                    local treated = Secours.IsTreated(id)
                    if d.wait ~= wait or d.treated ~= treated then
                        d.treated = treated
                        tell(id, d, wait)
                    end
                end
            end
        end
        watching = false
    end)
end

local function fallen(id)
    id = tonumber(id)
    if not id then return end
    down[id] = { at = GetGameTimer(), treated = false }
    tell(id, down[id], delay())
    watch()
end
AddEventHandler('zex:playerDied', fallen)
AddEventHandler('zex:playerRevived', function(id) down[tonumber(id) or 0] = nil end)

RegisterNetEvent('ngrp_secours:askDown', function()
    local src = source
    if down[src] then tell(src, down[src], delay()) elseif ZEX.IsDead(src) then fallen(src) end
end, { debit = 2 })

-- Se réveiller seul, une fois le délai passé : à l'hôpital le plus proche, sinon sur place.
RegisterNetEvent('ngrp_secours:wake', function()
    local src = source
    local d = down[src]
    if not d or not ZEX.IsDead(src) or Secours.IsTreated(src) then return end
    if (GetGameTimer() - d.at) / 1000 < delay() - 0.5 then return end
    local h = Secours.Nearest('hopital', ZEX.GetPlayerCoords(src))
    local place = h and { x = h.x, y = h.y, z = h.z, h = h.h or 0.0 } or nil
    if ZEX.Revive(src, place, (h and Config.Death.HospitalHealth or Config.Death.SpotHealth) * 2) and h then ZEX.LeaveInstance(src) end
end, { debit = 2 })

RegisterNetEvent('ngrp_secours:callRescue', function(street)
    local src = source
    local d, p = down[src], ZEX.GetPlayer(src)
    if not d or not p or d.called or not ZEX.IsDead(src) then return end
    if Secours.OnDuty() == 0 then return ZEX.Notify(src, 'Aucun secouriste n\'est en service.', 'info') end
    local c = ZEX.GetPlayerCoords(src)
    local ok, sent = pcall(function()
        return exports.ngrp_neo:addCall({
            kind = 'malaise', number = '15', to = { 'ambulance', 'pompier' }, title = 'Personne à terre', urgent = true,
            info = 'Une personne inconsciente a besoin de secours.', street = type(street) == 'string' and street or nil,
            pos = c and { x = c.x, y = c.y, z = c.z } or nil,
        })
    end)
    if not ok or not sent then return ZEX.Notify(src, 'L\'appel n\'est pas passé. Réessayez.', 'error') end
    d.called = true
    tell(src, d, delay())
end, { debit = 2 })

AddEventHandler('playerDropped', function()
    local src = source
    down[src], working[src] = nil, nil
end)

-- Demandes de la fenêtre ----------------------------------------------------------------------
local busy = {}
ZEX.RegisterServerCallback('ngrp_secours:api', function(src, action, data)
    local run = type(action) == 'string' and Secours.Actions[action]
    if not Secours.Ready then return Secours.Fail('Les secours démarrent encore.') end
    if not run or type(data) ~= 'table' or not ZEX.GetPlayer(src) then return Secours.Fail('Action impossible.') end
    if busy[src] then return Secours.Fail('Une action est déjà en cours.') end
    busy[src] = true
    local ok, result = pcall(run, src, data)
    busy[src] = nil
    if not ok then
        print(('^1[ngrp_secours] %s : %s^7'):format(action, tostring(result)))
        return Secours.Fail('Erreur du script (voir la console).')
    end
    return result
end)

for name, item in pairs(Config.Items) do ZEX.RegisterItem(name, item) end

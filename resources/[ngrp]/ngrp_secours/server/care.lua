-- Le bilan d'un patient et les soins.
local A = Secours.Actions
local CAUSES = { shot = 'Plaie par arme à feu', fall = 'Chute' }

local function nearestPatient(src)
    local me, best, closest = ZEX.GetPlayerCoords(src), nil, Config.CareDistance
    if not me then return nil end
    for _, p in ipairs(ZEX.GetPlayers()) do
        if p.source ~= src then
            local d = Secours.Distance(p.source, me)
            if d <= closest then best, closest = p.source, d end
        end
    end
    return best
end

local function patient(src, id)
    id = math.tointeger(tonumber(id) or 0)
    if not id or id == src or not ZEX.GetPlayer(id) or not ZEX.SameInstance(src, id) then return nil end
    local at = ZEX.GetPlayerCoords(id)
    return at and Secours.Distance(src, at) <= Config.CareDistance and id or nil
end

local function healthOf(id)
    if ZEX.IsDead(id) then return 0 end
    local ok, value = ZEX.AwaitClientCallback(id, 'ngrp_secours:health')
    value = ok and tonumber(value)
    return value and math.max(1, math.min(100, math.floor(value))) or nil
end

local function atHospital(id)
    local _, d = Secours.Nearest('hopital', ZEX.GetPlayerCoords(id))
    return d <= Config.HospitalDistance
end

-- Pourquoi ce soin n'est pas possible maintenant ; nil : il l'est.
local function refusal(p, care, id, isDown, health)
    if not Config.Allowed(care.jobs, p.job) then return p.job.name == 'pompier' and 'Réservé au SAMU' or 'Réservé aux infirmiers et médecins' end
    if care.down == true and not isDown then return 'Le patient est conscient' end
    if care.down == false and isDown then return 'Relevez d\'abord le patient' end
    if care.hospital and not atHospital(id) then return 'Amenez le patient à l\'hôpital' end
    if not isDown and health and health >= 100 then return 'Le patient va bien' end
    if care.item and p.getItemCount(care.item) < 1 then return 'Matériel manquant' end
end

local function report(src, p, id)
    local isDown, health = ZEX.IsDead(id) == true, healthOf(id)
    local death, list, items = isDown and ZEX.GetDeath(id) or nil, {}, ZEX.GetItems() or {}
    for _, care in ipairs(Config.Care) do
        -- On ne montre que ce qui a un sens pour l'état du patient.
        if care.down == nil or care.down == isDown then
            local def = care.item and items[care.item]
            list[#list + 1] = {
                id = care.id, label = care.label, seconds = care.seconds, why = refusal(p, care, id, isDown, health),
                item = def and def.label or nil, count = care.item and p.getItemCount(care.item) or nil,
            }
        end
    end
    local job = Config.Jobs[p.job.name]
    return {
        type = 'care', id = id, service = job.label, color = job.color, down = isDown, health = health,
        since = death and death.seconds or nil, cause = isDown and (death and CAUSES[death.cause] or 'Origine inconnue') or nil,
        treated = Secours.IsTreated(id), care = list,
    }
end

function A.examine(src, data)
    local p = Secours.Agent(src)
    if not p then return Secours.Fail('Réservé aux secours en service.') end
    local id = data.id and patient(src, data.id) or not data.id and patient(src, nearestPatient(src))
    if not id then return Secours.Fail('Aucun patient à côté de vous.') end
    return Secours.Done(nil, report(src, p, id))
end

function A.care(src, data)
    local p, id, care = Secours.Agent(src), nil, nil
    if not p then return Secours.Fail('Réservé aux secours en service.') end
    for _, c in ipairs(Config.Care) do if c.id == data.care then care = c end end
    if not care then return Secours.Fail('Soin inconnu.') end
    id = patient(src, data.id)
    if not id then return Secours.Fail('Le patient est trop loin.') end
    local isDown = ZEX.IsDead(id) == true
    local why = refusal(p, care, id, isDown, healthOf(id))
    if why then return Secours.Fail(why .. '.') end

    local held = false
    local result = Secours.Work(src, {
        label = care.label, seconds = care.seconds, patient = id,
        check = function()
            if not patient(src, id) then return 'Le patient est trop loin.' end
            if (ZEX.IsDead(id) == true) ~= isDown then return 'L\'état du patient a changé.' end
        end,
        stopped = function() if held then ZEX.HoldDeath(id, 0) end end,
        finish = function()
            p = Secours.Agent(src)
            if not p then return nil, 'Vous n\'êtes plus en service.' end
            local no = refusal(p, care, id, isDown)
            if no then return nil, no .. '.' end
            if care.item and not care.keep and not p.removeItem(care.item, 1) then return nil, 'Matériel manquant.' end
            local ok
            if isDown then ok = ZEX.Revive(id, nil, care.health * 2) == true else ok = Secours.Heal(id, care.health) end
            if not ok then
                if care.item and not care.keep then p.addItem(care.item, 1) end   -- rien n'a été fait : le matériel est rendu
                return nil, 'Le soin n\'a pas marché. Réessayez.'
            end
            ZEX.Notify(id, isDown and 'Les secours vous ont réanimé.' or 'Vous avez été soigné.', 'success')
            return care.hospital and 'Patient admis et soigné.' or isDown and 'Le patient reprend conscience.' or 'Soin terminé.'
        end,
    })
    if result.ok then
        if isDown then held = ZEX.HoldDeath(id, care.seconds + 3) == true end
        if not isDown then ZEX.Notify(id, 'Un secouriste s\'occupe de vous. Restez immobile.', 'info') end
    end
    return result
end

-- L'accueil de l'hôpital : seul, si personne n'est en service.
function A.selfCare(src, data)
    local p, h = ZEX.GetPlayer(src), Secours.Points[math.tointeger(tonumber(data.point) or 0) or 0]
    if not h or h.kind ~= 'hopital' or Secours.Distance(src, h) > Config.PointDistance + 2.5 then return Secours.Fail('Présentez-vous à l\'accueil.') end
    if ZEX.IsDead(src) then return Secours.Fail('Action impossible.') end
    if Secours.OnDuty() > 0 then return Secours.Fail('Des secouristes sont en service : appelez le 15.') end
    if (healthOf(src) or 0) >= 100 then return Secours.Fail('Vous êtes en pleine forme.') end
    local price = Config.SelfCare.price
    local account = p.getAccountMoney('bank') >= price and 'bank' or p.getAccountMoney('money') >= price and 'money'
    if price > 0 and not account then return Secours.Fail(('Les soins coûtent %d €.'):format(price)) end
    return Secours.Work(src, {
        label = 'Soins en cours', seconds = Config.SelfCare.seconds, patient = src,
        finish = function()
            if price > 0 and not p.removeAccountMoney(account, price, 'Soins à l\'hôpital') then return nil, ('Les soins coûtent %d €.'):format(price) end
            if not Secours.Heal(src, 100) then
                if price > 0 then p.addAccountMoney(account, price, 'Remboursement : soins') end
                return nil, 'Le soin n\'a pas marché. Vous êtes remboursé.'
            end
            return ('Vous êtes soigné : %d €.'):format(price)
        end,
    })
end

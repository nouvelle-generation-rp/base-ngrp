-- Le travail sur un véhicule : diagnostic, réparations, lavage, ouverture, remorquage et préparation.
local A = Mecano.Actions
local repairs, services = {}, {}
for _, r in ipairs(Config.Repairs) do repairs[r.id] = r end
for _, s in ipairs(Config.Services) do services[s.id] = s end

local function percent(v) return math.floor(math.max(0, math.min(1, v)) * 100 + 0.5) end

-- Pourquoi cette réparation n'est pas possible, ou nil.
local function refused(p, r, shop, plate)
    if not r.anywhere and not shop then return 'Seulement à l\'atelier' end
    if r.only == 'route' and shop then return 'Inutile à l\'atelier' end
    if r.wear and r.wear ~= 'tout' and not plate then return 'Véhicule sans carnet d\'entretien' end
    if p.getItemCount(r.item) < (r.amount or 1) then return 'Il vous manque cet objet' end
end

local function ui(src, id, v, body)
    local p, company, job = Mecano.Agent(src)
    if not p then return nil end
    local shop, plate = Mecano.InWorkshop(src, job.name), Mecano.Plate(v)
    local car = plate and Mecano.Car(plate)
    local d = { type = 'vehicle', id = id, company = company.label, plate = plate, shop = shop, engine = v.engineHealth and percent(v.engineHealth), body = body, repairs = {}, services = {} }
    if car and shop then
        d.wear = {}
        for _, part in ipairs(Config.Wear.parts) do d.wear[#d.wear + 1] = { label = part.label, value = math.floor(car[part.id] + 0.5) } end
    end
    for _, r in ipairs(Config.Repairs) do
        if (shop and r.only ~= 'route') or (not shop and r.anywhere) then
            d.repairs[#d.repairs + 1] = { id = r.id, label = r.label, item = Mecano.ItemLabel(r.item), need = r.amount or 1, count = p.getItemCount(r.item),
                seconds = r.seconds, why = refused(p, r, shop, plate) }
        end
    end
    for _, s in ipairs(Config.Services) do
        if (job.grade or 0) >= (Config.Grades[s.grade] or 0) then d.services[#d.services + 1] = { id = s.id, label = s.label, seconds = s.seconds, sure = s.sure } end
    end
    if car and shop then
        local nextLevel = Config.Tuning.levels[car.tune + 1]
        d.tune = { level = car.tune, max = #Config.Tuning.levels }
        if nextLevel then
            d.tune.label, d.tune.price, d.tune.gain = nextLevel.label, nextLevel.price, math.floor((nextLevel.power - 1) * 100 + 0.5)
            d.tune.locked = (job.grade or 0) < Config.Grades.tune
        end
    end
    return d
end

function A.vehicle(src, data)
    local p, why = Mecano.Agent(src)
    if not p then return Mecano.Fail(why) end
    local id, v = Mecano.Vehicle(src, data.id)
    if not id then return Mecano.Fail('Approchez-vous du véhicule.') end
    local body = Mecano.Whole(data.body, 0, 100)   -- lu par le jeu du mécano, seulement pour l'afficher
    return Mecano.Done(nil, ui(src, id, v, body))
end

-- Le véhicule doit rester là, à l'arrêt.
local function still(src, id)
    return function()
        local here, v = Mecano.Vehicle(src, id)
        if not here then return 'Le véhicule s\'est éloigné.' end
        if (tonumber(v.speed) or 0) > 1 then return 'Le véhicule roule.' end
    end
end

local function mend(id, v, r, plate)
    local before = v.engineHealth
    if r.body then
        -- ZexM répare tout d'un coup : le moteur reprend son état si seul la carrosserie est refaite.
        if not ZEX.RepairVehicle(id) then return false end
        if not r.engine and before and ZexM.SetVehicleEngineHealth then ZexM.SetVehicleEngineHealth(id, before) end
    elseif r.engine then
        if not ZexM.SetVehicleEngineHealth or not ZexM.SetVehicleEngineHealth(id, math.max(r.engine, before or 0)) then return false end
    end
    if r.wear and plate then
        local car = Mecano.Car(plate)
        for _, part in ipairs(Config.Wear.parts) do
            if r.wear == 'tout' or r.wear == part.id then car[part.id] = 100.0 end
        end
        Mecano.SaveCar(plate, car)
        Mecano.Apply(id, v, car)
    end
    return true
end

function A.repair(src, data)
    local r = type(data.what) == 'string' and repairs[data.what]
    if not r then return Mecano.Fail('Réparation inconnue.') end
    local p, why, job = Mecano.Agent(src)
    if not p then return Mecano.Fail(why) end
    local id, v = Mecano.Vehicle(src, data.id)
    if not id then return Mecano.Fail('Approchez-vous du véhicule.') end
    local no = still(src, id)() or refused(p, r, Mecano.InWorkshop(src, job.name), Mecano.Plate(v))
    if no then return Mecano.Fail(no) end
    if r.only == 'route' and (v.engineHealth or 1) >= r.engine then return Mecano.Fail('Ce moteur peut déjà rouler jusqu\'à l\'atelier.') end
    return Mecano.Work(src, {
        label = r.label, seconds = r.seconds, vehicle = id, check = still(src, id),
        finish = function()
            local here, now = Mecano.Vehicle(src, id)
            local agent, _, his = Mecano.Agent(src)
            if not here or not agent or his.name ~= job.name then return nil, 'Travail interrompu.' end
            local plate = Mecano.Plate(now)
            local not_now = refused(agent, r, Mecano.InWorkshop(src, job.name), plate)
            if not_now then return nil, not_now end
            local amount = r.amount or 1
            if not r.keep and not agent.removeItem(r.item, amount) then return nil, 'L\'objet n\'a pas pu être utilisé.' end
            if not mend(id, now, r, plate) then
                if not r.keep then agent.addItem(r.item, amount) end
                return nil, 'La réparation n\'a pas pris. Réessayez.'
            end
            Mecano.Log(job.name, Mecano.Name(src), 'reparation', ('%s, %s'):format(r.label, plate or 'véhicule non enregistré'))
            return r.label .. ' : terminé.'
        end,
    })
end

local SERVICE = {
    laver = function(_, id) return ZexM.CleanVehicle and ZexM.CleanVehicle(id) and 'Véhicule lavé.' end,
    ouvrir = function(_, id) return ZexM.SetVehicleLock and ZexM.SetVehicleLock(id, 1) and 'Portes ouvertes.' end,
    remorquer = function(_, id)
        local ok, r = pcall(function() return exports.ngrp_garage:towVehicle(id) end)
        if not ok or type(r) ~= 'table' then return nil, 'Le garage ne répond pas.' end
        return r.ok and r.text or nil, r.text
    end,
}

function A.service(src, data)
    local s = type(data.what) == 'string' and services[data.what]
    if not s or not SERVICE[s.id] then return Mecano.Fail('Action inconnue.') end
    local p, why, job = Mecano.Agent(src, s.grade)
    if not p then return Mecano.Fail(why) end
    local id, v = Mecano.Vehicle(src, data.id)
    if not id then return Mecano.Fail('Approchez-vous du véhicule.') end
    local no = still(src, id)()
    if no then return Mecano.Fail(no) end
    if s.id == 'remorquer' and next(ZexM.GetVehicleOccupants and ZexM.GetVehicleOccupants(id) or {}) then return Mecano.Fail('Faites d\'abord descendre les occupants.') end
    return Mecano.Work(src, {
        label = s.label, seconds = s.seconds, vehicle = id, check = still(src, id),
        finish = function()
            if not Mecano.Agent(src, s.grade) then return nil, 'Travail interrompu.' end
            local plate = Mecano.Plate(v)
            local text, reason = SERVICE[s.id](src, id)
            if not text then return nil, reason end
            if s.id ~= 'laver' then Mecano.Log(job.name, Mecano.Name(src), s.id, ('%s, %s'):format(s.label, plate or 'véhicule non enregistré')) end
            return text
        end,
    })
end

-- La préparation : le propriétaire est là, accepte et paie ; ensuite le mécano travaille.
local tuning = {}   -- plaque → vrai pendant la demande et le travail

local function startTuning(src, id, plate, level, job)
    local L = Config.Tuning.levels[level]
    local result = Mecano.Work(src, {
        label = L.label, seconds = Config.Tuning.seconds, vehicle = id, check = still(src, id),
        finish = function()
            local here, v = Mecano.Vehicle(src, id)
            local car = Mecano.Car(plate)
            local _, owner = ZEX.GetVehicleOwner(plate)
            if not here or Mecano.Plate(v) ~= plate or car.tune ~= level - 1 or not Mecano.Agent(src, 'tune') then return nil, 'Travail interrompu.' end
            if not owner then return nil, 'Le propriétaire est parti.' end
            local ok, share = Mecano.Charge(owner, src, job, L.price, 'préparation ' .. plate)
            if not ok then return nil, share end
            car.tune = level
            Mecano.SaveCar(plate, car)
            Mecano.Apply(id, v, car)
            Mecano.Log(job, Mecano.Name(src), 'preparation', ('%s, %s'):format(L.label, plate), L.price)
            if owner ~= src then ZEX.Notify(owner, ('%s posée : %s payés.'):format(L.label, Mecano.Money(L.price)), 'success') end
            return ('%s posée. Votre part : %s.'):format(L.label, Mecano.Money(share))
        end,
    })
    if not result.ok then return result end
    SetTimeout((Config.Tuning.seconds + 2) * 1000, function() tuning[plate] = nil end)
    return result
end

function A.tune(src, data)
    local p, why, job = Mecano.Agent(src, 'tune')
    if not p then return Mecano.Fail(why) end
    local id, v = Mecano.Vehicle(src, data.id)
    if not id then return Mecano.Fail('Approchez-vous du véhicule.') end
    if not Mecano.InWorkshop(src, job.name) then return Mecano.Fail('Seulement à l\'atelier.') end
    local plate = Mecano.Plate(v)
    if not plate then return Mecano.Fail('Ce véhicule n\'est à personne.') end
    local level = Mecano.Car(plate).tune + 1
    local L = Config.Tuning.levels[level]
    if not L then return Mecano.Fail('Ce moteur est déjà au maximum.') end
    local _, owner = ZEX.GetVehicleOwner(plate)
    if not owner or owner ~= src and not Mecano.Near(src, owner, Config.Tuning.distance) then return Mecano.Fail('Le propriétaire doit être à côté de vous.') end
    if tuning[plate] then return Mecano.Fail('Une demande est déjà en cours pour ce véhicule.') end
    tuning[plate] = true
    if owner == src then
        local r = startTuning(src, id, plate, level, job.name)
        if not r.ok then tuning[plate] = nil end
        return r
    end
    CreateThread(function()
        local yes = Mecano.Ask(owner, { title = L.label, text = ('Véhicule %s, à payer par votre banque.'):format(plate), amount = L.price, from = Mecano.Name(src), yes = 'Accepter et payer', no = 'Refuser' })
        local r
        if yes == nil then r = Mecano.Fail('Ce client répond déjà à une autre demande.')
        elseif not yes then r = Mecano.Fail('Le propriétaire a refusé.')
        elseif not Mecano.Vehicle(src, id) or not Mecano.Agent(src, 'tune') then r = Mecano.Fail('Vous êtes trop loin du véhicule.')
        else r = startTuning(src, id, plate, level, job.name) end
        if not r.ok then
            tuning[plate] = nil
            ZEX.Notify(src, r.err, 'error')
        end
    end)
    return Mecano.Done('Demande envoyée au propriétaire.')
end

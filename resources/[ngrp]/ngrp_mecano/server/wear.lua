-- L'usure et la préparation des véhicules des joueurs. Tout est calculé ici : le jeu du joueur n'envoie rien.
-- ZexM oublie ces réglages quand un véhicule disparaît : ils sont remis dès qu'il roule de nouveau.
local C = Config.Wear
local plates = {}    -- clé du véhicule → { plate, at }
local cars = {}      -- plaque → { freins, huile, bougies, pneus, tune, dirty, seen }
local applied = {}   -- numéro du véhicule → { key, power, fragile } : ce que ce script a posé

-- La plaque enregistrée de ce véhicule, ou nil s'il n'est à personne. Une réponse vide est redemandée après une minute.
function Mecano.Plate(v)
    if not v or not v.key or v.key == '' then return nil end
    local known = plates[v.key]
    if known and (known.plate or GetGameTimer() - known.at < 60000) then return known.plate end
    local plate = MySQL.scalar.await('SELECT plate FROM zex_vehicles WHERE vehicle_key = ?', { v.key })
    plates[v.key] = { plate = plate or nil, at = GetGameTimer() }
    return plate or nil
end

function Mecano.Car(plate)
    if cars[plate] then return cars[plate] end
    local row = MySQL.single.await('SELECT freins, huile, bougies, pneus, tune FROM ngrp_mecano_vehicles WHERE plate = ?', { plate }) or {}
    if cars[plate] then return cars[plate] end   -- lu entre-temps par une autre demande
    local car = { tune = math.max(0, math.min(#Config.Tuning.levels, math.floor(tonumber(row.tune) or 0))), seen = true }
    for _, part in ipairs(C.parts) do car[part.id] = math.max(0.0, math.min(100.0, tonumber(row[part.id]) or 100.0)) end
    cars[plate] = car
    return car
end

local function targets(car)
    local power, fragile = 1.0, 1.0
    for _, part in ipairs(C.parts) do
        local worn = 1 - car[part.id] / 100
        if part.power then power = math.min(power, 1 - (1 - part.power) * worn) end
        if part.fragile then fragile = math.max(fragile, 1 + (part.fragile - 1) * worn) end
    end
    local level = Config.Tuning.levels[car.tune]
    return math.max(0.1, math.min(2.0, power * (level and level.power or 1))), math.min(10.0, fragile)
end

-- Pose sur le véhicule ce que donnent son usure et sa préparation, seulement si cela change.
function Mecano.Apply(id, v, car)
    local power, fragile = targets(car)
    local now = applied[id]
    if not now or now.key ~= v.key then now = { key = v.key, power = 1.0, fragile = 1.0 } end
    local function set(f, name, value)
        if not f or math.abs(now[name] - value) < 0.01 then return end
        if f(id, value) then now[name] = value end
    end
    set(ZexM.SetVehicleSpeedMultiplier, 'power', power)
    set(ZexM.SetVehicleEngineFragility, 'fragile', fragile)
    applied[id] = now
end

local function save(plate, car)
    car.dirty = nil
    MySQL.insert([[INSERT INTO ngrp_mecano_vehicles (plate, freins, huile, bougies, pneus, tune) VALUES (?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE freins = VALUES(freins), huile = VALUES(huile), bougies = VALUES(bougies), pneus = VALUES(pneus), tune = VALUES(tune)]],
        { plate, car.freins, car.huile, car.bougies, car.pneus, car.tune })
end
Mecano.SaveCar = save

local function drive(id, v, driver)
    local plate = Mecano.Plate(v)
    if not plate then return end
    local car = Mecano.Car(plate)
    car.seen = true
    local kmh = (tonumber(v.speed) or 0) * 3.6
    if kmh >= 5 then
        local faster = math.min(2.5, 0.5 + kmh / 80)
        for _, part in ipairs(C.parts) do
            local before = car[part.id]
            local after = math.max(0.0, before - part.rate * faster)
            car[part.id] = after
            if before >= C.critical and after < C.critical then ZEX.Notify(driver, ('%s : à changer d\'urgence, voyez un mécano.'):format(part.label), 'error')
            elseif before >= C.warn and after < C.warn then ZEX.Notify(driver, ('%s : usure avancée, pensez à l\'entretien.'):format(part.label), 'info') end
        end
        car.dirty = true
    end
    Mecano.Apply(id, v, car)
end

function Mecano.StartWear()
    if not ZexM.GetNetworkVehicles or not ZexM.GetVehicleOccupants then
        return print('^3[ngrp_mecano] cette version de ZexM ne donne pas les véhicules : pas d\'usure^7')
    end
    CreateThread(function()
        local turns = 0
        while true do
            Wait(C.every * 1000)
            local here, keys = {}, {}
            for _, v in pairs(ZexM.GetNetworkVehicles()) do
                here[v.id] = true
                if v.key then keys[v.key] = true end
                local driver = (ZexM.GetVehicleOccupants(v.id) or {})[0]
                if driver then
                    local ok, why = pcall(drive, v.id, v, driver)
                    if not ok then print(('^1[ngrp_mecano] usure : %s^7'):format(tostring(why))) end
                end
            end
            for id in pairs(applied) do if not here[id] then applied[id] = nil end end
            turns = turns + 1
            if turns * C.every >= 60 then
                turns = 0
                for plate, car in pairs(cars) do
                    if car.dirty then save(plate, car) elseif not car.seen then cars[plate] = nil end
                    car.seen = nil
                end
                for key in pairs(plates) do if not keys[key] then plates[key] = nil end end
            end
        end
    end)
end

-- Un véhicule vendu ou détruit pour de bon : son carnet disparaît. Entre deux joueurs, il suit la voiture.
AddEventHandler('zex:vehicleOwnerChanged', function(plate, new)
    if type(plate) ~= 'string' then return end
    for key, known in pairs(plates) do if not known.plate or known.plate == plate then plates[key] = nil end end
    if new ~= nil then return end
    cars[plate] = nil
    MySQL.query('DELETE FROM ngrp_mecano_vehicles WHERE plate = ?', { plate })
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for id in pairs(applied) do
        if ZexM.SetVehicleSpeedMultiplier then pcall(ZexM.SetVehicleSpeedMultiplier, id, 1.0) end
        if ZexM.SetVehicleEngineFragility then pcall(ZexM.SetVehicleEngineFragility, id, 1.0) end
    end
    for plate, car in pairs(cars) do if car.dirty then pcall(save, plate, car) end end
end)

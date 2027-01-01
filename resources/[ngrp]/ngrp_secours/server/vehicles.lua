-- Les pompiers et les véhicules : feu, désincarcération, batterie. Et l'exercice d'incendie du staff.
-- Le feu demande 6m_feu_script 1 dans config.cfg. ZexM n'a ni fumée ni particules pour l'instant.
local A = Secours.Actions
local cut = {}      -- véhicule → batterie coupée
local burning = {}  -- véhicule → heure où le staff l'a mis en feu
local MAX_EXERCISES = 5

local function vehicle(src, id, metres)
    id = math.tointeger(tonumber(id) or 0)
    local v = id and id > 0 and ZexM.GetNetworkVehicle and ZexM.GetNetworkVehicle(id)
    if not v or Secours.Distance(src, v) > (metres or Config.VehicleDistance) then return nil end
    return id, v
end

local function putOut(id, v)
    -- false : la fonction est éteinte ou a refusé.
    local function try(f, ...)
        if not f then return false end
        local ok, r = pcall(f, ...)
        return ok and r ~= false
    end
    local a = try(ZexM.StopEntityFire, id)
    local b = try(ZexM.StopFireInRange, v.x + 0.0, v.y + 0.0, v.z + 0.0, Config.FireRadius)
    burning[id] = nil
    return a or b
end

local FINISH = {
    eteindre = function(id, v)
        if not putOut(id, v) then return nil, 'Le feu ne peut pas être éteint sur ce serveur.' end
        return 'Feu éteint.'
    end,
    desincarcerer = function(id)
        if not ZexM.SetVehicleLock or not ZexM.SetVehicleLock(id, 1) then return nil, 'Les portes résistent. Réessayez.' end
        if ZexM.SetVehicleDoor then
            for door = 0, 3 do pcall(ZexM.SetVehicleDoor, id, door, true) end
        end
        return 'Véhicule ouvert : les occupants sont dégagés.'
    end,
    securiser = function(id)
        if not ZEX.SetEngineBlocked(id, 'secours', true) then return nil, 'La batterie est inaccessible.' end
        cut[id] = true
        return 'Batterie coupée : le véhicule ne démarre plus.'
    end,
    rebrancher = function(id)
        ZEX.SetEngineBlocked(id, 'secours', false)
        cut[id] = nil
        return 'Batterie rebranchée.'
    end,
}

function A.vehicle(src, data)
    local act = type(data.act) == 'string' and Config.Vehicle[data.act]
    if not act or not FINISH[data.act] then return Secours.Fail('Action inconnue.') end
    local p = Secours.Agent(src)
    if not p or p.job.name ~= Config.VehicleJob then return Secours.Fail('Réservé aux pompiers en service.') end
    local id = vehicle(src, data.id)
    if not id then return Secours.Fail('Approchez-vous du véhicule.') end
    if act.item and p.getItemCount(act.item) < 1 then
        return Secours.Fail(('Il vous faut : %s.'):format((Config.Items[act.item] or {}).label or act.item))
    end
    if data.act == 'securiser' and cut[id] then return Secours.Fail('La batterie est déjà coupée.') end
    if data.act == 'rebrancher' and not cut[id] then return Secours.Fail('La batterie n\'est pas coupée.') end
    return Secours.Work(src, {
        label = act.label, seconds = act.seconds,
        check = function() if not vehicle(src, id) then return 'Le véhicule s\'est éloigné.' end end,
        finish = function()
            local now, v = vehicle(src, id)
            local agent = Secours.Agent(src)
            if not now or not agent or act.item and agent.getItemCount(act.item) < 1 then return nil, 'Intervention interrompue.' end
            return FINISH[data.act](id, v)
        end,
    })
end

-- /incendie : le staff met le feu au véhicule vide le plus proche, et les pompiers sont appelés.
function A.exercise(src, data)
    if not Secours.IsAdmin(src) then return Secours.Fail('Réservé au staff.') end
    local id, v = vehicle(src, data.id, 15.0)
    if not id then return Secours.Fail('Aucun véhicule à moins de 15 mètres.') end
    local occupants = ZexM.GetVehicleOccupants and ZexM.GetVehicleOccupants(id)
    if type(occupants) == 'table' and next(occupants) then return Secours.Fail('Ce véhicule est occupé.') end
    local n = 0
    for other, at in pairs(burning) do
        if GetGameTimer() - at > 600000 then burning[other] = nil else n = n + 1 end
    end
    if n >= MAX_EXERCISES then return Secours.Fail('Trop de feux en cours.') end
    if not ZexM.StartEntityFire then return Secours.Fail('Cette version de ZexM ne sait pas allumer un feu.') end
    local ok, lit = pcall(ZexM.StartEntityFire, id)
    if not ok or lit == false then return Secours.Fail('Le feu ne prend pas : vérifiez 6m_feu_script dans config.cfg.') end
    burning[id] = GetGameTimer()
    pcall(function()
        exports.ngrp_neo:addCall({
            kind = 'feu', number = '18', to = { 'pompier' }, title = 'Véhicule en feu', urgent = true,
            info = 'Un véhicule brûle sur la voie publique.', street = type(data.street) == 'string' and data.street or nil,
            pos = { x = v.x, y = v.y, z = v.z },
        })
    end)
    return Secours.Done('Véhicule en feu : les pompiers sont prévenus.')
end

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for id in pairs(cut) do pcall(ZEX.SetEngineBlocked, id, 'secours', false) end
end)

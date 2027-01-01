-- Blips des joueurs (outil staff) : positions envoyées par le serveur toutes les 2 s

local blips = {}
local meta = {}   -- [id] = { name, veh } : on ne réécrit le nom / l'icône que s'ils changent

function AA.ClearBlips()
    for _, blip in pairs(blips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    blips = {}
    meta = {}
end

RegisterNetEvent('aa_admin:blips', function(list)
    if list == false then
        AA.ClearBlips()
        return
    end
    if type(list) ~= 'table' or not (StaffTools and StaffTools.IsActive('blips')) then return end
    local me = GetPlayerServerId(PlayerId())
    local seen = {}
    for _, p in ipairs(list) do
        local id, x, y, z, heading, name, inVehicle = p[1], p[2], p[3], p[4], p[5], p[6], p[7]
        if id ~= me then
            seen[id] = true
            local blip = blips[id]
            if not blip or not DoesBlipExist(blip) then
                blip = AddBlipForCoord(x, y, z)
                SetBlipScale(blip, 0.8)
                SetBlipCategory(blip, 7)
                SetBlipAsShortRange(blip, false)
                ShowHeadingIndicatorOnBlip(blip, true)
                blips[id] = blip
                meta[id] = {}
            else
                SetBlipCoords(blip, x, y, z)
            end
            SetBlipRotation(blip, math.floor(heading))
            local m = meta[id]
            if m.veh ~= inVehicle then
                m.veh = inVehicle
                SetBlipSprite(blip, inVehicle and 225 or 1)
                SetBlipColour(blip, inVehicle and 38 or 0)
                ShowHeadingIndicatorOnBlip(blip, true)
                m.name = nil
            end
            if m.name ~= name then
                m.name = name
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName(('[%d] %s'):format(id, name or '?'))
                EndTextCommandSetBlipName(blip)
            end
        end
    end
    for id, blip in pairs(blips) do
        if not seen[id] then
            if DoesBlipExist(blip) then RemoveBlip(blip) end
            blips[id] = nil
            meta[id] = nil
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then AA.ClearBlips() end
end)

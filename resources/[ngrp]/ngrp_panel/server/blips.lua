-- Blips des joueurs pour le staff + noms pour les tags. Rien ne tourne si personne ne s'en sert.

local subscribers = {}
local running = false

local function snapshot()
    local list = {}
    for src, p in pairs(AAAdmin.Players) do
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then
            local c = GetEntityCoords(ped)
            local veh = GetVehiclePedIsIn(ped, false)
            list[#list + 1] = {
                src, math.floor(c.x * 10) / 10, math.floor(c.y * 10) / 10, math.floor(c.z),
                math.floor(GetEntityHeading(ped)), p.name, veh ~= 0,
            }
        end
    end
    return list
end

local function loop()
    if running then return end
    running = true
    CreateThread(function()
        while next(subscribers) do
            local data = snapshot()
            for src in pairs(subscribers) do
                if AAAdmin.Players[src] and AAAdmin.Can(src, 'self_blips') then
                    TriggerClientEvent('aa_admin:blips', src, data)
                else
                    subscribers[src] = nil
                    TriggerClientEvent('aa_admin:blips', src, false)
                end
            end
            Wait(Config.Blips.interval or 2000)
        end
        running = false
    end)
end

AAAdmin.Rpc('blips.toggle', { perm = 'self_blips', cooldown = 500 }, function(src, data)
    if data.enabled then
        subscribers[src] = true
        loop()
    else
        subscribers[src] = nil
    end
    AAAdmin.Log(src, 'self_blips', nil, nil, { actif = data.enabled == true })
    return true
end)

AAAdmin.On('playerDropped', function(src) subscribers[src] = nil end)
AAAdmin.On('dutyChanged', function(src, state)
    if not state and subscribers[src] then
        subscribers[src] = nil
        TriggerClientEvent('aa_admin:blips', src, false)
    end
end)

--- Noms RP, métier et rang de chaque joueur pour les tags (le client garde ça 10 s)
AAAdmin.Rpc('tags.data', { perm = 'staff_player_tags', duty = false, cooldown = 2000 }, function()
    local map = {}
    for src, p in pairs(AAAdmin.Players) do
        local _, level = AAAdmin.GetRank(src)
        map[tostring(src)] = { n = p.name, j = p.job and p.job.label or '', s = level > 0 and AAAdmin.Duty[src] == true }
    end
    return map
end)

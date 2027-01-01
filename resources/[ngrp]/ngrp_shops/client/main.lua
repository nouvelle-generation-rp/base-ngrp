-- NGRP Magasins : points au comptoir, carte et fenêtre.
local shops, points, blips = {}, {}, {}
local opened, working = false, false

local function api(action, data)
    return ZEX.AwaitServerCallback('ngrp_shops:api', action, data or {}) or { ok = false, err = 'Le magasin ne répond pas.' }
end

local function say(r)
    if not r.ok then return ZEX.Notify(r.err or 'Action impossible.', 'error') end
    if r.msg then ZEX.Notify(r.msg, 'success') end
end

local function close()
    if not opened then return end
    opened = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'hide' })
end

local function request(action, data)
    if opened or working then return end
    working = true
    CreateThread(function()
        local r = api(action, data)
        working = false
        if not r.ok then return say(r) end
        opened = true
        SetNuiFocus(true, true)
        SendNUIMessage(r.ui)
    end)
end

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    close()
end)

RegisterNUICallback('api', function(body, cb)
    CreateThread(function()
        local r = api(body.action, body.data)
        cb(r)
        say(r)
    end)
end)

-- Staff : créer et régler les magasins.
RegisterCommand('magasin', function() request('admin', { op = 'list' }) end, false)

local function blip(s)
    if not s.blip or not AddBlipForCoord then return end
    local b = AddBlipForCoord(s.x, s.y, s.z)
    pcall(function()
        SetBlipColour(b, Config.Blip.colour)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(s.label)
        EndTextCommandSetBlipName(b)
    end)
    blips[#blips + 1] = b
end

local function clear()
    for _, id in ipairs(points) do ZEX.RemovePoint(id) end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    points, blips = {}, {}
end

RegisterNetEvent('ngrp_shops:list', function(list)
    clear()
    shops = list or {}
    for _, s in ipairs(shops) do
        points[#points + 1] = ZEX.AddPoint({ coords = vector3(s.x, s.y, s.z), text = s.label .. ' : Acheter', icon = 'bag',
            distance = Config.AccessDistance, action = function() request('open', { shop = s.id }) end })
        blip(s)
    end
end)

CreateThread(function()
    Wait(1500)
    TriggerServerEvent('ngrp_shops:ready')
end)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    clear()
end)

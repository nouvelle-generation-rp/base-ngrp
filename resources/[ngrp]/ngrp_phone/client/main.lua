-- Le téléphone côté joueur : sortir et ranger, appels au serveur.

local isOpen, inCall = false, false
local waiting, last = {}, 0

-- Dit à ZexM que ce script tient le téléphone.
if ZexM.HoldPhone then ZexM.HoldPhone(false) end

local function hand(on)
    if ZexM.HoldPhone then pcall(ZexM.HoldPhone, on) end
end

RegisterNetEvent('ngrp_phone:answer', function(id, result)
    local answer = waiting[id]
    if not answer then return end
    waiting[id] = nil
    answer:resolve({ result })
end)

local function ask(name, data)
    last = last + 1
    local id, answer = last, promise.new()
    waiting[id] = answer
    SetTimeout(10000, function()
        if waiting[id] then waiting[id] = nil answer:resolve({}) end
    end)
    TriggerServerEvent('ngrp_phone:call', id, name, data or {})
    return Citizen.Await(answer)[1]
end

local function clock()
    local ok, time = pcall(function() return ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()) end)
    return ok and time or ''
end

local function close()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    hand(false)
end

local opening = false
local function open(view)
    if isOpen or opening or IsPauseMenuActive() or IsEntityDead(PlayerPedId()) then return end
    opening = true
    local boot = ask('boot')
    opening = false
    if not boot then return end
    isOpen = true
    hand(true)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', boot = boot, time = clock(), view = view, camera = false, photos = {} })   -- Photo et Galerie : la page est prête, la partie jeu reste à écrire
    CreateThread(function()
        while isOpen do
            Wait(500)
            if IsPauseMenuActive() or IsEntityDead(PlayerPedId()) then close() break end
            SendNUIMessage({ action = 'time', time = clock() })
        end
    end)
end

RegisterCommand(Config.Command, function()
    CreateThread(function()
        if isOpen then close() else open() end
    end)
end, false)
RegisterKeyMapping(Config.Command, 'Téléphone', 'keyboard', Config.Key)
if ZexM.SetKeyMappingPadButton then ZexM.SetKeyMappingPadButton(Config.Command, 'DPAD_UP') end

RegisterNetEvent('ngrp_phone:message', function(message)
    SendNUIMessage({ action = 'message', message = message })
end)

RegisterNetEvent('ngrp_phone:state', function(call)
    inCall = call.state ~= 'ended'
    SendNUIMessage({ action = 'call', call = call })
    if not inCall then return end
    CreateThread(function()   -- on ne téléphone pas mort
        while inCall do
            Wait(500)
            if IsEntityDead(PlayerPedId()) then
                inCall = false
                ask('call.end')
            end
        end
    end)
end)

RegisterNUICallback('api', function(body, cb)
    local result = ask(body.name, body.data)
    if result == nil then result = false end
    cb(result)
end)

RegisterNUICallback('close', function(_, cb) cb({ ok = true }) close() end)

RegisterNUICallback('fines', function(_, cb)
    cb({ ok = true })
    close()
    TriggerEvent('ngrp_neo:fines')
end)

-- 15, 17, 18, 112, 114 : ngrp_neo transmet l'appel et prévient le joueur.
RegisterNUICallback('emergency', function(data, cb)
    if GetResourceState('ngrp_neo') ~= 'started' then return cb({ ok = false, error = 'Service indisponible' }) end
    TriggerEvent('ngrp_neo:emergency', tostring(data.number or ''), tostring(data.text or ''))
    cb({ ok = true })
end)


AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocus(false, false) hand(false) end
end)

exports('open', function() CreateThread(open) end)
exports('close', close)
exports('isOpen', function() return isOpen end)

-- L'écran « à terre ». Il remplace zex_death (Config.Resources.Death de zexframework).
-- ZEX garde le joueur au sol ; ici on montre le temps et on lit la touche E. Le serveur décide.
local KEY = 38   -- E
local info         -- ce que le serveur a dit : { left, rescue, called, treated, hospital } ; nil : pas encore
local endsAt = 0   -- quand on peut se réveiller
local shown, ready = false, false

RegisterNUICallback('ready', function(_, cb)
    cb('ok')
    ready = true
end)

-- Ce que fait la touche E maintenant.
local function choice()
    if not info or info.treated then return nil end
    if GetGameTimer() >= endsAt then return 'wake' end
    if (info.rescue or 0) > 0 and not info.called then return 'call' end
end

local function paint()
    SendNUIMessage({
        type = 'death', left = info and math.max(0, math.ceil((endsAt - GetGameTimer()) / 1000)) or nil, choice = choice(),
        rescue = info and info.rescue or 0, called = info and info.called, treated = info and info.treated, hospital = info and info.hospital,
    })
end

local function hide()
    if not shown then return end
    shown, info = false, nil
    SendNUIMessage({ type = 'deathEnd' })
end

-- La touche n'est lue à chaque image que pendant que le joueur est à terre.
local function show()
    if shown then return end
    shown = true
    TriggerServerEvent('ngrp_secours:askDown')
    CreateThread(function()
        local nextPaint, asked = 0, 0
        while shown do
            local t = GetGameTimer()
            if t >= nextPaint then
                nextPaint = t + 1000
                paint()
            end
            if t - asked > 1000 and not IsNuiFocused() and IsControlJustPressed(0, KEY) then
                local what = choice()
                asked = t
                if what == 'wake' then TriggerServerEvent('ngrp_secours:wake')
                elseif what == 'call' then TriggerServerEvent('ngrp_secours:callRescue', Street()) end
            end
            Wait(0)
        end
    end)
end

RegisterNetEvent('ngrp_secours:down', function(d)
    info = d
    endsAt = GetGameTimer() + (tonumber(d.left) or 0) * 1000
    if shown then paint() end
end)

-- La page n'est pas prête : pas de CancelEvent, ZEX montre son petit texte.
AddEventHandler('zex:onDeathText', function()
    if not ready then return end
    show()
    CancelEvent()
end)
AddEventHandler('zex:onRespawn', hide)
AddEventHandler('onClientResourceStop', function(name)
    if name == 'zexframework' then hide() end
end)

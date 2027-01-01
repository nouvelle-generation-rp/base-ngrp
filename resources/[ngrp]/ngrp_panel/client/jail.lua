-- Prison staff côté joueur : téléportation, laisse autour de la cellule, temps restant

local jail
local jailRun = 0   -- change à chaque mise en prison : l'ancien décompte s'arrête

local function showTime()
    if not jail then return end
    local minutes = math.max(1, math.ceil(jail.remaining / 60))
    lib.showTextUI(('Prison staff · %d min restante(s)'):format(minutes), { position = 'right-center', icon = 'lock' })
end

local function toCell()
    if not jail then return end
    local c = jail.coords
    TriggerEvent('aa_admin:teleport', c.x, c.y, c.z, c.w, false)
end

RegisterNetEvent('aa_admin:jail', function(data)
    if type(data) ~= 'table' or not data.coords then return end
    local first = jail == nil
    jail = { coords = data.coords, radius = data.radius or 5.0, remaining = data.remaining or 0, reason = data.reason }
    toCell()
    TriggerEvent('ox_inventory:disarm', true)
    showTime()
    if not first then return end

    jailRun = jailRun + 1
    local run = jailRun
    CreateThread(function()
        local lastShown = GetGameTimer()
        while jail and run == jailRun do
            Wait(1000)
            if not jail or run ~= jailRun then break end
            jail.remaining = jail.remaining - 1
            local pos = GetEntityCoords(PlayerPedId())
            local c = jail.coords
            if #(pos - vec3(c.x, c.y, c.z)) > jail.radius then toCell() end
            if GetGameTimer() - lastShown > 10000 then
                lastShown = GetGameTimer()
                showTime()
            end
        end
    end)
end)

RegisterNetEvent('aa_admin:unjail', function(release)
    jail = nil
    lib.hideTextUI()
    if type(release) == 'table' then
        TriggerEvent('aa_admin:teleport', release.x, release.y, release.z, release.w, false)
    end
end)

exports('IsJailed', function() return jail ~= nil end)

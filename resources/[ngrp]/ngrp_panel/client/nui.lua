-- Pont interface ↔ jeu. Toutes les actions serveur passent par un seul callback « rpc ».

RegisterNUICallback('close', function(_, cb)
    AA.ClosePanel()
    cb({ ok = true })
end)

RegisterNUICallback('mode', function(data, cb)
    if AA.Panel.open and type(data) == 'table' and (data.mode == 'panel' or data.mode == 'quick') then
        if data.mode == 'panel' and not AA.Has('panel_open') then return cb({ ok = false }) end
        AA.Panel.mode = data.mode
    end
    cb({ ok = true })
end)

RegisterNUICallback('rpc', function(data, cb)
    if type(data) ~= 'table' or type(data.name) ~= 'string' then return cb({ ok = false, error = 'invalid' }) end
    cb(AA.Rpc(data.name, data.args))
end)

local function nearbyPlayers(radius)
    local list = {}
    local myPed = PlayerPedId()
    local myPos = GetEntityCoords(myPed)
    local me = PlayerId()
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= me then
            local ped = GetPlayerPed(player)
            local dist = #(myPos - GetEntityCoords(ped))
            if dist <= radius then
                list[#list + 1] = { id = GetPlayerServerId(player), name = GetPlayerName(player), dist = math.floor(dist + 0.5) }
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

local function snapshot()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local h = GetEntityHeading(ped)
    local street = GetStreetNameFromHashKey(GetStreetNameAtCoord(c.x, c.y, c.z))
    local zone = GetLabelText(GetNameOfZone(c.x, c.y, c.z))
    local veh = GetVehiclePedIsIn(ped, false)
    local data = {
        x = c.x, y = c.y, z = c.z, h = h, street = street, zone = zone,
        model = GetEntityModel(ped), interior = GetInteriorFromEntity(ped),
    }
    if veh ~= 0 then
        local model = GetEntityModel(veh)
        data.vehicle = {
            model = model, name = GetDisplayNameFromVehicleModel(model), plate = GetVehicleNumberPlateText(veh),
            engine = math.floor(GetVehicleEngineHealth(veh)), body = math.floor(GetVehicleBodyHealth(veh)),
        }
    end
    return data
end

-- Catalogue de tous les véhicules du serveur (jeu de base + véhicules ajoutés), calculé une seule fois
local vehicleCatalogue

local CLASS_LABELS = {
    [0] = 'Compactes', [1] = 'Berlines', [2] = 'SUV', [3] = 'Coupés', [4] = 'Muscle', [5] = 'Sportives classiques',
    [6] = 'Sportives', [7] = 'Super', [8] = 'Motos', [9] = 'Tout-terrain', [10] = 'Industriels', [11] = 'Utilitaires',
    [12] = 'Vans', [13] = 'Vélos', [14] = 'Bateaux', [15] = 'Hélicoptères', [16] = 'Avions', [17] = 'Service',
    [18] = 'Urgence', [19] = 'Militaires', [20] = 'Commerciaux', [21] = 'Trains', [22] = 'Open wheel',
}

local function buildCatalogue()
    if vehicleCatalogue then return vehicleCatalogue end
    local list = {}
    for _, model in ipairs(GetAllVehicleModels() or {}) do
        local name = tostring(model):lower()
        local hash = joaat(name)
        local display = GetDisplayNameFromVehicleModel(hash)
        local label = display and GetLabelText(display) or 'NULL'
        if not label or label == 'NULL' or label == '' then label = display ~= 'CARNOTFOUND' and display or name end
        local make = GetMakeNameFromVehicleModel(hash)
        local makeLabel = make and make ~= '' and GetLabelText(make) or nil
        if makeLabel == 'NULL' then makeLabel = nil end
        local class = GetVehicleClassFromName(hash)
        list[#list + 1] = { name = name, label = label, make = makeLabel, class = class, classLabel = CLASS_LABELS[class] or '?' }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    vehicleCatalogue = list
    return list
end

local ClientActions = {
    vehicleModels = function() return { ok = true, data = buildCatalogue() } end,
    tool = function(a) return StaffTools.Set(a.tool, a.enabled) end,
    tools = function() return { ok = true, data = StaffTools.States() } end,
    spectate = function(a)
        local r = AA.Rpc('player.spectate', { targetId = a.targetId })
        if r.ok then
            AA.ClosePanel()
            CreateThread(function()
                Wait(150)
                StartSpectate(r.data.targetId, r.data.targetName, r.data.coords)
            end)
        end
        return r
    end,
    -- Éditeur Handling (droits vérifiés dans client/handling.lua, enregistrement par le serveur)
    handlingInfo = function(a) return Handling.Info(a.defs == true) end,
    handlingPreview = function(a) return Handling.Preview(a.model, a.values) end,
    handlingReset = function() return Handling.Reset() end,
    waypoint = function()
        local blip = GetFirstBlipInfoId(8)
        if not DoesBlipExist(blip) then return { ok = false, error = 'no_waypoint' } end
        local c = GetBlipInfoIdCoord(blip)
        return AA.Rpc('self.teleport', { kind = 'waypoint', x = c.x, y = c.y })
    end,
    vehicleSpawn = function(a)
        local model = tostring(a.model or ''):lower()
        local hash = joaat(model)
        if model == '' or not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return { ok = false, error = 'invalid_model' } end
        local r = AA.Rpc('vehicle.spawn', { model = model })
        if not r.ok then return r end
        if a.close then AA.ClosePanel() end
        return Vehicle.Spawn(model)
    end,
    vehicleLocal = function(a) return Vehicle.Local(a.action, a.value) end,
    vehicleDelete = function() return Vehicle.Delete() end,
    vehicleGive = function(a) return Vehicle.Give(a) end,
    nearby = function(a) return { ok = true, data = nearbyPlayers(tonumber(a.radius) or 50.0) } end,
    snapshot = function() return { ok = true, data = snapshot() } end,
    copy = function(a)
        lib.setClipboard(tostring(a.text or ''))
        return { ok = true }
    end,
    setWaypoint = function(a)
        SetNewWaypoint(tonumber(a.x) or 0.0, tonumber(a.y) or 0.0)
        return { ok = true }
    end,
    -- Tenue staff
    outfitState = function() return { ok = true, data = { wearing = Outfit.IsWearing(), sex = Outfit.Sex() } } end,
    outfitToggle = function() return Outfit.Toggle() end,
    outfitRemove = function() return Outfit.Remove() end,
    outfitCapture = function()
        local sex = Outfit.Sex()
        if not sex then return { ok = false, error = 'outfit_ped' } end
        return { ok = true, data = { sex = sex, outfit = Outfit.Capture() } }
    end,
    outfitTry = function(a) return Outfit.Try(a.outfit, a.sex) end,
    outfitLimits = function(a) return { ok = true, data = Outfit.Limits(a.outfit) } end,
    outfitTextures = function(a) return { ok = true, data = Outfit.Textures(a.kind, a.id, a.d) } end,
}

RegisterNUICallback('client', function(data, cb)
    local fn = type(data) == 'table' and ClientActions[data.name]
    if not fn then return cb({ ok = false, error = 'invalid' }) end
    local ok, result = pcall(fn, data.args or {})
    if not ok then
        print(('^1[aa_admin] %s : %s^0'):format(tostring(data.name), tostring(result)))
        return cb({ ok = false, error = 'client_error' })
    end
    cb(result or { ok = true })
end)

-- Événements serveur relayés à l'interface ----------------------------------------------

local function playReportSound()
    PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', false)
end

RegisterNetEvent('aa_admin:reportEvent', function(payload, notify)
    if type(payload) ~= 'table' then return end
    SendNUIMessage({ action = 'reportEvent', payload = payload })
    if Config.Reports.counter ~= false and type(payload.openCount) == 'number' then
        SendNUIMessage({ action = 'reportCounter', count = payload.openCount, command = Config.Commands.panel })
    end
    if notify == false then return end
    local r = payload.report
    if payload.event == 'new' and r then
        if Config.Reports.sound ~= false then playReportSound() end
        if Config.Reports.popup ~= false then
            SendNUIMessage({ action = 'reportPopup', report = r, command = Config.Commands.panel })
        elseif not AA.Panel.open then
            AA.Notify(('Report #%d de %s : %s'):format(r.id, r.author or '?', (r.message or ''):sub(1, 80)), 'inform', 'Nouveau report', 8000)
        end
        if Config.Reports.chat then
            TriggerEvent('chat:addMessage', {
                color = { 239, 68, 68 }, multiline = true,
                args = { ('Report #%d · %s'):format(r.id, r.category or ''), ('%s : %s'):format(r.author or '?', r.message or '') },
            })
        end
    elseif payload.event == 'message' and r and not (payload.extra and payload.extra.staff) then
        local mine = r.claimedBy == AA.State.name
        if (mine or not r.claimedBy) and not AA.Panel.open then
            AA.Notify(('%s (#%d) : %s'):format(r.author or '?', r.id, ((payload.extra and payload.extra.message) or ''):sub(1, 80)), 'inform', 'Report')
        end
    end
end)

RegisterNetEvent('aa_admin:myReport', function(report, event)
    SendNUIMessage({ action = 'myReport', report = report, event = event })
    local reportOpen = AA.Panel.open and AA.Panel.mode == 'report'
    if reportOpen then return end
    if event == 'message' and report and report.messages then
        local last = report.messages[#report.messages]
        if last and last.staff then
            AA.Notify(('%s : %s'):format(last.author or 'Staff', (last.message or ''):sub(1, 100)), 'inform', 'Réponse à ton report', 10000)
            AA.Notify(('Tape /%s pour répondre.'):format(Config.Commands.report or 'report'), 'inform', 'Report')
        end
    elseif event == 'claimed' then
        AA.Notify('Un membre du staff a pris ton report en charge.', 'success', 'Report')
    elseif event == 'closed' then
        AA.Notify('Ton report a été fermé.', 'inform', 'Report')
    end
end)

RegisterNetEvent('aa_admin:staffChat', function(entry)
    if type(entry) ~= 'table' then return end
    SendNUIMessage({ action = 'staffChat', entry = entry })
    if not AA.Panel.open and entry.id ~= GetPlayerServerId(PlayerId()) then
        AA.Notify(('%s : %s'):format(entry.name or '?', entry.message or ''), 'inform', 'Chat staff', 7000)
    end
end)

RegisterNetEvent('aa_admin:screenshot', function(name, data)
    SendNUIMessage({ action = 'screenshot', name = name, data = data })
    if not AA.Panel.open then
        AA.Notify(('Capture de %s reçue : ouvre le panel pour la voir.'):format(tostring(name)), 'success')
    end
end)

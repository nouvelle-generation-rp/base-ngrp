-- La tablette côté joueur : ouverture, appels au serveur, ticket, banque, assurance, permis.

local isOpen = false
local gesturing = false
local waiting, last = {}, 0

RegisterNetEvent('ngrp_neo:answer', function(id, result)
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
    TriggerServerEvent('ngrp_neo:call', id, name, data or {})
    return Citizen.Await(answer)[1]
end

local function notify(text, kind)
    ZEX.Notify(text, kind or 'info')
end

-- Petite fenêtre (banque, assurance, permis) : rend l'id du bouton choisi, ou nil.
local choosing
local function dialog(title, lines)
    if choosing or isOpen then return nil end
    choosing = promise.new()
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'dialog', title = title, lines = lines })
    return Citizen.Await(choosing)[1]
end
RegisterNUICallback('dialog', function(data, cb)
    cb({ ok = true })
    local answer = choosing
    if not answer then return end
    choosing = nil
    SetNuiFocus(false, false)
    answer:resolve({ data.id })
end)

-- Le geste : rien de tout ceci n'empêche la tablette de s'ouvrir.
local function stopGesture()
    if not gesturing then return end
    gesturing = false
    pcall(ClearPedTasks, PlayerPedId())
end

local function startGesture()
    local ped = PlayerPedId()
    if not Config.Gesture or IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return end
    gesturing = pcall(TaskStartScenarioInPlace, ped, Config.Gesture, 0, true)
end

local function close()
    if not isOpen then return end
    isOpen = false
    stopGesture()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local opening = false
local function open(quiet)
    if isOpen or opening then return end
    opening = true
    local profile = ask('profile')
    opening = false
    if not profile then
        if quiet ~= true then notify('Réservé aux services de secours et de sécurité.', 'error') end
        return
    end
    isOpen = true
    startGesture()
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', player = profile })
    CreateThread(function()
        local shown
        while isOpen do
            local ok, time = pcall(function() return ('%02d:%02d'):format(GetClockHours(), GetClockMinutes()) end)
            if ok and time ~= shown then shown = time SendNUIMessage({ action = 'status', time = time }) end
            Wait(2000)
        end
    end)
end

RegisterNetEvent('ngrp_neo:open', function() CreateThread(function() open() end) end)
RegisterNetEvent('ngrp_neo:ticket', function(fine)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'openFineTicket', data = fine })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then stopGesture() end
end)

-- Véhicules ---------------------------------------------------------------------------------

local function closestPlate(distance)
    local ped = PlayerPedId()
    local best, far = nil, distance
    if IsPedInAnyVehicle(ped, false) then
        best = GetVehiclePedIsIn(ped, false)
    else
        local me = GetEntityCoords(ped)
        for _, vehicle in ipairs(GetGamePool and GetGamePool('CVehicle') or {}) do
            local d = #(GetEntityCoords(vehicle) - me)
            if d <= far then best, far = vehicle, d end
        end
    end
    if not best then return nil end
    local ok, plate = pcall(GetVehicleNumberPlateText, best)
    if not ok or type(plate) ~= 'string' then return nil end
    return (plate:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function insure()
    local plate = closestPlate(6.0)
    if not plate then return notify('Aucun véhicule à proximité (ou plaque illisible).', 'error') end
    local choice = dialog('Assurance véhicule', {
        { text = ('Assurer %s pendant %d jours pour %d € ?'):format(plate, Config.Assurance.duration_days, Config.Assurance.cost), id = 'yes', button = 'Assurer' },
    })
    if choice ~= 'yes' then return end
    local result = ask('insureVehicle', { plate = plate })
    notify(result and result.message or 'Opération impossible.', result and result.success and 'success' or 'error')
end

local function bank()
    local fines = ask('getMyUnpaidFines') or {}
    if #fines == 0 then return notify('Aucune amende impayée.', 'success') end
    local lines = {}
    for _, f in ipairs(fines) do
        lines[#lines + 1] = { text = ('%s\n%d € (%s), %d point(s)\nMajoration le %s'):format(f.reason or 'Amende n°' .. f.id, f.price or f.amount, f.rate or 'à régler', f.points_removed or 0, f.due_at or '-'), id = f.id, button = 'Payer' }
    end
    local choice = dialog('Amendes impayées', lines)
    if not choice then return end
    local result = ask('payFine', { fine_id = choice })
    notify(result and result.message or 'Opération impossible.', result and result.success and 'success' or 'error')
end

local function permis()
    local data = ask('getMyPermis')
    if not data then return end
    local status = data.hasLicense and ('%d / %d points'):format(data.points, data.maxPoints) or 'Permis absent'
    if data.activeBan then status = status .. '\nInterdiction de repasser : ' .. (data.activeBan.raison or '') end
    local lines = { { text = status } }
    for _, h in ipairs(data.history or {}) do
        lines[#lines + 1] = { text = ('%s %s : %s'):format(h.type, (h.points or 0) > 0 and ('(%d pt)'):format(h.points) or '', h.raison or '') }
    end
    dialog('Mon permis de conduire', lines)
end

local function command(name, fn)
    RegisterCommand(name, function() CreateThread(fn) end, false)
end
command(Config.Commands.open, function() open() end)
-- La touche ne dit rien à ceux qui ne sont pas d'un service.
RegisterCommand('neo_ouvrir', function() CreateThread(function() open(true) end) end, false)
RegisterKeyMapping('neo_ouvrir', 'Tablette de service', 'keyboard', Config.Keys.open)
command(Config.Commands.permis, permis)
command(Config.Commands.fines, bank)
command(Config.Commands.insure, insure)

CreateThread(function()
    for _, coords in ipairs(Config.BankPoints) do
        ZEX.AddPoint({ coords = coords, text = 'Payer mes amendes', action = bank })
    end
    for _, coords in ipairs(Config.InsurancePoints) do
        ZEX.AddPoint({ coords = coords, text = 'Assurer un véhicule', action = insure })
    end
end)

-- L'interface -------------------------------------------------------------------------------

RegisterNUICallback('ready', function(_, cb) cb({ ok = true }) end)
-- La page affichée dans le téléphone (ngrp_phone) demande qui est l'agent.
RegisterNUICallback('embedded', function(_, cb) cb(ask('profile') or false) end)
AddEventHandler('ngrp_neo:fines', function() CreateThread(bank) end)
RegisterNUICallback('close', function(_, cb) cb({ ok = true }) close() end)

RegisterNUICallback('fineTicketClose', function(_, cb)
    if not isOpen then SetNuiFocus(false, false) end
    cb({ ok = true })
end)

local function ticketAnswer(name)
    return function(data, cb)
        local result = ask(name, data) or { success = false }
        if not isOpen then SetNuiFocus(false, false) end
        notify(result.message or 'Opération impossible.', result.success and 'success' or 'error')
        cb(result)
    end
end
RegisterNUICallback('fineTicketPay', ticketAnswer('payFine'))
RegisterNUICallback('fineTicketLater', ticketAnswer('deferFineTicket'))

RegisterNUICallback('scanVehicle', function(_, cb)
    local plate = closestPlate(Config.Vehicle.scan_distance)
    if not plate then return cb({ success = false, message = 'Aucun véhicule à moins de 5 mètres (ou plaque illisible).' }) end
    cb(ask('searchVehicle', { plate = plate }) or { success = false, message = 'Véhicule introuvable.' })
end)

-- Appels ------------------------------------------------------------------------------------

-- Le nom de la rue : streetmap s'il tourne, sinon le jeu, sinon rien.
local function street()
    local ok, at = pcall(function() return exports.streetmap:getLocation() end)
    if ok and type(at) == 'table' and at.street then return at.area and (at.street .. ', ' .. at.area) or at.street end
    local c = GetEntityCoords(PlayerPedId())
    local found, name = pcall(function() return GetStreetNameFromHashKey((GetStreetNameAtCoord(c.x, c.y, c.z))) end)
    return found and type(name) == 'string' and name ~= '' and name or nil
end

local function respond(id, step)
    local result = ask('dispatchRespond', { id = id, step = step }) or { success = false, message = 'Action impossible.' }
    if result.pos then pcall(SetNewWaypoint, result.pos.x, result.pos.y) end
    return result
end

RegisterNUICallback('dispatchRespond', function(data, cb) cb(respond(data.id, data.step)) end)
RegisterNUICallback('waypoint', function(data, cb)
    local x, y = tonumber(data.x), tonumber(data.y)
    cb({ success = x ~= nil and y ~= nil and pcall(SetNewWaypoint, x + 0.0, y + 0.0), message = 'Itinéraire tracé.' })
end)
RegisterNUICallback('backup', function(_, cb)
    cb(ask('backup', { street = street() }) or { success = false, message = 'Demande impossible.' })
end)
RegisterNUICallback('offenses', function(_, cb) cb(Config.Offenses) end)

-- La carte d'un nouvel appel : visible sans ouvrir la tablette, avec un point sur la carte du jeu.
local card, cardUntil = nil, 0
RegisterNetEvent('ngrp_neo:alert', function(call)
    card, cardUntil = call.id, GetGameTimer() + Config.Dispatch.card_seconds * 1000
    SendNUIMessage({ action = 'alert', call = call, seconds = Config.Dispatch.card_seconds, key = Config.Keys.respond == 'RETURN' and 'Entrée' or Config.Keys.respond })
    if not call.pos then return end
    local ok, blip = pcall(ZEX.CreateBlip, { name = call.title, coords = vector3(call.pos.x, call.pos.y, call.pos.z), color = 1 })
    if ok and blip then
        SetTimeout(Config.Dispatch.blip_seconds * 1000, function() pcall(ZEX.RemoveBlip, blip) end)
    end
end)

RegisterCommand('neo_repondre', function()
    if not card or isOpen or GetGameTimer() > cardUntil or IsNuiFocused() then return end
    local id = card
    card = nil
    CreateThread(function()
        local result = respond(id, 'going')
        SendNUIMessage({ action = 'taken', id = id })
        notify(result.message, result.success and 'success' or 'error')
    end)
end, false)
RegisterKeyMapping('neo_repondre', 'Prendre le dernier appel', 'keyboard', Config.Keys.respond)

-- Appeler les secours : /17 message, ou le téléphone.
local function emergency(number, text)
    local result = ask('emergency', { number = number, text = text, street = street() })
    notify(result and result.message or 'Appel impossible.', result and result.success and 'success' or 'error')
end
AddEventHandler('ngrp_neo:emergency', function(number, text) CreateThread(function() emergency(number, text) end) end)
for number, service in pairs(Config.Numbers) do
    RegisterCommand(number, function(_, args)
        CreateThread(function() emergency(number, table.concat(args or {}, ' ')) end)
    end, false)
    TriggerEvent('chat:addSuggestion', '/' .. number, 'Appeler : ' .. service.label, { { name = 'message', help = 'Ce qui se passe' } })
end
-- Les autres demandes de l'interface passent telles quelles au serveur (qui vérifie le métier).
local FORWARD = {
    searchCitizen = {}, getCitizen = false, setCitizenWanted = { success = false }, addCitizenCasier = { success = false },
    deleteCitizenCasier = { success = false }, createFine = { success = false }, searchVehicle = false,
    permisSearchPlayer = {}, permisGetPlayerData = false, permisModifyPoints = { success = false },
    permisRevokeHistory = { success = false }, permisRevokeLicense = { success = false }, permisAddBan = { success = false },
    permisRevokeBan = { success = false }, getDispatch = false, setDuty = { success = false }, dispatchClose = { success = false }, getChatMessages = {}, sendChatMessage = { success = false },
}
for name, fallback in pairs(FORWARD) do
    RegisterNUICallback(name, function(data, cb)
        local result = ask(name, data)
        if result == nil then result = fallback end
        cb(result)
    end)
end

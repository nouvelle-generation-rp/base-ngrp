-- Handling : applique les réglages du panel au véhicule conduit (tous les joueurs),
-- et l'aperçu en direct de l'éditeur (owner / gérant staff, sur leur véhicule seulement).
-- Aucune boucle permanente : ox_lib signale déjà les changements de véhicule et de siège.

Handling = {}

local byHash = {}    -- [hash du modèle] = réglages enregistrés en %
local originals = {} -- [véhicule] = valeurs d'origine, pour ne jamais cumuler les pourcentages
local preview        -- { vehicle, values } : essai non enregistré
local watching = false

local function percent(settings, id)
    return math.floor((settings and settings[id]) or 100)
end

local function setFields(vehicle, saved, settings)
    for _, field in ipairs(HandlingFields.List) do
        local ratio = percent(settings, field.id) / 100.0
        for _, native in ipairs(field.natives) do
            SetVehicleHandlingFloat(vehicle, 'CHandlingData', native, saved.values[native] * ratio)
        end
    end
    -- Puissance et vitesse de pointe ne sont prises en compte qu'après ce rappel : fait seulement
    -- quand elles changent (pas à chaque mouvement d'une autre barre)
    local speed = percent(settings, 'power') .. ':' .. percent(settings, 'topSpeed')
    if speed ~= saved.speed then
        ModifyVehicleTopSpeed(vehicle, 1.0)
        saved.speed = speed
    end
end

local function apply(vehicle)
    local model = GetEntityModel(vehicle)
    local settings = byHash[model]
    if preview and preview.vehicle == vehicle then settings = preview.values end

    local saved = originals[vehicle]
    if saved and saved.model ~= model then saved = nil end
    if not saved then
        if not settings then return end
        saved = { model = model, values = {}, speed = '100:100' }
        for _, field in ipairs(HandlingFields.List) do
            for _, native in ipairs(field.natives) do
                saved.values[native] = GetVehicleHandlingFloat(vehicle, 'CHandlingData', native)
            end
        end
        originals[vehicle] = saved
    end

    -- sans réglage (retiré depuis le panel) : retour aux valeurs d'origine
    setFields(vehicle, saved, settings)
end

--- Oublie les véhicules disparus
local function sweep()
    for vehicle in pairs(originals) do
        if not DoesEntityExist(vehicle) then originals[vehicle] = nil end
    end
end

local function applyIfDriving()
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) == ped then apply(vehicle) end
end

local function load(list)
    byHash = {}
    for model, settings in pairs(list or {}) do
        byHash[GetHashKey(model)] = settings
    end
    sweep()
    for vehicle in pairs(originals) do apply(vehicle) end
    applyIfDriving()
end

local function clearPreview()
    if not preview then return end
    local vehicle = preview.vehicle
    preview = nil
    if DoesEntityExist(vehicle) then apply(vehicle) end
end

--- Surveillance de l'aperçu : seulement tant qu'un essai est en cours
local function watchPreview()
    if watching then return end
    watching = true
    CreateThread(function()
        while preview do
            Wait(1000)
            if preview and not DoesEntityExist(preview.vehicle) then
                preview = nil
            elseif preview and not AA.Can('vehicle_handling') then
                clearPreview()
            end
        end
        watching = false
    end)
end

-- Éditeur (appelé par client/nui.lua) -------------------------------------------

--- Véhicule dans lequel le staff est assis ; la liste des réglages seulement si demandée (une fois)
function Handling.Info(withDefinitions)
    if not AA.Has('vehicle_handling') then return { ok = false, error = 'no_permission' } end
    local data = {}
    if withDefinitions then
        data.fields = HandlingFields.List
        data.categories = HandlingFields.Categories
        data.presets = HandlingFields.Presets
    end
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 then
        local model = GetEntityModel(vehicle)
        local name = (GetEntityArchetypeName(vehicle) or ''):lower()
        local display = GetDisplayNameFromVehicleModel(model)
        local label = display and GetLabelText(display)
        if not label or label == 'NULL' or label == '' then label = name end
        data.vehicle = {
            model = name,
            label = label,
            driver = GetPedInVehicleSeat(vehicle, -1) == ped,
            recommended = HandlingFields.PresetForClass(GetVehicleClass(vehicle)),
        }
    end
    return { ok = true, data = data }
end

--- Essai immédiat sur le véhicule occupé, si c'est bien le modèle affiché dans l'éditeur
function Handling.Preview(model, values)
    if not AA.Can('vehicle_handling') then
        return { ok = false, error = AA.Has('vehicle_handling') and 'off_duty' or 'no_permission' }
    end
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if vehicle == 0 or type(values) ~= 'table' or GetEntityModel(vehicle) ~= GetHashKey(tostring(model)) then
        return { ok = false, error = 'no_vehicle' }
    end

    local clean = {}
    for _, field in ipairs(HandlingFields.List) do
        local n = tonumber(values[field.id])
        if n then clean[field.id] = math.max(field.min, math.min(field.max, n)) end
    end

    if preview and preview.vehicle ~= vehicle then clearPreview() end
    preview = { vehicle = vehicle, values = clean }
    apply(vehicle)
    watchPreview()
    return { ok = true }
end

function Handling.Reset()
    clearPreview()
    return { ok = true }
end

-- Application -------------------------------------------------------------------

-- Montée dans un véhicule ou passage au volant (petit délai : le siège est alors à jour)
local function onSeatChange()
    SetTimeout(100, function()
        sweep()
        applyIfDriving()
    end)
end
lib.onCache('vehicle', onSeatChange)
lib.onCache('seat', onSeatChange)

AddStateBagChangeHandler('aaHandling', 'global', function(_, _, value)
    load(value)
end)

CreateThread(function()
    load(GlobalState.aaHandling)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    preview = nil
    for vehicle, saved in pairs(originals) do
        if DoesEntityExist(vehicle) and GetEntityModel(vehicle) == saved.model then
            setFields(vehicle, saved, nil)
        end
    end
end)

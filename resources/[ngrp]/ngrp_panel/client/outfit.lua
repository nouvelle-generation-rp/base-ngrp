-- Tenue staff du grade : mise / retirée par le membre (menu rapide, Outils staff, commande, prise de
-- service). Les vêtements portés avant sont gardés et remis quand on la retire. Visage et cheveux
-- ne sont jamais touchés.

Outfit = {}

local COMPONENTS = { 1, 3, 4, 5, 6, 7, 8, 9, 10, 11 }
local PROPS = { 0, 1, 2, 6, 7 }
local MODELS = { [joaat('mp_m_freemode_01')] = 'm', [joaat('mp_f_freemode_01')] = 'f' }

local saved = nil      -- vêtements d'avant { model, outfit }
local wearing = false

local function cfg()
    return Config.StaffOutfit or {}
end

function Outfit.Sex(ped)
    return MODELS[GetEntityModel(ped or PlayerPedId())]
end

--- Vêtements portés (pièces gérées seulement)
function Outfit.Capture(ped)
    ped = ped or PlayerPedId()
    local components, props = {}, {}
    for i = 1, #COMPONENTS do
        local id = COMPONENTS[i]
        components[i] = { id = id, d = GetPedDrawableVariation(ped, id), t = GetPedTextureVariation(ped, id), p = GetPedPaletteVariation(ped, id) }
    end
    for i = 1, #PROPS do
        local id = PROPS[i]
        local d = GetPedPropIndex(ped, id)
        props[i] = { id = id, d = d, t = d >= 0 and math.max(0, GetPedPropTextureIndex(ped, id)) or 0 }
    end
    return { components = components, props = props }
end

local function int(v, min, max, default)
    v = math.tointeger(tonumber(v))
    if not v or v < min or v > max then return default end
    return v
end

local function apply(ped, o)
    for _, x in ipairs(o.components or {}) do
        local id, d = int(x.id, 0, 11), int(x.d, 0, 4000)
        if id and d then SetPedComponentVariation(ped, id, d, int(x.t, 0, 255, 0), int(x.p, 0, 3, 0)) end
    end
    for _, x in ipairs(o.props or {}) do
        local id, d = int(x.id, 0, 7), int(x.d, -1, 4000)
        if id and d then
            if d < 0 then ClearPedProp(ped, id) else SetPedPropIndex(ped, id, d, int(x.t, 0, 255, 0), true) end
        end
    end
end

local function put(o)
    local ped = PlayerPedId()
    if not saved then saved = { model = GetEntityModel(ped), outfit = Outfit.Capture(ped) } end
    apply(ped, o)
    wearing = true
end

function Outfit.IsWearing()
    return wearing
end

--- Met la tenue du grade
function Outfit.Wear(silent)
    if cfg().enabled == false then return { ok = false, error = 'disabled' } end
    local sex = Outfit.Sex()
    if not sex then return { ok = false, error = 'outfit_ped' } end
    local r = AA.Rpc('outfit.mine', { sex = sex })
    if not r.ok then return r end
    put(r.data.outfit)
    if not silent then AA.Notify(('Tenue « %s » mise.'):format(r.data.label or 'staff'), 'success', 'Tenue staff') end
    return { ok = true, data = { wearing = true } }
end

--- Remet les vêtements d'avant
function Outfit.Remove(silent)
    if not wearing then return { ok = false, error = 'not_wearing' } end
    local ped = PlayerPedId()
    -- ped changé entre-temps : les anciens numéros de vêtements ne correspondent plus, on n'y touche pas
    if saved and saved.model == GetEntityModel(ped) then apply(ped, saved.outfit) end
    saved, wearing = nil, false
    if not silent then AA.Notify('Tes vêtements ont été remis.', 'info', 'Tenue staff') end
    return { ok = true, data = { wearing = false } }
end

function Outfit.Toggle()
    if wearing then return Outfit.Remove() end
    return Outfit.Wear()
end

--- Essai depuis le panel (création / modification d'une tenue) : « Retirer » remet les vêtements d'avant
function Outfit.Try(o, sex)
    local mine = Outfit.Sex()
    if not mine then return { ok = false, error = 'outfit_ped' } end
    if sex ~= mine then return { ok = false, error = 'outfit_sex' } end
    if type(o) ~= 'table' then return { ok = false, error = 'invalid_outfit' } end
    put(o)
    return { ok = true, data = { wearing = true } }
end

function Outfit.Textures(kind, id, d)
    local ped = PlayerPedId()
    id, d = int(id, 0, 11), int(d, -1, 4000)
    if not id or not d or d < 0 then return 0 end
    if kind == 'prop' then return GetNumberOfPedPropTextureVariations(ped, id, d) end
    return GetNumberOfPedTextureVariations(ped, id, d)
end

--- Nombre de modèles par pièce pour le personnage actuel, et de textures pour les pièces de o (aide de l'éditeur)
function Outfit.Limits(o)
    local ped = PlayerPedId()
    local components, props, textures = {}, {}, {}
    for _, id in ipairs(COMPONENTS) do components[tostring(id)] = GetNumberOfPedDrawableVariations(ped, id) end
    for _, id in ipairs(PROPS) do props[tostring(id)] = GetNumberOfPedPropDrawableVariations(ped, id) end
    if type(o) == 'table' then
        for _, x in ipairs(type(o.components) == 'table' and o.components or {}) do
            if type(x) == 'table' and x.id then textures['c' .. tostring(x.id)] = Outfit.Textures('component', x.id, x.d) end
        end
        for _, x in ipairs(type(o.props) == 'table' and o.props or {}) do
            if type(x) == 'table' and x.id then textures['p' .. tostring(x.id)] = Outfit.Textures('prop', x.id, x.d) end
        end
    end
    return { sex = Outfit.Sex(ped), components = components, props = props, textures = textures }
end

-- Prise / fin de service -----------------------------------------------------------------------

RegisterNetEvent('aa_admin:dutyChanged', function(onDuty)
    local c = cfg()
    if c.enabled == false then return end
    if onDuty and c.autoOnDuty and not wearing then
        CreateThread(function()
            Wait(250) -- l'état (permissions) arrive juste avant
            if not AA.Can('staff_outfit') then return end
            local r = Outfit.Wear(true)
            if r.ok then
                AA.Notify(c.command and ('Tenue staff mise. /%s pour la retirer.'):format(c.command) or 'Tenue staff mise.', 'info', 'Tenue staff')
            end
        end)
    elseif not onDuty and wearing and c.removeOffDuty ~= false then
        Outfit.Remove(true)
        AA.Notify('Tenue staff retirée, tes vêtements ont été remis.', 'info', 'Tenue staff')
    end
end)

-- Plus staff ou plus le droit : on rend ses vêtements
RegisterNetEvent('aa_admin:state', function(state)
    if not wearing or type(state) ~= 'table' then return end
    if not state.staff or not (state.perms and state.perms.staff_outfit) then
        Outfit.Remove(true)
    end
end)

-- Tenue du grade modifiée dans le panel : ceux qui la portent la reçoivent à jour
RegisterNetEvent('aa_admin:outfitUpdated', function()
    if not wearing then return end
    local sex = Outfit.Sex()
    if not sex then return end
    local r = AA.Rpc('outfit.mine', { sex = sex })
    if r.ok then
        apply(PlayerPedId(), r.data.outfit)
        AA.Notify('Ta tenue staff a été mise à jour.', 'info', 'Tenue staff')
    elseif r.error == 'no_outfit' or r.error == 'no_permission' or r.error == 'no_access' then
        Outfit.Remove(true)
        AA.Notify('Plus de tenue staff pour ton grade : tes vêtements ont été remis.', 'info', 'Tenue staff')
    end
end)

local command = cfg().command
if cfg().enabled ~= false and command and command ~= '' then
    RegisterCommand(command, function()
        local r = Outfit.Toggle()
        if not r.ok then AA.Notify(AA.ErrorText(r.error), 'error', 'Tenue staff') end
    end, false)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() or not wearing then return end
    local ped = PlayerPedId()
    if saved and saved.model == GetEntityModel(ped) then apply(ped, saved.outfit) end
end)

-- Tenues staff : une tenue homme et une tenue femme par grade (table aa_admin_outfits).
-- Créées depuis le panel (copie de la tenue portée + réglage pièce par pièce), portées par les
-- membres du grade (bouton du menu rapide, commande, ou automatiquement à la prise de service).

local Outfits = {}   -- [grade] = { m = { data, by, at }, f = { … } }

-- Pièces gérées : vêtements seulement (jamais le visage ni les cheveux)
local COMPONENTS = { [1] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true, [11] = true }
local PROPS = { [0] = true, [1] = true, [2] = true, [6] = true, [7] = true }
local SEXES = { m = true, f = true }

function AAAdmin.LoadOutfits()
    Outfits = {}
    for _, row in ipairs(MySQL.query.await('SELECT grp, sex, data, updated_by, UNIX_TIMESTAMP(updated_at) AS at FROM aa_admin_outfits') or {}) do
        local ok, data = pcall(json.decode, row.data)
        if ok and type(data) == 'table' and SEXES[row.sex] then
            Outfits[row.grp] = Outfits[row.grp] or {}
            Outfits[row.grp][row.sex] = { data = data, by = row.updated_by, at = tonumber(row.at) }
        end
    end
end

--- Nettoie une liste de pièces envoyée par le client ; nil si invalide
local function cleanList(list, allowed, minDrawable)
    if list == nil then return {} end
    if type(list) ~= 'table' then return nil end
    local out, seen = {}, {}
    for i = 1, math.min(#list, 16) do
        local x = list[i]
        if type(x) ~= 'table' then return nil end
        local id = math.tointeger(tonumber(x.id))
        local d = math.tointeger(tonumber(x.d))
        local t = math.tointeger(tonumber(x.t) or 0)
        local p = math.tointeger(tonumber(x.p) or 0)
        if not id or not allowed[id] or seen[id] then return nil end
        if not d or d < minDrawable or d > 4000 or not t or t < 0 or t > 255 or not p or p < 0 or p > 3 then return nil end
        seen[id] = true
        out[#out + 1] = { id = id, d = d, t = t, p = p }
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function AAAdmin.CleanOutfit(o)
    if type(o) ~= 'table' then return nil end
    local components = cleanList(o.components, COMPONENTS, 0)
    local props = cleanList(o.props, PROPS, -1)
    if not components or not props or #components + #props == 0 then return nil end
    return { components = components, props = props }
end

local function validGroup(name)
    return name == 'owner' or AAAdmin.Groups[name] ~= nil
end

--- Tenue portée par un rang : celle du grade ; pour l'owner sans tenue « owner », celle du plus haut grade qui en a une
local function outfitFor(group, sex)
    local o = Outfits[group] and Outfits[group][sex]
    if o then return o, group end
    if group ~= 'owner' then return nil end
    for _, g in ipairs(AAAdmin.GroupList()) do
        local fallback = Outfits[g.name] and Outfits[g.name][sex]
        if fallback then return fallback, g.name end
    end
    return nil
end

local function sexLabel(sex)
    return sex == 'f' and 'femme' or 'homme'
end

--- Prévient les membres connectés du grade : ceux qui portent la tenue la reçoivent à jour
local function pushToMembers(group)
    for src in pairs(AAAdmin.Players) do
        local g = AAAdmin.GetRank(src)
        if g == group or (g == 'owner' and not (Outfits.owner and next(Outfits.owner))) then
            TriggerClientEvent('aa_admin:outfitUpdated', src)
        end
    end
end

-- Porter sa tenue ---------------------------------------------------------------------------

AAAdmin.Rpc('outfit.mine', { perm = 'staff_outfit', cooldown = 500 }, function(src, data)
    local sex = AAAdmin.Str(data.sex, 1)
    if not SEXES[sex] then return false, 'outfit_ped' end
    local group = AAAdmin.GetRank(src)
    local o, from = outfitFor(group, sex)
    if not o then return false, 'no_outfit' end
    return { outfit = o.data, group = from, label = AAAdmin.GroupLabel(from) }
end)

-- Gestion (panel > Staff > Grades et permissions > Tenue staff) -------------------------------

AAAdmin.Rpc('outfit.get', { perm = { 'staff_outfit_manage', 'staff_manage' }, duty = false, cooldown = 200 }, function(src, data)
    local group = AAAdmin.Str(data.group, 50)
    if not validGroup(group) then return false, 'not_found' end
    if group == 'owner' and not AAAdmin.CanManageGroup(src, 'owner') then return false, 'protected' end
    local entry = Outfits[group] or {}
    return {
        group = group,
        label = AAAdmin.GroupLabel(group),
        canEdit = AAAdmin.HasPerm(src, 'staff_outfit_manage') and AAAdmin.CanManageGroup(src, group),
        m = entry.m, f = entry.f,
    }
end)

AAAdmin.Rpc('outfit.save', { perm = 'staff_outfit_manage', cooldown = 800 }, function(src, data)
    local group = AAAdmin.Str(data.group, 50)
    local sex = AAAdmin.Str(data.sex, 1)
    if not validGroup(group) or not SEXES[sex] then return false, 'invalid' end
    if not AAAdmin.CanManageGroup(src, group) then return false, 'protected' end
    local outfit = AAAdmin.CleanOutfit(data.outfit)
    if not outfit then return false, 'invalid_outfit' end
    local by = AAAdmin.GetPlayerName(src)
    MySQL.insert.await([[
        INSERT INTO aa_admin_outfits (data, updated_by, grp, sex) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE data = VALUES(data), updated_by = VALUES(updated_by)
    ]], { json.encode(outfit), by, group, sex })
    local existed = Outfits[group] and Outfits[group][sex] ~= nil
    Outfits[group] = Outfits[group] or {}
    Outfits[group][sex] = { data = outfit, by = by, at = os.time() }
    AAAdmin.Log(src, 'outfit_save', nil, nil, {
        grade = AAAdmin.GroupLabel(group), tenue = sexLabel(sex), pieces = #outfit.components + #outfit.props,
        source = data.mode == 'copy' and 'copie de la tenue portée' or 'réglage pièce par pièce', etat = existed and 'modifiée' or 'créée',
    })
    pushToMembers(group)
    return { by = by, at = Outfits[group][sex].at }
end)

AAAdmin.Rpc('outfit.delete', { perm = 'staff_outfit_manage', cooldown = 800 }, function(src, data)
    local group = AAAdmin.Str(data.group, 50)
    local sex = AAAdmin.Str(data.sex, 1)
    if not validGroup(group) or not SEXES[sex] then return false, 'invalid' end
    if not AAAdmin.CanManageGroup(src, group) then return false, 'protected' end
    if not (Outfits[group] and Outfits[group][sex]) then return false, 'not_found' end
    MySQL.update.await('DELETE FROM aa_admin_outfits WHERE grp = ? AND sex = ?', { group, sex })
    Outfits[group][sex] = nil
    AAAdmin.Log(src, 'outfit_delete', nil, nil, { grade = AAAdmin.GroupLabel(group), tenue = sexLabel(sex) })
    pushToMembers(group)
    return true
end)

-- Grade changé : un membre qui porte la tenue reçoit celle de son nouveau grade (ou ses vêtements)
AAAdmin.On('groupChanged', function(src)
    if AAAdmin.IsStaff(src) then TriggerClientEvent('aa_admin:outfitUpdated', src) end
end)

--- Grade supprimé : ses tenues aussi
function AAAdmin.DeleteGroupOutfits(name)
    if not Outfits[name] then return end
    MySQL.update.await('DELETE FROM aa_admin_outfits WHERE grp = ?', { name })
    Outfits[name] = nil
end

--- Pour la liste des grades : quelles tenues existent
function AAAdmin.OutfitFlags(name)
    local o = Outfits[name]
    return { m = o ~= nil and o.m ~= nil, f = o ~= nil and o.f ~= nil }
end

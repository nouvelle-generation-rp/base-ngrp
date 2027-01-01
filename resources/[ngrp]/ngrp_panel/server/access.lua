-- Groupes, niveaux, permissions (avec réglages en jeu), hiérarchie, service

local OWNER = Permissions.OWNER
local Overrides = {}      -- [groupe][action] = true/false (réglé en jeu)
local ownerSet, protectedSet = {}, {}

AAAdmin.Duty = {}
local dutySince = {}

-- Identités owner / protégées ------------------------------------------------

local function normalizeId(id)
    if type(id) ~= 'string' then return nil end
    id = id:lower():gsub('%s+', '')
    if id == '' then return nil end
    if not id:find(':', 1, true) then id = 'hash:' .. id end
    return id
end

local function buildSet(list)
    local set = {}
    for _, id in ipairs(list or {}) do
        local n = normalizeId(id)
        if n then
            set[n] = true
            local kind, hash = n:match('^([^:]+):(.+)$')
            -- license / license2 / charN partagent le même hash Rockstar
            if kind == 'license' or kind == 'license2' or kind == 'hash' or (kind and kind:match('^char%d+$')) then
                set['hash:' .. hash] = true
            end
        end
    end
    return set
end

ownerSet = buildSet(ServerConfig.Owners)
protectedSet = buildSet(ServerConfig.Protected)

local function identityIn(set, ids, identifier)
    if identifier then
        local n = normalizeId(identifier)
        if n and set[n] then return true end
        local hash = AAAdmin.HashOf(identifier)
        if hash and set['hash:' .. hash:lower()] then return true end
    end
    for kind, id in pairs(ids or {}) do
        if kind ~= 'ip' then
            local n = normalizeId(id)
            if n and set[n] then return true end
            if kind == 'license' or kind == 'license2' then
                local hash = AAAdmin.HashOf(n)
                if hash and set['hash:' .. hash] then return true end
            end
        end
    end
    return false
end

function AAAdmin.IsOwnerIdentity(ids, identifier)
    return identityIn(ownerSet, ids, identifier)
end

function AAAdmin.IsProtectedIdentity(ids, identifier)
    return identityIn(protectedSet, ids, identifier) or identityIn(ownerSet, ids, identifier)
end

-- Grades ----------------------------------------------------------------------
-- Créés et modifiés en jeu (table aa_admin_groups). Le rang est attaché au JOUEUR (sa license,
-- table aa_admin_staff) : il le garde sur tous ses personnages. Compatibilité : un joueur dont le
-- groupe ESX porte le nom d'un grade a ce grade (Config.StaffFromEsxGroup).
--   level = hiérarchie (1 à 99) : on n'agit que sur les niveaux strictement inférieurs
--   tier  = modèle de permissions par défaut (0 aucune, 1 support, 2 modo, 3 admin) ; chaque
--           permission peut ensuite être cochée / décochée à la main pour le grade

local OWNER_LEVEL = 1000
AAAdmin.OWNER_LEVEL = OWNER_LEVEL
AAAdmin.Groups = {}
local Members = {}   -- [license] = grade

function AAAdmin.LoadGroups()
    local rows = MySQL.query.await('SELECT name, label, color, level, tier FROM aa_admin_groups') or {}
    if #rows == 0 then
        for name, g in pairs(Config.Groups or {}) do
            local level = tonumber(g.level) or 1
            local row = { name = name, label = g.label or name, color = g.color or '#64748b', level = level, tier = tonumber(g.tier) or math.min(level, 3) }
            MySQL.insert.await('INSERT INTO aa_admin_groups (label, color, level, tier, name) VALUES (?, ?, ?, ?, ?)', {
                row.label, row.color, row.level, row.tier, row.name,
            })
            rows[#rows + 1] = row
        end
    end
    local groups = {}
    for _, row in ipairs(rows) do
        groups[row.name] = {
            name = row.name, label = row.label or row.name, color = row.color or '#64748b',
            level = tonumber(row.level) or 1, tier = tonumber(row.tier) or 0,
        }
    end
    AAAdmin.Groups = groups
    Members = {}
    for _, row in ipairs(MySQL.query.await('SELECT license, grp FROM aa_admin_staff') or {}) do
        Members[row.license] = row.grp
    end
end

--- Grades triés du plus haut au plus bas
function AAAdmin.GroupList()
    local list = {}
    for _, g in pairs(AAAdmin.Groups) do
        list[#list + 1] = { name = g.name, label = g.label, color = g.color, level = g.level, tier = g.tier }
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.label:lower() < b.label:lower()
    end)
    return list
end

function AAAdmin.GroupLevel(group)
    if group == 'owner' then return OWNER_LEVEL end
    local g = AAAdmin.Groups[group]
    return g and g.level or 0
end

function AAAdmin.GroupLabel(group)
    if group == 'owner' then return Config.OwnerLabel end
    local g = AAAdmin.Groups[group]
    return g and g.label or 'Joueur'
end

function AAAdmin.GroupColor(group)
    if group == 'owner' then return Config.OwnerColor end
    local g = AAAdmin.Groups[group]
    return g and g.color or '#64748b'
end

--- Clé du rang : la license du joueur (déduite de l'identifiant ESX s'il est hors ligne)
function AAAdmin.LicenseKey(ids, identifier)
    if ids and ids.license then return ids.license end
    local hash = AAAdmin.HashOf(identifier)
    return hash and ('license:' .. hash) or nil
end

local function gradeFor(key, esxGroup)
    local grade = key and Members[key]
    if grade and AAAdmin.Groups[grade] then return grade end
    if Config.StaffFromEsxGroup ~= false and esxGroup and AAAdmin.Groups[esxGroup] then return esxGroup end
    return nil
end

--- Rang d'une identité (hors ligne) : grade, niveau, palier
function AAAdmin.RankOf(ids, identifier, esxGroup)
    if esxGroup == 'owner' or AAAdmin.IsOwnerIdentity(ids, identifier) then return 'owner', OWNER_LEVEL, OWNER end
    local grade = gradeFor(AAAdmin.LicenseKey(ids, identifier), esxGroup)
    if not grade then return nil, 0, 0 end
    local g = AAAdmin.Groups[grade]
    return grade, g.level, g.tier
end

--- @return string|nil grade, number niveau (0 = pas staff), number palier de permissions
function AAAdmin.GetRank(src)
    local p = AAAdmin.Players[src]
    if not p then return nil, 0, 0 end
    if p.owner then return 'owner', OWNER_LEVEL, OWNER end
    local grade = gradeFor(p.ids and p.ids.license, p.group)
    if not grade then return nil, 0, 0 end
    local g = AAAdmin.Groups[grade]
    return grade, g.level, g.tier
end

function AAAdmin.IsStaff(src)
    local _, level = AAAdmin.GetRank(src)
    return level > 0
end

function AAAdmin.GroupHasPerm(group, action)
    if group == 'owner' then return true end
    local def = Permissions.Actions[action]
    -- droit verrouillé : liste fixe de grades, les réglages en jeu sont ignorés
    if def and def.only then return AAAdmin.Groups[group] ~= nil and def.only[group] == true end
    local o = Overrides[group]
    if o and o[action] ~= nil then return o[action] end
    local g = AAAdmin.Groups[group]
    return def ~= nil and g ~= nil and g.tier >= def.level
end

--- Droit effectif d'un joueur dont le grade et le palier sont déjà connus
local function allowed(src, group, tier, action)
    if tier >= OWNER then return true end
    if not AAAdmin.GroupHasPerm(group, action) then return false end
    local def = Permissions.Actions[action]
    if not def or not def.only then return true end
    -- droit verrouillé (Handling) : le grade doit avoir été donné dans le menu, un /setgroup ESX ne suffit pas
    local p = AAAdmin.Players[src]
    local license = p and p.ids and p.ids.license
    return license ~= nil and Members[license] == group
end

function AAAdmin.HasPerm(src, action)
    local group, level, tier = AAAdmin.GetRank(src)
    if level <= 0 then return false end
    return allowed(src, group, tier, action)
end

--- Lecture : il suffit d'avoir le droit
AAAdmin.CanView = AAAdmin.HasPerm

--- Le service est-il exigé pour agir ? Oui (Config.Duty.required), sauf pour l'owner,
--- dispensé tant que Config.Duty.ownerExempt n'est pas à false.
function AAAdmin.DutyRequired(src)
    if not Config.Duty.required then return false end
    if Config.Duty.ownerExempt ~= false then
        local _, level = AAAdmin.GetRank(src)
        if level >= OWNER_LEVEL then return false end
    end
    return true
end

--- Action : droit + en service (si le service est exigé pour ce joueur)
function AAAdmin.Can(src, action)
    if not AAAdmin.HasPerm(src, action) then return false end
    if AAAdmin.DutyRequired(src) and not AAAdmin.Duty[src] then return false end
    return true
end

function AAAdmin.PermMap(src)
    local map = {}
    local group, level, tier = AAAdmin.GetRank(src) -- une seule fois, pas une fois par droit
    if level <= 0 then return map end
    for id in pairs(Permissions.Actions) do
        if allowed(src, group, tier, id) then map[id] = true end
    end
    return map
end

-- Membres du staff ---------------------------------------------------------------

function AAAdmin.MemberGrade(license)
    return Members[license]
end

function AAAdmin.AllMembers()
    return Members
end

--- Donne (grade) ou retire (nil) un rang à une license ; les joueurs connectés sont mis à jour
function AAAdmin.SetMember(license, grade, name, by)
    if grade then
        MySQL.insert.await([[
            INSERT INTO aa_admin_staff (grp, name, added_by, license) VALUES (?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE grp = VALUES(grp), name = VALUES(name), added_by = VALUES(added_by)
        ]], { grade, name, by, license })
    else
        MySQL.update.await('DELETE FROM aa_admin_staff WHERE license = ?', { license })
    end
    Members[license] = grade
    for src, p in pairs(AAAdmin.Players) do
        if p.ids and p.ids.license == license then AAAdmin.Emit('groupChanged', src, p) end
    end
end

function AAAdmin.SaveGroup(g, noPush)
    MySQL.insert.await([[
        INSERT INTO aa_admin_groups (label, color, level, tier, name) VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE label = VALUES(label), color = VALUES(color), level = VALUES(level), tier = VALUES(tier)
    ]], { g.label, g.color, g.level, g.tier, g.name })
    AAAdmin.Groups[g.name] = { name = g.name, label = g.label, color = g.color, level = g.level, tier = g.tier }
    if not noPush then AAAdmin.PushStateAll() end
end

function AAAdmin.DeleteGroup(name)
    MySQL.update.await('DELETE FROM aa_admin_groups WHERE name = ?', { name })
    MySQL.update.await('DELETE FROM aa_admin_permissions WHERE grp = ?', { name })
    MySQL.update.await('DELETE FROM aa_admin_staff WHERE grp = ?', { name })
    if AAAdmin.DeleteGroupOutfits then AAAdmin.DeleteGroupOutfits(name) end
    AAAdmin.Groups[name] = nil
    Overrides[name] = nil
    for license, grade in pairs(Members) do
        if grade == name then Members[license] = nil end
    end
    -- groupChanged renvoie déjà l'état à chaque joueur : pas de second envoi
    for src, p in pairs(AAAdmin.Players) do AAAdmin.Emit('groupChanged', src, p) end
end

--- Copie les permissions réglées à la main d'un grade vers un autre
function AAAdmin.CopyGroupPerms(from, to)
    MySQL.update.await('DELETE FROM aa_admin_permissions WHERE grp = ?', { to })
    Overrides[to] = {}
    for action, allowed in pairs(Overrides[from] or {}) do
        MySQL.insert.await('INSERT INTO aa_admin_permissions (action, allowed, grp) VALUES (?, ?, ?)', { action, allowed and 1 or 0, to })
        Overrides[to][action] = allowed
    end
end

-- Hiérarchie -------------------------------------------------------------------

--- target = { online, src, identifier, group (ESX), ids }
function AAAdmin.TargetLevel(target)
    if target.online then
        local _, level = AAAdmin.GetRank(target.src)
        return level
    end
    local _, level = AAAdmin.RankOf(nil, target.identifier, target.group)
    return level
end

function AAAdmin.CanTarget(src, target)
    if not target then return false end
    if target.online and target.src == src then return true end
    local _, myLevel = AAAdmin.GetRank(src)
    if myLevel >= OWNER_LEVEL then return true end
    local ids = target.online and target.ids or nil
    if AAAdmin.IsProtectedIdentity(ids, target.identifier) then return false end
    return AAAdmin.TargetLevel(target) < myLevel
end

--- Peut-on attribuer ce grade ? (jamais un niveau égal ou supérieur au sien, sauf owner)
function AAAdmin.CanAssignGroup(src, group)
    local _, myLevel = AAAdmin.GetRank(src)
    if group ~= 'user' and not AAAdmin.Groups[group] then return false end
    if myLevel >= OWNER_LEVEL then return true end
    -- un grade qui ouvre le handling (gérant staff) ne se donne que par l'owner
    if Permissions.Actions.vehicle_handling.only[group] then return false end
    return AAAdmin.GroupLevel(group) < myLevel
end

--- Peut-on modifier ce grade (nom, niveau, permissions) ?
function AAAdmin.CanManageGroup(src, group)
    local _, myLevel = AAAdmin.GetRank(src)
    if myLevel >= OWNER_LEVEL then return true end
    return AAAdmin.Groups[group] ~= nil and AAAdmin.GroupLevel(group) < myLevel
end

-- État envoyé au client (cache local : touches et menus sans aller-retour) -----

local function groupsForUi()
    local list = AAAdmin.GroupList()
    list[#list + 1] = { name = 'owner', label = Config.OwnerLabel, color = Config.OwnerColor, level = OWNER_LEVEL, fixed = true }
    return list
end

function AAAdmin.BuildState(src)
    local group, level = AAAdmin.GetRank(src)
    if level <= 0 then return { staff = false } end
    return {
        staff = true,
        group = group,
        groupLabel = AAAdmin.GroupLabel(group),
        level = level,
        owner = level >= OWNER_LEVEL,
        duty = AAAdmin.Duty[src] == true,
        dutyRequired = AAAdmin.DutyRequired(src),
        perms = AAAdmin.PermMap(src),
        name = AAAdmin.GetPlayerName(src),
        groups = groupsForUi(),
    }
end

local wasStaff = {}

function AAAdmin.PushState(src)
    local state = AAAdmin.BuildState(src)
    if state.staff or wasStaff[src] then
        TriggerClientEvent('aa_admin:state', src, state)
    end
    wasStaff[src] = state.staff or nil
end

function AAAdmin.PushStateAll()
    for src in pairs(AAAdmin.Players) do
        AAAdmin.PushState(src)
    end
end

--- Liste des sources staff ayant un droit (pour les notifications)
function AAAdmin.StaffWith(action, dutyOnly)
    local list = {}
    for src in pairs(AAAdmin.Players) do
        if AAAdmin.HasPerm(src, action) and (not dutyOnly or AAAdmin.Duty[src]) then
            list[#list + 1] = src
        end
    end
    return list
end

lib.callback.register('aa_admin:getState', function(src)
    local ok, state = pcall(AAAdmin.BuildState, src)
    if not ok then
        print(('^1[aa_admin] état du joueur %s : %s^0'):format(tostring(src), tostring(state)))
        return { staff = false }
    end
    return state
end)

-- Permissions réglées en jeu --------------------------------------------------

function AAAdmin.LoadOverrides()
    Overrides = {}
    local rows = MySQL.query.await('SELECT grp, action, allowed FROM aa_admin_permissions') or {}
    for _, row in ipairs(rows) do
        if Permissions.Actions[row.action] then
            Overrides[row.grp] = Overrides[row.grp] or {}
            Overrides[row.grp][row.action] = tonumber(row.allowed) == 1
        end
    end
end

function AAAdmin.GetOverrides()
    return Overrides
end

function AAAdmin.SetOverride(group, action, allowed, noPush)
    if allowed == nil then
        MySQL.update.await('DELETE FROM aa_admin_permissions WHERE grp = ? AND action = ?', { group, action })
        if Overrides[group] then Overrides[group][action] = nil end
    else
        MySQL.insert.await([[
            INSERT INTO aa_admin_permissions (action, allowed, grp) VALUES (?, ?, ?)
            ON DUPLICATE KEY UPDATE allowed = VALUES(allowed)
        ]], { action, allowed and 1 or 0, group })
        Overrides[group] = Overrides[group] or {}
        Overrides[group][action] = allowed == true
    end
    if not noPush then AAAdmin.PushStateAll() end
end

-- Service --------------------------------------------------------------------

local function closeDutySession(src, identifier, name)
    local started = dutySince[src]
    dutySince[src] = nil
    if not started or not identifier then return end
    local seconds = os.time() - started
    if seconds < 60 then return end
    MySQL.insert('INSERT INTO aa_admin_duty_sessions (identifier, name, started_at, seconds) VALUES (?, ?, FROM_UNIXTIME(?), ?)', {
        identifier, name, started, seconds,
    })
end

function AAAdmin.SetDuty(src, state, silent)
    local p = AAAdmin.Players[src]
    if not p then return false end
    state = state == true
    if (AAAdmin.Duty[src] == true) == state then return state end

    AAAdmin.Duty[src] = state or nil
    if state then
        dutySince[src] = os.time()
    else
        closeDutySession(src, p.identifier, p.name)
    end

    if Config.Duty.remember then
        MySQL.insert([[
            INSERT INTO aa_admin_duty (identifier, on_duty) VALUES (?, ?)
            ON DUPLICATE KEY UPDATE on_duty = VALUES(on_duty)
        ]], { p.identifier, state and 1 or 0 })
    end

    if not silent then
        AAAdmin.Log(src, state and 'duty_on' or 'duty_off', p.identifier, p.name, nil)
    end
    AAAdmin.PushState(src)
    TriggerClientEvent('aa_admin:dutyChanged', src, state)
    AAAdmin.Emit('dutyChanged', src, state)
    return state
end

function AAAdmin.DutySince(src)
    return dutySince[src]
end

AAAdmin.On('playerLoaded', function(src, entry)
    if not AAAdmin.IsStaff(src) then
        AAAdmin.PushState(src)
        return
    end
    if Config.Duty.remember then
        -- une erreur SQL ne doit pas empêcher l'envoi de l'état (sinon le menu ne s'ouvre plus)
        local okDuty, onDuty = pcall(MySQL.scalar.await, 'SELECT on_duty FROM aa_admin_duty WHERE identifier = ?', { entry.identifier })
        if okDuty and tonumber(onDuty) == 1 then
            AAAdmin.Duty[src] = true
            dutySince[src] = os.time()
        end
    end
    AAAdmin.PushState(src)
end)

AAAdmin.On('groupChanged', function(src)
    if not AAAdmin.IsStaff(src) and AAAdmin.Duty[src] then
        local p = AAAdmin.Players[src]
        AAAdmin.Duty[src] = nil
        closeDutySession(src, p and p.identifier, p and p.name)
        TriggerClientEvent('aa_admin:dutyChanged', src, false)
    end
    AAAdmin.PushState(src)
end)

AAAdmin.On('playerDropped', function(src, entry)
    if AAAdmin.Duty[src] then
        closeDutySession(src, entry.identifier, entry.name)
    end
    AAAdmin.Duty[src] = nil
    wasStaff[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(AAAdmin.Duty) do
        local p = AAAdmin.Players[src]
        if p then closeDutySession(src, p.identifier, p.name) end
    end
end)

-- Exports (compatibles avec l'ancienne version) ------------------------------

exports('CanAccessPanel', function(src) return AAAdmin.HasPerm(src, 'panel_open') end)
exports('IsOwnerLicense', function(src)
    local _, level = AAAdmin.GetRank(src)
    return level >= AAAdmin.OWNER_LEVEL
end)
exports('GetEffectiveGroup', function(src)
    local group = AAAdmin.GetRank(src)
    return group
end)
exports('HasPermission', function(src, action) return AAAdmin.HasPerm(src, action) end)
exports('IsOnDuty', function(src) return AAAdmin.Duty[src] == true end)
exports('IsStaff', function(src) return AAAdmin.IsStaff(src) end)

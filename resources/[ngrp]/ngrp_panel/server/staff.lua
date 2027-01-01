-- Staff : en ligne, équipe (membres et temps de service), grades et leurs permissions, lieux de TP

local function srcByLicense(license)
    for src, p in pairs(AAAdmin.Players) do
        if p.ids and p.ids.license == license then return src end
    end
    return nil
end

local function placeholders(n)
    local t = {}
    for i = 1, n do t[i] = '?' end
    return table.concat(t, ',')
end

AAAdmin.Rpc('staff.online', { perm = 'staff_view', duty = false, cooldown = 300 }, function()
    local list = {}
    local now = os.time()
    for src, p in pairs(AAAdmin.Players) do
        local group, level = AAAdmin.GetRank(src)
        if level > 0 then
            local since = AAAdmin.DutySince(src)
            list[#list + 1] = {
                id = src, name = p.name, fivem = p.fivemName, group = group, groupLabel = AAAdmin.GroupLabel(group), level = level,
                duty = AAAdmin.Duty[src] == true, dutyFor = since and (now - since) or nil,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    return list
end)

-- Équipe ---------------------------------------------------------------------------------

AAAdmin.Rpc('staff.all', { perm = 'staff_manage', duty = false, cooldown = 800 }, function()
    local byLicense = {}
    local list = {}
    local function add(license, grade, name, origin, identifier)
        if not license or byLicense[license] or not AAAdmin.Groups[grade] then return end
        local g = AAAdmin.Groups[grade]
        local row = {
            license = license, grade = grade, gradeLabel = g.label, color = g.color, level = g.level,
            name = name or license, origin = origin, identifier = identifier, week = 0, month = 0,
            -- grade du handling reçu seulement par ESX : la page Handling reste fermée pour ce membre
            handlingClosed = origin == 'esx' and Permissions.Actions.vehicle_handling.only[grade] or nil,
        }
        byLicense[license] = row
        list[#list + 1] = row
    end

    for license, grade in pairs(AAAdmin.AllMembers()) do add(license, grade, nil, 'panel') end
    local names = MySQL.query.await('SELECT license, name FROM aa_admin_staff') or {}
    for _, r in ipairs(names) do
        if byLicense[r.license] and r.name then byLicense[r.license].name = r.name end
    end

    -- Anciens rangs portés par le groupe ESX
    if Config.StaffFromEsxGroup ~= false then
        local grades = {}
        for name in pairs(AAAdmin.Groups) do grades[#grades + 1] = name end
        if #grades > 0 then
            local rows = MySQL.query.await(('SELECT identifier, firstname, lastname, `group` FROM users WHERE `group` IN (%s)'):format(placeholders(#grades)), grades) or {}
            for _, r in ipairs(rows) do
                add(AAAdmin.LicenseKey(nil, r.identifier), r.group, AAAdmin.RowName(r), 'esx', r.identifier)
            end
        end
    end
    if #list == 0 then return {} end

    -- Temps de service (sessions enregistrées par personnage → regroupées par license)
    local hashes = {}
    for _, row in ipairs(list) do hashes[#hashes + 1] = AAAdmin.HashOf(row.license) end
    local stats = MySQL.query.await(([[
        SELECT SUBSTRING_INDEX(identifier, ':', -1) AS h,
            SUM(CASE WHEN started_at >= (NOW() - INTERVAL 7 DAY) THEN seconds ELSE 0 END) AS week,
            SUM(seconds) AS month
        FROM aa_admin_duty_sessions
        WHERE started_at >= (NOW() - INTERVAL 30 DAY) AND SUBSTRING_INDEX(identifier, ':', -1) IN (%s)
        GROUP BY h
    ]]):format(placeholders(#hashes)), hashes) or {}
    local statByHash = {}
    for _, s in ipairs(stats) do statByHash[s.h] = s end

    local licenses = {}
    for _, row in ipairs(list) do licenses[#licenses + 1] = row.license end
    local seen = MySQL.query.await(('SELECT license, MAX(UNIX_TIMESTAMP(last_seen)) AS ls FROM aa_admin_players WHERE license IN (%s) GROUP BY license'):format(placeholders(#licenses)), licenses) or {}
    local seenBy = {}
    for _, s in ipairs(seen) do seenBy[s.license] = s.ls end

    local now = os.time()
    for _, row in ipairs(list) do
        local s = statByHash[AAAdmin.HashOf(row.license)]
        row.week = s and tonumber(s.week) or 0
        row.month = s and tonumber(s.month) or 0
        row.lastSeen = seenBy[row.license]
        local src = srcByLicense(row.license)
        if src then
            row.online = true
            row.id = src
            row.name = AAAdmin.GetPlayerName(src)
            local since = AAAdmin.DutySince(src)
            if since then
                row.duty = true
                row.week = row.week + (now - since)
                row.month = row.month + (now - since)
            end
        end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return tostring(a.name) < tostring(b.name)
    end)
    return list
end)

--- Change / retire le grade d'un membre connu par sa license (liste Équipe)
AAAdmin.Rpc('staff.setMember', { perm = 'group_set', cooldown = 500 }, function(src, data)
    local license = AAAdmin.Str(data.license, 64)
    local group = AAAdmin.Str(data.group, 50)
    if not license:match('^license:[%w]+$') then return false, 'invalid' end
    if group == 'owner' or not AAAdmin.CanAssignGroup(src, group) then return false, 'no_permission' end
    local _, myLevel = AAAdmin.GetRank(src)
    local current = AAAdmin.MemberGrade(license)
    local online = srcByLicense(license)
    local currentLevel = online and select(2, AAAdmin.GetRank(online)) or AAAdmin.GroupLevel(current)
    -- hors ligne sans rang dans le panel : son rang peut venir du groupe ESX d'un de ses personnages
    if not online and not current and Config.StaffFromEsxGroup ~= false then
        local rows = MySQL.query.await('SELECT `group` FROM users WHERE identifier LIKE ?', { '%' .. AAAdmin.HashOf(license) }) or {}
        for _, row in ipairs(rows) do
            local grade = AAAdmin.Groups[row.group]
            if grade then currentLevel = math.max(currentLevel, grade.level) end
        end
    end
    if myLevel < AAAdmin.OWNER_LEVEL and currentLevel >= myLevel then return false, 'protected' end
    if AAAdmin.IsProtectedIdentity({ license = license }, nil) and myLevel < AAAdmin.OWNER_LEVEL then return false, 'protected' end

    local name = AAAdmin.Str(data.name, 128)
    AAAdmin.SetMember(license, group ~= 'user' and group or nil, name ~= '' and name or nil, AAAdmin.GetPlayerName(src))
    if group == 'user' and data.identifier and Config.StaffFromEsxGroup ~= false then
        local identifier = AAAdmin.Str(data.identifier, 64)
        if online then
            local xPlayer = AAAdmin.GetXPlayer(online)
            if xPlayer and AAAdmin.Groups[xPlayer.group] then xPlayer.setGroup('user') end
        elseif identifier ~= '' and AAAdmin.LicenseKey(nil, identifier) == license then
            -- seulement un personnage de ce membre, et seulement si son groupe ESX est un grade du panel
            local esxGroup = MySQL.scalar.await('SELECT `group` FROM users WHERE identifier = ?', { identifier })
            if esxGroup and AAAdmin.Groups[esxGroup] then
                -- rang venu de ZEX : /setgroup
            end
        end
    end
    AAAdmin.Log(src, 'set_group', license, name ~= '' and name or nil, {
        ancien = AAAdmin.GroupLabel(current), nouveau = group == 'user' and 'aucun (retiré du staff)' or AAAdmin.GroupLabel(group),
    })
    return true
end)

-- Grades -----------------------------------------------------------------------------------

local function slug(label)
    local s = label:lower()
    local map = { ['à'] = 'a', ['â'] = 'a', ['ä'] = 'a', ['é'] = 'e', ['è'] = 'e', ['ê'] = 'e', ['ë'] = 'e', ['î'] = 'i', ['ï'] = 'i',
        ['ô'] = 'o', ['ö'] = 'o', ['ù'] = 'u', ['û'] = 'u', ['ü'] = 'u', ['ç'] = 'c' }
    for from, to in pairs(map) do s = s:gsub(from, to) end
    s = s:gsub('[^%w]+', '_'):gsub('^_+', ''):gsub('_+$', '')
    if s == '' then s = 'grade' end
    return s:sub(1, 30)
end

AAAdmin.Rpc('groups.list', { perm = { 'staff_manage', 'group_set', 'staff_outfit_manage' }, duty = false, cooldown = 300 }, function(src)
    -- Membres par grade : rangs donnés dans le panel + rangs portés par le groupe ESX (une fois par joueur)
    local counts, seen = {}, {}
    for license, grade in pairs(AAAdmin.AllMembers()) do
        if AAAdmin.Groups[grade] then counts[grade] = (counts[grade] or 0) + 1 end
        seen[license] = true
    end
    if Config.StaffFromEsxGroup ~= false then
        local grades = {}
        for name in pairs(AAAdmin.Groups) do grades[#grades + 1] = name end
        if #grades > 0 then
            local rows = MySQL.query.await(('SELECT identifier, `group` FROM users WHERE `group` IN (%s)'):format(placeholders(#grades)), grades) or {}
            for _, row in ipairs(rows) do
                local key = AAAdmin.LicenseKey(nil, row.identifier)
                if key and not seen[key] then
                    seen[key] = true
                    counts[row.group] = (counts[row.group] or 0) + 1
                end
            end
        end
    end
    local list = AAAdmin.GroupList()
    for _, g in ipairs(list) do
        g.members = counts[g.name] or 0
        g.outfit = AAAdmin.OutfitFlags(g.name)
    end
    -- L'owner peut aussi donner une tenue au rang owner (pas de permissions à régler : il a tout)
    local _, myLevel = AAAdmin.GetRank(src)
    if myLevel >= AAAdmin.OWNER_LEVEL then
        list[#list + 1] = {
            name = 'owner', label = Config.OwnerLabel, color = Config.OwnerColor, level = AAAdmin.OWNER_LEVEL,
            fixed = true, members = 0, outfit = AAAdmin.OutfitFlags('owner'),
        }
    end
    return list
end)

AAAdmin.Rpc('groups.save', { perm = 'staff_manage', cooldown = 500 }, function(src, data)
    local label = AAAdmin.Str(data.label, 32)
    if #label < 2 then return false, 'invalid_name' end
    local color = AAAdmin.Str(data.color, 7)
    if not color:match('^#%x%x%x%x%x%x$') then color = '#64748b' end
    local level = AAAdmin.Int(data.level, 1, 99)
    if not level then return false, 'invalid_level' end
    local _, myLevel = AAAdmin.GetRank(src)
    if myLevel < AAAdmin.OWNER_LEVEL and level >= myLevel then return false, 'level_too_high' end

    local name = data.name and AAAdmin.Str(data.name, 50) or nil
    local existing = name and AAAdmin.Groups[name]
    local tier
    if existing then
        if not AAAdmin.CanManageGroup(src, name) then return false, 'protected' end
        tier = existing.tier
    else
        local base = slug(label)
        name = base
        local n = 2
        while AAAdmin.Groups[name] or name == 'user' or name == 'owner' do
            name = ('%s_%d'):format(base:sub(1, 27), n)
            n = n + 1
        end
        -- un grade qui ouvre le handling ne peut être créé que par l'owner
        if myLevel < AAAdmin.OWNER_LEVEL and Permissions.Actions.vehicle_handling.only[name] then return false, 'no_permission' end
        tier = 0
        local from = data.copyFrom and AAAdmin.Groups[data.copyFrom]
        if from then
            if not AAAdmin.CanManageGroup(src, from.name) then return false, 'protected' end
            tier = from.tier
        end
    end

    local copy = not existing and data.copyFrom and AAAdmin.Groups[data.copyFrom] ~= nil
    AAAdmin.SaveGroup({ name = name, label = label, color = color, level = level, tier = tier }, copy)
    if copy then
        AAAdmin.CopyGroupPerms(data.copyFrom, name)
        AAAdmin.PushStateAll()
    end
    AAAdmin.Log(src, existing and 'group_edit' or 'group_create', nil, nil, {
        grade = label, identifiant = name, niveau = level, copie_de = (not existing and data.copyFrom) and AAAdmin.GroupLabel(data.copyFrom) or nil,
    })
    return { name = name }
end)

AAAdmin.Rpc('groups.delete', { perm = 'staff_manage', cooldown = 1000 }, function(src, data)
    local name = AAAdmin.Str(data.name, 50)
    local g = AAAdmin.Groups[name]
    if not g then return false, 'not_found' end
    if not AAAdmin.CanManageGroup(src, name) then return false, 'protected' end
    AAAdmin.DeleteGroup(name)
    AAAdmin.Log(src, 'group_delete', nil, nil, { grade = g.label, identifiant = name })
    return true
end)

-- Permissions d'un grade --------------------------------------------------------------------

AAAdmin.Rpc('perms.get', { perm = 'staff_manage', duty = false }, function(src, data)
    local name = AAAdmin.Str(data.group, 50)
    local g = AAAdmin.Groups[name]
    if not g then return false, 'not_found' end
    local overrides = AAAdmin.GetOverrides()[name] or {}
    local actions = {}
    for _, action in ipairs(Permissions.Ordered) do
        local custom = overrides[action.id] ~= nil and not action.only
        actions[#actions + 1] = {
            id = action.id, label = action.label, cat = action.cat,
            allowed = AAAdmin.GroupHasPerm(name, action.id),
            custom = custom,
            byDefault = g.tier >= action.level,
            grantable = not action.only and AAAdmin.HasPerm(src, action.id),
            locked = action.only ~= nil,
        }
    end
    return {
        group = { name = g.name, label = g.label, color = g.color, level = g.level },
        canEdit = AAAdmin.CanManageGroup(src, name),
        categories = Permissions.Categories,
        actions = actions,
    }
end)

local function applyPerm(src, group, action, value)
    local def = Permissions.Actions[action]
    if not def then return false end
    -- « autoriser », ou « par défaut » quand le défaut autorise : seulement un droit qu'on a soi-même
    local grants = value == true or (value == nil and AAAdmin.Groups[group].tier >= def.level)
    if grants and not AAAdmin.HasPerm(src, action) then return false end
    AAAdmin.SetOverride(group, action, value, true)
    return true
end

--- { group, action | actions = {…}, allowed = true/false, reset = true }
AAAdmin.Rpc('perms.set', { perm = 'staff_manage', cooldown = 100 }, function(src, data)
    local group = AAAdmin.Str(data.group, 50)
    if not AAAdmin.Groups[group] then return false, 'not_found' end
    if not AAAdmin.CanManageGroup(src, group) then return false, 'protected' end
    local value = nil
    if not data.reset then value = data.allowed == true end
    local asked = type(data.actions) == 'table' and data.actions or { data.action }
    local list = {} -- sans les droits verrouillés, qui ne se règlent pas en jeu
    for i = 1, math.min(#asked, 200) do
        local def = Permissions.Actions[tostring(asked[i])]
        if not (def and def.only) then list[#list + 1] = asked[i] end
    end
    local changed, refused = 0, 0
    for i = 1, math.min(#list, 200) do
        if applyPerm(src, group, tostring(list[i]), value) then changed = changed + 1 else refused = refused + 1 end
    end
    if changed == 0 then return false, 'no_permission' end
    AAAdmin.PushStateAll()
    AAAdmin.Log(src, 'perm_set', nil, nil, {
        grade = AAAdmin.GroupLabel(group),
        permission = #list == 1 and Permissions.Actions[tostring(list[1])] and Permissions.Actions[tostring(list[1])].label or (changed .. ' permissions'),
        valeur = data.reset and 'par défaut' or (value and 'autorisé' or 'refusé'),
    })
    return { changed = changed, refused = refused }
end)

-- Lieux de TP -------------------------------------------------------------------------------

AAAdmin.Rpc('places.list', { perm = 'self_teleport', duty = false }, function()
    local list = {}
    for i, place in ipairs(Config.Places or {}) do
        list[#list + 1] = { id = 'c' .. i, label = place.label, x = place.coords.x, y = place.coords.y, z = place.coords.z, w = place.coords.w, fixed = true }
    end
    for _, row in ipairs(MySQL.query.await('SELECT id, label, x, y, z, w, created_by FROM aa_admin_teleports ORDER BY label') or {}) do
        list[#list + 1] = { id = row.id, label = row.label, x = row.x, y = row.y, z = row.z, w = row.w, by = row.created_by }
    end
    return list
end)

AAAdmin.Rpc('places.add', { perm = 'teleports_manage', cooldown = 1000 }, function(src, data)
    local label = AAAdmin.Str(data.label, 64)
    if label == '' then return false, 'empty' end
    local c = AAAdmin.PedCoords(src)
    if not c then return false, 'failed' end
    local id = MySQL.insert.await('INSERT INTO aa_admin_teleports (label, x, y, z, w, created_by) VALUES (?, ?, ?, ?, ?, ?)', {
        label, c.x, c.y, c.z, c.w, AAAdmin.GetPlayerName(src),
    })
    AAAdmin.Log(src, 'teleport_add', nil, nil, { lieu = label, coords = ('%.1f, %.1f, %.1f'):format(c.x, c.y, c.z) })
    return { id = id }
end)

AAAdmin.Rpc('places.remove', { perm = 'teleports_manage', cooldown = 500 }, function(src, data)
    local id = AAAdmin.Int(data.id, 1)
    if not id then return false, 'invalid' end
    local label = MySQL.scalar.await('SELECT label FROM aa_admin_teleports WHERE id = ?', { id })
    if not label then return false, 'not_found' end
    MySQL.update.await('DELETE FROM aa_admin_teleports WHERE id = ?', { id })
    AAAdmin.Log(src, 'teleport_remove', nil, nil, { lieu = label })
    return true
end)

-- Outils développeur ------------------------------------------------------------------------

AAAdmin.Rpc('dev.context', { perm = 'dev_tools', duty = false }, function(src)
    local p = AAAdmin.Players[src]
    return {
        id = src, identifier = p and p.identifier, license = p and p.ids.license, group = AAAdmin.GetRank(src),
        bucket = GetPlayerRoutingBucket(src),
    }
end)

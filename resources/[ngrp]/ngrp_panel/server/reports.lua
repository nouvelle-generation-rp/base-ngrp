-- Reports joueurs (/report) + chat staff

local Open = {}          -- [id] = report ouvert ou pris (avec ses messages)
local lastReportAt = {}  -- [identifier] = os.time() du dernier report
local StaffChat = {}     -- 100 derniers messages du chat staff

local function staffRecipients()
    return AAAdmin.StaffWith('reports_view', false)
end

local function summary(r)
    return {
        id = r.id, author = r.authorName, authorIdentifier = r.authorIdentifier, category = r.category,
        message = r.message, status = r.status, claimedBy = r.claimedName, ts = r.ts,
        online = AAAdmin.ByIdentifier[r.authorIdentifier] ~= nil,
        authorId = AAAdmin.ByIdentifier[r.authorIdentifier],
        count = #r.messages,
    }
end

function AAAdmin.OpenReportCount()
    local n = 0
    for _, r in pairs(Open) do
        if r.status == 'open' then n = n + 1 end
    end
    return n
end

--- Prévient le staff (panel rafraîchi + notification) et l'auteur si besoin
local function broadcast(report, event, extra)
    local payload = { event = event, report = summary(report), extra = extra, openCount = AAAdmin.OpenReportCount() }
    local offDuty = Config.Reports.notifyOffDuty ~= false
    for _, src in ipairs(staffRecipients()) do
        -- 2e argument : faut-il le prévenir (popup / son) ? Le panel est rafraîchi dans tous les cas
        TriggerClientEvent('aa_admin:reportEvent', src, payload, offDuty or AAAdmin.Duty[src] == true)
    end
    local authorSrc = AAAdmin.ByIdentifier[report.authorIdentifier]
    if authorSrc then
        TriggerClientEvent('aa_admin:myReport', authorSrc, AAAdmin.ReportForPlayer(report), event)
    end
end

function AAAdmin.ReportForPlayer(report)
    if not report then return nil end
    return {
        id = report.id, category = report.category, message = report.message, status = report.status,
        claimedBy = report.claimedName, ts = report.ts, messages = report.messages,
    }
end

local function loadOpen()
    Open = {}
    local rows = MySQL.query.await([[
        SELECT id, author_identifier, author_name, category, message, `status`, claimed_by, claimed_name, UNIX_TIMESTAMP(created_at) AS ts
        FROM aa_admin_reports WHERE `status` IN ('open', 'claimed')
    ]]) or {}
    for _, row in ipairs(rows) do
        Open[row.id] = {
            id = row.id, authorIdentifier = row.author_identifier, authorName = row.author_name, category = row.category,
            message = row.message, status = row.status, claimedBy = row.claimed_by, claimedName = row.claimed_name,
            ts = row.ts, messages = {},
        }
    end
    if next(Open) then
        local msgs = MySQL.query.await([[
            SELECT m.report_id, m.author_name, m.staff, m.message, UNIX_TIMESTAMP(m.created_at) AS ts
            FROM aa_admin_report_messages m JOIN aa_admin_reports r ON r.id = m.report_id
            WHERE r.status IN ('open', 'claimed') ORDER BY m.id
        ]]) or {}
        for _, m in ipairs(msgs) do
            local r = Open[m.report_id]
            if r then r.messages[#r.messages + 1] = { author = m.author_name, staff = tonumber(m.staff) == 1, message = m.message, ts = m.ts } end
        end
    end
end
AAAdmin.LoadReports = loadOpen

local function findOpenFor(identifier)
    for _, r in pairs(Open) do
        if r.authorIdentifier == identifier then return r end
    end
    return nil
end

local function addMessage(report, author, isStaff, message)
    local entry = { author = author, staff = isStaff, message = message, ts = os.time() }
    report.messages[#report.messages + 1] = entry
    if #report.messages > 200 then table.remove(report.messages, 1) end
    MySQL.insert('INSERT INTO aa_admin_report_messages (author_name, staff, message, report_id) VALUES (?, ?, ?, ?)', {
        author, isStaff and 1 or 0, message, report.id,
    })
    return entry
end

-- Joueur ----------------------------------------------------------------------------------

AAAdmin.Rpc('report.mine', { public = true, cooldown = 500 }, function(src)
    local p = AAAdmin.Players[src]
    if not p then return false, 'not_loaded' end
    return { report = AAAdmin.ReportForPlayer(findOpenFor(p.identifier)), categories = Config.Reports.categories }
end)

AAAdmin.Rpc('report.create', { public = true, cooldown = 3000 }, function(src, data)
    local p = AAAdmin.Players[src]
    if not p then return false, 'not_loaded' end
    if findOpenFor(p.identifier) then return false, 'already_open' end
    local wait = (lastReportAt[p.identifier] or 0) + (Config.Reports.cooldownSeconds or 60) - os.time()
    if wait > 0 then return false, 'cooldown' end

    local message = AAAdmin.Str(data.message, Config.Reports.maxLength or 500)
    if #message < 3 then return false, 'empty' end
    local category = AAAdmin.Str(data.category, 64)
    local valid = false
    for _, c in ipairs(Config.Reports.categories) do
        if c == category then valid = true break end
    end
    if not valid then category = Config.Reports.categories[#Config.Reports.categories] or 'Autre' end

    local id = MySQL.insert.await('INSERT INTO aa_admin_reports (author_name, category, message, author_identifier) VALUES (?, ?, ?, ?)', {
        p.name, category, message, p.identifier,
    })
    if not id then return false, 'failed' end
    lastReportAt[p.identifier] = os.time()

    local report = {
        id = id, authorIdentifier = p.identifier, authorName = p.name, category = category, message = message,
        status = 'open', ts = os.time(), messages = {},
    }
    Open[id] = report
    broadcast(report, 'new')
    AAAdmin.Log(src, 'report_new', p.identifier, p.name, { report = id, categorie = category, message = message })
    return AAAdmin.ReportForPlayer(report)
end)

AAAdmin.Rpc('report.reply', { public = true, cooldown = 1500 }, function(src, data)
    local p = AAAdmin.Players[src]
    if not p then return false, 'not_loaded' end
    local report = findOpenFor(p.identifier)
    if not report then return false, 'not_found' end
    local message = AAAdmin.Str(data.message, Config.Reports.maxLength or 500)
    if message == '' then return false, 'empty' end
    addMessage(report, p.name, false, message)
    broadcast(report, 'message', { author = p.name, message = message })
    return AAAdmin.ReportForPlayer(report)
end)

AAAdmin.Rpc('report.closeMine', { public = true, cooldown = 1000 }, function(src)
    local p = AAAdmin.Players[src]
    if not p then return false, 'not_loaded' end
    local report = findOpenFor(p.identifier)
    if not report then return false, 'not_found' end
    report.status = 'closed'
    Open[report.id] = nil
    MySQL.update('UPDATE aa_admin_reports SET `status` = ?, closed_at = NOW(), closed_by = ? WHERE id = ?', { 'closed', p.name, report.id })
    broadcast(report, 'closed', { by = p.name })
    return true
end)

-- Staff -----------------------------------------------------------------------------------

AAAdmin.Rpc('reports.list', { perm = 'reports_view', duty = false, cooldown = 300 }, function(_, data)
    if data.closed then
        local rows = MySQL.query.await([[
            SELECT id, author_name AS author, author_identifier AS authorIdentifier, category, message, `status`,
                   claimed_name AS claimedBy, closed_by AS closedBy, UNIX_TIMESTAMP(created_at) AS ts, UNIX_TIMESTAMP(closed_at) AS closedTs
            FROM aa_admin_reports WHERE `status` = 'closed' ORDER BY id DESC LIMIT 100
        ]]) or {}
        return rows
    end
    local list = {}
    for _, r in pairs(Open) do list[#list + 1] = summary(r) end
    table.sort(list, function(a, b) return a.id > b.id end)
    return list
end)

AAAdmin.Rpc('reports.get', { perm = 'reports_view', duty = false, cooldown = 150 }, function(_, data)
    local id = AAAdmin.Int(data.id, 1)
    if not id then return false, 'invalid' end
    local r = Open[id]
    if r then
        local s = summary(r)
        s.messages = r.messages
        return s
    end
    local row = MySQL.single.await([[
        SELECT id, author_name AS author, author_identifier AS authorIdentifier, category, message, `status`, claimed_name AS claimedBy,
               closed_by AS closedBy, UNIX_TIMESTAMP(created_at) AS ts FROM aa_admin_reports WHERE id = ?
    ]], { id })
    if not row then return false, 'not_found' end
    local msgs = MySQL.query.await('SELECT author_name AS author, staff, message, UNIX_TIMESTAMP(created_at) AS ts FROM aa_admin_report_messages WHERE report_id = ? ORDER BY id', { id }) or {}
    for _, m in ipairs(msgs) do m.staff = tonumber(m.staff) == 1 end
    row.messages = msgs
    return row
end)

AAAdmin.Rpc('reports.claim', { perm = 'reports_manage', cooldown = 500 }, function(src, data)
    local r = Open[AAAdmin.Int(data.id, 1) or -1]
    if not r then return false, 'not_found' end
    local p = AAAdmin.Players[src]
    r.status = 'claimed'
    r.claimedBy = p.identifier
    r.claimedName = p.name
    MySQL.update('UPDATE aa_admin_reports SET `status` = ?, claimed_name = ?, claimed_by = ? WHERE id = ?', { 'claimed', p.name, p.identifier, r.id })
    addMessage(r, p.name, true, ('%s a pris ton report en charge.'):format(p.name))
    broadcast(r, 'claimed', { by = p.name })
    AAAdmin.Log(src, 'report_claim', r.authorIdentifier, r.authorName, { report = r.id })
    return true
end)

AAAdmin.Rpc('reports.reply', { perm = 'reports_manage', cooldown = 800 }, function(src, data)
    local r = Open[AAAdmin.Int(data.id, 1) or -1]
    if not r then return false, 'not_found' end
    local message = AAAdmin.Str(data.message, 1000)
    if message == '' then return false, 'empty' end
    local name = AAAdmin.GetPlayerName(src)
    addMessage(r, name, true, message)
    broadcast(r, 'message', { author = name, message = message, staff = true })
    AAAdmin.Log(src, 'report_reply', r.authorIdentifier, r.authorName, { report = r.id, message = message })
    return true
end)

AAAdmin.Rpc('reports.close', { perm = 'reports_manage', cooldown = 500 }, function(src, data)
    local r = Open[AAAdmin.Int(data.id, 1) or -1]
    if not r then return false, 'not_found' end
    local name = AAAdmin.GetPlayerName(src)
    r.status = 'closed'
    Open[r.id] = nil
    MySQL.update('UPDATE aa_admin_reports SET `status` = ?, closed_at = NOW(), closed_by = ? WHERE id = ?', { 'closed', name, r.id })
    broadcast(r, 'closed', { by = name })
    AAAdmin.Log(src, 'report_close', r.authorIdentifier, r.authorName, { report = r.id })
    return true
end)

-- Chat staff ------------------------------------------------------------------------------

function AAAdmin.StaffChatSend(src, message)
    local group = AAAdmin.GetRank(src)
    local entry = {
        name = AAAdmin.GetPlayerName(src), group = AAAdmin.GroupLabel(group), color = AAAdmin.GroupColor(group),
        message = message, ts = os.time(), id = src,
    }
    StaffChat[#StaffChat + 1] = entry
    if #StaffChat > 100 then table.remove(StaffChat, 1) end
    for _, target in ipairs(AAAdmin.StaffWith('staff_chat', false)) do
        TriggerClientEvent('aa_admin:staffChat', target, entry)
    end
end

AAAdmin.Rpc('staffchat.send', { perm = 'staff_chat', duty = false, cooldown = 700 }, function(src, data)
    local message = AAAdmin.Str(data.message, 300)
    if message == '' then return false, 'empty' end
    AAAdmin.StaffChatSend(src, message)
    return true
end)

AAAdmin.Rpc('staffchat.history', { perm = 'staff_chat', duty = false }, function()
    return StaffChat
end)

-- Nouveau staff connecté : nombre de reports en attente
local function sendCount(src, notify)
    if not AAAdmin.HasPerm(src, 'reports_view') then return end
    local n = AAAdmin.OpenReportCount()
    TriggerClientEvent('aa_admin:reportEvent', src, { event = 'count', openCount = n }, false)
    if notify and n > 0 then
        AAAdmin.Notify(src, ('%d report(s) en attente.'):format(n), 'report', 'Reports')
    end
end

AAAdmin.On('playerLoaded', function(src)
    SetTimeout(8000, function() sendCount(src, true) end)
end)

AAAdmin.On('groupChanged', function(src)
    SetTimeout(500, function() sendCount(src, false) end)
end)

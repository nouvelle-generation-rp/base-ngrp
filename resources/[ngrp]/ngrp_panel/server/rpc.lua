-- Point d'entrée unique de toutes les actions du panel : droits, service, cible et hiérarchie
-- sont vérifiés ici, une seule fois, pour chaque action.

AAAdmin.Handlers = {}
local lastCall = {}

--- @param name string
--- @param opts table { perm = 'x' | {'x','y'}, duty = bool (défaut true), public = bool,
---                     target = 'online' | 'any', hostile = bool, cooldown = ms }
--- @param fn function(src, data, ctx) → résultat | false, 'code'
function AAAdmin.Rpc(name, opts, fn)
    AAAdmin.Handlers[name] = { opts = opts or {}, fn = fn }
end

local function fail(code)
    return { ok = false, error = code }
end

local function hasAnyPerm(src, perm)
    if type(perm) == 'string' then return AAAdmin.HasPerm(src, perm) end
    for i = 1, #perm do
        if AAAdmin.HasPerm(src, perm[i]) then return true end
    end
    return false
end

--- Joueur ciblé : en ligne (cache) ou hors ligne (table users)
function AAAdmin.ResolvePlayer(targetId, identifier)
    targetId = tonumber(targetId)
    if targetId and targetId > 0 then
        local p = AAAdmin.Players[targetId]
        if p then
            return { online = true, src = p.src, identifier = p.identifier, name = p.name, group = p.group, owner = p.owner, ids = p.ids }
        end
    end

    if type(identifier) == 'string' and identifier ~= '' then
        identifier = identifier:sub(1, 64)
        local p = AAAdmin.GetPlayerByIdentifier(identifier)
        if p then
            return { online = true, src = p.src, identifier = p.identifier, name = p.name, group = p.group, owner = p.owner, ids = p.ids }
        end
        local row = AAAdmin.GetUserRow(identifier)
        if row then
            return { online = false, identifier = row.identifier, name = AAAdmin.RowName(row), group = row.group or 'user', row = row }
        end
    end
    return nil
end

function AAAdmin.RowName(row)
    if not row then return 'Inconnu' end
    local full = ((row.firstname or '') .. ' ' .. (row.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
    if full ~= '' then return full end
    return row.identifier or 'Inconnu'
end

local USER_COLUMNS = { 'identifier', 'firstname', 'lastname', 'group', 'job', 'job_grade', 'accounts', 'dateofbirth', 'sex', 'height', 'phone_number', 'created_at', 'last_seen' }

function AAAdmin.GetUserRow(identifier)
    if not identifier or identifier == '' then return nil end
    local cols = AAAdmin.DB.Select('users', USER_COLUMNS)
    if cols == '' then cols = '`identifier`' end
    return MySQL.single.await(('SELECT %s FROM users WHERE identifier = ? LIMIT 1'):format(cols), { identifier })
end

function AAAdmin.Call(src, name, data)
    local handler = AAAdmin.Handlers[name]
    if not handler then return fail('unknown_action') end
    local opts = handler.opts

    if not opts.public then
        if not AAAdmin.IsStaff(src) then return fail('no_access') end
        if opts.perm and not hasAnyPerm(src, opts.perm) then return fail('no_permission') end
        if opts.duty ~= false and AAAdmin.DutyRequired(src) and not AAAdmin.Duty[src] then return fail('off_duty') end
    end

    local now = GetGameTimer()
    local calls = lastCall[src]
    if not calls then
        calls = {}
        lastCall[src] = calls
    end
    local gap = opts.cooldown or 100
    if calls[name] and now - calls[name] < gap then return fail('too_fast') end
    calls[name] = now

    if type(data) ~= 'table' then data = {} end
    local ctx = { src = src }

    if opts.target then
        local target = AAAdmin.ResolvePlayer(data.targetId, data.identifier)
        if not target then return fail('not_found') end
        if opts.target == 'online' and not target.online then return fail('offline') end
        if opts.hostile and not AAAdmin.CanTarget(src, target) then return fail('protected') end
        if data.near then
            if not target.online then return fail('offline') end
            local a, b = GetPlayerPed(src), GetPlayerPed(target.src)
            if not a or a == 0 or not b or b == 0 or #(GetEntityCoords(a) - GetEntityCoords(b)) > ((Config.Target or {}).distance or 10.0) then
                return fail('too_far')
            end
        end
        ctx.target = target
    end

    local ok, result, err = pcall(handler.fn, src, data, ctx)
    if not ok then
        print(('^1[aa_admin] action %s : %s^0'):format(name, tostring(result)))
        return fail('server_error')
    end
    if result == false then return fail(err or 'failed') end
    return { ok = true, data = result }
end

--- Comme AAAdmin.Call, mais une erreur (SQL, ressource absente…) donne toujours une réponse
--- { ok = false, error = 'server_error' } au lieu de rien : sinon ox_lib ne répond pas au client
--- et le panel affiche « Le serveur ne répond pas ».
function AAAdmin.SafeCall(src, name, data)
    if type(name) ~= 'string' or #name > 64 then return fail('unknown_action') end
    local ok, result = pcall(AAAdmin.Call, src, name, data)
    if not ok then
        print(('^1[aa_admin] action %s (joueur %s) : %s^0'):format(name, tostring(src), tostring(result)))
        return fail('server_error')
    end
    if type(result) ~= 'table' then return fail('server_error') end
    return result
end

lib.callback.register('aa_admin:rpc', function(src, name, data)
    return AAAdmin.SafeCall(src, name, data)
end)

AddEventHandler('playerDropped', function()
    lastCall[source] = nil
end)

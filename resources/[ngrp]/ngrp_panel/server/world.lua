-- Serveur : annonces, météo / heure / blackout (ps_meteo), ressources, console, expulsion générale

AAAdmin.Rpc('server.announce', { perm = 'server_announce', cooldown = 3000 }, function(src, data)
    local message = AAAdmin.Str(data.message, 300)
    if message == '' then return false, 'empty' end
    local style = data.style == 'banner' and 'banner' or 'notify'
    TriggerClientEvent('aa_admin:showAnnounce', -1, Config.Announce.prefix, message, style, AAAdmin.GetPlayerName(src))
    AAAdmin.Log(src, 'announce', nil, nil, { message = message })
    return true
end)

-- Météo -----------------------------------------------------------------------------

local function weatherRes()
    local res = Config.Weather.resource
    if res and GetResourceState(res) == 'started' then return res end
    return nil
end

local validWeather = {}
for _, w in ipairs(Config.Weather.types) do validWeather[w] = true end

AAAdmin.Rpc('weather.get', { perm = { 'server_weather', 'server_time', 'server_blackout' }, duty = false }, function()
    local res = weatherRes()
    if not res then return { available = false } end
    local ok, state = pcall(function() return exports[res]:GetState() end)
    state = ok and type(state) == 'table' and state or {}
    local okB, blackout = pcall(function() return exports[res]:GetBlackout() end)
    return {
        available = true,
        weather = state.weather,
        hours = state.hours,
        mins = state.mins,
        blackout = okB and blackout == true or state.blackout == true,
        types = Config.Weather.types,
    }
end)

AAAdmin.Rpc('weather.set', { perm = 'server_weather', cooldown = 1500 }, function(src, data)
    local res = weatherRes()
    if not res then return false, 'missing_resource' end
    local weather = tostring(data.weather or ''):upper()
    if not validWeather[weather] then return false, 'invalid' end
    local ok, done = pcall(function() return exports[res]:SetWeather(weather) end)
    if not ok or done == false then return false, 'weather_locked' end
    AAAdmin.Log(src, 'weather', nil, nil, { meteo = weather })
    return true
end)

AAAdmin.Rpc('time.set', { perm = 'server_time', cooldown = 1500 }, function(src, data)
    local res = weatherRes()
    if not res then return false, 'missing_resource' end
    local h, m = AAAdmin.Int(data.hours, 0, 23), AAAdmin.Int(data.mins, 0, 59) or 0
    if not h then return false, 'invalid' end
    local ok, done = pcall(function() return exports[res]:SetTime(h, m) end)
    if not ok or done == false then return false, 'failed' end
    AAAdmin.Log(src, 'time', nil, nil, { heure = ('%02d:%02d'):format(h, m) })
    return true
end)

AAAdmin.Rpc('blackout.set', { perm = 'server_blackout', cooldown = 1500 }, function(src, data)
    local res = weatherRes()
    if not res then return false, 'missing_resource' end
    local state = data.state == true
    local ok = pcall(function() return exports[res]:SetBlackout(state) end)
    if not ok then return false, 'failed' end
    AAAdmin.Log(src, 'blackout', nil, nil, { actif = state })
    return true
end)

-- Ressources ----------------------------------------------------------------------------

local protected = {}
for _, name in ipairs(Config.Resources.protected or {}) do protected[name:lower()] = true end
protected[GetCurrentResourceName():lower()] = true

AAAdmin.Rpc('resources.list', { perm = 'server_resources', duty = false, cooldown = 500 }, function()
    local list = {}
    for i = 0, GetNumResources() - 1 do
        local name = GetResourceByFindIndex(i)
        if name then
            list[#list + 1] = {
                name = name,
                state = GetResourceState(name),
                protected = protected[name:lower()] == true,
                version = GetResourceMetadata(name, 'version', 0),
            }
        end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    return list
end)

AAAdmin.Rpc('resources.action', { perm = 'server_resources', cooldown = 1500 }, function(src, data)
    local name = AAAdmin.Str(data.name, 128)
    local action = data.action
    local state = GetResourceState(name)
    if name == '' or state == 'missing' or state == 'unknown' then return false, 'not_found' end
    if protected[name:lower()] and action ~= 'start' then return false, 'protected_resource' end

    if action == 'start' then
        if state == 'started' then return false, 'already_started' end
        StartResource(name)
    elseif action == 'stop' then
        if state ~= 'started' then return false, 'not_started' end
        StopResource(name)
    elseif action == 'restart' then
        if state == 'started' then StopResource(name) end
        SetTimeout(500, function() StartResource(name) end)
    else
        return false, 'invalid'
    end
    AAAdmin.Log(src, 'resource', nil, nil, { ressource = name, action = action })
    return true
end)

-- Console (le serveur doit autoriser la ressource : add_ace resource.Aa_admin command allow)

AAAdmin.Rpc('server.console', { perm = 'server_console', cooldown = 1000 }, function(src, data)
    local command = AAAdmin.Str(data.command, 300)
    if command == '' then return false, 'empty' end
    if command:find('[\r\n]') then return false, 'invalid' end
    ExecuteCommand(command)
    AAAdmin.Log(src, 'console', nil, nil, { commande = command })
    return true
end)

AAAdmin.Rpc('server.kickall', { perm = 'server_kickall', cooldown = 10000 }, function(src, data)
    local reason = AAAdmin.Str(data.reason, 200)
    if reason == '' then reason = 'Redémarrage du serveur' end
    local count = 0
    for target, p in pairs(AAAdmin.Players) do
        if target ~= src and AAAdmin.CanTarget(src, { online = true, src = target, identifier = p.identifier, ids = p.ids, group = p.group }) then
            DropPlayer(target, reason)
            count = count + 1
        end
    end
    AAAdmin.Log(src, 'kickall', nil, nil, { raison = reason, joueurs = count })
    return { count = count }
end)

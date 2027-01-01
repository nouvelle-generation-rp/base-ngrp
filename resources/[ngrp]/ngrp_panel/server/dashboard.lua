-- Tableau de bord : chiffres en direct + économie (calculée en SQL, mise en cache)

local economyCache, economyAt = nil, 0
local history = {}          -- nombre de joueurs toutes les 5 min (24 h)
local startedAt = os.time()

local function economySql()
    local cap = tonumber(Config.Monitor.maxAccountMoney) or 50000000
    local function part(key)
        return ([[COALESCE(SUM(CASE WHEN JSON_VALID(accounts) THEN
            LEAST(GREATEST(CAST(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(accounts, '$.%s')), '0') AS DECIMAL(20,0)), 0), %d) ELSE 0 END), 0)]]):format(key, cap)
    end
    local row = MySQL.single.await(([[
        SELECT COUNT(*) AS characters, %s AS cash, %s AS bank, %s AS black FROM users
    ]]):format(part('money'), part('bank'), part('black_money')))
    if not row then return nil end
    local result = {
        characters = tonumber(row.characters) or 0,
        cash = tonumber(row.cash) or 0,
        bank = tonumber(row.bank) or 0,
        black = tonumber(row.black) or 0,
    }
    if AAAdmin.DB.TableExists('addon_account_data') then
        local addon = MySQL.single.await([[
            SELECT
              COALESCE(SUM(CASE WHEN account_name LIKE 'society_%' AND (owner IS NULL OR owner = '') THEN LEAST(money, ?) ELSE 0 END), 0) AS society,
              COALESCE(SUM(CASE WHEN owner IS NOT NULL AND owner <> '' THEN LEAST(money, ?) ELSE 0 END), 0) AS personal
            FROM addon_account_data WHERE money > 0
        ]], { cap, cap }) or {}
        result.society = tonumber(addon.society) or 0
        result.personal = tonumber(addon.personal) or 0
    end
    result.total = result.cash + result.bank + result.black + (result.society or 0) + (result.personal or 0)
    return result
end

local function getEconomy()
    local ttl = tonumber(Config.Monitor.cacheSeconds) or 60
    if economyCache and os.time() - economyAt < ttl then return economyCache end
    local ok, result = pcall(economySql)
    if ok and result then
        economyCache, economyAt = result, os.time()
    elseif not ok then
        print(('^3[aa_admin] Calcul de l\'économie impossible : %s^0'):format(tostring(result)))
    end
    return economyCache
end

CreateThread(function()
    while true do
        history[#history + 1] = { t = os.time(), n = #GetPlayers() }
        if #history > 288 then table.remove(history, 1) end
        Wait(300000)
    end
end)

AAAdmin.Rpc('dashboard.get', { perm = 'stats_view', duty = false, cooldown = 1000 }, function()
    local staffOnline, staffDuty = 0, 0
    for src in pairs(AAAdmin.Players) do
        if AAAdmin.IsStaff(src) then
            staffOnline = staffOnline + 1
            if AAAdmin.Duty[src] then staffDuty = staffDuty + 1 end
        end
    end
    return {
        players = #GetPlayers(),
        maxPlayers = GetConvarInt('sv_maxclients', 48),
        staffOnline = staffOnline,
        staffDuty = staffDuty,
        reports = AAAdmin.OpenReportCount and AAAdmin.OpenReportCount() or 0,
        bans = AAAdmin.ActiveBanCount(),
        jailed = AAAdmin.JailedCount and AAAdmin.JailedCount() or 0,
        economy = getEconomy(),
        economyAt = economyAt,
        history = history,
        uptime = os.time() - startedAt,
    }
end)

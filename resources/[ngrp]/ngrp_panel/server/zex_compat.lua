-- Le panel a été écrit pour ESX et ox_lib : ce fichier leur fait parler à ZEX.

-- Natives FiveM que ZexM n'a peut-être pas côté serveur.
local function missing(name, value)
    if _G[name] == nil then
        print(('^3[ngrp_panel] native serveur absente de ZexM : %s^0'):format(name))
        _G[name] = value
    end
end
local function zero() return 0 end
missing('GetNumPlayerTokens', zero)
missing('GetPlayerPing', zero)
missing('GetPlayerEndpoint', function() return nil end)
missing('GetPlayerRoutingBucket', zero)
missing('SetPlayerRoutingBucket', function() end)
missing('GetPedArmour', zero)
missing('GetVehiclePedIsIn', zero)
missing('GetVehicleNumberPlateText', function() return '' end)
missing('IsPedAPlayer', function() return false end)
missing('TriggerLatentClientEvent', function(name, target, _, ...) TriggerClientEvent(name, target, ...) end)
local states = {}
missing('Player', function(src)
    states[src] = states[src] or { set = function(self, k, v) self[k] = v end }
    return { state = states[src] }
end)

-- Les questions du jeu au serveur, sans passer par une autre ressource : la réponse peut attendre la base.
local callbacks = {}
lib = { callback = { register = function(name, fn) callbacks[name] = fn end } }

RegisterNetEvent('ngrp_panel:call', function(id, name, ...)
    local src = source
    local fn = type(name) == 'string' and callbacks[name]
    if math.type(id) ~= 'integer' or not fn then return end
    local args = table.pack(...)
    CreateThread(function()
        local ok, result = pcall(fn, src, table.unpack(args, 1, args.n))
        if not ok then print(('^1[ngrp_panel] %s : %s^0'):format(name, tostring(result))) end
        TriggerClientEvent('ngrp_panel:answer', src, id, ok, ok and result or nil)
    end)
end, { debit = 20 })

-- Un joueur ZEX vu comme un xPlayer ESX --------------------------------------------------------

local LABELS = { money = 'Liquide', bank = 'Banque' }

local function xPlayer(src)
    src = tonumber(src)
    local p = src and ZEX.GetPlayer(src)
    if not p then return nil end
    local identity = p.getIdentity()
    local name = identity and identity.firstname and (identity.firstname .. ' ' .. (identity.lastname or '')) or GetPlayerName(src)
    local job = p.job or {}
    local x = {
        source = src,
        identifier = p.identifier,
        name = name,
        group = p.group,
        job = { name = job.name, label = job.label, grade = job.grade, grade_label = job.gradeLabel },
    }
    function x.getName() return name end
    function x.getAccounts()
        local list = {}
        for account, money in pairs(p.getAccounts() or {}) do list[#list + 1] = { name = account, money = money, label = LABELS[account] or account } end
        return list
    end
    function x.getAccount(account)
        local money = (p.getAccounts() or {})[account]
        return money and { name = account, money = money } or nil
    end
    function x.addAccountMoney(account, amount, reason) return p.addAccountMoney(account, amount, reason) end
    function x.removeAccountMoney(account, amount, reason) return p.removeAccountMoney(account, amount, reason) end
    function x.setAccountMoney(account, amount, reason) return p.setAccountMoney(account, amount, reason) end
    function x.setJob(jobName, grade) return p.setJob(jobName, grade) end
    -- Le rang se change avec /setgroup : le panel ne le touche pas.
    function x.setGroup() end
    function x.setName() end
    function x.set() end
    return x
end

local ESX = {
    GetPlayerFromId = xPlayer,
    GetExtendedPlayers = function()
        local list = {}
        for _, id in ipairs(GetPlayers()) do list[#list + 1] = xPlayer(id) end
        return list
    end,
    GetJobs = function()
        local list = ZEX.GetJobs() or {}
        for name, job in pairs(list) do job.name = name end
        return list
    end,
    DoesJobExist = function(name, grade)
        local job = (ZEX.GetJobs() or {})[name]
        return job ~= nil and job.grades[tonumber(grade)] ~= nil
    end,
}
function AAAdmin.GetESX() return ESX end

-- Les événements de ZEX, à la place de ceux d'ESX ----------------------------------------------

local function cache(src, loaded)
    if not AAAdmin.Ready then return end
    local x = xPlayer(src)
    if not x then return end
    local entry = AAAdmin.CachePlayer(x.source, x)
    if entry and loaded then AAAdmin.Emit('playerLoaded', x.source, entry, false) end
end

AddEventHandler('zex:playerLoaded', function(src) SetTimeout(500, function() cache(src, true) end) end)
AddEventHandler('zex:identityChanged', function(src) cache(src) end)
AddEventHandler('zex:characterSwitched', function(src) SetTimeout(500, function() cache(src, true) end) end)
AddEventHandler('zex:jobChanged', function(src) cache(src) end)
AddEventHandler('zex:groupChanged', function(src, group, old)
    local entry = AAAdmin.Players[tonumber(src) or -1]
    if not entry then return end
    cache(src)
    AAAdmin.Emit('groupChanged', entry.src, entry, old)
end)

-- La table « users » d'ESX : une vue sur les tables de ZEX (lecture seule) ----------------------

local VIEW = [[
    CREATE OR REPLACE VIEW users AS
    SELECT u.identifier, c.id AS character_id, c.firstname, c.lastname, u.user_group AS `group`, c.job, c.job_grade,
        (SELECT CONCAT('{', IFNULL(GROUP_CONCAT(CONCAT('"', m.account, '":', m.amount)), ''), '}')
            FROM zex_money m WHERE m.character_id = c.id) AS accounts,
        c.dateofbirth, c.sex, c.skin,
        FROM_UNIXTIME(NULLIF(c.created_at, 0)) AS created_at, FROM_UNIXTIME(NULLIF(c.last_seen, 0)) AS last_seen
    FROM zex_users u JOIN zex_characters c ON c.id = u.last_character
]]

local VEHICLES = [[
    CREATE OR REPLACE VIEW owned_vehicles AS
    SELECT v.plate, c.identifier AS owner, JSON_OBJECT('model', v.model, 'plate', v.plate) AS vehicle, v.stored, 'car' AS type
    FROM zex_vehicles v JOIN zex_characters c ON c.id = v.character_id
]]

local install = AAAdmin.DB.Install
function AAAdmin.DB.Install()
    local ok, err
    for _ = 1, 25 do   -- les tables de ZEX peuvent ne pas être encore créées
        ok, err = pcall(MySQL.query.await, VIEW)
        if ok then break end
        Wait(200)
    end
    if not ok then print(('^1[ngrp_panel] vue users impossible : %s^0'):format(tostring(err))) end
    local okVehicles, errVehicles = pcall(MySQL.query.await, VEHICLES)
    if not okVehicles then print(('^1[ngrp_panel] vue owned_vehicles impossible : %s^0'):format(tostring(errVehicles))) end
    install()
end

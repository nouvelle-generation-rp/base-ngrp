AA = AA or {}
AA.State = { staff = false }
AA.Panel = { open = false, mode = nil }

local ERRORS = {
    no_access = 'Réservé au staff.', no_permission = "Tu n'as pas la permission.", off_duty = "Prends ton service d'abord.",
    not_found = 'Introuvable.', offline = 'Le joueur doit être connecté.', protected = 'Impossible sur ce joueur (rang égal ou supérieur).',
    too_fast = 'Doucement…', too_far = 'Cible trop loin.', vehicle_occupied = 'Des joueurs sont dans le véhicule.', vehicle_empty = 'Personne dans le véhicule.',
    invalid = 'Valeur invalide.', empty = 'Champ vide.', invalid_model = 'Modèle de véhicule inconnu.', no_vehicle = 'Aucun véhicule à proximité.',
    timeout = 'Le serveur ne répond pas.', server_error = 'Erreur serveur (voir la console du serveur).',
    server_down = "La partie serveur d'Aa_admin ne tourne pas (erreur au démarrage : voir la console du serveur).",
    client_error = 'Erreur côté client (F8).', self = 'Impossible sur toi-même.', no_position = 'Aucune position précédente.',
    no_waypoint = "Pose d'abord un marqueur sur la carte.", disabled = 'Fonction désactivée.', failed = 'Action impossible.',
    unknown_action = 'Action inconnue (ressource à jour ?).', missing_resource = 'Ressource nécessaire non démarrée.', busy = 'Déjà en cours.',
    no_reason = 'Indique une raison (3 caractères minimum).', invalid_duration = 'Durée invalide (ex. 2h, 3j, perm).',
    already_banned = 'Ce joueur est déjà banni.', already_unbanned = 'Ce ban est déjà levé.', not_jailed = "Ce joueur n'est pas en prison.",
    unknown_item = 'Objet inconnu.', too_heavy = 'Le joueur ne peut pas porter ça.', give_failed = 'Don refusé.',
    remove_failed = 'Suppression impossible.', insufficient_funds = 'Solde insuffisant.', invalid_account = 'Compte invalide.',
    invalid_amount = 'Montant invalide.', unknown_job = 'Métier ou grade inconnu.', invalid_plate = 'Plaque invalide (8 caractères max, lettres et chiffres).',
    plate_taken = 'Cette plaque existe déjà.', insert_failed = 'Enregistrement impossible en base.', not_loaded = 'Personnage pas encore chargé.',
    already_open = 'Tu as déjà un report en cours.', cooldown = 'Attends un peu avant un nouveau report.', confirm = 'Confirmation incorrecte.',
    invalid_name = 'Nom invalide (16 caractères max).', invalid_date = 'Date invalide (JJ/MM/AAAA).', weather_locked = 'Météo bloquée par ps_meteo.',
    protected_resource = 'Ressource protégée.', already_started = 'Déjà démarrée.', not_started = 'Pas démarrée.',
    invalid_level = 'Niveau invalide (1 à 99).', level_too_high = 'Tu ne peux pas créer un grade de niveau égal ou supérieur au tien.',
    no_outfit = 'Aucune tenue staff pour ton grade (et ton sexe) : à créer dans Staff > Grades et permissions > Tenue staff.',
    outfit_ped = 'La tenue staff ne va que sur un personnage homme ou femme standard (pas sur un ped).', outfit_sex = "Ton personnage n'est pas du même sexe que cette tenue.",
    invalid_outfit = 'Tenue invalide (aucune pièce, ou numéros incorrects).', not_wearing = 'Tu ne portes pas la tenue staff.',
}

function AA.ErrorText(code)
    return ERRORS[code] or ('Action impossible (%s).'):format(tostring(code))
end

local NOTIFY_TYPES = { inform = 'info', info = 'info', success = 'success', error = 'error', warning = 'warning', sanction = 'sanction', action = 'action', report = 'report' }

--- Carte de notification sur le côté de l'écran (interface d'aa_admin, même panel fermé)
--- fields : { { label = 'Motif', value = '…' }, … }
function AA.Notify(description, ntype, title, duration, fields)
    SendNUIMessage({
        action = 'notify',
        data = {
            title = title or Config.ServerName,
            message = description,
            type = NOTIFY_TYPES[ntype or 'info'] or 'info',
            duration = duration,
            fields = fields,
        },
    })
end

RegisterNetEvent('aa_admin:notify', function(data)
    if type(data) ~= 'table' then return end
    AA.Notify(data.message, data.type, data.title, data.duration, data.fields)
end)

--- Droit présent (lecture)
function AA.Has(perm)
    local s = AA.State
    return s.staff == true and s.perms ~= nil and s.perms[perm] == true
end

--- Droit + service
function AA.Can(perm)
    if not AA.Has(perm) then return false end
    return not AA.State.dutyRequired or AA.State.duty == true
end

-- Délai maximum d'une requête : sans réponse, le panel affiche une erreur au lieu d'attendre
-- les 5 minutes d'ox_lib. Le wipe attend la déconnexion du joueur : délai plus long.
local RPC_TIMEOUT = 45000
local LONG_RPC = { ['wipe.run'] = 120000 }

function AA.Rpc(name, data)
    local p = promise.new()
    local settled = false
    local function settle(value)
        if settled then return end
        settled = true
        p:resolve(value)
    end
    CreateThread(function()
        local ok, result = pcall(lib.callback.await, 'aa_admin:rpc', false, name, data or {})
        settle({ ok, result })
    end)
    SetTimeout(LONG_RPC[name] or RPC_TIMEOUT, function() settle({ false, 'aa_admin_timeout' }) end)
    local res = Citizen.Await(p)
    local ok, result = res[1], res[2]
    if not ok then
        print(('^1[aa_admin] %s : %s^0'):format(name, tostring(result)))
        -- callback absent = la partie serveur d'Aa_admin n'a pas démarré (erreur au chargement)
        return { ok = false, error = tostring(result):find('does not exist', 1, true) and 'server_down' or 'timeout' }
    end
    if type(result) ~= 'table' then
        print(('^1[aa_admin] %s : réponse vide du serveur (erreur côté serveur, voir sa console)^0'):format(name))
        return { ok = false, error = 'server_error' }
    end
    return result
end

local uiConfigCache

local function uiConfig()
    if uiConfigCache then return uiConfigCache end
    uiConfigCache = {
        serverName = Config.ServerName,
        logo = ('nui://%s/%s'):format(GetCurrentResourceName(), (Config.ServerLogo or 'web/assets/logo.png'):gsub('^/', '')),
        currency = Config.CurrencySymbol,
        itemImage = Config.ItemImagePath,
        flags = Config.Flags,
        reportCategories = Config.Reports.categories,
        reportMax = Config.Reports.maxLength,
        reportSound = Config.Reports.sound ~= false,
        accounts = Config.Money.accounts,
        moneyMax = Config.Money.maxPerAction,
        banPresets = Config.Bans.presets,
        banReasons = Config.Bans.reasons,
        jailMax = Config.Jail.maxMinutes,
        jailEnabled = Config.Jail.enabled,
        wipeConfirm = Config.Wipe.confirmText or 'WIPE',
        staffOutfit = {
            enabled = (Config.StaffOutfit or {}).enabled ~= false,
            autoOnDuty = (Config.StaffOutfit or {}).autoOnDuty == true,
            command = (Config.StaffOutfit or {}).command or nil,
        },
    }
    return uiConfigCache
end

function AA.SendState()
    SendNUIMessage({ action = 'state', state = AA.State })
end

function AA.OpenPanel(mode, extra)
    mode = mode or 'panel'
    if mode ~= 'report' and not AA.Has('panel_open') then
        return AA.Notify('Accès refusé.', 'error')
    end
    if AA.Panel.open and AA.Panel.mode == mode then return end
    AA.Panel.open = true
    AA.Panel.mode = mode
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'open', mode = mode, state = AA.State, config = uiConfig(), extra = extra,
        myId = GetPlayerServerId(PlayerId()), tools = StaffTools and StaffTools.States() or {},
    })
end

function AA.ClosePanel()
    if not AA.Panel.open then return end
    AA.Panel.open = false
    AA.Panel.mode = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

-- Touches : enregistrées seulement pour le staff (les joueurs ne les voient pas dans leurs réglages)
local keysRegistered = false

local function registerKeys()
    if keysRegistered then return end
    keysRegistered = true
    local keys = Config.Keys or {}
    local function map(command, label, key, fn)
        RegisterCommand(command, fn, false)
        RegisterKeyMapping(command, label, 'keyboard', key or '')
    end
    map('aa_admin_panel', 'Staff · Ouvrir le panel', keys.panel, function()
        if AA.Panel.open then return end
        AA.OpenPanel('panel')
    end)
    map('aa_admin_quick', 'Staff · Menu rapide', keys.quickMenu, function()
        if AA.Panel.open then return end
        AA.OpenPanel('quick')
    end)
    map('aa_admin_noclip', 'Staff · Noclip', keys.noclip, function() StaffTools.Toggle('noclip') end)
    map('aa_admin_godmode', 'Staff · Godmode', keys.godmode, function() StaffTools.Toggle('godmode') end)
    map('aa_admin_invisible', 'Staff · Invisible', keys.invisible, function() StaffTools.Toggle('invisible') end)
    map('aa_admin_tags', 'Staff · Noms et ID des joueurs', keys.playerTags, function() StaffTools.Toggle('tags') end)
end

local function applyState(state)
    local wasDuty = AA.State.duty
    AA.State = type(state) == 'table' and state or { staff = false }
    if AA.State.staff then
        registerKeys()
        if AA.AddStaffSuggestions then AA.AddStaffSuggestions() end
        if AA.SetupTarget then AA.SetupTarget(true) end
    end
    if not AA.State.staff or (AA.State.dutyRequired and not AA.State.duty) then
        if StaffTools then StaffTools.DisableAll(wasDuty == true) end
    elseif StaffTools then
        StaffTools.CheckPerms()
    end
    if not AA.State.staff and AA.Panel.open and AA.Panel.mode ~= 'report' then AA.ClosePanel() end
    if not AA.State.staff and AA.SetupTarget then AA.SetupTarget(false) end
    AA.SendState()
end

RegisterNetEvent('aa_admin:state', applyState)

RegisterNetEvent('aa_admin:dutyChanged', function(onDuty)
    AA.Notify(onDuty and 'Tu es en service.' or 'Tu n\'es plus en service.', onDuty and 'success' or 'inform', 'Staff')
end)

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end
    Wait(2000)
    local ok, state = pcall(lib.callback.await, 'aa_admin:getState', false)
    if ok and type(state) == 'table' then applyState(state) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if AA.Panel.open then SetNuiFocus(false, false) end
end)

exports('IsPanelOpen', function() return AA.Panel.open end)
exports('OpenPanel', function(mode) AA.OpenPanel(mode) end)

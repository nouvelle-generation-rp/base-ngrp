-- Installation automatique des tables + détection des colonnes (users, owned_vehicles)

AAAdmin.DB = { columns = {} }
local DB = AAAdmin.DB

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS `aa_admin_duty` (
        `identifier` varchar(64) NOT NULL,
        `on_duty` tinyint(1) NOT NULL DEFAULT 0,
        `updated_at` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
        PRIMARY KEY (`identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_warns` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `target_identifier` varchar(64) NOT NULL,
        `target_name` varchar(128) DEFAULT NULL,
        `staff_identifier` varchar(64) NOT NULL,
        `staff_name` varchar(128) DEFAULT NULL,
        `reason` text NOT NULL,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`id`),
        KEY `target_identifier` (`target_identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_bans` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `target_identifier` varchar(64) NOT NULL,
        `target_license` varchar(128) DEFAULT NULL,
        `target_name` varchar(128) DEFAULT NULL,
        `staff_identifier` varchar(64) NOT NULL,
        `staff_name` varchar(128) DEFAULT NULL,
        `reason` text NOT NULL,
        `expires_at` datetime DEFAULT NULL,
        `permanent` tinyint(1) NOT NULL DEFAULT 0,
        `active` tinyint(1) NOT NULL DEFAULT 1,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`id`),
        KEY `target_identifier` (`target_identifier`),
        KEY `target_license` (`target_license`),
        KEY `active` (`active`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_logs` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `staff_identifier` varchar(64) NOT NULL,
        `staff_name` varchar(128) DEFAULT NULL,
        `action` varchar(64) NOT NULL,
        `target_identifier` varchar(64) DEFAULT NULL,
        `target_name` varchar(128) DEFAULT NULL,
        `details` text DEFAULT NULL,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_players` (
        `identifier` varchar(64) NOT NULL,
        `license` varchar(64) DEFAULT NULL,
        `name` varchar(128) DEFAULT NULL,
        `fivem_name` varchar(128) DEFAULT NULL,
        `identifiers` text DEFAULT NULL,
        `tokens` text DEFAULT NULL,
        `flags` varchar(255) DEFAULT NULL,
        `first_seen` timestamp NULL DEFAULT current_timestamp(),
        `last_seen` timestamp NULL DEFAULT NULL,
        `playtime` int(11) NOT NULL DEFAULT 0,
        `connections` int(11) NOT NULL DEFAULT 0,
        PRIMARY KEY (`identifier`),
        KEY `license` (`license`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_notes` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `target_identifier` varchar(64) NOT NULL,
        `staff_identifier` varchar(64) NOT NULL,
        `staff_name` varchar(128) DEFAULT NULL,
        `note` text NOT NULL,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`id`),
        KEY `target_identifier` (`target_identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_jail` (
        `identifier` varchar(64) NOT NULL,
        `name` varchar(128) DEFAULT NULL,
        `remaining` int(11) NOT NULL DEFAULT 0,
        `total` int(11) NOT NULL DEFAULT 0,
        `cell` int(11) NOT NULL DEFAULT 1,
        `reason` text DEFAULT NULL,
        `staff_name` varchar(128) DEFAULT NULL,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_reports` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `author_identifier` varchar(64) NOT NULL,
        `author_name` varchar(128) DEFAULT NULL,
        `category` varchar(64) DEFAULT NULL,
        `message` text NOT NULL,
        `status` varchar(16) NOT NULL DEFAULT 'open',
        `claimed_by` varchar(64) DEFAULT NULL,
        `claimed_name` varchar(128) DEFAULT NULL,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        `closed_at` datetime DEFAULT NULL,
        `closed_by` varchar(128) DEFAULT NULL,
        PRIMARY KEY (`id`),
        KEY `status` (`status`),
        KEY `author_identifier` (`author_identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_report_messages` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `report_id` int(11) NOT NULL,
        `author_name` varchar(128) DEFAULT NULL,
        `staff` tinyint(1) NOT NULL DEFAULT 0,
        `message` text NOT NULL,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`id`),
        KEY `report_id` (`report_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_duty_sessions` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `identifier` varchar(64) NOT NULL,
        `name` varchar(128) DEFAULT NULL,
        `started_at` datetime NOT NULL,
        `seconds` int(11) NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`),
        KEY `identifier_started` (`identifier`, `started_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_permissions` (
        `grp` varchar(50) NOT NULL,
        `action` varchar(64) NOT NULL,
        `allowed` tinyint(1) NOT NULL DEFAULT 1,
        PRIMARY KEY (`grp`, `action`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_groups` (
        `name` varchar(50) NOT NULL,
        `label` varchar(64) NOT NULL,
        `color` varchar(16) NOT NULL DEFAULT '#64748b',
        `level` int(11) NOT NULL DEFAULT 1,
        `tier` int(11) NOT NULL DEFAULT 0,
        `created_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`name`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_staff` (
        `license` varchar(64) NOT NULL,
        `grp` varchar(50) NOT NULL,
        `name` varchar(128) DEFAULT NULL,
        `added_by` varchar(128) DEFAULT NULL,
        `added_at` timestamp NULL DEFAULT current_timestamp(),
        PRIMARY KEY (`license`),
        KEY `grp` (`grp`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_teleports` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `label` varchar(64) NOT NULL,
        `x` float NOT NULL,
        `y` float NOT NULL,
        `z` float NOT NULL,
        `w` float NOT NULL DEFAULT 0,
        `created_by` varchar(128) DEFAULT NULL,
        PRIMARY KEY (`id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_outfits` (
        `grp` varchar(50) NOT NULL,
        `sex` char(1) NOT NULL,
        `data` text NOT NULL,
        `updated_by` varchar(128) DEFAULT NULL,
        `updated_at` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
        PRIMARY KEY (`grp`, `sex`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `aa_admin_handling` (
        `model` varchar(64) NOT NULL,
        `power` smallint NOT NULL DEFAULT 100,
        `topspeed` smallint NOT NULL DEFAULT 100,
        `brake` smallint NOT NULL DEFAULT 100,
        `grip` smallint NOT NULL DEFAULT 100,
        `data` text DEFAULT NULL,
        `updated_by` varchar(128) DEFAULT NULL,
        `updated_at` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
        PRIMARY KEY (`model`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

-- Colonnes ajoutées aux tables de l'ancienne version
local COLUMNS = {
    { 'aa_admin_bans', 'identifiers', 'ADD COLUMN `identifiers` text DEFAULT NULL' },
    { 'aa_admin_bans', 'tokens', 'ADD COLUMN `tokens` text DEFAULT NULL' },
    { 'aa_admin_bans', 'unban_staff', 'ADD COLUMN `unban_staff` varchar(128) DEFAULT NULL' },
    { 'aa_admin_bans', 'unban_at', 'ADD COLUMN `unban_at` datetime DEFAULT NULL' },
    { 'aa_admin_handling', 'data', 'ADD COLUMN `data` text DEFAULT NULL' },
}

local INDEXES = {
    { 'aa_admin_logs', 'action_id', '(`action`, `id`)' },
    { 'aa_admin_logs', 'target_identifier', '(`target_identifier`)' },
    { 'aa_admin_logs', 'staff_identifier', '(`staff_identifier`)' },
    { 'aa_admin_logs', 'created_at', '(`created_at`)' },
    { 'aa_admin_duty_sessions', 'started_at', '(`started_at`)' }, -- onglet Équipe (temps de service)
}

function DB.LoadColumns(tables)
    local placeholders = {}
    for i = 1, #tables do placeholders[i] = '?' end
    local rows = MySQL.query.await(([[
        SELECT TABLE_NAME AS t, COLUMN_NAME AS c FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN (%s)
    ]]):format(table.concat(placeholders, ',')), tables) or {}

    for i = 1, #tables do DB.columns[tables[i]] = {} end
    for _, row in ipairs(rows) do
        DB.columns[row.t] = DB.columns[row.t] or {}
        DB.columns[row.t][row.c] = true
    end
end

function DB.Has(tbl, column)
    local cols = DB.columns[tbl]
    return cols ~= nil and cols[column] == true
end

function DB.TableExists(tbl)
    local cols = DB.columns[tbl]
    return cols ~= nil and next(cols) ~= nil
end

--- Garde seulement les colonnes qui existent : { 'firstname', 'phone_number', … } → '`firstname`, …'
function DB.Select(tbl, wanted)
    local out = {}
    for i = 1, #wanted do
        if DB.Has(tbl, wanted[i]) then out[#out + 1] = ('`%s`'):format(wanted[i]) end
    end
    return table.concat(out, ', ')
end

local function indexExists(tbl, name)
    return (MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ?
    ]], { tbl, name }) or 0) > 0
end

function DB.Install()
    for i = 1, #TABLES do
        local ok, err = pcall(MySQL.query.await, TABLES[i])
        if not ok then print(('^1[aa_admin] Création de table impossible : %s^0'):format(tostring(err))) end
    end

    DB.LoadColumns({ 'aa_admin_bans', 'aa_admin_handling', 'users','owned_vehicles', 'vehicle_keys', 'jobs', 'addon_account_data', 'ox_inventory' })

    for _, col in ipairs(COLUMNS) do
        if not DB.Has(col[1], col[2]) then
            local ok, err = pcall(MySQL.query.await, ('ALTER TABLE `%s` %s'):format(col[1], col[3]))
            if ok then
                DB.columns[col[1]][col[2]] = true
            else
                print(('^1[aa_admin] Colonne %s.%s : %s^0'):format(col[1], col[2], tostring(err)))
            end
        end
    end

    for _, idx in ipairs(INDEXES) do
        local ok, exists = pcall(indexExists, idx[1], idx[2])
        if ok and not exists then
            local okAdd, err = pcall(MySQL.query.await, ('ALTER TABLE `%s` ADD INDEX `%s` %s'):format(idx[1], idx[2], idx[3]))
            if not okAdd then print(('^3[aa_admin] Index %s.%s : %s^0'):format(idx[1], idx[2], tostring(err))) end
        end
    end

    if not DB.TableExists('users') then
        print('^1[aa_admin] Table users introuvable : vérifie la base de données ESX.^0')
    end
end

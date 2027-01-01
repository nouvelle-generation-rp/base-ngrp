Config = {}

-- ⚠ Ce fichier est envoyé à tous les joueurs : n'y mets JAMAIS de webhook, de licence ou de mot de passe.
--   Les réglages secrets sont dans server/config_server.lua (lu uniquement par le serveur).

-- Nom affiché dans le panel, les logs Discord et les notifications
Config.ServerName = 'NGRP Admin'

-- Symbole monétaire affiché dans le panel
Config.CurrencySymbol = '€'

-- Logo dans web/assets/
Config.ServerLogo = 'web/assets/logo.svg'

-- Images des objets ox_inventory
Config.ItemImagePath = 'nui://ox_inventory/web/images/%s.png'

-- Grades du staff : créés, renommés, supprimés et réglés EN JEU (panel > Staff > Grades).
-- Cette liste ne sert qu'au tout premier démarrage pour créer les grades de départ.
--   level = hiérarchie (1 à 99) : un membre n'agit que sur les niveaux strictement inférieurs
--   tier  = permissions de départ (1 support, 2 modérateur, 3 admin), modifiables ensuite une à une
-- Les owners (licences de server/config_server.lua) sont au-dessus de tout le monde.
Config.Groups = {
    support    = { level = 10, tier = 1, label = 'Support',    color = '#22c55e' },
    moderateur = { level = 20, tier = 2, label = 'Modérateur', color = '#3b82f6' },
    admin      = { level = 30, tier = 3, label = 'Admin',      color = '#f97316' },
}

-- Le rang est attaché au joueur (sa license, tous ses personnages). En plus, un joueur dont le
-- groupe ESX porte le nom d'un grade (ex. setgroup 2 admin) reçoit ce grade : mets false pour couper.
Config.StaffFromEsxGroup = true
Config.OwnerLabel = 'Owner'
Config.OwnerColor = '#dc2626'

-- Page Handling (puissance des véhicules) : réservée à l'owner et aux grades listés ici, par leur
-- identifiant interne (affiché sous le nom du grade dans Staff > Grades). Un grade nommé
-- « Gérant staff » a l'identifiant gerant_staff. Les cases à cocher du panel n'y changent rien.
-- Le grade doit être donné dans le menu (Staff > Équipe) : un /setgroup ESX ne suffit pas.
Config.HandlingGroups = { 'gerant_staff' }

-- Service staff : les actions (TP, ban, argent…) demandent d'être en service.
-- La lecture (listes, fiches) reste possible hors service.
Config.Duty = {
    required = true,
    ownerExempt = true,   -- l'owner agit sans prendre son service (il peut quand même le prendre)
    remember = true,   -- garde l'état du service d'une connexion à l'autre
}

-- Touches par défaut (chaque joueur peut les changer : paramètres du jeu, onglet ZexM).
-- Elles ne sont enregistrées que pour le staff. '' = pas de touche.
Config.Keys = {
    panel = 'F6',
    quickMenu = '',
    noclip = 'F2',
    godmode = 'F3',
    invisible = 'F4',
    playerTags = 'F12',
}

-- Commandes du chat. Mets false pour désactiver une commande (ex. pour garder celle d'ESX).
Config.Commands = {
    panel = 'admin',        -- /admin : ouvre le panel
    quickMenu = 'am',       -- /am : menu rapide
    report = 'report',      -- /report : tous les joueurs
    sentence = 'peine',     -- /peine : temps de prison restant (tous les joueurs)
    tp = false,        -- commande de ZEX              -- /tp [id] ou /tp x y z
    bring = false,        -- commande de ZEX        -- /bring [id]
    back = 'back',          -- /back [id] : retour à la position d'avant le dernier TP
    tpm = false,        -- commande de ZEX            -- /tpm : TP sur le marqueur de la carte
    noclip = false,        -- commande de ZEX
    spectate = 'spectate',  -- /spectate [id]
    staff = 'staff',        -- /staff : staff en ligne
    staffChat = 'sc',       -- /sc message : chat staff
    revive = false,        -- commande de ZEX      -- /revive [id]
    heal = false,        -- commande de ZEX          -- /heal [id]
    kick = false,        -- commande de ZEX          -- /kick id raison
    ban = false,        -- commande de ZEX            -- /ban id durée raison (durée : 2h, 3j, 1j12h, perm)
    warn = 'warn',          -- /warn id raison
    jail = 'jail',          -- /jail id minutes raison
    unjail = 'unjail',      -- /unjail id
    announce = 'annonce',   -- /annonce message
    car = false,        -- commande de ZEX            -- /car modèle
    dv = false,        -- commande de ZEX              -- /dv : supprime le véhicule le plus proche
    fix = false,        -- commande de ZEX            -- /fix : répare ton véhicule
    coords = false,         -- /coords : affiche tes coordonnées
}

-- Tags au-dessus des joueurs (touche playerTags)
Config.PlayerTags = {
    maxDistance = 80.0,
    showSelf = false,
    showJob = true,
    showHealthBar = true,
    showArmorBar = true,
}

Config.Noclip = {
    -- En noclip (et en mode invisible) personne ne te voit ; toi tu te vois en transparence.
    -- 0 à 255 : 51 = 20 % d'opacité, 0 = tu ne te vois pas non plus.
    selfAlpha = 51,
    baseSpeed = 0.85,
    minSpeed = 0.15,
    maxSpeed = 12.0,
    scrollStep = 0.2,
    fastMultiplier = 4.0,
    slowMultiplier = 0.2,
}

-- Actions rapides avec ox_target (cibler un joueur ou un véhicule → « Staff »), visibles seulement
-- en service et selon les permissions du grade. distance = portée max vérifiée par le serveur.
Config.Target = {
    enabled = true,
    distance = 10.0,
}

-- Tenues staff : une tenue homme et une tenue femme par grade, créées dans le panel
-- (Staff > Grades et permissions > Tenue staff). Le membre la met / retire depuis le menu rapide,
-- l'onglet Outils staff ou la commande ci-dessous ; ses vêtements d'avant sont remis en la retirant.
Config.StaffOutfit = {
    enabled = true,
    autoOnDuty = true,      -- mise automatiquement à la prise de service (si son grade a une tenue)
    removeOffDuty = true,   -- retirée automatiquement à la fin du service
    command = 'tenuestaff', -- /tenuestaff : mettre / retirer (false = pas de commande)
}

-- Blips de tous les joueurs sur la carte (outil staff)
Config.Blips = {
    interval = 2000,    -- ms entre deux mises à jour
}

-- Logs (base de données + Discord). Les webhooks sont dans server/config_server.lua.
Config.Logs = {
    enabled = true,
    database = true,
    retentionDays = 30,   -- les logs plus vieux sont supprimés (0 = jamais)
    -- Actions jamais envoyées sur Discord (toujours gardées en base)
    discordIgnore = {
        panel_open = true,
        staff_player_tags = true,
        self_blips = true,
        self_coords = true,
        self_vision = true,
    },
}

-- Bans
Config.Bans = {
    appeal = 'Conteste ton ban sur notre Discord.',
    -- Durées proposées dans le panel (secondes, 0 = définitif)
    presets = {
        { label = '1 heure', seconds = 3600 },
        { label = '6 heures', seconds = 21600 },
        { label = '1 jour', seconds = 86400 },
        { label = '3 jours', seconds = 259200 },
        { label = '7 jours', seconds = 604800 },
        { label = '14 jours', seconds = 1209600 },
        { label = '30 jours', seconds = 2592000 },
        { label = 'Définitif', seconds = 0 },
    },
    reasons = {
        'Freekill', 'Freepunch', 'No fear RP', 'No pain RP', 'Metagaming', 'Powergaming',
        'Insultes / HRP', 'Cheat / menu', 'Exploit de bug', 'Troll',
    },
    -- Identifiants jamais utilisés pour bannir (l'IP peut toucher tout un foyer ou un proxy)
    skipIdentifiers = { ip = true },
}

-- Avertissements : ban automatique au bout de N avertissements (0 = jamais)
Config.Warns = {
    banAfter = 3,
    banSeconds = 86400,
    banReason = 'Nombre maximum d\'avertissements atteint',
}

-- Prison staff (le temps ne défile que quand le joueur est connecté)
Config.Jail = {
    enabled = true,
    radius = 5.0,
    cells = {},        -- enregistrées en jeu : /prison_cellule
    release = nil,     -- enregistrée en jeu : /prison_sortie
    maxMinutes = 1440,
}

-- Reports joueurs (/report)
Config.Reports = {
    categories = { 'Question', 'Bug', 'Signaler un joueur', 'Remboursement', 'Autre' },
    maxLength = 500,
    cooldownSeconds = 60,   -- délai entre deux reports d'un même joueur
    sound = true,           -- son pour le staff à chaque nouveau report
    popup = true,           -- carte « Nouveau report » à l'écran du staff (même panel fermé)
    counter = true,         -- compteur « reports en attente » affiché en permanence au staff
    notifyOffDuty = true,   -- false = seuls les membres en service sont prévenus
    chat = false,           -- true = message dans le chat en plus
}

-- Argent : comptes modifiables et montant maximum par opération
Config.Money = {
    accounts = {
        { name = 'money', label = 'Liquide' },
        { name = 'bank', label = 'Banque' },
    },
    maxPerAction = 10000000,
}

-- Étiquettes posées sur les joueurs
Config.Flags = {
    { id = 'suspect', label = 'Suspect', color = '#ff6201' },
    { id = 'fiable', label = 'Fiable', color = '#1e6cf9' },
    { id = 'streamer', label = 'Streamer', color = '#9146ff' },
}

-- Lieux de téléportation rapides (le staff peut en ajouter depuis le panel)
Config.Places = {}   -- { label = 'Nom', coords = vec4(x, y, z, cap) } ; les autres lieux s'ajoutent en jeu depuis le panel

-- Météo / heure (ps_meteo)
Config.Weather = {
    resource = 'ps_meteo',
    types = { 'EXTRASUNNY', 'CLEAR', 'CLOUDS', 'OVERCAST', 'SMOG', 'FOGGY', 'RAIN', 'THUNDER', 'CLEARING', 'NEUTRAL', 'SNOW', 'BLIZZARD', 'SNOWLIGHT', 'XMAS', 'HALLOWEEN' },
}

-- Réanimation / soins (wasabi_ambulance si démarré, sinon méthode de secours intégrée)
Config.Ambulance = {
    resource = 'wasabi_ambulance',
}

-- Ressources que le panel refuse d'arrêter / redémarrer
Config.Resources = {
    protected = { 'ngrp_panel', 'zexframework', 'zex_sql' },
}

-- Moniteur économie (tableau de bord)
Config.Monitor = {
    maxAccountMoney = 50000000,   -- au-delà, un compte est ignoré (valeur aberrante)
    cacheSeconds = 60,
}

Config.Announce = {
    prefix = 'Annonce staff',
    duration = 12000,
}

-- Don de véhicule : insertion dans owned_vehicles (colonnes détectées automatiquement)
Config.VehicleGive = {
    enabled = true,
    defaultGarage = nil,   -- nil = premier garage d'esx_garage
    platePrefix = 'ADM',
}

-- Wipe
-- • Tables ESX de base : shared/wipe_defaults.lua
-- • Presets : téléphone (Config.Wipe.phone) + apparence (Config.Wipe.appearance)
-- • Scripts perso (banque custom, permis, métier…) : Config.WipeTables uniquement
Config.WipeTables = nil
Config.WipeByLicense = nil

Config.Wipe = {
    confirmText = 'WIPE',
    deleteUserRow = true,
    replaceDefaults = false,
    kickMessage = 'Vous venez d\'être wipe par le staff. Reconnecte-toi pour recréer ton personnage.',
    -- Preset téléphone : 'lb-phone', 'qs-smartphone', 'gksphone', 'npwd', 'okokPhone', 'high-phone', 'roadphone', 'yseries', 'gcphone', 'none'
    phone = 'lb-phone',
    -- Preset apparence : 'illenium', 'rcore_clothing', 'rcore_tattoos', 'none'
    appearance = 'illenium',
}

-- Option publique (tous les joueurs) : voir l'ID d'un joueur via ox_target
Config.PlayerIdTarget = {
    enabled = true,
    distance = 3.0,
    label = 'Voir l\'ID',
    icon = 'fa-solid fa-hashtag',
}

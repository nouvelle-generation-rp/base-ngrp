Config = {}

Config.Commands = { open = 'neo', permis = 'permis', fines = 'amendes', insure = 'assurer' }
-- Touches par défaut ; chaque joueur peut les changer dans les réglages du jeu, sous ZexM.
Config.Keys = { open = 'O', respond = 'RETURN' }
Config.Items = { neo = 'neophone', ticket = 'neo_fine_ticket' }

-- Les services ------------------------------------------------------------------------------
-- Le nom à gauche est celui du métier ZEX. Les droits suivent la répartition française :
--   people   identité d'une personne            wanted   fichier des personnes recherchées
--   record   antécédents judiciaires            permis   lire le dossier du permis
--   sanction retirer des points ou le permis    vehicles fichier des immatriculations
--   fines    verbaliser une contravention       crimes   verbaliser un délit
-- La police municipale lit le permis et les immatriculations, mais n'a ni les antécédents ni les délits.
local NATIONAL = { people = true, wanted = true, record = true, permis = true, sanction = true, vehicles = true, fines = true, crimes = true }

local function grades(list)
    local l = {}
    for i, label in ipairs(list) do l[i - 1] = { name = 'grade_' .. (i - 1), label = label, salary = 0, boss = i == #list } end
    return l
end

Config.AllowedJobs = {
    police = {
        label = 'Police nationale', short = 'PN', order = 1, channel = 'PN', color = '#3b74f0', rail = '#142a5c', rights = NATIONAL,
        grades = grades { 'Policier adjoint', 'Gardien de la paix', 'Brigadier-chef', 'Major', 'Lieutenant', 'Capitaine', 'Commandant', 'Commissaire' },
    },
    gendarmerie = {
        label = 'Gendarmerie nationale', short = 'GN', order = 2, channel = 'GN', color = '#1784b5', rail = '#0f3a52', rights = NATIONAL,
        grades = grades { 'Gendarme adjoint volontaire', 'Gendarme', 'Maréchal des logis-chef', 'Adjudant', 'Adjudant-chef', 'Major', 'Lieutenant', 'Capitaine', 'Colonel' },
    },
    pm = {
        label = 'Police municipale', short = 'PM', order = 3, channel = 'PM', color = '#1fa387', rail = '#10443a',
        rights = { people = true, permis = true, vehicles = true, fines = true },
        grades = grades { 'Gardien-brigadier', 'Brigadier-chef principal', 'Chef de service', 'Directeur' },
    },
    ambulance = {
        label = 'SAMU', short = 'SAMU', order = 4, channel = 'SAMU', color = '#d99a06', rail = '#4d3a0c', rights = {},
        grades = grades { 'Ambulancier', 'Infirmier', 'Interne', 'Médecin urgentiste', 'Médecin régulateur' },
    },
    pompier = {
        label = 'Sapeurs-pompiers', short = 'SP', order = 5, channel = 'SP', color = '#dc3b30', rail = '#5c1a17', rights = {},
        grades = grades { 'Sapeur', 'Caporal', 'Sergent', 'Adjudant', 'Lieutenant', 'Capitaine', 'Commandant' },
    },
}
-- Les métiers et grades sont créés au premier démarrage. Ensuite la base gagne (tables zex_jobs, zex_job_grades).

-- Contraventions et délits ------------------------------------------------------------------
-- Montants par classe : minoré, forfaitaire, majoré (service-public.gouv.fr, fiche F18509, novembre 2026).
Config.Classes = {
    [1] = { amount = 11, high = 33 },
    [2] = { low = 22, amount = 35, high = 75 },
    [3] = { low = 45, amount = 68, high = 180 },
    [4] = { low = 90, amount = 135, high = 375 },
    [5] = { low = 150, amount = 200, high = 450 },
}

-- class : la classe donne les montants. crime : un délit, avec ses propres montants. low = false : pas de minoration.
-- retention : le permis est retenu, l'avis le mentionne.
Config.Offenses = {
    { id = 'vit_5', group = 'Vitesse', label = 'Excès de moins de 5 km/h', class = 3, points = 0 },
    { id = 'vit_20h', group = 'Vitesse', label = 'Excès de moins de 20 km/h, hors agglomération', class = 3, points = 1 },
    { id = 'vit_20a', group = 'Vitesse', label = 'Excès de moins de 20 km/h, en agglomération', class = 4, points = 1 },
    { id = 'vit_30', group = 'Vitesse', label = 'Excès de 20 à 29 km/h', class = 4, points = 2 },
    { id = 'vit_40', group = 'Vitesse', label = 'Excès de 30 à 39 km/h', class = 4, points = 3 },
    { id = 'vit_50', group = 'Vitesse', label = 'Excès de 40 à 49 km/h', class = 4, points = 4, retention = true },
    { id = 'vit_del', group = 'Vitesse', label = 'Excès de 50 km/h ou plus', crime = true, low = 250, amount = 300, high = 600, points = 6, retention = true },

    { id = 'feu', group = 'Conduite', label = 'Feu rouge non respecté', class = 4, points = 4 },
    { id = 'stop', group = 'Conduite', label = 'Stop non respecté', class = 4, points = 4 },
    { id = 'sens', group = 'Conduite', label = 'Circulation en sens interdit', class = 4, points = 4 },
    { id = 'priorite', group = 'Conduite', label = 'Refus de priorité', class = 4, points = 4 },
    { id = 'pieton', group = 'Conduite', label = 'Refus de priorité à un piéton', class = 4, points = 6 },
    { id = 'ligne', group = 'Conduite', label = 'Franchissement d\'une ligne continue', class = 4, points = 3 },
    { id = 'chevauche', group = 'Conduite', label = 'Chevauchement d\'une ligne continue', class = 4, points = 1 },
    { id = 'depasse', group = 'Conduite', label = 'Dépassement dangereux', class = 4, points = 3 },
    { id = 'distance', group = 'Conduite', label = 'Distance de sécurité non respectée', class = 4, points = 3 },
    { id = 'tel', group = 'Conduite', label = 'Téléphone tenu en main au volant', class = 4, points = 3 },
    { id = 'cligno', group = 'Conduite', label = 'Changement de direction sans clignotant', class = 2, points = 3 },
    { id = 'klaxon', group = 'Conduite', label = 'Usage abusif du klaxon', class = 2, points = 0 },

    { id = 'ceinture', group = 'Équipement', label = 'Ceinture non attachée', class = 4, points = 3 },
    { id = 'casque', group = 'Équipement', label = 'Conduite sans casque', class = 4, points = 3 },

    { id = 'gene', group = 'Stationnement', label = 'Stationnement gênant', class = 2, points = 0, low = false },
    { id = 'tresgene', group = 'Stationnement', label = 'Stationnement très gênant', class = 4, points = 0, low = false },
    { id = 'danger', group = 'Stationnement', label = 'Stationnement dangereux', class = 4, points = 3 },

    { id = 'alcool', group = 'Alcool et stupéfiants', label = 'Alcoolémie de 0,5 à 0,8 g/L', class = 4, points = 6, retention = true },
    { id = 'stup', group = 'Alcool et stupéfiants', label = 'Usage de stupéfiants', crime = true, low = 150, amount = 200, high = 450, points = 0 },

    { id = 'permis', group = 'Papiers', label = 'Conduite sans permis', crime = true, low = 640, amount = 800, high = 1600, points = 0 },
    { id = 'assurance', group = 'Papiers', label = 'Conduite sans assurance', crime = true, low = 400, amount = 500, high = 1000, points = 0 },
}
for _, o in ipairs(Config.Offenses) do
    local c = o.class and Config.Classes[o.class]
    if c then
        if o.low == nil then o.low = c.low end
        o.amount, o.high = o.amount or c.amount, o.high or c.high
    end
end

-- En France : 15 jours pour le tarif minoré, 45 jours avant majoration. Ici, en jours réels, plus courts.
Config.Fines = { minor_days = 2, expiry_days = 7, check_interval_minutes = 30, max_amount = 100000 }
Config.Citizens = { minimum_search_length = 2 }
-- À zéro point, le permis est invalidé et on ne peut le repasser qu'après ce délai (6 mois en France).
Config.Permis = { max_points = 12, license = 'driver', invalid_days = 7 }
Config.Vehicle = { scan_distance = 5.0 }
Config.Assurance = { duration_days = 30, cost = 600 }

-- Bornes sur place, en plus des commandes /amendes et /assurer. À renseigner : { vector3(x, y, z), ... }
Config.BankPoints = {}
Config.InsurancePoints = {}

-- Appels d'urgence --------------------------------------------------------------------------
Config.Dispatch = {
    keep = 40,            -- appels gardés au plus
    minutes = 60,         -- puis un appel disparaît
    card_seconds = 12,    -- durée de la carte à l'écran
    blip_seconds = 180,   -- durée du point sur la carte
    call_cooldown = 30,   -- secondes entre deux appels d'un même joueur
}

local FORCES = { 'police', 'gendarmerie', 'pm' }
local SECOURS = { 'ambulance', 'pompier' }
local TOUS = { 'police', 'gendarmerie', 'pm', 'ambulance', 'pompier' }

-- Les numéros : /15, /17, /18, /112, /114, ou depuis le téléphone.
Config.Numbers = {
    ['15'] = { label = 'SAMU', to = { 'ambulance' } },
    ['17'] = { label = 'Police secours', to = FORCES },
    ['18'] = { label = 'Sapeurs-pompiers', to = { 'pompier' } },
    ['112'] = { label = 'Urgences', to = TOUS },
    ['114'] = { label = 'Urgences par SMS', to = TOUS },
}

-- Les alertes du jeu : le nom de gauche est celui envoyé par slade-dispatch. number : l'étiquette de la carte.
Config.Alerts = {
    vehicletheft = { title = 'Vol de véhicule', number = '17', to = FORCES },
    carboosting = { title = 'Vol de véhicule', number = '17', to = FORCES },
    carjack = { title = 'Vol de véhicule avec violences', number = '17', to = FORCES, urgent = true },
    shooting = { title = 'Coups de feu', number = '17', to = FORCES, urgent = true },
    vehicleshots = { title = 'Coups de feu depuis un véhicule', number = '17', to = FORCES, urgent = true },
    driveby = { title = 'Coups de feu depuis un véhicule', number = '17', to = FORCES, urgent = true },
    melee = { title = 'Violences sur la voie publique', number = '17', to = FORCES },
    hunting = { title = 'Chasse illégale', number = '17', to = { 'gendarmerie' } },
    speeding = { title = 'Conduite dangereuse', number = '17', to = FORCES },
    susactivity = { title = 'Comportement suspect', number = '17', to = FORCES },
    suspicioushandoff = { title = 'Trafic de stupéfiants supposé', number = '17', to = FORCES },
    prisonbreak = { title = 'Évasion de détenu', number = '17', to = { 'police', 'gendarmerie' }, urgent = true },
    houserobbery = { title = 'Cambriolage en cours', number = '17', to = FORCES },
    storerobbery = { title = 'Vol à main armée : commerce', number = '17', to = FORCES, urgent = true },
    bankrobbery = { title = 'Vol à main armée : banque', number = '17', to = FORCES, urgent = true },
    paletobankrobbery = { title = 'Vol à main armée : banque', number = '17', to = FORCES, urgent = true },
    pacificbankrobbery = { title = 'Vol à main armée : banque', number = '17', to = FORCES, urgent = true },
    unionrobbery = { title = 'Vol à main armée : banque', number = '17', to = FORCES, urgent = true },
    vangelicorobbery = { title = 'Vol à main armée : bijouterie', number = '17', to = FORCES, urgent = true },
    vanrobbery = { title = 'Attaque de fourgon blindé', number = '17', to = FORCES, urgent = true },
    trainrobbery = { title = 'Attaque de train', number = '17', to = FORCES, urgent = true },
    artgalleryrobbery = { title = 'Vol dans une galerie d\'art', number = '17', to = FORCES },
    humanelabsrobbery = { title = 'Vol dans un laboratoire', number = '17', to = FORCES },
    bobcatsecurityheist = { title = 'Vol dans une société de sécurité', number = '17', to = FORCES, urgent = true },
    undergroundrobbery = { title = 'Intrusion dans un site protégé', number = '17', to = FORCES },
    yachtheist = { title = 'Vol à bord d\'un navire', number = '17', to = FORCES },
    drugboatrobbery = { title = 'Embarcation suspecte', number = '17', to = { 'police', 'gendarmerie' } },
    signrobbery = { title = 'Dégradation de biens publics', number = '17', to = FORCES },
    explosion = { title = 'Explosion', number = '18', to = TOUS, urgent = true },
    civdown = { title = 'Personne blessée', number = '15', to = SECOURS, urgent = true },
    civdead = { title = 'Personne inconsciente', number = '15', to = SECOURS, urgent = true },
    officerdown = { title = 'Agent blessé', number = '17', to = TOUS, urgent = true, agent = true },
    officerdistress = { title = 'Agent en détresse', number = '17', to = FORCES, urgent = true, agent = true },
    officerbackup = { title = 'Demande de renfort', number = '17', to = FORCES, urgent = true, agent = true },
    emsdown = { title = 'Secouriste blessé', number = '15', to = TOUS, urgent = true, agent = true },
    -- Les anciennes commandes /911 et /311 de slade-dispatch
    ['911call'] = { title = 'Appel au 17', number = '17', to = FORCES, phone = true },
    ['311call'] = { title = 'Appel au 15', number = '15', to = { 'ambulance' }, phone = true },
}
-- Le bouton « Renfort » de la tablette, selon le service.
Config.Backup = { police = FORCES, gendarmerie = FORCES, pm = FORCES, ambulance = TOUS, pompier = TOUS }

-- Le geste pendant que la tablette est ouverte, à pied seulement. Un nom de GTA VI, ou false : aucun.
-- Il demande 6m_animations 1 dans config.cfg. Les noms : https://getzexm.com/fr/docs/emotes/
Config.Gesture = 'STAND_CELLPHONE'

Config = {}

Config.AdminGroups = { owner = true, superadmin = true, admin = true }
Config.Commands = { menu = 'mecano', admin = 'atelier' }

-- Les entreprises : métier → nom et grades. Ajoutez une ligne pour ouvrir un second garage concurrent.
-- Les grades sont écrits dans la base au premier démarrage ; ensuite c'est la base qui gagne.
Config.Companies = {
    mecano = {
        label = 'Garage mécanique',
        grades = {
            [0] = { label = 'Apprenti', salary = 0 },
            [1] = { label = 'Mécanicien', salary = 0 },
            [2] = { label = 'Chef d\'atelier', salary = 0 },
            [3] = { label = 'Patron', salary = 0, boss = true },
        },
    },
}

-- Le grade minimum pour chaque chose. La gestion de l'entreprise est réservée au patron.
Config.Grades = { work = 0, bill = 0, unlock = 0, tow = 0, tune = 1, announce = 2 }

Config.WorkshopRadius = 25.0    -- mètres autour d'un atelier où les réparations complètes sont possibles
Config.VehicleDistance = 6.0    -- entre le mécano et le véhicule
Config.PointDistance = 2.0

-- L'usure -----------------------------------------------------------------------------------
-- De 100 (neuf) à 0. Seulement sur les véhicules des joueurs. Un véhicule usé roule toujours.
Config.Wear = {
    every = 15,       -- secondes entre deux calculs
    warn = 35,        -- le conducteur est prévenu sous ce niveau
    critical = 15,
    -- rate : usure à chaque calcul, multipliée par la vitesse.
    -- power : ce qui reste de vitesse et de force à 0. ZexM ne sait pas allonger le freinage : les freins préviennent seulement.
    -- fragile : dégâts du moteur à 0 (1 : comme le jeu).
    parts = {
        { id = 'freins', label = 'Freins', rate = 0.08 },
        { id = 'huile', label = 'Huile', rate = 0.05, power = 0.75, fragile = 3.0 },
        { id = 'bougies', label = 'Bougies', rate = 0.04, power = 0.65 },
        { id = 'pneus', label = 'Pneus', rate = 0.06, power = 0.70 },
    },
}

-- Les réparations ---------------------------------------------------------------------------
-- item : consommé (keep : gardé).   wear : la pièce remise à neuf ; 'tout' : les quatre.
-- anywhere : possible hors de l'atelier. Le reste se fait seulement à l'atelier.
Config.Repairs = {
    { id = 'depannage', label = 'Remise en route', item = 'toolbox', keep = true, seconds = 10, engine = 0.45, anywhere = true, only = 'route' },
    { id = 'freins', label = 'Changer les plaquettes', item = 'piece_frein', seconds = 8, wear = 'freins' },
    { id = 'huile', label = 'Faire la vidange', item = 'piece_huile', seconds = 8, wear = 'huile' },
    { id = 'bougies', label = 'Changer les bougies', item = 'piece_bougie', seconds = 8, wear = 'bougies' },
    { id = 'pneus', label = 'Changer les pneus', item = 'piece_pneu', amount = 4, seconds = 10, wear = 'pneus' },
    { id = 'moteur', label = 'Réparer le moteur', item = 'kit_moteur', seconds = 12, engine = 1.0 },
    { id = 'carrosserie', label = 'Refaire la carrosserie', item = 'kit_carrosserie', seconds = 12, body = true },
    { id = 'complet', label = 'Réparation complète', item = 'kit_complet', seconds = 15, engine = 1.0, body = true, wear = 'tout', anywhere = true },
}

-- Les autres gestes sur un véhicule, partout.
Config.Services = {
    { id = 'laver', label = 'Laver', seconds = 6, grade = 'work' },
    { id = 'ouvrir', label = 'Ouvrir les portes', seconds = 8, grade = 'unlock' },
    { id = 'remorquer', label = 'Remorquer au garage du propriétaire', seconds = 10, grade = 'tow', sure = true },
}

-- La préparation moteur, à l'atelier : payée par le propriétaire, qui doit être présent et accepter.
-- power : vitesse et force (2 est le maximum du jeu).
Config.Tuning = {
    distance = 10.0,
    seconds = 12,
    levels = {
        { label = 'Préparation 1', price = 6500, power = 1.05 },
        { label = 'Préparation 2', price = 9500, power = 1.10 },
        { label = 'Préparation 3', price = 15000, power = 1.15 },
    },
}

-- Le comptoir de pièces : payé par la banque de l'employé, versé à l'entreprise ------------------
Config.Shop = {
    { 'piece_frein', 400 }, { 'piece_huile', 250 }, { 'piece_bougie', 200 }, { 'piece_pneu', 300 },
    { 'kit_moteur', 2500 }, { 'kit_carrosserie', 2000 }, { 'kit_complet', 5000 }, { 'toolbox', 1500 }, { 'wash_kit', 40 },
}

-- Les objets créés par ce script. La caisse à outils et le nettoyage viennent de l'inventaire ZEX.
Config.Items = {
    piece_frein = { label = 'Plaquettes de frein', weight = 1500, max = 8 },
    piece_huile = { label = 'Bidon d\'huile', weight = 2000, max = 6 },
    piece_bougie = { label = 'Jeu de bougies', weight = 300, max = 8 },
    piece_pneu = { label = 'Pneu', weight = 4000, max = 8 },
    kit_moteur = { label = 'Kit moteur', weight = 6000, max = 2 },
    kit_carrosserie = { label = 'Kit carrosserie', weight = 5000, max = 2 },
    kit_complet = { label = 'Kit de réparation complet', weight = 9000, max = 1 },
}

-- Les factures ------------------------------------------------------------------------------
Config.Bill = { min = 10, max = 50000, distance = 5.0, seconds = 45 }
Config.Commission = 10           -- % versés à l'employé sur une facture ou une préparation
Config.MaxTransfer = 1000000     -- dépôt ou retrait du patron
Config.HireDistance = 5.0
Config.LogDays = 30              -- le journal plus ancien est effacé au démarrage

-- Les annonces à tous les joueurs (75 caractères au plus). %s : le nom de l'entreprise.
Config.AnnounceEvery = 300       -- secondes entre deux annonces d'une entreprise
Config.Announces = {
    { id = 'ouvert', label = 'Ouverture', text = '%s est ouvert. Passez nous voir !' },
    { id = 'ferme', label = 'Fermeture', text = '%s ferme ses portes. À bientôt !' },
    { id = 'recrute', label = 'Recrutement', text = '%s recrute : présentez-vous à l\'atelier.' },
}

-- Ce que le staff place avec /atelier.
Config.Points = {
    atelier = { label = 'Atelier', icon = 'wrench' },
    pieces = { label = 'Comptoir de pièces', icon = 'box' },
}

-- Le geste pendant le travail (6m_animations 1 dans config.cfg). '' : aucun.
Config.Gesture = 'KNEEL_INSPECT'

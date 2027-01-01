Config = {}

Config.AdminGroups = { owner = true, superadmin = true, admin = true }
Config.Commands = { menu = 'tabac', admin = 'tabacadmin' }

-- Le métier. Les grades sont écrits dans la base au premier démarrage ; ensuite c'est la base qui gagne.
Config.Job = 'tabac'
Config.Company = {
    label = 'Le Bar-Tabac',
    grades = {
        [0] = { label = 'Vendeur', salary = 0 },
        [1] = { label = 'Responsable', salary = 0 },
        [2] = { label = 'Patron', salary = 0, boss = true },
    },
}
Config.Grades = { work = 0, manage = 1 }   -- manage : commander, fixer les prix, sortir du stock, annoncer

Config.PointDistance = 2.0
Config.AskSeconds = 45           -- le temps pour répondre à une offre d'emploi
Config.HireDistance = 5.0
Config.MaxTransfer = 1000000     -- dépôt ou retrait du patron
Config.LogDays = 30              -- le journal plus ancien est effacé au démarrage

-- Le comptoir ------------------------------------------------------------------------------------
Config.Shop = {
    max = 20,                    -- du même produit par achat
    lines = 15,                  -- produits différents par achat
    commission = 10,             -- % d'une vente du rayon, partagés entre les employés en service près du comptoir
    commissionDistance = 8.0,
    -- Rayon vide : le produit reste vendu « en dépannage », plus cher, et ne rapporte rien à l'entreprise.
    -- false : un tabac tenu seulement par les joueurs.
    backup = 1.3,                -- prix le plus haut du produit, multiplié par ce nombre
}

-- Le stock ---------------------------------------------------------------------------------------
Config.Stock = {
    shelf = 60,                  -- d'un produit en rayon, au plus
    move = 100,                  -- par dépôt ou retrait en réserve
    seconds = 4, each = 1, most = 20,   -- mise en rayon : départ, puis par produit, jusqu'à 20 secondes
}

-- Le grossiste : payé par l'entreprise, livré en réserve après "minutes", ou tout de suite si un employé va la chercher.
Config.Orders = { minutes = 20, pending = 3, lots = 20 }
Config.Delivery = {
    vehicle = 15.0,              -- mètres entre l'employé et son véhicule
    seconds = 8,                 -- charger, puis décharger
    minutes = 30,                -- passé ce délai, elle repart en livraison normale
    discount = 10,               -- % de la commande rendus à l'entreprise
    bonus = { percent = 3, min = 20, max = 150 },   -- prime de l'employé, payée par le grossiste
}

-- Les jeux ---------------------------------------------------------------------------------------
-- lots : { gain, sur } = une chance sur "sur" de gagner "gain". Le gain est tiré par le serveur.
-- Jusqu'à "instant" : payé en liquide tout de suite. Au-dessus : à encaisser au comptoir.
Config.Scratch = {
    instant = 50, seconds = 60, announce = 5000,
    games = {
        tabac_banco = { label = 'Banco', colour = '#1f9d55',
            lots = { { 2, 6 }, { 4, 12 }, { 10, 40 }, { 20, 120 }, { 100, 1500 }, { 1000, 40000 } } },
        tabac_astro = { label = 'Astro', colour = '#3b5bdb',
            lots = { { 5, 6 }, { 10, 12 }, { 20, 35 }, { 50, 120 }, { 100, 400 }, { 500, 3000 }, { 5000, 50000 }, { 20000, 500000 } } },
        tabac_cash = { label = 'Cash', colour = '#d98b0b',
            lots = { { 10, 5 }, { 20, 10 }, { 50, 40 }, { 100, 120 }, { 500, 1500 }, { 2000, 15000 }, { 10000, 150000 }, { 50000, 1000000 } } },
    },
}
Config.Loto = {
    item = 'tabac_loto',
    numbers = 20, picks = 4,     -- cocher 4 numéros sur 20
    hour = 21, minute = 0,       -- heure du serveur. Serveur éteint à cette heure : tirage au démarrage suivant, le même jour
    start = 2000, each = 2,      -- cagnotte de départ, et ce que chaque grille lui ajoute
    prizes = { [2] = 5, [3] = 75 },   -- bons numéros → gain. Tous les bons numéros : la cagnotte, partagée
    max = 20,                    -- grilles par joueur et par tirage
}
Config.CashFrom = 2000           -- au comptoir, un gain de ce montant ou plus va en banque

-- Le braquage de la caisse -------------------------------------------------------------------------
Config.Robbery = {
    police = 0,                  -- agents en service nécessaires
    seconds = 45, distance = 5.0,
    every = 20,                  -- minutes entre deux braquages
    abandon = 2,                 -- minutes avant de recommencer après un abandon
    closed = 5,                  -- minutes de comptoir fermé ensuite
    loot = { 400, 900 },
}
Config.Forces = { 'police', 'gendarmerie', 'pm' }

-- La contrebande : des paquets sans timbre, payés en liquide. Les forces de l'ordre déposent ce qu'elles saisissent.
Config.Smuggling = {
    item = 'tabac_contrebande', price = 5,
    stock = 60, minutes = 60,    -- paquets par arrivage, et temps entre deux arrivages
    each = 20,                   -- paquets par joueur et par arrivage
    bonus = 4,                   -- par paquet saisi, versé au service de l'agent
}

-- Fumer --------------------------------------------------------------------------------------------
-- uses : ce que contient l'objet. Le geste demande 6m_animations 1 dans config.cfg ; '' : aucun geste.
Config.Smoke = {
    gesture = 'STAND_SMOKE', seconds = 20,
    lighters = { 'tabac_briquet', 'tabac_zippo' },
    items = {
        tabac_marlboro = { uses = 20 }, tabac_camel = { uses = 20 }, tabac_gauloises = { uses = 20 }, tabac_lucky = { uses = 20 },
        tabac_contrebande = { uses = 20 }, tabac_cigarillo = { uses = 10 }, tabac_cigare = { uses = 1 }, tabac_cbd_joint = { uses = 1 },
    },
    vape = { item = 'tabac_vape', liquids = { tabac_liquide_rouge = 30, tabac_liquide_menthe = 30 } },
    roll = { item = 'tabac_cbd_fleur', paper = 'tabac_feuilles', leaves = 32, gives = 'tabac_cbd_joint', seconds = 4 },
    cartons = { tabac_marlboro_10 = 'tabac_marlboro', tabac_camel_10 = 'tabac_camel', tabac_gauloises_10 = 'tabac_gauloises', tabac_lucky_10 = 'tabac_lucky' },
    packs = 10,                  -- paquets par cartouche
}
Config.Drinks = { tabac_ricard = { thirst = 10, seconds = 4, model = 'prop_am_drink_cocktail_01a' } }

-- Les annonces à tous les joueurs (75 caractères au plus). %s : le nom de l'entreprise.
Config.AnnounceEvery = 300
Config.Announces = {
    { id = 'ouvert', label = 'Ouverture', text = '%s est ouvert : tabac, jeux et café.' },
    { id = 'ferme', label = 'Fermeture', text = '%s ferme ses portes. À bientôt !' },
    { id = 'recrute', label = 'Recrutement', text = '%s recrute : présentez-vous au comptoir.' },
}

-- Ce que le staff place avec /tabacadmin. ped : un personnage, tourné comme vous ; il lui faut 6m_pnj_script 1.
Config.Points = {
    { id = 'comptoir', label = 'Comptoir', icon = 'person', text = 'Acheter au tabac' },
    { id = 'bar', label = 'Bar', icon = 'hand', text = 'Commander au bar' },
    { id = 'rayon', label = 'Rayon', icon = 'box', text = 'Mettre en rayon' },
    { id = 'reserve', label = 'Réserve', icon = 'box', text = 'Ouvrir la réserve' },
    { id = 'grossiste', label = 'Grossiste', icon = 'box', text = 'Retirer une commande' },
    { id = 'contrebande', label = 'Contrebandier', icon = 'person', text = 'Parler affaires' },
    { id = 'saisie', label = 'Dépôt des saisies', icon = 'box', text = 'Déposer la contrebande' },
    { id = 'vendeur', label = 'Personnage : vendeur', ped = 'a_m_x_aa_genpop_casual_mixed_mid_00' },
    { id = 'magasinier', label = 'Personnage : grossiste', ped = 'a_m_x_aa_hiphop_casual_mixed_mid_00' },
    { id = 'passeur', label = 'Personnage : contrebandier', ped = 'a_m_o_aa_tourist_mixed_mixed_high_00' },
}
Config.Blip = { icon = 'blip_store_kiosk', color = 47 }

-- Les objets ---------------------------------------------------------------------------------------
Config.Items = {
    tabac_marlboro = { label = 'Marlboro', weight = 30, max = 30 },
    tabac_camel = { label = 'Camel', weight = 30, max = 30 },
    tabac_gauloises = { label = 'Gauloises', weight = 30, max = 30 },
    tabac_lucky = { label = 'Lucky Strike', weight = 30, max = 30 },
    tabac_marlboro_10 = { label = 'Cartouche Marlboro', weight = 320, max = 5 },
    tabac_camel_10 = { label = 'Cartouche Camel', weight = 320, max = 5 },
    tabac_gauloises_10 = { label = 'Cartouche Gauloises', weight = 320, max = 5 },
    tabac_lucky_10 = { label = 'Cartouche Lucky Strike', weight = 320, max = 5 },
    tabac_contrebande = { label = 'Cigarettes de contrebande', weight = 30, max = 60 },
    tabac_briquet = { label = 'Briquet BIC', weight = 20, max = 20 },
    tabac_zippo = { label = 'Briquet Zippo', weight = 60, max = 5 },
    tabac_feuilles = { label = 'Feuilles OCB', weight = 10, max = 20 },
    tabac_vape = { label = 'Cigarette électronique', weight = 120, max = 5 },
    tabac_liquide_rouge = { label = 'E-liquide fruits rouges', weight = 30, max = 20 },
    tabac_liquide_menthe = { label = 'E-liquide menthe', weight = 30, max = 20 },
    tabac_cigarillo = { label = 'Cigarillos Café Crème', weight = 40, max = 20 },
    tabac_cigare = { label = 'Cigare Cohiba', weight = 20, max = 20 },
    tabac_cbd_fleur = { label = 'Fleur de CBD', weight = 5, max = 30 },
    tabac_cbd_joint = { label = 'Joint de CBD', weight = 5, max = 30 },
    tabac_banco = { label = 'Ticket Banco', weight = 2, max = 50 },
    tabac_astro = { label = 'Ticket Astro', weight = 2, max = 50 },
    tabac_cash = { label = 'Ticket Cash', weight = 2, max = 50 },
    tabac_loto = { label = 'Grille de Loto', weight = 2, max = 50 },
    tabac_ricard = { label = 'Ricard', weight = 200, max = 5, model = 'prop_am_drink_cocktail_01a' },
}

-- Les produits -------------------------------------------------------------------------------------
-- price : prix de départ ; le responsable le change entre min et max. lot : unités par lot ; cost : prix d'un lot au grossiste.
-- backup : prix en dépannage, à la place du calcul ; false : jamais vendu en dépannage.
Config.Categories = {
    { id = 'cigarettes', label = 'Cigarettes' }, { id = 'accessoires', label = 'Briquets et feuilles' }, { id = 'vape', label = 'Vape' },
    { id = 'cigares', label = 'Cigares' }, { id = 'cbd', label = 'CBD' }, { id = 'jeux', label = 'Jeux' }, { id = 'bar', label = 'Bar' },
}
Config.Products = {
    { item = 'tabac_marlboro', cat = 'cigarettes', text = '20 cigarettes', price = 13, min = 11, max = 17, lot = 10, cost = 90 },
    { item = 'tabac_camel', cat = 'cigarettes', text = '20 cigarettes', price = 12, min = 10, max = 16, lot = 10, cost = 80 },
    { item = 'tabac_gauloises', cat = 'cigarettes', text = '20 cigarettes', price = 12, min = 10, max = 16, lot = 10, cost = 80 },
    { item = 'tabac_lucky', cat = 'cigarettes', text = '20 cigarettes', price = 12, min = 10, max = 16, lot = 10, cost = 80 },
    { item = 'tabac_marlboro_10', cat = 'cigarettes', text = '10 paquets', price = 125, min = 105, max = 160, lot = 2, cost = 180, backup = false },
    { item = 'tabac_camel_10', cat = 'cigarettes', text = '10 paquets', price = 115, min = 95, max = 150, lot = 2, cost = 160, backup = false },
    { item = 'tabac_gauloises_10', cat = 'cigarettes', text = '10 paquets', price = 115, min = 95, max = 150, lot = 2, cost = 160, backup = false },
    { item = 'tabac_lucky_10', cat = 'cigarettes', text = '10 paquets', price = 115, min = 95, max = 150, lot = 2, cost = 160, backup = false },

    { item = 'tabac_briquet', cat = 'accessoires', text = 'Indispensable pour fumer', price = 2, min = 2, max = 5, lot = 20, cost = 20 },
    { item = 'tabac_zippo', cat = 'accessoires', text = 'En métal', price = 45, min = 35, max = 80, lot = 2, cost = 50, backup = false },
    { item = 'tabac_feuilles', cat = 'accessoires', text = '32 feuilles', price = 2, min = 1, max = 4, lot = 50, cost = 50 },

    { item = 'tabac_vape', cat = 'vape', text = 'À utiliser avec un e-liquide', price = 40, min = 30, max = 60, lot = 5, cost = 125 },
    { item = 'tabac_liquide_rouge', cat = 'vape', text = '30 utilisations', price = 7, min = 5, max = 12, lot = 10, cost = 40 },
    { item = 'tabac_liquide_menthe', cat = 'vape', text = '30 utilisations', price = 7, min = 5, max = 12, lot = 10, cost = 40 },

    { item = 'tabac_cigarillo', cat = 'cigares', text = 'Boîte de 10', price = 12, min = 9, max = 18, lot = 10, cost = 80 },
    { item = 'tabac_cigare', cat = 'cigares', text = 'À l\'unité', price = 25, min = 18, max = 40, lot = 10, cost = 150 },

    { item = 'tabac_cbd_joint', cat = 'cbd', text = 'Déjà roulé, sans THC', price = 8, min = 6, max = 12, lot = 10, cost = 50 },
    { item = 'tabac_cbd_fleur', cat = 'cbd', text = '1 g, à rouler avec une feuille', price = 5, min = 4, max = 9, lot = 10, cost = 30 },

    -- Les jeux ont un prix fixe ; l'entreprise garde 10 %.
    { item = 'tabac_banco', cat = 'jeux', text = 'Jusqu\'à 1 000 €', price = 2, min = 2, max = 2, backup = 2, lot = 50, cost = 90 },
    { item = 'tabac_astro', cat = 'jeux', text = 'Jusqu\'à 20 000 €', price = 5, min = 5, max = 5, backup = 5, lot = 50, cost = 225 },
    { item = 'tabac_cash', cat = 'jeux', text = 'Jusqu\'à 50 000 €', price = 10, min = 10, max = 10, backup = 10, lot = 25, cost = 225 },
    { item = 'tabac_loto', cat = 'jeux', text = 'Tirage chaque soir', price = 5, min = 5, max = 5, backup = 5, lot = 50, cost = 225 },

    -- Le café et la bière sont ceux de l'inventaire ZEX.
    { item = 'coffee', cat = 'bar', text = 'Au comptoir', price = 3, min = 2, max = 5, lot = 5, cost = 5 },
    { item = 'beer', cat = 'bar', text = 'Pression ou bouteille', price = 5, min = 4, max = 8, lot = 12, cost = 30 },
    { item = 'tabac_ricard', cat = 'bar', text = 'Avec de l\'eau fraîche', price = 6, min = 4, max = 9, lot = 12, cost = 36 },
}

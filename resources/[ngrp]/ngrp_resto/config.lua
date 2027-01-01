Config = {}

Config.AdminGroups = { owner = true, superadmin = true, admin = true }
Config.Commands = { menu = 'restaurant', admin = 'resto' }

-- Les restaurants : métier → nom et cuisine (Config.Types). Un restaurant n'existe pour les joueurs
-- que lorsque le staff a placé ses lieux avec /resto. Ajoutez une ligne pour en ouvrir un autre.
-- Les grades sont écrits dans la base au premier démarrage ; ensuite c'est la base qui gagne.
local GRADES = {
    [0] = { label = 'Équipier', salary = 0 },
    [1] = { label = 'Cuisinier', salary = 0 },
    [2] = { label = 'Gérant', salary = 0 },
    [3] = { label = 'Patron', salary = 0, boss = true },
}
Config.Companies = {
    burger = { label = 'Le Burger', type = 'burger', grades = GRADES },
    pizzeria = { label = 'La Pizzeria', type = 'pizza', grades = GRADES },
    kebab = { label = 'Le Kebab', type = 'kebab', grades = GRADES },
    tacos = { label = 'Le Tacos', type = 'tacos', grades = GRADES },
}

-- Le grade minimum pour chaque chose. La carte et la gestion sont réservées au patron.
Config.Grades = { work = 0, supply = 2, announce = 2 }

Config.PointDistance = 2.0
Config.SellDistance = 5.0        -- entre l'employé et le joueur qui commande
Config.AskSeconds = 45           -- le temps pour répondre à une commande ou à une offre
Config.HireDistance = 5.0
Config.MaxTransfer = 1000000     -- dépôt ou retrait du patron
Config.LogDays = 30              -- le journal plus ancien est effacé au démarrage

-- La cuisine -------------------------------------------------------------------------------------
Config.Cook = {
    seconds = 5, each = 2,       -- le premier plat, puis chaque plat de plus
    batch = 5,                   -- plats au plus en une fois
    maxRecipes = 30,             -- par carte (plats, boissons)
    name = { 3, 28 },            -- longueur du nom d'une recette
    maxPrice = 1000,
}

-- Ce qu'un repas rend, sur 100 : base + plus par ingrédient, jusqu'à max.
Config.Meal = { hunger = { base = 15, plus = 6, max = 80 }, thirst = { base = 20, plus = 8, max = 70 }, seconds = 5 }

-- L'argent ---------------------------------------------------------------------------------------
Config.Supply = { food = 5, drink = 3, max = 50 }   -- prix d'un ingrédient, payé par l'entreprise
Config.Commission = 10           -- % versés à l'employé sur une commande d'un joueur

-- Le client du comptoir (PNJ) : il paie le prix des ingrédients multiplié par "margin", à l'entreprise.
-- Il lui faut 6m_pnj_script 1 et 6m_pnj_ronde 1 dans config.cfg. Sans eux la vente marche, mais on ne le voit pas.
Config.Customer = {
    margin = 2,
    share = 20,                  -- % de cette vente versés à l'employé
    every = 45,                  -- secondes entre deux clients d'un restaurant
    patience = 60,               -- secondes avant qu'il reparte
    speed = 1.4,                 -- mètres par seconde
    height = 0.0,                -- à changer s'il flotte (-1.0) ou s'enfonce
    models = {
        'a_f_x_aa_genpop_casual_mixed_mid_00', 'a_m_x_aa_genpop_casual_mixed_mid_00', 'a_f_x_aa_tourist_mixed_mixed_mid_00',
        'a_m_o_aa_tourist_mixed_mixed_high_00', 'a_f_x_aa_shopping_mixed_mixed_high_00', 'a_m_x_aa_hiphop_casual_mixed_mid_00',
    },
}

Config.Storage = { slots = 50, weight = 100000 }

-- Les annonces à tous les joueurs (75 caractères au plus). %s : le nom du restaurant.
Config.AnnounceEvery = 300
Config.Announces = {
    { id = 'ouvert', label = 'Ouverture', text = '%s est ouvert. Venez manger !' },
    { id = 'ferme', label = 'Fermeture', text = '%s ferme sa cuisine. À bientôt !' },
    { id = 'recrute', label = 'Recrutement', text = '%s recrute : présentez-vous au comptoir.' },
}

-- Ce que le staff place avec /resto, dans cet ordre.
Config.Points = {
    { id = 'cuisine', label = 'Cuisine', icon = 'wrench', text = 'Cuisiner' },
    { id = 'boissons', label = 'Boissons', icon = 'wrench', text = 'Préparer une boisson' },
    { id = 'stock', label = 'Stock', icon = 'box', text = 'Ouvrir le stock' },
    { id = 'caisse', label = 'Caisse', icon = 'person', text = 'Servir au comptoir' },
    { id = 'fournisseur', label = 'Fournisseur', icon = 'box', text = 'Acheter des ingrédients' },
    { id = 'carte', label = 'Carte pour les clients', icon = 'hand', text = 'Lire la carte' },
    { id = 'entree', label = 'Client PNJ : entrée' },
    { id = 'passage', label = 'Client PNJ : passage (facultatif)' },
    { id = 'comptoir', label = 'Client PNJ : devant la caisse' },
}

-- Les objets -------------------------------------------------------------------------------------
Config.Items = {
    ingredient_burger = { label = 'Ingrédients burger', weight = 50, max = 200 },
    ingredient_pizza = { label = 'Ingrédients pizza', weight = 50, max = 200 },
    ingredient_kebab = { label = 'Ingrédients kebab', weight = 50, max = 200 },
    ingredient_tacos = { label = 'Ingrédients tacos', weight = 50, max = 200 },
    ingredient_boisson = { label = 'Ingrédients boisson', weight = 40, max = 200 },
    resto_burger = { label = 'Burger maison', weight = 220, max = 20, model = 'prop_am_eat_burger_01a' },
    resto_pizza = { label = 'Pizza maison', weight = 280, max = 20, model = 'prop_am_eat_pizza_slice_01a' },
    resto_kebab = { label = 'Kebab maison', weight = 260, max = 20, model = 'prop_am_food_discarded_burrito_01a' },
    resto_tacos = { label = 'Tacos maison', weight = 250, max = 20, model = 'prop_am_eat_taco_01a' },
    resto_boisson = { label = 'Boisson maison', weight = 180, max = 20, model = 'prop_am_drinkable_juice_cupplastic_01a' },
}

-- Les cuisines -----------------------------------------------------------------------------------
-- Une recette est une liste de ces ingrédients. Chacun compte pour un objet "ingredient_…".
-- starter : la carte de départ, que le patron peut poser d'un clic puis modifier.
Config.Types = {
    burger = {
        label = 'Burgers', ingredient = 'ingredient_burger', item = 'resto_burger', max = 10,
        list = {
            { 'pain', 'Pain burger', 'Base' }, { 'steak', 'Steak', 'Viande' }, { 'poulet', 'Poulet pané', 'Viande' }, { 'tenders', 'Tenders', 'Viande' },
            { 'poisson', 'Filet de poisson', 'Viande' }, { 'merguez', 'Merguez', 'Viande' }, { 'salade', 'Salade', 'Légumes' }, { 'tomate', 'Tomate', 'Légumes' },
            { 'oignon', 'Oignon', 'Légumes' }, { 'cornichon', 'Cornichon', 'Légumes' }, { 'fromage', 'Fromage', 'Garniture' }, { 'bacon', 'Bacon', 'Garniture' },
            { 'oeuf', 'Œuf', 'Garniture' }, { 'frites', 'Frites', 'Garniture' }, { 'burger', 'Sauce burger', 'Sauces' }, { 'bbq', 'Sauce BBQ', 'Sauces' },
            { 'mayonnaise', 'Mayonnaise', 'Sauces' }, { 'algerienne', 'Algérienne', 'Sauces' }, { 'harissa', 'Harissa', 'Sauces' }, { 'blanche', 'Sauce blanche', 'Sauces' },
            { 'samourai', 'Samouraï', 'Sauces' }, { 'ketchup', 'Ketchup', 'Sauces' },
        },
        starter = {
            { 'Le Classique', 45, { 'pain', 'steak', 'salade', 'tomate', 'ketchup' } },
            { 'Le Cheese Bacon', 65, { 'pain', 'steak', 'fromage', 'bacon', 'oignon', 'cornichon', 'burger' } },
            { 'Le Poulet croustillant', 55, { 'pain', 'poulet', 'salade', 'fromage', 'mayonnaise', 'frites' } },
        },
    },
    pizza = {
        label = 'Pizzas', ingredient = 'ingredient_pizza', item = 'resto_pizza', max = 10,
        list = {
            { 'pate', 'Pâte', 'Base' }, { 'tomate', 'Sauce tomate', 'Base' }, { 'creme', 'Crème fraîche', 'Base' }, { 'mozzarella', 'Mozzarella', 'Fromages' },
            { 'chevre', 'Chèvre', 'Fromages' }, { 'pepperoni', 'Pepperoni', 'Viande' }, { 'jambon', 'Jambon', 'Viande' }, { 'champignon', 'Champignons', 'Légumes' },
            { 'olive', 'Olives', 'Légumes' }, { 'poivron', 'Poivron', 'Légumes' }, { 'oignon', 'Oignon', 'Légumes' }, { 'ananas', 'Ananas', 'Garniture' },
            { 'basilic', 'Basilic', 'Garniture' }, { 'miel', 'Miel', 'Garniture' }, { 'huile', 'Huile d\'olive', 'Garniture' },
        },
        starter = {
            { 'Margherita', 45, { 'pate', 'tomate', 'mozzarella', 'basilic', 'huile' } },
            { 'Reine', 55, { 'pate', 'tomate', 'mozzarella', 'jambon', 'champignon', 'olive' } },
            { 'Chèvre miel', 50, { 'pate', 'creme', 'mozzarella', 'chevre', 'miel' } },
        },
    },
    kebab = {
        label = 'Kebabs', ingredient = 'ingredient_kebab', item = 'resto_kebab', max = 10,
        list = {
            { 'pita', 'Pain pita', 'Base' }, { 'galette', 'Galette', 'Base' }, { 'agneau', 'Agneau', 'Viande' }, { 'poulet', 'Poulet', 'Viande' },
            { 'tenders', 'Tenders', 'Viande' }, { 'merguez', 'Merguez', 'Viande' }, { 'salade', 'Salade', 'Légumes' }, { 'tomate', 'Tomate', 'Légumes' },
            { 'oignon', 'Oignon', 'Légumes' }, { 'chou', 'Chou', 'Légumes' }, { 'frites', 'Frites', 'Garniture' }, { 'fromage', 'Fromage', 'Garniture' },
            { 'blanche', 'Sauce blanche', 'Sauces' }, { 'harissa', 'Harissa', 'Sauces' }, { 'samourai', 'Samouraï', 'Sauces' }, { 'algerienne', 'Algérienne', 'Sauces' },
            { 'bbq', 'Sauce BBQ', 'Sauces' }, { 'mayonnaise', 'Mayonnaise', 'Sauces' },
        },
        starter = {
            { 'Le Complet', 55, { 'pita', 'agneau', 'salade', 'tomate', 'oignon', 'blanche' } },
            { 'Le Poulet', 50, { 'pita', 'poulet', 'salade', 'tomate', 'samourai' } },
            { 'La Galette frites', 60, { 'galette', 'agneau', 'frites', 'fromage', 'oignon', 'algerienne' } },
        },
    },
    tacos = {
        label = 'Tacos', ingredient = 'ingredient_tacos', item = 'resto_tacos', max = 10,
        list = {
            { 'galette', 'Galette', 'Base' }, { 'hachee', 'Viande hachée', 'Viande' }, { 'poulet', 'Poulet', 'Viande' }, { 'tenders', 'Tenders', 'Viande' },
            { 'merguez', 'Merguez', 'Viande' }, { 'cordon', 'Cordon bleu', 'Viande' }, { 'nuggets', 'Nuggets', 'Viande' }, { 'poisson', 'Poisson pané', 'Viande' },
            { 'salade', 'Salade', 'Légumes' }, { 'tomate', 'Tomate', 'Légumes' }, { 'oignon', 'Oignon', 'Légumes' }, { 'frites', 'Frites', 'Garniture' },
            { 'fromage', 'Fromage', 'Garniture' }, { 'fromagere', 'Sauce fromagère', 'Sauces' }, { 'algerienne', 'Algérienne', 'Sauces' }, { 'harissa', 'Harissa', 'Sauces' },
            { 'bbq', 'Sauce BBQ', 'Sauces' }, { 'blanche', 'Sauce blanche', 'Sauces' }, { 'samourai', 'Samouraï', 'Sauces' }, { 'curry', 'Curry', 'Sauces' },
        },
        starter = {
            { 'Tacos une viande', 45, { 'galette', 'hachee', 'frites', 'fromagere', 'algerienne' } },
            { 'Tacos deux viandes', 65, { 'galette', 'hachee', 'cordon', 'frites', 'fromagere', 'fromage', 'samourai' } },
            { 'Tacos poulet curry', 50, { 'galette', 'poulet', 'frites', 'fromagere', 'curry' } },
        },
    },
}

-- Les boissons, les mêmes pour tous.
Config.Drink = {
    label = 'Boissons', ingredient = 'ingredient_boisson', item = 'resto_boisson', max = 5,
    list = {
        { 'eau', 'Cristaline', 'Base' }, { 'gazeuse', 'Perrier', 'Base' }, { 'cola', 'Coca-Cola', 'Base' }, { 'limonade', 'Limonade', 'Base' }, { 'orangina', 'Orangina', 'Base' }, { 'oasis', 'Oasis Tropical', 'Base' },
        { 'icetea', 'Ice Tea pêche', 'Base' }, { 'the', 'Thé', 'Base' }, { 'glace', 'Glaçons', 'Extras' }, { 'citron', 'Citron', 'Extras' }, { 'menthe', 'Menthe', 'Extras' }, { 'sirop', 'Sirop', 'Extras' },
    },
    starter = {
        { 'Coca-Cola glacé', 12, { 'cola', 'glace' } },
        { 'Ice Tea citron', 14, { 'icetea', 'citron', 'glace' } },
        { 'Citronnade maison', 15, { 'limonade', 'citron', 'glace' } },
        { 'Thé à la menthe', 14, { 'the', 'menthe', 'sirop' } },
    },
}

Config = {}

Config.AdminGroups = { owner = true, superadmin = true, admin = true }
Config.AccessDistance = 2.0
Config.MaxQty = 50           -- par article et par achat
Config.MaxPrice = 1000000
Config.MaxItems = 60         -- articles par magasin
Config.Blip = { colour = 2 }

-- Objets jamais vendus en magasin.
Config.Forbidden = { money = true, bank = true, car_key = true }

-- Listes toutes prêtes, à ajouter d'un clic dans /magasin. Les prix restent modifiables.
Config.Presets = {
    { label = 'Supérette', items = {
        { 'water', 3 }, { 'soda', 4 }, { 'iced_tea', 4 }, { 'orange_juice', 4 }, { 'lemon_soda', 4 }, { 'coffee', 5 }, { 'energy_drink', 7 }, { 'beer', 8 },
        { 'sandwich', 8 }, { 'burger', 12 }, { 'chips', 4 }, { 'candy_bar', 3 }, { 'apple', 2 } } },
    { label = 'Pharmacie', items = {
        { 'bandage', 25 }, { 'painkillers', 40 }, { 'first_aid_kit', 150 } } },
    { label = 'Quincaillerie', items = {
        { 'flashlight', 30 }, { 'repair_kit', 250 }, { 'toolbox', 180 }, { 'wash_kit', 40 }, { 'fuel_can', 120 } } },
    { label = 'Électronique', items = {
        { 'phone', 450 }, { 'radio', 250 }, { 'camera', 300 }, { 'binoculars', 90 }, { 'notebook', 10 } } },
}

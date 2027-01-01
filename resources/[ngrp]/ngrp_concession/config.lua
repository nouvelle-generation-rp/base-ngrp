Config = {}

Config.AdminGroups = { owner = true, superadmin = true, admin = true }
Config.AccessDistance = 2.0

-- Métier créé au démarrage pour le mode « société ». Ensuite la base gagne (tables zex_jobs, zex_job_grades).
Config.Job = { name = 'concessionnaire', label = 'Concessionnaire' }
Config.Grades = {
    [0] = { label = 'Stagiaire', salary = 0 },
    [1] = { label = 'Vendeur', salary = 0 },
    [2] = { label = 'Chef des ventes', salary = 0 },
    [3] = { label = 'Patron', salary = 0, boss = true },
}

Config.PayAccount = 'bank'        -- compte qui paie les achats : 'bank' ou 'money'
Config.BuybackPercent = 50        -- rachat, en % du prix de gros (réglable par concession)
Config.ResellDistance = 12.0
Config.MinMarkup = 1.0            -- prix du patron : entre prix de gros × Min et × Max
Config.MaxMarkup = 3.0
Config.MaxStockOrder = 50
Config.MaxExhibitions = 3
Config.MaxMoney = 50000000
Config.MaxLog = 60

Config.TestDrive = { seconds = 120, cooldown = 60 }
Config.Contract = { distance = 5.0, seconds = 180 }

Config.Colours = {
    { name = 'Blanc', rgb = { 240, 240, 240 } },
    { name = 'Noir', rgb = { 10, 10, 12 } },
    { name = 'Gris', rgb = { 110, 112, 118 } },
    { name = 'Rouge', rgb = { 200, 24, 40 } },
    { name = 'Rose Vice', rgb = { 255, 79, 163 } },
    { name = 'Violet', rgb = { 123, 47, 247 } },
    { name = 'Bleu', rgb = { 20, 80, 200 } },
    { name = 'Turquoise', rgb = { 45, 226, 230 } },
    { name = 'Vert', rgb = { 30, 150, 80 } },
    { name = 'Jaune', rgb = { 250, 200, 20 } },
    { name = 'Orange', rgb = { 255, 130, 40 } },
}

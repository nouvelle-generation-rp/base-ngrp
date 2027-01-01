Config = {}

Config.AdminGroups = { owner = true, superadmin = true, admin = true }
Config.AccessDistance = 2.2
Config.PointRadius = 2.0
Config.Cooldown = 180        -- secondes avant de refaire le même chantier
Config.CancelKey = 177       -- Retour arrière (ou la commande /interim_stop)
Config.PayAccount = 'money'  -- 'money' (liquide) ou 'bank'
Config.MaxPoints = 12
Config.BlipColour = 5

-- L'expérience augmente la paie, par chantier.
Config.XP = { perMission = 6, max = 150, perXp = 0.25, maxBonus = 30 }

-- Les métiers proposés dans /interim. Les lieux se placent en jeu.
--   kind  'round' : une tournée de points ; 'carry' : aller chercher puis livrer
--   time  secondes par action ; ped / scenarios / prop : ignorés si le jeu ne les connaît pas
--   scenarios  gestes de GTA VI (6m_animations 1 dans config.cfg) : https://getzexm.com/fr/docs/emotes/
Config.TemplateOrder = { 'manutention', 'entretien', 'jardinage', 'hotel' }
Config.Templates = {
    manutention = {
        label = 'Manutention', kind = 'carry', pay = 95, trips = 10, time = 6,
        description = 'Récupère les colis au stock et livre-les au quai.',
        ped = 's_m_m_autoshop_02', pickup = 'Prendre un colis', drop = 'Déposer le colis',
        scenarios = { 'KNEEL_INSPECT' },
        carry = { prop = 'prop_cs_cardbox_01', bone = 28422 },
    },
    entretien = {
        label = 'Entretien', kind = 'round', pay = 72, time = 8,
        description = 'Nettoie chaque zone de la tournée.',
        ped = 's_m_m_janitor', action = 'Nettoyer', scenarios = { 'KNEEL_INSPECT' },
    },
    jardinage = {
        label = 'Jardinage', kind = 'round', pay = 66, time = 6,
        description = 'Entretiens les massifs et les allées.',
        ped = 's_m_m_gardener_01', action = 'Jardiner', scenarios = { 'KNEEL_INSPECT' },
    },
    hotel = {
        label = 'Service d’étage', kind = 'round', pay = 78, time = 6,
        description = 'Vérifie que les chambres ont bien été libérées.',
        ped = 's_f_y_migrant_01', action = 'Frapper à la porte',
        messages = {
            'La chambre semble vide.',
            'Personne ne répond : chambre libre.',
            'Une voix répond : « Oui oui, on s’en va ! »',
            '« Deux minutes, on dégage ! »',
            'On va les laisser finir tranquillement…',
            'Bof… on repassera plus tard.',
        },
    },
}

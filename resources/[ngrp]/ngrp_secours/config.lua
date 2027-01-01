Config = {}

Config.AdminGroups = { owner = true, superadmin = true, admin = true }
Config.Commands = { care = 'soigner', admin = 'secours', exercise = 'incendie' }

-- Les services. Les métiers et leurs grades viennent de ngrp_neo.
Config.Jobs = {
    ambulance = { label = 'SAMU', number = '15', color = '#d99a06' },
    pompier = { label = 'Sapeurs-pompiers', number = '18', color = '#dc3b30' },
}

-- À terre -----------------------------------------------------------------------------------
Config.Death = {
    WithRescue = 300,     -- secondes avant de pouvoir se réveiller seul, quand un secouriste est en service
    WithoutRescue = 20,   -- quand personne n'est en service
    SpotHealth = 50,      -- vie en se réveillant sur place, sur 100
    HospitalHealth = 100, -- vie en se réveillant à l'hôpital (le plus proche, si le staff en a placé un)
}

-- Les soins ---------------------------------------------------------------------------------
-- down : pour un patient à terre (true), conscient (false), ou les deux (nil).
-- item : l'objet demandé ; keep : il n'est pas consommé.   health : points rendus, sur 100.
-- jobs : le grade minimum par métier. Comme en France, le défibrillateur est ouvert à tous les secouristes,
-- mais les médicaments sont réservés aux infirmiers et aux médecins du SAMU.
local TOUS, INFIRMIER = { ambulance = 0, pompier = 0 }, { ambulance = 1 }
Config.Care = {
    { id = 'pansement', label = 'Poser un pansement', item = 'bandage', seconds = 5, health = 25, down = false, jobs = TOUS },
    { id = 'trousse', label = 'Soigner les plaies', item = 'first_aid_kit', seconds = 10, health = 60, down = false, jobs = TOUS },
    { id = 'perfusion', label = 'Poser une perfusion', item = 'perfusion', seconds = 8, health = 100, down = false, jobs = INFIRMIER },
    { id = 'dsa', label = 'Défibriller', item = 'defibrillator', keep = true, seconds = 10, health = 40, down = true, jobs = TOUS },
    { id = 'adrenaline', label = 'Injecter de l\'adrénaline', item = 'adrenaline', seconds = 6, health = 60, down = true, jobs = INFIRMIER },
    { id = 'hopital', label = 'Admettre à l\'hôpital', hospital = true, seconds = 8, health = 100, jobs = TOUS },
}
Config.CareDistance = 3.0       -- entre le secouriste et le patient
Config.HospitalDistance = 15.0  -- autour d'un hôpital, pour admettre un patient

-- À l'accueil de l'hôpital, un joueur peut se faire soigner seul si aucun secouriste n'est en service.
Config.SelfCare = { price = 50, seconds = 10 }

-- Les véhicules, pour les pompiers en service ------------------------------------------------
Config.Vehicle = {
    eteindre = { label = 'Éteindre le feu', item = 'extincteur', seconds = 8, icon = 'hand' },
    desincarcerer = { label = 'Désincarcérer', item = 'desincarceration', seconds = 12, icon = 'wrench' },
    securiser = { label = 'Couper la batterie', seconds = 5, icon = 'car' },
    rebrancher = { label = 'Rebrancher la batterie', seconds = 5, icon = 'car' },
}
Config.VehicleJob = 'pompier'
Config.VehicleDistance = 7.0
Config.FireRadius = 6.0         -- mètres autour du véhicule où le feu est éteint

-- Les objets créés par ce script. Les autres sont ceux de l'inventaire ZEX.
Config.Items = {
    perfusion = { label = 'Perfusion', weight = 500, max = 5 },
    extincteur = { label = 'Extincteur', weight = 6000, max = 1, stack = 1 },
    desincarceration = { label = 'Outils de désincarcération', weight = 9000, max = 1, stack = 1 },
}

-- Les armoires : ce qu'un agent en service peut prendre, et combien il peut en avoir sur lui.
Config.Lockers = {
    ambulance = { { 'bandage', 10 }, { 'first_aid_kit', 2 }, { 'perfusion', 5, 1 }, { 'defibrillator', 1 }, { 'adrenaline', 3, 1 } },
    pompier = { { 'extincteur', 1 }, { 'desincarceration', 1 }, { 'bandage', 10 }, { 'first_aid_kit', 2 }, { 'defibrillator', 1 }, { 'flashlight', 1 } },
}

-- Ce que le staff place avec /secours.
Config.Points = {
    hopital = { label = 'Hôpital', text = 'Accueil de l\'hôpital', icon = 'heart' },
    ambulance = { label = 'Armoire du SAMU', text = 'Armoire du SAMU', icon = 'box' },
    pompier = { label = 'Armoire des pompiers', text = 'Armoire des pompiers', icon = 'box' },
}
Config.PointDistance = 2.0

function Config.Allowed(jobs, job)
    return job ~= nil and job.duty == true and jobs[job.name] ~= nil and (job.grade or 0) >= jobs[job.name]
end

Config = {}

-- Les garages se créent en jeu (/garage_creer), rien à écrire ici pour les positions.
Config.AdminGroups = { owner = true, superadmin = true, admin = true }

Config.AccessDistance = 3.0      -- distance pour ouvrir un garage à pied
Config.StoreDistance  = 12.0     -- distance pour ranger un véhicule
Config.RecallFee      = 500      -- rappel d'un véhicule perdu (gratuit s'il est à côté du garage)
Config.MaxSpawns      = 10       -- places de sortie par garage
Config.ServiceOut     = 2        -- véhicules de service sortis en même temps par agent

Config.PoliceJobs   = { police = true, gendarmerie = true, pm = true }
Config.PoundCost    = 3000
Config.PoundMaxCost = 100000
Config.PoundMaxHours = 168

-- Couleur des repères sur la carte (les garages de métier n'en ont pas).
Config.Blips = { public = 3, impound = 1 }

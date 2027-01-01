-- Réglages de l'éditeur Handling (partagés : le serveur valide, le client applique, l'interface affiche).
-- Chaque valeur est un pourcentage du handling d'origine : 100 = inchangé.
--   min / max = limites autorisées · lo / hi = zone conseillée · natives = champs handling.meta touchés
--   simple = affiché aussi en mode « Simple »

HandlingFields = {}

HandlingFields.Categories = {
    { id = 'engine', label = 'Moteur' },
    { id = 'brakes', label = 'Freinage' },
    { id = 'grip', label = 'Adhérence & direction' },
    { id = 'suspension', label = 'Suspension' },
    { id = 'body', label = 'Châssis & dégâts' },
}

HandlingFields.List = {
    { id = 'power', cat = 'engine', simple = true, label = 'Puissance moteur', help = 'Accélération.', min = 50, max = 300, lo = 85, hi = 130, natives = { 'fInitialDriveForce' } },
    { id = 'topSpeed', cat = 'engine', simple = true, label = 'Vitesse de pointe', help = 'Vitesse maximale.', min = 50, max = 200, lo = 90, hi = 120, natives = { 'fInitialDriveMaxFlatVel' } },
    { id = 'inertia', cat = 'engine', label = 'Montée en régime', help = 'Plus haut = le moteur prend ses tours plus vite.', min = 50, max = 200, lo = 90, hi = 130, natives = { 'fDriveInertia' } },
    { id = 'shiftUp', cat = 'engine', label = 'Passage de vitesse', help = 'Rapidité pour monter un rapport.', min = 50, max = 300, lo = 90, hi = 150, natives = { 'fClutchChangeRateScaleUpShift' } },
    { id = 'shiftDown', cat = 'engine', label = 'Rétrogradage', help = 'Rapidité pour descendre un rapport.', min = 50, max = 300, lo = 90, hi = 150, natives = { 'fClutchChangeRateScaleDownShift' } },

    { id = 'brake', cat = 'brakes', simple = true, label = 'Freinage', help = 'Force des freins.', min = 50, max = 300, lo = 90, hi = 140, natives = { 'fBrakeForce' } },
    { id = 'handbrake', cat = 'brakes', label = 'Frein à main', help = 'Force du frein à main.', min = 50, max = 300, lo = 80, hi = 130, natives = { 'fHandBrakeForce' } },

    { id = 'grip', cat = 'grip', simple = true, label = 'Adhérence', help = 'Tenue de route. Bas = glisse.', min = 50, max = 200, lo = 90, hi = 120, natives = { 'fTractionCurveMax', 'fTractionCurveMin' } },
    { id = 'steering', cat = 'grip', simple = true, label = 'Angle de braquage', help = 'Plus haut = tourne plus serré.', min = 50, max = 160, lo = 90, hi = 115, natives = { 'fSteeringLock' } },
    { id = 'tractionLoss', cat = 'grip', label = 'Perte hors route', help = 'Bas = meilleure tenue sur terre, herbe, sable.', min = 0, max = 200, lo = 80, hi = 110, natives = { 'fTractionLossMult' } },
    { id = 'lowSpeedLoss', cat = 'grip', label = 'Patinage au démarrage', help = 'Haut = les roues patinent plus.', min = 0, max = 200, lo = 80, hi = 110, natives = { 'fLowSpeedTractionLossMult' } },

    { id = 'suspension', cat = 'suspension', simple = true, label = 'Dureté suspension', help = 'Haut = plus ferme.', min = 50, max = 200, lo = 85, hi = 120, natives = { 'fSuspensionForce' } },
    { id = 'compression', cat = 'suspension', label = 'Amortissement compression', help = 'Résistance quand la suspension s\'écrase.', min = 50, max = 200, lo = 85, hi = 125, natives = { 'fSuspensionCompDamp' } },
    { id = 'rebound', cat = 'suspension', label = 'Amortissement détente', help = 'Résistance quand la suspension remonte.', min = 50, max = 200, lo = 85, hi = 125, natives = { 'fSuspensionReboundDamp' } },
    { id = 'antiroll', cat = 'suspension', label = 'Barre anti-roulis', help = 'Haut = penche moins en virage.', min = 0, max = 200, lo = 90, hi = 130, natives = { 'fAntiRollBarForce' } },

    { id = 'mass', cat = 'body', label = 'Poids', help = 'Pèse dans les chocs.', min = 50, max = 200, lo = 90, hi = 115, natives = { 'fMass' } },
    { id = 'collisionDmg', cat = 'body', label = 'Dégâts de collision', help = '0 = aucun dégât de choc.', min = 0, max = 200, lo = 70, hi = 120, natives = { 'fCollisionDamageMult' } },
    { id = 'deformDmg', cat = 'body', label = 'Déformation', help = '0 = la carrosserie ne se déforme pas.', min = 0, max = 200, lo = 70, hi = 120, natives = { 'fDeformationDamageMult' } },
    { id = 'engineDmg', cat = 'body', label = 'Dégâts moteur', help = '0 = moteur insensible aux chocs.', min = 0, max = 200, lo = 70, hi = 120, natives = { 'fEngineDamageMult' } },
}

-- Préréglages : les valeurs absentes restent à 100
HandlingFields.Presets = {
    { id = 'stock', label = 'Origine', values = {} },
    { id = 'comfort', label = 'Confort', values = { suspension = 90, compression = 110, rebound = 110, brake = 110 } },
    { id = 'sport', label = 'Sport', values = { power = 120, topSpeed = 110, brake = 120, grip = 110, shiftUp = 120, shiftDown = 120, antiroll = 115 } },
    { id = 'race', label = 'Course', values = { power = 140, topSpeed = 120, brake = 150, grip = 125, shiftUp = 150, shiftDown = 150, suspension = 115, antiroll = 130 } },
    { id = 'drift', label = 'Drift', values = { power = 130, grip = 70, steering = 130, lowSpeedLoss = 150, handbrake = 130 } },
    { id = 'offroad', label = 'Tout-terrain', values = { suspension = 90, compression = 90, rebound = 90, tractionLoss = 60, collisionDmg = 80 } },
    { id = 'police', label = 'Intervention', values = { power = 125, topSpeed = 115, brake = 135, grip = 115, collisionDmg = 70, engineDmg = 70 } },
}

-- Préréglage conseillé selon la catégorie GTA du véhicule
local BY_CLASS = {
    [0] = 'comfort', [1] = 'comfort', [2] = 'comfort', [3] = 'sport', [4] = 'sport', [5] = 'sport', [6] = 'sport',
    [7] = 'sport', [9] = 'offroad', [11] = 'comfort', [12] = 'comfort', [18] = 'police',
}

function HandlingFields.PresetForClass(class)
    return BY_CLASS[class]
end

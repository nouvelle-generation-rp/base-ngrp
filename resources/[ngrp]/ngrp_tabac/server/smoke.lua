-- Ce qui s'utilise depuis l'inventaire : fumer, vapoter, rouler, ouvrir une cartouche et boire.
local C = Config.Smoke
local smoking = {}   -- joueur → la cigarette en cours

local function refuse(src, why) ZEX.Notify(src, why, 'error') end

local function light(src)
    local mine = {}
    smoking[src] = mine
    TriggerClientEvent('ngrp_tabac:smoke', src, C.seconds)
    SetTimeout(C.seconds * 1000, function() if smoking[src] == mine then smoking[src] = nil end end)
end

-- true : le joueur peut commencer. Utiliser l'objet pendant qu'il fume éteint sa cigarette.
local function ready(src)
    if smoking[src] then
        smoking[src] = nil
        TriggerClientEvent('ngrp_tabac:smoke', src)
        return false
    end
    if Tabac.Free(src) then return true end
    refuse(src, 'Impossible pour le moment.')
    return false
end

for name, d in pairs(C.items) do
    ZEX.RegisterUsableItem(name, function(src, item)
        if not ready(src) then return end
        local p, lighter = ZEX.GetPlayer(src), false
        for _, l in ipairs(C.lighters) do if p.getItemCount(l) > 0 then lighter = true end end
        if not lighter then return refuse(src, 'Il vous faut un briquet.') end
        local o = p.getItem(item.slot)
        if not o or o.name ~= name then return end
        local left, why = Tabac.Spend(p, o, d.uses)
        if not left then return refuse(src, why) end
        light(src)
    end)
end

-- La cigarette électronique se garde ; c'est le liquide qui se vide.
ZEX.RegisterUsableItem(C.vape.item, function(src)
    if not ready(src) then return end
    local p = ZEX.GetPlayer(src)
    local best
    for _, o in ipairs(p.getInventory() or {}) do
        if C.vape.liquids[o.name] and (not best or o.data and o.data.uses) then best = o end   -- le flacon entamé d'abord
    end
    if not best then return refuse(src, 'Il vous faut un e-liquide.') end
    local left, why = Tabac.Spend(p, best, C.vape.liquids[best.name])
    if not left then return refuse(src, why) end
    light(src)
end)

-- Une fleur et une feuille font un joint de CBD.
ZEX.RegisterUsableItem(C.roll.item, function(src)
    local W = C.roll
    if not Tabac.Free(src) then return refuse(src, 'Impossible pour le moment.') end
    if ZEX.GetPlayer(src).getItemCount(W.paper) == 0 then return refuse(src, 'Il vous faut des feuilles à rouler.') end
    local r = Tabac.Work(src, { label = 'Roulage', seconds = W.seconds, finish = function()
        local p, leaf = ZEX.GetPlayer(src), nil
        for _, o in ipairs(p.getInventory() or {}) do
            if o.name == W.paper and (not leaf or o.data and o.data.uses) then leaf = o end
        end
        if not leaf then return nil, 'Il vous faut des feuilles à rouler.' end
        if not p.canCarryItem(W.gives, 1) then return nil, 'Vous n\'avez pas la place.' end
        if not p.removeItem(W.item, 1) then return nil, 'Vous n\'avez plus de fleur.' end
        local left, why = Tabac.Spend(p, leaf, W.leaves)
        if not left or not p.addItem(W.gives, 1) then
            p.addItem(W.item, 1)
            return nil, why or 'Vous n\'avez pas la place.'
        end
        return 'Joint de CBD roulé.'
    end })
    if not r.ok then refuse(src, r.err) end
end)

for carton, pack in pairs(C.cartons) do
    ZEX.RegisterUsableItem(carton, function(src, item)
        if not Tabac.Free(src) then return refuse(src, 'Impossible pour le moment.') end
        local p = ZEX.GetPlayer(src)
        if not p.canCarryItem(pack, C.packs) then return refuse(src, 'Vous n\'avez pas la place pour l\'ouvrir.') end
        if not p.removeItem(carton, 1, item.slot) then return end
        if not p.addItem(pack, C.packs) then
            p.addItem(carton, 1)
            return refuse(src, 'Vous n\'avez pas la place pour l\'ouvrir.')
        end
        ZEX.Notify(src, ('Cartouche ouverte : %d paquets.'):format(C.packs), 'success')
    end)
end

-- Boire : le geste du jeu d'abord ; l'objet part à la fin, et seulement s'il est encore là.
local drinking = {}
for name, d in pairs(Config.Drinks) do
    ZEX.RegisterUsableItem(name, function(src, item)
        if drinking[src] then return refuse(src, 'Finissez d\'abord votre verre.') end
        if not Tabac.Free(src) then return refuse(src, 'Impossible pour le moment.') end
        drinking[src] = true
        local why
        if ZexM.AddPlayerHealth then
            pcall(ZexM.AddPlayerHealth, src, 0, { gesture = 'drink', seconds = d.seconds, model = d.model, always = true }, function(state)
                why = state == 'armed' and 'Rangez d\'abord votre arme.' or (state == 'stopped' or state == 'dead' or state == 'gone') and 'Interrompu.' or nil
            end)
        end
        local stop = GetGameTimer() + d.seconds * 1000
        repeat
            Wait(250)
            if not Tabac.Free(src) then why = 'Interrompu.' end
        until why or GetGameTimer() >= stop
        drinking[src] = nil
        local p = ZEX.GetPlayer(src)
        if not p then return end
        if why or not p.removeItem(name, 1, item.slot) then return refuse(src, why or 'Interrompu.') end
        ZEX.AddStatus(src, 'thirst', d.thirst)
    end)
end

AddEventHandler('playerDropped', function()
    local src = source
    smoking[src], drinking[src] = nil, nil
end)

-- La vente : aux joueurs (commande acceptée puis payée) et au client du comptoir (PNJ). Le stock et le fournisseur.
local A = Resto.Actions

-- Les plats que l'employé a sur lui, préparés dans ce restaurant, réunis par recette.
-- L'origine est écrite par le serveur : un burger de magasin ne se revend pas ici.
function Resto.Dishes(p, job)
    local list, by = {}, {}
    for _, o in ipairs(p.getInventory() or {}) do
        local d = o.data
        if d and d.resto == job and Config.Items[o.name] and math.tointeger(d.recipe) then
            local key = ('%s:%d:%d'):format(o.name, d.recipe, math.tointeger(d.count) or 1)
            local e = by[key]
            if not e then
                local r = Resto.Recipe(job, d.recipe)
                local mode = d.mode == 'drink' and 'drink' or 'food'
                e = { key = key, name = o.name, mode = mode, label = r and r.label or o.label, count = 0, price = r and r.price or nil,
                    npc = Resto.Cost(mode, math.tointeger(d.count) or 1) * Config.Customer.margin, slots = {} }
                by[key], list[#list + 1] = e, e
            end
            e.count = e.count + o.count
            e.slots[#e.slots + 1] = { slot = o.slot, count = o.count, data = d }
        end
    end
    table.sort(list, function(a, b) if a.mode ~= b.mode then return a.mode == 'food' end return a.label < b.label end)
    return list, by
end

function Resto.DishesUi(p, job)
    local l = {}
    for _, e in ipairs((Resto.Dishes(p, job))) do l[#l + 1] = { key = e.key, mode = e.mode, label = e.label, count = e.count, price = e.price, npc = e.npc } end
    return l
end

-- Prend n plats. Renvoie les morceaux pris { name, count, data }, ou nil : rien n'a changé.
local function take(p, dish, n)
    if not dish or dish.count < n then return nil end
    local taken = {}
    for _, s in ipairs(dish.slots) do
        local c = math.min(n, s.count)
        if c > 0 then
            if not p.removeItem(dish.name, c, s.slot) then
                for _, t in ipairs(taken) do p.addItem(t.name, t.count, t.data) end
                return nil
            end
            taken[#taken + 1], n = { name = dish.name, count = c, data = s.data }, n - c
        end
    end
    return taken
end

-- Vendre à un joueur ------------------------------------------------------------------------------
local ordering = {}   -- employé → une commande attend sa réponse

-- La commande demandée : { { dish, n } }, le total et son texte ; ou nil et la raison.
local function basket(p, job, lines)
    local _, by = Resto.Dishes(p, job)
    local l, total, words, pieces = {}, 0, {}, 0
    for key, n in pairs(type(lines) == 'table' and lines or {}) do
        n = Resto.Whole(n, 1, 20)
        local dish = type(key) == 'string' and by[key]
        if not dish or not n or dish.count < n then return nil, 'Vous n\'avez plus tous ces plats sur vous.' end
        if not dish.price then return nil, dish.label .. ' n\'est plus sur la carte.' end
        l[#l + 1], total, pieces = { dish = dish, n = n }, total + dish.price * n, pieces + n
        words[#words + 1] = ('%d x %s'):format(n, dish.label)
    end
    if #l == 0 then return nil, 'Choisissez au moins un plat.' end
    if pieces > 20 then return nil, '20 plats au plus par commande.' end
    table.sort(words)
    return l, total, table.concat(words, ', ')
end

local function deliver(src, client, job, lines, agreed)
    local p, _, now = Resto.Agent(src)
    local c = ZEX.GetPlayer(client)
    if not p or now.name ~= job then return false, 'Vous n\'êtes plus en service.' end
    if not c or not Resto.Near(src, client, Config.SellDistance) then return false, 'Le client est parti.' end
    local l, total, words = basket(p, job, lines)
    if not l then return false, total end
    if total ~= agreed then return false, 'Un prix a changé : refaites la commande.' end
    for _, x in ipairs(l) do if not c.canCarryItem(x.dish.name, x.n) then return false, 'Le client n\'a pas la place.' end end
    local ok, why = c.paySociety(job, 'bank', total, 'commande restaurant')
    if not ok then return false, why == 'money' and 'Le client n\'a pas assez d\'argent en banque.' or 'Le paiement a été refusé.' end
    -- Ce qui n'a pas pu être donné est remboursé.
    local back = 0
    for _, x in ipairs(l) do
        local taken = take(p, x.dish, x.n)
        if not taken then back = back + x.n * x.dish.price end
        for _, t in ipairs(taken or {}) do
            if not c.addItem(t.name, t.count, t.data) then
                back = back + t.count * x.dish.price
                p.addItem(t.name, t.count, t.data)
            end
        end
    end
    if back > 0 then
        c.receiveFromSociety(job, 'bank', back, 'commande remboursée')
        total = total - back
        if total == 0 then return false, 'La commande n\'a pas pu être donnée : client remboursé.' end
        words = words .. ' (incomplet)'
    end
    Resto.Log(job, Resto.Name(src), 'commande', ('%s, pour %s'):format(words, Resto.Name(client)), total)
    return true, total, Resto.Share(src, job, total, Config.Commission)
end

function A.order(src, data)
    local p, company, job = Resto.Agent(src)
    if not p then return Resto.Fail(company) end
    local client = math.tointeger(tonumber(data.client) or 0) or 0
    if not Resto.Near(src, client, Config.SellDistance) then return Resto.Fail('Ce client est trop loin.') end
    if ordering[src] then return Resto.Fail('Une commande attend déjà sa réponse.') end
    local l, total, words = basket(p, job.name, data.lines)
    if not l then return Resto.Fail(total) end
    local lines = data.lines
    ordering[src] = true
    CreateThread(function()
        local yes = Resto.Ask(client, { title = company.label, text = words, amount = total, from = Resto.Name(src), yes = 'Payer', no = 'Refuser' })
        ordering[src] = nil
        if yes == nil then return ZEX.Notify(src, 'Ce client répond déjà à une autre demande.', 'error') end
        if not yes then return ZEX.Notify(src, 'Commande refusée.', 'error') end
        local ok, a, share = deliver(src, client, job.name, lines, total)
        if not ok then
            ZEX.Notify(client, 'La commande est annulée.', 'error')
            return ZEX.Notify(src, a, 'error')
        end
        ZEX.Notify(client, ('Bon appétit ! %s payés.'):format(Resto.Money(a)), 'success')
        ZEX.Notify(src, ('Commande payée. Votre part : %s.'):format(Resto.Money(share)), 'success')
    end)
    return Resto.Done('Commande envoyée au client.')
end

-- Le client du comptoir -----------------------------------------------------------------------------
-- Une vente à la fois par restaurant. Le personnage n'est qu'une image : sans lui, la vente marche quand même.
local sales, nextAt, told = {}, {}, false

local function heading(a, b) return math.deg(math.atan(b.y - a.y, b.x - a.x)) - 90.0 end
local function vec(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + Config.Customer.height) end

local function tell(why)
    if told then return end
    told = true
    print(('^3[ngrp_resto] le client du comptoir ne se voit pas : %s. Il faut 6m_pnj_script 1 et 6m_pnj_ronde 1 dans config.cfg.^7'):format(tostring(why)))
end

-- Fait marcher le personnage et renvoie la durée du trajet, en secondes.
local function walk(ped, path, look)
    local length = 0
    for i = 2, #path do length = length + #(path[i] - path[i - 1]) end
    if ped then
        local rest = { table.unpack(path, 2) }
        local called, ok, why = pcall(ZexM.StartPedRoute, ped, rest, { mode = 'once', speed = Config.Customer.speed, heading = look })
        if not called or not ok then tell(not called and ok or why) end
    end
    return math.min(60, length / Config.Customer.speed + 1)
end

local function appear(path)
    if not ZexM.CreateNetworkPed or not ZexM.StartPedRoute then return tell('fonction absente') end
    local models = Config.Customer.models
    local at = path[1]
    local called, ped, why = pcall(ZexM.CreateNetworkPed, models[math.random(#models)], at.x, at.y, at.z, heading(at, path[2]) % 360, math.random(1, 100000))
    if called and ped and ped ~= 0 then return ped end
    tell(not called and ped or why)
end

local function leave(job, s)
    if sales[job] ~= s then return end
    sales[job], nextAt[job] = nil, os.time() + Config.Customer.every
    if ZEX.GetPlayer(s.src) then TriggerClientEvent('ngrp_resto:customerLeft', s.src) end
    if not s.ped then return end
    local back = {}
    for i = #s.path, 1, -1 do back[#back + 1] = s.path[i] end
    SetTimeout(math.floor(walk(s.ped, back) * 1000) + 1500, function() pcall(DeletePed, s.ped) end)
end

local function customerUi(p, company, job) return { type = 'customer', company = company.label, dishes = Resto.DishesUi(p, job), share = Config.Customer.share } end

function A.sell(src, data)
    local p, company, job = Resto.Agent(src)
    if not p then return Resto.Fail(company) end
    local till = Resto.Point(src, data.point, 'caisse', job.name)
    if not till then return Resto.Fail('Approchez-vous de votre caisse.') end
    local s = sales[job.name]
    if s then
        if s.src ~= src then return Resto.Fail('Un collègue sert déjà un client.') end
        if not s.ready then return Resto.Fail('Votre client arrive.') end
        return Resto.Done(nil, customerUi(p, company, job.name))
    end
    local left = (nextAt[job.name] or 0) - os.time()
    if left > 0 then return Resto.Fail(('Prochain client dans %d s.'):format(left)) end
    if #Resto.Dishes(p, job.name) == 0 then return Resto.Fail('Préparez d\'abord un plat ou une boisson.') end
    local from, to = Resto.PointsOf(job.name, 'entree')[1], Resto.PointsOf(job.name, 'comptoir')[1]
    if not from or not to then return Resto.Fail('Le staff doit placer l\'entrée et la place du client.') end

    local path = { vec(from) }
    for _, x in ipairs(Resto.PointsOf(job.name, 'passage')) do if #path < 30 then path[#path + 1] = vec(x) end end
    path[#path + 1] = vec(to)
    s = { src = src, path = path }
    sales[job.name] = s
    s.ped = appear(path)
    local seconds = walk(s.ped, path, heading(to, till) % 360)
    SetTimeout(math.floor(seconds * 1000), function()
        if sales[job.name] ~= s then return end
        local now, _, his = Resto.Agent(src)
        if not now or his.name ~= job.name or Resto.Distance(src, till) > Config.PointDistance + 6.0 then return leave(job.name, s) end
        s.ready = true
        TriggerClientEvent('ngrp_resto:customer', src, customerUi(now, company, job.name))
        SetTimeout(Config.Customer.patience * 1000, function()
            if sales[job.name] == s and ZEX.GetPlayer(src) then ZEX.Notify(src, 'Le client en a eu assez : il est parti.', 'error') end
            leave(job.name, s)
        end)
    end)
    return Resto.Done('Un client arrive.')
end

function A.serve(src, data)
    local p, company, job = Resto.Agent(src)
    if not p then return Resto.Fail(company) end
    local s = sales[job.name]
    if not s or s.src ~= src or not s.ready then return Resto.Fail('Aucun client n\'attend.') end
    if data.no == true then
        leave(job.name, s)
        return Resto.Done('Le client repart.')
    end
    if #Resto.PointsOf(job.name, 'caisse') == 0 or Resto.Distance(src, s.path[#s.path]) > Config.PointDistance + 6.0 then return Resto.Fail('Retournez à votre caisse.') end
    local _, by = Resto.Dishes(p, job.name)
    local chosen = {}
    for _, mode in ipairs({ 'food', 'drink' }) do
        local key = data[mode]
        if key ~= nil then
            local d = type(key) == 'string' and by[key]
            if not d or d.mode ~= mode then return Resto.Fail('Vous n\'avez plus ce plat.') end
            chosen[#chosen + 1] = d
        end
    end
    if #chosen == 0 then return Resto.Fail('Choisissez un plat ou une boisson.') end
    local total, words = 0, {}
    for _, d in ipairs(chosen) do
        if take(p, d, 1) then total, words[#words + 1] = total + d.npc, d.label end
    end
    if total == 0 then return Resto.Fail('Vous n\'avez plus ce plat.') end
    if not ZEX.AddSocietyMoney(job.name, total, 'vente au comptoir') then print(('^1[ngrp_resto] caisse de %s : %d non versés^7'):format(job.name, total)) end
    local share = Resto.Share(src, job.name, total, Config.Customer.share)
    Resto.Log(job.name, Resto.Name(src), 'comptoir', table.concat(words, ', '), total)
    leave(job.name, s)
    return Resto.Done(('Vendu %s. Votre part : %s.'):format(Resto.Money(total), Resto.Money(share)))
end

AddEventHandler('playerDropped', function()
    local src = source
    ordering[src] = nil
    for job, s in pairs(sales) do if s.src == src then leave(job, s) break end end
end)

-- Le stock et le fournisseur --------------------------------------------------------------------------

function A.storage(src, data)
    local p, company, job = Resto.Agent(src)
    if not p then return Resto.Fail(company) end
    local point = Resto.Point(src, data.point, 'stock', job.name)
    if not point then return Resto.Fail('Approchez-vous de votre stock.') end
    if not p.openStash('resto_' .. job.name, vector3(point.x, point.y, point.z)) then return Resto.Fail('Le stock ne s\'ouvre pas.') end
    return Resto.Done()
end

local function supplier(src, data)
    local p, company, job = Resto.Agent(src, 'supply')
    if not p then return nil, company end
    local point = Resto.Point(src, data.point, 'fournisseur', job.name)
    if not point then return nil, 'Approchez-vous de votre fournisseur.' end
    return p, company, job, point
end

local function supplyUi(p, company, job, point)
    local d = { type = 'supply', point = point.id, company = company.label, balance = ZEX.GetSocietyMoney(job.name) or 0, items = {} }
    for _, mode in ipairs({ 'food', 'drink' }) do
        local name = Resto.Catalog(job.name, mode).ingredient
        d.items[#d.items + 1] = { mode = mode, label = Config.Items[name].label, price = Config.Supply[mode], count = p.getItemCount(name) }
    end
    return d
end

function A.supply(src, data)
    local p, company, job, point = supplier(src, data)
    if not p then return Resto.Fail(company) end
    return Resto.Done(nil, supplyUi(p, company, job, point))
end

function A.buy(src, data)
    local p, company, job, point = supplier(src, data)
    if not p then return Resto.Fail(company) end
    local n = Resto.Whole(data.count, 1, Config.Supply.max)
    if not n or data.mode ~= 'food' and data.mode ~= 'drink' then return Resto.Fail(('Entre 1 et %d.'):format(Config.Supply.max)) end
    local name, total = Resto.Catalog(job.name, data.mode).ingredient, Config.Supply[data.mode] * n
    if not p.canCarryItem(name, n) then return Resto.Fail('Vous n\'avez pas la place pour les porter.') end
    local ok, why = ZEX.RemoveSocietyMoney(job.name, total, 'ingrédients')
    if not ok then return Resto.Fail(why == 'money' and 'La caisse ne suffit pas : le patron peut y déposer.' or 'Le paiement a été refusé.') end
    if not p.addItem(name, n) then
        ZEX.AddSocietyMoney(job.name, total, 'ingrédients annulés')
        return Resto.Fail('L\'achat n\'a pas abouti : caisse remboursée.')
    end
    Resto.Log(job.name, Resto.Name(src), 'achat', ('%d x %s'):format(n, Config.Items[name].label), -total)
    return Resto.Done(('%d ingrédients : %s.'):format(n, Resto.Money(total)), supplyUi(p, company, job, point))
end

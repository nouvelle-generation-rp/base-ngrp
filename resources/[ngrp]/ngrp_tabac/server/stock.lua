-- Le stock : commandes au grossiste, réserve, mise en rayon et prix.
local A = Tabac.Actions
local stock = {}    -- objet → { shelf, reserve, price }
local orders = {}   -- numéro → { id, actor, items = { objet = lots }, total, at, carrier, name, vehicle, limit }
local carried = {}  -- joueur → numéro de la commande dans son véhicule

local function save(item)
    local s = stock[item]
    MySQL.update([[INSERT INTO ngrp_tabac_stock (item, shelf, reserve, price) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE shelf = VALUES(shelf), reserve = VALUES(reserve), price = VALUES(price)]], { item, s.shelf, s.reserve, s.price })
end

function Tabac.Price(item)
    local p = Tabac.Products[item]
    return math.max(p.min, math.min(p.max, stock[item].price))
end
function Tabac.Shelf(item) return stock[item].shelf end
function Tabac.Sold(item, n)
    stock[item].shelf = math.max(0, stock[item].shelf - n)
    save(item)
end

local function words(items)
    local l = {}
    for _, p in ipairs(Tabac.List) do
        if items[p.item] then l[#l + 1] = ('%d x %s'):format(items[p.item] * p.lot, Tabac.Label(p.item)) end
    end
    return table.concat(l, ', ')
end

function Tabac.StockUi()
    local l = {}
    for _, p in ipairs(Tabac.List) do
        local s = stock[p.item]
        l[#l + 1] = { item = p.item, cat = p.cat, label = Tabac.Label(p.item), shelf = s.shelf, reserve = s.reserve, price = Tabac.Price(p.item), min = p.min, max = p.max, lot = p.lot, cost = p.cost }
    end
    return l
end

function Tabac.OrdersUi(free)
    local l, now = {}, os.time()
    for _, o in pairs(orders) do
        if not free or not o.carrier then
            l[#l + 1] = { id = o.id, text = words(o.items), total = o.total, minutes = math.max(0, math.ceil((o.at - now) / 60)), carrier = o.name }
        end
    end
    table.sort(l, function(a, b) return a.id < b.id end)
    return l
end

-- Un lot de chaque produit en réserve, pour essayer (staff).
function Tabac.Fill()
    for _, p in ipairs(Tabac.List) do
        stock[p.item].reserve = stock[p.item].reserve + p.lot
        save(p.item)
    end
end

-- Les commandes ------------------------------------------------------------------------------------

local function deliver(o)
    if orders[o.id] ~= o then return false end
    orders[o.id] = nil
    if o.carrier then carried[o.carrier] = nil end
    for item, lots in pairs(o.items) do
        if stock[item] then
            stock[item].reserve = stock[item].reserve + lots * Tabac.Products[item].lot
            save(item)
        end
    end
    MySQL.update('DELETE FROM ngrp_tabac_orders WHERE id = ?', { o.id })
    return true
end

-- L'employé ne livrera pas : la commande repart en livraison normale.
local function release(src)
    local o = orders[carried[src]]
    carried[src] = nil
    if o then o.carrier, o.name, o.vehicle, o.limit = nil, nil, nil, nil end
    return o
end

Tabac.Ticks[#Tabac.Ticks + 1] = function()
    local now = os.time()
    for _, o in pairs(orders) do
        if o.carrier and now > o.limit then
            local src = o.carrier
            release(src)
            ZEX.Notify(src, 'Trop long : la commande repart en livraison normale.', 'error')
        end
    end
    local ready = {}
    for _, o in pairs(orders) do if not o.carrier and now >= o.at then ready[#ready + 1] = o end end
    for _, o in ipairs(ready) do
        if deliver(o) then Tabac.TellStaff(('Commande n° %d arrivée en réserve.'):format(o.id), 'success') end
    end
end

function A.order(src, data)
    local p, job = Tabac.Agent(src, 'manage')
    if not p then return Tabac.Fail(job) end
    local items, total, kinds = {}, 0, 0
    for item, n in pairs(type(data.lines) == 'table' and data.lines or {}) do
        local product = type(item) == 'string' and Tabac.Products[item]
        n = Tabac.Whole(n, 1, Config.Orders.lots)
        if not product or not n then return Tabac.Fail(('Entre 1 et %d lots par produit.'):format(Config.Orders.lots)) end
        items[item], total, kinds = n, total + n * product.cost, kinds + 1
    end
    if kinds == 0 then return Tabac.Fail('Choisissez au moins un produit.') end
    local count = 0
    for _ in pairs(orders) do count = count + 1 end
    if count >= Config.Orders.pending then return Tabac.Fail(('%d commandes attendent déjà.'):format(count)) end
    local ok, why = ZEX.RemoveSocietyMoney(Config.Job, total, 'commande au grossiste')
    if not ok then return Tabac.Fail(why == 'money' and 'La caisse ne suffit pas : le patron peut y déposer.' or 'Le paiement a été refusé.') end
    local o = { actor = Tabac.Name(src), items = items, total = total, at = os.time() + Config.Orders.minutes * 60 }
    o.id = MySQL.insert.await('INSERT INTO ngrp_tabac_orders (actor, items, total, ready_at) VALUES (?, ?, ?, ?)', { o.actor, json.encode(items), total, o.at })
    if not o.id then
        ZEX.AddSocietyMoney(Config.Job, total, 'commande annulée')
        return Tabac.Fail('La base ne répond pas : caisse remboursée.')
    end
    orders[o.id] = o
    Tabac.Log(o.actor, 'commande', ('Commande n° %d : %s'):format(o.id, words(items)), -total)
    return Tabac.Done(('Commande n° %d : livrée dans %d min.'):format(o.id, Config.Orders.minutes), Tabac.CompanyUi(src, 'commandes'))
end

function A.price(src, data)
    local p, job = Tabac.Agent(src, 'manage')
    if not p then return Tabac.Fail(job) end
    local product = type(data.item) == 'string' and Tabac.Products[data.item]
    if not product then return Tabac.Fail('Produit inconnu.') end
    local price = Tabac.Whole(data.price, product.min, product.max)
    if not price then return Tabac.Fail(('Entre %s et %s.'):format(Tabac.Money(product.min), Tabac.Money(product.max))) end
    stock[data.item].price = price
    save(data.item)
    Tabac.Log(Tabac.Name(src), 'prix', ('%s à %s'):format(Tabac.Label(data.item), Tabac.Money(price)))
    return Tabac.Done(('%s : %s.'):format(Tabac.Label(data.item), Tabac.Money(price)), Tabac.CompanyUi(src, 'prix'))
end

-- Aller chercher une commande -----------------------------------------------------------------------

-- Le véhicule le plus proche. Renvoie son numéro ; nil : aucun ; false : ce ZexM ne les donne pas, on s'en passe.
local function vehicle(src)
    if not ZexM.GetNetworkVehicles then return false end
    local best, metres = nil, Config.Delivery.vehicle
    for _, v in pairs(ZexM.GetNetworkVehicles()) do
        local d = Tabac.Distance(src, v)
        if d <= metres and ZEX.SameInstanceAsVehicle(src, v.id) then best, metres = v.id, d end
    end
    return best
end

local function sameVehicle(src, id)
    if id == false then return true end
    local v = ZexM.GetNetworkVehicle and ZexM.GetNetworkVehicle(id)
    return v ~= nil and Tabac.Distance(src, v) <= Config.Delivery.vehicle
end

local function wholesaler(src, data)
    local p, job = Tabac.Agent(src)
    if not p then return nil, job end
    local point = Tabac.Point(src, data.point, { grossiste = true })
    if not point then return nil, 'Approchez-vous du grossiste.' end
    return p, point
end

function A.pickup(src, data)
    local p, point = wholesaler(src, data)
    if not p then return Tabac.Fail(point) end
    return Tabac.Done(nil, { type = 'pickup', point = point.id, orders = Tabac.OrdersUi(true), carrying = carried[src], discount = Config.Delivery.discount })
end

function A.load(src, data)
    local p, point = wholesaler(src, data)
    if not p then return Tabac.Fail(point) end
    if carried[src] then return Tabac.Fail('Livrez d\'abord la commande déjà chargée.') end
    local o = orders[math.tointeger(tonumber(data.id) or 0) or 0]
    if not o or o.carrier then return Tabac.Fail('Cette commande n\'est plus là.') end
    if vehicle(src) == nil then return Tabac.Fail('Garez un véhicule près du grossiste.') end
    return Tabac.Work(src, { label = 'Chargement de la commande', seconds = Config.Delivery.seconds, finish = function()
        if not Tabac.Agent(src) then return nil, 'Travail interrompu.' end
        if orders[o.id] ~= o or o.carrier then return nil, 'Cette commande n\'est plus là.' end
        local id = vehicle(src)
        if id == nil then return nil, 'Votre véhicule est trop loin.' end
        o.carrier, o.name, o.vehicle, o.limit = src, Tabac.Name(src), id, os.time() + Config.Delivery.minutes * 60
        carried[src] = o.id
        return ('Chargée. Rapportez-la en réserve sous %d min.'):format(Config.Delivery.minutes)
    end })
end

-- La réserve ------------------------------------------------------------------------------------------

local function room(src, data, what)
    local p, job = Tabac.Agent(src, what)
    if not p then return nil, job end
    local point = Tabac.Point(src, data.point, { reserve = true })
    if not point then return nil, 'Approchez-vous de la réserve.' end
    return p, job, point
end

local function reserveUi(src, p, job, point)
    local d = { type = 'reserve', point = point.id, manage = (job.grade or 0) >= Config.Grades.manage, max = Config.Stock.move, carrying = carried[src], products = {} }
    for _, x in ipairs(Tabac.List) do
        d.products[#d.products + 1] = { item = x.item, label = Tabac.Label(x.item), reserve = stock[x.item].reserve, shelf = stock[x.item].shelf, mine = Tabac.Fresh(p, x.item) }
    end
    return d
end

function A.reserve(src, data)
    local p, job, point = room(src, data)
    if not p then return Tabac.Fail(job) end
    return Tabac.Done(nil, reserveUi(src, p, job, point))
end

function A.unload(src, data)
    local p, job = room(src, data)
    if not p then return Tabac.Fail(job) end
    local o = orders[carried[src]]
    if not o then return Tabac.Fail('Vous n\'avez aucune commande chargée.') end
    if not sameVehicle(src, o.vehicle) then return Tabac.Fail('Approchez le véhicule qui contient la commande.') end
    return Tabac.Work(src, { label = 'Déchargement de la commande', seconds = Config.Delivery.seconds, finish = function()
        local agent = Tabac.Agent(src)
        if not agent or o.carrier ~= src then return nil, 'Travail interrompu.' end
        if not sameVehicle(src, o.vehicle) then return nil, 'Le véhicule de la commande est parti.' end
        if not deliver(o) then return nil, 'Cette commande n\'est plus là.' end
        local back = math.floor(o.total * Config.Delivery.discount / 100)
        if back > 0 then ZEX.AddSocietyMoney(Config.Job, back, 'commande retirée sur place') end
        local b = Config.Delivery.bonus
        local bonus = math.max(b.min, math.min(b.max, math.floor(o.total * b.percent / 100)))
        agent.addAccountMoney('money', bonus, 'Prime de livraison')
        Tabac.Log(Tabac.Name(src), 'livraison', ('Commande n° %d livrée'):format(o.id), back)
        return ('Commande en réserve. Votre prime : %s.'):format(Tabac.Money(bonus))
    end })
end

function A.deposit(src, data)
    local p, job, point = room(src, data)
    if not p then return Tabac.Fail(job) end
    local n = Tabac.Whole(data.count, 1, Config.Stock.move)
    if type(data.item) ~= 'string' or not Tabac.Products[data.item] or not n then return Tabac.Fail(('Entre 1 et %d.'):format(Config.Stock.move)) end
    if not Tabac.TakeFresh(p, data.item, n) then return Tabac.Fail('Vous n\'en avez pas autant de neufs sur vous.') end
    stock[data.item].reserve = stock[data.item].reserve + n
    save(data.item)
    Tabac.Log(Tabac.Name(src), 'depot', ('Dépôt : %d x %s'):format(n, Tabac.Label(data.item)))
    return Tabac.Done(('%d x %s en réserve.'):format(n, Tabac.Label(data.item)), reserveUi(src, p, job, point))
end

function A.withdraw(src, data)
    local p, job, point = room(src, data, 'manage')
    if not p then return Tabac.Fail(job) end
    local n = Tabac.Whole(data.count, 1, Config.Stock.move)
    if type(data.item) ~= 'string' or not Tabac.Products[data.item] or not n then return Tabac.Fail(('Entre 1 et %d.'):format(Config.Stock.move)) end
    if stock[data.item].reserve < n then return Tabac.Fail('La réserve n\'en a pas autant.') end
    if not p.canCarryItem(data.item, n) or not p.addItem(data.item, n) then return Tabac.Fail('Vous n\'avez pas la place pour les porter.') end
    stock[data.item].reserve = stock[data.item].reserve - n
    save(data.item)
    Tabac.Log(Tabac.Name(src), 'sortie', ('Sortie de réserve : %d x %s'):format(n, Tabac.Label(data.item)))
    return Tabac.Done(('%d x %s sur vous.'):format(n, Tabac.Label(data.item)), reserveUi(src, p, job, point))
end

-- Le rayon : tout ce qui manque, en une fois ------------------------------------------------------------

local function missing()
    local l = {}
    for _, p in ipairs(Tabac.List) do
        local s = stock[p.item]
        local n = math.min(s.reserve, Config.Stock.shelf - s.shelf)
        if n > 0 then l[#l + 1] = { item = p.item, n = n } end
    end
    return l
end

function A.restock(src, data)
    local p, job = Tabac.Agent(src)
    if not p then return Tabac.Fail(job) end
    if not Tabac.Point(src, data.point, { rayon = true }) then return Tabac.Fail('Approchez-vous du rayon.') end
    local count = #missing()
    if count == 0 then return Tabac.Fail('Le rayon est plein, ou la réserve est vide.') end
    local C = Config.Stock
    return Tabac.Work(src, { label = 'Mise en rayon', seconds = math.min(C.most, C.seconds + C.each * count), finish = function()
        if not Tabac.Agent(src) then return nil, 'Travail interrompu.' end
        local units = 0
        for _, m in ipairs(missing()) do
            local s = stock[m.item]
            s.shelf, s.reserve, units = s.shelf + m.n, s.reserve - m.n, units + m.n
            save(m.item)
        end
        if units == 0 then return nil, 'Il n\'y a plus rien à mettre en rayon.' end
        return ('%d produits mis en rayon.'):format(units)
    end })
end

AddEventHandler('playerDropped', function() release(source) end)

Tabac.Loads[#Tabac.Loads + 1] = function()
    for _, p in ipairs(Tabac.List) do stock[p.item] = { shelf = 0, reserve = 0, price = p.price } end
    for _, row in ipairs(MySQL.query.await('SELECT item, shelf, reserve, price FROM ngrp_tabac_stock') or {}) do
        if stock[row.item] then stock[row.item] = { shelf = math.max(0, row.shelf), reserve = math.max(0, row.reserve), price = row.price } end
    end
    for _, row in ipairs(MySQL.query.await('SELECT id, actor, items, total, ready_at FROM ngrp_tabac_orders') or {}) do
        local ok, items = pcall(json.decode, row.items)
        if ok and type(items) == 'table' then orders[row.id] = { id = row.id, actor = row.actor, items = items, total = row.total, at = tonumber(row.ready_at) or 0 } end
    end
end

-- La cuisine : les recettes du patron, la préparation, et manger ce qui a été préparé.
local A = Resto.Actions
local MODES = { food = true, drink = true }

-- La cuisine d'un restaurant pour un genre : 'food' ou 'drink'.
function Resto.Catalog(job, mode)
    return mode == 'drink' and Config.Drink or Config.Types[Config.Companies[job].type]
end

local names = {}   -- catalogue → identifiant → nom
function Resto.IngredientNames(job, recipe)
    local c = Resto.Catalog(job, recipe.mode)
    if not names[c] then
        names[c] = {}
        for _, i in ipairs(c.list) do names[c][i[1]] = i[2] end
    end
    local l = {}
    for _, id in ipairs(recipe.ingredients) do l[#l + 1] = names[c][id] or id end
    return l
end

function Resto.Recipe(job, id)
    for _, r in ipairs(Resto.Recipes[job] or {}) do if r.id == id then return r end end
end

function Resto.Cost(mode, count) return (mode == 'drink' and Config.Supply.drink or Config.Supply.food) * count end

-- Pour les écrans. mode nil : toute la carte.
function Resto.Menu(job, mode)
    local l = {}
    for _, r in ipairs(Resto.Recipes[job] or {}) do
        if not mode or r.mode == mode then
            l[#l + 1] = { id = r.id, mode = r.mode, label = r.label, price = r.price, ids = r.ingredients, ingredients = table.concat(Resto.IngredientNames(job, r), ', '),
                need = #r.ingredients, cost = Resto.Cost(r.mode, #r.ingredients) }
        end
    end
    return l
end

-- Préparer --------------------------------------------------------------------------------------

local function kitchen(src, data)
    local p, company, job = Resto.Agent(src)
    if not p then return nil, company end
    local mode = data.mode == 'drink' and 'drink' or 'food'
    local point = Resto.Point(src, data.point, mode == 'drink' and 'boissons' or 'cuisine', job.name)
    if not point then return nil, 'Ce n\'est pas votre cuisine, ou vous êtes trop loin.' end
    return p, company, job, point, mode
end

function A.kitchen(src, data)
    local p, company, job, point, mode = kitchen(src, data)
    if not p then return Resto.Fail(company) end
    local c = Resto.Catalog(job.name, mode)
    return Resto.Done(nil, { type = 'kitchen', point = point.id, mode = mode, company = company.label, title = mode == 'drink' and 'Boissons' or 'Cuisine',
        item = Config.Items[c.ingredient].label, stock = p.getItemCount(c.ingredient), recipes = Resto.Menu(job.name, mode), batch = Config.Cook.batch })
end

local function meal(mode, count)
    local m = mode == 'drink' and Config.Meal.thirst or Config.Meal.hunger
    return math.min(m.max, m.base + m.plus * count)
end

function A.cook(src, data)
    local p, company, job, point, mode = kitchen(src, data)
    if not p then return Resto.Fail(company) end
    local r = Resto.Recipe(job.name, math.tointeger(tonumber(data.recipe) or 0))
    local n = Resto.Whole(data.count, 1, Config.Cook.batch)
    if not r or r.mode ~= mode or not n then return Resto.Fail('Recette introuvable.') end
    local c = Resto.Catalog(job.name, mode)
    local need = #r.ingredients * n
    if p.getItemCount(c.ingredient) < need then return Resto.Fail(('Il faut %d x %s sur vous.'):format(need, Config.Items[c.ingredient].label)) end
    return Resto.Work(src, {
        label = n > 1 and ('%s x %d'):format(r.label, n) or r.label, seconds = Config.Cook.seconds + Config.Cook.each * (n - 1),
        finish = function()
            local agent, _, his = Resto.Agent(src)
            if not agent or his.name ~= job.name or not Resto.Point(src, point.id, point.kind, job.name) then return nil, 'Travail interrompu.' end
            if not agent.removeItem(c.ingredient, need) then return nil, 'Il vous manque des ingrédients.' end
            local given = { label = r.label, resto = job.name, recipe = r.id, mode = mode, count = #r.ingredients, meal = meal(mode, #r.ingredients) }
            if not agent.canCarryItem(c.item, n) or not agent.addItem(c.item, n, given) then
                agent.addItem(c.ingredient, need)
                return nil, 'Pas assez de place sur vous : ingrédients rendus.'
            end
            return n > 1 and ('%d x %s : c\'est prêt.'):format(n, r.label) or r.label .. ' : c\'est prêt.'
        end,
    })
end

-- Les recettes du patron --------------------------------------------------------------------------

local function insert(job, r)
    r.id = MySQL.insert.await('INSERT INTO ngrp_resto_recipes (job, mode, label, price, ingredients) VALUES (?, ?, ?, ?, ?)', { job, r.mode, r.label, r.price, json.encode(r.ingredients) })
    if not r.id then return false end
    table.insert(Resto.Recipes[job], r)
    return true
end

local function clean(job, data)
    if not MODES[data.mode] then return nil, 'Genre inconnu.' end
    local c, size = Resto.Catalog(job, data.mode), Config.Cook.name
    local label = Resto.Text(data.label, size[2])
    if utf8.len(label) < size[1] then return nil, ('Le nom va de %d à %d lettres.'):format(size[1], size[2]) end
    local price = Resto.Whole(data.price, 1, Config.Cook.maxPrice)
    if not price then return nil, ('Le prix va de 1 € à %s.'):format(Resto.Money(Config.Cook.maxPrice)) end
    local known, l = {}, {}
    for _, i in ipairs(c.list) do known[i[1]] = true end
    if type(data.ingredients) ~= 'table' then return nil, 'Ajoutez au moins un ingrédient.' end
    for i = 1, c.max + 1 do
        local id = data.ingredients[i]
        if id == nil then break end
        if i > c.max then return nil, ('%d ingrédients au plus.'):format(c.max) end
        if type(id) ~= 'string' or not known[id] then return nil, 'Ingrédient inconnu.' end
        l[#l + 1] = id
    end
    if #l == 0 then return nil, 'Ajoutez au moins un ingrédient.' end
    return { mode = data.mode, label = label, price = price, ingredients = l }
end

local OPS = {
    save = function(job, data)
        local new, why = clean(job, data)
        if not new then return nil, why end
        local count = 0
        for _, r in ipairs(Resto.Recipes[job]) do
            if r.mode == new.mode then
                count = count + 1
                if r.label:lower() == new.label:lower() and r.id ~= data.id then return nil, 'Ce nom est déjà sur la carte.' end
            end
        end
        if data.id == nil then
            if count >= Config.Cook.maxRecipes then return nil, ('%d recettes au plus.'):format(Config.Cook.maxRecipes) end
            if not insert(job, new) then return nil, 'La base ne répond pas.' end
            return new.label .. ' : ajouté à la carte.'
        end
        local r = Resto.Recipe(job, data.id)
        if not r or r.mode ~= new.mode then return nil, 'Recette introuvable.' end
        MySQL.update.await('UPDATE ngrp_resto_recipes SET label = ?, price = ?, ingredients = ? WHERE id = ?', { new.label, new.price, json.encode(new.ingredients), r.id })
        r.label, r.price, r.ingredients = new.label, new.price, new.ingredients
        return r.label .. ' : enregistré.'
    end,
    delete = function(job, data)
        for i, r in ipairs(Resto.Recipes[job]) do
            if r.id == data.id then
                MySQL.update.await('DELETE FROM ngrp_resto_recipes WHERE id = ?', { r.id })
                table.remove(Resto.Recipes[job], i)
                return r.label .. ' : retiré de la carte.'
            end
        end
        return nil, 'Recette introuvable.'
    end,
    starter = function(job)
        if #Resto.Recipes[job] > 0 then return nil, 'La carte n\'est pas vide.' end
        for _, mode in ipairs({ 'food', 'drink' }) do
            for _, s in ipairs(Resto.Catalog(job, mode).starter) do
                if not insert(job, { mode = mode, label = s[1], price = s[2], ingredients = { table.unpack(s[3]) } }) then return nil, 'La base ne répond pas.' end
            end
        end
        return 'Carte de départ posée.'
    end,
}

function A.recipe(src, data)
    local p, _, job = Resto.Member(src)
    if not p or not ZEX.IsBoss(src) then return Resto.Fail('Réservé au patron.') end
    local run = type(data.op) == 'string' and OPS[data.op]
    if not run then return Resto.Fail('Action inconnue.') end
    data.id = data.id ~= nil and (math.tointeger(tonumber(data.id) or 0) or 0) or nil
    local text, why = run(job.name, data)
    if not text then return Resto.Fail(why) end
    return Resto.Done(text, Resto.CompanyUi(src, 'recettes'))
end

-- La carte lue par les clients.
function A.card(src, data)
    local point = Resto.Point(src, data.point, 'carte')
    if not point then return Resto.Fail('Approchez-vous de la carte.') end
    local company = Config.Companies[point.job]
    return Resto.Done(nil, { type = 'card', company = company.label, food = Config.Types[company.type].label, recipes = Resto.Menu(point.job) })
end

-- Manger ------------------------------------------------------------------------------------------
-- Le geste du jeu d'abord ; l'objet part à la fin, et seulement s'il est encore là.
local eating = {}
local STOP = { armed = 'Rangez d\'abord votre arme.', stopped = 'Repas interrompu.', dead = 'Impossible pour le moment.', gone = 'Impossible pour le moment.' }

local function free(src) return ZEX.GetPlayer(src) and not ZEX.IsDead(src) and not ZEX.IsCuffed(src) end

local function eat(src, item, drink)
    if eating[src] then return ZEX.Notify(src, 'Finissez d\'abord votre bouchée.', 'error') end
    if not free(src) then return ZEX.Notify(src, 'Impossible pour le moment.', 'error') end
    eating[src] = true
    local why
    if ZexM.AddPlayerHealth then
        pcall(ZexM.AddPlayerHealth, src, 0, { gesture = drink and 'drink' or 'eat', seconds = Config.Meal.seconds, model = Config.Items[item.name].model, always = true },
            function(state) why = STOP[state] end)
    end
    local stop = GetGameTimer() + Config.Meal.seconds * 1000
    repeat
        Wait(250)
        if not free(src) then why = STOP.dead end
    until why or GetGameTimer() >= stop
    eating[src] = nil
    local p = ZEX.GetPlayer(src)
    if not p then return end
    local now = not why and p.getItem(item.slot)
    if not why and (not now or now.name ~= item.name or not p.removeItem(item.name, 1, item.slot)) then why = STOP.stopped end
    if why then return ZEX.Notify(src, why, 'error') end
    local value = now.data and tonumber(now.data.meal) or 20   -- sans recette (donné par le staff) : 20
    ZEX.AddStatus(src, drink and 'thirst' or 'hunger', math.max(1, math.min(100, math.floor(value))))
end

for _, t in pairs(Config.Types) do ZEX.RegisterUsableItem(t.item, function(src, item) eat(src, item, false) end) end
ZEX.RegisterUsableItem(Config.Drink.item, function(src, item) eat(src, item, true) end)
AddEventHandler('playerDropped', function() eating[source] = nil end)

-- L'entreprise : service, annonces et gestion du patron.
local A = Resto.Actions
local announced = {}   -- métier → heure de la dernière annonce

local WHY = {
    boss = 'Réservé au patron.', left = 'Cette personne est partie.', self = 'Impossible sur vous-même.', grade = 'Ce grade n\'est pas possible.',
    already = 'Cette personne travaille déjà ici.', employed = 'Cette personne a déjà un métier : elle doit d\'abord démissionner.',
    job = 'Cette personne ne travaille pas ici.', higher = 'Son grade n\'est pas sous le vôtre.', money = 'Pas assez d\'argent.',
}
local function reason(why) return WHY[why] or 'Action refusée.' end

local function employees(job)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local p = ZEX.GetPlayer(id)
        if p and p.job and p.job.name == job then
            list[#list + 1] = { id = id, name = Resto.Name(id), grade = p.job.grade, gradeLabel = p.job.gradeLabel, duty = p.job.duty == true }
        end
    end
    table.sort(list, function(a, b) if a.grade ~= b.grade then return a.grade > b.grade end return a.name < b.name end)
    return list
end

local function catalog(job, mode)
    local c, l = Resto.Catalog(job, mode), {}
    for _, i in ipairs(c.list) do l[#l + 1] = { id = i[1], label = i[2], group = i[3] } end
    return { label = c.label, max = c.max, unit = Config.Supply[mode], list = l }
end

function Resto.CompanyUi(src, tab)
    local p, company, job = Resto.Member(src)
    if not p then return nil end
    local d = { type = 'menu', tab = tab, company = company.label, gradeLabel = job.gradeLabel, duty = job.duty == true, commission = Config.Commission,
        near = Resto.Around(src, Config.SellDistance), dishes = Resto.DishesUi(p, job.name) }
    if (job.grade or 0) >= Config.Grades.announce then
        d.announces = {}
        for _, a in ipairs(Config.Announces) do d.announces[#d.announces + 1] = { id = a.id, label = a.label } end
    end
    if ZEX.IsBoss(src) then
        d.recipes = { list = Resto.Menu(job.name), food = catalog(job.name, 'food'), drink = catalog(job.name, 'drink'), margin = Config.Customer.margin, maxPrice = Config.Cook.maxPrice, name = Config.Cook.name }
        d.boss = { me = src, grade = job.grade, balance = ZEX.GetSocietyMoney(job.name) or 0, employees = employees(job.name),
            week = tonumber(MySQL.scalar.await([[SELECT COALESCE(SUM(amount), 0) FROM ngrp_resto_log
                WHERE job = ? AND kind IN ('commande', 'comptoir') AND created_at > NOW() - INTERVAL 7 DAY]], { job.name })) or 0,
            log = MySQL.query.await([[SELECT actor, text, amount, DATE_FORMAT(created_at, '%d/%m %H:%i') AS at FROM ngrp_resto_log
                WHERE job = ? ORDER BY id DESC LIMIT 30]], { job.name }) or {} }
    end
    return d
end

function A.menu(src)
    if not Resto.Member(src) then return Resto.Fail('Réservé aux employés du restaurant.') end
    return Resto.Done(nil, Resto.CompanyUi(src))
end

function A.duty(src)
    local p, _, job = Resto.Member(src)
    if not p then return Resto.Fail('Réservé aux employés du restaurant.') end
    local on = job.duty ~= true
    if not p.setDuty(on) then return Resto.Fail('Le service n\'a pas changé.') end
    return Resto.Done(on and 'Vous êtes en service.' or 'Fin de service.', Resto.CompanyUi(src))
end

function A.announce(src, data)
    local p, company, job = Resto.Agent(src, 'announce')
    if not p then return Resto.Fail(company) end
    for _, a in ipairs(Config.Announces) do
        if a.id == data.id then
            local left = Config.AnnounceEvery - (os.time() - (announced[job.name] or 0))
            if left > 0 then return Resto.Fail(('Prochaine annonce dans %d min.'):format(math.ceil(left / 60))) end
            announced[job.name] = os.time()
            for _, id in ipairs(GetPlayers()) do ZEX.Notify(tonumber(id), a.text:format(company.label), 'announce') end
            Resto.Log(job.name, Resto.Name(src), 'annonce', 'Annonce : ' .. a.label)
            return Resto.Done('Annonce envoyée.')
        end
    end
    return Resto.Fail('Annonce inconnue.')
end

function A.resign(src)
    local p, _, job = Resto.Member(src)
    if not p then return Resto.Fail('Réservé aux employés du restaurant.') end
    local name, was = Resto.Name(src), job.name
    local ok, why = p.resign()
    if not ok then return Resto.Fail(reason(why)) end
    Resto.Log(was, name, 'depart', 'Démission')
    return Resto.Done('Vous avez démissionné.')
end

-- Le patron ---------------------------------------------------------------------------------------

local BOSS = {
    deposit = function(src, p, job, data)
        local n = Resto.Whole(data.amount, 1, Config.MaxTransfer)
        if not n then return nil, 'Montant invalide.' end
        local ok, why = p.paySociety(job.name, 'bank', n, 'dépôt restaurant')
        if not ok then return nil, reason(why) end
        Resto.Log(job.name, Resto.Name(src), 'depot', 'Dépôt', n)
        return ('%s déposés.'):format(Resto.Money(n))
    end,
    withdraw = function(src, p, job, data)
        local n = Resto.Whole(data.amount, 1, Config.MaxTransfer)
        if not n then return nil, 'Montant invalide.' end
        local ok, why = p.receiveFromSociety(job.name, 'bank', n, 'retrait restaurant')
        if not ok then return nil, why == 'money' and 'La caisse ne suffit pas.' or reason(why) end
        Resto.Log(job.name, Resto.Name(src), 'retrait', 'Retrait', -n)
        return ('%s retirés.'):format(Resto.Money(n))
    end,
    grade = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        local other = ZEX.GetPlayer(id)
        if not other then return nil, WHY.left end
        if other.job.name ~= job.name then return nil, WHY.job end
        local ok, why = p.promote(id, (other.job.grade or 0) + (data.up == true and 1 or -1))
        if not ok then return nil, reason(why) end
        local label = ZEX.GetPlayer(id).job.gradeLabel
        Resto.Log(job.name, Resto.Name(src), 'grade', ('%s devient %s'):format(Resto.Name(id), label))
        ZEX.Notify(id, ('Nouveau grade : %s.'):format(label), 'info')
        return ('%s : %s.'):format(Resto.Text(Resto.Name(id), 40), label)
    end,
    fire = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        local ok, why = p.fire(id)
        if not ok then return nil, reason(why) end
        Resto.Log(job.name, Resto.Name(src), 'depart', ('%s est renvoyé'):format(Resto.Name(id)))
        ZEX.Notify(id, 'Vous ne travaillez plus au restaurant.', 'info')
        return ('%s ne travaille plus ici.'):format(Resto.Text(Resto.Name(id), 40))
    end,
    hire = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        if not Resto.Near(src, id, Config.HireDistance) then return nil, 'Cette personne est trop loin.' end
        local his = ZEX.GetPlayer(id).job
        if his and his.name == job.name then return nil, WHY.already end
        if his and his.name ~= 'unemployed' then return nil, WHY.employed end
        CreateThread(function()
            local yes = Resto.Ask(id, { title = 'Offre d\'emploi', text = Config.Companies[job.name].label, from = Resto.Name(src), yes = 'Accepter', no = 'Refuser' })
            if yes == nil then return ZEX.Notify(src, 'Cette personne répond déjà à une autre demande.', 'error') end
            if not yes then return ZEX.Notify(src, 'Offre refusée.', 'error') end
            local boss = ZEX.GetPlayer(src)
            if not boss or boss.job.name ~= job.name then return ZEX.Notify(id, 'Cette offre n\'est plus valable.', 'error') end
            local ok, why = boss.hire(id, 0)
            if not ok then return ZEX.Notify(src, reason(why), 'error') end
            Resto.Log(job.name, Resto.Name(src), 'embauche', 'Embauche : ' .. Resto.Name(id))
            ZEX.Notify(src, ('%s rejoint l\'équipe.'):format(Resto.Text(Resto.Name(id), 40)), 'success')
            ZEX.Notify(id, 'Bienvenue ! Tapez /' .. Config.Commands.menu .. ' pour votre menu.', 'success')
        end)
        return 'Offre envoyée.'
    end,
}

function A.boss(src, data)
    local p, _, job = Resto.Member(src)
    if not p or not ZEX.IsBoss(src) then return Resto.Fail('Réservé au patron.') end
    local run = type(data.op) == 'string' and BOSS[data.op]
    if not run then return Resto.Fail('Action inconnue.') end
    local text, why = run(src, p, job, data)
    if not text then return Resto.Fail(why) end
    return Resto.Done(text, Resto.CompanyUi(src, 'entreprise'))
end

-- L'entreprise : service, annonces et gestion du patron.
local A = Tabac.Actions
local announced = 0   -- heure de la dernière annonce

local WHY = {
    boss = 'Réservé au patron.', left = 'Cette personne est partie.', self = 'Impossible sur vous-même.', grade = 'Ce grade n\'est pas possible.',
    already = 'Cette personne travaille déjà ici.', employed = 'Cette personne a déjà un métier : elle doit d\'abord démissionner.',
    job = 'Cette personne ne travaille pas ici.', higher = 'Son grade n\'est pas sous le vôtre.', money = 'Pas assez d\'argent.',
}
local function reason(why) return WHY[why] or 'Action refusée.' end

local function employees()
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local p = ZEX.GetPlayer(id)
        if p and p.job and p.job.name == Config.Job then
            list[#list + 1] = { id = id, name = Tabac.Name(id), grade = p.job.grade, gradeLabel = p.job.gradeLabel, duty = p.job.duty == true }
        end
    end
    table.sort(list, function(a, b) if a.grade ~= b.grade then return a.grade > b.grade end return a.name < b.name end)
    return list
end

function Tabac.CompanyUi(src, tab)
    local p, job = Tabac.Member(src)
    if not p then return nil end
    local d = { type = 'menu', tab = tab, company = Config.Company.label, gradeLabel = job.gradeLabel, duty = job.duty == true, commission = Config.Shop.commission,
        stock = Tabac.StockUi(), shelf = Config.Stock.shelf, orders = Tabac.OrdersUi(), cats = Config.Categories }
    if (job.grade or 0) >= Config.Grades.manage then
        d.balance = ZEX.GetSocietyMoney(Config.Job) or 0
        d.lots, d.minutes = Config.Orders.lots, Config.Orders.minutes
        d.announces = {}
        for _, a in ipairs(Config.Announces) do d.announces[#d.announces + 1] = { id = a.id, label = a.label } end
    end
    if ZEX.IsBoss(src) then
        d.near = Tabac.Around(src, Config.HireDistance)
        d.boss = { grade = job.grade, employees = employees(),
            week = tonumber(MySQL.scalar.await([[SELECT COALESCE(SUM(amount), 0) FROM ngrp_tabac_log
                WHERE kind = 'vente' AND created_at > NOW() - INTERVAL 7 DAY]])) or 0,
            log = MySQL.query.await([[SELECT actor, text, amount, DATE_FORMAT(created_at, '%d/%m %H:%i') AS at FROM ngrp_tabac_log
                ORDER BY id DESC LIMIT 30]]) or {} }
    end
    return d
end

function A.menu(src)
    if not Tabac.Member(src) then return Tabac.Fail('Réservé aux employés du tabac.') end
    return Tabac.Done(nil, Tabac.CompanyUi(src))
end

function A.duty(src)
    local p, job = Tabac.Member(src)
    if not p then return Tabac.Fail('Réservé aux employés du tabac.') end
    local on = job.duty ~= true
    if not p.setDuty(on) then return Tabac.Fail('Le service n\'a pas changé.') end
    return Tabac.Done(on and 'Vous êtes en service.' or 'Fin de service.', Tabac.CompanyUi(src))
end

function A.announce(src, data)
    local p, job = Tabac.Agent(src, 'manage')
    if not p then return Tabac.Fail(job) end
    for _, a in ipairs(Config.Announces) do
        if a.id == data.id then
            local left = Config.AnnounceEvery - (os.time() - announced)
            if left > 0 then return Tabac.Fail(('Prochaine annonce dans %d min.'):format(math.ceil(left / 60))) end
            announced = os.time()
            Tabac.TellAll(a.text:format(Config.Company.label))
            Tabac.Log(Tabac.Name(src), 'annonce', 'Annonce : ' .. a.label)
            return Tabac.Done('Annonce envoyée.')
        end
    end
    return Tabac.Fail('Annonce inconnue.')
end

function A.resign(src)
    local p = Tabac.Member(src)
    if not p then return Tabac.Fail('Réservé aux employés du tabac.') end
    local name = Tabac.Name(src)
    local ok, why = p.resign()
    if not ok then return Tabac.Fail(reason(why)) end
    Tabac.Log(name, 'depart', 'Démission')
    return Tabac.Done('Vous avez démissionné.')
end

-- Le patron ---------------------------------------------------------------------------------------

local BOSS = {
    deposit = function(src, p, job, data)
        local n = Tabac.Whole(data.amount, 1, Config.MaxTransfer)
        if not n then return nil, 'Montant invalide.' end
        local ok, why = p.paySociety(Config.Job, 'bank', n, 'dépôt tabac')
        if not ok then return nil, reason(why) end
        Tabac.Log(Tabac.Name(src), 'depot', 'Dépôt en caisse', n)
        return ('%s déposés.'):format(Tabac.Money(n))
    end,
    withdraw = function(src, p, job, data)
        local n = Tabac.Whole(data.amount, 1, Config.MaxTransfer)
        if not n then return nil, 'Montant invalide.' end
        local ok, why = p.receiveFromSociety(Config.Job, 'bank', n, 'retrait tabac')
        if not ok then return nil, why == 'money' and 'La caisse ne suffit pas.' or reason(why) end
        Tabac.Log(Tabac.Name(src), 'retrait', 'Retrait de la caisse', -n)
        return ('%s retirés.'):format(Tabac.Money(n))
    end,
    grade = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        local other = ZEX.GetPlayer(id)
        if not other then return nil, WHY.left end
        if other.job.name ~= Config.Job then return nil, WHY.job end
        local ok, why = p.promote(id, (other.job.grade or 0) + (data.up == true and 1 or -1))
        if not ok then return nil, reason(why) end
        local label = ZEX.GetPlayer(id).job.gradeLabel
        Tabac.Log(Tabac.Name(src), 'grade', ('%s devient %s'):format(Tabac.Name(id), label))
        ZEX.Notify(id, ('Nouveau grade : %s.'):format(label), 'info')
        return ('%s : %s.'):format(Tabac.Text(Tabac.Name(id), 40), label)
    end,
    fire = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        local ok, why = p.fire(id)
        if not ok then return nil, reason(why) end
        Tabac.Log(Tabac.Name(src), 'depart', ('%s est renvoyé'):format(Tabac.Name(id)))
        ZEX.Notify(id, 'Vous ne travaillez plus au tabac.', 'info')
        return ('%s ne travaille plus ici.'):format(Tabac.Text(Tabac.Name(id), 40))
    end,
    hire = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        if not Tabac.Near(src, id, Config.HireDistance) then return nil, 'Cette personne est trop loin.' end
        local his = ZEX.GetPlayer(id).job
        if his and his.name == Config.Job then return nil, WHY.already end
        if his and his.name ~= 'unemployed' then return nil, WHY.employed end
        CreateThread(function()
            local yes = Tabac.Ask(id, { title = 'Offre d\'emploi', text = Config.Company.label, from = Tabac.Name(src), yes = 'Accepter', no = 'Refuser' })
            if yes == nil then return ZEX.Notify(src, 'Cette personne répond déjà à une autre demande.', 'error') end
            if not yes then return ZEX.Notify(src, 'Offre refusée.', 'error') end
            local boss = Tabac.Member(src)
            if not boss then return ZEX.Notify(id, 'Cette offre n\'est plus valable.', 'error') end
            local ok, why = boss.hire(id, 0)
            if not ok then return ZEX.Notify(src, reason(why), 'error') end
            Tabac.Log(Tabac.Name(src), 'embauche', 'Embauche : ' .. Tabac.Name(id))
            ZEX.Notify(src, ('%s rejoint l\'équipe.'):format(Tabac.Text(Tabac.Name(id), 40)), 'success')
            ZEX.Notify(id, 'Bienvenue ! Tapez /' .. Config.Commands.menu .. ' pour votre menu.', 'success')
        end)
        return 'Offre envoyée.'
    end,
}

function A.boss(src, data)
    local p, job = Tabac.Member(src)
    if not p or not ZEX.IsBoss(src) then return Tabac.Fail('Réservé au patron.') end
    local run = type(data.op) == 'string' and BOSS[data.op]
    if not run then return Tabac.Fail('Action inconnue.') end
    local text, why = run(src, p, job, data)
    if not text then return Tabac.Fail(why) end
    return Tabac.Done(text, Tabac.CompanyUi(src, 'entreprise'))
end

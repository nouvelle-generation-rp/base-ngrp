-- L'entreprise : service, factures, annonces, comptoir de pièces et gestion du patron.
local A = Mecano.Actions
local announced = {}   -- métier → heure de la dernière annonce
local billing = {}     -- mécano → une facture attend sa réponse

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
            list[#list + 1] = { id = id, name = Mecano.Name(id), grade = p.job.grade, gradeLabel = p.job.gradeLabel, duty = p.job.duty == true }
        end
    end
    table.sort(list, function(a, b) if a.grade ~= b.grade then return a.grade > b.grade end return a.name < b.name end)
    return list
end

local function menu(src, tab)
    local p, company, job = Mecano.Member(src)
    if not p then return nil end
    local d = { type = 'menu', tab = tab, company = company.label, gradeLabel = job.gradeLabel, duty = job.duty == true, bill = { min = Config.Bill.min, max = Config.Bill.max },
        commission = Config.Commission, near = Mecano.Around(src, Config.Bill.distance) }
    if (job.grade or 0) >= Config.Grades.announce then
        d.announces = {}
        for _, a in ipairs(Config.Announces) do d.announces[#d.announces + 1] = { id = a.id, label = a.label } end
    end
    if ZEX.IsBoss(src) then
        d.boss = { me = src, grade = job.grade, balance = ZEX.GetSocietyMoney(job.name) or 0, employees = employees(job.name),
            week = tonumber(MySQL.scalar.await([[SELECT COALESCE(SUM(amount), 0) FROM ngrp_mecano_log
                WHERE job = ? AND kind IN ('facture', 'preparation') AND created_at > NOW() - INTERVAL 7 DAY]], { job.name })) or 0,
            log = MySQL.query.await([[SELECT actor, text, amount, DATE_FORMAT(created_at, '%d/%m %H:%i') AS at FROM ngrp_mecano_log
                WHERE job = ? ORDER BY id DESC LIMIT 30]], { job.name }) or {} }
    end
    return d
end

function A.menu(src)
    if not Mecano.Member(src) then return Mecano.Fail('Réservé aux mécaniciens.') end
    return Mecano.Done(nil, menu(src))
end

function A.duty(src)
    local p, _, job = Mecano.Member(src)
    if not p then return Mecano.Fail('Réservé aux mécaniciens.') end
    local on = job.duty ~= true
    if not p.setDuty(on) then return Mecano.Fail('Le service n\'a pas changé.') end
    return Mecano.Done(on and 'Vous êtes en service.' or 'Fin de service.', menu(src))
end

function A.bill(src, data)
    local p, company, job = Mecano.Agent(src, 'bill')
    if not p then return Mecano.Fail(company) end
    local client = math.tointeger(tonumber(data.client) or 0) or 0
    local amount = Mecano.Whole(data.amount, Config.Bill.min, Config.Bill.max)
    if not amount then return Mecano.Fail(('Le montant va de %s à %s.'):format(Mecano.Money(Config.Bill.min), Mecano.Money(Config.Bill.max))) end
    if not Mecano.Near(src, client, Config.Bill.distance) then return Mecano.Fail('Ce client est trop loin.') end
    if billing[src] then return Mecano.Fail('Une facture attend déjà sa réponse.') end
    local what = type(data.reason) == 'string' and data.reason:gsub('[%c]', ' '):match('^%s*(.-)%s*$') or ''
    if what == '' or not utf8.len(what) then what = 'Travaux mécaniques' end
    if utf8.len(what) > 60 then what = what:sub(1, utf8.offset(what, 61) - 1) end
    billing[src] = true
    CreateThread(function()
        local yes = Mecano.Ask(client, { title = company.label, text = what, amount = amount, from = Mecano.Name(src), yes = 'Payer', no = 'Refuser' })
        billing[src] = nil
        local _, _, now = Mecano.Member(src)
        if yes == nil then return ZEX.Notify(src, 'Ce client répond déjà à une autre demande.', 'error') end
        if not yes then return ZEX.Notify(src, 'Facture refusée.', 'error') end
        if not now or now.name ~= job.name then return ZEX.Notify(client, 'Facture annulée.', 'info') end
        local name = Mecano.Name(client)
        local ok, share = Mecano.Charge(client, src, job.name, amount, 'facture mécano')
        if not ok then
            ZEX.Notify(client, 'Le paiement n\'est pas passé.', 'error')
            return ZEX.Notify(src, share, 'error')
        end
        Mecano.Log(job.name, Mecano.Name(src), 'facture', ('%s, payé par %s'):format(what, name), amount)
        ZEX.Notify(client, ('Facture payée : %s.'):format(Mecano.Money(amount)), 'success')
        ZEX.Notify(src, ('Facture payée. Votre part : %s.'):format(Mecano.Money(share)), 'success')
    end)
    return Mecano.Done('Facture envoyée.')
end

function A.announce(src, data)
    local p, company, job = Mecano.Agent(src, 'announce')
    if not p then return Mecano.Fail(company) end
    for _, a in ipairs(Config.Announces) do
        if a.id == data.id then
            local left = Config.AnnounceEvery - (os.time() - (announced[job.name] or 0))
            if left > 0 then return Mecano.Fail(('Prochaine annonce dans %d min.'):format(math.ceil(left / 60))) end
            announced[job.name] = os.time()
            for _, id in ipairs(GetPlayers()) do ZEX.Notify(tonumber(id), a.text:format(company.label), 'announce') end
            Mecano.Log(job.name, Mecano.Name(src), 'annonce', a.label)
            return Mecano.Done('Annonce envoyée.')
        end
    end
    return Mecano.Fail('Annonce inconnue.')
end

function A.resign(src)
    local p, _, job = Mecano.Member(src)
    if not p then return Mecano.Fail('Réservé aux mécaniciens.') end
    local name, was = Mecano.Name(src), job.name
    local ok, why = p.resign()
    if not ok then return Mecano.Fail(reason(why)) end
    Mecano.Log(was, name, 'depart', 'Démission')
    return Mecano.Done('Vous avez démissionné.')
end

-- Le patron ---------------------------------------------------------------------------------------

local BOSS = {
    deposit = function(src, p, job, data)
        local n = Mecano.Whole(data.amount, 1, Config.MaxTransfer)
        if not n then return nil, 'Montant invalide.' end
        local ok, why = p.paySociety(job.name, 'bank', n, 'dépôt mécano')
        if not ok then return nil, reason(why) end
        Mecano.Log(job.name, Mecano.Name(src), 'depot', 'Dépôt', n)
        return ('%s déposés.'):format(Mecano.Money(n))
    end,
    withdraw = function(src, p, job, data)
        local n = Mecano.Whole(data.amount, 1, Config.MaxTransfer)
        if not n then return nil, 'Montant invalide.' end
        local ok, why = p.receiveFromSociety(job.name, 'bank', n, 'retrait mécano')
        if not ok then return nil, why == 'money' and 'La caisse ne suffit pas.' or reason(why) end
        Mecano.Log(job.name, Mecano.Name(src), 'retrait', 'Retrait', -n)
        return ('%s retirés.'):format(Mecano.Money(n))
    end,
    grade = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        local other = ZEX.GetPlayer(id)
        if not other then return nil, WHY.left end
        local up = data.up == true and 1 or -1
        local ok, why = p.promote(id, (other.job.grade or 0) + up)
        if not ok then return nil, reason(why) end
        local label = ZEX.GetPlayer(id).job.gradeLabel
        Mecano.Log(job.name, Mecano.Name(src), 'grade', ('%s devient %s'):format(Mecano.Name(id), label))
        ZEX.Notify(id, ('Nouveau grade : %s.'):format(label), 'info')
        return ('%s : %s.'):format(Mecano.Name(id), label)
    end,
    fire = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        local ok, why = p.fire(id)
        if not ok then return nil, reason(why) end
        Mecano.Log(job.name, Mecano.Name(src), 'depart', ('%s est renvoyé'):format(Mecano.Name(id)))
        ZEX.Notify(id, 'Vous ne travaillez plus au garage.', 'info')
        return ('%s ne travaille plus ici.'):format(Mecano.Name(id))
    end,
    hire = function(src, p, job, data)
        local id = math.tointeger(tonumber(data.id) or 0) or 0
        if not Mecano.Near(src, id, Config.HireDistance) then return nil, 'Cette personne est trop loin.' end
        local his = ZEX.GetPlayer(id).job
        if his and his.name == job.name then return nil, WHY.already end
        if his and his.name ~= 'unemployed' then return nil, WHY.employed end
        local company = Config.Companies[job.name].label
        CreateThread(function()
            local yes = Mecano.Ask(id, { title = 'Offre d\'emploi', text = company, from = Mecano.Name(src), yes = 'Accepter', no = 'Refuser' })
            if yes == nil then return ZEX.Notify(src, 'Cette personne répond déjà à une autre demande.', 'error') end
            if not yes then return ZEX.Notify(src, 'Offre refusée.', 'error') end
            local boss = ZEX.GetPlayer(src)
            if not boss or boss.job.name ~= job.name then return ZEX.Notify(id, 'Cette offre n\'est plus valable.', 'error') end
            local ok, why = boss.hire(id, 0)
            if not ok then return ZEX.Notify(src, reason(why), 'error') end
            Mecano.Log(job.name, Mecano.Name(src), 'embauche', Mecano.Name(id))
            ZEX.Notify(src, ('%s rejoint le garage.'):format(Mecano.Name(id)), 'success')
            ZEX.Notify(id, 'Bienvenue au garage ! Tapez /mecano pour votre menu.', 'success')
        end)
        return 'Offre envoyée.'
    end,
}

function A.boss(src, data)
    local p, _, job = Mecano.Member(src)
    if not p or not ZEX.IsBoss(src) then return Mecano.Fail('Réservé au patron.') end
    local run = type(data.op) == 'string' and BOSS[data.op]
    if not run then return Mecano.Fail('Action inconnue.') end
    local text, why = run(src, p, job, data)
    if not text then return Mecano.Fail(why) end
    return Mecano.Done(text, menu(src, 'entreprise'))
end

-- Le comptoir de pièces ------------------------------------------------------------------------------

local function counter(src, data)
    local p, company, job = Mecano.Agent(src)
    if not p then return nil, company end
    local point = Mecano.Points[math.tointeger(tonumber(data.point) or 0) or 0]
    if not point or point.kind ~= 'pieces' or point.job ~= job.name then return nil, 'Ce comptoir n\'est pas celui de votre garage.' end
    if Mecano.Distance(src, point) > Config.PointDistance + 2.5 then return nil, 'Vous êtes trop loin du comptoir.' end
    return p, company, job, point
end

local function counterUi(p, company, point)
    local list = {}
    for _, line in ipairs(Config.Shop) do
        list[#list + 1] = { name = line[1], label = Mecano.ItemLabel(line[1]), price = line[2], count = p.getItemCount(line[1]) }
    end
    return { type = 'shop', point = point.id, company = company.label, bank = p.getAccountMoney('bank'), items = list }
end

function A.shop(src, data)
    local p, company, _, point = counter(src, data)
    if not p then return Mecano.Fail(company) end
    return Mecano.Done(nil, counterUi(p, company, point))
end

function A.buy(src, data)
    local p, company, job, point = counter(src, data)
    if not p then return Mecano.Fail(company) end
    local n = Mecano.Whole(data.count, 1, 10)
    for _, line in ipairs(Config.Shop) do
        if n and line[1] == data.name then
            if not p.canCarryItem(line[1], n) then return Mecano.Fail('Vous n\'avez pas la place pour le porter.') end
            local total = line[2] * n
            local ok, why = p.paySociety(job.name, 'bank', total, 'pièces mécano')
            if not ok then return Mecano.Fail(why == 'money' and 'Pas assez d\'argent en banque.' or reason(why)) end
            if not p.addItem(line[1], n) then
                p.receiveFromSociety(job.name, 'bank', total, 'pièces annulées')
                return Mecano.Fail('L\'achat n\'a pas abouti : vous êtes remboursé.')
            end
            Mecano.Log(job.name, Mecano.Name(src), 'pieces', ('%d x %s'):format(n, Mecano.ItemLabel(line[1])), total)
            return Mecano.Done(('%d x %s : %s.'):format(n, Mecano.ItemLabel(line[1]), Mecano.Money(total)), counterUi(p, company, point))
        end
    end
    return Mecano.Fail('Article inconnu.')
end

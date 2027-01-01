-- Le comptoir et le bar : tout le monde y achète, même quand aucun buraliste n'est là.
local A = Tabac.Actions

local function backup(p)
    if p.backup == false or not Config.Shop.backup then return nil end
    return p.backup or math.ceil(p.max * Config.Shop.backup)
end

function Tabac.Counter(src, data) return Tabac.Point(src, data.point, { comptoir = true, bar = true }) end

local function sells(point, p) return point.kind == 'comptoir' or p.cat == 'bar' end

function Tabac.ShopUi(src, point)
    local p = ZEX.GetPlayer(src)
    local bar = point.kind == 'bar'
    local d = { type = 'shop', point = point.id, title = bar and 'Le bar' or Config.Company.label, cats = {}, products = {}, max = Config.Shop.max,
        money = p.getAccountMoney('money') or 0, bank = p.getAccountMoney('bank') or 0 }
    for _, c in ipairs(Config.Categories) do if not bar or c.id == 'bar' then d.cats[#d.cats + 1] = { id = c.id, label = c.label } end end
    for _, x in ipairs(Tabac.List) do
        local shelf = Tabac.Shelf(x.item)
        local price = shelf > 0 and Tabac.Price(x.item) or backup(x)
        if sells(point, x) then
            d.products[#d.products + 1] = { item = x.item, cat = x.cat, label = Tabac.Label(x.item), text = x.text, price = price, stock = shelf }
        end
    end
    if not bar then
        d.owed, d.loto = Tabac.Owed(p), Tabac.LotoUi(p)
        d.rob = Tabac.CanRob(src)
    end
    return d
end

function A.shop(src, data)
    local point = Tabac.Counter(src, data)
    if not point then return Tabac.Fail('Approchez-vous du comptoir.') end
    if Tabac.Closed() then return Tabac.Fail('Le comptoir est fermé pour le moment.') end
    return Tabac.Done(nil, Tabac.ShopUi(src, point))
end

-- La part des employés en service près du comptoir, prise dans la caisse.
local function commission(src, amount)
    local near = {}
    for _, id in ipairs(Tabac.Staff()) do
        if Tabac.Near(src, id, Config.Shop.commissionDistance) then near[#near + 1] = id end
    end
    local share = #near > 0 and math.floor(amount * Config.Shop.commission / 100 / #near) or 0
    if share < 1 then return end
    for _, id in ipairs(near) do
        if ZEX.GetPlayer(id).receiveFromSociety(Config.Job, 'bank', share, 'commission') then
            ZEX.Notify(id, ('Vente au comptoir. Votre part : %s.'):format(Tabac.Money(share)), 'success')
        end
    end
end

local function needsLighter(p, lines)
    local smokes = false
    for _, l in ipairs(lines) do
        if l.given and (Config.Smoke.items[l.p.item] or Config.Smoke.cartons[l.p.item]) then smokes = true end
    end
    if not smokes then return false end
    for _, name in ipairs(Config.Smoke.lighters) do if p.getItemCount(name) > 0 then return false end end
    return true
end

function A.buy(src, data)
    local point = Tabac.Counter(src, data)
    if not point then return Tabac.Fail('Approchez-vous du comptoir.') end
    if Tabac.Closed() then return Tabac.Fail('Le comptoir est fermé pour le moment.') end
    if not Tabac.Free(src) then return Tabac.Fail('Impossible pour le moment.') end
    local p, lines, total = ZEX.GetPlayer(src), {}, 0
    for item, n in pairs(type(data.lines) == 'table' and data.lines or {}) do
        local x = type(item) == 'string' and Tabac.Products[item]
        n = Tabac.Whole(n, 1, Config.Shop.max)
        if not x or not n or not sells(point, x) then return Tabac.Fail(('Entre 1 et %d par produit.'):format(Config.Shop.max)) end
        local shelf = Tabac.Shelf(item)
        local price = shelf > 0 and Tabac.Price(item) or backup(x)
        if not price then return Tabac.Fail(('%s : rupture de stock.'):format(Tabac.Label(item))) end
        if shelf > 0 and shelf < n then return Tabac.Fail(('%s : il n\'en reste que %d.'):format(Tabac.Label(item), shelf)) end
        if #lines == Config.Shop.lines then return Tabac.Fail(('%d produits différents au plus.'):format(Config.Shop.lines)) end
        lines[#lines + 1] = { p = x, n = n, price = price, shelf = shelf > 0 }
        total = total + price * n
    end
    if #lines == 0 then return Tabac.Fail('Votre panier est vide.') end
    if total ~= data.total then
        return { ok = false, err = 'Un prix a changé : vérifiez votre panier.', ui = Tabac.ShopUi(src, point) }
    end
    for _, l in ipairs(lines) do
        if not p.canCarryItem(l.p.item, l.n) then return Tabac.Fail(('%s : vous n\'avez pas la place.'):format(Tabac.Label(l.p.item))) end
    end
    local account = data.account == 'bank' and 'bank' or 'money'
    if (p.getAccountMoney(account) or 0) < total or not p.removeAccountMoney(account, total, 'Achat au tabac') then return Tabac.Fail('Vous n\'avez pas assez d\'argent.') end

    -- Ce qui n'a pas pu être donné est remboursé, et reste en rayon.
    local back, income, words = 0, 0, {}
    for _, l in ipairs(lines) do
        if p.addItem(l.p.item, l.n) then
            l.given = true
            words[#words + 1] = ('%d x %s'):format(l.n, Tabac.Label(l.p.item))
            if l.shelf then
                Tabac.Sold(l.p.item, l.n)
                income = income + l.price * l.n
            end
        else back = back + l.price * l.n end
    end
    if back > 0 then p.addAccountMoney(account, back, 'Remboursement du tabac') end
    if back == total then return Tabac.Fail('Vous n\'avez pas la place : vous êtes remboursé.') end
    if income > 0 then
        if not ZEX.AddSocietyMoney(Config.Job, income, 'vente au comptoir') then print(('^1[ngrp_tabac] caisse : %d non versés^7'):format(income)) end
        table.sort(words)
        Tabac.Log(Tabac.Name(src), 'vente', table.concat(words, ', '), income)
        commission(src, income)
    end
    local text = back > 0 and ('Payé %s. Le reste est remboursé : pas de place.'):format(Tabac.Money(total - back)) or ('Payé %s.'):format(Tabac.Money(total))
    if back == 0 and needsLighter(p, lines) then text = text .. ' Il vous faut aussi un briquet.' end
    return Tabac.Done(text, Tabac.ShopUi(src, point))
end

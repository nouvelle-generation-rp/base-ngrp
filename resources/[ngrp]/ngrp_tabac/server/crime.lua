-- Le braquage de la caisse, la contrebande et les saisies.
local A = Tabac.Actions
local R, S = Config.Robbery, Config.Smuggling

-- Le braquage --------------------------------------------------------------------------------------------
local robber                       -- qui braque en ce moment
local closedUntil, nextAt = 0, 0

function Tabac.Closed() return robber ~= nil or os.time() < closedUntil end

-- Une arme qui a déjà été tenue porte un numéro de série : c'est ce que le serveur sait vérifier.
local function armed(src)
    for _, o in ipairs(ZEX.GetPlayer(src).getInventory() or {}) do
        if o.name:find('^weapon_') and o.data and o.data.serial then return true end
    end
    return false
end

function Tabac.CanRob(src) return not Tabac.Member(src) and armed(src) end

local function police()
    local n = 0
    for _, job in ipairs(Config.Forces) do n = n + (ZEX.GetOnDuty(job) or 0) end
    return n
end

local function alert(at)
    if GetResourceState('ngrp_neo') ~= 'started' then return end
    local ok, sent = pcall(function()
        return exports.ngrp_neo:addCall({ kind = 'braquage_tabac', number = '17', to = Config.Forces, title = 'Vol à main armée : tabac', urgent = true,
            info = 'Une personne armée menace le buraliste.', pos = { x = at.x, y = at.y, z = at.z } })
    end)
    if not ok or not sent then print('^3[ngrp_tabac] l\'alerte du braquage n\'est pas arrivée dans NEO^7') end
end

function A.rob(src, data)
    local point = Tabac.Point(src, data.point, { comptoir = true })
    if not point then return Tabac.Fail('Approchez-vous du comptoir.') end
    if Tabac.Member(src) then return Tabac.Fail('Vous travaillez ici.') end
    if not Tabac.Free(src) or data.armed ~= true or not armed(src) then return Tabac.Fail('Il vous faut une arme en main.') end
    if robber then return Tabac.Fail('Un braquage est déjà en cours.') end
    local left = nextAt - os.time()
    if left > 0 then return Tabac.Fail(('La caisse est vide. Revenez dans %d min.'):format(math.ceil(left / 60))) end
    if police() < R.police then return Tabac.Fail('Pas assez de forces de l\'ordre en service.') end
    local name = Tabac.Name(src)
    local started = Tabac.Work(src, { label = 'Braquage de la caisse', seconds = R.seconds, radius = R.distance,
        check = function() return not armed(src) and 'Vous n\'avez plus d\'arme.' or nil end,
        finish = function()
            robber = nil
            nextAt, closedUntil = os.time() + R.every * 60, os.time() + R.closed * 60
            local loot = math.random(R.loot[1], R.loot[2])
            ZEX.GetPlayer(src).addAccountMoney('money', loot, 'Braquage du tabac')
            Tabac.TellStaff('Le tabac vient d\'être braqué.', 'error')
            Tabac.Log(name, 'braquage', 'Braquage de la caisse : ' .. Tabac.Money(loot))
            return ('Vous repartez avec %s en liquide.'):format(Tabac.Money(loot))
        end,
        fail = function()
            robber = nil
            nextAt = math.max(nextAt, os.time() + R.abandon * 60)
        end })
    if not started.ok then return started end
    robber = src
    alert(point)
    Tabac.TellStaff('Le tabac se fait braquer !', 'error')
    return started
end

-- La contrebande --------------------------------------------------------------------------------------------
local packs, refill, bought = S.stock, 0, {}   -- bought : personnage → paquets pris sur cet arrivage

local function left(p)
    if os.time() >= refill then packs, refill, bought = S.stock, os.time() + S.minutes * 60, {} end
    return math.max(0, math.min(packs, S.each - (bought[p.characterId] or 0)))
end

local function smugglerUi(p, point)
    return { type = 'smuggler', point = point.id, label = Tabac.Label(S.item), price = S.price, left = left(p), minutes = math.max(1, math.ceil((refill - os.time()) / 60)), money = p.getAccountMoney('money') or 0 }
end

function A.smuggler(src, data)
    local point = Tabac.Point(src, data.point, { contrebande = true })
    if not point then return Tabac.Fail('Personne ici.') end
    return Tabac.Done(nil, smugglerUi(ZEX.GetPlayer(src), point))
end

function A.smuggle(src, data)
    local point = Tabac.Point(src, data.point, { contrebande = true })
    if not point or not Tabac.Free(src) then return Tabac.Fail('Personne ici.') end
    local p = ZEX.GetPlayer(src)
    local n = Tabac.Whole(data.count, 1, S.each)
    if not n then return Tabac.Fail(('Entre 1 et %d paquets.'):format(S.each)) end
    if n > left(p) then return Tabac.Fail('Il n\'en a plus autant pour vous.') end
    if not p.canCarryItem(S.item, n) then return Tabac.Fail('Vous n\'avez pas la place.') end
    local total = n * S.price
    if (p.getAccountMoney('money') or 0) < total or not p.removeAccountMoney('money', total, 'Contrebande') then return Tabac.Fail('Il ne prend que du liquide.') end
    if not p.addItem(S.item, n) then
        p.addAccountMoney('money', total, 'Contrebande')
        return Tabac.Fail('Vous n\'avez pas la place.')
    end
    packs, bought[p.characterId] = packs - n, (bought[p.characterId] or 0) + n
    return Tabac.Done(('%d paquets pour %s.'):format(n, Tabac.Money(total)), smugglerUi(p, point))
end

-- L'agent dépose tout ce qu'il a saisi ; la prime va à son service.
function A.seize(src, data)
    local p = ZEX.GetPlayer(src)
    local job, force = p.job, false
    for _, name in ipairs(Config.Forces) do if job and job.name == name then force = true end end
    if not force or job.duty ~= true then return Tabac.Fail('Réservé aux forces de l\'ordre en service.') end
    if not Tabac.Point(src, data.point, { saisie = true }) then return Tabac.Fail('Approchez-vous du dépôt.') end
    local n = p.getItemCount(S.item)
    if n == 0 then return Tabac.Fail('Vous n\'avez aucune contrebande à déposer.') end
    if not p.removeItem(S.item, n) then return Tabac.Fail('Le dépôt n\'a pas marché.') end
    local bonus = n * S.bonus
    if not ZEX.AddSocietyMoney(job.name, bonus, 'saisie de tabac') then p.addAccountMoney('bank', bonus, 'Saisie de tabac') end
    return Tabac.Done(('%d paquets déposés. Prime du service : %s.'):format(n, Tabac.Money(bonus)))
end

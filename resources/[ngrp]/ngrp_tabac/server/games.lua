-- Les jeux : tickets à gratter, loto du soir et gains à encaisser. Le gain est tiré ici, jamais par l'écran du joueur.
local A = Tabac.Actions

-- Les gains à encaisser au comptoir : gardés en base pour le personnage, présent ou non.
local function owe(characterId, game, amount)
    MySQL.insert('INSERT INTO ngrp_tabac_wins (character_id, game, amount) VALUES (?, ?, ?)', { characterId, game, amount })
end

function Tabac.Owed(p)
    return tonumber(MySQL.scalar.await('SELECT COALESCE(SUM(amount), 0) FROM ngrp_tabac_wins WHERE character_id = ?', { p.characterId })) or 0
end

function A.cash(src, data)
    local point = Tabac.Counter(src, data)
    if not point then return Tabac.Fail('Approchez-vous du comptoir.') end
    if Tabac.Closed() then return Tabac.Fail('Le comptoir est fermé.') end
    local p = ZEX.GetPlayer(src)
    local rows = MySQL.query.await('SELECT id, amount FROM ngrp_tabac_wins WHERE character_id = ?', { p.characterId }) or {}
    local total = 0
    for _, row in ipairs(rows) do
        -- La ligne part d'abord : un gain n'est payé qu'une fois.
        if (MySQL.update.await('DELETE FROM ngrp_tabac_wins WHERE id = ?', { row.id }) or 0) == 1 then total = total + row.amount end
    end
    if total == 0 then return Tabac.Fail('Vous n\'avez aucun gain à encaisser.') end
    local bank = total >= Config.CashFrom
    p.addAccountMoney(bank and 'bank' or 'money', total, 'Gains du tabac')
    Tabac.Log(Tabac.Name(src), 'gain', 'Gains encaissés : ' .. Tabac.Money(total))
    return Tabac.Done(('%s %s.'):format(Tabac.Money(total), bank and 'versés en banque' or 'en liquide'), Tabac.ShopUi(src, point))
end

-- Les tickets à gratter ---------------------------------------------------------------------------------
local scratching = {}   -- joueur → { game, prize, characterId }

local function roll(game)
    local r, sum = math.random(), 0
    for _, lot in ipairs(game.lots) do
        sum = sum + 1 / lot[2]
        if r < sum then return lot[1] end
    end
    return 0
end

local function settle(src, left)
    local t = scratching[src]
    if not t then return end
    scratching[src] = nil
    if t.prize == 0 then return end
    local game = Config.Scratch.games[t.game]
    if t.prize >= Config.Scratch.announce then Tabac.TellAll(('Un joueur vient de gagner %s au %s !'):format(Tabac.Money(t.prize), game.label)) end
    local p = not left and ZEX.GetPlayer(src)
    if p and t.prize <= Config.Scratch.instant and p.addAccountMoney('money', t.prize, 'Jeu à gratter') then
        return ZEX.Notify(src, ('Vous avez gagné %s !'):format(Tabac.Money(t.prize)), 'success')
    end
    owe(t.characterId, game.label, t.prize)
    if p then ZEX.Notify(src, ('%s gagnés ! À encaisser au comptoir du tabac.'):format(Tabac.Money(t.prize)), 'success') end
end

for item, game in pairs(Config.Scratch.games) do
    ZEX.RegisterUsableItem(item, function(src, o)
        local p = ZEX.GetPlayer(src)
        if not p or not Tabac.Ready then return end
        if not Tabac.Free(src) then return ZEX.Notify(src, 'Impossible pour le moment.', 'error') end
        if scratching[src] then return ZEX.Notify(src, 'Finissez d\'abord votre ticket.', 'error') end
        if not p.removeItem(item, 1, o.slot) then return end
        local t = { game = item, prize = roll(game), characterId = p.characterId }
        scratching[src] = t
        local amounts = {}
        for i, lot in ipairs(game.lots) do amounts[i] = lot[1] end
        TriggerClientEvent('ngrp_tabac:show', src, { type = 'scratch', title = game.label, colour = game.colour, prize = t.prize, amounts = amounts, instant = Config.Scratch.instant })
        SetTimeout(Config.Scratch.seconds * 1000, function() if scratching[src] == t then settle(src) end end)
    end)
end

RegisterNetEvent('ngrp_tabac:scratched', function() settle(source) end, { debit = 2 })

-- Le loto -------------------------------------------------------------------------------------------------
local L = Config.Loto
local state = { jackpot = L.start }   -- jackpot, day (dernier tirage), last { numbers, text }
local grids, mine = {}, {}            -- grilles en jeu { characterId, numbers } ; personnage → nombre de grilles

local function saveState()
    MySQL.update('INSERT INTO ngrp_tabac_data (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { 'loto', json.encode(state) })
end

local function today() return os.date('%Y-%m-%d') end
local function drawTime()
    local t = os.date('*t')
    t.hour, t.min, t.sec = L.hour, L.minute, 0
    return os.time(t)
end
local function when()
    return ('%s à %02d h %02d'):format((state.day == today() or os.time() >= drawTime()) and 'demain' or 'ce soir', L.hour, L.minute)
end

local function flash()
    local all, l = {}, {}
    for i = 1, L.numbers do all[i] = i end
    for i = 1, L.picks do
        local j = math.random(i, L.numbers)
        all[i], all[j] = all[j], all[i]
        l[i] = all[i]
    end
    table.sort(l)
    return l
end

-- Les numéros du joueur : triés et tous différents, ou nil.
local function numbers(chosen)
    if type(chosen) ~= 'table' then return nil end
    local l, seen = {}, {}
    for i = 1, L.picks do
        local n = Tabac.Whole(chosen[i], 1, L.numbers)
        if not n or seen[n] then return nil end
        seen[n], l[i] = true, n
    end
    table.sort(l)
    return l
end

local function draw()
    state.day = today()
    if #grids == 0 then return saveState() end
    local out, hit = flash(), {}
    for _, n in ipairs(out) do hit[n] = true end
    local by = {}
    for _, g in ipairs(grids) do
        local good = 0
        for _, n in ipairs(g.numbers) do if hit[n] then good = good + 1 end end
        by[good] = by[good] or {}
        table.insert(by[good], g)
    end
    local top, pot = by[L.picks] or {}, state.jackpot
    for good, list in pairs(by) do
        local amount = good == L.picks and math.floor(pot / #list) or L.prizes[good]
        for _, g in ipairs(amount and list or {}) do
            owe(g.characterId, 'Loto', amount)
            local p = ZEX.GetPlayerByCharacterId(g.characterId)
            if p then ZEX.Notify(p.source, ('Loto : %d bons numéros, %s à encaisser.'):format(good, Tabac.Money(amount)), 'success') end
        end
    end
    local text = #top > 0 and ('Cagnotte de %s gagnée !'):format(Tabac.Money(pot)) or ('Cagnotte : %s.'):format(Tabac.Money(pot))
    if #top > 0 then state.jackpot = L.start end
    state.last = { numbers = out, text = text }
    grids, mine = {}, {}
    MySQL.update('DELETE FROM ngrp_tabac_loto')
    saveState()
    Tabac.TellAll(('Loto : %s. %s'):format(table.concat(out, ' - '), text))
end

Tabac.Ticks[#Tabac.Ticks + 1] = function()
    if state.day ~= today() and os.time() >= drawTime() then draw() end
end

-- Pour le comptoir : la cagnotte, le prochain tirage, mes grilles et le dernier résultat.
function Tabac.LotoUi(p)
    local l = {}
    if mine[p.characterId] then
        for _, g in ipairs(grids) do if g.characterId == p.characterId then l[#l + 1] = table.concat(g.numbers, ' - ') end end
    end
    return { jackpot = state.jackpot, draw = when(), mine = l, last = state.last and { numbers = table.concat(state.last.numbers, ' - '), text = state.last.text } or nil }
end

-- La grille n'est retirée qu'à la validation.
ZEX.RegisterUsableItem(L.item, function(src)
    local p = ZEX.GetPlayer(src)
    if not p or not Tabac.Ready then return end
    if not Tabac.Free(src) then return ZEX.Notify(src, 'Impossible pour le moment.', 'error') end
    if (mine[p.characterId] or 0) >= L.max then return ZEX.Notify(src, ('%d grilles au plus par tirage.'):format(L.max), 'error') end
    TriggerClientEvent('ngrp_tabac:show', src, { type = 'loto', numbers = L.numbers, picks = L.picks, jackpot = state.jackpot, draw = when(), prizes = { two = L.prizes[2], three = L.prizes[3] } })
end)

function A.loto(src, data)
    local p = ZEX.GetPlayer(src)
    if not Tabac.Free(src) then return Tabac.Fail('Impossible pour le moment.') end
    local l = data.flash == true and flash() or numbers(data.numbers)
    if not l then return Tabac.Fail(('Cochez %d numéros.'):format(L.picks)) end
    if (mine[p.characterId] or 0) >= L.max then return Tabac.Fail(('%d grilles au plus par tirage.'):format(L.max)) end
    if not p.removeItem(L.item, 1) then return Tabac.Fail('Vous n\'avez plus de grille.') end
    grids[#grids + 1] = { characterId = p.characterId, numbers = l }
    mine[p.characterId] = (mine[p.characterId] or 0) + 1
    state.jackpot = state.jackpot + L.each
    MySQL.insert('INSERT INTO ngrp_tabac_loto (character_id, numbers) VALUES (?, ?)', { p.characterId, table.concat(l, ',') })
    saveState()
    return Tabac.Done(('%s : tirage %s.'):format(table.concat(l, ' - '), when()))
end

AddEventHandler('playerDropped', function() settle(source, true) end)

Tabac.Loads[#Tabac.Loads + 1] = function()
    local raw = MySQL.scalar.await('SELECT v FROM ngrp_tabac_data WHERE k = ?', { 'loto' })
    local ok, saved = pcall(json.decode, raw or '')
    if ok and type(saved) == 'table' then
        state.jackpot, state.day = math.max(L.start, math.floor(tonumber(saved.jackpot) or 0)), saved.day
        if type(saved.last) == 'table' and type(saved.last.numbers) == 'table' then state.last = saved.last end
    end
    for _, row in ipairs(MySQL.query.await('SELECT character_id, numbers FROM ngrp_tabac_loto') or {}) do
        local l = {}
        for n in tostring(row.numbers):gmatch('%d+') do l[#l + 1] = math.tointeger(tonumber(n)) end
        grids[#grids + 1] = { characterId = row.character_id, numbers = l }
        mine[row.character_id] = (mine[row.character_id] or 0) + 1
    end
end

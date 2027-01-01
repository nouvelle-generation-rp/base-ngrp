-- Appels vocaux : la voix passe par zex_proximity (canal fermé, ouvert par le serveur).

local calls = {}   -- [src] = { peer, channel, state = 'ringing'|'outgoing'|'active', id }
local nextChannel = 1000

local function voice(src, channel)
    if GetResourceState('zex_proximity') ~= 'started' then return end
    pcall(function() exports.zex_proximity:setPlayerCall(src, channel) end)
end

local function tell(src, state, extra)
    extra = extra or {}
    extra.state = state
    TriggerClientEvent('ngrp_phone:state', src, extra)
end

local function hangup(src, reason)
    local call = calls[src]
    if not call then return end
    local peer = call.peer
    calls[src] = nil
    voice(src, 0)
    tell(src, 'ended', { reason = reason })
    if calls[peer] and calls[peer].peer == src then
        calls[peer] = nil
        voice(peer, 0)
        tell(peer, 'ended', { reason = reason })
    end
end

Phone.api['call.start'] = function(p, data)
    local src = p.source
    local me, number = Phone.NumberOf(p.characterId), Phone.Number(data.number)
    local owner = number and number ~= me and Phone.Owner(number)
    if not owner then return { ok = false, error = 'Numéro non attribué' } end
    local target = ZEX.GetPlayerByCharacterId(owner)
    if not target then return { ok = false, error = 'Correspondant indisponible' } end
    local peer = target.source
    if calls[src] or calls[peer] then return { ok = false, error = 'Ligne occupée' } end

    nextChannel = nextChannel + 1
    -- réservé avant toute attente : deux appels en même temps ne se croisent pas
    local mine = { peer = peer, channel = nextChannel, state = 'outgoing' }
    local theirs = { peer = src, channel = nextChannel, state = 'ringing' }
    calls[src], calls[peer] = mine, theirs
    mine.id = MySQL.insert.await('INSERT INTO ngrp_phone_calls (from_number, to_number) VALUES (?, ?)', { me, number })
    theirs.id = mine.id
    if calls[src] ~= mine then return { ok = false } end

    tell(src, 'outgoing', { number = number, name = Phone.NameFor(p.characterId, number) })
    tell(peer, 'ringing', { number = me, name = Phone.NameFor(owner, me) })
    SetTimeout(Config.RingSeconds * 1000, function()
        if calls[src] == mine and mine.state == 'outgoing' then hangup(src, 'Pas de réponse') end
    end)
    return { ok = true }
end

Phone.api['call.answer'] = function(p)
    local src = p.source
    local call = calls[src]
    if not call or call.state ~= 'ringing' or not calls[call.peer] then return { ok = false } end
    call.state, calls[call.peer].state = 'active', 'active'
    voice(src, call.channel)
    voice(call.peer, call.channel)
    tell(src, 'active')
    tell(call.peer, 'active')
    MySQL.update('UPDATE ngrp_phone_calls SET answered = 1 WHERE id = ?', { call.id })
    return { ok = true }
end

Phone.api['call.end'] = function(p)
    hangup(p.source, 'Appel terminé')
    return { ok = true }
end

AddEventHandler('playerDropped', function() hangup(source, 'Correspondant déconnecté') end)
AddEventHandler('zex:characterSwitched', function(src) hangup(src, 'Appel terminé') end)
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(calls) do voice(src, 0) end
end)

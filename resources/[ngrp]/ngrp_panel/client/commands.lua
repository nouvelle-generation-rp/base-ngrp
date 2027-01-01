-- Commandes côté client (celles qui ont besoin du jeu : panel, marqueur, véhicule…)

local C = Config.Commands

local function command(name, fn)
    if not name or name == '' then return end
    RegisterCommand(name, function(_, args, raw) fn(args, raw) end, false)
end

local function result(r, okText)
    if r.ok then
        if okText then AA.Notify(okText, 'success') end
    else
        AA.Notify(AA.ErrorText(r.error), 'error')
    end
end

command(C.panel, function() AA.OpenPanel('panel') end)
command(C.quickMenu, function() AA.OpenPanel('quick') end)
command(C.report, function() AA.OpenPanel('report') end)

command(C.sentence, function()
    local r = AA.Rpc('jail.mine', {})
    if r.ok and r.data and r.data.jailed then
        AA.Notify(('Il te reste %d minute(s) de prison. Raison : %s'):format(math.ceil(r.data.remaining / 60), r.data.reason or '—'), 'inform', 'Prison', 8000)
    else
        AA.Notify('Tu n\'es pas en prison.', 'inform', 'Prison')
    end
end)

command(C.tpm, function()
    local blip = GetFirstBlipInfoId(8)
    if not DoesBlipExist(blip) then return AA.Notify(AA.ErrorText('no_waypoint'), 'error') end
    local c = GetBlipInfoIdCoord(blip)
    result(AA.Rpc('self.teleport', { kind = 'waypoint', x = c.x, y = c.y }))
end)

command(C.noclip, function() StaffTools.Toggle('noclip') end)

command(C.car, function(args)
    local model = tostring(args[1] or ''):lower()
    if model == '' then return AA.Notify(('/%s modèle'):format(C.car), 'inform') end
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return AA.Notify(AA.ErrorText('invalid_model'), 'error') end
    local r = AA.Rpc('vehicle.spawn', { model = model })
    if not r.ok then return result(r) end
    result(Vehicle.Spawn(model))
end)

command(C.dv, function() result(Vehicle.Delete()) end)
command(C.fix, function() result(Vehicle.Local('repair'), 'Véhicule réparé.') end)
command(C.coords, function() StaffTools.Toggle('coords') end)

-- Suggestions du chat : celles du staff seulement pour le staff
TriggerEvent('chat:addSuggestion', '/' .. (C.report or 'report'), 'Contacter le staff')
if C.sentence then TriggerEvent('chat:addSuggestion', '/' .. C.sentence, 'Temps de prison restant') end

local suggested = false
function AA.AddStaffSuggestions()
    if suggested then return end
    suggested = true
    local list = {
        { C.panel, 'Ouvrir le panel staff' }, { C.quickMenu, 'Menu rapide staff' },
        { C.tp, 'TP sur un joueur ou des coordonnées', { { name = 'id', help = 'ID ou x y z' } } },
        { C.bring, 'Amener un joueur', { { name = 'id', help = 'ID du joueur' } } },
        { C.back, 'Retour à la position d\'avant le TP', { { name = 'id', help = 'ID (facultatif)' } } },
        { C.tpm, 'TP sur le marqueur' }, { C.noclip, 'Noclip' },
        { C.spectate, 'Observer un joueur', { { name = 'id', help = 'ID du joueur' } } },
        { C.staff, 'Staff en ligne' }, { C.staffChat, 'Chat staff', { { name = 'message', help = 'Message' } } },
        { C.revive, 'Réanimer', { { name = 'id', help = 'ID (facultatif)' } } },
        { C.heal, 'Soigner', { { name = 'id', help = 'ID (facultatif)' } } },
        { C.kick, 'Expulser', { { name = 'id', help = 'ID' }, { name = 'raison', help = 'Raison' } } },
        { C.ban, 'Bannir', { { name = 'id', help = 'ID' }, { name = 'durée', help = '2h, 3j, 1j12h, perm' }, { name = 'raison', help = 'Raison' } } },
        { C.warn, 'Avertir', { { name = 'id', help = 'ID' }, { name = 'raison', help = 'Raison' } } },
        { C.jail, 'Prison', { { name = 'id', help = 'ID' }, { name = 'minutes', help = 'Durée' }, { name = 'raison', help = 'Raison' } } },
        { C.unjail, 'Sortir de prison', { { name = 'id', help = 'ID' } } },
        { C.announce, 'Annonce serveur', { { name = 'message', help = 'Message' } } },
        { C.car, 'Sortir un véhicule', { { name = 'modèle', help = 'Nom du modèle' } } },
        { C.dv, 'Supprimer le véhicule proche' }, { C.fix, 'Réparer ton véhicule' },
        { Config.StaffOutfit and Config.StaffOutfit.enabled ~= false and Config.StaffOutfit.command, 'Mettre / retirer ta tenue staff' },
    }
    for _, s in ipairs(list) do
        if s[1] then TriggerEvent('chat:addSuggestion', '/' .. s[1], s[2], s[3] or {}) end
    end
end

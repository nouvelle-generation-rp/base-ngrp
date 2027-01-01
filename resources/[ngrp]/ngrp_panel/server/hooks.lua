-- Branchements avec tes autres scripts (modifiable)

--- Évite que l'anticheat sanctionne un TP / noclip du staff. Appelée avant chaque téléportation
--- faite par le panel (10 s) et à l'activation du noclip / godmode / invisible (1 h).
function AAAdmin.AnticheatBypass(src, seconds)
    if GetResourceState('WaveShield') == 'started' then
        local ok, err = pcall(function() exports['WaveShield']:tempBypass(src, seconds) end)
        if not ok then print(('^3[aa_admin] WaveShield tempBypass : %s^0'):format(tostring(err))) end
    end
end

-- Événements émis par aa_admin (à écouter depuis tes scripts serveur) :
--   AddEventHandler('aa_admin:playerBanned', function(ban) end)    -- ban = { id, identifier, name, reason, permanent, expires, ids, tokens }
--   AddEventHandler('aa_admin:playerUnbanned', function(data) end) -- data = { id, identifier }
--   AddEventHandler('aa_admin:playerBanDeleted', function(data) end) -- data = { id, identifier }

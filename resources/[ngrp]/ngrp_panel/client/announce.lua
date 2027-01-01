-- Annonces staff (notification ox_lib ou bannière en haut de l'écran)

RegisterNetEvent('aa_admin:showAnnounce', function(prefix, message, style, staffName)
    prefix = tostring(prefix or Config.Announce.prefix)
    message = tostring(message or '')
    if style == 'banner' then
        SendNUIMessage({ action = 'announce', title = prefix, message = message, duration = Config.Announce.duration or 12000 })
        PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', false)
        return
    end
    AA.Notify(message, 'info', prefix, tonumber(Config.Announce.duration) or 12000, staffName and { { label = 'Par', value = staffName } } or nil)
end)

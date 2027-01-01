-- Démarrage : tables, permissions, bans, reports, puis joueurs déjà connectés

MySQL.ready(function()
    local started = GetGameTimer()

    local okInstall, err = pcall(AAAdmin.DB.Install)
    if not okInstall then print(('^1[aa_admin] Installation SQL : %s^0'):format(tostring(err))) end

    local waited = 0
    while not AAAdmin.GetESX() and waited < 100 do
        Wait(200)
        waited = waited + 1
    end
    if not AAAdmin.GetESX() then
        print('^1[aa_admin] ESX introuvable : es_extended doit démarrer avant Aa_admin.^0')
        return
    end

    AAAdmin.RefreshJobs()
    local okGroups, errGroups = pcall(AAAdmin.LoadGroups)
    if not okGroups then print(('^1[aa_admin] Grades : %s^0'):format(tostring(errGroups))) end
    pcall(AAAdmin.LoadOverrides)
    local okOutfits, errOutfits = pcall(AAAdmin.LoadOutfits)
    if not okOutfits then print(('^1[aa_admin] Tenues staff : %s^0'):format(tostring(errOutfits))) end
    pcall(AAAdmin.LoadBans)
    pcall(AAAdmin.LoadReports)
    pcall(AAAdmin.LoadHandling)

    AAAdmin.Ready = true
    AAAdmin.SeedPlayers()
    AAAdmin.PurgeLogs()

    print(('^2[aa_admin] Prêt en %d ms (%d joueur(s) chargé(s)).^0'):format(GetGameTimer() - started, #GetPlayers()))
end)

CreateThread(function()
    while true do
        Wait(6 * 3600 * 1000)
        AAAdmin.PurgeLogs()
    end
end)

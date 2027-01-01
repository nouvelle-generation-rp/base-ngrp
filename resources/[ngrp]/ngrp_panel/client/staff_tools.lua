-- Outils staff : noclip (à pied et en véhicule), godmode, invisible, noms des joueurs, visions,
-- pouvoirs, coordonnées. Une seule boucle par image, lancée seulement quand un outil la demande.

StaffTools = {}

local active = {}
local PERMS = {
    noclip = 'self_noclip', godmode = 'self_godmode', invisible = 'self_invisible', tags = 'staff_player_tags',
    blips = 'self_blips', nightvision = 'self_vision', thermal = 'self_vision', superjump = 'self_powers',
    fastrun = 'self_powers', stamina = 'self_powers', coords = 'self_coords',
}
local LABELS = {
    noclip = 'Noclip', godmode = 'Godmode', invisible = 'Invisible', tags = 'Noms des joueurs', blips = 'Blips joueurs',
    nightvision = 'Vision nocturne', thermal = 'Vision thermique', superjump = 'Super saut', fastrun = 'Course rapide',
    stamina = 'Endurance infinie', coords = 'Coordonnées',
}

local noclipSpeed = Config.Noclip.baseSpeed or 0.85
local noclipEntity = nil
local hiddenVehicle = nil
local isHidden = false
local tagData, tagDataAt = {}, 0
local loopRunning, keepRunning, tagsPolling = false, false, false
-- Transparence avec laquelle TU te vois quand tu es invisible (les autres ne te voient pas du tout).
-- 0 = tu ne te vois pas non plus.
local SELF_ALPHA = math.floor(tonumber(Config.Noclip.selfAlpha) or 51)

function StaffTools.States()
    local states = {}
    for tool in pairs(PERMS) do states[tool] = active[tool] == true end
    return states
end

local function push()
    SendNUIMessage({ action = 'tools', tools = StaffTools.States() })
end

-- Invisibilité ------------------------------------------------------------------------------

local function wantHidden()
    return active.noclip == true or active.invisible == true
end

local function noclipTarget(ped)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then return veh end
    return ped
end

--- Rendu invisible pour les autres, fantôme transparent pour soi
local function hideEntity(entity)
    SetEntityVisible(entity, false, false)
    if SELF_ALPHA > 0 then SetEntityAlpha(entity, SELF_ALPHA, false) end
end

local function showEntity(entity)
    if entity and entity ~= 0 and DoesEntityExist(entity) then
        SetEntityVisible(entity, true, false)
        ResetEntityAlpha(entity)
    end
end

--- État d'invisibilité (à l'activation, puis chaque seconde : d'autres scripts peuvent le retirer)
local function applyHidden(ped)
    local hidden = wantHidden()
    local veh = active.noclip and noclipEntity ~= ped and noclipEntity or nil
    if hidden then
        hideEntity(ped)
        SetPedCurrentWeaponVisible(ped, false, true, false, false)
        if hiddenVehicle and hiddenVehicle ~= veh then
            showEntity(hiddenVehicle)
            hiddenVehicle = nil
        end
        if veh and DoesEntityExist(veh) then
            hideEntity(veh)
            hiddenVehicle = veh
        end
    elseif isHidden then
        showEntity(ped)
        SetPedCurrentWeaponVisible(ped, true, false, false, false)
        if hiddenVehicle then showEntity(hiddenVehicle) end
        hiddenVehicle = nil
    end
    if hidden ~= isHidden then
        SetEveryoneIgnorePlayer(PlayerId(), hidden)
        SetPoliceIgnorePlayer(PlayerId(), hidden)
    end
    isHidden = hidden
end

--- À chaque image : se voir soi-même en transparence. L'invisibilité elle-même est posée par applyHidden, chaque seconde.
local function hiddenFrame()
    SetLocalPlayerVisibleLocally(true)
    if hiddenVehicle then SetEntityLocallyVisible(hiddenVehicle) end
end

local function applyGod(ped)
    local on = active.godmode or active.noclip
    SetEntityInvincible(ped, on == true)
    SetPlayerInvincible(PlayerId(), on == true)
    SetEntityCanBeDamaged(ped, not on)
end

-- Noclip ------------------------------------------------------------------------------------

local function startNoclip()
    local ped = PlayerPedId()
    noclipEntity = noclipTarget(ped)
    noclipSpeed = Config.Noclip.baseSpeed or 0.85
    SetEntityCollision(noclipEntity, false, false)
    FreezeEntityPosition(noclipEntity, true)
end

local function stopNoclip()
    local ped = PlayerPedId()
    local entity = noclipEntity and DoesEntityExist(noclipEntity) and noclipEntity or noclipTarget(ped)
    noclipEntity = nil
    FreezeEntityPosition(entity, LocalPlayer.state.aa_frozen == true)
    SetEntityCollision(entity, true, true)
    local c = GetEntityCoords(entity)
    local found, groundZ = GetGroundZFor_3dCoord(c.x, c.y, c.z + 1.0, false)
    if found and c.z - groundZ < 4.0 and c.z - groundZ > -1.0 then
        SetEntityCoordsNoOffset(entity, c.x, c.y, groundZ, false, false, false)
    end
    if entity ~= ped then SetVehicleOnGroundProperly(entity) end
end

local function apply(tool, on)
    local ped = PlayerPedId()
    if tool == 'noclip' then
        if on then startNoclip() else stopNoclip() end
        applyHidden(ped)
        applyGod(ped)
    elseif tool == 'godmode' then
        applyGod(ped)
    elseif tool == 'invisible' then
        applyHidden(ped)
    elseif tool == 'nightvision' then
        SetNightvision(on)
    elseif tool == 'thermal' then
        SetSeethrough(on)
    elseif tool == 'fastrun' then
        SetRunSprintMultiplierForPlayer(PlayerId(), on and 1.49 or 1.0)
        SetSwimMultiplierForPlayer(PlayerId(), on and 1.49 or 1.0)
    elseif tool == 'coords' and not on then
        SendNUIMessage({ action = 'coordsText' })
    end
end

local UP, DOWN = { 22, 44, 76 }, { 36, 38, 86 }

local function anyPress(list)
    for i = 1, #list do
        if IsDisabledControlPressed(0, list[i]) or IsControlPressed(0, list[i]) then return true end
    end
    return false
end

local targetAt = 0
local function noclipFrame(ped)
    -- Monté ou descendu d'un véhicule : regardé quatre fois par seconde.
    local entity, now = noclipEntity, GetGameTimer()
    if not entity or now - targetAt > 250 then
        targetAt = now
        entity = noclipTarget(ped)
    end
    if entity ~= noclipEntity then
        -- entrée / sortie d'un véhicule pendant le noclip
        if noclipEntity and DoesEntityExist(noclipEntity) then
            FreezeEntityPosition(noclipEntity, false)
            SetEntityCollision(noclipEntity, true, true)
        end
        noclipEntity = entity
        SetEntityCollision(entity, false, false)
        FreezeEntityPosition(entity, true)
        applyHidden(ped)
    end

    DisableControlAction(0, 14, true)
    DisableControlAction(0, 15, true)
    DisableControlAction(0, 16, true)
    DisableControlAction(0, 17, true)
    DisableControlAction(0, 85, true)
    DisableControlAction(0, 99, true)
    DisableControlAction(0, 100, true)

    local cfg = Config.Noclip
    if IsDisabledControlJustPressed(0, 15) or IsDisabledControlJustPressed(0, 99) then
        noclipSpeed = math.min(cfg.maxSpeed or 12.0, noclipSpeed + (cfg.scrollStep or 0.2))
    elseif IsDisabledControlJustPressed(0, 14) or IsDisabledControlJustPressed(0, 100) then
        noclipSpeed = math.max(cfg.minSpeed or 0.15, noclipSpeed - (cfg.scrollStep or 0.2))
    end

    local speed = noclipSpeed
    if IsControlPressed(0, 21) then speed = speed * (cfg.fastMultiplier or 4.0)
    elseif IsControlPressed(0, 19) then speed = speed * (cfg.slowMultiplier or 0.2) end
    speed = speed * GetFrameTime() * 60.0

    local rot = GetGameplayCamRot(2)
    local heading, pitch = math.rad(rot.z), math.rad(rot.x)
    local cosPitch = math.cos(pitch)
    local fx, fy, fz = -math.sin(heading) * cosPitch, math.cos(heading) * cosPitch, math.sin(pitch)
    local rx, ry = math.cos(heading), math.sin(heading)
    local pos = GetEntityCoords(entity)
    local x, y, z = pos.x, pos.y, pos.z

    if IsControlPressed(0, 32) or IsControlPressed(0, 71) then x, y, z = x + fx * speed, y + fy * speed, z + fz * speed end
    if IsControlPressed(0, 33) or IsControlPressed(0, 72) then x, y, z = x - fx * speed, y - fy * speed, z - fz * speed end
    if IsControlPressed(0, 34) or IsControlPressed(0, 63) then x, y = x - rx * speed, y - ry * speed end
    if IsControlPressed(0, 35) or IsControlPressed(0, 64) then x, y = x + rx * speed, y + ry * speed end
    if anyPress(UP) then z = z + speed end
    if anyPress(DOWN) then z = z - speed end

    if x ~= pos.x or y ~= pos.y or z ~= pos.z then SetEntityCoordsNoOffset(entity, x, y, z, true, true, true) end
    SetEntityHeading(entity, rot.z)
end

-- Noms au-dessus des joueurs ------------------------------------------------------------------
-- La liste (qui, quel texte, santé) est recalculée 4 fois par seconde ; à chaque image on ne fait
-- que dessiner les joueurs déjà retenus.

local tagList, tagListAt = {}, 0

local function refreshTags(myPed)
    local cfg = Config.PlayerTags
    local me = PlayerId()
    local myPos = GetEntityCoords(myPed)
    local maxDist = cfg.maxDistance or 80.0
    local list = {}
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= me or cfg.showSelf then
            local ped = GetPlayerPed(player)
            if ped ~= 0 then
                local dist = #(myPos - GetEntityCoords(ped))
                if dist <= maxDist then
                    local sid = GetPlayerServerId(player)
                    local info = tagData[tostring(sid)]
                    local label = ('%s[%d]~s~ %s'):format(info and info.s and '~b~' or '~y~', sid, info and info.n or GetPlayerName(player) or '?')
                    if cfg.showJob ~= false and info and info.j and info.j ~= '' then label = label .. '\n~c~' .. info.j end
                    local entry = { ped = ped, label = label, scale = math.max(0.25, 0.42 - dist * 0.002) }
                    if dist < 40.0 then
                        local maxHealth = math.max(GetEntityMaxHealth(ped), 101)
                        entry.health = cfg.showHealthBar ~= false and math.max(0.0, math.min(1.0, (GetEntityHealth(ped) - 100) / (maxHealth - 100))) or nil
                        local armor = GetPedArmour(ped)
                        entry.armor = cfg.showArmorBar ~= false and armor > 0 and math.min(1.0, armor / 100.0) or nil
                    end
                    list[#list + 1] = entry
                end
            end
        end
    end
    tagList = list
end

local function bar(sx, sy, pct, r, g, b)
    DrawRect(sx, sy, 0.04, 0.005, 0, 0, 0, 170)
    if pct > 0.01 then DrawRect(sx - 0.02 + 0.02 * pct, sy, 0.04 * pct, 0.005, r, g, b, 220) end
end

local function tagsFrame(myPed)
    local now = GetGameTimer()
    if now - tagListAt > 250 then
        tagListAt = now
        refreshTags(myPed)
    end
    for i = 1, #tagList do
        local t = tagList[i]
        local pos = GetEntityCoords(t.ped)
        local onScreen, sx, sy = World3dToScreen2d(pos.x, pos.y, pos.z + 1.05)
        if onScreen then
            SetTextScale(t.scale, t.scale)
            SetTextFont(4)
            SetTextColour(255, 255, 255, 235)
            SetTextOutline()
            SetTextCentre(true)
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(t.label)
            EndTextCommandDisplayText(sx, sy)
            if t.health then bar(sx, sy - 0.012, t.health, 34, 197, 94) end
            if t.armor then bar(sx, sy - 0.019, t.armor, 59, 130, 246) end
        end
    end
end

-- Coordonnées à l'écran : la page les affiche, on ne lui parle que si elles changent -----------

local coordsText, coordsAt = '', 0

local function showCoords(ped)
    local now = GetGameTimer()
    if now - coordsAt < 200 then return end
    coordsAt = now
    local c = GetEntityCoords(ped)
    local text = ('X %.2f   Y %.2f   Z %.2f   H %.1f'):format(c.x, c.y, c.z, GetEntityHeading(ped))
    if text == coordsText then return end
    coordsText = text
    SendNUIMessage({ action = 'coordsText', text = text })
end

-- Boucles -----------------------------------------------------------------------------------

local function needsLoop()
    return active.noclip or active.invisible or active.tags or active.coords or active.superjump or active.stamina
end

-- Vrai seulement si quelque chose doit être refait à chaque image. Sinon la boucle passe cinq fois par seconde.
local function needsFrame()
    return active.noclip or active.superjump or (isHidden and SELF_ALPHA > 0) or (active.tags and #tagList > 0)
end

local function ensureLoop()
    if not loopRunning and needsLoop() then
        loopRunning = true
        CreateThread(function()
            local staminaAt = 0
            while needsLoop() do
                local ped = PlayerPedId()
                if active.noclip then noclipFrame(ped) end
                if isHidden and SELF_ALPHA > 0 then hiddenFrame() end
                if active.tags then tagsFrame(ped) end
                if active.coords then showCoords(ped) end
                if active.superjump then SetSuperJumpThisFrame(PlayerId()) end
                if active.stamina and GetGameTimer() - staminaAt > 500 then
                    staminaAt = GetGameTimer()
                    RestorePlayerStamina(PlayerId(), 1.0)
                end
                Wait(needsFrame() and 0 or 200)
            end
            loopRunning = false
            tagList = {}
        end)
    end

    -- Noms RP / métiers : rafraîchis toutes les 10 s tant que les noms sont affichés
    if active.tags and not tagsPolling then
        tagsPolling = true
        CreateThread(function()
            while active.tags do
                if GetGameTimer() - tagDataAt >= 10000 then
                    tagDataAt = GetGameTimer()
                    local r = AA.Rpc('tags.data', {})
                    if r.ok and type(r.data) == 'table' then tagData = r.data end
                end
                Wait(1000)
            end
            tagsPolling = false
        end)
    end

    -- Godmode / invisibilité réappliqués chaque seconde (d'autres scripts peuvent les retirer)
    if not keepRunning and (active.godmode or wantHidden()) then
        keepRunning = true
        CreateThread(function()
            while active.godmode or wantHidden() do
                Wait(1000)
                local ped = PlayerPedId()
                if active.godmode or active.noclip then applyGod(ped) end
                if wantHidden() then applyHidden(ped) end
            end
            keepRunning = false
        end)
    end
end

-- API ---------------------------------------------------------------------------------------

--- Active / désactive un outil. Doit être appelé depuis un thread (attend le serveur).
function StaffTools.Set(tool, enabled)
    local perm = PERMS[tool]
    if not perm then return { ok = false, error = 'invalid' } end
    enabled = enabled == true
    if (active[tool] == true) == enabled then return { ok = true, state = enabled } end

    if enabled then
        if not AA.Can(perm) then
            return { ok = false, error = AA.Has(perm) and 'off_duty' or 'no_permission' }
        end
        local r = tool == 'blips' and AA.Rpc('blips.toggle', { enabled = true }) or AA.Rpc('self.tool', { tool = tool, enabled = true })
        if not r.ok then return r end
        if tool == 'thermal' and active.nightvision then active.nightvision = nil apply('nightvision', false) end
        if tool == 'nightvision' and active.thermal then active.thermal = nil apply('thermal', false) end
    else
        CreateThread(function()
            if tool == 'blips' then AA.Rpc('blips.toggle', { enabled = false })
            else AA.Rpc('self.tool', { tool = tool, enabled = false }) end
        end)
    end

    active[tool] = enabled or nil
    apply(tool, enabled)
    if tool == 'blips' and not enabled and AA.ClearBlips then AA.ClearBlips() end
    ensureLoop()
    push()
    return { ok = true, state = enabled }
end

function StaffTools.Toggle(tool)
    local r = StaffTools.Set(tool, not active[tool])
    if not r.ok then
        AA.Notify(AA.ErrorText(r.error), 'error', LABELS[tool])
    elseif tool == 'noclip' and r.state then
        AA.Notify('Activé et invisible · ZQSD/flèches · Espace monter · Ctrl/E descendre · Maj rapide · Alt lent · molette vitesse', 'inform', 'Noclip', 6000)
    else
        AA.Notify(r.state and 'Activé' or 'Désactivé', 'inform', LABELS[tool])
    end
end

function StaffTools.IsActive(tool)
    return active[tool] == true
end

--- Tout couper (fin de service, perte du rang). Sans appel serveur.
function StaffTools.DisableAll(notify)
    local had = false
    for tool in pairs(active) do
        had = true
        active[tool] = nil
        apply(tool, false)
    end
    if AA.ClearBlips then AA.ClearBlips() end
    if had then
        push()
        if notify then AA.Notify('Outils staff désactivés.', 'inform', 'Staff') end
    end
end

--- Après un changement de permissions : coupe ce qui n'est plus autorisé
function StaffTools.CheckPerms()
    local changed = false
    for tool in pairs(active) do
        if not AA.Can(PERMS[tool]) then
            active[tool] = nil
            apply(tool, false)
            changed = true
        end
    end
    if changed then push() end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() or not isHidden then return end
    local ped = PlayerPedId()
    showEntity(ped)
    SetPedCurrentWeaponVisible(ped, true, false, false, false)
    if hiddenVehicle then showEntity(hiddenVehicle) end
end)

exports('ToggleNoclip', function() CreateThread(function() StaffTools.Toggle('noclip') end) end)
exports('GetStaffToolStates', StaffTools.States)

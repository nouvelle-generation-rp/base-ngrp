-- Cellules et sortie de prison enregistrées en jeu, à la position du staff (carte GTA VI).
--   /prison_cellule : ajoute une cellule      /prison_sortie : fixe le point de sortie      /prison_vider : efface tout

local MAX_CELLS = 10

local function load()
    local cells, release = {}, nil
    for _, row in ipairs(MySQL.query.await('SELECT kind, x, y, z, w FROM aa_admin_jailpoints ORDER BY id') or {}) do
        local coords = vec4(row.x + 0.0, row.y + 0.0, row.z + 0.0, row.w + 0.0)
        if row.kind == 'release' then
            release = coords
        else
            cells[#cells + 1] = { label = ('Cellule %d'):format(#cells + 1), coords = coords }
        end
    end
    Config.Jail.cells, Config.Jail.release = cells, release
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS aa_admin_jailpoints (
            id INT AUTO_INCREMENT PRIMARY KEY,
            kind VARCHAR(8) NOT NULL,
            x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL, w DOUBLE NOT NULL
        )
    ]])
    load()
end)

AAAdmin.Rpc('jail.point', { perm = 'teleports_manage', cooldown = 1000 }, function(src, data)
    if data.kind == 'clear' then
        MySQL.query.await('DELETE FROM aa_admin_jailpoints')
    else
        if data.kind ~= 'cell' and data.kind ~= 'release' then return false, 'invalid' end
        if data.kind == 'cell' and #Config.Jail.cells >= MAX_CELLS then return false, 'invalid' end
        local c = AAAdmin.PedCoords(src)
        if not c then return false, 'failed' end
        if data.kind == 'release' then MySQL.query.await("DELETE FROM aa_admin_jailpoints WHERE kind = 'release'") end
        MySQL.insert.await('INSERT INTO aa_admin_jailpoints (kind, x, y, z, w) VALUES (?, ?, ?, ?, ?)', { data.kind, c.x, c.y, c.z, c.w })
    end
    load()
    AAAdmin.Log(src, 'jail_point', nil, nil, { action = data.kind })
    return { cells = #Config.Jail.cells, release = Config.Jail.release ~= nil }
end)

for command, kind in pairs({ prison_cellule = 'cell', prison_sortie = 'release', prison_vider = 'clear' }) do
    RegisterCommand(command, function(src)
        if src == 0 then return end
        local result = AAAdmin.SafeCall(src, 'jail.point', { kind = kind })
        if not result.ok then return AAAdmin.Notify(src, AAAdmin.ErrorText(result.error), 'error') end
        AAAdmin.Notify(src, ('Prison : %d cellule(s), sortie %s.'):format(result.data.cells, result.data.release and 'enregistrée' or 'à enregistrer'), 'success')
    end, false)
end

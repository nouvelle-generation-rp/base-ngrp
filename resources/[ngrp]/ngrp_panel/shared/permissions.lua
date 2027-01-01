Permissions = {}

-- Niveau owner (licences de server/config_server.lua) : a toujours tous les droits.
Permissions.OWNER = 4

Permissions.Categories = {
    { id = 'panel', label = 'Panel' },
    { id = 'players', label = 'Joueurs' },
    { id = 'inventory', label = 'Inventaire & argent' },
    { id = 'moderation', label = 'Modération' },
    { id = 'reports', label = 'Reports & staff' },
    { id = 'self', label = 'Outils perso' },
    { id = 'vehicles', label = 'Véhicules' },
    { id = 'server', label = 'Serveur' },
    { id = 'admin', label = 'Administration' },
}

-- { action, niveau minimum par défaut (1 support, 2 modo, 3 admin, 4 owner), catégorie, libellé }
-- Les droits se règlent ensuite en jeu : panel > Staff > Permissions (owner).
local LIST = {
    { 'panel_open', 1, 'panel', 'Ouvrir le panel' },
    { 'duty_toggle', 1, 'panel', 'Prendre / quitter le service' },
    { 'stats_view', 1, 'panel', 'Voir le tableau de bord' },

    { 'player_list', 1, 'players', 'Voir la liste des joueurs' },
    { 'player_offline', 1, 'players', 'Chercher les joueurs hors ligne' },
    { 'player_info', 1, 'players', 'Voir la fiche d\'un joueur' },
    { 'player_identifiers', 2, 'players', 'Voir les identifiants (license, Discord…)' },
    { 'player_ip', 4, 'players', 'Voir l\'adresse IP' },
    { 'player_teleport_to', 1, 'players', 'Se téléporter sur un joueur' },
    { 'player_teleport_here', 1, 'players', 'Téléporter un joueur sur soi / le renvoyer' },
    { 'player_spectate', 2, 'players', 'Observer un joueur (spectate)' },
    { 'player_revive', 1, 'players', 'Réanimer' },
    { 'player_heal', 1, 'players', 'Soigner' },
    { 'player_kill', 2, 'players', 'Tuer' },
    { 'player_freeze', 1, 'players', 'Geler / dégeler' },
    { 'player_armor', 2, 'players', 'Donner du gilet' },
    { 'player_feed', 1, 'players', 'Nourrir / hydrater' },
    { 'player_troll', 3, 'players', 'Gifle, ragdoll, feu, explosion' },
    { 'player_unarm', 2, 'players', 'Désarmer' },
    { 'player_clothing', 2, 'players', 'Ouvrir le menu vêtements d\'un joueur' },
    { 'player_ped_reset', 2, 'players', 'Changer le ped' },
    { 'player_routing_bucket', 2, 'players', 'Changer le routing bucket' },
    { 'player_message', 1, 'players', 'Envoyer un message privé' },
    { 'player_screenshot', 2, 'players', 'Capture d\'écran d\'un joueur' },
    { 'player_identity', 3, 'players', 'Modifier nom / prénom / naissance' },
    { 'job_set', 2, 'players', 'Changer le métier' },
    { 'group_set', 4, 'players', 'Changer le groupe staff' },
    { 'player_wipe', 3, 'players', 'Wipe un personnage' },
    { 'notes_view', 1, 'players', 'Voir les notes staff' },
    { 'notes_add', 1, 'players', 'Écrire une note' },
    { 'notes_delete', 2, 'players', 'Supprimer une note' },
    { 'flags_edit', 2, 'players', 'Poser / retirer une étiquette' },

    { 'player_inventory_view', 1, 'inventory', 'Voir un inventaire' },
    { 'player_inventory_remove', 2, 'inventory', 'Retirer un objet' },
    { 'inventory_give', 3, 'inventory', 'Donner un objet' },
    { 'inventory_clear', 3, 'inventory', 'Vider un inventaire' },
    { 'inventory_open', 2, 'inventory', 'Ouvrir l\'inventaire en direct' },
    { 'money_give', 2, 'inventory', 'Donner de l\'argent' },
    { 'money_remove', 2, 'inventory', 'Retirer de l\'argent' },
    { 'money_set', 3, 'inventory', 'Fixer un solde' },

    { 'player_warn', 1, 'moderation', 'Avertir' },
    { 'player_warn_history', 1, 'moderation', 'Voir l\'historique des sanctions' },
    { 'warn_remove', 3, 'moderation', 'Retirer un avertissement' },
    { 'player_kick', 2, 'moderation', 'Expulser' },
    { 'player_ban', 2, 'moderation', 'Bannir' },
    { 'player_unban', 4, 'moderation', 'Débannir' },
    { 'ban_delete', 3, 'moderation', 'Supprimer un ban (effacé de la base)' },
    { 'ban_list', 2, 'moderation', 'Voir la liste des bans' },
    { 'player_jail', 2, 'moderation', 'Mettre en prison' },
    { 'player_unjail', 2, 'moderation', 'Sortir de prison' },

    { 'reports_view', 1, 'reports', 'Voir les reports' },
    { 'reports_manage', 1, 'reports', 'Prendre / répondre / fermer un report' },
    { 'staff_chat', 1, 'reports', 'Chat staff' },
    { 'staff_view', 1, 'reports', 'Voir le staff en ligne' },

    { 'self_noclip', 2, 'self', 'Noclip' },
    { 'self_godmode', 2, 'self', 'Godmode' },
    { 'self_invisible', 2, 'self', 'Invisible' },
    { 'staff_player_tags', 1, 'self', 'Noms et ID au-dessus des joueurs' },
    { 'self_blips', 2, 'self', 'Blips des joueurs sur la carte' },
    { 'self_vision', 2, 'self', 'Vision nocturne / thermique' },
    { 'self_powers', 3, 'self', 'Super saut, course rapide, endurance' },
    { 'self_heal', 2, 'self', 'Se soigner / se réanimer' },
    { 'self_teleport', 1, 'self', 'TP marqueur, coordonnées, lieux, retour' },
    { 'self_coords', 1, 'self', 'Afficher ses coordonnées' },
    { 'staff_outfit', 1, 'self', 'Porter la tenue staff de son grade' },

    { 'vehicle_spawn', 2, 'vehicles', 'Faire apparaître un véhicule' },
    { 'vehicle_repair', 1, 'vehicles', 'Réparer / nettoyer / retourner' },
    { 'vehicle_destroy', 2, 'vehicles', 'Casser un véhicule' },
    { 'vehicle_intervention', 2, 'vehicles', 'Intervention : crever / réparer les pneus, faire descendre' },
    { 'vehicle_delete', 2, 'vehicles', 'Supprimer un véhicule proche' },
    { 'vehicle_tune', 3, 'vehicles', 'Tuning max, plaque, carburant' },
    { 'vehicle_give', 2, 'vehicles', 'Donner un véhicule (garage)' },
    { 'vehicle_handling', 4, 'vehicles', 'Handling véhicules (owner et gérant staff uniquement)' },
    { 'player_vehicles_view', 1, 'vehicles', 'Voir le garage d\'un joueur' },
    { 'player_vehicles_delete', 2, 'vehicles', 'Supprimer un véhicule d\'un garage' },
    { 'vehicle_edit', 3, 'vehicles', 'Changer plaque / propriétaire / rentrer au garage' },
    { 'vehicle_db', 2, 'vehicles', 'Chercher dans tous les véhicules' },
    { 'world_cleanup', 3, 'vehicles', 'Nettoyer la map (véhicules vides…)' },

    { 'server_announce', 2, 'server', 'Annonce serveur' },
    { 'server_weather', 4, 'server', 'Changer la météo' },
    { 'server_time', 4, 'server', 'Changer l\'heure' },
    { 'server_blackout', 4, 'server', 'Blackout' },
    { 'server_resources', 4, 'server', 'Démarrer / arrêter des ressources' },
    { 'server_console', 4, 'server', 'Commande console' },
    { 'server_kickall', 4, 'server', 'Expulser tout le monde' },
    { 'society_manage', 2, 'server', 'Gérer les comptes des sociétés' },

    { 'logs_view', 3, 'admin', 'Voir les logs' },
    { 'staff_manage', 4, 'admin', 'Gérer le staff et les permissions' },
    { 'staff_outfit_manage', 4, 'admin', 'Créer / modifier les tenues staff des grades' },
    { 'teleports_manage', 3, 'admin', 'Ajouter / supprimer des lieux de TP' },
    { 'dev_tools', 3, 'admin', 'Outils développeur' },
}

Permissions.Actions = {}
Permissions.Ordered = {}

for i = 1, #LIST do
    local row = LIST[i]
    local entry = { id = row[1], level = row[2], cat = row[3], label = row[4], order = i }
    Permissions.Actions[row[1]] = entry
    Permissions.Ordered[i] = entry
end

-- Droit verrouillé : seuls l'owner et ces grades l'ont, quels que soient les réglages en jeu
local handlingGroups = {}
for _, name in ipairs(Config.HandlingGroups or {}) do handlingGroups[name] = true end
Permissions.Actions.vehicle_handling.only = handlingGroups

-- Réglages SECRETS : ce fichier n'est lu que par le serveur, jamais envoyé aux joueurs.
-- Rien n'a été repris de Montpellier : remplissez avec les vôtres.
ServerConfig = {}

-- Les joueurs au rang ZEX « owner » (setgroup 1 owner) sont déjà propriétaires du panel.
ServerConfig.Owners = {}
ServerConfig.Protected = {}

-- Webhooks Discord par catégorie. Vide : rien n'est envoyé, les logs restent en base.
ServerConfig.Webhooks = { default = '', sanctions = '', economie = '', reports = '', service = '', actions = '' }
ServerConfig.Discord = { botName = 'NGRP Admin', avatarUrl = '' }

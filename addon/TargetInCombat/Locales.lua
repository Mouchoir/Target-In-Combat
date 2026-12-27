local _, ns = ...

-- English is the base table; other locales only override what they translate.
local L = {
    TITLE = "Target In Combat",
    LOADED = "loaded. Type /tic for options.",

    OPT_TARGET_SECTION = "Target portrait",
    OPT_TARGET = "Show next to the target portrait",
    OPT_TARGET_TT = "Adds the icon on the ring of the target portrait.",
    OPT_SELF = "Show when targeting yourself",
    OPT_SELF_TT = "Target yourself to see the icon on the target portrait while you set its size and position: red swords in combat, Zzz out of combat.",
    OPT_ICON_SIZE = "Icon size",
    OPT_TARGET_ANGLE = "Position around the target portrait",
    OPT_TARGET_ANGLE_TT = "Moves the icon around the round portrait. 0 is the top, 90 the right, 180 the bottom, 270 the left.",
    OPT_CORNER = "Corner rounding",
    OPT_CORNER_TT = "Rounds the corners of the Sap icon and its timer. 0% is square, 100% is a circle.",

    OPT_PLATES_SECTION = "Nameplates",
    OPT_NAMEPLATES = "Show on nameplates",
    OPT_NAMEPLATES_TT = "Adds the icon next to each nameplate.",
    OPT_SIDE = "Icon side",
    OPT_SIDE_TT = "Left of the health bar, moved further left when the unit has a raid marker, or right of the level badge.",
    SIDE_LEFT = "Left",
    SIDE_RIGHT = "Right",
    OPT_OFFSET_X = "Horizontal offset",
    OPT_OFFSET_X_TT = "Moves the nameplate icon from its spot: negative to the left, positive to the right.",
    OPT_OFFSET_Y = "Vertical offset",
    OPT_OFFSET_Y_TT = "Moves the nameplate icon from its spot: negative down, positive up.",

    OPT_UNITS = "Units",
    OPT_ENEMY_PLAYERS = "Enemy players",
    OPT_ENEMY_NPCS = "Enemy NPCs",
    OPT_FRIENDLY = "Friendly units",

    OPT_ICONS = "Icons",
    OPT_COMBAT_ICON = "Red swords in combat",
    OPT_COMBAT_ICON_TT = "Shows red swords on units in combat. Untick to hide them: with Sap mode, only the Sap icons are left.",
    OPT_OUT_OF_COMBAT = "Out of combat icon",
    OPT_OUT_OF_COMBAT_TT = "What units out of combat show. Nothing keeps the display light: no icon then means out of combat.",
    OOC_NONE = "Nothing",
    OOC_ZZZ = "Zzz",
    OOC_SWORDS = "Grey swords",

    OPT_ROGUE = "Rogue",
    OPT_SAP = "Sap mode",
    OPT_SAP_TT = "On hostile units out of combat, replaces the combat icon with the Sap icon:\n|cff40ff40colored|r: you can Sap it now\n|cff999999grey|r: sappable, but out of range or you are not stealthed\n|cffff4040red X|r: cannot be sapped (not humanoid, shapeshifted or immune)\n|cffffd100yellow ?|r: the game hides the unit's buffs, so immunities were not checked",
    OPT_SAP_NOT_ROGUE = "Only used on a rogue who knows Sap.",
    OPT_SAP_SHOW_NO = "Red X when Sap cannot land",
    OPT_SAP_SHOW_NO_TT = "Shows the Sap icon under a red X on units that cannot be sapped. Untick to keep the Sap icon for the units you can Sap only.",
    OPT_SAP_UNVERIFIED = "Yellow ? when buffs are hidden",
    OPT_SAP_UNVERIFIED_TT = "In a battleground match, and while you are in combat, the game hides the buffs of other units from addons. Sap mode still knows that the unit is a humanoid out of combat and whether it is in range, but it cannot check immunities (Divine Shield, Ice Block, Blessing of Protection, Berserker Rage...). The Sap icon then carries a yellow ? to say so. Untick to show nothing in that case.",

    OPT_SIM = "Simulation",
    OPT_SIM_ENABLE = "Simulate on my current target",
    OPT_SIM_ENABLE_TT = "Shows the chosen look on your current target only, on its nameplate and its portrait, to preview every icon while you set the addon up. Target yourself (with \"Show when targeting yourself\") or any unit. Turned off again at each /reload.",
    OPT_SIM_COMBAT = "Combat",
    OPT_SIM_COMBAT_TT = "In combat resets the Sap choice, and any Sap choice resets this to out of combat: Sap only exists out of combat.",
    SIM_OUT_OF_COMBAT = "Out of combat",
    SIM_IN_COMBAT = "In combat",
    OPT_SIM_SAP = "Sap",
    OPT_SIM_SAP_TT = "Sapped runs a 10 second timer that starts over forever. A look you switched off above stays hidden here too.",
    SIM_SAP_NONE = "No Sap icon",
    SIM_SAP_NO = "Not sappable",
    SIM_SAP_READY = "Sappable",
    SIM_SAP_SAPPED = "Sapped",
    SIM_SAP_UNVERIFIED = "Sappable, buffs hidden (?)",
}

local locales = {
    frFR = {
        LOADED = "chargé. Tapez /tic pour les options.",

        OPT_TARGET_SECTION = "Portrait de la cible",
        OPT_TARGET = "Afficher à côté du portrait de la cible",
        OPT_TARGET_TT = "Ajoute l'icône sur le contour du portrait de la cible.",
        OPT_SELF = "Afficher quand vous vous ciblez",
        OPT_SELF_TT = "Ciblez-vous pour voir l'icône sur le portrait de la cible pendant que vous réglez sa taille et sa position : épées rouges en combat, Zzz hors combat.",
        OPT_ICON_SIZE = "Taille de l'icône",
        OPT_TARGET_ANGLE = "Position autour du portrait de la cible",
        OPT_TARGET_ANGLE_TT = "Fait tourner l'icône autour du portrait rond. 0 en haut, 90 à droite, 180 en bas, 270 à gauche.",
        OPT_CORNER = "Arrondi des coins",
        OPT_CORNER_TT = "Arrondit les coins de l'icône d'Assommer et de son minuteur. 0 % = carré, 100 % = cercle.",

        OPT_PLATES_SECTION = "Barres de nom",
        OPT_NAMEPLATES = "Afficher sur les barres de nom",
        OPT_NAMEPLATES_TT = "Ajoute l'icône à côté de chaque barre de nom.",
        OPT_SIDE = "Côté de l'icône",
        OPT_SIDE_TT = "À gauche de la barre de vie, décalée plus à gauche quand l'unité a une marque de raid, ou à droite de la pastille de niveau.",
        SIDE_LEFT = "Gauche",
        SIDE_RIGHT = "Droite",
        OPT_OFFSET_X = "Décalage horizontal",
        OPT_OFFSET_X_TT = "Déplace l'icône des barres de nom depuis sa place : négatif vers la gauche, positif vers la droite.",
        OPT_OFFSET_Y = "Décalage vertical",
        OPT_OFFSET_Y_TT = "Déplace l'icône des barres de nom depuis sa place : négatif vers le bas, positif vers le haut.",

        OPT_UNITS = "Unités",
        OPT_ENEMY_PLAYERS = "Joueurs ennemis",
        OPT_ENEMY_NPCS = "PNJ ennemis",
        OPT_FRIENDLY = "Unités amicales",

        OPT_ICONS = "Icônes",
        OPT_COMBAT_ICON = "Épées rouges en combat",
        OPT_COMBAT_ICON_TT = "Affiche des épées rouges sur les unités en combat. Décochez pour les masquer : avec le mode Assommer, il ne reste que les icônes d'Assommer.",
        OPT_OUT_OF_COMBAT = "Icône hors combat",
        OPT_OUT_OF_COMBAT_TT = "Ce qu'affichent les unités hors combat. Rien garde l'affichage léger : pas d'icône veut alors dire hors combat.",
        OOC_NONE = "Rien",
        OOC_ZZZ = "Zzz",
        OOC_SWORDS = "Épées grises",

        OPT_ROGUE = "Voleur",
        OPT_SAP = "Mode Assommer",
        OPT_SAP_TT = "Sur les unités hostiles hors combat, remplace l'icône de combat par celle d'Assommer :\n|cff40ff40en couleur|r : vous pouvez l'assommer maintenant\n|cff999999grise|r : assommable, mais hors de portée ou vous n'êtes pas camouflé\n|cffff4040X rouge|r : impossible à assommer (pas humanoïde, en forme ou insensible)\n|cffffd100? jaune|r : le jeu cache les buffs de l'unité, les insensibilités n'ont donc pas été vérifiées",
        OPT_SAP_NOT_ROGUE = "Ne sert qu'à un voleur qui connaît Assommer.",
        OPT_SAP_SHOW_NO = "X rouge si Assommer est impossible",
        OPT_SAP_SHOW_NO_TT = "Affiche l'icône d'Assommer sous un X rouge sur les unités impossibles à assommer. Décochez pour ne garder l'icône que sur les unités assommables.",
        OPT_SAP_UNVERIFIED = "? jaune si les buffs sont cachés",
        OPT_SAP_UNVERIFIED_TT = "Pendant un match en champ de bataille, et quand vous êtes en combat, le jeu cache aux addons les buffs des autres unités. Le mode Assommer sait toujours que l'unité est un humanoïde hors combat et si elle est à portée, mais il ne peut pas vérifier les insensibilités (Bouclier divin, Bloc de glace, Bénédiction de protection, Rage berserker...). L'icône d'Assommer porte alors un ? jaune pour le signaler. Décochez pour ne rien afficher dans ce cas.",

        OPT_SIM = "Simulation",
        OPT_SIM_ENABLE = "Simuler sur ma cible actuelle",
        OPT_SIM_ENABLE_TT = "Affiche l'apparence choisie sur votre cible actuelle uniquement, sur sa barre de nom et son portrait, pour voir chaque icône pendant les réglages. Ciblez-vous (avec « Afficher quand vous vous ciblez ») ou n'importe quelle unité. Désactivé à chaque /reload.",
        OPT_SIM_COMBAT = "Combat",
        OPT_SIM_COMBAT_TT = "En combat remet Assommer à zéro, et tout choix d'Assommer repasse ici en hors combat : Assommer n'existe que hors combat.",
        SIM_OUT_OF_COMBAT = "Hors combat",
        SIM_IN_COMBAT = "En combat",
        OPT_SIM_SAP = "Assommer",
        OPT_SIM_SAP_TT = "Assommé lance un minuteur de 10 secondes qui recommence à l'infini. Une apparence désactivée plus haut reste masquée ici aussi.",
        SIM_SAP_NONE = "Pas d'icône d'Assommer",
        SIM_SAP_NO = "Pas assommable",
        SIM_SAP_READY = "Assommable",
        SIM_SAP_SAPPED = "Assommé",
        SIM_SAP_UNVERIFIED = "Assommable, buffs cachés (?)",
    },
}

local override = locales[GetLocale()]
if override then
    for key, text in pairs(override) do
        L[key] = text
    end
end

ns.L = L

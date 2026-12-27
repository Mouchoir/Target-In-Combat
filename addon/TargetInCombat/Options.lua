local _, ns = ...
local L = ns.L

-- Panel in Options > AddOns, built with the game's Settings API.
local Options = {}
ns.Options = Options

local category, layout

local function Refresh() ns.Display:RefreshAll() end
local function ApplySize() ns.Display:ApplySize() end
local function ApplyTargetPosition() ns.Display:ApplyTargetPosition() end
local function Percent(value) return value .. "%" end

local function Header(text)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

-- Each helper registers the saved variable `key` and returns the row's initializer.
local function Register(key, kind, label)
    return Settings.RegisterAddOnSetting(category, "TIC_" .. key, key, ns.db, kind, label,
        ns.DEFAULTS[key])
end

local function AddCheckbox(key, label, tooltip)
    local setting = Register(key, "boolean", label)
    setting:SetValueChangedCallback(Refresh)
    return Settings.CreateCheckbox(category, setting, tooltip)
end

local function AddSlider(key, label, tooltip, minValue, maxValue, step, onChange, format)
    local setting = Register(key, "number", label)
    setting:SetValueChangedCallback(onChange or Refresh)
    local options = Settings.CreateSliderOptions(minValue, maxValue, step)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, format)
    return Settings.CreateSlider(category, setting, options, tooltip)
end

-- choices: the texts of the values 0, 1, 2... in order.
local function AddDropdown(key, label, tooltip, choices)
    local setting = Register(key, "number", label)
    setting:SetValueChangedCallback(Refresh)
    return Settings.CreateDropdown(category, setting, function()
        local c = Settings.CreateControlTextContainer()
        for i, text in ipairs(choices) do c:Add(i - 1, text) end
        return c:GetData()
    end, tooltip)
end

local function AddSimulation()
    local sim = ns.sim
    Header(L.OPT_SIM)

    local enabled = Settings.RegisterProxySetting(category, "TIC_simEnabled", "boolean",
        L.OPT_SIM_ENABLE, false,
        function() return sim.enabled end,
        function(value) sim.enabled = value; Refresh() end)
    local parent = Settings.CreateCheckbox(category, enabled, L.OPT_SIM_ENABLE_TT)
    local function IsOn() return sim.enabled end

    -- Combat and Sap exclude each other: picking one resets the other, through the
    -- setting so the dropdown on screen follows.
    local combat, sap
    combat = Settings.RegisterProxySetting(category, "TIC_simCombat", "number",
        L.OPT_SIM_COMBAT, 0,
        function() return sim.combat end,
        function(value)
            sim.combat = value
            if value ~= 0 and sim.sap ~= 0 then sap:SetValue(0) end
            Refresh()
        end)
    Settings.CreateDropdown(category, combat, function()
        local c = Settings.CreateControlTextContainer()
        c:Add(0, L.SIM_OUT_OF_COMBAT)
        c:Add(1, L.SIM_IN_COMBAT)
        return c:GetData()
    end, L.OPT_SIM_COMBAT_TT):SetParentInitializer(parent, IsOn)

    sap = Settings.RegisterProxySetting(category, "TIC_simSap", "number",
        L.OPT_SIM_SAP, 0,
        function() return sim.sap end,
        function(value)
            sim.sap = value
            if value ~= 0 and sim.combat ~= 0 then combat:SetValue(0) end
            Refresh()
        end)
    Settings.CreateDropdown(category, sap, function()
        local c = Settings.CreateControlTextContainer()
        c:Add(0, L.SIM_SAP_NONE)
        c:Add(1, L.SIM_SAP_NO)
        c:Add(2, L.SIM_SAP_READY)
        c:Add(3, L.SIM_SAP_SAPPED)
        c:Add(4, L.SIM_SAP_UNVERIFIED)
        return c:GetData()
    end, L.OPT_SIM_SAP_TT):SetParentInitializer(parent, IsOn)
end

function Options:Init()
    category, layout = Settings.RegisterVerticalLayoutCategory(L.TITLE)

    Header(L.OPT_TARGET_SECTION)
    AddCheckbox("targetFrame", L.OPT_TARGET, L.OPT_TARGET_TT)
    AddCheckbox("selfTarget", L.OPT_SELF, L.OPT_SELF_TT)
    AddSlider("iconSize", L.OPT_ICON_SIZE, nil, 12, 40, 1, ApplySize)
    AddSlider("targetAngle", L.OPT_TARGET_ANGLE, L.OPT_TARGET_ANGLE_TT, 0, 355, 5,
        ApplyTargetPosition)
    AddSlider("cornerTarget", L.OPT_CORNER, L.OPT_CORNER_TT, 0, 100, 10, Refresh, Percent)

    Header(L.OPT_PLATES_SECTION)
    AddCheckbox("nameplates", L.OPT_NAMEPLATES, L.OPT_NAMEPLATES_TT)
    AddSlider("plateIconSize", L.OPT_ICON_SIZE, nil, 12, 40, 1, ApplySize)
    AddDropdown("platesSide", L.OPT_SIDE, L.OPT_SIDE_TT, { L.SIDE_LEFT, L.SIDE_RIGHT })
    AddSlider("platesOffsetX", L.OPT_OFFSET_X, L.OPT_OFFSET_X_TT, -100, 100, 1)
    AddSlider("platesOffsetY", L.OPT_OFFSET_Y, L.OPT_OFFSET_Y_TT, -100, 100, 1)
    AddSlider("cornerPlates", L.OPT_CORNER, L.OPT_CORNER_TT, 0, 100, 10, Refresh, Percent)

    Header(L.OPT_UNITS)
    AddCheckbox("enemyPlayers", L.OPT_ENEMY_PLAYERS)
    AddCheckbox("enemyNPCs", L.OPT_ENEMY_NPCS)
    AddCheckbox("friendly", L.OPT_FRIENDLY)

    Header(L.OPT_ICONS)
    AddCheckbox("combatIcon", L.OPT_COMBAT_ICON, L.OPT_COMBAT_ICON_TT)
    AddDropdown("outOfCombatIcon", L.OPT_OUT_OF_COMBAT, L.OPT_OUT_OF_COMBAT_TT,
        { L.OOC_NONE, L.OOC_ZZZ, L.OOC_SWORDS })

    Header(L.OPT_ROGUE)
    local sapMode = AddCheckbox("sapMode", L.OPT_SAP, L.OPT_SAP_TT .. "\n\n" .. L.OPT_SAP_NOT_ROGUE)
    local function SapOn() return ns.db.sapMode end
    AddCheckbox("sapShowNo", L.OPT_SAP_SHOW_NO, L.OPT_SAP_SHOW_NO_TT)
        :SetParentInitializer(sapMode, SapOn)
    AddCheckbox("sapUnverified", L.OPT_SAP_UNVERIFIED, L.OPT_SAP_UNVERIFIED_TT)
        :SetParentInitializer(sapMode, SapOn)

    AddSimulation()

    Settings.RegisterAddOnCategory(category)
    ns.About:Register(category)
end

function Options:Open()
    Settings.OpenToCategory(category:GetID())
end

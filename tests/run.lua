-- Headless run of the addon against a mock client. From the repo root:
--   luajit tests\run.lua
-- Loads the files in TOC order for each locale, then the dev trace, and checks the options
-- panel, the texts, the nameplate placement and, case by case, that what the icon shows is
-- what is true.
--
-- Secret values are emulated by tables that allow a truth test, type() and "..", and
-- raise on arithmetic, ordering, indexing and length, as the client does. Comparing a
-- secret with == cannot be trapped in Lua 5.1 and stays a matter of code review.
local ADDON_DIR = arg[1] or "addon/TargetInCombat"
local DEV_DIR = "dev" -- dev-only files, loaded after the TOC files as scripts/dev.ps1 deploys them
local ADDON_NAME = "TargetInCombat"

local fails, checks = 0, 0
local function check(name, cond)
    checks = checks + 1
    if not cond then
        fails = fails + 1
        print("FAIL " .. name)
    end
    return cond
end

------------------------------------------------------------------------ secrets
local secretMT
local function secret(v) return setmetatable({ v = v }, secretMT) end
local function forbid(what) return function() error("secret: " .. what, 2) end end
local function unwrap(x)
    if getmetatable(x) == secretMT then return rawget(x, "v") end
    return x
end
secretMT = {
    __concat = function(a, b) return secret(tostring(unwrap(a)) .. tostring(unwrap(b))) end,
    __add = forbid("arithmetic"), __sub = forbid("arithmetic"), __mul = forbid("arithmetic"),
    __div = forbid("arithmetic"), __unm = forbid("arithmetic"),
    __lt = forbid("compare"), __le = forbid("compare"), __eq = forbid("compare"),
    __len = forbid("length"), __call = forbid("call"),
    __index = forbid("index"), __newindex = forbid("index"),
}
local function issecretvalue(x) return getmetatable(x) == secretMT end
local realType = type
local function wowtype(x)
    if issecretvalue(x) then return realType(rawget(x, "v")) end
    return realType(x)
end

------------------------------------------------------------------------ widgets
local RECORDERS = {
    Show = function(s) s.shown = true end,
    Hide = function(s) s.shown = false end,
    SetShown = function(s, v) s.shown = not not v end,
    IsShown = function(s) return s.shown end,
    -- As in game: a secret string path is refused.
    SetTexture = function(s, p)
        if issecretvalue(p) then error("Cannot set texture to a secret string value.") end
        s.asset = p
    end,
    SetAtlas = function(s, a) s.asset = a end,
    SetMinMaxValues = function(s, a, b) s.min, s.max = a, b end,
    SetValue = function(s, v) s.value = v end,
    SetStatusBarTexture = function(s, a) s.asset = a return true end,
    GetStatusBarTexture = function(s)
        if not rawget(s, "fill") then rawset(s, "fill", s._new("fill")) end
        return rawget(s, "fill")
    end,
    SetStatusBarDesaturated = function(s, v) s.desat = v end,
    SetDesaturated = function(s, v) s.desat = v end,
    SetStatusBarColor = function(s, r, g, b) s.color = { r, g, b } end,
    SetVertexColor = function(s, r, g, b) s.color = { r, g, b } end,
    SetAlpha = function(s, a) s.alpha = a end,
    GetFrameLevel = function(s) return rawget(s, "level") or 1 end,
    SetFrameLevel = function(s, l) s.level = l end,
    SetScript = function(s, n, f) rawset(s, "script_" .. n, f) end,
    RegisterEvent = function(s, e) s.events[e] = true end,
    UnregisterEvent = function(s, e) s.events[e] = nil end,
    AddMaskTexture = function(s, m) s.masks[m] = true end,
    RemoveMaskTexture = function(s, m) s.masks[m] = nil end,
    CreateTexture = function(s) return s._new("texture") end,
    CreateMaskTexture = function(s) return s._new("mask") end,
    CreateFontString = function(s) return s._new("fontstring") end,
    CreateAnimationGroup = function(s) return s._new("animgroup") end,
    CreateAnimation = function(s) return s._new("anim") end,
    IsPlaying = function(s) return s.playing == true end,
    Play = function(s) s.playing = true end,
    Stop = function(s) s.playing = false end,
    GetWidth = function(s) return rawget(s, "w") or 40 end,
    SetSize = function(s, w, h) s.w, s.h = w, h end,
    GetNumChildren = function() return 0 end,
    GetChildren = function() end,
    SetParent = function(s, p) s.parent = p end,
    ClearAllPoints = function(s) s.point = nil end,
    SetPoint = function(s, point, a, b, c, d)
        -- SetPoint(point) / (point, x, y) / (point, relativeTo, relativePoint, x, y)
        if realType(a) == "number" or a == nil then
            s.point = { point, nil, point, a or 0, b or 0 }
        else
            s.point = { point, a, b or point, c or 0, d or 0 }
        end
    end,
    SetAllPoints = function(s, other) s.point = { "ALL", other } end,
    GetStringWidth = function(s) return rawget(s, "stringWidth") or 0 end,
    SetText = function(s, t) s.text = t end,
    SetCooldown = function(s, start, duration) s.cooldown = { start, duration } end,
    Clear = function(s) s.cooldown = nil end,
}

local allWidgets
local function widget(kind)
    local w = { _type = kind, shown = kind ~= "frame-hidden", masks = {}, events = {} }
    w._new = widget
    allWidgets[#allWidgets + 1] = w
    return setmetatable(w, { __index = function(_, k)
        local recorder = RECORDERS[k]
        if recorder then return recorder end
        -- Methods are capitalized; any other unknown field is nil, as on a real frame.
        if realType(k) == "string" and k:match("^%u") then return function() end end
        return nil
    end })
end

------------------------------------------------------------------------ the world
local W -- rebuilt for each suite

local function newUnit(over)
    local u = { exists = true, dead = false, player = true, attack = true, combat = false,
        typeId = 7, typeName = "Humanoid", auras = {}, inRange = true }
    for k, v in pairs(over or {}) do u[k] = v end
    return u
end

local function hasAura(u, id)
    for _, aura in ipairs(u.auras) do
        if aura.spellId == id then return aura end
    end
end

local function auraHidden(id)
    return W.aurasHidden and not W.spellOpen[id]
end

local function filtered(u, filter)
    local out = {}
    for _, aura in ipairs(u.auras) do
        local harmful = aura.harmful == true
        local keep = (filter:find("HARMFUL") and harmful) or (filter:find("HELPFUL") and not harmful)
        if keep and filter:find("PLAYER") and aura.sourceUnit ~= "player" then keep = false end
        if keep then out[#out + 1] = aura end
    end
    return out
end

local function makePlate()
    local plate = widget("plate")
    local uf = widget("unitframe")
    uf.HealthBarsContainer = { healthBar = widget("healthBar") }
    uf.RaidTargetFrame = widget("raidTarget")
    uf.RaidTargetFrame.shown = false
    uf.PlayerLevelDiffFrame = widget("levelBadge")
    uf.PlayerLevelDiffFrame.shown = false
    uf.name = widget("name")
    uf.name.stringWidth = 50
    uf.showOnlyName = false
    uf.IsShowOnlyName = function(self) return self.showOnlyName end
    plate.UnitFrame = uf
    return plate
end

local function buildEnv(locale, savedDB)
    allWidgets = {}
    W = { time = 100, aurasHidden = false, secretIdentity = false, spellOpen = {},
        stealthed = true, usable = true, class = "ROGUE", knowsSap = true,
        units = {}, plates = {}, printed = {}, errors = {}, settings = {}, headers = {},
        compareBlocked = false }
    local env = setmetatable({}, { __index = _G })
    env.type = wowtype
    env.issecretvalue = issecretvalue
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    env.print = function(...) W.printed[#W.printed + 1] = table.concat({ ... }, " ") end
    env.date = function() return "22/11 12:00:00" end
    -- The display reports a refresh error here once, then hides the icon.
    env.geterrorhandler = function() return function(err) W.errors[#W.errors + 1] = tostring(err) end end
    env.GetTime = function() return W.time end
    env.GetLocale = function() return locale end
    env.GetBuildInfo = function() return "1.60.1", "71037", "Nov 20 2026", 16001 end
    env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    env.CLOSE = "Close"
    env.TargetInCombatDB = savedDB
    env.SlashCmdList = {}
    env.StaticPopupDialogs = {}
    env.StaticPopup_Show = function() end
    env.GameTooltip = widget("tooltip")
    env.GameTooltip_Hide = function() end
    env.C_AddOns = { GetAddOnInfo = function(name) return name == ADDON_NAME and name or nil end }

    local function unit(token) return W.units[token] end
    env.UnitClass = function() return "Class", W.class end
    env.UnitExists = function(t) local u = unit(t) return u ~= nil and u.exists end
    env.UnitIsDeadOrGhost = function(t) return unit(t).dead end
    env.UnitIsUnit = function(a, b)
        local same = unit(a) ~= nil and unit(a) == unit(b)
        if W.compareBlocked then return secret(same) end
        return same
    end
    env.UnitIsPlayer = function(t) return unit(t).player end
    env.UnitCanAttack = function(_, t) return unit(t).attack end
    env.UnitAffectingCombat = function(t) return unit(t).combat end
    env.UnitCreatureType = function(t)
        local u = unit(t)
        if W.secretIdentity and not u.isSelf then return secret(u.typeName), secret(u.typeId) end
        return u.typeName, u.typeId
    end
    env.IsStealthed = function() return W.stealthed end
    env.C_Secrets = {
        CanCompareUnitTokens = function() return true end,
        ShouldUnitAuraIndexBeSecret = function() return W.aurasHidden end,
        ShouldSpellAuraBeSecret = function(id) return auraHidden(id) end,
        GetSpellAuraSecrecy = function(id) return W.spellOpen[id] and 0 or 2 end,
        ShouldUnitIdentityBeSecret = function(t) return W.secretIdentity and not unit(t).isSelf end,
    }
    env.C_UnitAuras = {
        -- As seen in game: asking for a hidden aura by index raises an error.
        GetAuraDataByIndex = function(t, i, filter)
            if W.aurasHidden then error("aura access is restricted") end
            return filtered(unit(t), filter)[i]
        end,
        -- A hidden spell answers nothing, whether the aura is there or not.
        GetUnitAuraBySpellID = function(t, id)
            if auraHidden(id) then return nil end
            return hasAura(unit(t), id)
        end,
        GetUnitAuraInstanceIDs = function(t, filter)
            local ids = {}
            for i in ipairs(filtered(unit(t), filter)) do ids[i] = 1000 + i end
            return ids
        end,
        GetAuraDataByAuraInstanceID = function(t)
            local aura = filtered(unit(t), "HARMFUL|PLAYER")[1]
            if not aura then return nil end
            if W.aurasHidden then
                return { spellId = secret(aura.spellId), expirationTime = secret(aura.expirationTime) }
            end
            return aura
        end,
        GetAuraDuration = function() return {} end,
    }
    env.C_Spell = {
        GetSpellName = function(id) return id == 6770 and "Sap" or ("Spell" .. id) end,
        GetSpellInfo = function() return W.knowsSap and {} or nil end,
        IsSpellUsable = function() return W.usable end,
        IsSpellInRange = function(_, t) return unit(t).inRange end,
    }
    env.C_NamePlate = { GetNamePlateForUnit = function(t)
        if W.forbidden and W.forbidden[t] then return nil end
        if not W.plates[t] then W.plates[t] = makePlate() end
        return W.plates[t]
    end }
    env.TargetFrame = widget("TargetFrame")
    env.TargetFrame.TargetFrameContainer = { Portrait = widget("portrait") }
    env.CreateFrame = function(kind, _, parent)
        local f = widget(kind)
        f.parent = parent
        return f
    end
    -- Told apart by their period: the display refresh (0.2 s) and the dev trace (1 s).
    env.C_Timer = { NewTicker = function(period, f)
        if period < 1 then W.refresh = f else W.sample = f end
    end }

    -- Dev trace
    env.Enum = { AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 } }
    env.C_RestrictedActions = { IsAddOnRestrictionActive = function(id) return W.aurasHidden and id == 3 end }
    env.GetInstanceInfo = function() return "Warsong Gulch", W.aurasHidden and "pvp" or "none" end
    env.C_PvP = { GetActiveMatchState = function() return W.aurasHidden and 3 or 0 end }
    env.C_TooltipInfo = { GetUnit = function()
        return { lines = { { leftText = "Name", type = 2 }, { leftText = "Level 30", type = 0 } } }
    end }

    -- Settings panel: records what the addon registers.
    local function initializer(row)
        row.SetParentInitializer = function(self, parent, predicate)
            self.parent, self.predicate = parent, predicate
        end
        return row
    end
    local function newSetting(row)
        row.SetValueChangedCallback = function(self, f) self.callback = f end
        W.settings[#W.settings + 1] = row
        return row
    end
    env.Settings = {
        RegisterVerticalLayoutCategory = function(name)
            local category = { name = name, GetID = function() return 1 end }
            local layout = { AddInitializer = function(_, init) W.headers[#W.headers + 1] = init.header end }
            return category, layout
        end,
        RegisterAddOnSetting = function(_, variable, key, tbl, kind, label, default)
            local row = newSetting({ variable = variable, key = key, tbl = tbl, kind = kind,
                label = label, default = default })
            row.GetValue = function(self) return self.tbl[self.key] end
            row.SetValue = function(self, v)
                self.tbl[self.key] = v
                if self.callback then self.callback() end
            end
            return row
        end,
        RegisterProxySetting = function(_, variable, kind, label, default, getter, setter)
            local row = newSetting({ variable = variable, kind = kind, label = label,
                default = default, proxy = true })
            row.GetValue = function() return getter() end
            row.SetValue = function(_, v) setter(v) end
            return row
        end,
        CreateCheckbox = function(_, setting, tooltip)
            setting.control, setting.tooltip = "checkbox", tooltip
            return initializer(setting)
        end,
        CreateSlider = function(_, setting, options, tooltip)
            setting.control, setting.tooltip, setting.slider = "slider", tooltip, options
            return initializer(setting)
        end,
        CreateDropdown = function(_, setting, optionsFunc, tooltip)
            setting.control, setting.tooltip, setting.choices = "dropdown", tooltip, optionsFunc()
            return initializer(setting)
        end,
        CreateSliderOptions = function(minValue, maxValue, step)
            return { min = minValue, max = maxValue, step = step,
                -- No formatter means the plain value, as in the client.
                SetLabelFormatter = function(self, _, f) self.format = f or tostring end }
        end,
        CreateControlTextContainer = function()
            return { items = {},
                Add = function(self, value, text) self.items[#self.items + 1] = { value = value, text = text } end,
                GetData = function(self) return self.items end }
        end,
        RegisterAddOnCategory = function(category) W.category = category end,
        RegisterCanvasLayoutSubcategory = function() W.about = true end,
        OpenToCategory = function(id) W.opened = id end,
    }
    env.CreateSettingsListSectionHeaderInitializer = function(text) return { header = text } end
    env.MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
    return env
end

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a")
    f:close()
    return text
end

local function tocFiles()
    local files = {}
    for line in readFile(ADDON_DIR .. "/" .. ADDON_NAME .. ".toc"):gmatch("[^\r\n]+") do
        if line:match("%.lua%s*$") and not line:match("^#") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
    end
    return files
end

-- Loads the addon as the client does and returns its private table and environment.
local function loadAddon(locale, savedDB)
    local env = buildEnv(locale, savedDB)
    local ns = {}
    local paths = {}
    for _, file in ipairs(tocFiles()) do paths[#paths + 1] = ADDON_DIR .. "/" .. file end
    if io.open(DEV_DIR .. "/Trace.lua", "rb") then paths[#paths + 1] = DEV_DIR .. "/Trace.lua" end
    for _, path in ipairs(paths) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        chunk(ADDON_NAME, ns)
    end
    local function fire(event, ...)
        for _, w in ipairs(allWidgets) do
            if w.events[event] and rawget(w, "script_OnEvent") then
                rawget(w, "script_OnEvent")(w, event, ...)
            end
        end
    end
    W.units.player = newUnit({ isSelf = true, attack = false })
    fire("ADDON_LOADED", ADDON_NAME)
    return ns, env, fire
end

local function iconOf(kind)
    for _, w in ipairs(allWidgets) do
        if rawget(w, "kind") == kind and rawget(w, "typeBars") then return w end
    end
end

local COMBAT_ATLAS = "UI-HUD-UnitFrame-Player-CombatIcon"

local function full(bar)
    return bar.shown and bar.value ~= nil and unwrap(bar.value) >= bar.max
end

-- What the player sees on an icon.
local function Seen(icon)
    if not icon.shown then return "hidden" end
    if icon.coverBar.shown then
        if not (icon.greyBar.shown and icon.crossBar.shown) then return "broken bars" end
        if full(icon.greyBar) and full(icon.crossBar) then return "no" end
        if full(icon.coverBar) then
            local look = icon.coverBar.desat and "far" or "ready"
            if full(icon.markBar) then look = look .. "?" end
            return look
        end
        -- Empty bars: the icon's own look shows through, and it must not wear the ?.
        if icon.mark.shown then return "stray mark" end
        if icon.cross.shown and icon.tex.shown then return "no" end
        if not icon.cross.shown and not icon.tex.shown then return "hidden" end
        return "broken base"
    end
    if icon.markBar.shown or icon.greyBar.shown or icon.crossBar.shown then return "stray bars" end
    if icon.zzz.shown then return "zzz" end
    if not icon.tex.shown then return "broken tex" end
    if icon.tex.asset == COMBAT_ATLAS then
        return icon.tex.color[1] == 1 and "combat" or "swords"
    end
    if icon.cross.shown then return icon.mark.shown and "stray mark" or "no" end
    return (icon.tex.desat and "far" or "ready") .. (icon.mark.shown and "?" or "")
end

------------------------------------------------------------------------ texts
local IDENTICAL_OK = { TITLE = true, OOC_ZZZ = true, OPT_SIM = true, OPT_SIM_COMBAT = true }

local function suiteTexts()
    local english = (loadAddon("enUS")).L
    local french = (loadAddon("frFR")).L
    local n = 0
    for key, text in pairs(english) do
        n = n + 1
        check("frFR has " .. key, french[key] ~= nil)
        if not IDENTICAL_OK[key] then check("frFR translates " .. key, french[key] ~= text) end
    end
    for key in pairs(french) do check("frFR key exists in English: " .. key, english[key] ~= nil) end
    for name, texts in pairs({ enUS = english, frFR = french }) do
        for key, text in pairs(texts) do
            check(name .. " " .. key .. " has no em dash", not text:find("\226\128\148", 1, true))
            check(name .. " " .. key .. " has no ellipsis character", not text:find("\226\128\166", 1, true))
        end
    end
    -- Every L.KEY the code uses exists, and every key is used.
    local used = {}
    for _, file in ipairs(tocFiles()) do
        if file ~= "Locales.lua" then
            for key in readFile(ADDON_DIR .. "/" .. file):gmatch("L%.([A-Z][A-Z0-9_]+)") do used[key] = true end
        end
    end
    for key in pairs(used) do check("text exists: L." .. key, english[key] ~= nil) end
    for key in pairs(english) do check("text is used: L." .. key, used[key]) end
    return n
end

------------------------------------------------------------------------ options
local function suiteOptions(locale)
    local ns = loadAddon(locale, { iconSize = 26, cornerTarget = 100, outOfCombat = true })
    local db = ns.db
    check("old size carries over to the nameplates", db.plateIconSize == 26 and db.iconSize == 26)
    check("old out-of-combat switch migrates to the Zzz", db.outOfCombatIcon == 1 and db.outOfCombat == nil)
    for key, default in pairs(ns.DEFAULTS) do
        check("default applied or kept: " .. key, db[key] ~= nil and type(db[key]) == type(default))
    end

    local seen, byKey = {}, {}
    for _, s in ipairs(W.settings) do
        check("unique setting name " .. s.variable, not seen[s.variable])
        seen[s.variable] = true
        check("label of " .. s.variable, type(s.label) == "string" and s.label ~= "")
        check("control of " .. s.variable, s.control ~= nil)
        check("tooltip type of " .. s.variable, s.tooltip == nil or type(s.tooltip) == "string")
        if s.key then byKey[s.key] = s end
        if s.control == "slider" then
            local o, value = s.slider, s.proxy and s.default or s.tbl[s.key]
            check("slider range of " .. s.variable, o.min < o.max and s.default >= o.min and s.default <= o.max
                and (s.default - o.min) % o.step == 0)
            check("saved value in range for " .. s.variable, value >= o.min and value <= o.max)
            check("slider label of " .. s.variable, type(o.format(value)) ~= "nil")
        elseif s.control == "dropdown" then
            local values = {}
            for _, item in ipairs(s.choices) do
                values[item.value] = true
                check("choice text of " .. s.variable, type(item.text) == "string" and item.text ~= "")
            end
            check("default is a choice of " .. s.variable, values[s.default] == true)
        elseif s.control == "checkbox" then
            check("checkbox default of " .. s.variable, type(s.default) == "boolean")
        end
    end
    for key in pairs(ns.DEFAULTS) do check("option on the panel: " .. key, byKey[key] ~= nil) end
    check("child options follow Sap mode", byKey.sapShowNo.parent == byKey.sapMode
        and byKey.sapUnverified.parent == byKey.sapMode and byKey.sapShowNo.predicate() == db.sapMode)
    check("five sections and the simulation", #W.headers == 6)
    check("panel registered", W.category ~= nil)

    -- Every control can be changed without an error, with icons on screen.
    W.units.nameplate1 = newUnit()
    W.units.target = W.units.nameplate1
    ns.Display:AddNamePlate("nameplate1")
    for _, s in ipairs(W.settings) do
        local old = s:GetValue()
        local ok, err = pcall(function()
            if s.control == "slider" then
                s:SetValue(s.slider.min)
                s:SetValue(s.slider.max)
            elseif s.control == "dropdown" then
                for _, item in ipairs(s.choices) do s:SetValue(item.value) end
            else
                s:SetValue(not old)
            end
            s:SetValue(old)
        end)
        check("changing " .. s.variable .. (ok and "" or (": " .. tostring(err))), ok)
    end
    local env = getfenv(ns.Options.Open)
    env.SlashCmdList.TARGETINCOMBAT()
    check("/tic opens the panel", W.opened == 1 and env.SLASH_TARGETINCOMBAT1 == "/tic")
    check("loaded line printed", #W.printed == 1)
    check("no error while changing options", #W.errors == 0)
end

------------------------------------------------------------------------ placement
local function suitePlacement()
    local ns = loadAddon("enUS", { iconSize = 30, plateIconSize = 18 })
    local db = ns.db
    W.units.nameplate1 = newUnit({ combat = true })
    ns.Display:AddNamePlate("nameplate1")
    local icon = iconOf("plate")
    local plate = W.plates.nameplate1
    local uf = plate.UnitFrame
    local bar = uf.HealthBarsContainer.healthBar
    local function at(name, point, anchor, relative, x, y)
        ns.Display:RefreshAll()
        local p = icon.point
        check(name, p ~= nil and p[1] == point and p[2] == anchor and p[3] == relative and p[4] == x and p[5] == y)
    end
    check("plate icon uses the nameplate size", icon.w == 18 and icon.h == 18)
    check("icon is a child of its plate", icon.parent == plate)
    at("left of the bar", "RIGHT", bar, "LEFT", -3, 0)
    db.platesOffsetX, db.platesOffsetY = 10, -6
    at("offsets move it", "RIGHT", bar, "LEFT", 7, -6)
    uf.RaidTargetFrame.shown = true
    at("past the raid marker", "RIGHT", uf.RaidTargetFrame, "LEFT", 7, -6)
    db.platesSide = 1
    at("right of the bar", "LEFT", bar, "RIGHT", 13, -6)
    uf.PlayerLevelDiffFrame.shown = true
    at("right of the level badge", "LEFT", uf.PlayerLevelDiffFrame, "RIGHT", 13, -6)
    uf.showOnlyName = true
    at("left of a name shown alone", "RIGHT", uf.name, "CENTER", 10 - 25 - 3, -6)
    uf.name.stringWidth = secret(50)
    at("secret name width: middle of the name", "RIGHT", uf.name, "CENTER", 10 - 3, -6)
    uf.name.stringWidth, uf.showOnlyName = 50, false
    db.platesOffsetX, db.platesOffsetY, db.platesSide = 0, 0, 0
    uf.RaidTargetFrame.shown = false
    at("back to the default spot", "RIGHT", bar, "LEFT", -3, 0)

    db.plateIconSize = 24
    ns.Display:ApplySize()
    check("resized on the fly", icon.w == 24 and icon.mark.w == 24 * 0.6 and icon.markBar.w == 24 * 0.6)
    local targetIcon = iconOf("target")
    check("target icon keeps its own size", targetIcon.w == 30)
    check("bars above the icon, timer above the bars", icon.coverBar.level == 2 and icon.markBar.level == 3
        and icon.greyBar.level == 4 and icon.crossBar.level == 5 and icon.cd.level == 6)
    check("bar spans: cover and mark 6-7, grey and X 7-8", icon.coverBar.min == 6 and icon.markBar.min == 6
        and icon.markBar.max == 7 and icon.greyBar.min == 7 and icon.crossBar.min == 7 and icon.crossBar.max == 8)
    check("mark and X come from the ready check", icon.mark.asset == "UI-LFG-PendingMark"
        and icon.markBar.asset == "UI-LFG-PendingMark" and icon.crossBar.asset == "UI-LFG-DeclineMark")

    -- A released icon is reused by the next plate, and a protected plate is skipped.
    ns.Display:RemoveNamePlate("nameplate1")
    check("released icon is hidden", not icon.shown)
    W.units.nameplate2 = newUnit({ combat = true })
    ns.Display:AddNamePlate("nameplate2")
    check("icon reused on another plate", icon.parent == W.plates.nameplate2 and icon.shown)
    W.forbidden = { nameplate3 = true }
    W.units.nameplate3 = newUnit()
    ns.Display:AddNamePlate("nameplate3")
    check("protected plate counted, no error", ns.Display.platesMissing == 1 and #W.errors == 0)
end

------------------------------------------------------------------------ truth table
local BLESSING_OF_FORTITUDE = 1243 -- a buff that changes nothing

local function suiteTruth()
    local ns, _, fire = loadAddon("enUS")
    local db, Rules = ns.db, ns.Rules
    local blocking = Rules.BLOCKING_AURAS
    local isBlocking = {}
    for _, id in ipairs(blocking) do isBlocking[id] = true end
    check("Berserker Rage blocks Sap", isBlocking[18499])
    check("Moonkin Form does not block Sap", not isBlocking[24858])
    check("the invulnerability potion blocks Sap", isBlocking[3169])

    db.enemyNPCs = true
    local u = newUnit()
    W.units.nameplate1, W.units.target = u, u
    fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local plateIcon, targetIcon = iconOf("plate"), iconOf("target")
    check("icons created", plateIcon ~= nil and targetIcon ~= nil)

    local function peace()
        if db.outOfCombatIcon == 0 then return "hidden" end
        return db.outOfCombatIcon == 1 and "zzz" or "swords"
    end
    -- What should be on screen, from the truth of the world and the options.
    local function expected()
        if u.combat then return db.combatIcon and "combat" or "hidden" end
        if not (W.class == "ROGUE" and W.knowsSap and db.sapMode) then return peace() end
        local found, unverifiable = false, false
        for _, id in ipairs(blocking) do
            if auraHidden(id) then
                unverifiable = true
            elseif hasAura(u, id) then
                found = true
            end
        end
        local typeKnown = not W.secretIdentity
        if typeKnown and u.typeId ~= 7 then return db.sapShowNo and "no" or peace() end
        if found then return db.sapShowNo and "no" or peace() end
        if unverifiable and not db.sapUnverified then return peace() end
        if u.typeId ~= 7 then
            -- Secret type: only the bars know. Types above the humanoid id keep their X.
            if db.sapShowNo or u.typeId > 7 then return "no" end
            return "hidden"
        end
        local look = (W.stealthed and W.usable and u.inRange) and "ready" or "far"
        return unverifiable and (look .. "?") or look
    end

    local auraSets = {
        {}, { 642 }, { 18499 }, { 24858 }, { 768 }, { 11958 }, { BLESSING_OF_FORTITUDE },
        { BLESSING_OF_FORTITUDE, 1022 },
    }
    local openSets = { {}, "all", { [11958] = true } }
    local optionSets = {
        {},
        { combatIcon = false },
        { sapShowNo = false },
        { sapUnverified = false },
        { sapUnverified = false, sapShowNo = false, outOfCombatIcon = 1 },
        { outOfCombatIcon = 2, combatIcon = false },
        { sapMode = false },
    }
    local nowSets = { { true, true }, { true, false }, { false, true } }
    local defaults = {}
    for key, value in pairs(ns.DEFAULTS) do defaults[key] = value end
    defaults.enemyNPCs = true

    local cases, wrong = 0, 0
    for _, options in ipairs(optionSets) do
        for key, value in pairs(defaults) do db[key] = value end
        for key, value in pairs(options) do db[key] = value end
        for _, hidden in ipairs({ false, true }) do
            for _, secretIdentity in ipairs({ false, true }) do
                for _, open in ipairs(openSets) do
                    W.aurasHidden, W.secretIdentity = hidden, secretIdentity
                    W.spellOpen = {}
                    if open == "all" then
                        for _, id in ipairs(blocking) do W.spellOpen[id] = true end
                    else
                        for id in pairs(open) do W.spellOpen[id] = true end
                    end
                    for _, typeId in ipairs({ 1, 3, 6, 7, 9, 11 }) do
                        for _, auras in ipairs(auraSets) do
                            for _, combat in ipairs({ false, true }) do
                                for _, now in ipairs(nowSets) do
                                    u.typeId, u.combat = typeId, combat
                                    u.player = typeId == 7
                                    u.auras = {}
                                    for i, id in ipairs(auras) do u.auras[i] = { spellId = id, name = "Aura" .. id } end
                                    W.stealthed, u.inRange = now[1], now[2]
                                    W.time = W.time + 0.2
                                    local ok, err = pcall(W.refresh)
                                    if ok and #W.errors > 0 then ok, err = false, table.remove(W.errors) end
                                    local want = expected()
                                    local gotPlate = ok and Seen(plateIcon) or ("error: " .. tostring(err))
                                    local gotTarget = ok and Seen(targetIcon) or gotPlate
                                    cases = cases + 1
                                    if gotPlate ~= want or gotTarget ~= want then
                                        wrong = wrong + 1
                                        if wrong <= 12 then
                                            print(("FAIL truth: hidden=%s secretType=%s type=%d auras=%s combat=%s stealth=%s range=%s -> plate %s, target %s, want %s")
                                                :format(tostring(hidden), tostring(secretIdentity), typeId, table.concat(auras, "+"),
                                                    tostring(combat), tostring(now[1]), tostring(now[2]), gotPlate, gotTarget, want))
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    check(("truth table: %d of %d cases wrong"):format(wrong, cases), wrong == 0)
    return cases
end

------------------------------------------------------------------------ rules, case by case
local function suiteCases()
    local ns, _, fire = loadAddon("enUS")
    local db = ns.db
    local u = newUnit()
    W.units.nameplate1, W.units.target = u, u
    fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local icon, targetIcon = iconOf("plate"), iconOf("target")
    local function seen()
        W.time = W.time + 0.2
        W.refresh()
        return Seen(icon)
    end

    check("sappable player in range: ready", seen() == "ready")
    u.auras = { { spellId = 24858, name = "Moonkin Form" } }
    check("moonkin stays sappable", seen() == "ready")
    u.auras = { { spellId = 18499, name = "Berserker Rage" } }
    check("Berserker Rage: not sappable", seen() == "no")

    -- A battleground match: buffs hidden, type readable.
    W.aurasHidden = true
    check("match, buffs hidden: ready with the ?", seen() == "ready?")
    check("match: the target icon agrees", Seen(targetIcon) == "ready?")
    u.inRange = false
    check("match, out of range: far with the ?", seen() == "far?")
    u.inRange = true
    u.combat = true
    check("match, enemy in combat: red swords", seen() == "combat")
    u.combat = false
    u.typeId, u.auras = 1, {}
    check("match, druid in cat form (a beast): certain no, without ?", seen() == "no")
    u.typeId = 7
    db.sapUnverified = false
    check("match, option off: nothing, as before", seen() == "hidden")
    db.sapUnverified = true
    W.spellOpen = { [18499] = true }
    u.auras = { { spellId = 18499 } }
    check("match, a buff the client never hides is still seen", seen() == "no")
    u.auras = {}
    for _, id in ipairs(ns.Rules.BLOCKING_AURAS) do W.spellOpen[id] = true end
    check("match, every blocking buff answerable: no ? needed", seen() == "ready")
    W.spellOpen = {}

    -- Our Sap, in the open and in a match.
    W.aurasHidden = false
    u.auras = { { spellId = 6770, name = "Sap", harmful = true, sourceUnit = "player",
        expirationTime = W.time + 20, duration = 25 } }
    check("our Sap shows its timer", seen() == "ready" and icon.cd.shown and icon.cd.cooldown[2] == 25
        and tonumber(icon.timer.text) ~= nil)
    u.auras[1].sourceUnit = "party1"
    check("another rogue's Sap: no timer", seen() == "ready" and not icon.cd.shown)
    W.aurasHidden = true
    u.auras[1].sourceUnit = "player"
    check("match, Sap debuff hidden: no timer, icon with ?", seen() == "ready?" and not icon.cd.shown)
    W.spellOpen = { [6770] = true }
    check("match, Sap debuff answerable: timer back", seen() == "ready" and icon.cd.shown)
    u.auras[1].sourceUnit = "party1"
    check("match, answerable but not ours: no timer", seen() == "ready?" and not icon.cd.shown)
    W.spellOpen, W.aurasHidden, u.auras = {}, false, {}

    -- Fropsy's setup: no swords, no X, Sap icons only.
    db.combatIcon, db.sapShowNo = false, false
    u.combat = true
    check("swords hidden", seen() == "hidden")
    u.combat = false
    check("sappable still shown", seen() == "ready")
    u.typeId = 1
    check("X hidden", seen() == "hidden")
    u.typeId = 7
    db.combatIcon, db.sapShowNo = true, true

    -- Not a rogue: combat only.
    W.class = "MAGE"
    fire("SPELLS_CHANGED")
    check("not a rogue, out of combat: nothing", seen() == "hidden")
    u.combat = true
    check("not a rogue, in combat: swords", seen() == "combat")
    u.combat = false
    W.class = "ROGUE"
    fire("SPELLS_CHANGED")

    -- Simulation, on the target only.
    local sim = ns.sim
    sim.enabled = true
    local looks = { [0] = "hidden", "no", "ready", "ready", "ready?" }
    for value = 0, 4 do
        sim.sap = value
        check("simulation Sap " .. value, seen() == looks[value])
    end
    check("simulated Sap timer runs", (function() sim.sap = 3 seen() return icon.cd.shown end)())
    sim.sap, sim.combat = 0, 1
    check("simulation in combat", seen() == "combat")
    db.combatIcon = false
    check("simulation follows the options", seen() == "hidden")
    db.combatIcon, sim.enabled, sim.combat = true, false, 0

    -- Filters and odd units.
    u.attack, u.player = false, true
    check("friendly unit hidden by default on plates", seen() == "hidden")
    db.friendly, db.outOfCombatIcon = true, 1
    check("friendly unit out of combat: Zzz when asked", seen() == "zzz")
    db.friendly, db.outOfCombatIcon = false, 0
    u.attack = true
    u.dead = true
    check("dead unit: nothing", seen() == "hidden")
    u.dead = false
    W.compareBlocked = true
    check("unit comparison refused by the client: no error", seen() == "ready")
    W.compareBlocked = false
    db.nameplates = false
    check("nameplates switched off", seen() == "hidden" and Seen(targetIcon) == "ready")
    db.nameplates = true

    -- A client that refuses the secret bar value: show what an unknown unit shows.
    W.secretIdentity = true
    rawset(icon.coverBar, "SetValue", function(_, v) if issecretvalue(v) then error("refused") end end)
    check("refused secret bar value: nothing shown, no error", seen() == "hidden")
    rawset(icon.coverBar, "SetValue", nil)
    check("accepted again", seen() == "ready")
    W.secretIdentity = false
    check("no error reported so far", #W.errors == 0)

    -- A call that raises on a restricted map: icon hidden, reported once, never repeated.
    local env = getfenv(ns.Rules.GetState)
    local realCombat = env.UnitAffectingCombat
    env.UnitAffectingCombat = function() error("blocked on this map") end
    check("refresh error: icons hidden", seen() == "hidden" and Seen(targetIcon) == "hidden")
    seen()
    check("refresh error reported once", #W.errors == 1 and W.errors[1]:find("blocked on this map", 1, true) ~= nil)
    env.UnitAffectingCombat = realCombat
    W.errors = {}
    check("icons back once the call works", seen() == "ready" and Seen(targetIcon) == "ready")

    -- The question "is this aura secret" raising counts as a hidden list: the per spell
    -- query settles it when it answers, and the ? says so when it does not.
    local realAsk = env.C_Secrets.ShouldUnitAuraIndexBeSecret
    env.C_Secrets.ShouldUnitAuraIndexBeSecret = function() error("no aura access") end
    check("aura question raising, spells answer: verified", seen() == "ready" and #W.errors == 0)
    local realSpellAsk = env.C_Secrets.ShouldSpellAuraBeSecret
    env.C_Secrets.ShouldSpellAuraBeSecret = function() error("no aura access") end
    check("both questions raising: unverified, no error", seen() == "ready?" and #W.errors == 0)
    env.C_Secrets.ShouldUnitAuraIndexBeSecret = realAsk
    env.C_Secrets.ShouldSpellAuraBeSecret = realSpellAsk
    -- A client without the per spell query: hidden buffs stay unverified.
    local realGet = env.C_UnitAuras.GetUnitAuraBySpellID
    env.C_UnitAuras.GetUnitAuraBySpellID = nil
    W.aurasHidden = true
    for _, id in ipairs(ns.Rules.BLOCKING_AURAS) do W.spellOpen[id] = true end
    check("no per spell query: unverified, no error", seen() == "ready?" and #W.errors == 0)
    env.C_UnitAuras.GetUnitAuraBySpellID = realGet
    W.aurasHidden, W.spellOpen = false, {}
end

------------------------------------------------------------------------ dev trace
local function suiteTrace()
    local ns, _, fire = loadAddon("frFR")
    if not ns.Trace then return false end
    local u = newUnit()
    W.units.target = u
    local sample = W.sample
    sample()
    sample() -- same row: not stored twice
    W.aurasHidden = true
    sample()
    W.secretIdentity = true
    u.auras = { { spellId = 6770, harmful = true, sourceUnit = "player", expirationTime = 120, duration = 25 } }
    sample()
    u.attack = false
    u.auras = { { spellId = 768, name = "Cat Form" } }
    W.aurasHidden, W.secretIdentity, u.typeId = false, false, 1
    sample()
    fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 2)
    fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 2) -- combat: counted only
    fire("PVP_MATCH_COMPLETE")
    local db = ns.db
    check("trace rows are plain strings", #db.trace == 4 and (function()
        for _, row in ipairs(db.trace) do if type(row) ~= "string" then return false end end
        return true
    end)())
    local facts = 0
    for fact, entry in pairs(db.traceFacts) do
        facts = facts + 1
        check("fact is a plain string with a count", type(fact) == "string" and entry.n >= 1)
    end
    check("one fact per situation", facts == 4)
    check("trace has no error row", not table.concat(db.trace, "\n"):find("trace error", 1, true))
    check("match row names the restriction and the hidden buffs", db.trace[2]:find("restr=PvPMatch", 1, true)
        and db.trace[2]:find("aura1Secret=true", 1, true) and db.trace[2]:find("+unverified", 1, true))
    check("secret type row", db.trace[3]:find("id=secret number", 1, true) and db.trace[3]:find("+secretType", 1, true))
    check("form row sets the buff against the type", db.trace[4]:find("id=1", 1, true) and db.trace[4]:find("forms=768", 1, true))
    check("two events listed, combat counted", #db.traceEvents == 2 and db.traceEvents[2]:find("combatFlips=1", 1, true))
    check("no error from the trace", #W.errors == 0)
    return true
end

------------------------------------------------------------------------ run
local keys = suiteTexts()
suiteOptions("enUS")
suiteOptions("frFR")
suitePlacement()
local cases = suiteTruth()
suiteCases()
local traced = suiteTrace()

print(("%d checks, %d texts, %d truth cases, dev trace %s"):format(checks, keys, cases,
    traced and "checked" or "not in this build"))
print(fails == 0 and "ALL OK" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)

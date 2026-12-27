local _, ns = ...

-- Icons on nameplates and next to the target portrait.
local Display = {}
ns.Display = Display

local STATE = ns.Rules.STATE
local IsSecret = ns.Rules.IsSecret
local COMBAT_ATLAS = "UI-HUD-UnitFrame-Player-CombatIcon"
local SAP_ICON = "Interface\\Icons\\Ability_Sap"
local CROSS_ATLAS = "UI-LFG-DeclineMark" -- the red X of the ready check
local MARK_ATLAS = "UI-LFG-PendingMark"  -- the yellow ? of the ready check
-- Corner rounding masks shipped with the addon, Round10 .. Round100 (100 = circle).
local ROUND_MASK = "Interface\\AddOns\\TargetInCombat\\Media\\Round%d"
local SQUARE_SWIPE = "Interface\\Buttons\\WHITE8X8"
local REST_ATLAS = "UI-HUD-UnitFrame-Player-Rest-Flipbook" -- the player frame's Zzz, 7x6 frames
local CLAMP = "CLAMPTOBLACKADDITIVE"
-- The icon art minus its border fills the icon, as SetTexCoord(0.08, 0.92) does.
local ART_SCALE = 1 / 0.84
-- The ? sits on the top right corner, at this share of the icon size.
local MARK_SCALE = 0.6

local plateIcons = {}   -- unit token -> icon frame
local pool = {}         -- released nameplate icons
local targetIcon

local function PlaceMark(region, icon)
    region:SetPoint("CENTER", icon, "TOPRIGHT", -2, -2)
end

-- On an addon-restricted map (dungeons, raids) the creature type of NPCs is a secret
-- number: addon code cannot read it, compare it, or even build a texture path from it
-- (SetTexture refuses a secret string). StatusBar:SetValue does accept it, so bars
-- spanning one unit each turn it into a picture without the addon reading it.
-- The icon itself wears the grey "not sappable" look with its red X. The cover bar
-- (6 to 7, full from id 7 up) paints the live Sap look over it, and the mark bar (same
-- span) the ? of hidden buffs. The grey and X bars (7 to 8, full from id 8 up) paint the
-- "not sappable" look back on top. Only a humanoid (7) ends up looking sappable.
-- layout: "art" (icon art, clipped to the icon), "fill" (the whole icon), "mark" (the ?).
local function CreateTypeBar(icon, minValue, asset, layout)
    local bar = CreateFrame("StatusBar", nil, icon)
    bar:SetMinMaxValues(minValue, minValue + 1)
    bar:SetValue(minValue)
    bar.assetOk = bar:SetStatusBarTexture(asset) -- for the dev trace
    if layout == "art" then
        -- Icon art: drawn larger so its border falls outside the icon, then clipped
        -- back to the icon (and its rounding) by a mask.
        bar.art = true
        bar:SetPoint("CENTER")
        bar.clip = bar:CreateMaskTexture()
        bar.clip:SetAllPoints(icon)
        bar.clip:SetTexture(SQUARE_SWIPE, CLAMP, CLAMP)
        bar:GetStatusBarTexture():AddMaskTexture(bar.clip)
    elseif layout == "mark" then
        PlaceMark(bar, icon)
    else
        bar:SetAllPoints()
    end
    bar:Hide()
    return bar
end

local function CreateIcon(parent, kind)
    local icon = CreateFrame("Frame", nil, parent)
    icon.kind = kind -- "plate" or "target", each has its own size and rounding
    icon:SetFrameStrata("HIGH")
    icon.tex = icon:CreateTexture(nil, "OVERLAY")
    icon.tex:SetAllPoints()
    icon.mask = icon:CreateMaskTexture()
    icon.mask:SetAllPoints()
    icon.cross = icon:CreateTexture(nil, "OVERLAY", nil, 7)
    icon.cross:SetAtlas(CROSS_ATLAS)
    icon.cross:SetAllPoints()
    icon.cross:Hide()
    -- Sappable as far as the creature type goes, but the client hides the unit's buffs:
    -- an immunity cannot be ruled out.
    icon.mark = icon:CreateTexture(nil, "OVERLAY", nil, 6)
    icon.mark:SetAtlas(MARK_ATLAS)
    PlaceMark(icon.mark, icon)
    icon.mark:Hide()

    -- Secret creature type: see CreateTypeBar. Listed bottom to top.
    icon.coverBar = CreateTypeBar(icon, 6, SAP_ICON, "art")
    icon.markBar = CreateTypeBar(icon, 6, MARK_ATLAS, "mark")
    icon.greyBar = CreateTypeBar(icon, 7, SAP_ICON, "art")
    icon.greyBar:SetStatusBarDesaturated(true)
    icon.greyBar:SetStatusBarColor(0.6, 0.6, 0.6)
    icon.crossBar = CreateTypeBar(icon, 7, CROSS_ATLAS, "fill")
    icon.typeBars = { icon.coverBar, icon.markBar, icon.greyBar, icon.crossBar }

    icon.zzz = icon:CreateTexture(nil, "OVERLAY")
    icon.zzz:SetAtlas(REST_ATLAS)
    icon.zzz:SetAllPoints()
    icon.zzz:Hide()
    icon.zzzAnim = icon:CreateAnimationGroup()
    icon.zzzAnim:SetLooping("REPEAT")
    local flip = icon.zzzAnim:CreateAnimation("FlipBook")
    flip:SetTarget(icon.zzz)
    flip:SetFlipBookRows(7)
    flip:SetFlipBookColumns(6)
    flip:SetFlipBookFrames(42)
    flip:SetDuration(1.5)

    -- Time left on our Sap: clock sweep plus seconds written on top.
    icon.cd = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cd:SetAllPoints()
    icon.cd:SetHideCountdownNumbers(true)
    icon.cd:SetDrawEdge(false)
    icon.cd:Hide()
    icon.timer = icon.cd:CreateFontString(nil, "OVERLAY")
    icon.timer:SetPoint("CENTER", 0, 0)
    icon.timer:SetTextColor(1, 0.9, 0.2)

    icon.corner = 0
    icon.cd:SetSwipeTexture(SQUARE_SWIPE, 0, 0, 0, 0.6)

    icon:Hide()
    return icon
end

local function ApplyShape(icon)
    local corner = icon.kind == "plate" and ns.db.cornerPlates or ns.db.cornerTarget
    corner = math.floor((corner or 0) / 10 + 0.5) * 10
    if corner == icon.corner then return end
    if icon.corner > 0 then icon.tex:RemoveMaskTexture(icon.mask) end
    icon.corner = corner
    local path = corner > 0 and ROUND_MASK:format(corner) or SQUARE_SWIPE
    if corner > 0 then
        icon.mask:SetTexture(path, CLAMP, CLAMP)
        icon.tex:AddMaskTexture(icon.mask)
    end
    for _, bar in ipairs(icon.typeBars) do
        if bar.clip then bar.clip:SetTexture(path, CLAMP, CLAMP) end
    end
    icon.cd:SetSwipeTexture(path, 0, 0, 0, 0.6)
    icon.cd:SetSwipeColor(0, 0, 0, 0.6)
end

-- Type bars above the icon's own textures, the Sap timer above the bars. Checked on
-- every refresh: moving a plate icon to another nameplate can change its level.
local function Restack(icon)
    local base = icon:GetFrameLevel()
    if icon.stackBase == base then return end
    icon.stackBase = base
    for i, bar in ipairs(icon.typeBars) do bar:SetFrameLevel(base + i) end
    icon.cd:SetFrameLevel(base + #icon.typeBars + 1)
end

local function ShowSapTimer(icon, expires, duration)
    if not expires then
        if icon.cdExpires then
            icon.cdExpires = nil
            icon.cd:Clear()
            icon.cd:Hide()
        end
        return
    end
    if icon.cdExpires ~= expires then
        icon.cdExpires = expires
        icon.cd:Show()
        icon.cd:SetCooldown(expires - duration, duration)
    end
    local left = expires - GetTime()
    icon.timer:SetText(left > 0 and tostring(math.ceil(left)) or "")
end

local function FeedTypeBars(icon, secretType)
    for _, bar in ipairs(icon.typeBars) do bar:SetValue(secretType) end
end

-- Shows the type bars fed with the secret creature type; the cover bar takes the live
-- Sap look, and the mark bar shows only when the buffs are hidden too. Returns false
-- when the client refuses the secret value.
-- A secret may be tested with "if x then" but never compared, not even to nil.
local function ShowTypeBars(icon, secretType, ready, marked)
    local cover = icon.coverBar
    cover:SetStatusBarDesaturated(not ready)
    local shade = ready and 1 or 0.8
    cover:SetStatusBarColor(shade, shade, shade)
    local ok, err = pcall(FeedTypeBars, icon, secretType)
    icon.typeStatus = ok and "ok" or err -- for the dev trace
    for _, bar in ipairs(icon.typeBars) do
        bar:SetShown(ok and (marked or bar ~= icon.markBar))
    end
    icon.typeShown = ok
    return ok
end

local function HideTypeBars(icon)
    icon.typeStatus = nil
    if not icon.typeShown then return end
    icon.typeShown = false
    for _, bar in ipairs(icon.typeBars) do bar:Hide() end
end

local function Apply(icon, state, expires, duration, secretType, unverified)
    ApplyShape(icon)
    Restack(icon)
    local sap = state == STATE.SAP_READY or state == STATE.SAP_FAR
    local marked = (unverified and sap) == true
    -- Sappable but the creature type is secret (dungeons, raids): the bars decide.
    local typed = (secretType and sap) == true
    if typed and not ShowTypeBars(icon, secretType, state == STATE.SAP_READY, marked) then
        -- Refused: show what an unknown unit shows rather than a guess.
        typed, marked = false, false
        state = ns.db.outOfCombatIcon > 0 and STATE.PEACE or STATE.NONE
    end
    if not typed then HideTypeBars(icon) end
    ShowSapTimer(icon, state ~= STATE.NONE and expires or nil, duration)
    if state == STATE.NONE then
        icon:Hide()
        return
    end

    local tex = icon.tex
    -- With a secret type the icon wears the "not sappable" look, under the bars.
    local look = typed and STATE.SAP_NO or state
    -- Out of combat shows either the animated Zzz or grey swords, per the option.
    local resting = state == STATE.PEACE and ns.db.outOfCombatIcon ~= 2
    -- With a secret type and the red X switched off, the icon keeps nothing of its own and
    -- only the bars draw. They cannot erase, so the types above the humanoid id (mechanical,
    -- critter, totem) still get their X painted over the Sap look.
    local bare = typed and not ns.db.sapShowNo
    icon.cross:SetShown(look == STATE.SAP_NO and not bare)
    -- With a secret type the mark bar draws the ?, so that a non humanoid never wears it.
    icon.mark:SetShown(marked and not typed)
    icon.zzz:SetShown(resting)
    tex:SetShown(not resting and not bare)
    if resting then
        if not icon.zzzAnim:IsPlaying() then icon.zzzAnim:Play() end
    else
        icon.zzzAnim:Stop()
    end

    if resting then
        icon:SetAlpha(1)
    elseif state == STATE.COMBAT or state == STATE.PEACE then
        -- The atlas is silver: tint it red in combat, leave it grey out of combat.
        tex:SetAtlas(COMBAT_ATLAS)
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetDesaturated(true)
        if state == STATE.COMBAT then
            tex:SetVertexColor(1, 0.15, 0.15)
            icon:SetAlpha(1)
        else
            tex:SetVertexColor(0.8, 0.8, 0.8)
            icon:SetAlpha(0.6)
        end
    else
        tex:SetTexture(SAP_ICON)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if look == STATE.SAP_READY then
            tex:SetDesaturated(false)
            tex:SetVertexColor(1, 1, 1)
            icon:SetAlpha(1)
        elseif look == STATE.SAP_FAR then
            tex:SetDesaturated(true)
            tex:SetVertexColor(0.8, 0.8, 0.8)
            icon:SetAlpha(0.8)
        else -- SAP_NO: grey Sap under a red X, never mistaken for "too far"
            tex:SetDesaturated(true)
            tex:SetVertexColor(0.6, 0.6, 0.6)
            icon:SetAlpha(1)
        end
    end
    icon:Show()
end

-- Nameplate spot, per the "Icon side" option:
--  left:  left of the health bar, or left of the raid marker when there is one
--         (Forever puts the raid marker exactly where our icon would sit);
--  right: right of the level badge, or right of the bar when no badge is shown.
-- Friendly players can be shown as a name only: the bar is hidden then, so sit
-- left of the name text (the raid marker goes above the name in that mode).
-- The two offset options then move the icon from that spot.
local function Shown(frame)
    return frame and frame:IsShown() and frame
end

-- Questie parks an unnamed child frame (with an .Icon texture) on the left of
-- the plate for quest NPCs. Find it so our icon can sit beyond it.
local function QuestieFrame(plate)
    for i = 1, plate:GetNumChildren() do
        local child = select(i, plate:GetChildren())
        if child ~= nil and child.Icon and child.Icon.GetTexture and child:IsShown()
            and child.Icon:GetTexture() then
            return child
        end
    end
end

local function AnchorPlateIcon(icon)
    local plate = icon.plate
    local uf = plate.UnitFrame
    local right = ns.db.platesSide == 1
    local mode, anchor
    if uf and uf.IsShowOnlyName and uf:IsShowOnlyName() and uf.name then
        mode, anchor = "name", uf.name
    elseif uf and uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar then
        if right then
            local level = Shown(uf.PlayerLevelDiffFrame)
            mode, anchor = "right", level or uf.HealthBarsContainer.healthBar
        else
            local blocker = QuestieFrame(plate) or Shown(uf.RaidTargetFrame)
            mode, anchor = "left", blocker or uf.HealthBarsContainer.healthBar
        end
    elseif plate.unitFrame and plate.unitFrame.healthBar then -- Plater
        mode, anchor = right and "right" or "left", plate.unitFrame.healthBar
    else
        mode, anchor = "left", plate
    end

    -- The name string can be wider than its text, so measure the text itself. The client
    -- can keep that width secret: sit at the middle of the name then.
    local offset = mode == "name" and anchor:GetStringWidth() or 0
    if IsSecret(offset) then offset = 0 end
    local dx, dy = ns.db.platesOffsetX, ns.db.platesOffsetY
    if icon.anchorMode == mode and icon.anchorTo == anchor and icon.anchorOffset == offset
        and icon.anchorX == dx and icon.anchorY == dy then
        return
    end
    icon.anchorMode, icon.anchorTo, icon.anchorOffset = mode, anchor, offset
    icon.anchorX, icon.anchorY = dx, dy

    icon:ClearAllPoints()
    if mode == "name" then
        icon:SetPoint("RIGHT", anchor, "CENTER", dx - offset / 2 - 3, dy)
    elseif mode == "right" then
        icon:SetPoint("LEFT", anchor, "RIGHT", dx + 3, dy)
    else
        icon:SetPoint("RIGHT", anchor, "LEFT", dx - 3, dy)
    end
end

local function UpdatePlate(unit, icon)
    local state, expires, duration, secretType, unverified = STATE.NONE, nil, nil, nil, nil
    if ns.db.nameplates then
        state, expires, duration, secretType, unverified = ns.Rules:GetState(unit, true)
    end
    if state ~= STATE.NONE then AnchorPlateIcon(icon) end
    Apply(icon, state, expires, duration, secretType, unverified)
end

local function UpdateTarget(_, icon)
    local state, expires, duration, secretType, unverified = STATE.NONE, nil, nil, nil, nil
    if ns.db.targetFrame then
        state, expires, duration, secretType, unverified = ns.Rules:GetState("target", false)
    end
    Apply(icon, state, expires, duration, secretType, unverified)
end

-- The icons refresh five times a second, on maps where the client restricts what an addon
-- may read. Whatever a refresh trips on there must not repeat at that rate: the icon hides
-- and each distinct error reaches the game's error handler once.
local reported = {}
local function Guarded(update, icon, unit)
    local ok, err = pcall(update, unit, icon)
    if ok then return end
    icon:Hide()
    err = tostring(err)
    if not reported[err] then
        reported[err] = true
        geterrorhandler()(err)
    end
end

local function RefreshPlate(unit, icon)
    Guarded(UpdatePlate, icon, unit)
end

local function RefreshTarget()
    Guarded(UpdateTarget, targetIcon)
end

local targetPortrait

function Display:Init()
    local container = TargetFrame and TargetFrame.TargetFrameContainer
    targetPortrait = container and container.Portrait
    if targetPortrait then
        targetIcon = CreateIcon(TargetFrame, "target")
        self:ApplyTargetPosition()
    end
    self:ApplySize()
end

-- The icon sits on the ring around the round portrait. Angle in degrees,
-- 0 at the top, growing clockwise.
function Display:ApplyTargetPosition()
    if not targetIcon then return end
    local radius = targetPortrait:GetWidth() / 2 + 2
    local angle = math.rad(ns.db.targetAngle)
    targetIcon:ClearAllPoints()
    targetIcon:SetPoint("CENTER", targetPortrait, "CENTER",
        radius * math.sin(angle), radius * math.cos(angle))
end

local function Resize(icon)
    local size = icon.kind == "plate" and ns.db.plateIconSize or ns.db.iconSize
    if icon.size == size then return end
    icon.size = size
    icon:SetSize(size, size)
    for _, bar in ipairs(icon.typeBars) do
        if bar.art then bar:SetSize(size * ART_SCALE, size * ART_SCALE) end
    end
    icon.mark:SetSize(size * MARK_SCALE, size * MARK_SCALE)
    icon.markBar:SetSize(size * MARK_SCALE, size * MARK_SCALE)
    icon.timer:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.6)), "OUTLINE")
end

-- The target portrait and the nameplates each have their own icon size.
function Display:ApplySize()
    if targetIcon then Resize(targetIcon) end
    for _, icon in pairs(plateIcons) do Resize(icon) end
    for _, icon in ipairs(pool) do Resize(icon) end
end

-- For the dev trace: the target icon's last mask outcome, and plates seen or refused.
Display.platesAdded, Display.platesMissing = 0, 0
function Display:TargetTypeStatus()
    if not targetIcon then return "no target icon", false, nil, nil end
    return targetIcon.typeStatus, targetIcon:IsShown(), targetIcon.crossBar.assetOk,
        targetIcon.markBar.assetOk
end

function Display:AddNamePlate(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then -- forbidden plates are out of reach
        self.platesMissing = self.platesMissing + 1
        return
    end
    self.platesAdded = self.platesAdded + 1
    local icon = plateIcons[unit] or table.remove(pool) or CreateIcon(plate, "plate")
    icon:SetParent(plate)
    icon:SetFrameStrata("HIGH")
    Resize(icon)
    icon.plate = plate
    icon.anchorMode = nil
    plateIcons[unit] = icon
    self:RefreshUnit(unit)
end

function Display:RemoveNamePlate(unit)
    local icon = plateIcons[unit]
    if not icon then return end
    icon:Hide()
    icon:ClearAllPoints()
    icon.plate = nil
    plateIcons[unit] = nil
    pool[#pool + 1] = icon
end

function Display:RefreshUnit(unit)
    if not unit then return end
    local icon = plateIcons[unit]
    if icon then RefreshPlate(unit, icon) end
    if targetIcon and (unit == "target" or ns.Rules.IsSameUnit(unit, "target")) then
        RefreshTarget()
    end
end

function Display:RefreshAll()
    for unit, icon in pairs(plateIcons) do
        RefreshPlate(unit, icon)
    end
    if targetIcon then
        RefreshTarget()
    end
end

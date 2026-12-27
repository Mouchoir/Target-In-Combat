local _, ns = ...

-- Decides what a unit shows. Pure logic, no frames.
local Rules = {}
ns.Rules = Rules

local STATE = {
    NONE = 0,       -- nothing to show
    COMBAT = 1,     -- in combat
    PEACE = 2,      -- out of combat (only shown when the option is on)
    SAP_NO = 3,     -- out of combat but Sap cannot land (type, form, immunity)
    SAP_FAR = 4,    -- sappable, but out of range or the rogue cannot cast it now
    SAP_READY = 5,  -- Sap would land right now
}
Rules.STATE = STATE

local SAP_SPELL_ID = 6770 -- rank 1; range and usability checks by name follow the best rank known
local SAP_IDS = { 6770, 2070, 11297 }
local sapIds = {}
for _, id in ipairs(SAP_IDS) do sapIds[id] = true end
local HUMANOID = 7         -- UnitCreatureType id, locale independent

-- Buffs that stop Sap on a humanoid, from the game's own spell data (tools/sap_blockers.py).
-- Sap is a physical ability with the "sapped" mechanic that only targets humanoids, so what
-- stops it is an immunity to physical spells, to every school or to that mechanic, or a
-- shapeshift into a beast. Matched by spell id only: a name is shared by spells that do
-- something else (the Spirit of Redemption talent, quest disguises called Bear Form).
-- Moonkin Form is not here on purpose: a moonkin stays a humanoid and Sap lands.
local BLOCKING_AURAS = {
    642, 1020, 13874,           -- Divine Shield
    498, 5573, 13007, 1213300,  -- Divine Protection
    1022, 5599, 10278, 442948,  -- Blessing of Protection
    23415,                      -- Improved Blessing of Protection
    11958, 27619,               -- Ice Block
    19753,                      -- Divine Intervention
    18499,                      -- Berserker Rage: immune to Fear, Sap and Incapacitate
    3169,                       -- Invulnerability (Limited Invulnerability Potion)
    6724,                       -- Light of Elune
    17624, 435195, 470108,      -- Petrification (Flask of Petrification)
    27827,                      -- Spirit of Redemption
    -- Beast forms. The creature type says so already; this is a second look.
    768,                        -- Cat Form
    5487, 9634,                 -- Bear Form, Dire Bear Form
    783,                        -- Travel Form
    1066,                       -- Aquatic Form
    2645,                       -- Ghost Wolf
}
Rules.BLOCKING_AURAS = BLOCKING_AURAS -- for the dev trace

local blockingIds = {}
for _, id in ipairs(BLOCKING_AURAS) do blockingIds[id] = true end
local sapName
local isRogue

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end
Rules.IsSecret = IsSecret

-- UnitIsUnit on an addon-restricted map can refuse the comparison or answer with a
-- secret, and always does for compound tokens such as "targettarget". An answer we
-- cannot read counts as two different units.
function Rules.IsSameUnit(unit1, unit2)
    if C_Secrets and C_Secrets.CanCompareUnitTokens
        and not C_Secrets.CanCompareUnitTokens(unit1, unit2) then
        return false
    end
    local ok, same = pcall(UnitIsUnit, unit1, unit2)
    if not ok or IsSecret(same) then return false end
    return same
end
local IsSameUnit = Rules.IsSameUnit

function Rules:Init()
    local _, class = UnitClass("player")
    isRogue = class == "ROGUE"
    sapName = C_Spell.GetSpellName(SAP_SPELL_ID)
end

-- True when the player is a rogue who knows Sap and has the mode on.
function Rules:SapModeActive()
    return isRogue and ns.db.sapMode and sapName ~= nil and C_Spell.GetSpellInfo(sapName) ~= nil
end

-- Reads aura i, or returns nil, true when the client keeps it secret. In a battleground
-- match, and while the player is in combat, Forever restricts auras, and querying a secret
-- one raises an error instead of returning a secret value, so ask first.
local function ReadAura(unit, i, filter)
    local ask = C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
    if ask then
        local asked, secret = pcall(ask, unit, i, filter)
        if not asked or IsSecret(secret) or secret then return nil, true end
    end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
    if not ok or IsSecret(aura) then return nil, true end
    return aura, false
end

-- Whether the client hides the aura of this spell right now. Some spells are never hidden,
-- even while the aura lists are. Asked once per spell and per frame, whatever the unit.
local hiddenAt
local hiddenSpells = {}
local function SpellAuraHidden(id)
    local now = GetTime()
    if hiddenAt ~= now then
        hiddenAt = now
        wipe(hiddenSpells)
    end
    local hidden = hiddenSpells[id]
    if hidden == nil then
        local ask = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
        if ask and C_UnitAuras.GetUnitAuraBySpellID then
            local ok, answer = pcall(ask, id)
            hidden = not ok or IsSecret(answer) or answer ~= false
        else
            hidden = true
        end
        hiddenSpells[id] = hidden
    end
    return hidden
end

-- The aura of one spell on the unit, for a spell the client does not hide right now.
-- Returns the aura or nil, and true when the answer is hidden after all.
local function ReadSpellAura(unit, id)
    if SpellAuraHidden(id) then return nil, true end
    local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, id)
    if not ok or IsSecret(aura) then return nil, true end
    return aura, false
end

-- Returns true when a blocking buff is on the unit, false when none is, and nil when the
-- client hides the answer.
local function HasBlockingAura(unit)
    local listHidden = false
    for i = 1, 40 do
        local aura, secret = ReadAura(unit, i, "HELPFUL")
        if secret then
            listHidden = true
            break
        end
        if not aura then return false end
        local id = aura.spellId
        if IsSecret(id) then
            listHidden = true
            break
        end
        if blockingIds[id] then return true end
    end
    if not listHidden then return false end

    -- The buff list is hidden: ask spell by spell, which still answers for the spells the
    -- client never hides.
    local hidden = false
    for _, id in ipairs(BLOCKING_AURAS) do
        local aura, secret = ReadSpellAura(unit, id)
        if secret then
            hidden = true
        elseif aura then
            return true
        end
    end
    if hidden then return nil end
    return false
end
Rules.HasBlockingAura = HasBlockingAura -- for the dev trace

local function SapTimes(aura)
    local expires, duration = aura.expirationTime, aura.duration
    if IsSecret(expires) or IsSecret(duration) or not duration or duration <= 0 then
        return nil
    end
    return expires, duration
end

-- Our own Sap on the unit: expiration time and duration from the real debuff,
-- or nil when there is none or the client hides it.
local function FindMySap(unit)
    for i = 1, 40 do
        local aura, secret = ReadAura(unit, i, "HARMFUL|PLAYER")
        if secret then break end
        if not aura then return nil end
        local id, name = aura.spellId, aura.name
        if not IsSecret(id) and not IsSecret(name) and (sapIds[id] or name == sapName) then
            return SapTimes(aura)
        end
    end
    -- Hidden list: the Sap debuff may still answer by spell id.
    for _, id in ipairs(SAP_IDS) do
        local aura = ReadSpellAura(unit, id)
        if aura then
            local source = aura.sourceUnit
            if not IsSecret(source) and source == "player" then
                return SapTimes(aura)
            end
        end
    end
    return nil
end
Rules.FindMySap = FindMySap -- for the dev trace

-- Returns the verdict: true, false, or nil when it cannot be told at all. With a true
-- verdict come two more values:
--  the secret creature type id, when the client hides the type (NPCs on an addon-restricted
--    map such as a dungeon): the display turns it into a picture without ever reading it;
--  true when the client hides the unit's buffs (battleground match, or the rogue is in
--    combat), so that an immunity cannot be ruled out.
local function CanBeSapped(unit)
    local _, typeId = UnitCreatureType(unit)
    local secretType = IsSecret(typeId)
    if secretType then
        -- type() is allowed on a secret and gives its real type.
        if type(typeId) ~= "number" then return nil end
    else
        if typeId == nil then return nil end
        if typeId ~= HUMANOID then return false end
    end
    local blocked = HasBlockingAura(unit)
    if blocked then return false end
    return true, secretType and typeId or nil, blocked == nil
end

local function CanSapNow(unit)
    if not IsStealthed() then return false end
    if not C_Spell.IsSpellUsable(sapName) then return false end
    return C_Spell.IsSpellInRange(sapName, unit) == true
end

-- Whether this unit should get an icon at all, based on the unit filters.
-- The target frame shows every target; nameplates follow the filters.
function Rules:Wanted(unit, onNamePlate)
    if not UnitExists(unit) or UnitIsDeadOrGhost(unit) then
        return false
    end
    if IsSameUnit(unit, "player") then
        return not onNamePlate and ns.db.selfTarget
    end
    if not onNamePlate then return true end
    local db = ns.db
    if UnitCanAttack("player", unit) then
        if UnitIsPlayer(unit) then return db.enemyPlayers end
        return db.enemyNPCs
    end
    return db.friendly
end

-- What a unit out of combat shows when Sap mode has nothing to say.
local function Peace()
    return ns.db.outOfCombatIcon > 0 and STATE.PEACE or STATE.NONE
end

-- Applies the display options to a verdict: each look can be switched off.
local function Filter(state, expires, duration, secretType, unverified)
    local db = ns.db
    if state == STATE.COMBAT then
        if not db.combatIcon then return STATE.NONE end
    elseif state == STATE.SAP_NO then
        if not db.sapShowNo then return Peace() end
    elseif unverified and not db.sapUnverified then
        return Peace()
    end
    return state, expires, duration, secretType, unverified
end

local SIM_SAP_DURATION = 10 -- the simulated Sap timer loops on this many seconds

-- What the simulation panel asks for, shown on the current target only.
local function SimulatedState()
    local sim = ns.sim
    if sim.combat == 1 then return STATE.COMBAT end
    if sim.sap == 1 then return STATE.SAP_NO end
    if sim.sap == 2 then return STATE.SAP_READY end
    if sim.sap == 3 then
        local start = math.floor(GetTime() / SIM_SAP_DURATION) * SIM_SAP_DURATION
        return STATE.SAP_READY, start + SIM_SAP_DURATION, SIM_SAP_DURATION
    end
    if sim.sap == 4 then return STATE.SAP_READY, nil, nil, nil, true end
    return Peace()
end

-- The verdict before the display options.
local function RawState(self, unit, onNamePlate)
    if ns.sim.enabled and UnitExists(unit) and IsSameUnit(unit, "target") then
        return SimulatedState()
    end
    if not self:Wanted(unit, onNamePlate) then return STATE.NONE end

    local inCombat = UnitAffectingCombat(unit)
    if IsSecret(inCombat) then return STATE.NONE end
    if inCombat then return STATE.COMBAT end

    -- Targeting yourself is for setting the icon up: always show something.
    if IsSameUnit(unit, "player") then return STATE.PEACE end

    if self:SapModeActive() and UnitCanAttack("player", unit) then
        local expires, duration = FindMySap(unit)
        if expires then
            return CanSapNow(unit) and STATE.SAP_READY or STATE.SAP_FAR, expires, duration
        end
        local sappable, secretType, unverified = CanBeSapped(unit)
        if sappable == false then return STATE.SAP_NO end
        if sappable then
            return CanSapNow(unit) and STATE.SAP_READY or STATE.SAP_FAR, nil, nil,
                secretType, unverified
        end
        -- The creature type itself is unknown: fall back to the plain combat display.
    end

    return Peace()
end

-- Returns the state, then, for the Sap looks:
--  the expiration time and the duration of our Sap on the unit, if any;
--  the secret creature type id when the client hides the type (see CanBeSapped);
--  true when the unit's buffs are hidden, so immunities could not be checked.
function Rules:GetState(unit, onNamePlate)
    return Filter(RawState(self, unit, onNamePlate))
end

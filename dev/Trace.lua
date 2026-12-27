local _, ns = ...

-- Dev trace of the Sap mode: what the client hides from the addon, step by step, for the
-- current target (any hostile unit, any player). Dev builds only: the file is not in a
-- release. Everything lands in TargetInCombatDB and reaches the disk on /reload or logout:
--   trace        the last MAX_ROWS distinct rows, in order;
--   traceFacts   every distinct situation met (a row without its changing details), with
--                the first and last time seen and a count, so that a long session keeps
--                the rare cases;
--   traceEvents  addon restriction and PvP match changes.
-- Plain strings only, never a secret. No slash command on purpose: in an instance any
-- addon slash command errors in Blizzard's chat code.
local Trace = {}
ns.Trace = Trace

local MAX_ROWS = 80
local MAX_FACTS = 300
local MAX_EVENTS = 150
local SAMPLE_EVERY = 1

-- Shapeshifts worth naming next to the creature type (Moonkin and Shadowform included,
-- to see that they leave the type alone).
local FORMS = { 768, 5487, 9634, 783, 1066, 2645, 24858, 15473 }
local SAP_IDS = { 6770, 2070, 11297, 1324482, 1324483, 1324484 }

local lastSig
local probeFrame, probeBar, probeText

local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

local function Show(v)
    if IsSecret(v) then return "secret " .. type(v) end
    if v == nil then return "nil" end
    return tostring(v)
end

local function Pcall(f, ...)
    if not f then return "missing" end
    local ok, a = pcall(f, ...)
    if not ok then return "error: " .. Show(a) end
    return Show(a)
end

local function Restrictions()
    local types = Enum and Enum.AddOnRestrictionType
    local api = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
    if not (types and api) then return "n/a" end
    local active = {}
    for name, id in pairs(types) do
        local ok, on = pcall(api, id)
        if ok and not IsSecret(on) and on then active[#active + 1] = name end
    end
    table.sort(active)
    return #active > 0 and table.concat(active, ",") or "none"
end

local function Where()
    local ok, name, kind = pcall(GetInstanceInfo)
    if not ok then return "?", "?" end
    return Show(name), Show(kind)
end

local function Match()
    return Pcall(C_PvP and C_PvP.GetActiveMatchState)
end

local function Pack(...)
    return select("#", ...), ...
end

-- What the client hands out for the creature type, and whether a secret id can still
-- be fed to a status bar or a text.
local function CreatureType(unit)
    local ok, n, name, id = pcall(function() return Pack(UnitCreatureType(unit)) end)
    if not ok then return "error: " .. Show(n) end
    local out = ("n=%d name=%s id=%s type(id)=%s"):format(n, Show(name), Show(id), type(id))
    if not IsSecret(id) then return out end

    if not probeFrame then
        probeFrame = CreateFrame("Frame")
        probeFrame:Hide()
        probeBar = CreateFrame("StatusBar", nil, probeFrame)
        probeBar:SetMinMaxValues(6, 7)
        probeText = probeFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    end
    return out .. " bar=" .. Pcall(probeBar.SetValue, probeBar, id)
        .. " text=" .. Pcall(probeText.SetText, probeText, name)
end

-- Per spell: is its aura hidden right now (h) or open (o), and its base secrecy
-- (N never, A always, C contextual). Lists the spells that are open or never secret.
local SECRECY = { [0] = "N", [1] = "A", [2] = "C" }
local function SpellSecrecy(ids)
    local should = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
    local level = C_Secrets and C_Secrets.GetSpellAuraSecrecy
    if not should then return "missing" end
    local open, hidden, failed = {}, 0, 0
    for _, id in ipairs(ids) do
        local ok, answer = pcall(should, id)
        local okLevel, base = pcall(level or error, id)
        local tag = okLevel and not IsSecret(base) and SECRECY[base] or "?"
        if not ok or IsSecret(answer) then
            failed = failed + 1
        elseif answer then
            hidden = hidden + 1
            if tag ~= "C" then open[#open + 1] = id .. tag .. "h" end
        else
            open[#open + 1] = id .. tag .. "o"
        end
    end
    return ("hidden=%d failed=%d listed=[%s]"):format(hidden, failed, table.concat(open, ","))
end

-- Which of these spells the per spell query finds on the unit.
local function BySpell(unit, ids)
    local get = C_UnitAuras.GetUnitAuraBySpellID
    local should = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
    if not (get and should) then return "missing" end
    local found, asked, failed = {}, 0, 0
    for _, id in ipairs(ids) do
        local okShould, hidden = pcall(should, id)
        if okShould and not IsSecret(hidden) and not hidden then
            asked = asked + 1
            local ok, aura = pcall(get, unit, id)
            if not ok or IsSecret(aura) then
                failed = failed + 1
            elseif aura then
                found[#found + 1] = id .. "(src=" .. Show(aura.sourceUnit) .. ")"
            end
        end
    end
    return ("asked=%d failed=%d found=[%s]"):format(asked, failed, table.concat(found, ","))
end

-- Shapeshift buffs readable on the unit, to set against the creature type.
local function Forms(unit)
    local should = C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
    local wanted = {}
    for _, id in ipairs(FORMS) do wanted[id] = true end
    local found = {}
    for i = 1, 40 do
        local okShould, secret = pcall(should or error, unit, i, "HELPFUL")
        if not okShould or IsSecret(secret) or secret then return "hidden" end
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok or IsSecret(aura) then return "hidden" end
        if not aura then break end
        local id = aura.spellId
        if not IsSecret(id) and wanted[id] then found[#found + 1] = tostring(id) end
    end
    return #found > 0 and table.concat(found, ",") or "none"
end

-- Aura instance ids: do they stay countable while the lists are hidden, and what does one
-- of our own debuffs then give (for the Sap timer in a battleground).
local function Instances(unit)
    local list = C_UnitAuras.GetUnitAuraInstanceIDs
    if not list then return "missing" end
    local function Count(filter)
        local ok, ids = pcall(list, unit, filter)
        if not ok then return "error", nil end
        if IsSecret(ids) then return "secret", nil end
        if type(ids) ~= "table" then return Show(ids), nil end
        return tostring(#ids), ids
    end
    local helpful = Count("HELPFUL")
    local mineCount, mine = Count("HARMFUL|PLAYER")
    local out = "H=" .. helpful .. " HP=" .. mineCount
    local first = mine and mine[1]
    if first and not IsSecret(first) then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, first)
        if not ok then
            out = out .. " hp1=error"
        elseif IsSecret(aura) then
            out = out .. " hp1=secret"
        elseif aura then
            out = out .. " hp1.spellId=" .. (IsSecret(aura.spellId) and "secret" or "open")
                .. " hp1.expires=" .. (IsSecret(aura.expirationTime) and "secret" or "open")
        end
        local okDuration, object = pcall(C_UnitAuras.GetAuraDuration or error, unit, first)
        out = out .. " hp1.duration=" .. (okDuration and type(object) or "error")
    end
    return out
end

-- Which tooltip lines are readable; the text of readable lines after the first.
local function Tooltip(unit)
    if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return "missing" end
    local ok, result = pcall(function()
        local data = C_TooltipInfo.GetUnit(unit)
        if IsSecret(data) then return "secret data" end
        if not data or not data.lines then return "no lines" end
        local parts = {}
        for i, line in ipairs(data.lines) do
            local text = line.leftText
            local shown = IsSecret(text) and "S" or ("'" .. Show(text) .. "'")
            if i == 1 and not IsSecret(text) then shown = "R" end
            parts[#parts + 1] = i .. ":" .. shown .. "/" .. Show(line.type)
        end
        return table.concat(parts, " ")
    end)
    return ok and result or ("error: " .. Show(result))
end

local STATE_NAMES = {}

-- Returns the full row and its "fact": the same without the details that change all the
-- time (place name, range, tooltip), used to count distinct situations.
local function Row(unit)
    local Rules = ns.Rules
    local sapName = C_Spell.GetSpellName(6770)
    local state, expires, _, secretType, unverified = Rules:GetState(unit, false)
    local typeStatus, iconShown, crossOk, markOk = ns.Display:TargetTypeStatus()
    local place, kind = Where()
    local fact = {
        kind .. " restr=" .. Restrictions() .. " match=" .. Match(),
        "attack=" .. Pcall(UnitCanAttack, "player", unit) .. " player=" .. Pcall(UnitIsPlayer, unit),
        "idSecret=" .. Pcall(C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret, unit),
        "combat=" .. Pcall(UnitAffectingCombat, unit),
        "ct " .. CreatureType(unit) .. " forms=" .. Forms(unit),
        "aura1Secret=" .. Pcall(C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret, unit, 1, "HELPFUL")
            .. " blocking=" .. Pcall(Rules.HasBlockingAura, unit),
        "blockers " .. SpellSecrecy(Rules.BLOCKING_AURAS) .. " " .. BySpell(unit, Rules.BLOCKING_AURAS),
        "sap " .. SpellSecrecy(SAP_IDS) .. " " .. BySpell(unit, SAP_IDS)
            .. " mine=" .. (expires and "timer" or "none"),
        "inst " .. Instances(unit),
        "state=" .. (STATE_NAMES[state] or Show(state)) .. (secretType and " +secretType" or "")
            .. (unverified and " +unverified" or ""),
        "bars=" .. Show(typeStatus) .. " crossAtlas=" .. Show(crossOk) .. " markAtlas=" .. Show(markOk),
    }
    local factText = table.concat(fact, " | ")
    local row = place .. " | " .. factText
        .. " | stealth=" .. Pcall(IsStealthed) .. " usable=" .. Pcall(C_Spell.IsSpellUsable, sapName)
        .. " range=" .. Pcall(C_Spell.IsSpellInRange, sapName, unit)
        .. " shown=" .. Show(iconShown)
        .. " | tip " .. Tooltip(unit)
    return row, factText
end

local function Stamp()
    return date("%d/%m %H:%M:%S")
end

local function Push(key, text, max)
    local list = ns.db[key]
    if type(list) ~= "table" then
        list = {}
        ns.db[key] = list
    end
    list[#list + 1] = Stamp() .. " | " .. text
    while #list > max do table.remove(list, 1) end
end

local factCount

local function Note(fact)
    local facts = ns.db.traceFacts
    if type(facts) ~= "table" then
        facts = {}
        ns.db.traceFacts = facts
    end
    local entry = facts[fact]
    if entry then
        entry.last, entry.n = Stamp(), entry.n + 1
        return
    end
    if not factCount then
        factCount = 0
        for _ in pairs(facts) do factCount = factCount + 1 end
    end
    if factCount >= MAX_FACTS then return end
    factCount = factCount + 1
    facts[fact] = { first = Stamp(), last = Stamp(), n = 1 }
end

local function Sample()
    local unit = "target"
    if not ns.db or not UnitExists(unit) then return end
    if not (UnitCanAttack("player", unit) or UnitIsPlayer(unit)) then return end
    local ok, row, fact = pcall(Row, unit)
    if not ok then row, fact = "trace error: " .. Show(row), nil end
    if fact then Note(fact) end
    if row == lastSig then return end
    lastSig = row
    -- Plate counters change all the time: stored, but kept out of the dedupe.
    Push("trace", row .. (" | plates=%d/%d missing"):format(ns.Display.platesAdded,
        ns.Display.platesMissing), MAX_ROWS)
end

local EVENTS = {
    "ADDON_RESTRICTION_STATE_CHANGED", "PVP_MATCH_ACTIVE", "PVP_MATCH_INACTIVE",
    "PVP_MATCH_COMPLETE", "PVP_MATCH_STATE_CHANGED", "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA",
}
local combatFlips = 0

local function OnEvent(_, event, a, b)
    if event == "PLAYER_TARGET_CHANGED" then
        Sample()
        return
    end
    -- The Combat restriction flips at every fight: counted, not listed.
    local combat = Enum and Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Combat
    if event == "ADDON_RESTRICTION_STATE_CHANGED" and not IsSecret(a) and a == combat then
        combatFlips = combatFlips + 1
        return
    end
    local place, kind = Where()
    Push("traceEvents", ("%s %s %s | %s (%s) | match=%s | restr=%s | combatFlips=%d"):format(
        event, Show(a), Show(b), place, kind, Match(), Restrictions(), combatFlips), MAX_EVENTS)
end

function Trace:Init()
    for name, value in pairs(ns.Rules.STATE) do STATE_NAMES[value] = name end
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_TARGET_CHANGED")
    for _, event in ipairs(EVENTS) do
        pcall(frame.RegisterEvent, frame, event) -- an unknown event raises an error
    end
    frame:SetScript("OnEvent", function(...)
        local ok, err = pcall(OnEvent, ...)
        if not ok then Push("traceEvents", "trace error: " .. Show(err), MAX_EVENTS) end
    end)
    C_Timer.NewTicker(SAMPLE_EVERY, Sample)
end

-- Steam Deck UI: player frame (your portrait, health and power bars).
-- Hidden unless at least one of these is true:
-- * The mouse is over it.
-- * You're in combat.
-- * You have a target.
-- * You're casting or channeling a spell.
-- * Your health isn't full.
-- * Your mana, energy or focus isn't full, or your rage isn't empty
--   (every class and form; a shifted druid's hidden mana counts too).
--
-- Forever always keeps your health number secret from addons: an addon may pass it on
-- but not compare it. So the addon asks the game for a ready-made transparency instead
-- (a "curve": full -> invisible, anything else -> visible) and passes that straight to
-- the frame. It's only ever made transparent, so this works in combat too.

local _, ns = ...

-- Share of your health (0 to 1) -> transparency (0 hidden, 1 shown). Made at login.
local showBelowFull

-- True if this kind of power isn't at rest: rage rests at empty, the others at full.
-- A kind you don't have counts as resting (0 of 0), and so does one the game keeps
-- secret; then your health decides.
local function IsPowerInUse(powerType)
    local power, maxPower = UnitPower("player", powerType), UnitPowerMax("player", powerType)
    if issecretvalue(power) or issecretvalue(maxPower) then return false end
    if powerType == Enum.PowerType.Rage then
        return power > 0
    end
    return power < maxPower
end

local mouseOver = false
local casting = false -- or channeling
local CAST_STARTS = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }

-- The transparency the frame should have: 1, or a secret number the game works out.
local function DesiredAlpha()
    if mouseOver or casting or UnitAffectingCombat("player") or UnitExists("target")
        or IsPowerInUse(UnitPowerType("player")) or IsPowerInUse(Enum.PowerType.Mana) then
        return 1
    end
    return UnitHealthPercent("player", true, showBelowFull)
end

-- Blizzard sets the frame's alpha now and then; put ours back each time.
-- (Its alpha can be secret, so the addon never reads it.)
local alpha = 1
local applying = false -- true while Apply sets it, so its own hook ignores that
local function Apply()
    applying = true
    PlayerFrame:SetAlpha(alpha)
    applying = false
end

-- Runs whenever something changes that the frame's visibility depends on.
local function Refresh()
    alpha = DesiredAlpha()
    Apply()
end

-- Makes the curve, and listens for everything DesiredAlpha looks at.
ns.OnLogin("Player frame", function()
    showBelowFull = C_CurveUtil.CreateCurve()
    showBelowFull:SetType(Enum.LuaCurveType.Step) -- jumps, no fading in between
    showBelowFull:AddPoint(0, 1)
    showBelowFull:AddPoint(1, 0)

    hooksecurefunc(PlayerFrame, "SetAlpha", function()
        if not applying then Apply() end
    end)

    ns.WatchHover(function() return PlayerFrame:IsMouseOver() end, function(over)
        mouseOver = over
        Refresh()
    end)

    local events = CreateFrame("Frame")
    for _, event in ipairs({
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD",
    }) do
        events:RegisterEvent(event)
    end
    for _, event in ipairs({
        "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    }) do
        events:RegisterUnitEvent(event, "player")
    end
    events:SetScript("OnEvent", function(_, event)
        if event:match("^UNIT_SPELLCAST_") then
            casting = CAST_STARTS[event] or false
        end
        Refresh()
    end)
    Refresh()
end)

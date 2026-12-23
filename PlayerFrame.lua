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
-- Forever can keep health and power numbers secret from addons: an addon may
-- show them but not compare them. When a number is secret, the addon asks the
-- game for a ready-made transparency instead (a "curve": full -> invisible,
-- anything else -> visible) and passes that straight to the frame. It's only
-- ever made transparent, so this works in combat too.

local _, ns = ...

local function StepCurve(points)
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    for _, point in ipairs(points) do
        curve:AddPoint(point[1], point[2])
    end
    return curve
end

-- Percent (0 to 1) -> transparency (0 hidden, 1 shown). Made at login.
local SHOW_BELOW_FULL, SHOW_ABOVE_EMPTY

-- Power that sits at empty when you're resting (rage), rather than full.
local RESTS_EMPTY = {}
for _, name in ipairs({ "Rage", "RunicPower" }) do
    if Enum.PowerType[name] then
        RESTS_EMPTY[Enum.PowerType[name]] = true
    end
end

-- Each check returns either "show" / "hide" when the game lets the addon
-- know, or "secret" plus a transparency it can only pass along.
local function HealthCheck()
    local health, maxHealth = UnitHealth("player"), UnitHealthMax("player")
    if issecretvalue(health) or issecretvalue(maxHealth) then
        return "secret", UnitHealthPercent("player", true, SHOW_BELOW_FULL)
    end
    return health < maxHealth and "show" or "hide"
end

local function PowerCheck(powerType)
    local power, maxPower = UnitPower("player", powerType), UnitPowerMax("player", powerType)
    local restsEmpty = RESTS_EMPTY[powerType]
    if issecretvalue(power) or issecretvalue(maxPower) then
        local curve = restsEmpty and SHOW_ABOVE_EMPTY or SHOW_BELOW_FULL
        return "secret", UnitPowerPercent("player", powerType, false, curve)
    end
    if restsEmpty then
        return power > 0 and "show" or "hide"
    end
    return power < maxPower and "show" or "hide"
end

-- True if you have mana but another bar is showing (a druid in cat or bear form).
local function HasHiddenMana()
    local mana = Enum.PowerType.Mana
    if UnitPowerType("player") == mana then return false end
    local maxMana = UnitPowerMax("player", mana)
    return not issecretvalue(maxMana) and maxMana > 0
end

local mouseOver = false
local casting = false
local CAST_STARTS = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }

-- The transparency the frame should have: 1, 0, or a secret number the game
-- works out. Only one secret can be passed along, so health goes first.
local function DesiredAlpha()
    if mouseOver or UnitAffectingCombat("player") or UnitExists("target") or casting then
        return 1
    end

    local checks = { HealthCheck, function() return PowerCheck(UnitPowerType("player")) end }
    if HasHiddenMana() then
        table.insert(checks, function() return PowerCheck(Enum.PowerType.Mana) end)
    end

    local hasSecret, secretAlpha = false, nil
    for _, check in ipairs(checks) do
        local result, value = check()
        if result == "show" then
            return 1
        elseif result == "secret" and not hasSecret then
            hasSecret, secretAlpha = true, value
        end
    end
    if hasSecret then
        return secretAlpha
    end
    return 0
end

-- Blizzard sets the frame's alpha now and then; put ours back each time.
-- (Its alpha can be secret, so the addon never reads it.)
local alpha = 1
local applying = false
local function Apply()
    applying = true
    PlayerFrame:SetAlpha(alpha)
    applying = false
end

local function Refresh()
    alpha = DesiredAlpha()
    Apply()
end

ns.OnLogin("Player frame", function()
    SHOW_BELOW_FULL = StepCurve({ { 0, 1 }, { 1, 0 } })
    SHOW_ABOVE_EMPTY = StepCurve({ { 0, 0 }, { 0.001, 1 } })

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
        pcall(events.RegisterUnitEvent, events, event, "player") -- skip any this client lacks
    end
    events:SetScript("OnEvent", function(_, event)
        if event:match("^UNIT_SPELLCAST_") then
            casting = CAST_STARTS[event] or false
        end
        Refresh()
    end)
    Refresh()
end)

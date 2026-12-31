-- Steam Deck UI: nameplates.
-- In a group, an enemy that's fighting but isn't on you has a purple health bar.
--
-- The game has its own color for this (Options > Nameplates > Aggro Display > Health
-- Bar Color), but it's an orange red that looks almost the same as the plain red of
-- an enemy that is on you. It also only means "lost" while the game sees you as a tank.
--
-- Only the color changes. Blizzard sets it again each time the enemy's threat or
-- health changes, so once the enemy is back on you, its normal color returns.

local _, ns = ...

local LOST = CreateColor(0.7, 0.2, 1) -- purple

-- Who else an enemy can be on. In a raid, that's only your own group of five.
local ALLIES = {
    "pet", "party1", "party2", "party3", "party4",
    "partypet1", "partypet2", "partypet3", "partypet4",
}

-- True or false, or nil when unknown. The game's threat status is 2 or 3 for the
-- one the enemy is on, 0 or 1 for others it's fighting, and nil for the rest.
-- The game can also keep it secret from addons; that counts as unknown.
local function IsOn(ally, enemy)
    local status = UnitThreatSituation(ally, enemy)
    if issecretvalue(status) or not status then return nil end
    return status >= 2
end

-- True if the enemy is fighting your group but isn't on you.
local function IsLost(enemy)
    local onPlayer = IsOn("player", enemy)
    if onPlayer ~= nil then
        return not onPlayer
    end
    -- An enemy you haven't touched, such as one that ran straight to the healer.
    for _, ally in ipairs(ALLIES) do
        if IsOn(ally, enemy) then return true end
    end
    return false
end

-- Runs after Blizzard colors a health bar. Party and raid frames use the same
-- function, and the game keeps some nameplates off limits; both are left alone.
local function ColorLost(frame)
    if frame:IsForbidden() or not IsInGroup() then return end
    local unit = frame.unit
    if not unit or not unit:match("^nameplate") then return end
    if IsLost(unit) then
        frame.healthBar:SetStatusBarColor(LOST:GetRGB())
    end
end

-- Blizzard has one function that colors every health bar.
ns.OnLogin("Nameplates", function()
    hooksecurefunc("CompactUnitFrame_UpdateHealthColor", ColorLost)
end)

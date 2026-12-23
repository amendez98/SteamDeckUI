-- Steam Deck UI: controller action bar.
-- Hides these parts of Blizzard's gamepad action bar (they still work):
-- * Top left and top right: the LB / RB targeting buttons.
-- * Bottom left and bottom right: the round class buttons and the button
--   combos under them (like "RB + RT"). They show no tooltip either.
-- Also keeps the bar at the big size Blizzard's "Scaling" option grows it to,
-- but all the time: with Scaling off in Edit Mode, the bar no longer shrinks
-- when you open bags, chat or menus.
-- Macro names on the buttons are hidden, on the mouse and keyboard bars too.

local _, ns = ...

-- Names inside GamepadMainActionBarFrame.PageUnit, from Blizzard's
-- Blizzard_GamepadActionBars/MainActionBarFrame.xml.
local HIDDEN_PARTS = {
    "LeftShoulderBackground", "LeftShoulderIcon", "LeftShoulderHighlight",
    "RightShoulderBackground", "RightShoulderIcon", "RightShoulderHighlight",
    "LeftClassAction", "LeftInputPrompt",
    "RightClassAction", "RightInputPrompt",
}

-- Blizzard's Scaling grows the bar from 208 to 266 wide (buttons 32 -> 40).
local BIG_SCALE = 266 / 208

local applying = false
local afterCombat = CreateFrame("Frame")

-- The bar can't be resized during combat, so a change waits until after.
local function ApplyScale(bar)
    if applying then return end
    if InCombatLockdown() and bar:IsProtected() then
        afterCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    applying = true
    bar:SetScale(bar.shouldExpand and 1 or BIG_SCALE) -- Scaling on: Blizzard's own
    applying = false
end

afterCombat:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    ApplyScale(GamepadMainActionBarFrame)
end)

-- Runs after a hidden button puts up its tooltip, and takes it down again.
local function HideTooltip(button)
    if GameTooltip:IsOwned(button) then
        GameTooltip:Hide()
    end
end

-- Blizzard keeps a list of every action button, on every bar.
ns.OnLogin("Macro names", function()
    ActionBarButtonEventsFrame:ForEachFrame(function(button)
        ns.KeepInvisible(button.Name)
    end)
end)

ns.OnLogin("Action bar", function()
    local bar = GamepadMainActionBarFrame
    if not (bar and bar.PageUnit) then return end -- gamepad UI not loaded

    for _, name in ipairs(HIDDEN_PARTS) do
        ns.KeepInvisible(bar.PageUnit[name])
    end
    -- The only two hidden parts with a tooltip; the rest are just pictures.
    hooksecurefunc(bar.PageUnit.LeftClassAction, "SetTooltip", HideTooltip)
    hooksecurefunc(bar.PageUnit.RightClassAction, "SetTooltip", HideTooltip)

    -- Big size all the time; follows the Scaling option and anything that
    -- resets the bar's scale.
    ApplyScale(bar)
    hooksecurefunc(bar, "SetShouldExpand", ApplyScale)
    hooksecurefunc(bar, "SetScale", ApplyScale)
end)

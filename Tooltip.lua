-- Steam Deck UI: tooltips.
-- * No health bar under a unit's name.
-- * No "<Right click for Frame Settings>" line when hovering the player or
--   target frame.
-- * Players' names are in their class color.
-- * A key (Options > Keybindings > Steam Deck UI) turns item tooltips off and on.

local _, ns = ...

-- Blizzard adds a blank line and the right click hint after showing the unit.
-- Showing the unit again leaves those two lines out.
local function WithoutRightClickHint(frame)
    if frame.unit and GameTooltip:IsOwned(frame) then
        GameTooltip:SetUnit(frame.unit, frame.hideStatusOnTooltip)
        GameTooltip:Show()
    end
end

-- Runs after Blizzard adds the line with a unit's name. The game can keep who a
-- unit is secret from addons; the name then keeps Blizzard's color.
local function ColorPlayerName(tooltip, line)
    local unit = line.unitToken
    if issecretvalue(unit) or not unit or not UnitIsPlayer(unit) then return end
    local class = UnitClassBase(unit)
    if issecretvalue(class) or not class then return end

    local color = C_ClassColor.GetClassColor(class)
    if color then
        tooltip:GetLeftLine(line.lineIndex):SetTextColor(color:GetRGB())
    end
end

-- Item tooltips on / off ------------------------------------------------------

-- The key's name in the Keybindings menu; Bindings.xml adds the key itself.
BINDING_NAME_STEAMDECKUI_TOGGLE_ITEM_TOOLTIPS = "Item Tooltip Toggle"

-- The game reuses one tooltip for almost everything, so this keeps track of
-- whether it's showing an item right now.
local showsItem = false

-- Runs right after the tooltip is shown and closes it again before it's drawn.
-- That also skips the "Equipped" ones next to it, which the game adds later.
-- (Making it transparent isn't enough: it flickers each time the game updates it.)
local function HideItem()
    if SteamDeckUIDB.hideItemTooltips and showsItem then
        GameTooltip:Hide()
    end
end

-- Runs after Blizzard fills in a tooltip for an item, just before it's shown.
local function OnItem(tooltip)
    if tooltip == GameTooltip then
        showsItem = true
    end
end

-- Runs when the tooltip is emptied, before it's used for something else.
local function OnCleared()
    showsItem = false
end

-- The key runs this. The message shows at the top of the screen, like the game's
-- own one for the key that turns enemy nameplates on and off.
function SteamDeckUI_ToggleItemTooltips()
    SteamDeckUIDB.hideItemTooltips = not SteamDeckUIDB.hideItemTooltips
    HideItem() -- the one that's open now, if any
    local state = SteamDeckUIDB.hideItemTooltips and "Off" or "On"
    UIErrorsFrame:AddMessage("Item Tooltips " .. state, YELLOW_FONT_COLOR:GetRGB())
end

ns.OnLogin("Item tooltip key", function()
    SteamDeckUIDB = SteamDeckUIDB or {} -- saved by the game between sessions
    GameTooltip:HookScript("OnTooltipCleared", OnCleared)
    hooksecurefunc(GameTooltip, "Show", HideItem)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItem)
end)

-- Setup -----------------------------------------------------------------------

ns.OnLogin("Tooltip", function()
    ns.KeepInvisible(GameTooltip.StatusBar) -- the health bar
    hooksecurefunc("UnitFrame_UpdateTooltip", WithoutRightClickHint)
    TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.UnitName, ColorPlayerName)
end)

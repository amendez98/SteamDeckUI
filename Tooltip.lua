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

-- The item tooltip the addon closed, while that item is still selected, so
-- turning tooltips back on can open it again: its info, owner and place.
local closed

-- Runs right after the tooltip is shown and closes it again before it's drawn.
-- That also skips the "Equipped" ones next to it, which the game adds later.
-- (Making it transparent isn't enough: it flickers each time the game updates it.)
local function HideItem()
    if SteamDeckUIDB.hideItemTooltips and showsItem then
        local info = GameTooltip:GetPrimaryTooltipInfo() -- nil if already closed
        local tooltip = info and {
            info = info,
            owner = GameTooltip:GetOwner(), -- the item's button
            anchor = GameTooltip:GetAnchorType(),
            point = { GameTooltip:GetPoint() },
        } or closed
        GameTooltip:Hide() -- also runs Forget
        closed = tooltip
    end
end

-- Blizzard hides the tooltip when you move off an item, even if it's closed.
local function Forget()
    closed = nil
end

-- Opens the closed tooltip again. Blizzard's own update takes over from there.
-- This doesn't run the button's own code, which could get action bars blocked.
local function ReopenItem()
    local tooltip = closed
    if not (tooltip and tooltip.owner and tooltip.owner:IsVisible()) then return end

    GameTooltip:SetOwner(tooltip.owner, tooltip.anchor)
    if tooltip.point[1] then
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint(unpack(tooltip.point))
    end
    GameTooltip:ProcessInfo(tooltip.info)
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
    closed = nil
end

-- The key runs this. The message shows at the top of the screen, like the game's
-- own one for the key that turns enemy nameplates on and off.
function SteamDeckUI_ToggleItemTooltips()
    SteamDeckUIDB.hideItemTooltips = not SteamDeckUIDB.hideItemTooltips
    local state = "On"
    if SteamDeckUIDB.hideItemTooltips then
        state = "Off"
        HideItem()
    else
        ReopenItem()
    end
    UIErrorsFrame:AddMessage("Item Tooltips " .. state, YELLOW_FONT_COLOR:GetRGB())
end

-- Follows the tooltip, so the key knows what's in it.
ns.OnLogin("Item tooltip key", function()
    SteamDeckUIDB = SteamDeckUIDB or {} -- saved by the game between sessions
    GameTooltip:HookScript("OnTooltipCleared", OnCleared)
    hooksecurefunc(GameTooltip, "Show", HideItem)
    hooksecurefunc(GameTooltip, "Hide", Forget)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItem)
end)

-- Setup -----------------------------------------------------------------------

-- The health bar, the right click line and the class colors.
ns.OnLogin("Tooltip", function()
    ns.KeepInvisible(GameTooltip.StatusBar) -- the health bar
    hooksecurefunc("UnitFrame_UpdateTooltip", WithoutRightClickHint)
    TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.UnitName, ColorPlayerName)
end)

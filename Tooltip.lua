-- Steam Deck UI: tooltips.
-- * No health bar under a unit's name.
-- * No "<Right click for Frame Settings>" line when hovering the player or
--   target frame.
-- * Players' names are in their class color.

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

ns.OnLogin("Tooltip", function()
    ns.KeepInvisible(GameTooltip.StatusBar) -- the health bar
    hooksecurefunc("UnitFrame_UpdateTooltip", WithoutRightClickHint)
    TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.UnitName, ColorPlayerName)
end)

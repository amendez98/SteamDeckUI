-- Steam Deck UI: quest options menu.
-- Fixes a Blizzard bug: pressing Y on a quest in the Quest Log opened a menu
-- (Untrack Quest, Focus, ...) whose background was only a thin strip.
--
-- Blizzard attaches the menu to the quest list twice, once by its right or bottom
-- edge and once by its top left corner. Being held on both sides squeezes it to
-- almost no width. Keeping only the top left one, which Blizzard sets last, gives
-- the menu its own size back. The menu's entries aren't touched.

local _, ns = ...

-- Runs right after Blizzard opened the menu.
local function KeepTopLeftOnly()
    local menu = Menu.GetManager():GetOpenMenu()
    if not menu or menu:GetNumPoints() < 2 then return end -- nothing to fix
    if InCombatLockdown() and menu:IsProtected() then return end

    local point, frame, framePoint, x, y = menu:GetPointByName("TOPLEFT")
    if not point then return end
    menu:ClearAllPoints()
    menu:SetPoint(point, frame, framePoint, x, y)
end

ns.OnLogin("Quest options menu", function()
    -- The menu of a quest, and the one of a zone title ("Northshire Valley").
    hooksecurefunc("QuestMapLogTitleButton_CreateContextMenu", KeepTopLeftOnly)
    hooksecurefunc("QuestMapLogHeaderButton_CreateContextMenu", KeepTopLeftOnly)
end)

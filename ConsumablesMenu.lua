-- Steam Deck UI: "Add to Consumables" in the bag's Y menu.
-- Puts an option on top of the menu you get with Y on a bag item. It adds the item
-- to the consumables radial (Consumables.lua), or takes it off again.
--
-- The option is our own button, laid over the menu once the menu is open. Blizzard
-- does let addons put real options in its menus, but from its code, with a controller
-- that would mark the bag as changed by an addon, and the game could then refuse to
-- use items from it. For the same reason this never reads or sets values on the menu
-- itself: it only moves and resizes it, and asks Blizzard's own code to close it.

local _, ns = ...

local option -- our button
local item -- the item the menu is about
local entry -- what Blizzard's menu needs to know who is asking it to close

-- Adds or removes the item, then closes the menu.
local function OnClick()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if InCombatLockdown() then -- a fight began while the menu was open
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, RED_FONT_COLOR:GetRGB())
    elseif ns.FindConsumable(item) then
        ns.RemoveConsumable(item)
    elseif not ns.AddConsumable(item) then
        UIErrorsFrame:AddMessage("Consumables is full", RED_FONT_COLOR:GetRGB())
    end
    MenuProxyMixin.SendResponse(option:GetParent(), entry, MenuResponse.Close)
end

-- Looks like the menu's own options.
local function CreateOption()
    option = CreateFrame("Button", nil, UIParent)
    option:Hide()
    option.label = option:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    option.label:SetPoint("LEFT")
    option:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    option:SetScript("OnClick", OnClick)
    -- Blizzard uses the same menu again for other things, so don't come back with it.
    option:SetScript("OnHide", option.Hide)
    -- The yellow arrow right next to the text, as on the menu's own options.
    SmartNavigation_SetCustomCursorAnchorPointForFrame(option, CreateAnchor("RIGHT", option, "LEFT", 0, 0))
end

-- Something you use up or use from the bag, not gear.
local function CanAdd(id)
    return id and C_Item.GetItemSpell(id) and not C_Item.IsEquippableItem(id)
end

-- The menu's options, and the first one: it hangs from the menu, the rest from it.
local function FindEntries(menu)
    local entries, first = {}, nil
    for _, child in ipairs({ menu:GetChildren() }) do
        if child.GetElementDescription then
            table.insert(entries, child)
            if select(2, child:GetPoint(1)) == menu then first = child end
        end
    end
    return entries, first
end

-- Runs whenever any Blizzard menu opens; only the Y menu of a bag item gets the option.
local function OnMenuOpened(_, tag)
    -- The radial can't change in combat, so there's no option then.
    if tag ~= "MORE_CONTEXT_ACTIONS" or InCombatLockdown() then return end
    local menu = Menu.GetManager():GetOpenMenu()
    local button = menu and MenuProxyMixin.GetOwnerRegion(menu)
    if not button or button.buttonContext ~= "ButtonContext_ContainerFrameItemButton" then return end

    item = C_Container.GetContainerItemID(button:GetBagID(), button:GetID())
    if not CanAdd(item) then return end
    local entries, first = FindEntries(menu)
    if not first then return end
    entry = first:GetElementDescription()

    -- Make room: one line higher, and wide enough.
    option.label:SetText(ns.FindConsumable(item) and "Remove from Consumables" or "Add to Consumables")
    local height = first:GetHeight()
    local extraWidth = math.max(0, option.label:GetStringWidth() - first:GetWidth())
    local width = first:GetWidth() + extraWidth
    menu:SetSize(menu:GetWidth() + extraWidth, menu:GetHeight() + height)
    for _, line in ipairs(entries) do
        line:SetWidth(width)
    end

    local point, _, menuPoint, x, y = first:GetPoint(1)
    first:SetPoint(point, menu, menuPoint, x, y - height)
    option:SetParent(menu)
    option:SetFrameLevel(first:GetFrameLevel())
    option:SetSize(width, height)
    option:ClearAllPoints()
    option:SetPoint(point, menu, menuPoint, x, y)
    option:Show()

    -- Let the controller reach it, and start there.
    SmartNavigation:RefreshButtonGroups(menu)
    SmartNavigation:SetTargetButtonForFrame(menu, option)
end

-- Makes the option once and waits for menus to open.
ns.OnLogin("Consumables menu option", function()
    if not GamepadMainActionBarFrame then return end -- gamepad UI not loaded
    CreateOption()
    EventRegistry:RegisterCallback("Menu.OpenMenuTag", OnMenuOpened, option)
end)

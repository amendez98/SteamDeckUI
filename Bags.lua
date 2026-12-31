-- Steam Deck UI: bags (the controller's combined bag).
-- * Only your items show. The bag buttons Blizzard puts in the grid (the
--   backpack, the bag slots and the key ring) are hidden, and the window
--   shrinks to fit.
-- * While you hold a bag on the cursor, the bag buttons come back so you can
--   drop it on a bag slot. They hide again once you let go.
-- * The cursor never lands on a hidden bag button: opening the bag or
--   pressing LB / RB puts it on the first item of that bag instead.
-- * A Clean Up Bags icon next to the search box, like the bank's.

local _, ns = ...

-- Layout ----------------------------------------------------------------------

local ROW_GAP = 5 -- Blizzard's space between rows of items

local holdingBag = false -- a bag is on the cursor, so the bag buttons are back
local seenButtons = {} -- bag button -> true, for each one we've seen
local cleanUpButton -- our Clean Up Bags icon, made at login

-- The controller's bag. With mouse and keyboard, this file changes nothing.
local function UsingControllerBag()
    return InputUtil.IsGamepadUIEnabled() and GamepadBagBar ~= nil
end

-- True if the item on the cursor is a bag or a quiver.
local function IsHoldingBag()
    local cursorType, itemID = GetCursorInfo()
    if cursorType ~= "item" then return false end
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    return classID == Enum.ItemClass.Container or classID == Enum.ItemClass.Quiver
end

-- Runs whenever Blizzard shows a bag button, and hides it again.
local function KeepHidden(button)
    if not holdingBag and not (button:IsProtected() and InCombatLockdown()) then
        button:Hide()
    end
end

-- The bag buttons Blizzard has made so far, by bag.
local function BagButtons()
    local buttons = {}
    for bag = STARTING_BAG_INDEX, ENDING_BAG_INDEX do
        local button = GamepadBagBar:GetBagButton(bag)
        if button then
            buttons[bag] = button
            if not seenButtons[button] then
                seenButtons[button] = true
                button:HookScript("OnShow", KeepHidden)
            end
        end
    end
    return buttons
end

-- Blizzard lets you fold a bag away in the grid; its items then stay out of it.
local function IsCollapsed(bag)
    local button = GamepadBagBar:GetBagButton(bag)
    return button and button.isCollapsed == true
end

-- Blizzard's own order (its sort function is private, so this copies it):
-- the window fills from the bottom right, last bag first, with each bag's
-- button after its items. The key ring counts as the last bag. Slots the game
-- keeps locked until you secure your account go last, at the top of the window.
local function SortBag(button)
    local bag = button:GetBagID()
    if bag == KEYRING_CONTAINER then
        return NUM_TOTAL_BAG_FRAMES + 1
    end
    return bag
end

-- True if a goes before b, for table.sort.
local function BlizzardOrder(a, b)
    if a.IsExtended and b.IsExtended then -- bag buttons may not have it
        local extendedA, extendedB = a:IsExtended(), b:IsExtended()
        if extendedA ~= extendedB then
            return not extendedA
        end
    end
    local bagA, bagB = SortBag(a), SortBag(b)
    if bagA ~= bagB then
        return bagA > bagB
    end
    if (a.isBag ~= nil) ~= (b.isBag ~= nil) then
        return b.isBag ~= nil
    end
    return a:GetID() > b:GetID()
end

-- Right above the top right item, level with the search box. The controller moves
-- through the bag by columns, and a button counts as part of a column only if it
-- lines up with it exactly. So it's as wide as an item and anchored to one.
local function PlaceCleanUpButton(shown, columns)
    local topRight = shown[#shown - (#shown - 1) % columns]
    cleanUpButton:SetWidth(topRight:GetWidth())
    cleanUpButton:ClearAllPoints()
    cleanUpButton:SetPoint("BOTTOMLEFT", topRight, "TOPLEFT", 0, 4)
end

-- Runs after Blizzard sizes or lays out the bag: lays it out again without
-- the bag buttons (or with them, while holding a bag) and fits the height.
local function Relayout(frame)
    if not (frame:IsShown() and UsingControllerBag()) then return end

    local buttons = BagButtons()
    if InCombatLockdown() then
        for _, button in pairs(buttons) do
            if button:IsProtected() then return end -- can't hide it now
        end
    end

    holdingBag = IsHoldingBag()
    local shown = {}
    for _, item in frame:EnumerateValidItems() do
        if not IsCollapsed(item:GetBagID()) then
            table.insert(shown, item)
        end
    end
    for _, button in pairs(buttons) do
        button:SetShown(holdingBag)
        if holdingBag then
            table.insert(shown, button)
        end
    end
    if #shown == 0 then return end

    table.sort(shown, BlizzardOrder)
    AnchorUtil.GridLayout(shown, frame:GetInitialItemAnchor(), frame:GetAnchorLayout())
    PlaceCleanUpButton(shown, frame:GetColumns())

    local itemHeight = C_XMLUtil.GetTemplateInfo(frame.itemButtonPool:GetTemplate()).height
    local rows = math.ceil(#shown / frame:GetColumns())
    local height = rows * itemHeight + (rows - 1) * ROW_GAP
        + frame:GetPaddingHeight() + frame:CalculateExtraHeight()
    frame:SetHeight(height)
    NineSliceUtil.UpdateCornerCropping(frame, height)
end

-- Cursor ----------------------------------------------------------------------

-- The top left item of a bag: its first slot.
local function FirstItem(frame, bag)
    local first
    for _, item in frame:EnumerateValidItems() do
        if item:GetBagID() == bag and item:IsVisible()
            and (not first or item:GetID() < first:GetID()) then
            first = item
        end
    end
    return first
end

-- The bag after this one (step 1) or before it (step -1), going round at the ends.
local function NextBag(bag, step)
    bag = bag + step
    if bag > ENDING_BAG_INDEX then return STARTING_BAG_INDEX end
    if bag < STARTING_BAG_INDEX then return ENDING_BAG_INDEX end
    return bag
end

local lastBag = BACKPACK_CONTAINER -- the bag of the last item the cursor was on

-- When the cursor lands on a hidden bag button, move it to that bag's first
-- item. If that bag has none (an empty bag slot), keep going the same way.
local function SkipHiddenButtons(nav)
    local frame = ContainerFrameCombinedBags
    local button = nav:GetCurrentButton()
    if not (button and button.GetBagID and frame:IsShown()) then return end

    local bag = button:GetBagID()
    if not seenButtons[button] then -- an item
        lastBag = bag
        return
    end
    if button:IsShown() then return end -- you're holding a bag

    -- Which way you were going, also from the last bag round to the first.
    local step = bag < lastBag and -1 or 1
    if lastBag == ENDING_BAG_INDEX and bag == STARTING_BAG_INDEX then step = 1 end
    if lastBag == STARTING_BAG_INDEX and bag == ENDING_BAG_INDEX then step = -1 end

    for _ = STARTING_BAG_INDEX, ENDING_BAG_INDEX do
        local item = FirstItem(frame, bag)
        if item then
            nav:SetTargetButtonForFrame(frame, item)
            return
        end
        bag = NextBag(bag, step)
    end
end

-- Clean Up Bags ---------------------------------------------------------------

-- The same icon, sound and tooltip as Blizzard's own button, which it hides while
-- you use a controller. Ours is separate because Blizzard hides that one again on
-- every bag update, which would throw the cursor off it.
local function CreateCleanUpButton(frame)
    local button = CreateFrame("Button", "SteamDeckUICleanUpBags", frame)
    button:SetHeight(26)

    -- One of Blizzard's pictures for this button: normal or pressed.
    local function Icon(atlas)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetAtlas(atlas)
        icon:SetSize(28, 26)
        icon:SetPoint("CENTER")
        return icon
    end
    button:SetNormalTexture(Icon("bags-button-autosort-up"))
    button:SetPushedTexture(Icon("bags-button-autosort-down"))

    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local highlight = button:GetHighlightTexture()
    highlight:ClearAllPoints()
    highlight:SetPoint("CENTER")
    highlight:SetSize(24, 23)

    button:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
        C_Container.SortBags()
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip, BAG_CLEANUP_BAGS, HIGHLIGHT_FONT_COLOR)
        GameTooltip_AddNormalLine(GameTooltip, BAG_CLEANUP_BAGS_DESCRIPTION)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

-- Runs each time Blizzard places the search box: makes room for the icon.
local function MakeRoom(frame, searchBox)
    cleanUpButton:SetShown(UsingControllerBag())
    if UsingControllerBag() then
        searchBox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -50, -37)
    end
end

-- Setup -----------------------------------------------------------------------

-- Makes the icon, and follows Blizzard's layout, the cursor and the controller.
ns.OnLogin("Bags", function()
    local frame = ContainerFrameCombinedBags
    cleanUpButton = CreateCleanUpButton(frame)
    hooksecurefunc(frame, "SetSearchBoxPoint", MakeRoom)
    hooksecurefunc(frame, "UpdateFrameSize", Relayout)
    hooksecurefunc(frame, "UpdateItemLayout", Relayout)

    -- Picking up or letting go of a bag brings the bag buttons back or hides them.
    local events = CreateFrame("Frame")
    events:RegisterEvent("CURSOR_CHANGED")
    events:SetScript("OnEvent", function()
        if frame:IsShown() and UsingControllerBag() and IsHoldingBag() ~= holdingBag then
            Relayout(frame)
            if SmartNavigation then
                SmartNavigation:RefreshButtonGroups(frame)
            end
        end
    end)

    if SmartNavigation then
        hooksecurefunc(SmartNavigation, "SelectButton", SkipHiddenButtons)
        -- In the bag, Blizzard's A only works on items and bags.
        ns.BorrowKey(frame, GAMEPAD_FACE_BOTTOM, cleanUpButton, function()
            return SmartNavigation:GetCurrentButton() == cleanUpButton and ns.HasController(frame)
        end)
    end
end)

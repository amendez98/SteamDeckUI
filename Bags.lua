-- Steam Deck UI: bags (the controller's combined bag).
-- * Only your items show. The bag buttons Blizzard puts in the grid (the
--   backpack, the bag slots and the key ring) are hidden, and the window
--   shrinks to fit.
-- * While you hold a bag on the cursor, the bag buttons come back so you can
--   drop it on a bag slot. They hide again once you let go.
-- * The cursor never lands on a hidden bag button: opening the bag or
--   pressing LB / RB puts it on the first item of that bag instead.

local _, ns = ...

-- Layout ----------------------------------------------------------------------

local ROW_GAP = 5 -- Blizzard's space between rows of items

local holdingBag = false
local seenButtons = {} -- bag button -> true, for each one we've seen

local function UsingControllerBag()
    return InputUtil.IsGamepadUIEnabled() and GamepadBagBar ~= nil
end

local function IsHoldingBag()
    local cursorType, itemID = GetCursorInfo()
    if cursorType ~= "item" then return false end
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    return classID == Enum.ItemClass.Container or classID == Enum.ItemClass.Quiver
end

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

local function IsCollapsed(bag)
    local button = GamepadBagBar:GetBagButton(bag)
    return button and button.isCollapsed == true
end

-- Blizzard's own order (its sort function is private, so this copies it):
-- the window fills from the bottom right, last bag first, with each bag's
-- button after its items. The key ring counts as the last bag.
local function SortBag(button)
    local bag = button:GetBagID()
    if bag == KEYRING_CONTAINER then
        return NUM_TOTAL_BAG_FRAMES + 1
    end
    return bag
end

local function BlizzardOrder(a, b)
    if IsAccountSecured and not IsAccountSecured() and a.IsExtended and b.IsExtended then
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
    if not (seenButtons[button] and not button:IsShown()) then
        if not seenButtons[button] then lastBag = bag end
        return
    end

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

-- Setup -----------------------------------------------------------------------

ns.OnLogin("Bags", function()
    local frame = ContainerFrameCombinedBags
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
    end
end)

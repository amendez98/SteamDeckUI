-- Steam Deck UI: auction house.
-- X puts the selected bag item in the auction house's sell window, whatever it is.
-- Blizzard's X only does that for items you can use, equip, open or read.
--
-- X is only borrowed (ns.BorrowKey in Core.lua): while the auction house is open
-- and the controller is on a bag item you can sell there, X presses a button of
-- ours. On any other item it does what Blizzard set it to.

local _, ns = ...

-- Where the bag item the controller is on sits, if the auction house takes it.
local function SelectedForSale()
    if CursorHasItem() or not ns.HasController(ContainerFrameCombinedBags) then return end
    local item = SmartNavigation:GetCurrentButton()
    if not item or item.buttonContext ~= "ButtonContext_ContainerFrameItemButton" then return end

    local location = ItemLocation:CreateFromBagAndSlot(item:GetBagID(), item:GetID())
    -- false: no error message, this only asks.
    if C_Item.DoesItemExist(location) and C_AuctionHouse.IsSellItemValid(location, false) then
        return location
    end
end

-- What X does: the same as Blizzard's right click on the item. It switches to the
-- Sell tab too.
local function SellSelected()
    local location = SelectedForSale()
    if location and AuctionHouseFrame:IsVisible() then
        AuctionHouseFrame:SetPostItem(location)
    end
end

-- Makes the button that X presses, and borrows X while the auction house is open.
-- The game only loads the auction house the first time you open it.
ns.OnLogin("Auction house", function()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", function()
        local button = CreateFrame("Button", "SteamDeckUISellItem", UIParent)
        button:RegisterForClicks("AnyDown")
        button:SetScript("OnClick", SellSelected)
        ns.BorrowKey(AuctionHouseFrame, GAMEPAD_FACE_LEFT, button, SelectedForSale) -- X
    end)
end)

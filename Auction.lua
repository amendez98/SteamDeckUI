-- Steam Deck UI: auction house.
-- X puts the selected bag item in the auction house's sell window, whatever it is.
-- Blizzard's X only does that for items you can use, equip, open or read.
--
-- X is only borrowed (ns.BorrowKey in Core.lua): while the auction house is open
-- and the controller is on a bag item you can sell there, X presses a button of
-- ours. On any other item it does what Blizzard set it to.

local _, ns = ...

-- True if the controller is on a bag item that the auction house takes.
local function SelectedForSale()
    if CursorHasItem() or not ns.HasController(ContainerFrameCombinedBags) then return end
    local item = SmartNavigation:GetCurrentButton()
    if not item or item.buttonContext ~= "ButtonContext_ContainerFrameItemButton" then return end

    local location = ItemLocation:CreateFromBagAndSlot(item:GetBagID(), item:GetID())
    -- false: no error message, this only asks.
    return C_Item.DoesItemExist(location) and C_AuctionHouse.IsSellItemValid(location, false)
end

-- Makes the button that X presses, and borrows X while the auction house is open.
-- The button is Blizzard's secure kind, which right clicks the item for us. Putting
-- the item in the window from our own code works too, but then the game stops the
-- controller from moving onto the price list, and so also past it to the left.
ns.OnLogin("Auction house", function()
    local button = CreateFrame("Button", "SteamDeckUISellItem", UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown")
    button:SetAttribute("useOnKeyDown", true)
    button:SetAttribute("type", "click")
    -- Just before the click: which item to click, or none.
    button:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        self:SetAttribute("clickbutton", SelectedForSale() and SmartNavigation:GetCurrentButton() or nil)
    end)

    -- The game only loads the auction house the first time you open it.
    EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", function()
        ns.BorrowKey(AuctionHouseFrame, GAMEPAD_FACE_LEFT, button, SelectedForSale, "RightButton") -- X
    end)
end)

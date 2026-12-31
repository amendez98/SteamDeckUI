-- Steam Deck UI: bank.
-- X moves the selected item from your bags to the bank, or back, whatever it is.
-- Blizzard's X only works on items you can use, equip, open or read, and does
-- nothing on the items in the bank.
--
-- X is only borrowed (ns.BorrowKey in Core.lua): while the bank is open and the
-- controller is on the bag or the bank, X presses a button of ours.

local _, ns = ...

-- From the bank to your bags, the same as Blizzard's right click on the item.
local function MoveToBags(item)
    C_Container.UseContainerItem(item:GetBankTabID(), item:GetContainerSlotID())
end

-- From your bags to the bank tab type that's open, also like the right click.
local function MoveToBank(item)
    local bag, slot = item:GetBagID(), item:GetID()
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if BankUtil_IsAccountBankDepositRefundable(location) then
        -- Blizzard's warning that you can't return the item to the vendor anymore.
        StaticPopup_Show("ACCOUNT_BANK_DEPOSIT_NO_REFUND_CONFIRM", nil, nil,
            { itemToDeposit = Item:CreateFromItemGUID(C_Item.GetItemGUID(location)) })
    else
        C_Container.UseContainerItem(bag, slot, nil, BankFrame:GetActiveBankType(), false)
    end
end

-- What X does: moves the item the controller is on, whichever side it's on.
local function MoveSelected()
    if InCombatLockdown() or not BankFrame:IsVisible() or CursorHasItem() then return end
    local item = SmartNavigation:GetCurrentButton()
    if not item then return end

    if item.GetBankTabID then
        MoveToBags(item)
    elseif item.buttonContext == "ButtonContext_ContainerFrameItemButton" then
        MoveToBank(item)
    end
end

-- Makes the button that X presses, and borrows X while the bank is open.
ns.OnLogin("Bank", function()
    local button = CreateFrame("Button", "SteamDeckUIMoveItem", UIParent)
    button:RegisterForClicks("AnyDown")
    button:SetScript("OnClick", MoveSelected)

    ns.BorrowKey(BankFrame, GAMEPAD_FACE_LEFT, button, function() -- X
        return ns.HasController(BankFrame) or ns.HasController(ContainerFrameCombinedBags)
    end)
end)

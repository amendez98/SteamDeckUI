-- Steam Deck UI: bank.
-- X moves the selected item from your bags to the bank, or back, whatever it is.
-- Blizzard's X only works on items you can use, equip, open or read, and does
-- nothing on the items in the bank.
--
-- X is only borrowed: while the bank is open and the controller is on the bag or
-- the bank, X presses a button of ours. At any other time, and in combat, it does
-- what Blizzard set it to. Blizzard's own list of X actions isn't touched, because
-- changing it could get using items blocked.

local _, ns = ...

local KEY = GAMEPAD_FACE_LEFT -- X
local BUTTON = "SteamDeckUIMoveItem"
local OUR_ACTION = "CLICK " .. BUTTON .. ":LeftButton"

-- Both do the same as Blizzard's right click on the item.
local function MoveToBags(item)
    C_Container.UseContainerItem(item:GetBankTabID(), item:GetContainerSlotID())
end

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

-- Not while a menu, a popup or the search box has the controller.
local function OnBagOrBank()
    local controls = GamepadMode.FrameControlsManager
    local focused = controls.isUIFocused and controls.focusedFrame
    return focused == BankFrame or focused == ContainerFrameCombinedBags
end

ns.OnLogin("Bank", function()
    local button = CreateFrame("Button", BUTTON, UIParent)
    button:RegisterForClicks("AnyDown")
    button:SetScript("OnClick", MoveSelected)

    -- Part of the bank window, so it only runs while the bank is open.
    local watcher = CreateFrame("Frame", nil, BankFrame)
    local borrowed = false

    local function GiveBack()
        if borrowed and not InCombatLockdown() then
            ClearOverrideBindings(watcher)
            borrowed = false
        end
    end

    -- Blizzard sets X again each time you select another item, and the last one to
    -- set it wins. So this looks every frame if X is still ours.
    watcher:SetScript("OnUpdate", function()
        if InCombatLockdown() then return end
        if not OnBagOrBank() then
            GiveBack()
        elseif GetBindingAction(KEY, true) ~= OUR_ACTION then
            SetOverrideBindingClick(watcher, true, KEY, BUTTON, "LeftButton")
            borrowed = true
        end
    end)
    watcher:SetScript("OnHide", GiveBack)
    watcher:RegisterEvent("PLAYER_REGEN_DISABLED") -- just before combat locks the keys
    watcher:SetScript("OnEvent", GiveBack)
end)

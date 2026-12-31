-- Steam Deck UI: consumables radial.
-- A radial (Radial.lua) with 8 items, opened by the "Consumables" macro. You fill it
-- from the bag: Y on an item, then "Add to Consumables" (ConsumablesMenu.lua). Each
-- character has its own. Pressing the macro twice uses the item you picked last.

local _, ns = ...

-- The items. The spot an item gets never changes until you remove it.

local items -- item ids by spot, saved per character
local radial, button

-- Tells the secure part what's in a spot. The game only allows that out of combat.
local function SetSpot(index, item)
    if radial:GetAttribute("last") == index and items[index] ~= item then
        radial:SetAttribute("last", nil)
        SteamDeckUICharDB.lastConsumable = nil
    end
    items[index] = item
    button:SetAttribute("*item-spot" .. index, item and "item:" .. item)
    radial:SetAttribute("filled" .. index, item and true)
end

-- The first spot whose item (nil if it's empty) passes the test, if any.
local function FirstSpot(test)
    for i = 1, ns.RADIAL_SPOTS do
        if test(items[i]) then return i end
    end
end

-- The spot an item is in, if any.
function ns.FindConsumable(item)
    return FirstSpot(function(other) return other == item end)
end

-- Takes an item off the radial, which leaves its spot empty.
function ns.RemoveConsumable(item)
    SetSpot(ns.FindConsumable(item), nil)
    radial.UpdateBarIcon()
end

-- Uses the first empty spot, or else one whose item you've run out of (the bank
-- counts too). Returns false if there's neither.
function ns.AddConsumable(item)
    local free = FirstSpot(function(other) return not other end)
        or FirstSpot(function(other) return C_Item.GetItemCount(other, true) == 0 end)
    if not free then return false end
    SetSpot(free, item)
    radial.UpdateBarIcon()
    return true
end

---------------------------------------------------------------------------
-- What Radial.lua asks for: what's in a spot, and what to do when you pick it.

-- True if there's an item in the spot.
local function IsFilled(index)
    return items[index] ~= nil
end

-- The item's icon with its count and cooldown.
local function Fill(frame, index)
    local item = items[index]
    local count = C_Item.GetItemCount(item, false, true)
    frame.icon:SetTexture(C_Item.GetItemIconByID(item))
    frame.icon:SetDesaturated(count == 0)
    if count > 1 or (C_Item.GetItemMaxStackSizeByID(item) or 1) > 1 then
        frame.count:SetText(count)
    end
    local start, duration = C_Item.GetItemCooldown(item)
    frame.cooldown:SetCooldown(start, duration)
end

-- The item's own tooltip, where the game puts tooltips by default.
local function SetTooltip(tooltip, view, index)
    GameTooltip_SetDefaultAnchor(tooltip, view)
    tooltip:SetItemByID(items[index])
end

-- Remembers the item you used, also for after you log out.
local function OnPick(index)
    SteamDeckUICharDB.lastConsumable = items[index]
end

-- The icon for the bar button: the last pick's, or nil to keep the macro's own.
local function GetLastIcon()
    local index = radial:GetAttribute("last")
    local item = index and items[index]
    return item and C_Item.GetItemIconByID(item)
end

-- Makes the radial and fills it with this character's saved items.
ns.OnLogin("Consumables radial", function()
    if not GamepadMainActionBarFrame then return end -- gamepad UI not loaded
    SteamDeckUICharDB = SteamDeckUICharDB or {}
    SteamDeckUICharDB.consumables = SteamDeckUICharDB.consumables or {}
    items = SteamDeckUICharDB.consumables

    radial, button = ns.CreateRadial({
        name = "Consumables", macroIcon = "INV_Potion_54",
        IsFilled = IsFilled, Fill = Fill, SetTooltip = SetTooltip,
        OnPick = OnPick, GetLastIcon = GetLastIcon,
    })
    for i = 1, ns.RADIAL_SPOTS do
        button:SetAttribute("*type-spot" .. i, "item")
        SetSpot(i, items[i])
    end
    -- The item you picked last before you logged out.
    local last = SteamDeckUICharDB.lastConsumable
    radial:SetAttribute("last", last and ns.FindConsumable(last))
    radial.UpdateBarIcon()
end)

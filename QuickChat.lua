-- Steam Deck UI: quick chat radial.
-- A radial (Radial.lua) with 8 things to say, opened by the "Quick Chat" macro. They
-- go to party chat while you're in a group, and to say when you're not. Aiming at a
-- spot shows its message above the radial before you let go.
--
-- Each spot runs a one-line macro ("/p Thanks!"), so the game treats it like a chat
-- macro of your own.

local _, ns = ...

-- Clockwise from the top. To change a message, edit its text here.
local MESSAGES = {
    { "Hey!", "Interface\\Icons\\Ability_Warrior_BattleShout" },
    { "Thanks!", "Interface\\Icons\\INV_ValentinesCard01" },
    { "Wait for Consecrate, then attack", "Interface\\Icons\\Spell_Holy_InnerFire" },
    { "Gotta go, take care!", "Interface\\Icons\\INV_Misc_Rune_01" },
    { "No worries!", "Interface\\Icons\\INV_Misc_Flower_02" },
    { "Want to group up?", "Interface\\Icons\\INV_BannerPVP_02" },
    { "On Steam Deck, slow typer!", "Interface\\AddOns\\SteamDeckUI\\icon" },
    { "No thanks", "Interface\\Icons\\Spell_ChargeNegative" },
}

-- What Radial.lua asks for. Is there a message in the spot?
local function IsFilled(index)
    return MESSAGES[index] ~= nil
end

-- The message's icon.
local function Fill(frame, index)
    frame.icon:SetTexture(MESSAGES[index][2])
end

-- The message itself, above the radial.
local function SetTooltip(tooltip, view, index)
    tooltip:SetOwner(view, "ANCHOR_TOP")
    tooltip:SetText(MESSAGES[index][1], 1, 1, 1)
end

-- Each spot gets two macros: "spot" for say, and "group" for party chat.
ns.OnLogin("Quick chat radial", function()
    if not GamepadMainActionBarFrame then return end -- gamepad UI not loaded
    local radial, button = ns.CreateRadial({
        name = "Quick Chat", macroIcon = "INV_Misc_Note_01",
        IsFilled = IsFilled, Fill = Fill, SetTooltip = SetTooltip,
    })
    radial:SetAttribute("useGroup", true)
    for i, message in ipairs(MESSAGES) do
        radial:SetAttribute("filled" .. i, true)
        button:SetAttribute("*type-spot" .. i, "macro")
        button:SetAttribute("*macrotext-spot" .. i, "/s " .. message[1])
        button:SetAttribute("*type-group" .. i, "macro")
        button:SetAttribute("*macrotext-group" .. i, "/p " .. message[1])
    end
end)

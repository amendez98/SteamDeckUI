-- Steam Deck UI: info window.
-- The logo, a short summary of what the addon does, its version and a button to
-- reload the UI. It opens from the AddOns button by the minimap, which lists the
-- addon because of the AddonCompartmentFunc line in the .toc.
--
-- The window is made of Blizzard's own parts (frame, buttons, fonts). B, Escape
-- or the X closes it. In combat the game doesn't let addons give the controller
-- to a window, so it can't be opened then, and it closes when combat starts.

local addonName = ...

-- The summary: title and text of each part, from top to bottom.
local INFO = {
    { "Action Bar", "Always full size, without the extra buttons and macro names." },
    { "Chat", "Text only. Messages fade after 30 seconds. Enter opens and closes the typing box at the top left." },
    { "Quests", "Same order as the map's quest list, without the section titles." },
    { "Tooltips", "Names in class colors. Set a key in Keybindings to turn item tooltips on or off." },
    { "Bags", "Only your items, with a Clean Up Bags icon." },
    { "Bank", "X moves any item between your bags and the bank." },
    { "Auction House", "X puts an item from your bags in the sell window." },
    { "Player Frame", "Hidden until you need it." },
    { "Nameplates", "In a group, enemies that aren't on you are purple." },
}

local WIDTH, MARGIN = 340, 24 -- of the window, and the space beside its text

-- What the game calls its limits on addons during combat.
local COMBAT = Enum.AddOnRestrictionType.Combat

-- Adds a line of text under another one, or at the top of the window if there's none.
-- Returns it, and how much height it took.
local function AddText(frame, font, text, above, gap)
    local line = frame:CreateFontString(nil, "ARTWORK", font)
    line:SetWidth(WIDTH - 2 * MARGIN)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    if above then
        line:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -gap)
    else
        line:SetPoint("TOPLEFT", MARGIN, -gap)
    end
    return line, gap + line:GetStringHeight()
end

-- Makes the window, the first time you open it.
local function CreateWindow()
    local frame = CreateFrame("Frame", "SteamDeckUIWindow", UIParent, "DefaultPanelFlatTemplate")
    frame:Hide()
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetTitle("Steam Deck UI")

    local function Close()
        frame:Hide()
    end

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonNoScripts")
    close:SetPoint("TOPRIGHT", 1, 0)
    close:SetScript("OnClick", Close)

    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\AddOns\\SteamDeckUI\\logo")
    logo:SetSize(128, 64)
    logo:SetPoint("TOP", 0, -26)

    local height = 0 -- of everything so far, from the top of the window
    local last -- the first line goes under the logo
    for _, section in ipairs(INFO) do
        local added
        last, added = AddText(frame, "GameFontNormal", section[1], last, last and 14 or 96)
        height = height + added
        last, added = AddText(frame, "GameFontHighlight", section[2], last, 3)
        height = height + added
    end

    local reload = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    reload:SetSize(120, 22)
    reload:SetPoint("BOTTOM", 0, 16)
    reload:SetText("Reload UI")
    -- The game only allows this straight from a button press, so don't delay it.
    reload:SetScript("OnClick", function() ReloadUI() end)

    -- In the corner, on the same row as the button.
    local version = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    version:SetPoint("LEFT", frame, "BOTTOMLEFT", MARGIN, 16 + 11)
    version:SetText("v" .. C_AddOns.GetAddOnMetadata(addonName, "Version"))

    frame:SetSize(WIDTH, height + 20 + 22 + 16)

    -- The controller: move it to the window and back, and let B close it.
    -- Blizzard's functions do nothing while the gamepad UI is off.
    frame:SetScript("OnShow", function(self)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        GamepadMode.FrameControlsManager:FrameShown(self)
    end)
    frame:SetScript("OnHide", function(self)
        PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
        GamepadMode.FrameControlsManager:FrameHidden(self)
    end)
    function frame:SmartNavigationCloseHandler()
        self:Hide()
        return true -- handled
    end
    table.insert(UISpecialFrames, "SteamDeckUIWindow") -- Escape closes it

    -- Sent just before combat's limits start, while closing still works.
    frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    frame:SetScript("OnEvent", function(_, _, restriction, state)
        if restriction == COMBAT and state ~= Enum.AddOnRestrictionState.Inactive then
            Close()
        end
    end)
    return frame
end

-- The game runs this when the addon is chosen in the AddOns menu.
local window
function SteamDeckUI_OnMenuClick()
    if C_RestrictedActions.IsAddOnRestrictionActive(COMBAT) then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, RED_FONT_COLOR:GetRGB())
        return
    end
    window = window or CreateWindow()
    window:SetShown(not window:IsShown())
end

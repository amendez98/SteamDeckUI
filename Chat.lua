-- Steam Deck UI: chat. First the chat window, then the typing box.
--
-- Chat window:
-- * No background, border or scroll bar.
-- * The Combat Log tab is gone: invisible, no tooltip, no clicks. Each other
--   tab shows only while the mouse is over that tab.
-- * No LB / RB tab hints and no controller button legend.
-- * The window can be dragged past the screen edge in Edit Mode, so the text
--   can sit right in the corner.
-- * Each message fades out 30 seconds after it arrives. They all come back
--   while the chat is selected with the controller or the mouse is over it.
-- * Short channel names: "[1. General - Elwynn Forest]" shows as "[Gen]", Trade
--   as "[T]", guild as "[G]", party as "[P]" and party leader as "[PL]".
-- * No "Changed Channel: ..." lines when you move to another zone.
--
-- Typing box:
-- * Only its text shows: no border, background or buttons.
-- * Its text uses the same font and size as the chat messages.
-- * Channel, guild and party names are shortened there too ("[Gen]:").
-- * It opens in the top left corner of the screen, clear of the Steam keyboard
--   (which covers the lower half), and disappears when you're done. This works
--   from the keyboard and from the controller's radial menu. The addon switches
--   the game's Chat Style to IM Style for that: with Classic, the controller
--   can't open the box.
-- * Enter closes it again, after sending what you typed (if anything). In
--   combat the game doesn't let addons do that, so there Escape or B closes it.
-- * The gamepad's yellow arrow is hidden while it points at the typing box
--   (it still shows everywhere else).

local _, ns = ...

-- Chat windows the controller is on right now (it selected chat, e.g. from
-- the radial menu). Set in the chat window's setup; the typing box reads it too.
local chatSelected = {}

-- Tabs ------------------------------------------------------------------------

-- A tab shows only while the mouse is over it, at the brightness Blizzard uses
-- for that (the open tab is brighter). Blizzard fades tabs with SetAlpha at its
-- own pace, so this runs again after each of those.
local hovered = {} -- tab -> true while the mouse is over it
local applying = false -- true while UpdateTab sets it, so its own hook ignores that
local function UpdateTab(tab)
    if applying then return end
    local alpha = 0
    if hovered[tab] then
        alpha = ChatFrameUtil.GetTabAlphas(tab) or 1
    end
    applying = true
    tab:SetAlpha(alpha)
    applying = false
end

-- Hides the Combat Log tab for good, and makes any other tab follow the mouse.
local function SetupTab(chatFrame, tab)
    if IsCombatLog(chatFrame) then
        ns.KeepInvisible(tab)
        tab:EnableMouse(false) -- no tooltip, and it can't be clicked
        return
    end
    hooksecurefunc(tab, "SetAlpha", UpdateTab)
    ns.WatchHover(function() return tab:IsShown() and tab:IsMouseOver() end, function(over)
        hovered[tab] = over
        UpdateTab(tab)
    end)
    UpdateTab(tab)
end

-- Controller button legends ---------------------------------------------------

-- Blizzard shows button legends with a "footer" object, which builds its
-- frame (footer.inputLegend) the first time it's needed. Every chat window has
-- one ("Send", "Chat Channels", ...) and so does the tab dock.
local watchedFooters = {}

-- Hides a footer's legend, once it has one.
local function HideLegend(footer)
    ns.KeepInvisible(footer.inputLegend)
end

-- Keeps the legend of a chat window or the tab dock hidden, also when it's made later.
local function WatchFooter(owner)
    local footer = owner and owner.footer
    if footer and not watchedFooters[footer] then
        watchedFooters[footer] = true
        hooksecurefunc(footer, "RefreshInputLegend", HideLegend)
        HideLegend(footer)
    end
end

-- Message fading --------------------------------------------------------------

local SHOW_SECONDS = 30 -- Blizzard's own is 120, and the game has no setting for it

-- While the mouse is over the chat, every message shows. Afterwards each gets a
-- fresh 30 seconds, as Blizzard does when the controller leaves the chat. While
-- the controller is on it, Blizzard keeps the messages shown, so leave it be.
local function OnHoverChat(chatFrame, over)
    if over then
        chatFrame:SetFading(false)
    elseif not chatSelected[chatFrame] then
        chatFrame:SetFading(true)
        chatFrame:ResetAllFadeTimes()
    end
end

-- Channel names ---------------------------------------------------------------

-- Short names for guild and party chat, and for channels that get something
-- other than their initials. The typing box uses these too.
local shortTags = { GUILD = "G", PARTY = "P", PARTY_LEADER = "PL" }
local SPECIAL_CHANNELS = { General = "Gen" } -- "G" is guild

-- "Trade - City" -> "T", "LookingForGroup" -> "LFG". A name without capitals
-- gives its first letter.
local function ShortChannelName(name)
    name = name:gsub("%s%-%s.*", "") -- drop the zone
    if SPECIAL_CHANNELS[name] then
        return SPECIAL_CHANNELS[name]
    end
    local capitals = name:gsub("[^A-Z]", "")
    if capitals ~= "" then
        return capitals
    end
    return (name:match("^[%z\1-\127\194-\244][\128-\191]*") or name):upper()
end

-- The names the game shows for guild and party, in the game's language:
-- "Guild" -> "G", "Party Leader" -> "PL". CHAT_GUILD_GET, for example, is
-- "|Hchannel:GUILD|h[Guild]|h %s: ".
local shortByName = {}
for chatType, short in pairs(shortTags) do
    local name = (_G["CHAT_" .. chatType .. "_GET"] or ""):match("%[(.-)%]")
    if name then
        shortByName[name] = short
    end
end

-- Gets the clickable name in front of a message. Returning nil leaves it as is.
local function ShortenLink(link, name)
    local short = shortByName[name]
    local channel = name:match("^%d+%. (.*)") -- "1. General - Elwynn Forest"
    if channel and link:find("|Hchannel:channel:", 1, true) then
        short = ShortChannelName(channel)
    end
    return short and link .. "[" .. short .. "]|h"
end

-- Runs after Blizzard has drawn the visible messages. Only the text on screen
-- changes; the stored messages, and clicking the name, stay as they are.
local function ShortenChannelNames(chatFrame)
    for _, line in ipairs(chatFrame.visibleLines) do
        local text = line:GetText()
        -- The game can keep chat text secret from addons; leave that alone.
        if not issecretvalue(text) and text then
            local short = text:gsub("(|Hchannel:[^|]+|h)%[(.-)%]|h", ShortenLink, 1)
            if short ~= text then
                line:SetText(short)
            end
        end
    end
end

-- Zone changes ----------------------------------------------------------------

-- The game asks this before showing a channel notice; true drops the message.
-- "YOU_CHANGED" is the "Changed Channel" line; joining and leaving have others.
local function HideChangedChannel(_, _, notice)
    return notice == "YOU_CHANGED"
end

-- Chat window setup -----------------------------------------------------------

-- Goes over the tab dock once, then over each chat window.
ns.OnLogin("Chat", function()
    local dock = GENERAL_CHAT_DOCK

    -- LB / RB hints beside the tabs.
    ns.KeepInvisible(dock.LeftTabHint)
    ns.KeepInvisible(dock.RightTabHint)
    WatchFooter(dock)

    -- No "Changed Channel" lines.
    ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE", HideChangedChannel)

    ns.ForEachChatFrame(function(i, chatFrame)
        SetupTab(chatFrame, _G["ChatFrame" .. i .. "Tab"])

        -- Background and border, and the scroll bar with its jump-to-bottom arrow.
        ns.KeepTexturesInvisible(chatFrame)
        ns.KeepInvisible(chatFrame.ScrollBar)
        ns.KeepInvisible(chatFrame.ScrollToBottomButton)

        -- The controller selecting and leaving chat. Selecting is also when
        -- the legends (footers) first exist, so watch for them then.
        WatchFooter(chatFrame)
        hooksecurefunc(chatFrame, "FocusGamepad", function(self)
            chatSelected[self] = true
            WatchFooter(self)
            WatchFooter(self.dock)
        end)
        hooksecurefunc(chatFrame, "UnfocusGamepad", function(self)
            chatSelected[self] = nil
        end)

        -- Fade messages after 30 seconds; show them all on mouseover.
        chatFrame:SetFading(true)
        chatFrame:SetTimeVisible(SHOW_SECONDS)
        ns.WatchHover(function() return chatFrame:IsMouseOver() end, function(over)
            OnHoverChat(chatFrame, over)
        end)

        -- Short channel names. The second line covers messages already there.
        chatFrame:AddOnDisplayRefreshedCallback(ShortenChannelNames)
        ShortenChannelNames(chatFrame)

        -- Lets Edit Mode drag the window past the screen edge.
        chatFrame:SetClampedToScreen(false)
    end)
end)

-- Typing box ------------------------------------------------------------------

-- While typing, the text sits this far from the left and top edges of the
-- screen, about the same as chat messages in the bottom left corner.
local MARGIN = 5
local INDENT = 15 -- Blizzard starts the text this far inside the box
local WIDTH = 400 -- of the box

-- Typing, or about to: the box has keyboard focus, or the controller has
-- opened chat (the radial menu's Chat does this; you press A to type).
local function IsTyping(editBox)
    return editBox:IsShown() and (editBox:HasFocus() or chatSelected[editBox.chatFrame] ~= nil)
end

-- Font ------------------------------------------------------------------------

-- The texts next to the typed one: "Say:", the "..." after it, the language and hints.
local TEXT_PARTS = { "header", "headerSuffix", "languageHeader", "prompt", "NewcomerHint" }

-- Gives the typing box the font and size of its chat window.
local function MatchFont(editBox)
    local path, size, flags = editBox.chatFrame:GetFont()
    editBox:SetFont(path, size, flags or "")
    for _, key in ipairs(TEXT_PARTS) do
        editBox[key]:SetFont(path, size, flags or "")
    end
end

-- The same for every chat window, for when you change the size in the chat menu.
local function MatchAllFonts()
    ns.ForEachChatFrame(function(_, chatFrame)
        MatchFont(chatFrame.editBox)
    end)
end

-- Channel name ----------------------------------------------------------------

-- Runs after Blizzard writes "[1. General - Elwynn Forest]: " in front of the
-- text; writes "[Gen]: " instead and moves the typed text up against it. Does
-- the same for "Guild: " and "Party: ".
local function ShortenHeader(editBox)
    local chatType = editBox:GetChatType()
    local short = shortTags[chatType]
    if chatType == "CHANNEL" then
        local _, name = GetChannelName(editBox:GetChannelTarget())
        if issecretvalue(name) or not name then return end
        short = ShortChannelName(ChatFrameUtil.ResolveChannelName(name))
    end
    if not short then return end

    local header = editBox.header
    header:SetWidth(0) -- as wide as its text; Blizzard cuts long names off
    header:SetText("[" .. short .. "]: ")
    editBox.headerSuffix:Hide() -- the "..." after a cut-off name
    editBox:SetTextInsets(INDENT + header:GetWidth(), 13, 0, 0) -- Blizzard's own margins
end

-- Position --------------------------------------------------------------------

-- While not in use the box is only invisible and would still take clicks, so it
-- waits inside the chat window instead of over the game world.
local function PlaceBox(editBox, typing)
    editBox:ClearAllPoints()
    if typing then
        -- The text is centered in the box, which is taller than it.
        local _, textHeight = editBox:GetFont()
        editBox:SetPoint("LEFT", UIParent, "TOPLEFT", MARGIN - INDENT, -(MARGIN + textHeight / 2))
        editBox:SetWidth(WIDTH)
    else
        editBox:SetPoint("BOTTOMLEFT", editBox.chatFrame, "BOTTOMLEFT")
        editBox:SetPoint("RIGHT", editBox.chatFrame, "RIGHT")
    end
end

-- Runs whenever the box opens, closes, gains or loses focus.
local function UpdateBox(editBox)
    local typing = IsTyping(editBox)
    if typing then
        -- Every time, because the game can change the chat's text size without
        -- telling (it loads your saved size after login).
        MatchFont(editBox)
        editBox:SetAlpha(1)
    else
        ns.Invisible(editBox)
    end
    PlaceBox(editBox, typing)
end

-- Enter closes ----------------------------------------------------------------

-- Runs after Enter has sent the text. With the gamepad UI on, Blizzard leaves the
-- box open, so leave chat the way the controller's B button does. In combat that
-- would only bring up the "blocked" message.
local function CloseAfterEnter(editBox)
    if not C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat) then
        editBox.chatFrame:ClearGamepadFocus()
    end
end

-- Yellow arrow ----------------------------------------------------------------

-- True for the chat dock, a chat window (ChatFrame1, ChatFrame2, ...), or
-- anything inside them up to three levels down.
local function IsChatFrame(frame)
    for _ = 1, 4 do
        if not frame then return false end
        local name = frame:GetName() or ""
        if frame == GENERAL_CHAT_DOCK or name:match("^ChatFrame%d+$") then
            return true
        end
        frame = frame:GetParent()
    end
    return false
end

local arrowHidden = false -- by us

-- Runs whenever the arrow moves or you select something else.
local function UpdateArrow()
    local nav = SmartNavigation
    local onChat = nav:GetCurrentButtonContext() == "ButtonContext_FloatingChatFrameEditBox"
        or IsChatFrame(nav:GetCurrentButton())
        or IsChatFrame(nav:GetActiveFrame())
    if onChat then
        nav.Pointer:SetAlpha(0)
        arrowHidden = true
    elseif arrowHidden then -- only undo our own change
        nav.Pointer:SetAlpha(1)
        arrowHidden = false
    end
end

-- Typing box setup ------------------------------------------------------------

-- Sets up the typing box of each chat window, and the arrow.
ns.OnLogin("Chat typing box", function()
    -- Classic chat style hides the box whenever it's not in use, so the
    -- controller's "open chat" finds nothing to type in.
    if GetCVar("chatStyle") ~= "im" then
        SetCVar("chatStyle", "im")
    end

    ns.ForEachChatFrame(function(_, chatFrame)
        local editBox = chatFrame.editBox

        -- Only the text: hide the border, background and side buttons.
        ns.KeepTexturesInvisible(editBox)
        for _, child in ipairs({ editBox:GetChildren() }) do
            ns.KeepInvisible(child)
        end

        -- Invisible whenever it's not being typed in.
        hooksecurefunc(editBox, "SetAlpha", function(self)
            if not IsTyping(self) then ns.Invisible(self) end
        end)
        for _, event in ipairs({ "OnShow", "OnHide", "OnEditFocusGained", "OnEditFocusLost" }) do
            editBox:HookScript(event, UpdateBox)
        end
        -- The controller opening or leaving chat (chatSelected tracks which).
        hooksecurefunc(chatFrame, "FocusGamepad", function(self) UpdateBox(self.editBox) end)
        hooksecurefunc(chatFrame, "UnfocusGamepad", function(self) UpdateBox(self.editBox) end)

        hooksecurefunc(editBox, "UpdateHeader", ShortenHeader)
        ShortenHeader(editBox)

        hooksecurefunc(editBox, "SendMessage", CloseAfterEnter)

        UpdateBox(editBox)
    end)

    MatchAllFonts()
    hooksecurefunc("FCF_SetChatWindowFontSize", MatchAllFonts)

    if SmartNavigation then -- the gamepad UI's navigation
        hooksecurefunc(SmartNavigation, "UpdateCursorPosition", UpdateArrow)
        SmartNavigation:RegisterCallback("SelectedButtonUpdated", UpdateArrow, "SteamDeckUI")
    end
end)

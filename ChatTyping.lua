-- Steam Deck UI: the chat typing box.
-- * Only its text shows: no border, background or buttons.
-- * Its text uses the same font and size as the chat messages.
-- * Channel, guild and party names are shortened there too ("[Gen]:").
-- * It opens inside the bottom of the chat window, lined up with the
--   messages, and pushes them up; when you're done it disappears and they
--   drop back down. This works from the keyboard and from the controller's
--   radial menu. The addon switches the game's Chat Style to IM Style for
--   that: with Classic, the controller can't open the box.
-- * Enter closes it again, after sending what you typed (if anything). In
--   combat the game doesn't let addons do that, so there Escape or B closes it.
-- * The gamepad's yellow arrow is hidden while it points at the typing box
--   (it still shows everywhere else).

local _, ns = ...

local lift = {}  -- chat window -> how far its messages are raised right now
local shift = {} -- typing box -> how far left it's moved to line up its text

-- Typing, or about to: the box has keyboard focus, or the controller has
-- opened chat (the radial menu's Chat does this; you press A to type).
local function IsTyping(editBox)
    return editBox:IsShown() and (editBox:HasFocus() or ns.chatSelected[editBox.chatFrame] ~= nil)
end

-- Font ------------------------------------------------------------------------

local TEXT_PARTS = { "header", "headerSuffix", "languageHeader", "prompt", "NewcomerHint" }

local function MatchFont(editBox)
    local path, size, flags = editBox.chatFrame:GetFont()
    editBox:SetFont(path, size, flags or "")
    for _, key in ipairs(TEXT_PARTS) do
        if editBox[key] then
            editBox[key]:SetFont(path, size, flags or "")
        end
    end
end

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
    local short = ns.shortTags[chatType]
    if chatType == "CHANNEL" then
        local _, name = GetChannelName(editBox:GetChannelTarget())
        if issecretvalue(name) or not name then return end
        short = ns.ShortChannelName(ChatFrameUtil.ResolveChannelName(name))
    end
    if not short then return end

    local header = editBox.header
    header:SetWidth(0) -- as wide as its text; Blizzard cuts long names off
    header:SetText("[" .. short .. "]: ")
    editBox.headerSuffix:Hide() -- the "..." after a cut-off name
    editBox:SetTextInsets(15 + header:GetWidth(), 13, 0, 0) -- Blizzard's own margins
end

-- Position --------------------------------------------------------------------

-- Blizzard stacks chat lines upward from the bottom one, which it pins to the
-- bottom of the window. Raising that one line raises them all.
local function PlaceMessages(chatFrame)
    local bottomLine = chatFrame.visibleLines[1]
    if bottomLine then
        bottomLine:ClearAllPoints()
        bottomLine:SetPoint("BOTTOMLEFT", chatFrame, "BOTTOMLEFT", 0, lift[chatFrame] or 0)
    end
end

-- The box sits along the bottom of the chat window, as wide as it.
local function PlaceBox(editBox)
    local chatFrame = editBox.chatFrame
    editBox:ClearAllPoints()
    editBox:SetPoint("BOTTOMLEFT", chatFrame, "BOTTOMLEFT", shift[editBox] or 0, 0)
    editBox:SetPoint("RIGHT", chatFrame, "RIGHT")
end

-- Blizzard indents "Say:" inside the box. Measure where it really starts
-- against where the messages start, and move the box by the difference.
local function LineUpText(editBox)
    local chatFrame = editBox.chatFrame
    local bottomLine = chatFrame.visibleLines[1]
    local textLeft = editBox.header:GetLeft()
    local messagesLeft = bottomLine and bottomLine:GetLeft() or chatFrame:GetLeft()
    if not (textLeft and messagesLeft) then return end

    local gap = textLeft - messagesLeft
    if math.abs(gap) > 0.5 then
        shift[editBox] = (shift[editBox] or 0) - gap
        PlaceBox(editBox)
    end
end

-- Runs whenever the box opens, closes, gains or loses focus.
local function Update(editBox)
    local chatFrame = editBox.chatFrame
    if IsTyping(editBox) then
        -- Every time, because the game can change the chat's text size without
        -- telling (it loads your saved size after login).
        MatchFont(editBox)
        lift[chatFrame] = editBox:GetHeight()
        editBox:SetAlpha(1)
        PlaceBox(editBox)
        LineUpText(editBox)
        -- Once more on the next frame, after Blizzard has placed "Say:".
        C_Timer.After(0, function()
            if IsTyping(editBox) then LineUpText(editBox) end
        end)
    else
        lift[chatFrame] = 0
        ns.Invisible(editBox)
    end
    PlaceMessages(chatFrame)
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

local arrowHidden = false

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

-- Setup -----------------------------------------------------------------------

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
            editBox:HookScript(event, Update)
        end
        -- The controller opening or leaving chat (Chat.lua tracks which).
        hooksecurefunc(chatFrame, "FocusGamepad", function(self) Update(self.editBox) end)
        hooksecurefunc(chatFrame, "UnfocusGamepad", function(self) Update(self.editBox) end)
        -- Blizzard rebuilds the lines now and then (resize, font change).
        hooksecurefunc(chatFrame, "RefreshLayout", PlaceMessages)

        hooksecurefunc(editBox, "UpdateHeader", ShortenHeader)
        ShortenHeader(editBox)

        hooksecurefunc(editBox, "SendMessage", CloseAfterEnter)

        PlaceBox(editBox)
        Update(editBox)
    end)

    MatchAllFonts()
    hooksecurefunc("FCF_SetChatWindowFontSize", MatchAllFonts)

    if SmartNavigation then -- the gamepad UI's navigation
        hooksecurefunc(SmartNavigation, "UpdateCursorPosition", UpdateArrow)
        SmartNavigation:RegisterCallback("SelectedButtonUpdated", UpdateArrow, "SteamDeckUI")
    end
end)

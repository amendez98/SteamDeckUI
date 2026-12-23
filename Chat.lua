-- Steam Deck UI: minimal chat window.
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

local _, ns = ...

-- Chat windows the controller is on right now (it selected chat, e.g. from
-- the radial menu). Set in the setup below; ChatTyping.lua reads it too.
ns.chatSelected = {}

-- Tabs ------------------------------------------------------------------------

-- A tab shows only while the mouse is over it, at the brightness Blizzard uses
-- for that (the open tab is brighter). Blizzard fades tabs with SetAlpha at its
-- own pace, so this runs again after each of those.
local hovered = {} -- tab -> true while the mouse is over it
local applying = false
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

local function HideLegend(footer)
    ns.KeepInvisible(footer.inputLegend)
end

local function WatchFooter(owner)
    local footer = owner and owner.footer
    if footer and not watchedFooters[footer] then
        watchedFooters[footer] = true
        hooksecurefunc(footer, "RefreshInputLegend", HideLegend)
        HideLegend(footer)
    end
end

-- Chat windows can't be dragged past the screen edge while "clamped".
local function KeepUnclamped(chatFrame, clamped)
    if clamped then
        chatFrame:SetClampedToScreen(false)
    end
end

-- Message fading --------------------------------------------------------------

local SHOW_SECONDS = 30

-- Blizzard's chat already fades old messages; this sets how long they stay.
local function KeepShowTime(chatFrame, seconds)
    if seconds ~= SHOW_SECONDS then
        chatFrame:SetTimeVisible(SHOW_SECONDS)
    end
end

-- While the mouse is over the chat, every message shows. Afterwards each gets a
-- fresh 30 seconds, as Blizzard does when the controller leaves the chat. While
-- the controller is on it, Blizzard keeps the messages shown, so leave it be.
local function OnHoverChat(chatFrame, over)
    if over then
        chatFrame:SetFading(false)
    elseif not ns.chatSelected[chatFrame] then
        chatFrame:SetFading(true)
        chatFrame:ResetAllFadeTimes()
    end
end

-- Channel names ---------------------------------------------------------------

-- Short names for guild and party chat, and for channels that get something
-- other than their initials. ChatTyping.lua uses these too.
ns.shortTags = { GUILD = "G", PARTY = "P", PARTY_LEADER = "PL" }
local SPECIAL_CHANNELS = { General = "Gen" } -- "G" is guild

-- "Trade - City" -> "T", "LookingForGroup" -> "LFG". A name without capitals
-- gives its first letter.
function ns.ShortChannelName(name)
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
for chatType, short in pairs(ns.shortTags) do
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
        short = ns.ShortChannelName(channel)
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
-- The newcomer (mentor) channel shows no line, but Blizzard does some setup
-- there that dropping the message would skip.
local function HideChangedChannel(_, _, notice, _, _, _, _, _, _, channelIndex)
    return notice == "YOU_CHANGED"
        and C_ChatInfo.GetChannelRuleset(channelIndex) ~= Enum.ChatChannelRuleset.Mentor
end

-- Setup -----------------------------------------------------------------------

ns.OnLogin("Chat", function()
    local dock = GENERAL_CHAT_DOCK

    -- LB / RB hints beside the tabs.
    ns.KeepInvisible(dock.LeftTabHint)
    ns.KeepInvisible(dock.RightTabHint)
    WatchFooter(dock)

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
            ns.chatSelected[self] = true
            WatchFooter(self)
            WatchFooter(self.dock)
        end)
        hooksecurefunc(chatFrame, "UnfocusGamepad", function(self)
            ns.chatSelected[self] = nil
        end)

        -- Fade messages after 30 seconds; show them all on mouseover.
        chatFrame:SetFading(true)
        chatFrame:SetTimeVisible(SHOW_SECONDS)
        hooksecurefunc(chatFrame, "SetTimeVisible", KeepShowTime)
        ns.WatchHover(function() return chatFrame:IsMouseOver() end, function(over)
            OnHoverChat(chatFrame, over)
        end)

        -- Short channel names. The second line covers messages already there.
        chatFrame:AddOnDisplayRefreshedCallback(ShortenChannelNames)
        ShortenChannelNames(chatFrame)

        chatFrame:SetClampedToScreen(false)
        hooksecurefunc(chatFrame, "SetClampedToScreen", KeepUnclamped)
    end)
end)

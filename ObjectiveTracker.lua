-- Steam Deck UI: objective tracker (the quest list on the right).
-- First how the list looks, then the order of its quests.
--
-- Looks:
-- Hides its title bars: "All Objectives" at the top and each section's own
-- title ("Quests", "Achievements", ...), with their art and collapse buttons.
-- The quests and their objectives stay. In Edit Mode, the tracker's box starts
-- at the first quest instead of including the empty space the titles leave.
--
-- The quests also sit near the tracker's right edge: the whole list slides right
-- until its longest line is a small margin away. Lines still start at the same
-- spot.
--
-- Order:
-- Lists tracked quests lowest level first.
--
-- The tracker shows quests in the order they were tracked, and the game sorts them
-- its own way when you enter another area. It has no setting for that. Changing
-- Blizzard's own sort could get the addon blocked, so instead the addon re-tracks
-- the quests: it stops tracking them, then tracks them again in an order that puts
-- the lowest level on top. The same quests stay tracked.
--
-- This only happens out of combat, and only when the order is wrong. If the
-- game ever refuses the new order, a line in chat says so and it stops trying.

local _, ns = ...

-- Titles ----------------------------------------------------------------------

-- Hides one section's title.
local function HideModuleHeader(_, module)
    ns.KeepInvisible(module.Header)
end

-- Right edge ------------------------------------------------------------------

local MARGIN = 20 -- space kept between the list and the tracker's right edge

-- The empty space right of one quest (a "block"): the least that any of its
-- lines leaves. Blizzard's rightEdgeOffset is the room kept for an item button.
local function FreeSpace(block, contents)
    if block.fixedWidth or not block.usedLines then return 0 end

    local left = contents:GetLeft()
    local textEdge = contents:GetWidth() + (block.rightEdgeOffset or 0)
    local free = textEdge
    -- Lowers "free" if this text comes closer to the edge than the ones before.
    local function Measure(text)
        local textLeft = text and text:GetLeft()
        if textLeft then
            free = math.min(free, textEdge - (textLeft - left + text:GetWrappedWidth()))
        end
    end
    Measure(block.HeaderText)
    for _, line in pairs(block.usedLines) do
        Measure(line.Text)
        local bar = line.progressBar
        if bar and bar:GetRight() then
            free = math.min(free, contents:GetWidth() - (bar:GetRight() - left))
        end
    end
    return math.max(free, 0)
end

-- Blizzard puts an item button at the right edge, which the slide would push it
-- past. Pull it back by the free space, so it keeps the same margin as the text.
-- Any further buttons are chained to the first.
local function PlaceButtons(block, spacing, free)
    local button = block.rightEdgeFrame
    local offset = block.rightEdgeOffset
    while button do
        offset = offset + button:GetWidth() + spacing
        local _, anchor, _, _, y = button:GetPoint(1)
        if anchor == block then
            button:SetPoint("TOPRIGHT", block, "TOPRIGHT", offset - free, y)
            return
        end
        button = anchor
    end
end

-- Runs at the end of each of Blizzard's tracker updates. Blizzard never moves
-- a section's ContentsFrame, which holds its quests, so sliding that is enough.
local function SlideRight(tracker)
    local sections = {}
    local free
    for _, module in ipairs(tracker.modules) do
        local contents = module.ContentsFrame
        if module:IsShown() and contents:GetLeft() then
            if InCombatLockdown() and contents:IsProtected() then return end
            table.insert(sections, module)
            module:EnumerateActiveBlocks(function(block)
                local blockFree = FreeSpace(block, contents)
                free = math.min(free or blockFree, blockFree)
            end)
        end
    end
    free = math.floor(free or 0)
    local slide = free - MARGIN

    for _, module in ipairs(sections) do
        local contents = module.ContentsFrame
        contents:ClearAllPoints()
        contents:SetPoint("TOPLEFT", module, "TOPLEFT", slide, -module.Header:GetHeight())
        contents:SetPoint("BOTTOMRIGHT", module, "BOTTOMRIGHT", slide, 0)
        module:EnumerateActiveBlocks(function(block)
            PlaceButtons(block, module.rightEdgeFrameSpacing, free)
        end)
    end
end

-- Edit Mode -------------------------------------------------------------------

-- Runs after Blizzard places the Edit Mode box (Selection) over the tracker, and
-- moves its top edge down past the hidden titles: the space at the top of the
-- tracker, plus the first section's title. Other frames snap to this box too.
local function ShrinkEditBox(tracker)
    local hidden = tracker.topModulePadding + ObjectiveTrackerModuleMixin.headerHeight
    local box = tracker.Selection
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", tracker, "TOPLEFT", -30, -hidden) -- -30 is Blizzard's
    box:SetPoint("BOTTOMRIGHT", tracker, "BOTTOMRIGHT")
    -- Lets the hidden part go past the top of the screen.
    if not InCombatLockdown() then
        tracker:SetClampRectInsets(0, 0, -hidden, 0)
    end
end

-- Setup (at login) ------------------------------------------------------------

-- Hides the titles, then follows Blizzard's layout for the slide and the Edit Mode box.
ns.OnLogin("Objective tracker", function()
    local tracker = ObjectiveTrackerFrame
    if not tracker then return end

    ns.KeepInvisible(tracker.Header)

    -- Sections already there, and any the game adds later.
    for _, module in ipairs(tracker.modules) do
        HideModuleHeader(tracker, module)
    end
    hooksecurefunc(tracker, "AddModule", HideModuleHeader)

    -- The space at the top is only known once the tracker has laid itself out
    -- (UpdateTopPadding), so follow that as well.
    hooksecurefunc(tracker, "AnchorSelectionFrame", ShrinkEditBox)
    hooksecurefunc(tracker, "UpdateTopPadding", ShrinkEditBox)
    ShrinkEditBox(tracker)

    -- UpdateHeaderPosition is the last thing each update does.
    hooksecurefunc(tracker, "UpdateHeaderPosition", SlideRight)
    SlideRight(tracker)
end)

-- Quest order -----------------------------------------------------------------

-- A quest's level (the [4] in "[4] Milly Osworth"), or nil while the quest
-- log hasn't loaded it yet.
local function QuestLevel(questID)
    local logIndex = C_QuestLog.GetLogIndexForQuestID(questID)
    local info = logIndex and C_QuestLog.GetInfo(logIndex)
    return info and (info.level or info.difficultyLevel)
end

-- The tracked quests, in the order the tracker shows them now. Returns nil
-- if any quest's level isn't known yet, so we don't sort on missing data.
local function TrackedQuests()
    local quests = {}
    for i = 1, C_QuestLog.GetNumQuestWatches() do
        local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(i)
        if questID then
            local level = QuestLevel(questID)
            if not level then return nil end
            table.insert(quests, { id = questID, level = level, position = i })
        end
    end
    return quests
end

-- The order we want, for table.sort.
local function LowestLevelFirst(a, b)
    if a.level ~= b.level then
        return a.level < b.level
    end
    return a.position < b.position -- same level: keep their current order
end

-- True if both lists hold the same quests in the same order.
local function SameOrder(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i].id ~= b[i].id then return false end
    end
    return true
end

local afterCombat = false -- a sort is waiting for combat to end
local refused = false -- the game didn't take our order, so leave it be

-- Puts the tracked quests in order, if they aren't yet.
local function SortQuests()
    if refused then return end
    if InCombatLockdown() then
        afterCombat = true
        return
    end

    local quests = TrackedQuests()
    if not quests then return end -- quest log still loading; a later event retries
    local sorted = CopyTable(quests)
    table.sort(sorted, LowestLevelFirst)
    if SameOrder(quests, sorted) then return end

    for _, quest in ipairs(sorted) do
        C_QuestLog.RemoveQuestWatch(quest.id)
    end
    -- Forever puts each newly tracked quest at the top of the list, so track
    -- them highest level first: the lowest level ends up on top.
    for i = #sorted, 1, -1 do
        C_QuestLog.AddQuestWatch(sorted[i].id)
    end

    -- Re-tracking makes the game report a change, which runs this again. So if it
    -- didn't take the new order, stop here, or this would go on forever.
    local after = TrackedQuests()
    if after and not SameOrder(after, sorted) then
        refused = true
        print("|cff66ccffSteam Deck UI:|r the game didn't accept the new quest order.")
    end
end

-- Wait a frame so several quick changes (like accepting a quest) sort once.
local queued = false
local function QueueSort()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        SortQuests()
    end)
end

-- Listen from the moment the addon loads: after a /reload, the quest log
-- updates can come in before login finishes.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if not afterCombat then return end
        afterCombat = false
    end
    QueueSort()
end)

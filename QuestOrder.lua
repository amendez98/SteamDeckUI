-- Steam Deck UI: quest order in the objective tracker.
-- Lists tracked quests lowest level first.
--
-- The tracker shows quests in the order they were tracked. Changing Blizzard's
-- own sort could get the addon blocked, so instead the addon re-tracks the
-- quests: it stops tracking them, then tracks them again in an order that puts
-- the lowest level on top. The same quests stay tracked.
--
-- This only happens out of combat, and only when the order is wrong. If the
-- game ever refuses the new order, a single line in chat says so.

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

local afterCombat = false
local warned = false

local function SortQuests()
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

    -- If the game didn't take the new order, say so once instead of looping.
    local after = TrackedQuests()
    if after and not SameOrder(after, sorted) and not warned then
        warned = true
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

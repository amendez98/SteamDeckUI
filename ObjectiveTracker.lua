-- Steam Deck UI: objective tracker (the quest list on the right).
-- Hides its title bars: "All Objectives" at the top and each section's own
-- title ("Quests", "Achievements", ...), with their art and collapse buttons.
-- The quests and their objectives stay. In Edit Mode, the tracker's box starts
-- at the first quest instead of including the empty space the titles leave.
--
-- The quests also sit near the tracker's right edge: the whole list slides right
-- until its longest line is a small margin away. Lines still start at the same
-- spot.

local _, ns = ...

-- Titles ----------------------------------------------------------------------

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

-- Setup -----------------------------------------------------------------------

ns.OnLogin("Objective tracker", function()
    local tracker = ObjectiveTrackerFrame
    if not tracker then return end

    ns.KeepInvisible(tracker.Header)

    -- Sections already there, and any the game adds later.
    for _, module in ipairs(tracker.modules or {}) do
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

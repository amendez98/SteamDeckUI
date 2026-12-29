-- Steam Deck UI: consumables radial.
-- A radial that looks and works like Blizzard's aura and blessing one: press its
-- button, aim with the right stick, let go to use the spot. A also uses the spot
-- you aim at. B, pressing the stick, or the button again closes it.
--
-- It opens from a macro called "Consumables", which the addon makes by itself, so
-- it can sit on the action bar. You fill it from the bag: Y on an item, then "Add to
-- Consumables" (ConsumablesMenu.lua). Each character has its own.
--
-- In combat the game lets an addon use things only through its "secure" code: the
-- snippets in [[ ]] below. They choose the spot, and the rest only draws it. They
-- can't watch the stick move, only react to keys, so the game's own setting that
-- turns stick directions into keys is on while the radial is open. It's put back
-- right after, because with it on, Blizzard's radials close when you aim.

local _, ns = ...

local MACRO_NAME = "Consumables"
local STICK_KEYS = "GamePadStickAxisButtons"

local SPOTS = 8 -- clockwise from the top, like Blizzard's

-- From Blizzard's FlyoutRadial.lua: round for a round button, square for a square one.
local STYLES = {
    Circle = { art = "gamepad-flyout-circular-", straightArrow = 38, diagonalArrow = 38,
        swipe = "Interface\\CharacterFrame\\TempPortraitAlphaMask" },
    Square = { art = "gamepad-flyout-square-", straightArrow = 40, diagonalArrow = 36,
        swipe = "Interface\\Buttons\\WHITE8X8" },
}
local ICON_SIZE = 36
local RADIUS = 60

---------------------------------------------------------------------------
-- Secure part: opening, choosing and using. Works in combat.

local KEYS = {
    PADRSTICKUP = "UP", PADRSTICKDOWN = "DOWN",
    PADRSTICKLEFT = "LEFT", PADRSTICKRIGHT = "RIGHT",
    PAD1 = "USE", PAD2 = "CLOSE", PADRSTICK = "CLOSE",
}
-- The game counts a held trigger as Shift or Ctrl.
local MODIFIERS = { "", "SHIFT-", "CTRL-", "CTRL-SHIFT-" }

local function OnShowSnippet()
    local lines = { [[
        held = newtable()
        spot = nil
        -- Still turning the camera: wait until the stick has been let go once.
        local state = GetGamePadState()
        local stick = state and state.sticks[self:GetAttribute("stick")]
        waiting = stick and stick.len > 0.3
    ]] }
    for key, press in pairs(KEYS) do
        for _, modifier in ipairs(MODIFIERS) do
            table.insert(lines, ('self:SetBindingClick(true, "%s", "SteamDeckUIConsumablesKeys", "%s")')
                :format(modifier .. key, press))
        end
    end
    return table.concat(lines, "\n")
end

local ON_HIDE = [[
    self:ClearBindings()
    spot = nil
]]

local TOGGLE = [[
    local radial = self:GetFrameRef("radial")
    if radial:IsShown() then radial:Hide() else radial:Show() end
]]

-- Runs on each key above, before the button's own click. Returning false stops the
-- click; returning "spot3" makes the button do what spot 3 is set to.
local ON_KEY = [[
    if not control:IsShown() then return false end
    if button == "CLOSE" then
        control:Hide()
        return false
    end

    local state = GetGamePadState()
    local stick = state and state.sticks[control:GetAttribute("stick")]
    local x, y, pushed = 0, 0, 0
    if stick then x, y, pushed = stick.x, stick.y, stick.len end

    if button == "USE" then
        if down then return false end
        -- No stick keys: go by where the stick is.
        if not spot and not waiting and pushed >= 0.5 then
            spot = math.floor(((math.deg(math.atan2(x, y)) + 22.5) % 360) / 45) + 1
            if not control:GetAttribute("item" .. spot) then spot = nil end
        end
    else
        held[button] = down or nil
        if waiting then
            if down and pushed < 0.8 or not down and pushed < 0.5 then waiting = nil end
            if waiting or not down then return false end
        end

        local kx = (held.RIGHT and 1 or 0) - (held.LEFT and 1 or 0)
        local ky = (held.UP and 1 or 0) - (held.DOWN and 1 or 0)
        local aiming = kx ~= 0 or ky ~= 0
        -- On the way back from a diagonal one direction lets go first. That isn't
        -- a new aim, unless the stick is still pushed all the way.
        if aiming and (down or pushed >= 0.8) then
            spot = math.floor(((math.deg(math.atan2(kx, ky)) + 22.5) % 360) / 45) + 1
            control:CallMethod("Highlight", spot)
            if not control:GetAttribute("item" .. spot) then spot = nil end
        end
        if down or aiming and pushed >= 0.3 then return false end
        if not spot then -- let go on an empty spot: stays open, like Blizzard's
            control:CallMethod("Highlight")
            return false
        end
    end

    local chosen = spot
    control:Hide()
    return chosen and "spot" .. chosen or false
]]

-- Which stick in the game's list is the right one.
local function RightStickIndex()
    for i = 1, 8 do
        if C_GamePad.StickIndexToConfigName(i - 1) == "Right" then return i end
    end
    return 2
end

local function CreateSecureParts()
    local radial = CreateFrame("Frame", "SteamDeckUIConsumablesRadial", UIParent, "SecureHandlerShowHideTemplate")
    radial:Hide()
    radial:SetPoint("CENTER")
    radial:SetAttribute("stick", RightStickIndex())
    radial:SetAttribute("_onshow", OnShowSnippet())
    radial:SetAttribute("_onhide", ON_HIDE)

    -- What the macro clicks.
    local opener = CreateFrame("Button", "SteamDeckUIConsumables", UIParent, "SecureHandlerClickTemplate")
    opener:RegisterForClicks("AnyUp")
    opener:SetFrameRef("radial", radial)
    opener:SetAttribute("_onclick", TOGGLE)

    -- What the controller's keys click while the radial is open.
    local keys = CreateFrame("Button", "SteamDeckUIConsumablesKeys", UIParent, "SecureActionButtonTemplate")
    keys:RegisterForClicks("AnyDown", "AnyUp")
    keys:SetAttribute("useOnKeyDown", false)
    for i = 1, SPOTS do
        keys:SetAttribute("*type-spot" .. i, "item")
    end
    radial:WrapScript(keys, "OnClick", ON_KEY)
    return radial, keys
end

---------------------------------------------------------------------------
-- The items. The spot an item gets never changes until you remove it.

local items -- item ids by spot, saved per character
local radial, keys

-- Tells the secure part what's in a spot. The game only allows that out of combat.
local function SetSpot(index, item)
    items[index] = item
    keys:SetAttribute("*item-spot" .. index, item and "item:" .. item)
    radial:SetAttribute("item" .. index, item)
end

-- The spot an item is in, if any.
function ns.FindConsumable(item)
    for i = 1, SPOTS do
        if items[i] == item then return i end
    end
end

function ns.RemoveConsumable(item)
    SetSpot(ns.FindConsumable(item), nil)
end

-- Uses the first empty spot, or else one whose item you've run out of (the bank
-- counts too). Returns false if there's neither.
function ns.AddConsumable(item)
    local free
    for i = SPOTS, 1, -1 do
        if not items[i] then free = i end
    end
    for i = 1, SPOTS do
        free = free or C_Item.GetItemCount(items[i], true) == 0 and i or nil
    end
    if not free then return false end
    SetSpot(free, item)
    return true
end

---------------------------------------------------------------------------
-- The look, copied from Blizzard's FlyoutRadial.lua and .xml.

local function SpotPosition(index, radius)
    local angle = math.rad(45 * (index - 1))
    return math.floor(radius * math.sin(angle) + 0.5), math.floor(radius * math.cos(angle) + 0.5), angle
end

local function CreateIcon(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(ICON_SIZE, ICON_SIZE)
    frame.border = frame:CreateTexture(nil, "BACKGROUND")
    frame.border:SetPoint("CENTER")
    frame.icon = frame:CreateTexture(nil, "BORDER")
    frame.icon:SetPoint("CENTER")
    frame.icon:SetSize(ICON_SIZE, ICON_SIZE)
    frame.mask = frame:CreateMaskTexture()
    frame.mask:SetPoint("CENTER")
    frame.icon:AddMaskTexture(frame.mask)
    return frame
end

local function CreateView()
    local view = CreateFrame("Frame", nil, UIParent)
    view:Hide()
    view:SetSize(200, 200)
    view:SetFrameStrata("DIALOG")
    view:SetFrameLevel(10)

    view.background = view:CreateTexture(nil, "BACKGROUND", nil, 0)
    view.background:SetPoint("CENTER")
    view.pointer = view:CreateTexture(nil, "BACKGROUND", nil, 2)
    view.pointer:SetPoint("CENTER")
    view.pointer:SetAtlas("gamepad-flyout-selection-indicator", true)
    view.pointer:Hide()

    -- A copy of the pressed button: the real one can't be lifted above the radial
    -- in combat, the way Blizzard does it.
    view.middle = CreateIcon(view)
    view.middle:SetPoint("CENTER")

    view.spots = {}
    for i = 1, SPOTS do
        local frame = CreateIcon(view)
        local x, y = SpotPosition(i, RADIUS)
        frame:SetPoint("CENTER", x, y)
        frame.count = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        frame.count:SetPoint("BOTTOMRIGHT", -2, 2)
        frame.cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
        frame.cooldown:SetAllPoints(frame.icon)
        frame.highlight = frame:CreateTexture(nil, "ARTWORK")
        frame.highlight:SetPoint("CENTER")
        frame.highlight:Hide()
        view.spots[i] = frame
    end

    view.arrow = CreateFrame("Frame", nil, view)
    view.arrow:SetSize(21, 35)
    view.arrow:SetFrameLevel(20)
    view.arrow:Hide()
    view.arrow.texture = view.arrow:CreateTexture(nil, "OVERLAY")
    view.arrow.texture:SetAllPoints()
    view.arrow.texture:SetAtlas("gamepad-largecursor")
    return view
end

-- The action bar button that holds our macro, if it's on screen.
local function FindBarButton()
    local found
    ActionBarButtonEventsFrame:ForEachFrame(function(button)
        local action = button.action
        if not found and action and action > 0 and button:IsVisible()
            and C_ActionBar.GetActionText(action) == MACRO_NAME then
            found = button
        end
    end)
    return found
end

-- The spot the stick points at, or nil near the middle.
local function SpotAt(x, y)
    if x * x + y * y < 0.25 then return nil end
    return math.floor(((math.deg(math.atan2(x, y)) + 22.5) % 360) / 45) + 1
end

-- Lights up a spot, or none. An empty one only gets the pointer, in grey.
local function Highlight(view, index)
    if view.selected == index then return end
    view.selected = index
    local item = index and items[index]
    for i, frame in ipairs(view.spots) do
        frame.highlight:SetShown(item ~= nil and i == index)
    end
    view.arrow:SetShown(item ~= nil)
    view.pointer:SetShown(index ~= nil)
    view.pointer:SetDesaturated(item == nil)
    if not item then GameTooltip:Hide() end
    if not index then return end

    local straight = index % 2 == 1
    local x, y, angle = SpotPosition(index, straight and view.style.straightArrow or view.style.diagonalArrow)
    view.arrow:ClearAllPoints()
    view.arrow:SetPoint("CENTER", x, y)
    view.arrow.texture:SetRotation(math.pi / 2 - angle)
    view.pointer:SetRotation(math.pi - angle)
    if item then
        GameTooltip_SetDefaultAnchor(GameTooltip, view)
        GameTooltip:SetItemByID(item)
        GameTooltip:Show()
    end
end

-- Shows an item in a spot with its count and cooldown, or an empty square.
local function FillSpot(frame, style, item)
    frame.border:SetAtlas(style.art .. (item and "slot-normal" or "slot-backdrop"), true)
    frame.icon:SetShown(item ~= nil)
    frame.cooldown:Clear()
    frame.count:SetText("")
    if not item then return end

    local count = C_Item.GetItemCount(item, false, true)
    frame.icon:SetTexture(C_Item.GetItemIconByID(item))
    frame.icon:SetDesaturated(count == 0)
    if count > 1 or (C_Item.GetItemMaxStackSizeByID(item) or 1) > 1 then
        frame.count:SetText(count)
    end
    frame.cooldown:SetSwipeTexture(style.swipe, 0, 0, 0, 0.8)
    local start, duration = C_Item.GetItemCooldown(item)
    frame.cooldown:SetCooldown(start, duration)
end

-- Dresses the radial like the button it opens from, and centers it there.
local function Place(view)
    local button = FindBarButton()
    local style = STYLES[button and button.activeButtonShape] or STYLES.Circle
    view.style = style
    view.background:SetAtlas(style.art .. "base", true)
    for i, frame in ipairs(view.spots) do
        FillSpot(frame, style, items[i])
        frame.mask:SetAtlas(style.art .. "slot-mask", true)
        frame.highlight:SetAtlas(style.art .. "slot-over-border", true)
    end

    view:ClearAllPoints()
    view.middle:SetShown(button ~= nil)
    if not button then
        view:SetPoint("CENTER")
        return
    end
    -- The bar is scaled up (ActionBar.lua), so convert to the screen's own units.
    local scale = button:GetEffectiveScale() / view:GetEffectiveScale()
    local x, y = button:GetCenter()
    view:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * scale, y * scale)
    view.middle:SetScale(button:GetWidth() * scale / ICON_SIZE)
    view.middle.icon:SetTexture(button.icon:GetTexture())
    view.middle.border:SetAtlas(style.art .. "slot-normal", true)
    view.middle.mask:SetAtlas(style.art .. "slot-mask", true)
end

---------------------------------------------------------------------------
-- The controller while the radial is open. The right stick aims, so it mustn't turn
-- the camera; the left one keeps walking.
--
-- Each frame the game first reports the sticks themselves (Left, Right), then what
-- they do (Movement, Camera). "watch" sees everything and passes it on. "wall" lets
-- nothing through, so it's only up for the moment Camera comes by. Showing a frame
-- is allowed in combat, changing what it lets through isn't. How this works was
-- learned from Forever Controller Tweaks (MIT license) by HouseLegend.

local function CreateStickFrame(strata, passesOn)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    frame:SetFrameStrata(strata)
    frame:SetPropagateKeyboardInput(passesOn)
    frame:EnableGamePadStick(true)
    return frame
end

local function HoldCamera(view)
    local watch = CreateStickFrame("BACKGROUND", true)
    local wall = CreateStickFrame("TOOLTIP", false)
    local leftMoved, wallAfterMovement

    watch:SetScript("OnGamePadStick", function(_, stick, x, y)
        if stick == "Left" then
            leftMoved = true
        elseif stick == "Right" then
            if leftMoved then
                wallAfterMovement = true -- or the wall would stop you walking
            else
                wall:Show()
            end
            -- Normally the secure code says what to light up. Without stick keys it
            -- only reads the stick when you press A, so show where it points.
            if not GetCVarBool(STICK_KEYS) then
                Highlight(view, SpotAt(x, y))
            end
        elseif stick == "Movement" and wallAfterMovement then
            wall:Show()
        end
    end)
    wall:SetScript("OnGamePadStick", function(_, stick)
        if stick == "Camera" then wall:Hide() end
    end)
    watch:SetScript("OnUpdate", function() -- the end of each frame
        leftMoved, wallAfterMovement = nil, nil
        wall:Hide()
    end)
    watch:SetScript("OnHide", function() wall:Hide() end)

    -- Like Blizzard's, any other button closes it and still does its own thing. Only
    -- out of combat: in a fight the game won't let this code close it.
    watch:EnableGamePadButton(true)
    watch:SetScript("OnGamePadButtonDown", function(_, key)
        if KEYS[key] then return end
        RunNextFrame(function() -- after the button that opened it had its turn
            if radial:IsShown() and not InCombatLockdown() then radial:Hide() end
        end)
    end)
    return watch
end

-- Turns the stick keys on, or puts the player's own setting back. The old value is
-- saved, in case the game closes while the radial is open.
local function SetStickKeys(on)
    local db = SteamDeckUIDB
    if on then
        db.stickKeysBefore = db.stickKeysBefore or GetCVar(STICK_KEYS)
        SetCVar(STICK_KEYS, "1")
    elseif db.stickKeysBefore then
        SetCVar(STICK_KEYS, db.stickKeysBefore)
        if GetCVar(STICK_KEYS) == db.stickKeysBefore then db.stickKeysBefore = nil end
    end
end

---------------------------------------------------------------------------

local function MakeMacro()
    if InCombatLockdown() or GetMacroIndexByName(MACRO_NAME) ~= 0 then return end
    if GetNumMacros() >= Constants.MacroConsts.MAX_ACCOUNT_MACROS then
        print("|cff66ccffSteam Deck UI:|r no room for the Consumables macro. Delete a general macro, then /reload.")
        return
    end
    CreateMacro(MACRO_NAME, "INV_Potion_54", "/click SteamDeckUIConsumables")
end

ns.OnLogin("Consumables radial", function()
    if not GamepadMainActionBarFrame then return end -- gamepad UI not loaded
    SteamDeckUIDB = SteamDeckUIDB or {}
    SetStickKeys(false)

    radial, keys = CreateSecureParts()
    SteamDeckUICharDB = SteamDeckUICharDB or {}
    SteamDeckUICharDB.consumables = SteamDeckUICharDB.consumables or {}
    items = SteamDeckUICharDB.consumables
    for i = 1, SPOTS do
        SetSpot(i, items[i])
    end

    local view = CreateView()
    local watch = HoldCamera(view)

    function radial:Highlight(index) Highlight(view, index) end

    radial:HookScript("OnShow", function()
        SetStickKeys(true)
        Place(view)
        view:Show()
        watch:Show()
    end)
    radial:HookScript("OnHide", function()
        Highlight(view, nil)
        view:Hide()
        watch:Hide()
        RunNextFrame(function() -- after the stick's own key has been dealt with
            if not radial:IsShown() then SetStickKeys(false) end
        end)
    end)

    -- The game may still be loading your macros right at login.
    C_Timer.After(5, MakeMacro)
end)

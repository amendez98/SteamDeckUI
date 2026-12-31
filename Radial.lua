-- Steam Deck UI: radials.
-- What the consumables and quick chat radials share. A radial looks and works like
-- Blizzard's aura and blessing one: press its button, aim with the right stick, let
-- go to use the spot. A also uses the spot you aim at. B or pressing the stick closes
-- it. So does the button again, except on a radial that remembers your last pick:
-- there it uses that one, and the button on the bar shows its icon.
--
-- It opens from a macro that the addon makes by itself, so it can sit on the action
-- bar.
--
-- In combat the game lets an addon do things only through its "secure" code: the
-- snippets in [[ ]] below. They choose the spot, and the rest only draws it. They
-- can't watch the stick move, only react to keys, so the game's own setting that
-- turns stick directions into keys is on while a radial is open. It's put back
-- right after, because with it on, Blizzard's radials close when you aim.

local _, ns = ...

-- The game's setting that turns stick directions into keys.
local STICK_KEYS = "GamePadStickAxisButtons"

local SPOTS = 8 -- clockwise from the top, like Blizzard's
ns.RADIAL_SPOTS = SPOTS

-- From Blizzard's FlyoutRadial.lua: round for a round button, square for a square one.
local STYLES = {
    Circle = { art = "gamepad-flyout-circular-", straightArrow = 38, diagonalArrow = 38,
        swipe = "Interface\\CharacterFrame\\TempPortraitAlphaMask" },
    Square = { art = "gamepad-flyout-square-", straightArrow = 40, diagonalArrow = 36,
        swipe = "Interface\\Buttons\\WHITE8X8" },
}
local ICON_SIZE = 36
local RADIUS = 60 -- from the middle of the radial to the middle of each icon

---------------------------------------------------------------------------
-- Secure part: opening, choosing and using. Works in combat.

-- The keys the radial takes over while it's open, and what the button calls them.
local KEYS = {
    PADRSTICKUP = "UP", PADRSTICKDOWN = "DOWN",
    PADRSTICKLEFT = "LEFT", PADRSTICKRIGHT = "RIGHT",
    PAD1 = "USE", PAD2 = "CLOSE", PADRSTICK = "CLOSE",
}
-- The game counts a held trigger as Shift or Ctrl.
local MODIFIERS = { "", "SHIFT-", "CTRL-", "CTRL-SHIFT-" }

-- Runs when the radial opens: forgets the last aim and takes over the keys.
local function OnShowSnippet(buttonName)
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
            table.insert(lines, ('self:SetBindingClick(true, "%s", "%s", "%s")')
                :format(modifier .. key, buttonName, press))
        end
    end
    return table.concat(lines, "\n")
end

-- Runs when it closes: gives the keys back.
local ON_HIDE = [[
    self:ClearBindings()
    spot = nil
]]

-- Runs on the macro's click ("LeftButton") and on each key above, before the button's
-- own click. Returning false stops the click; returning "spot3" makes the button do
-- what spot 3 is set to. A radial with "useGroup" set returns "group3" instead while
-- you're in a group. One with "remembers" set keeps the spot you used in "last".
local ON_KEY = [[
    if not control:IsShown() then
        if button == "LeftButton" and not down then
            local other = control:GetFrameRef("other")
            if other then other:Hide() end
            control:Show()
        end
        return false
    end
    if button == "CLOSE" then
        control:Hide()
        return false
    end

    local state = GetGamePadState()
    local stick = state and state.sticks[control:GetAttribute("stick")]
    local x, y, pushed = 0, 0, 0
    if stick then x, y, pushed = stick.x, stick.y, stick.len end

    if button == "LeftButton" then
        if down then return false end
        -- The macro again. Not aiming at anything: the last pick, if there is one.
        if not control:GetAttribute("remembers") then
            spot = nil
        elseif not spot and (waiting or pushed < 0.5) then
            spot = control:GetAttribute("last")
        end
    elseif button == "USE" then
        if down then return false end
        -- No stick keys: go by where the stick is.
        if not spot and not waiting and pushed >= 0.5 then
            spot = math.floor(((math.deg(math.atan2(x, y)) + 22.5) % 360) / 45) + 1
            if not control:GetAttribute("filled" .. spot) then spot = nil end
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
            if not control:GetAttribute("filled" .. spot) then spot = nil end
        end
        if down or aiming and pushed >= 0.3 then return false end
        if not spot then -- let go on an empty spot: stays open, like Blizzard's
            control:CallMethod("Highlight")
            return false
        end
    end

    local chosen = spot
    control:Hide()
    if not chosen then return false end
    if control:GetAttribute("remembers") then
        control:SetAttribute("last", chosen)
        control:CallMethod("Picked", chosen)
    end
    local inGroup = control:GetAttribute("useGroup") and PlayerInGroup()
    return (inGroup and "group" or "spot") .. chosen
]]

-- Which stick in the game's list is the right one.
local function RightStickIndex()
    for i = 1, 8 do
        if C_GamePad.StickIndexToConfigName(i - 1) == "Right" then return i end
    end
    return 2
end

local previousRadial -- the one made before this one

-- Makes the frame that opens and closes, and the button that does the work.
local function CreateSecureParts(name)
    local globalName = "SteamDeckUI" .. name:gsub(" ", "")
    local radial = CreateFrame("Frame", globalName .. "Radial", UIParent, "SecureHandlerShowHideTemplate")
    radial:Hide()
    radial:SetPoint("CENTER")
    radial:SetAttribute("stick", RightStickIndex())
    radial:SetAttribute("_onshow", OnShowSnippet(globalName))
    radial:SetAttribute("_onhide", ON_HIDE)

    -- Opening one radial closes the other. There are only two.
    if previousRadial then
        radial:SetFrameRef("other", previousRadial)
        previousRadial:SetFrameRef("other", radial)
    end
    previousRadial = radial

    -- What the macro clicks, and the controller's keys while the radial is open.
    local button = CreateFrame("Button", globalName, UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    radial:WrapScript(button, "OnClick", ON_KEY)
    return radial, button
end

---------------------------------------------------------------------------
-- The look, copied from Blizzard's FlyoutRadial.lua and .xml.

-- Where a spot is, from the middle of the radial, and its angle.
local function SpotPosition(index, radius)
    local angle = math.rad(45 * (index - 1))
    return math.floor(radius * math.sin(angle) + 0.5), math.floor(radius * math.cos(angle) + 0.5), angle
end

-- An icon with a border, cut to shape by the mask.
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

-- Everything you see of a radial. Place() dresses it each time it opens.
local function CreateView(options)
    local view = CreateFrame("Frame", nil, UIParent)
    view.options = options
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

-- True if this action bar button holds the macro with that name.
local function HoldsMacro(button, macroName)
    local action = button.action
    return action and action > 0 and C_ActionBar.GetActionText(action) == macroName
end

-- The action bar button that holds the radial's macro, if it's on screen.
local function FindBarButton(macroName)
    local found
    ActionBarButtonEventsFrame:ForEachFrame(function(button)
        if not found and button:IsVisible() and HoldsMacro(button, macroName) then
            found = button
        end
    end)
    return found
end

-- Keeps the last pick's icon on the bar buttons that hold the radial's macro. The game
-- doesn't let addons change a macro's icon in combat, so this only changes the picture
-- on the button, right after Blizzard sets it. Returns a function that updates it.
local function ShowLastPick(options)
    local updating = false
    -- Puts the last pick's icon on this button, or the macro's own if there's none.
    local function Update(button)
        if updating or not HoldsMacro(button, options.name) then return end
        updating = true
        button.icon:SetTexture(options.GetLastIcon() or C_ActionBar.GetActionTexture(button.action))
        updating = false
    end
    ActionBarButtonEventsFrame:ForEachFrame(function(button)
        hooksecurefunc(button.icon, "SetTexture", function() Update(button) end)
    end)
    return function()
        ActionBarButtonEventsFrame:ForEachFrame(Update)
    end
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
    local filled = index ~= nil and view.options.IsFilled(index)
    for i, frame in ipairs(view.spots) do
        frame.highlight:SetShown(filled and i == index)
    end
    view.arrow:SetShown(filled)
    view.pointer:SetShown(index ~= nil)
    view.pointer:SetDesaturated(not filled)
    if not filled then GameTooltip:Hide() end
    if not index then return end

    local straight = index % 2 == 1
    local x, y, angle = SpotPosition(index, straight and view.style.straightArrow or view.style.diagonalArrow)
    view.arrow:ClearAllPoints()
    view.arrow:SetPoint("CENTER", x, y)
    view.arrow.texture:SetRotation(math.pi / 2 - angle)
    view.pointer:SetRotation(math.pi - angle)
    if filled then
        view.options.SetTooltip(GameTooltip, view, index)
        GameTooltip:Show()
    end
end

-- Shows what's in a spot, or an empty square.
local function FillSpot(view, frame, index)
    local style, filled = view.style, view.options.IsFilled(index)
    frame.border:SetAtlas(style.art .. (filled and "slot-normal" or "slot-backdrop"), true)
    frame.mask:SetAtlas(style.art .. "slot-mask", true)
    frame.highlight:SetAtlas(style.art .. "slot-over-border", true)
    frame.icon:SetShown(filled)
    frame.cooldown:Clear()
    frame.cooldown:SetSwipeTexture(style.swipe, 0, 0, 0, 0.8)
    frame.count:SetText("")
    if filled then view.options.Fill(frame, index) end
end

-- Dresses the radial like the button it opens from, and centers it there.
local function Place(view)
    local button = FindBarButton(view.options.name)
    local style = STYLES[button and button.activeButtonShape] or STYLES.Circle
    view.style = style
    view.background:SetAtlas(style.art .. "base", true)
    for i, frame in ipairs(view.spots) do
        FillSpot(view, frame, i)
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

-- An invisible frame that hears the sticks, and passes them on to the game or not.
local function CreateStickFrame(strata, passesOn)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    frame:SetFrameStrata(strata)
    frame:SetPropagateKeyboardInput(passesOn)
    frame:EnableGamePadStick(true)
    return frame
end

-- Makes the two frames. Show and hide the one it returns with the radial.
local function HoldCamera(view, radial)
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

-- Makes the general macro that opens the radial, unless you have one with that name.
local function MakeMacro(name, icon, buttonName)
    if InCombatLockdown() or GetMacroIndexByName(name) ~= 0 then return end
    if GetNumMacros() >= Constants.MacroConsts.MAX_ACCOUNT_MACROS then
        print(("|cff66ccffSteam Deck UI:|r no room for the %s macro. Delete a general macro, then /reload."):format(name))
        return
    end
    CreateMacro(name, icon, "/click " .. buttonName)
end

local openRadial -- the one on screen

-- Makes a radial. options:
--   name, macroIcon: for the macro that opens it
--   IsFilled(index): true if there's something in that spot
--   Fill(frame, index): sets the spot's icon, and its count and cooldown if any
--   SetTooltip(tooltip, view, index): fills in the tooltip while you aim at the spot
--   OnPick(index), GetLastIcon(): only for a radial that remembers your last pick
-- Returns the secure frame, which needs "filled1" to "filled8" set for the spots that
-- can be used, and the button whose "spot1" to "spot8" clicks say what they do. One
-- that remembers also has "last", the spot, and UpdateBarIcon() for when it changes.
function ns.CreateRadial(options)
    local radial, button = CreateSecureParts(options.name)
    local view = CreateView(options)
    local watch = HoldCamera(view, radial)

    -- The secure part calls this and Picked (control:CallMethod).
    function radial:Highlight(index) Highlight(view, index) end

    if options.OnPick then
        radial:SetAttribute("remembers", true)
        radial.UpdateBarIcon = ShowLastPick(options)
        function radial:Picked(index)
            options.OnPick(index)
            self.UpdateBarIcon()
        end
    end

    radial:HookScript("OnShow", function()
        openRadial = radial
        SetStickKeys(true)
        Place(view)
        view:Show()
        watch:Show()
    end)
    radial:HookScript("OnHide", function()
        if openRadial == radial then openRadial = nil end
        Highlight(view, nil)
        view:Hide()
        watch:Hide()
        RunNextFrame(function() -- after the stick's own key has been dealt with
            if not openRadial then SetStickKeys(false) end
        end)
    end)

    -- The game may still be loading your macros right at login.
    C_Timer.After(5, function() MakeMacro(options.name, options.macroIcon, button:GetName()) end)
    return radial, button
end

-- Before any radial is made: undo what a crash may have left on.
ns.OnLogin("Radials", function()
    SteamDeckUIDB = SteamDeckUIDB or {}
    SetStickKeys(false)
end)

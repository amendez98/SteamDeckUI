-- Steam Deck UI: shared helpers and startup.
--
-- How the addon works, and why:
-- Blizzard's gamepad and chat code is sensitive to addons. Changing its values
-- or moving its protected frames gets the addon blocked ("SteamDeckUI has been
-- blocked from an action..."). So this addon mostly *hides* things by setting
-- their transparency (alpha) to 0, using hooksecurefunc to react after Blizzard
-- acts. Hidden things keep working: controller buttons still do what they did.
--
-- Most feature files add a named setup function with ns.OnLogin; they all run
-- once, when the player has logged in and Blizzard's UI exists.

local _, ns = ...

-- Sets something fully transparent if it isn't already.
function ns.Invisible(region)
    if region:GetAlpha() ~= 0 then
        region:SetAlpha(0)
    end
end

-- Makes something invisible and keeps it that way: whenever Blizzard sets its
-- alpha again, it goes straight back to 0. Safe to call twice on the same thing.
local kept = {}
function ns.KeepInvisible(region)
    if not region then return end
    if not kept[region] then
        kept[region] = true
        hooksecurefunc(region, "SetAlpha", ns.Invisible)
    end
    ns.Invisible(region)
end

-- Every texture drawn directly on a frame (borders, backgrounds), but not its
-- text and not its child frames.
function ns.KeepTexturesInvisible(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then
            ns.KeepInvisible(region)
        end
    end
end

-- Calls fn(index, chatFrame) for each chat window (General, Combat Log, ...).
function ns.ForEachChatFrame(fn)
    for i = 1, NUM_CHAT_WINDOWS do
        local chatFrame = _G["ChatFrame" .. i]
        if chatFrame then
            fn(i, chatFrame)
        end
    end
end

-- Calls onChange(over) whenever the mouse moves onto or off something. isOver
-- says whether it's there now. Checked ten times a second, because the game's
-- own enter / leave events also fire when moving between a frame's parts.
function ns.WatchHover(isOver, onChange)
    local was = false
    C_Timer.NewTicker(0.1, function()
        local over = isOver()
        if over ~= was then
            was = over
            onChange(over)
        end
    end)
end

-- True while the controller is on this window itself, not on a menu, a popup or
-- the search box.
function ns.HasController(frame)
    local controls = GamepadMode.FrameControlsManager
    return controls.isUIFocused and controls.focusedFrame == frame
end

-- While the window is open and isNeeded() is true, a controller key clicks our
-- button. At any other time, and in combat, the key does what Blizzard set it to.
-- Blizzard's own list of key actions isn't touched, because changing it could get
-- using items blocked.
-- mouseButton is which mouse button the click counts as: left if you leave it out.
function ns.BorrowKey(window, key, button, isNeeded, mouseButton)
    mouseButton = mouseButton or "LeftButton"
    local ourAction = "CLICK " .. button:GetName() .. ":" .. mouseButton
    -- Part of the window, so it only runs while the window is open.
    local watcher = CreateFrame("Frame", nil, window)
    local borrowed = false

    -- Lets go of the key. The game doesn't allow that during combat.
    local function GiveBack()
        if borrowed and not InCombatLockdown() then
            ClearOverrideBindings(watcher)
            borrowed = false
        end
    end

    -- Blizzard sets its keys again each time you select another item, and the last
    -- one to set a key wins. So this looks every frame if the key is still ours.
    watcher:SetScript("OnUpdate", function()
        if InCombatLockdown() then return end
        if not isNeeded() then
            GiveBack()
        elseif GetBindingAction(key, true) ~= ourAction then
            SetOverrideBindingClick(watcher, true, key, button:GetName(), mouseButton)
            borrowed = true
        end
    end)
    watcher:SetScript("OnHide", GiveBack)
    watcher:RegisterEvent("PLAYER_REGEN_DISABLED") -- just before combat locks the keys
    watcher:SetScript("OnEvent", GiveBack)
end

-- Startup.
-- Each part runs on its own: if one fails (say a patch renamed something it
-- uses), the others still run, and a line in chat names the part that failed.
local setups = {}
-- Adds a part: the name is only for that line in chat.
function ns.OnLogin(name, fn)
    table.insert(setups, { name = name, fn = fn })
end

-- Runs them all, in the order of the files in the .toc.
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    for _, setup in ipairs(setups) do
        local ok, err = pcall(setup.fn)
        if not ok then
            print(("|cff66ccffSteam Deck UI:|r %s didn't load: %s"):format(setup.name, tostring(err)))
        end
    end
end)

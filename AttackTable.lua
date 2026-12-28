-- Steam Deck UI: attack table.
-- A small panel next to the character window's Character tab. It shows how your
-- main hand's auto attacks turn out against an enemy of your own level, from the
-- front: miss, dodge, parry, glance, crit and hit. Together they make 100%.
--
-- Read from the game: your hit, expertise, weapon skill, crit and glancing
-- chance, and whether you dual wield. The game has no way to ask for an enemy's
-- own miss, dodge and parry chances, so those start from the numbers in
-- Blizzard's tooltips (BASE_* below), and your stats are taken off.
--
-- In combat the game can keep your stats secret from addons. The panel then
-- shows the last numbers it could read, and says so.

local _, ns = ...

-- Same-level enemy, in percent. From Blizzard's hit and expertise tooltips.
local BASE_MISS, BASE_MISS_DUAL_WIELD = 5, 24
local BASE_DODGE, BASE_PARRY = 5, 5
-- From Blizzard's Skills tab: percent per point of weapon skill.
local PER_SKILL_POINT = 0.04
local SKILL_PER_LEVEL = 5

local ROWS = {
    { key = "miss", name = "Miss", icon = "Ability_Rogue_Feint" },
    { key = "dodge", name = "Dodge", icon = "Spell_Nature_Invisibilty" }, -- Blizzard's spelling
    { key = "parry", name = "Parry", icon = "Ability_Parry" },
    { key = "glance", name = "Glance", icon = "Ability_Warrior_Riposte" },
    { key = "crit", name = "Crit", icon = "Ability_CriticalStrike" },
    { key = "hit", name = "Hit", icon = "Ability_Rogue_Ambush" },
}

-- Weapon type -> its line in the Skills tab, the same as Blizzard's own list.
local WEAPON = Enum.ItemWeaponSubclass
local SKILL_LINES = {
    [WEAPON.Sword1H] = 43, [WEAPON.Axe1H] = 44, [WEAPON.Mace1H] = 54,
    [WEAPON.Sword2H] = 55, [WEAPON.Axe2H] = 172, [WEAPON.Mace2H] = 160,
    [WEAPON.Staff] = 136, [WEAPON.Polearm] = 229, [WEAPON.Dagger] = 173,
    [WEAPON.Unarmed] = 162,
}
local UNARMED, FERAL_COMBAT = 162, 3014

-- Your skill with what's in your main hand, or nil if it has none (a fishing pole).
local function WeaponSkill()
    local line
    local item = GetInventoryItemID("player", INVSLOT_MAINHAND)
    if select(2, UnitClass("player")) == "DRUID" and GetShapeshiftForm() ~= 0 then
        line = FERAL_COMBAT
    elseif not item then
        line = UNARMED
    else
        local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(item)
        line = class == Enum.ItemClass.Weapon and SKILL_LINES[subclass]
    end
    local skill = line and C_SkillInfo.GetSkillLineInfoByID(line)
    return skill and skill.rank + skill.modifier
end

-- The table in percent, or nil while the game keeps your stats secret.
-- Without a weapon skill, only crit and glance are known.
local function ReadTable()
    local enemySkill = UnitLevel("player") * SKILL_PER_LEVEL
    local ratingHit = GetCombatRatingBonus(CR_HIT_MELEE)
    local otherHit = GetHitModifier()
    local expertise = GetExpertise() -- the first of three: the main hand's
    local crit = GetCritChance()
    local glance = GetGlancingBlowChance(nil, enemySkill) -- nil: your main hand
    if issecretvalue(ratingHit) or issecretvalue(otherHit) or issecretvalue(expertise)
        or issecretvalue(crit) or issecretvalue(glance) then
        return nil
    end
    glance = glance * 100

    local skill = WeaponSkill()
    if not skill then
        return { crit = crit, glance = glance }
    end

    local missingSkill = (enemySkill - skill) * PER_SKILL_POINT
    local baseMiss = IsDualWielding() and BASE_MISS_DUAL_WIELD or BASE_MISS

    -- One roll decides, in this order. Each result only gets what the ones
    -- before it left over, and a normal hit is the rest.
    local left = 100
    local function Take(chance)
        chance = math.min(math.max(chance, 0), left)
        left = left - chance
        return chance
    end
    local result = {}
    result.miss = Take(baseMiss + missingSkill - (ratingHit or 0) - otherHit)
    result.dodge = Take(BASE_DODGE + missingSkill - expertise)
    result.parry = Take(BASE_PARRY + missingSkill - expertise)
    result.glance = Take(glance)
    result.crit = Take(crit)
    result.hit = left
    return result
end

local WIDTH, MARGIN, ICON, ROW = 150, 12, 24, 28

local function CreatePanel()
    -- Part of the Character tab, so it shows and hides with it.
    local panel = CreateFrame("Frame", nil, PaperDollFrame, "TooltipBackdropTemplate")
    panel:SetPoint("TOPLEFT", CharacterFrame.ModeTabs, "TOPRIGHT", 0, 0)
    panel:SetClampedToScreen(true)

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOP", 0, -MARGIN)
    title:SetText("Attack Table")

    local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOP", title, "BOTTOM", 0, -3)

    local top = MARGIN + 34
    panel.values = {}
    for i, row in ipairs(ROWS) do
        local icon = panel:CreateTexture(nil, "ARTWORK")
        icon:SetTexture("Interface\\Icons\\" .. row.icon)
        icon:SetSize(ICON, ICON)
        icon:SetPoint("TOPLEFT", MARGIN, -top - (i - 1) * ROW)

        local name = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        name:SetText(row.name)

        local value = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        value:SetPoint("RIGHT", panel, "TOPRIGHT", -MARGIN, -top - (i - 1) * ROW - ICON / 2)
        panel.values[row.key] = value
    end
    panel:SetSize(WIDTH, top + #ROWS * ROW - (ROW - ICON) + MARGIN)
    panel.note = note
    return panel
end

ns.OnLogin("Attack table", function()
    local panel = CreatePanel()
    local last = {} -- the last numbers the game let us read

    local function Refresh()
        local now = ReadTable()
        last = now or last
        for key, value in pairs(panel.values) do
            value:SetText(last[key] and ("%.1f%%"):format(last[key]) or "?")
        end
        panel.note:SetText(now and "Against your level" or last.crit and "From before combat" or "Hidden by the game")
    end

    -- Twice a second while it's open, so gear, buffs and forms show up.
    local wait = 0
    panel:SetScript("OnShow", Refresh)
    panel:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait <= 0 then
            wait = 0.5
            Refresh()
        end
    end)

    -- Sent just before combat's limits start: the last moment to read your stats.
    panel:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    panel:SetScript("OnEvent", Refresh)
    Refresh()
end)

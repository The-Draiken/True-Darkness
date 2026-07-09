local function InitSpellTable(list)
    local spellTable = {}
    for _, spell in ipairs(list) do
        spellTable[spell] = true
    end
    return spellTable
end

---Spells that target the ground
---@type table
CheckPlaceDarkness = InitSpellTable {"Target_ConjureElementals_Minor_Container", "Target_ConjureElemental_Container",
    "Target_BlackTentacles", "Target_GuardianOfFaith", "Target_MagicCircle", "Target_MistyStep", "Target_FarStep",
    "Teleportation_ThunderStep", "Target_ConjureIntellectDevour", "Target_SummonShadowspawn",
    "Target_ConjureWoodlandBeings", "Teleportation_ArcaneGate", "Target_CallLightning", "Target_ControlFlames",
    "Target_CreateBonfire", "Target_CursedTome_WakeTheDead", "Target_DustDevil", "Target_EruptingEarth",
    "Target_HealingSpirit", "Target_Maelstrom", "Target_ShapeWater", "Target_SummonBeholderkin",
    "Target_SummonConstruct", "Target_SummonElemental", "Target_SummonFey", "Target_Volley",
    "Target_CRE_GithyankiInquisitor_VlaakithsMindSword", "Target_CRE_GithyankiInquisitor_VlaakithsMindSword_FRA"}

---Spells that target creatures
---Source: https://homebrewery.naturalcrit.com/share/Hk7zwD4Gxr
---Credit for collecting: Zerd (https://www.nexusmods.com/baldursgate3/mods/1329)
---@type table
CheckTargetDarkness = InitSpellTable {"Projectile_AcidSplash", "Target_AnimalFriendship", "Target_Bane",
    "Target_Banishment", "Target_Blight", "Target_Blindness", "Projectile_ChainLightning", "Target_CharmPerson",
    "Projectile_ChromaticOrb", "Target_Command_Container", "Target_CompelledDuel", "Target_CrownOfMadness",
    "Projectile_Disintegrate", "Target_DominateBeast", "Target_DominatePerson", "Target_EnlargeReduce",
    "Target_Enthrall", "Target_Eyebite", "Target_FleshToStone", "Target_Harm", "Target_Haste", "Target_Heal",
    "Target_HealingWord", "Target_HeatMetal", "Target_Hex", "Target_HoldMonster", "Target_HoldPerson",
    "Target_HuntersMark", "Target_Knock", "Projectile_MagicMissile", "Shout_HealingWord_Mass",
    "Target_IrresistibleDance", "Target_PhantasmalForce", "Target_PhantasmalKiller", "Projectile_PoisonSpray",
    "Target_Polymorph", "Target_PowerWordKill", "Shout_PrayerOfHealing", "Target_SacredFlame", "Target_Seeming",
    "Target_HideousLaughter", "Throw_Telekinesis", "Target_ViciousMockery", "Target_Catnap", "Target_CauseFear",
    "Target_CharmMonster", "Target_Frostbite", "Target_Infestation", "Target_LifeTransference",
    "Target_MaximiliansEarthenGrasp", "Target_MindSpike", "Projectile_NegativeEnergyFlood", "Target_PowerWordStun",
    "Target_SteelWindStrike", "Target_TollTheDead", "Shout_WordOfRadiance", "Target_IntellectFortress",
    "Target_LightningLure", "Target_MindSliver", "Target_TashasMindWhip", "Target_Feeblemind", "Target_FingerOfDeath",
    "Shout_WaterWalk", "Target_EnemiesAbound", "Projectile_MainHandAttack", "Projectile_OffhandAttack",
    "Projectile_PiercingShot", "Projectile_PushingAttack", "Projectile_ThrowNet",
    "Projectile_EnsnaringStrike_Container", "Projectile_EnsnaringStrike", "Target_EnsnaringStrike",
    "Target_MAG_EnsnaringStrike_Shield", "Target_MAG_Drow_EnsnaringStrike", "Target_EnsnaringLash",
    "Projectile_CRE_GithyankiInquisitor_Mindsteal_Link"}

---Spells that target creatures that should be ignored
---@type table
CheckTargetDarknessIgnore = InitSpellTable {"Projectile_ChainLightning_Explosion", "Target_HeatMetal_Reapply",
    "Target_HAV_DevilishOX_AlternateForm_DireWolf", "Target_EPI_PartyTime_GaleGod", "Target_HAV_TakingIsobel_TakeMol",
    "Target_Polymorph_Shapechanger", "Target_WYR_SentientAmulet_MonkHeal", "Projectile_Belch_Acid_Brewer",
    "Projectile_Belch_Cold_Brewer", "Projectile_Belch_Cold_Brewer", "Projectile_Belch_Fire_Brewer",
    "Projectile_Belch_Lightning_Brewer", "Projectile_Belch_Necro_Brewer", "Projectile_Belch_Poison_Brewer",
    "Projectile_ToxicSpit_Bulette", "Target_DampenElements_Interrupt", "Target_SteelWatcher_Biped_RetrievingShot",
    "Target_WarGodsBlessing_Interrupt", "Target_Counterspell", "Target_HellishRebuke"}

---Spell interrupts that target creatures
---@type table
CheckInterruptDarkness = InitSpellTable {"Interrupt_Counterspell", "Interrupt_HellishRebuke",
    "Interrupt_CRE_GithyankiInquisitor_VlaakithsMindSword", "Interrupt_CRE_GithyankiInquisitor_MindSteal_Link"}

local AutoEntityConditionPatterns = {"Character()", "Item()", "Enemy()", "Ally()", "Self()", "not Self()",
    "not Dead()", "Dead()"}
local FloorSpellTypes = {
    Zone = true,
    Wall = true,
    Rush = true,
    Teleportation = true
}

---@param value any
---@return string
local function NormalizeStatText(value)
    if value == nil then
        return ""
    end

    local valueType = type(value)
    if valueType == "string" then
        return value
    end

    if valueType == "number" or valueType == "boolean" then
        return tostring(value)
    end

    return ""
end

---@param spell StatEntrySpellData|StatEntryInterruptData|nil
---@param field string
---@param visited table<string, boolean>|nil
---@return string
local function GetSpellFieldRecursive(spell, field, visited)
    if not spell then
        return ""
    end

    local ok, value = pcall(function()
        return spell[field]
    end)

    local valueText = NormalizeStatText(value)

    if ok and valueText ~= "" then
        return valueText
    end

    local spellName = spell.Name
    if spellName then
        visited = visited or {}
        if visited[spellName] then
            return ""
        end
        visited[spellName] = true
    end

    for _, linkField in ipairs({"RootSpellID", "SpellContainerID", "Using"}) do
        local linkOk, linkName = pcall(function()
            return spell[linkField]
        end)

        local linkNameText = NormalizeStatText(linkName)

        if linkOk and linkNameText ~= "" then
            local parentSpell = Ext.Stats.Get(linkNameText)
            local parentValue = GetSpellFieldRecursive(parentSpell, field, visited)
            if parentValue ~= "" then
                return parentValue
            end
        end
    end

    return ""
end

---@param spell StatEntrySpellData|nil
---@param flag string
---@return boolean
local function SpellHasFlag(spell, flag)
    if not spell then
        return false
    end

    local hasFlags, spellFlags = pcall(function()
        return spell.SpellFlags
    end)

    if not hasFlags or not spellFlags then
        return false
    end

    for _, value in pairs(spellFlags) do
        if value == flag then
            return true
        end
    end

    return false
end

---@param value string|nil
---@param patterns string[]
---@return boolean
local function StringContainsAny(value, patterns)
    value = NormalizeStatText(value)

    if not value or value == "" then
        return false
    end

    for _, pattern in ipairs(patterns) do
        if string.find(value, pattern, 1, true) then
            return true
        end
    end

    return false
end

---@param spell StatEntrySpellData|nil
---@return boolean
function TD_SpellSupportsEntityTargeting(spell)
    if not spell or not spell.Name or SpellHasFlag(spell, "IsTrap") then
        return false
    end

    if CheckTargetDarknessIgnore[spell.Name] then
        return false
    end

    if CheckTargetDarkness[spell.Name] then
        return true
    end

    local spellType = GetSpellFieldRecursive(spell, "SpellType")

    if FloorSpellTypes[spellType] then
        return false
    end

    if StringContainsAny(GetSpellFieldRecursive(spell, "TargetConditions"), AutoEntityConditionPatterns)
        or StringContainsAny(GetSpellFieldRecursive(spell, "ThrowableTargetConditions"), AutoEntityConditionPatterns)
        or StringContainsAny(GetSpellFieldRecursive(spell, "CycleConditions"), AutoEntityConditionPatterns)
    then
        return true
    end

    if spellType == "Throw" and GetSpellFieldRecursive(spell, "ThrowableTargetConditions") ~= "" then
        return true
    end

    if (spellType == "Target" or spellType == "Projectile" or spellType == "Shout")
        and GetSpellFieldRecursive(spell, "TargetConditions") ~= ""
    then
        return true
    end

    return false
end

---@param spell StatEntrySpellData|nil
---@return boolean
function TD_SpellSupportsFloorTargeting(spell)
    if not spell or not spell.Name or SpellHasFlag(spell, "IsTrap") then
        return false
    end

    if CheckPlaceDarkness[spell.Name] then
        return true
    end

    local spellType = GetSpellFieldRecursive(spell, "SpellType")
    if FloorSpellTypes[spellType] then
        return true
    end

    local targetFloor = GetSpellFieldRecursive(spell, "TargetFloor")
    if targetFloor ~= "" and targetFloor ~= "0" then
        return true
    end

    if StringContainsAny(GetSpellFieldRecursive(spell, "SpellProperties"), {"GROUND:"})
        or StringContainsAny(GetSpellFieldRecursive(spell, "SpellSuccess"), {"GROUND:"})
        or StringContainsAny(GetSpellFieldRecursive(spell, "SpellFail"), {"GROUND:"})
    then
        return true
    end

    return false
end
